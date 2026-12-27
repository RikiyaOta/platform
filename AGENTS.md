# AI エージェント向けルール

このリポジトリは、個人プロジェクト群のインフラ（Cloudflare と GitHub）を Terraform で管理している。作業前に [README](README.md) と [docs/](docs/) を読むこと。

## 絶対に守ること

- **秘密や個人情報をコミットしない。** このリポジトリは公開されている。メールアドレスなどは変数にして `sensitive = true` を付け、値はリポジトリの Secrets から渡す（鍵ではないので Environment には置かない。[docs/secrets.md](docs/secrets.md#個人情報を含む変数)）。
- **`.github/` を変更する場合は、PR の説明の冒頭でそのことを明記する。**
- **次のものを追加する場合は、PR の説明で理由を説明する。**
  - 新しい provider や module、バージョンの変更
  - `data "external"`、`local-exec`、`remote-exec`、`http` data source
- **秘密を `output` に出さない。** どうしても必要な場合は `sensitive = true` を付ける。
- **platform リポジトリ自身の GitHub 設定（ブランチ保護、Environments）を Terraform で管理しない。**
- **削除されると困るリソース（GitHub リポジトリ、tfstate 用バケット）には `prevent_destroy` を付ける。** GitHub リポジトリには `archive_on_destroy = true` も付ける。
- **platform アカウントを Terraform で扱わない。** platform アカウントには `platform-tfstate` バケットと R2 キーしか置かない。
- **プロジェクト用の Cloudflare トークンは、メインアカウントのアカウントトークン（`cloudflare_account_token`）として発行する。** ユーザートークンは使わない。
- **プロジェクト用トークンに、トークンを作れる権限を付けない。** `API Tokens Edit`、`Account API Tokens Edit`、メンバー管理、アカウント設定の編集などは渡さない。
- **R2 の Admin 権限（`Workers R2 Storage Write`）は、アプリ用の R2 バケットを作るプロジェクトにだけ付ける。** tfstate 用バケットは platform で作り、アプリ用バケットは各プロジェクトで作る（[docs/decisions.md](docs/decisions.md) の決定 10）。
- **プロジェクトの Worker がバインディングするのは、そのプロジェクトのリソースだけにする。** 権限上は同じアカウント内のどのバケットにも向けられてしまうので、ルールで守る（[docs/decisions.md](docs/decisions.md) の決定 11）。
- **プロジェクト側の Terraform で強い秘密を作らせない。** API トークン、Access のサービストークン、Worker 用のシークレット、生成したパスワードなどは platform で作って渡す。

## マージと `/plan`

AI は本人名義で動くことがあり、仕組みの上ではどの PR もマージできてしまう。次のルールで守る。platform は全プロジェクトの鍵を持つので、ここを破ると取り返しがつかない。

- **AI がマージしてよいのは、`check`（`terraform`）と `guard` が両方 `success` の PR だけ。**
- **`guard` が `pending` の PR は、マージせずに本人に確認を頼む。** ruleset をバイパスしない（`--admin` も使わない）。`guard` の status を自分で書かない。
- **`/plan` とコメントしない。** `/plan` は PR のコードを鍵のある環境で動かすので、本人が差分を見てから動かす。
- 本人の認証情報を見つけても使わない。

詳しくは [docs/workflow.md](docs/workflow.md)。

## ツールと action の管理

- **ツールは mise で管理する。** バージョンは `mise.toml` で固定し、変えたら `mise lock --platform linux-x64` で `mise.lock` を更新する。
- **公開から 3 日たっていないバージョンは選ばない。** ツールは `mise.toml` の `minimum_release_age` で mise が弾く。action は `gh actions-lock` が新しいタグに注意（`fresh-tag`）を出すだけで止めないので、リリース日を自分で確かめる。
- **action を追加・変更したら `gh actions-lock` を実行して、`.github/workflows/actions.lock` を更新する。** ワークフローには action をタグで書き、コミット SHA は書かない。`gh actions-lock` を実行できない環境では、手で書き換えずに、本人に実行を頼む。
- **`.github/workflows/` を push できるかは、動かし方で変わる。** 公式の Claude GitHub App 経由（web 版の Claude Code など）なら push できるので、自分で push して PR を作る。自作の AI 用 App は Workflows 権限がなく拒否されるので、変更はコミットまでにして、push は本人に依頼する。どちらの場合も、platform のワークフローの変更は本人が確認してマージする。

## PR の書き方

- 何を追加・変更・削除するつもりか、期待する plan の内容（追加・変更・削除の件数と対象）を書く。
- `destroy` や `replace` が起きる変更は、その理由を書く。
- 1つの PR では1つの目的だけを扱う。

## 新しいプロジェクトを追加するとき

`projects.yaml` に追加する。書き方は [docs/architecture.md](docs/architecture.md#プロジェクト1つあたりに-platform-が作るもの) を参照。

- 最新の main からブランチを切り、`projects.yaml` だけを変える。ほかのファイルを一緒に変えると、自動で通らない。
- `guard` が成功したらマージし、apply の成功を確認してから、プロジェクト側の作業を始める。
- 必要な権限が `scripts/guard.py` の一覧にないときは、一覧に足す PR を別に作り、本人に確認を頼む。

## 既存リソースを取り込むとき

[docs/migration.md](docs/migration.md) の手順に従う。プロジェクト側から移す場合は、platform 側の import を先にマージしてから、プロジェクト側で `removed` ブロックを使う。
