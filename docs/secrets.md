# 秘密の一覧

秘密は2種類ある。

- **手動で管理する秘密**: Terraform を動かすために必要なもの。Bitwarden を正本とし、GitHub の Environment Secrets に一度だけ登録する。
- **自動で発行する秘密**: platform が Terraform で発行し、各プロジェクトのリポジトリに書き込むもの。人間が触ることはない。

## 前提: 発行したトークンは tfstate に残る

Terraform で発行したトークンの値は tfstate に平文で入る。これは受け入れたうえで、state の置き場所（`platform-tfstate`）を別の Cloudflare アカウント（platform アカウント）に置いて守る（経緯は [decisions](decisions.md)）。

## アカウントごとの鍵の分け方

- **platform アカウントの鍵**: `platform-tfstate` 用の R2 キーだけ。platform の Environments 以外には置かない。
- **メインアカウントの鍵**: それ以外すべて。メインアカウントだけに効くように作り、platform アカウントには届かないようにする。

## 手動で管理する秘密

### Environment `platform-apply`（apply 用。強い権限）

| Secret 名 | 中身 | 権限 |
| --- | --- | --- |
| `TERRAFORM_CLOUDFLARE_API_TOKEN` | ブートストラップ用 Cloudflare トークン（メインアカウントのみ） | API トークンの編集（トークン発行用）、R2 の編集、ゾーン・DNS の編集、Access の編集など、platform で扱うもの全部 |
| `TFSTATE_R2_ACCESS_KEY_ID` / `TFSTATE_R2_SECRET_ACCESS_KEY` | `platform-tfstate` 用の R2 キー（platform アカウント） | `platform-tfstate` の読み書き |
| `GH_ADMIN_TOKEN` | GitHub の fine-grained PAT（Repository access: All repositories） | Administration（Read and write）、Environments（Read and write）、Secrets（Read and write）、Variables（Read and write）、Metadata（Read-only）。Contents は付けない |

### Environment `platform-plan`（plan 用。読み取り専用）

| Secret 名 | 中身 | 権限 |
| --- | --- | --- |
| `TERRAFORM_CLOUDFLARE_API_TOKEN` | 読み取り専用 Cloudflare トークン（メインアカウントのみ） | platform で扱うものの読み取りのみ |
| `TFSTATE_R2_ACCESS_KEY_ID` / `TFSTATE_R2_SECRET_ACCESS_KEY` | `platform-tfstate` 用の R2 キー（platform アカウント） | `platform-tfstate` の読み取りのみ（plan は `-lock=false` で実行する） |
| `GH_READ_TOKEN` | GitHub の fine-grained PAT（Repository access: All repositories） | 管理対象リポジトリの読み取りのみ。Administration、Environments、Secrets、Variables、Metadata をすべて Read-only（plan でリポジトリ・ruleset・Environment・Secrets の状態を読むため） |

`GH_ADMIN_TOKEN` の補足:

- Repository access を All repositories にするのは、新しいリポジトリを作るため。
- Environments の権限は、プロジェクトのリポジトリに main 限定の Environment を作り、そこにプロジェクト用トークンを書き込むために付ける。リポジトリ全体の Actions Secrets に置くと、main 以外のブランチのワークフローからも読めてしまうため。
- Contents の権限は付けない。各プロジェクトにファイルを配るようになったら追加する。

