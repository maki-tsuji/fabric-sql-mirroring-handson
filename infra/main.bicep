targetScope = 'resourceGroup'

// =====================================================================
// Microsoft Fabric ハンズオン事前準備テンプレート
//
// Azure SQL Database を作成し、Fabric ミラーリング用のサンプルデータ
// (販売管理 9 テーブル) をデプロイ後に投入できる状態にします。
// リソース名は環境ごとに自動生成されるため、事前の名前調整は不要です。
//
// 認証: デプロイでは SQL Server / Database のみを作成します。
//       サンプルデータの投入はデプロイ後にローカルの PowerShell
//       スクリプト (scripts/seed-sql.ps1) で実行します。
//       利用者接続は Microsoft Entra ID または SQL 認証を利用できます。
// =====================================================================

@description('デプロイ先リージョン。既定はリソースグループのリージョン。')
param location string = resourceGroup().location

@description('リソース名に付与する短いプレフィックス (英小文字/数字)。')
@minLength(2)
@maxLength(8)
param namePrefix string = 'fabsql'

@description('SQL 管理者ログイン名 (SQL 認証)。')
param sqlAdminLogin string = 'sqladmin'

@description('SQL 管理者パスワード。未指定の場合は強力なパスワードを自動生成する。')
@secure()
param sqlAdminPassword string = 'P${uniqueString(resourceGroup().id, deployment().name)}${newGuid()}!'

@description('任意: Microsoft Entra ID 管理者のオブジェクト ID。指定すると、このユーザーが SQL Database の Entra ID 管理者として登録され、Entra ID でサインインできます。')
param sqlAadAdminObjectId string = ''

@description('任意: Microsoft Entra ID 管理者の表示名/ログイン名。')
param sqlAadAdminLogin string = ''

@description('任意: 手元の端末から SQL Database に接続する場合に許可するクライアント IP アドレス。指定しない場合は開放しません。')
param clientIpAddress string = ''

@description('SQL Database の SKU 名。Fabric ミラーリングの初期スナップショットを安定して動かすため、既定は S3。')
param sqlSkuName string = 'S3'

@description('SQL Database の SKU ティア。')
param sqlSkuTier string = 'Standard'

@description('デモ用にパブリックネットワークアクセスを許可する。本番では無効化しプライベートエンドポイントを利用する。')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string = 'Enabled'

// ---------------------------------------------------------------------
// リソース名 (すべて自動生成 / グローバル一意対応)
// ---------------------------------------------------------------------
var resourceToken = uniqueString(resourceGroup().id)
var sqlServerName = toLower('sql-${namePrefix}-${resourceToken}')
var sqlDatabaseName = 'HandsonSalesDB'

var commonTags = {
  workload: 'fabric-sql-mirroring-handson'
  environment: 'demo'
  SecurityControl: 'Ignore'
}

// AAD 管理者ブロックはオブジェクト ID が指定された場合のみ設定する。
var aadAdministrators = empty(sqlAadAdminObjectId) ? {} : {
  administrators: {
    administratorType: 'ActiveDirectory'
    login: empty(sqlAadAdminLogin) ? 'aad-admin' : sqlAadAdminLogin
    sid: sqlAadAdminObjectId
    tenantId: tenant().tenantId
    azureADOnlyAuthentication: false
  }
}

// ---------------------------------------------------------------------
// Azure SQL Server / Database
// System Assigned Managed Identity を有効化 (Fabric ミラーリング推奨)
// ---------------------------------------------------------------------
resource sqlServer 'Microsoft.Sql/servers@2023-08-01-preview' = {
  name: sqlServerName
  location: location
  tags: commonTags
  identity: {
    type: 'SystemAssigned'
  }
  properties: union({
    minimalTlsVersion: '1.2'
    publicNetworkAccess: publicNetworkAccess
    administratorLogin: sqlAdminLogin
    administratorLoginPassword: sqlAdminPassword
  }, aadAdministrators)
}

resource sqlAllowAzureServices 'Microsoft.Sql/servers/firewallRules@2023-08-01-preview' = {
  parent: sqlServer
  name: 'AllowAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

resource sqlAllowClientIp 'Microsoft.Sql/servers/firewallRules@2023-08-01-preview' = if (!empty(clientIpAddress)) {
  parent: sqlServer
  name: 'AllowClientIp'
  properties: {
    startIpAddress: clientIpAddress
    endIpAddress: clientIpAddress
  }
}

resource sqlDatabase 'Microsoft.Sql/servers/databases@2023-08-01-preview' = {
  parent: sqlServer
  name: sqlDatabaseName
  location: location
  sku: {
    name: sqlSkuName
    tier: sqlSkuTier
  }
  properties: {
    collation: 'Japanese_CI_AS'
    zoneRedundant: false
    readScale: 'Disabled'
  }
}

// ---------------------------------------------------------------------
// 出力
// ---------------------------------------------------------------------
output resourceGroupName string = resourceGroup().name
output sqlServerFqdn string = sqlServer.properties.fullyQualifiedDomainName
output sqlServerName string = sqlServerName
output sqlDatabaseName string = sqlDatabaseName
output sqlAdminLogin string = sqlAdminLogin
output entraAdminConfigured bool = !empty(sqlAadAdminObjectId)
output entraAdminLogin string = empty(sqlAadAdminObjectId) ? '' : (empty(sqlAadAdminLogin) ? 'aad-admin' : sqlAadAdminLogin)
