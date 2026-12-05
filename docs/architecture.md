# 全体構成

## 2層構成

```
┌──────────────────────────────────────────────┐
│ platform リポジトリ（このリポジトリ）          │
│  - アカウント共有: ゾーン、Access IdP/共有ポリシー │
│  - プロジェクトの土台を発行                     │
│  - state は platform アカウントに置く            │
└──────────────────────┬───────────────────────┘
                       │ プロジェクトごとに作成・発行
                       ▼
┌──────────────────────────────────────────────┐
│ 各プロジェクトのリポジトリ（例: example-app）    │
│  - アプリ固有: Worker、D1、KV、R2、Access アプリ等 │
│  - 自分の CI で terraform apply                 │
│  - state はメインアカウントに置く                │
└──────────────────────────────────────────────┘
```

## Cloudflare アカウントは2つ使う

| アカウント | 中身 | このアカウントの鍵を持つもの |
| --- | --- | --- |
| メインアカウント | ゾーン、Access、各プロジェクトのリソース、`<project>-tfstate` バケット | platform の CI、各プロジェクトの CI |
| platform アカウント | `platform-tfstate` バケットだけ | platform の CI だけ |

鍵の持ち方で見ると、次のようになる。

- **platform の CI**: 両方のアカウントの鍵を持つ。platform アカウントの R2 キー（`platform-tfstate` を読み書きする）と、メインアカウントの強いトークン（トークンの発行もできる）。いちばん強い権限を持つので、[workflow](workflow.md) の手順で守る。
- **各プロジェクトの CI**: メインアカウントの鍵だけを持つ。platform アカウントの鍵は持たないので、どんな権限の組み合わせでも `platform-tfstate` には届かない。

アカウント自体が他のアカウントに対して権限を持つことはない。権限を持つのは、それぞれのアカウントで発行した鍵だけ。

アカウントを分ける理由: platform の state には全プロジェクトのトークン値が入っている。メインアカウントに置くと、R2 の Admin 権限や Worker のバインディングを使えるプロジェクトから読めてしまう（経緯は [decisions](decisions.md)）。

platform アカウントは Terraform で管理しない。中身は手動で作った `platform-tfstate` バケットと、それを読み書きする R2 キーだけにする。

### 分け方の基準

- **platform に置く**: 複数のプロジェクトにまたがるもの、プロジェクトを始める前に必要なもの
- **各プロジェクトに置く**: コードと一緒に変わるもの

Cloudflare Access は、ログイン方法（IdP）、チームドメイン、使い回すポリシー（例: 「家族だけ許可」）を platform に置く。Access アプリケーション（どのホスト名を守るか）とアプリ専用のポリシーは各プロジェクトに置く。

