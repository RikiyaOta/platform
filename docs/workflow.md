# PR から apply までの流れ

手元で terraform を実行せず、すべて GitHub Actions で行う。

変更は「自動で通す変更」と「人が確認する変更」に分かれる。経緯は [decisions](decisions.md#19-projectsyaml-だけの変更は人の確認なしで通す)。

## 自動で通す変更

次の条件をすべて満たす PR は、人の確認なしでマージしてよい。

- 変更したファイルが `projects.yaml` だけで、最新の main を取り込んでいる
- `projects.yaml` の内容が、決めた範囲に収まっている（`scripts/guard.py`）
  - 知らない項目がない
  - トークンの権限とゾーンが、`scripts/guard.py` の一覧にある
  - R2 キーのバケットが、そのプロジェクトのアプリ用バケットである
  - 既存のプロジェクトの公開範囲を変えない、必須の CI を減らさない
- plan に、削除・作り直しが含まれない

判定の流れ:

1. PR を作ると check が動く。成功すると、`.github/workflows/plan.yml` の `guard-*` のジョブが続けて動く（`workflow_run` トリガー）。
2. 条件を満たせば commit status `guard` が `success`、満たさなければ `pending` になる。理由は status の説明と、リンク先の実行結果に出る。
3. `check` と `guard` が両方成功したら、PR を作った AI がマージする。main への push で apply が動く。

鍵を使う前に人が見なくてもよいのは、PR のコードをいっさい動かさないため。`guard-*` のジョブは main にあるワークフローと Terraform のコードを使い、PR からは `projects.yaml`（ただのデータ）だけを取り込む。

`scripts/guard.py` の一覧に権限を足すのは、人が確認する変更になる。

## 人が確認する変更

自動で通す条件を満たさない PR はすべてこちら。`guard` は `pending` のままなので、確認が済んだら自分が ruleset をバイパスしてマージする。

1. **AI がコードを書いて PR を作る**
   - どの AI を使ってもよい。詳しくは [AI の動かし方](#ai-の動かし方)。
   - PR を作ると、check のワークフロー（`.github/workflows/check.yml`）が `terraform fmt`、`terraform init -backend=false -lockfile=readonly`、`terraform validate`、`tflint`（ルールは `.tflint.hcl`）を実行する。state や API には触らないので、Secrets も Environment も使わない。
2. **自分が差分を確認する**
   - 特に [plan 前に確認すること](#plan-前に確認すること) を見る。
3. **PR に `/plan` とコメントする**
   - `issue_comment` トリガーで plan のワークフローが動く。このトリガーは PR ブランチではなく main にあるワークフローを実行するので、PR でワークフローを書き換えられても影響しない。
   - ワークフローは次の場合に何もせず終了する:
     - コメントしたのが自分（`author_association == 'OWNER'`）でない
     - PR のブランチがフォークから来ている
   - plan ジョブは Environment `platform-plan` の Secrets を使う。plan には実行前の承認ステップを設けていないので、コメントするとすぐに動く（理由は [plan に承認ステップを設けない理由](#plan-に承認ステップを設けない理由)）。
4. **plan の結果を確認する**
   - 結果は PR にコメントされる。`destroy` や `replace` が出ていたら、必ず理由を確認する。
   - `/plan` から時間が経った場合や、別の PR を先にマージした場合は、マージ前にもう一度 `/plan` して、最新の状態で確認する（理由は [apply に承認ステップを設けない理由](#apply-に承認ステップを設けない理由)）。
5. **自分がマージする**
   - `guard` が `pending` なので、管理者のバイパスを使ってマージする。AI にはバイパスでのマージをさせない（AGENTS.md）。
6. **main への push で apply**
   - apply ジョブは Environment `platform-apply` の Secrets を使う。apply には実行前の承認ステップを設けていないので、マージするとすぐに動く（理由は [apply に承認ステップを設けない理由](#apply-に承認ステップを設けない理由)）。
   - apply は改めて plan してから実行する。マージ前の `/plan` で、最新の状態の plan を確認しておく。

## AI の動かし方

| 動かし方 | GitHub 上の名義 |
| --- | --- |
| web 版の Claude Code、claude.ai のチャット（公式の Claude GitHub App 経由） | 本人 |
| ターミナルの Claude Code（手元の `gh` や git の認証のまま） | 本人 |
| ターミナルの Claude Code（Docker Sandboxes の中）＋自作 App のトークン | 自作 App の bot |

- 普段は web 版（クラウド）を使う。platform でも使ってよい。
- 本人名義で動く AI は、仕組みの上では `/plan` とコメントすることも、ruleset をバイパスしてマージすることもできる。**人が確認する変更で AI を止めているのは、仕組みではなく AGENTS.md のルール**。強い鍵に届く場所なので、この弱さは受け入れたリスクとして覚えておく（[decisions](decisions.md#19-projectsyaml-だけの変更は人の確認なしで通す)）。
- 確実に分けたい作業では、Docker Sandboxes の中で自作 App のトークンだけを渡して動かす。自作 App はバイパスも `/plan` もできない。
- コミット一覧で作成者が「claude」と表示されても、push や PR 作成の名義とは関係ない。名義は push や PR の actor で確認する。

## plan に承認ステップを設けない理由

毎回のクリックを減らすため、plan では Environment の承認を省いている。それでも鍵は次の仕組みで守られる。

- `/plan` は自分（OWNER）のコメントでしか動かず、フォークの PR は plan しない。
- `platform-plan` の Secrets は main で動くワークフローにしか渡らない（PR でワークフローを書き換えても取り出せない）。
- plan 用の鍵は読み取り専用なので、トークンの発行やリソースの削除はできない。

ただし、plan でも `platform-tfstate` は読める（＝プロジェクト用トークンは見える）。そのため、`/plan` の前の差分確認は省略しない。

## apply に承認ステップを設けない理由

以前は `platform-apply` に required reviewers（自分）を設定していたが、外した。

- Environment の承認はジョブが始まる前に求められるので、承認の時点では、実際に適用される plan を見られない。見ないまま押すだけの確認になっていた。
- main への変更は PR 経由でしか入らず、マージ前に `guard` か `/plan` で確認している。承認が防いでいたものは少ない。

代わりに、`/plan` から時間が経った場合や、別の PR を先にマージした場合は、マージ前にもう一度 `/plan` して、最新の状態で確認する。

`platform-apply` の Secrets が main 以外から使えないのは、使えるブランチ（main のみ）の制限で守る。経緯は [decisions](decisions.md#13-apply-には承認ステップを設けない)。

## plan 前に確認すること

plan は PR のコードをある程度実行する（外部コマンドを実行する data source や、任意の provider が動く）。そのため、次のような変更がないかを plan 前に確認する。

- `.github/` 以下の変更（action を固定している `.github/workflows/actions.lock` を含む）
- `mise.toml`、`mise.lock` の変更（plan は PR 側の `mise.toml` と `mise.lock` でツールを入れるので、ここを書き換えると plan で動くツールを差し替えられる）
- 新しい provider や module の追加、バージョンの変更（`.terraform.lock.hcl` の変更）
- `data "external"`、`local-exec`、`remote-exec`、`http` data source の追加
- `output` に秘密を出していないか

## Environment の設定

| Environment | required reviewers | 使えるブランチ |
| --- | --- | --- |
| `platform-plan` | なし | main のみ（`issue_comment` と `workflow_run` は main で動くので問題ない） |
| `platform-apply` | なし | main のみ |

この設定は platform 自身では管理せず、手動で行う。

## 公開リポジトリとしてのルール

このリポジトリは公開されている（GitHub Free でも Environments を使うため）。

- 秘密や個人情報（メールアドレスなど）をコードに書かない。変数にして `sensitive = true` を付け、値は Secrets から渡す（鍵は Environment Secrets、鍵でない個人情報はリポジトリの Secrets）。
- plan の PR コメントでは、オーナーのメールアドレス（`ACCESS_OWNER_EMAIL`）を `(redacted)` に置き換える。Actions のログでは、GitHub が Secret の値を自動で伏せる。
- PR へのコメントや Actions のログも公開される。plan の出力に個人情報が出ないことを確認する。
- シークレットスキャン（push protection）を有効にしておく。
- フォークからの PR のコードは絶対に plan しない。
