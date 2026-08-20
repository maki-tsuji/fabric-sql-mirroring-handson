param(
    [Parameter(Mandatory = $true)]
    [string]$ResourceGroupName,

    [string]$DeploymentName = 'main',

    [string]$SqlAdminLogin,

    [object]$SqlAdminPassword,

    [switch]$UseEntraAuth
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Add-Type -AssemblyName System.Data

# 投入対象テーブル (検証・件数表示に使用)
$ExpectedTables = @(
    'Todofuken', 'Shohinkubun', 'Unsogaisha', 'Siiresaki', 'Shain',
    'Tokuisaki', 'Shohin', 'Juchu', 'Juchumeisai'
)

function Get-DeploymentOutputs {
    param([string]$GroupName, [string]$Name)

    $json = az deployment group show `
        --resource-group $GroupName `
        --name $Name `
        --query properties.outputs `
        --output json

    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($json)) {
        throw "Failed to read deployment outputs for '$Name' in resource group '$GroupName'."
    }

    return $json | ConvertFrom-Json
}

function Split-SqlBatches {
    param([Parameter(Mandatory = $true)][string]$SqlText)

    $pattern = '(?im)^\s*GO\s*(?:--.*)?$'
    return @(
        [System.Text.RegularExpressions.Regex]::Split($SqlText, $pattern) |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
}

function New-SqlConnection {
    param(
        [Parameter(Mandatory = $true)][string]$ServerInstance,
        [Parameter(Mandatory = $true)][string]$Database,
        [string]$AccessToken,
        [string]$UserName,
        [string]$Password
    )

    $normalizedServer = $ServerInstance.Trim()
    if (-not $normalizedServer.StartsWith('tcp:', [System.StringComparison]::OrdinalIgnoreCase)) {
        $normalizedServer = "tcp:$normalizedServer"
    }
    if ($normalizedServer -notmatch ',\d+$') {
        $normalizedServer = "$normalizedServer,1433"
    }

    $builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $builder['Data Source'] = $normalizedServer
    $builder['Initial Catalog'] = $Database
    $builder['Encrypt'] = $true
    $builder['TrustServerCertificate'] = $false
    $builder['Connect Timeout'] = 60

    if (-not [string]::IsNullOrWhiteSpace($UserName)) {
        $builder['User ID'] = $UserName
        $builder['Password'] = $Password
        $builder['Integrated Security'] = $false
    }

    $connection = New-Object System.Data.SqlClient.SqlConnection $builder.ConnectionString
    if (-not [string]::IsNullOrWhiteSpace($AccessToken)) {
        $connection.AccessToken = $AccessToken
    }
    return $connection
}

function Test-IsTransientSqlError {
    param([Parameter(Mandatory = $true)][System.Exception]$Exception)

    $sqlException = $Exception
    if ($sqlException -isnot [System.Data.SqlClient.SqlException] -and $Exception.InnerException -is [System.Data.SqlClient.SqlException]) {
        $sqlException = $Exception.InnerException
    }

    if ($sqlException -is [System.Data.SqlClient.SqlException]) {
        $transientNumbers = @(20, 64, 233, -2, 10053, 10054, 10060, 11001, 40197, 40501, 40613, 49918, 49919, 49920)
        if ($transientNumbers -contains $sqlException.Number) { return $true }
    }

    $message = [string]$Exception.Message
    if (-not [string]::IsNullOrWhiteSpace($message) -and ($message -match 'transport-level error|TCP Provider|network-related|network name|connection was forcibly closed')) {
        return $true
    }

    return $false
}

function Invoke-SqlBatches {
    param(
        [Parameter(Mandatory = $true)][string]$ServerInstance,
        [Parameter(Mandatory = $true)][string]$Database,
        [string]$AccessToken,
        [string]$UserName,
        [string]$Password,
        [Parameter(Mandatory = $true)][string]$SqlText,
        [switch]$ExpectResult
    )

    $batches = @(Split-SqlBatches -SqlText $SqlText)
    $maxRetries = 4
    $baseDelaySeconds = 2
    $connection = $null

    try {
        for ($index = 0; $index -lt $batches.Count; $index++) {
            $attempt = 0
            while ($true) {
                try {
                    if ($null -eq $connection -or $connection.State -ne [System.Data.ConnectionState]::Open) {
                        if ($null -ne $connection) { $connection.Dispose() }
                        $connection = New-SqlConnection `
                            -ServerInstance $ServerInstance `
                            -Database $Database `
                            -AccessToken $AccessToken `
                            -UserName $UserName `
                            -Password $Password
                        $connection.Open()
                    }

                    $command = $connection.CreateCommand()
                    $command.CommandText = $batches[$index]
                    $command.CommandTimeout = 0

                    $isLastBatch = $index -eq ($batches.Count - 1)
                    if ($ExpectResult -and $isLastBatch) {
                        $table = New-Object System.Data.DataTable
                        $adapter = New-Object System.Data.SqlClient.SqlDataAdapter $command
                        [void]$adapter.Fill($table)
                        return , $table
                    }

                    [void]$command.ExecuteNonQuery()
                    break
                }
                catch {
                    $attempt++
                    if ($attempt -gt $maxRetries -or -not (Test-IsTransientSqlError -Exception $_.Exception)) { throw }
                    $delay = [Math]::Min(20, $baseDelaySeconds * [Math]::Pow(2, $attempt - 1))
                    Write-Host "Transient SQL error on batch $($index + 1)/$($batches.Count). Retrying in $delay seconds (attempt $attempt/$maxRetries)..."
                    if ($null -ne $connection) { $connection.Dispose(); $connection = $null }
                    Start-Sleep -Seconds ([int]$delay)
                }
            }
        }
    }
    finally {
        if ($null -ne $connection) { $connection.Dispose() }
    }
}

# --------------------------------------------------------------------
# メイン
# --------------------------------------------------------------------
$outputs = Get-DeploymentOutputs -GroupName $ResourceGroupName -Name $DeploymentName

$serverFqdn = [string]$outputs.sqlServerFqdn.value
$databaseName = [string]$outputs.sqlDatabaseName.value
$defaultSqlAdminLogin = [string]$outputs.sqlAdminLogin.value

$schemaPath = Join-Path $PSScriptRoot '..\infra\sql\01-schema.sql'
$seedPath = Join-Path $PSScriptRoot '..\infra\sql\02-seed.sql'

if (-not (Test-Path $schemaPath)) { throw "Schema file not found: $schemaPath" }
if (-not (Test-Path $seedPath)) { throw "Seed file not found: $seedPath" }

$plainSqlPassword = ''
$resolvedSqlAdminLogin = $SqlAdminLogin
$accessToken = ''

if ($UseEntraAuth) {
    Write-Host 'Getting Microsoft Entra access token for Azure SQL...'
    $accessToken = az account get-access-token `
        --resource https://database.windows.net/ `
        --query accessToken `
        --output tsv

    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($accessToken)) {
        throw 'Failed to acquire an access token for Azure SQL. Run az login and try again.'
    }
}
else {
    if ([string]::IsNullOrWhiteSpace($resolvedSqlAdminLogin)) {
        $resolvedSqlAdminLogin = $defaultSqlAdminLogin
    }
    if ([string]::IsNullOrWhiteSpace($resolvedSqlAdminLogin)) {
        throw 'SQL admin login is not available. Pass -SqlAdminLogin explicitly.'
    }
    if ($null -eq $SqlAdminPassword) {
        throw 'SQL authentication requires -SqlAdminPassword. Pass the same password used at deployment time.'
    }

    if ($SqlAdminPassword -is [System.Security.SecureString]) {
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($SqlAdminPassword)
        try {
            $plainSqlPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
        }
        finally {
            if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
        }
    }
    elseif ($SqlAdminPassword -is [string]) {
        if ([string]::IsNullOrWhiteSpace($SqlAdminPassword)) {
            throw 'SQL authentication requires a non-empty -SqlAdminPassword value.'
        }
        $plainSqlPassword = $SqlAdminPassword
    }
    else {
        throw 'Unsupported -SqlAdminPassword type. Pass either SecureString or plain string.'
    }
}

# 日本語データを正しく読むため UTF-8 で読み込む
$schemaSql = Get-Content -Path $schemaPath -Raw -Encoding UTF8
$seedSql = Get-Content -Path $seedPath -Raw -Encoding UTF8

Write-Host "Applying schema to $serverFqdn/$databaseName ..."
Invoke-SqlBatches `
    -ServerInstance $serverFqdn `
    -Database $databaseName `
    -AccessToken $accessToken `
    -UserName $resolvedSqlAdminLogin `
    -Password $plainSqlPassword `
    -SqlText $schemaSql

$tableListSql = ($ExpectedTables | ForEach-Object { "'$_'" }) -join ','
$schemaCheck = Invoke-SqlBatches `
    -ServerInstance $serverFqdn `
    -Database $databaseName `
    -AccessToken $accessToken `
    -UserName $resolvedSqlAdminLogin `
    -Password $plainSqlPassword `
    -SqlText @"
SELECT COUNT(*) AS TableCount
FROM sys.tables
WHERE schema_id = SCHEMA_ID('dbo')
  AND name IN ($tableListSql);
"@ `
    -ExpectResult

$expectedTableCount = $ExpectedTables.Count
$actualTableCount = [int]$schemaCheck.Rows[0].TableCount
if ($actualTableCount -lt $expectedTableCount) {
    throw "Schema verification failed on $serverFqdn/$databaseName. Expected $expectedTableCount tables in dbo but found $actualTableCount."
}

Write-Host 'Seeding data ...'
Invoke-SqlBatches `
    -ServerInstance $serverFqdn `
    -Database $databaseName `
    -AccessToken $accessToken `
    -UserName $resolvedSqlAdminLogin `
    -Password $plainSqlPassword `
    -SqlText $seedSql

# 件数確認
$countSql = ($ExpectedTables | ForEach-Object { "SELECT '$_' AS TableName, COUNT(*) AS [RowCount] FROM dbo.[$_]" }) -join "`nUNION ALL`n"
$counts = Invoke-SqlBatches `
    -ServerInstance $serverFqdn `
    -Database $databaseName `
    -AccessToken $accessToken `
    -UserName $resolvedSqlAdminLogin `
    -Password $plainSqlPassword `
    -SqlText $countSql `
    -ExpectResult

$result = [ordered]@{}
foreach ($row in $counts) {
    $result[[string]$row.TableName] = [int]$row.RowCount
}

Write-Host 'Seeding complete.'
$result | ConvertTo-Json
