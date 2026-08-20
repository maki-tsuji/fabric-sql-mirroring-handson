# Microsoft Fabric ハンズオン事前準備手順書（サンプル SQL Database / ミラーリング）

ハンズオンを始める前に、この手順に沿って **Azure SQL Database とサンプルデータ** を準備してください。所要時間は 10〜20 分程度です。

準備した SQL Database を **Microsoft Fabric のミラーリング** のソースとして使い、CSV の手動アップロードに代わる「ミラーリング → データフロー Gen2 → ウェアハウス → Power BI / Data Agent」のシナリオを体験します。

---

## 準備していただくもの

- Azure サブスクリプション（リソースを作成できる権限）
- [Azure CLI (az)](https://learn.microsoft.com/ja-jp/cli/azure/install-azure-cli) をインストールした端末
- [Git](https://git-scm.com/downloads)
- PowerShell 7 以降

> SQL クライアントツール（sqlcmd 等）を別途インストールする必要はありません。サンプルデータの投入はローカルの PowerShell スクリプトで自動実行します。

### 実行前提条件（PowerShell / az login）

- PowerShell スクリプトを実行できること（企業端末などで制限される場合は、現在のシェルだけ `Set-ExecutionPolicy -Scope Process Bypass` を実行）。
- `az login` でサインイン可能であること（ブラウザ起動できない環境は `az login --use-device-code` を使用）。
- 対象サブスクリプションまたはリソースグループに、少なくともリソース作成可能な権限（例: Contributor）があること。
- 外向き通信で Azure への接続が可能であること（プロキシ環境では PowerShell と Azure CLI のプロキシ設定を事前に実施）。
- `ifconfig.me` にアクセスできること（IP 自動取得に使用。アクセス不可なら手動でグローバル IP を指定）。

事前チェック例:

```powershell
pwsh --version
az version
az login
az account show --query "{name:name,id:id,user:user.name}" -o table
```

---

## 手順

### 手順 1. ファイルを取得する

このリポジトリを任意のフォルダに取得し、フォルダへ移動してください。

```powershell
git clone <このリポジトリの URL>
cd fabric-sql-sample
```

### 手順 2. Azure にサインインする

```powershell
az login
```

複数のサブスクリプションをお持ちの場合は、使用するサブスクリプションを指定してください。

```powershell
az account set --subscription "<サブスクリプション名または ID>"
```

### 手順 3. リソースグループを作成する

任意の名前でリソースグループを作成してください（例: `rg-fabric-handson`）。

```powershell
az group create -n rg-fabric-handson -l japaneast
```

### 手順 4. SQL Database を構築する

次のコマンドを実行してください。Azure SQL Server / Database を作成します。ハンズオンを効率的に進めるため、SQL 管理者パスワードは `FabricHandsOn2026!` を構築時に明示指定します。ご自身の端末から接続できるよう、グローバル IP と Entra ID 管理者も同時に登録します。

```powershell
$myIp = (Invoke-WebRequest ifconfig.me/ip -UseBasicParsing).Content.Trim()
$myId = az ad signed-in-user show --query id -o tsv
$myUpn = az ad signed-in-user show --query userPrincipalName -o tsv
$sqlAdminPasswordPlain = 'FabricHandsOn2026!'
az deployment group create `
  -g rg-fabric-handson `
  -n main `
  -f infra/main.bicep `
  -p clientIpAddress=$myIp sqlAadAdminObjectId=$myId sqlAadAdminLogin=$myUpn sqlAdminPassword=$sqlAdminPasswordPlain `
  --query "properties.outputs"
```

> デプロイ名 `-n main` は、次の手順のスクリプトが出力を読み取るために使用します。変更した場合は手順 5 で `-DeploymentName <名前>` を指定してください。

### 手順 5. サンプルデータを投入する

次のコマンドを実行してください。PowerShell スクリプトが SQL 認証で SQL Database に接続し、スキーマ作成とデータ投入を行います。

```powershell
pwsh ./scripts/seed-sql.ps1 `
  -ResourceGroupName rg-fabric-handson `
  -SqlAdminLogin sqladmin `
  -SqlAdminPassword "FabricHandsOn2026!"
```

> Entra ID 接続で投入したい場合は、`-UseEntraAuth` を指定します（手順 4 で Entra ID 管理者を登録済みの場合）。

---

## 作成されるもの

| リソース | 内容 |
| --- | --- |
| Azure SQL Server / Database (`HandsonSalesDB`) | ハンズオンで使用する販売管理データベース。次の手順でサンプルデータを投入 |

> データベースの SKU は **S3** を既定にしています。Fabric ミラーリングの初期スナップショット取り込みを安定して動かすためです（S0 では初回同期が進まない事象を確認済み）。コストを抑えたい場合はデプロイ後に SKU を下げられますが、ミラーリング検証中は S3 以上を推奨します。

投入されるサンプルデータ（販売管理・9 テーブル）:

| テーブル名 | 内容 | 件数 | 主キー |
| --- | --- | ---: | --- |
| `Todofuken`   | 都道府県マスタ   | 47    | 都道府県 |
| `Shohinkubun` | 商品区分マスタ   | 8     | 区分コード |
| `Unsogaisha`  | 運送会社マスタ   | 3     | 運送コード |
| `Siiresaki`   | 仕入先マスタ     | 54    | 仕入先コード |
| `Shain`       | 社員マスタ       | 9     | 社員コード |
| `Tokuisaki`   | 得意先マスタ     | 51    | 得意先コード |
| `Shohin`      | 商品マスタ       | 123   | 商品コード |
| `Juchu`       | 受注（ファクト） | 305   | 受注コード |
| `Juchumeisai` | 受注明細（ファクト） | 1,981 | 受注コード + 商品コード |

> 列名は既存ハンズオン資料に合わせて日本語のままにしています（例: `[受注コード]`, `[単価]`）。全テーブルに主キーを設定済みで、**Fabric ミラーリングの前提要件（主キー必須）** を満たします。

---

## 準備ができたことの確認

手順 5 の実行後、次のような件数が表示されれば成功です。

```json
{
  "Todofuken": 47,
  "Shohinkubun": 8,
  "Unsogaisha": 3,
  "Siiresaki": 54,
  "Shain": 9,
  "Tokuisaki": 51,
  "Shohin": 123,
  "Juchu": 305,
  "Juchumeisai": 1981
}
```

手順 4 のコマンドをそのまま使った場合は、SQL Server Management Studio または Azure Data Studio から、**Microsoft Entra ID（多要素認証）** または SQL 認証（`sqladmin`）で `<サーバー名>.database.windows.net` に接続できます。接続後、次のクエリで件数を確認できます。

```sql
SELECT 'Juchu' AS TableName, COUNT(*) AS Rows FROM dbo.Juchu
UNION ALL SELECT 'Juchumeisai', COUNT(*) FROM dbo.Juchumeisai
UNION ALL SELECT 'Shohin', COUNT(*) FROM dbo.Shohin;
```

---

## 次のステップ: Fabric でミラーリングを設定する

1. Fabric ワークスペースを開く
2. **[新規] → [ミラーリングされた Azure SQL Database]** を選択
3. 接続情報を入力
   - サーバー: 手順 4 の出力 `sqlServerFqdn`（例: `sql-fabsql-xxxx.database.windows.net`）
   - データベース: `HandsonSalesDB`
   - 認証: SQL 認証（`sqladmin` / `FabricHandsOn2026!`）または Entra ID
4. ミラーリングするテーブルを選択して開始

数分で OneLake 上に Delta テーブルとして複製され、以降のデータフロー Gen2 / ウェアハウス / Power BI / Data Agent の手順に接続できます。

---

## 後片付け

ハンズオン終了後、作成したリソースをまとめて削除する場合は、リソースグループごと削除してください。

```powershell
az group delete -n rg-fabric-handson --yes --no-wait
```

---

## うまくいかないときは

| 症状 | 対処 |
| --- | --- |
| サインインできない | `az login` を再実行してください。 |
| サブスクリプションが違う | `az account set --subscription "<名前または ID>"` で切り替えてください。 |
| ご自身の端末から SQL に接続できない | 手順 4 のコマンドで `clientIpAddress` を指定して再実行してください。 |
| `myIp: The term 'myIp' is not recognized` と表示された | 変数名の先頭に `$` が必要です。`$myIp = ...` と入力してからデプロイを再実行してください。 |
| `SQL authentication requires -SqlAdminPassword` と表示された | 手順 4 で使った SQL 管理者パスワードを `-SqlAdminPassword` に渡してください。 |
| 日本語が文字化けする | スクリプトは UTF-8 で SQL を読み込みます。ファイルの文字コードを変更しないでください。 |
| 途中で処理が失敗した | もう一度手順 4 と手順 5 を実行してください。作成済みのリソースはそのまま再利用されます。 |

> `FabricHandsOn2026!` はハンズオン専用の固定パスワードです。本番では固定値を使わず、Key Vault などで安全に管理してください。