- 共有のポリシーは `access.tf` に置く。今あるのは「オーナーのみ」（`cloudflare_zero_trust_access_policy.owner`）。許可するメールアドレスはリポジトリの Secret `ACCESS_OWNER_EMAIL` から渡す（[secrets](secrets.md#個人情報を含む変数)）
- プロジェクトには、ポリシーの ID を `github-repository` モジュールの `environment_variables` で Environment の Variable として渡す（例: `ACCESS_OWNER_POLICY_ID`）。プロジェクトの Access アプリケーションは、その ID を `policies` に書いて参照する
- Access アプリケーションを作るプロジェクトには、`Access: Apps Write` だけを渡す。`Access: Apps and Policies Write` や `Access: Policies Write` を渡すと、共有のポリシー（許可するメールアドレス）を書き換えられてしまう。アプリケーションの作成・更新は `Access: Apps Write` だけでできる（API リファレンスの Accepted Permissions）

## プロジェクト1つあたりに platform が作るもの

プロジェクトは、必要なモジュールを選んで `projects.tf` に追加して作る。GitHub と Cloudflare で別のモジュールに分けているので、GitHub だけで完結するプロジェクトは Cloudflare のリソースを持たない（[decisions](decisions.md#16-github-と-cloudflare-でモジュールを分ける)）。Cloudflare も、tfstate と鍵で別のモジュールに分けているので、Terraform を持たないプロジェクト（wrangler だけでデプロイするものなど）は tfstate 用バケットを持たない（[decisions](decisions.md#18-cloudflare-のモジュールを-tfstate-と鍵で分ける)）。

| モジュール | 作るもの | 使うプロジェクト |
| --- | --- | --- |
| `modules/github-repository` | リポジトリ、ブランチ保護、Environment と、その Secrets / Variables | ほぼすべて |
| `modules/cloudflare-tfstate` | tfstate 用バケットと、そのバケットだけに届く R2 キー | Terraform を持つものだけ |
| `modules/cloudflare-credentials` | プロジェクト用の鍵（用途ごとの Cloudflare API トークン、アプリ用バケットの R2 キー） | Cloudflare を使うものだけ |

`cloudflare-tfstate` と `cloudflare-credentials` は鍵を作るだけで、GitHub には書き込まない。発行した鍵は output の `environment_secrets`（と `environment_variables`）で返すので、root で `github-repository` に渡して Environment に書き込む。

```hcl
module "example_app_github" {
  source      = "./modules/github-repository"
  name        = "example-app"
  description = "..."

  environment_secrets = merge(
    module.example_app_tfstate.environment_secrets,
    module.example_app_cloudflare.environment_secrets,
  )
  environment_variables = merge(
    module.example_app_tfstate.environment_variables,
    module.example_app_cloudflare.environment_variables,
    {
      ACCESS_OWNER_POLICY_ID = cloudflare_zero_trust_access_policy.owner.id # 必要なときだけ
    },
  )
}

# プロジェクトが Terraform を持つときだけ
module "example_app_tfstate" {
  source                = "./modules/cloudflare-tfstate"
  name                  = "example-app"
  cloudflare_account_id = var.cloudflare_account_id
}

module "example_app_cloudflare" {
  source                = "./modules/cloudflare-credentials"
  name                  = "example-app"
  cloudflare_account_id = var.cloudflare_account_id

  # Cloudflare API トークン（名前 => 権限。権限グループの名前で書く）。
  # 用途ごとに分け、それぞれ必要な権限だけを付ける。Environment に <NAME>_CLOUDFLARE_API_TOKEN として書き込まれる
  api_tokens = {
    terraform = { account = ["D1 Write"] }
    deploy = {
      account = ["Workers Scripts Write"]
      zones   = { "example.com" = ["Zone Read", "DNS Write", "Workers Routes Write"] }
    }
  }

  # アプリ用バケット専用の R2 キー（名前 => 設定）。Environment に <NAME>_R2_* として書き込まれる
  r2_keys = {
    backup = { bucket = "example-app-data", access = "write" }
  }

  # トークンは無期限。作り直すときに上げる
  token_rotation = 0
}

# Terraform を持たず、wrangler だけでデプロイするプロジェクト
module "example_site_github" {
  source      = "./modules/github-repository"
  name        = "example-site"
  description = "..."

  environment_secrets   = module.example_site_cloudflare.environment_secrets
  environment_variables = module.example_site_cloudflare.environment_variables
}

module "example_site_cloudflare" {
  source                = "./modules/cloudflare-credentials"
  name                  = "example-site"
  cloudflare_account_id = var.cloudflare_account_id

  api_tokens = {
    deploy = { account = ["Workers Scripts Write"] }
  }
}

# GitHub だけで完結するプロジェクト
module "example_cli_github" {
  source      = "./modules/github-repository"
  name        = "example-cli"
  description = "..."
}
```

- module のラベルは `<project>_github` / `<project>_tfstate` / `<project>_cloudflare` にする（`<project>_cloudflare` が `cloudflare-credentials`）。
- `cloudflare-tfstate` と `cloudflare-credentials` の output は、同じプロジェクトの `github-repository` にだけ渡す（ほかのプロジェクトに渡さない）。両方を使うときは `merge()` でまとめて渡す（名前はぶつからない）。
- 鍵は、リポジトリ全体の Actions Secrets ではなく、Environment（既定の名前は `production`）に書き込む。Environment は main ブランチのワークフローからしか使えないようにするので、PR のブランチや AI が push したブランチのワークフローからは鍵を読めない。
- `cloudflare-tfstate` と `cloudflare-credentials` から Environment に書き込まれる Secrets と Variables:

  | 種類 | 名前 | 中身 |
  | --- | --- | --- |
  | Secret | `TFSTATE_R2_ACCESS_KEY_ID` / `TFSTATE_R2_SECRET_ACCESS_KEY` | `<name>-tfstate` だけを読み書きできる R2 キー（`cloudflare-tfstate`） |
  | Secret | `<NAME>_CLOUDFLARE_API_TOKEN` | `api_tokens` に書いた権限を持つトークン（例: `TERRAFORM_CLOUDFLARE_API_TOKEN`、`DEPLOY_CLOUDFLARE_API_TOKEN`） |
  | Secret | `<NAME>_R2_ACCESS_KEY_ID` / `<NAME>_R2_SECRET_ACCESS_KEY` | `r2_keys` に書いたアプリ用バケットだけに届く R2 キー |

  `<NAME>` は名前を大文字にしたもの。名前の付け方は [secrets](secrets.md#secret-の名前の付け方)。
  | Variable | `CLOUDFLARE_ACCOUNT_ID` | メインアカウントのアカウント ID（両方のモジュールが同じ値を返す） |

- トークンを作れる権限などを `api_tokens` に書くと、plan がエラーになる（`modules/cloudflare-credentials/tokens.tf` の precondition）。

`github-repository` が作るもの:

| リソース | 内容 |
| --- | --- |
| GitHub リポジトリ | `archive_on_destroy = true` と `prevent_destroy` を必ず付ける |
| ブランチ保護 | main への直接 push 禁止、マージに1件以上の承認。`required_status_checks` に書いた CI のジョブ（GitHub Actions のチェック）の成功。管理者（本人）は PR のマージに限って承認なしでマージできる |
| GitHub Environment | main ブランチ限定。`environment_secrets` / `environment_variables` で渡した値を書き込む |

`cloudflare-tfstate` が作るもの:

| リソース | 内容 |
| --- | --- |
| R2 バケット `<name>-tfstate` | そのプロジェクトの tfstate 専用 |
| R2 用トークン | `<name>-tfstate` バケットだけを読み書きできる |

`cloudflare-credentials` が作るもの:

| リソース | 内容 |
| --- | --- |
| Cloudflare API トークン（`api_tokens`） | 用途ごとに1つ。そのプロジェクトのリソースだけを触れる最小権限 |
| アプリ用バケットの R2 キー（`r2_keys`） | 指定したアプリ用バケットのオブジェクトだけを読み書き（または読み取り）できる。広い権限のトークンを渡したくないジョブ用（[decisions](decisions.md#15-アプリ用バケットのキーは-platform-で発行する)） |

### R2 バケットの作り分け

| バケット | 誰が作るか | 置き場所 |
| --- | --- | --- |
| `platform-tfstate` | 手動 | platform アカウント |
| `<project>-tfstate`（各プロジェクトの state） | platform | メインアカウント |
| アプリ用のバケット（アプリのロジックが使うもの） | 各プロジェクト | メインアカウント |

- アプリ用のバケットは、Worker や D1 と同じくプロジェクト側の Terraform で作る。必要なプロジェクトには R2 の Admin 権限を渡す（[decisions](decisions.md#10-r2-バケットの作り分け)）。
- 外部の依存が動く定期実行などに、アプリ用バケットへのアクセスだけを渡したいときは、Terraform 用のトークンを流用せず、`r2_keys` でそのバケット専用の R2 キーを発行する。バケットはプロジェクト側で先に作っておく（[decisions](decisions.md#15-アプリ用バケットのキーは-platform-で発行する)）。
- R2 の Admin 権限やバインディングを使えば、他のプロジェクトのバケットにも届いてしまう。これは受け入れたうえで、Worker のバインディングは自分のプロジェクトのリソースだけに向けるルールと、plan の確認で守る（[decisions](decisions.md#11-プロジェクト同士はバインディングで筒抜けになることを受け入れる)）。

R2 の S3 認証情報は Cloudflare API トークンから作れる。Access Key ID がトークンの ID、Secret Access Key がトークン値の SHA-256 ハッシュになる。そのため、Terraform の `sha256()` で変換して Secrets に書き込む。

### プロジェクト用トークンのルール

- **メインアカウントのアカウントトークン（`cloudflare_account_token`）として発行する。** ユーザートークンは設定次第で複数のアカウントにまたがるので使わない。
- **トークンを作れる権限は渡さない。** `API Tokens Edit`（User）、`Account API Tokens Edit`、メンバー管理、アカウント設定の編集権限など、権限を広げられるものはプロジェクトに渡さない。
- **R2 の Admin 権限（`Workers R2 Storage Write`）は、アプリ用のバケットを作るプロジェクトにだけ渡す。** アカウント内の全バケットに効くので、必要のないプロジェクトには渡さない。

### プロジェクト側の state に強い秘密を置かない

Worker をデプロイできるプロジェクトは、バインディング経由で同じアカウント内のどのバケットにも届く（[decisions](decisions.md#11-プロジェクト同士はバインディングで筒抜けになることを受け入れる)）。つまり、他のプロジェクトの state は読まれうる。そのため、強い秘密は platform で作って渡す。プロジェクト側の Terraform では次のものを作らない。

- Cloudflare の API トークン
- Access のサービストークン
- Worker 用のシークレット
- `random_password` などで生成するパスワードや鍵

## tfstate の置き場所

| バケット | アカウント | 用途 | 作り方 |
| --- | --- | --- | --- |
| `platform-tfstate` | platform アカウント | platform 自身の state | 手動で作る。Terraform では管理しない |
| `<project>-tfstate` | メインアカウント | 各プロジェクトの state | platform が作る |

- platform の state には全プロジェクトのトークン値が平文で入る。そのため `platform-tfstate` は別アカウントに置き、platform の CI 以外から触れないようにする。
- プロジェクトの state をバケットごとに分ける理由: R2 の通常のトークンはバケット単位でしか権限を絞れない。各プロジェクトの CI が、state 用の R2 キーで他のプロジェクトの state を読めないようにする。ただし、R2 の Admin 権限や Worker のバインディング経由では届くので、完全な分離ではない（[decisions](decisions.md#11-プロジェクト同士はバインディングで筒抜けになることを受け入れる)）。
- ロックは S3 backend の `use_lockfile = true` を使う（R2 の条件付き書き込みで動く）。

backend の具体的な設定は、Terraform のコード（`backend` ブロック）を正とする。

## Provider

- `cloudflare/cloudflare`（トークン系のリソースは過去に破壊的変更があったので、新しめの版を使う）
- `integrations/github`