Secret の名前は、プロジェクトと同じ付け方にそろえている（[Secret の名前の付け方](#secret-の名前の付け方)）。`platform-plan` と `platform-apply` で同じ名前を使い、どちらの Environment かで権限が変わる。GitHub の PAT（`GH_ADMIN_TOKEN` / `GH_READ_TOKEN`）は、権限が違うことが名前から分かるよう、別の名前のままにしている。

plan 用を読み取り専用に分けておけば、万一 PR のコードが悪さをしても、トークンの新規発行やリソースの削除まではできない。ただし state は読めてしまう（＝プロジェクト用トークンは見える）ので、plan 前の差分確認は省略しない。

### リポジトリの Variables

秘密ではないが、コードに直接書かない値。両方のワークフローで使う。

| Variable 名 | 中身 | ワークフローでの使い方 |
| --- | --- | --- |
| `CLOUDFLARE_ACCOUNT_ID` | メインアカウントのアカウント ID | `TF_VAR_cloudflare_account_id` として Terraform に渡す |
| `PLATFORM_ACCOUNT_ID` | platform アカウントのアカウント ID | `AWS_ENDPOINT_URL_S3=https://<ID>.r2.cloudflarestorage.com` として backend の接続先に使う |

### 個人情報を含む変数

Access ポリシーで許可するメールアドレスなどは、コードに書かずに **リポジトリの Secrets** から渡す。

| Secret 名 | 中身 | Terraform の変数 |
| --- | --- | --- |
| `ACCESS_OWNER_EMAIL` | 共有の Access ポリシー「オーナーのみ」で許可するメールアドレス（1つ。そのままの文字列で） | `access_owner_email`（ワークフローが `TF_VAR_access_owner_email` で渡す） |

- 鍵ではない（漏れても権限は増えない）ので、Environment ではなくリポジトリの Secrets に置き、1回の登録で plan と apply の両方から使う。鍵は今までどおり Environment に置く。
- 値を1つの文字列にしているのは、GitHub が Secret の値と完全に一致する文字列をログで自動的に伏せるため。JSON の配列にすると、配列全体しか伏せられない。
- 許可するアドレスを増やしたくなったら、Secret と変数を1つずつ足す。
- Terraform 側では `sensitive = true` を付けた変数として受け取る。こうすると plan の出力でも伏せ字になる。
- それでも、`cloudflare_account_token` の `creator_email_at_creation` のように、provider が値として返すメールアドレスは plan に出る。plan のワークフローは、PR にコメントする前に `ACCESS_OWNER_EMAIL` の値を `(redacted)` に置き換える。

## 自動で発行する秘密（プロジェクトごと）

platform がプロジェクトのリポジトリの Environment（main ブランチ限定。既定の名前は `production`）に書き込む Secrets:

| Secret 名 | 中身 |
| --- | --- |
| `TFSTATE_R2_ACCESS_KEY_ID` / `TFSTATE_R2_SECRET_ACCESS_KEY` | `<project>-tfstate` だけを読み書きできる R2 キー（Terraform の backend 用。Terraform を持つプロジェクトだけ） |
| `<NAME>_CLOUDFLARE_API_TOKEN` | `api_tokens` に書いた、用途ごとの Cloudflare トークン（最小権限）。例: `TERRAFORM_CLOUDFLARE_API_TOKEN`（plan / apply）、`DEPLOY_CLOUDFLARE_API_TOKEN`（wrangler deploy） |
| `<NAME>_R2_ACCESS_KEY_ID` / `<NAME>_R2_SECRET_ACCESS_KEY` | `r2_keys` に書いたアプリ用バケットだけを読み書き（または読み取り）できる R2 キー（[decisions](decisions.md#15-アプリ用バケットのキーは-platform-で発行する)） |

`<NAME>` は名前を大文字にしたもの。

### Secret の名前の付け方

- `<用途>_<サービス>_<種類>` にする（例: `TFSTATE_R2_ACCESS_KEY_ID`、`DEPLOY_CLOUDFLARE_API_TOKEN`）。名前を見れば、何に使う鍵か分かるようにする。
- ツールが読む環境変数の名前（`AWS_ACCESS_KEY_ID`、`CLOUDFLARE_API_TOKEN` など）は、Secret の名前にしない。ワークフローで読み替える。

  ```yaml
  env:
    AWS_ACCESS_KEY_ID: ${{ secrets.TFSTATE_R2_ACCESS_KEY_ID }}
    AWS_SECRET_ACCESS_KEY: ${{ secrets.TFSTATE_R2_SECRET_ACCESS_KEY }}
    CLOUDFLARE_API_TOKEN: ${{ secrets.TERRAFORM_CLOUDFLARE_API_TOKEN }}
  ```

- 接頭辞は `TF_` ではなく `TERRAFORM_` にする。`TF_VAR_` や `TF_LOG` など、Terraform が読む環境変数と紛らわしいため。

アカウント ID のような秘密でない値は、Secrets ではなく Variables として書き込む。

どれもメインアカウントのアカウントトークン（`cloudflare_account_token`）として発行する。トークンを作れる権限は渡さない（詳細は [architecture](architecture.md#プロジェクト用トークンのルール)）。

## Cloudflare のログイン

メインアカウントと platform アカウントは同じユーザーでログインして管理する。2段階認証を必ず有効にする。ここが破られると両方のアカウントに届くので、最後の砦になる。

## ローテーション

- 自動発行のトークン: 有効期限は付けない。期限切れで CI が止まるのを避けるため。鍵は main 限定の Environment と platform の state にしか置かず、人が扱わないので、期限より置き場所の制限とレビューで守る。
  - 漏れた疑いがあるときや作り直したいときは、`token_rotation` を上げる PR を作る。マージすると、鍵が作り直され、Secrets も新しい値で更新される（`replace_triggered_by`）。古いトークンは apply で削除される。
    - `<project>_cloudflare`（`cloudflare-credentials`）の `token_rotation`: `api_tokens` のトークンと `r2_keys` のキーをすべて作り直す
    - `<project>_tfstate`（`cloudflare-tfstate`）の `token_rotation`: tfstate 用の R2 キーを作り直す
- 手動管理の秘密: 作り直したら Bitwarden と GitHub の Environment Secrets の両方を更新する。
