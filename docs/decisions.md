# 設計判断

## 1. platform とプロジェクトの2層に分ける

- **決定**: アカウント共有のものとプロジェクトの土台は platform に、アプリ固有のリソースは各プロジェクトに置く。
- **理由**: プロジェクトごとにトークンを手動で発行し、tfstate 用バケットを手動で作っていた手間をなくしたい。全体像も把握しやすくしたい。一方で、コードと一緒に変わるリソースはアプリの近くにある方が扱いやすい。

## 2. Terraform を使い続け、トークンが state に残ることは受け入れる

- **決定**: OpenTofu（state を暗号化できる）には移行しない。発行したトークンの値が state に平文で入ることは受け入れ、state の置き場所を守る。
- **理由**: Terraform を使い続けたい。企業でも、state に秘密が入ることを受け入れて置き場所を厳重に守る運用は一般的。

## 3. tfstate 用バケットはプロジェクトごとに分ける

- **決定**: `platform-tfstate` と `<project>-tfstate` を分ける。
- **理由**:
  - 本当に分離が必要なのは、秘密が入っている `platform-tfstate` だけ。これは別アカウントに置くことで守る（[9](#9-platform-の-state-は別の-cloudflare-アカウントに置く)）。
  - プロジェクト同士の分離は完全ではない（下の「限界」）。それでもバケットを分けておけば、state 用の R2 キーが漏れたときの影響をそのプロジェクトだけに抑えられ、うっかり他のプロジェクトの state を触る事故も防げる。
  - バケットの作成は platform で自動化するので、分けても手間は増えない。
- **補足**: ロックは state ファイルごとなので、1つのバケットにまとめてもロックの問題はない。分ける理由はあくまで権限。
- **限界**: この分離が効くのは、state バケット用の R2 キーを使った直接のアクセスだけ。R2 の Admin 権限を持つプロジェクトや、Worker のバインディングを使うプロジェクトは、他のプロジェクトの state バケットにも届く。これは受け入れる（[10](#10-r2-バケットの作り分け)、[11](#11-プロジェクト同士はバインディングで筒抜けになることを受け入れる)）。

## 4. platform も GitHub Actions で apply する

- **決定**: 手元では terraform を実行せず、AI が PR を作り、自分が plan を確認してマージする。
- **理由**: 手元での作業を減らしたい。AI に任せやすくしたい。
- **対策**: 一番強い鍵を CI に置くことになるので、AI の書いたコードが鍵に触れる経路を塞ぐ（[workflow](workflow.md)）。

## 5. platform リポジトリは公開する

- **決定**: 公開リポジトリにする。
- **理由**: GitHub Free の非公開リポジトリでは Environments（環境ごとのシークレット、使えるブランチの制限）が使えず、どのブランチのワークフローからでも鍵を読めてしまう。公開リポジトリなら Environments と required reviewers が無料で使える。構成が見えても困らない。
- **対策**: 個人情報や秘密をコードやログに出さない。シークレットスキャンを有効にする。`/plan` はオーナーのコメントだけで動かし、フォークの PR は plan しない。

## 6. GitHub リポジトリも platform で管理する

- **決定**: プロジェクトのリポジトリ自体を platform で作る。
- **理由**: リポジトリが先にないと Secrets を書き込めない。プロジェクトを始めるときに、1つの PR で土台がすべて揃うようにしたい。
- **対策**: PAT がリポジトリを削除できる権限を持つので、`archive_on_destroy = true` と `prevent_destroy` を必ず付ける。

## 7. platform リポジトリ自身の設定は管理しない

- **決定**: platform 自身のブランチ保護や Environments は手動で設定する。
- **理由**: Terraform で管理すると、AI が保護を外す PR を出して、うっかりマージしてしまう経路ができる。

## 8. Cloudflare Access は共有部分だけ platform に置く

- **決定**: ログイン方法（IdP）、チームドメイン、使い回すポリシーは platform に、Access アプリケーションとアプリ専用のポリシーは各プロジェクトに置く。
- **理由**: Access アプリケーションは守るホスト名ごとに作るもので、プロジェクトに属する。

## 9. platform の state は別の Cloudflare アカウントに置く

- **決定**: `platform-tfstate` を、それ専用の Cloudflare アカウント（platform アカウント）に置く。platform アカウントは Terraform で管理せず、手動で作ったバケットと R2 キーだけを置く。
- **理由**: R2 のトークンでバケット単位に絞れるのはオブジェクトの読み書き権限だけで、バケットを作る Admin 権限はアカウント内の全バケットに効く。platform の state にはトークンの値が入っているので、同じアカウントに置くと、R2 の Admin 権限を持つプロジェクトが platform の state を読めて、実質的にすべての権限を持つことになる。権限の細かい組み合わせで防ぐより、アカウントという境界で切る方が確実。
- **対策**: プロジェクト用トークンは、メインアカウントのアカウントトークンとして発行し、platform アカウントに構造的に届かないようにする。Cloudflare のログインは2段階認証で守る。

## 10. R2 バケットの作り分け

- **決定**:
  - 各プロジェクトの tfstate 用バケット（`<project>-tfstate`）は platform が作る。置き場所はメインアカウント。
  - アプリのロジックが使うバケット（画像の保存先など）は、各プロジェクトが自分で作る。必要なプロジェクトには R2 の Admin 権限を渡してよい。
- **理由**:
  - tfstate 用バケットは、プロジェクトの Terraform を動かす前に必要なので、platform で用意するしかない。
  - アプリ用バケットは、Worker や D1 と同じくアプリの部品なので、アプリと一緒に管理する方が分かりやすい。
  - R2 の Admin 権限はアカウント内の全バケットに効くので、他のプロジェクトのバケットも見えるようになる。ただし、Worker のバインディング経由ではどのみち届くので（[11](#11-プロジェクト同士はバインディングで筒抜けになることを受け入れる)）、Admin 権限を渡しても増えるリスクは小さい。
- **プロジェクトの tfstate 用バケットを platform アカウントに置かない理由**: platform がそこでバケットを作ったり R2 キーを発行したりするには、platform アカウントを扱えるトークンを platform の CI に置く必要がある。そのトークンは `platform-tfstate` にも届くので、platform アカウントを Terraform で触らないことによる守りが崩れる。
- **検討した別案**: アプリ用も含めて R2 バケットはすべて platform で作り、プロジェクトには R2 の Admin 権限を渡さない案。一度はこの方針にしたが、バインディングの検証で中身へのアクセスは防げないと分かり、効果に対してアプリの部品が platform に分散するデメリットの方が大きいと判断した。

## 11. プロジェクト同士はバインディングで筒抜けになることを受け入れる

- **検証結果（2026-11-27、wrangler 4.168.0）**: `Workers Scripts:Edit` だけを持つアカウントトークンで検証した。
  - `wrangler r2 bucket list` は認証エラーになった（R2 の権限は持っていない）。
  - それでも、別のバケットをバインディングした Worker をデプロイでき、そのバケットのオブジェクトを読み出せた。
  - つまり、**Worker をデプロイできるトークンなら、同じアカウント内のどの R2 バケットでも読み書きできる。** D1 や KV のバインディングも同様と考えておく（未検証）。
- **決定**: これを受け入れる。メインアカウントの中では、プロジェクト同士の state やデータは互いに届きうる前提で運用する。
- **理由**: 本当に守る必要があるのは、全トークンが入った platform の state で、それは別アカウントに置くこと（[9](#9-platform-の-state-は別の-cloudflare-アカウントに置く)）で守れている。プロジェクト側の state には強い秘密を置かないので、漏れても被害はそのプロジェクトのデータの範囲で収まる。プロジェクトごとにアカウントを分けたり、プロジェクトの state を別アカウントに移したりする案もあったが、個人用の規模では手間に見合わない。
- **運用でのカバー**:
  - プロジェクトの Worker がバインディングするのは、自分のプロジェクトのリソースだけにする。
  - 各プロジェクトの plan を確認するときに、バインディング先が自分のリソースになっているかを見る。
  - 強い秘密（API トークン、Access のサービストークン、Worker 用のシークレット、生成したパスワードなど）はプロジェクト側の state に置かず、platform で作って渡す。
  - トークンを作れる権限（`API Tokens Edit`、`Account API Tokens Edit` など）は、プロジェクトに渡さない。これを持つと、自分で強いトークンを作れてしまう。

## 12. AI は自作の GitHub App で動かし、web 版の Claude Code は platform で使わない

> [19](#19-projectsyaml-だけの変更は人の確認なしで通す) で置き換えた。経緯として残す。

- **決定**: platform の作業をする AI は、Docker Sandboxes の中で、自作の GitHub App のトークンだけを渡して動かす。公式の Claude GitHub App は platform リポジトリにインストールしない。
- **理由**:
  - `/plan` の関門とマージの承認は、AI が自分とは別のアカウントで動くことを前提にしている（[4](#4-platform-も-github-actions-で-apply-する)）。
  - ターミナルの Claude Code は、手元の `gh` や git の認証を使うので本人名義になる。
  - web 版の Claude Code や claude.ai のチャットは、公式の Claude GitHub App を経由しても本人名義で push や PR 作成を行う。このリポジトリの記録でも、push、PR 作成、コメントの actor はすべて本人だった。
  - 公式 App の権限は自分では選べない。自作 App なら、必要なものだけに絞れる。Workflows を付けなければ、AI は `.github/workflows` も変更できない。
- **自作 App の権限**:
  - 付ける: Contents（Read and write）、Pull requests（Read and write）、Issues（Read and write）、Checks（Read-only）、Actions（Read-only）、Metadata（Read-only）
  - 付けない: Administration、Workflows、Environments、Secrets
  - Issues は Issue の作成やコメントのため、Checks と Actions は CI の結果やログを読むため。どれも読み取りかコメントまでで、ブランチ保護・ワークフロー・鍵には届かない。
  - Issues の書き込みがあると AI も PR にコメントできるが、`/plan` はオーナーのコメントでしか動かない（[workflow](workflow.md)）ので、AI が自分で plan を動かすことはできない。
- **他のプロジェクトでも使う**: この App は platform 以外のプロジェクトでも使う。AI の sandbox に本人のトークンを渡さないため。
- **補足**: GitHub Actions 上で動かす Claude（`@claude`）は公式 App の bot として動くが、AI が platform の Actions 上で動くことになるので、採用していない。

## 13. apply には承認ステップを設けない

- **決定**: Environment `platform-apply` の required reviewers を外し、マージすると apply がすぐに動くようにする。使えるブランチ（main のみ）の制限はそのまま残す。ワークフローは変えない。
- **理由**:
  - Environment の承認はジョブが始まる前に求められる。承認の時点では、実際に適用される plan を見て判断できない。
  - main への変更は PR 経由でしか入らず、マージ前に `/plan` で確認している。承認が防いでいるものは少ない。
- **代わりの運用**: `/plan` から時間が経った場合や、別の PR を先にマージした場合は、マージ前にもう一度 `/plan` して、最新の状態で確認する。
- **将来の選択肢**: 本当に適用前の確認が必要になったら、apply を2つのジョブに分ける方法がある。
  1. plan を作って保存するジョブ（`terraform plan -out` の結果を artifact として残す）
  2. 承認を求める Environment を使い、承認後に保存した plan をそのまま適用するジョブ（`terraform apply <plan ファイル>`）

  こうすれば、承認の時点で実際に適用される plan を見て判断できる。

  ただし、plan ファイルには秘密の値が平文で入る。公開リポジトリの artifact は他の人もダウンロードできるので、そのまま artifact に置かない（暗号化する、または別の置き場所を使う）。

## 14. プロジェクトのリポジトリでは、管理者が承認なしで PR をマージできるようにする

> [18](#18-プロジェクトのマージは承認ではなく-ci-の成功を条件にする) で置き換えた。経緯として残す。

- **決定**: `modules/github-repository`（当時は `modules/project`）が作る ruleset に、リポジトリの管理者ロールを `bypass_mode = "pull_request"` でバイパス対象として加える。platform リポジトリ自身の ruleset は変えない。
- **理由**:
  - GitHub では、自分の PR を自分で承認できない。本人が作った PR は、承認者がいないのでマージできなかった。
  - `pull_request` モードなので、バイパスできるのは PR のマージだけ。直接 push・force push・削除は管理者でもできない。
  - 自作の AI 用 App は Administration 権限を持たない（[12](#12-ai-は自作の-github-app-で動かしweb-版の-claude-code-は-platform-で使わない)）ので、管理者ロールに当たらず、自分の PR を承認なしでマージできない。
- **注意**: 本人名義で動く AI（web 版の Claude Code など）は、管理者としてバイパスできてしまう。プロジェクトのリポジトリでは web 版を使ってもよい（[12](#12-ai-は自作の-github-app-で動かしweb-版の-claude-code-は-platform-で使わない)）が、マージは本人が行う。

## 15. アプリ用バケットのキーは platform で発行する

- **決定**: アプリ用バケットに届くキーを、外部の依存が動く定期実行などに渡す場合は、Terraform 用のトークンを流用せず、platform で `r2_keys`（当時は `app_r2_keys`）として発行する。キーはそのバケットのオブジェクトの読み書き（または読み取り）だけができる。
- **理由**: Terraform 用のトークンが `Workers R2 Storage Write` を持つと、アカウント内の全バケットに届く。外部のクレートやパッケージが動くジョブにそれを渡すと、依存が乗っ取られたときの被害がアカウント全体に広がる。バケット単位のキーなら、そのバケットの中で収まる。キーは秘密なので、AGENTS.md に従い platform で作る。
- **制約**:
  - 対象にできるのは、`<name>-` で始まる、そのプロジェクトのバケットだけ（[11](#11-プロジェクト同士はバインディングで筒抜けになることを受け入れる)）。tfstate 用のバケットは指定できない。
  - 名前で判定しているので、名前が別のプロジェクトの接頭辞になっている場合（`foo` と `foo-bar`）は区別できない。plan の確認で見る。
  - バケットはプロジェクト側の Terraform で先に作っておく。
- **補足**: kaidoki の Mac mini が使っている手動の R2 キーも、将来この仕組みに移せる（まだ移していない）。

## 16. GitHub と Cloudflare でモジュールを分ける

- **決定**: プロジェクトの土台を作る `modules/project` を、`modules/github-repository` と `modules/cloudflare-project` に分ける。プロジェクトは必要なものだけを使う。`cloudflare-project` は鍵を作って output で返すだけにし、Environment への書き込みは `github-repository` が汎用の `environment_secrets` / `environment_variables` で受け取って行う。
- **理由**:
  - GitHub だけで完結する（Cloudflare を使わない）プロジェクトも出てくる。1つのモジュールだと、tfstate 用バケットや `CLOUDFLARE_ACCOUNT_ID` が必ず作られる。
  - 2つの領域をつないでいるのは「Cloudflare の鍵を GitHub の Environment に書く」部分だけなので、そこで切れる。`github-repository` は Cloudflare を知らないので、ほかのサービスの鍵を渡すときも同じ入口が使える。
- **やらなかったこと**: `modules/project` を2つのモジュールを呼ぶラッパーとして残す案。1層増えるだけで、必要なものを選んで使う形にならない。
- **注意**:
  - 「`app_r2_keys`（今の `r2_keys`）を使うにはリポジトリが必要」のような、モジュールをまたぐ確認はできなくなった。output を `github-repository` に渡すのはルールで守る（AGENTS.md）。
  - 移行は `moved` ブロックで state だけを移した（リソースは作り直していない）。

## 17. Secret の名前に用途を入れ、鍵は用途ごとに発行する

- **決定**:
  - プロジェクトに書き込む Secret と platform 自身の Secret の名前を `<用途>_<サービス>_<種類>` にする（`TFSTATE_R2_ACCESS_KEY_ID`、`TERRAFORM_CLOUDFLARE_API_TOKEN`、`BACKUP_R2_ACCESS_KEY_ID` など）。ツールが読む環境変数の名前には、ワークフローで読み替える（[secrets](secrets.md#secret-の名前の付け方)）。
  - Cloudflare API トークンは1プロジェクト1つではなく、`api_tokens`（名前 => 権限）で用途ごとに発行する。アプリ用バケットの R2 キーも `r2_keys` で同じ形にする。
- **理由**:
  - `AWS_ACCESS_KEY_ID` や `CLOUDFLARE_API_TOKEN` はツールの既定の名前なので、何に使う鍵か、どれだけ強いかが名前から分からなかった。
  - 1つのトークンを Terraform と `wrangler deploy` や定期実行で使い回すと、外部の依存が動くジョブにまで Terraform 用の強い権限が渡る（[15](#15-アプリ用バケットのキーは-platform-で発行する) と同じ理由）。用途ごとに分ければ、それぞれに必要な権限だけを渡せる。必要なトークンの種類と権限はプロジェクトごとに違うので、名前も権限もプロジェクト側で決められるようにした。
- **移行**: 名前を変えると、古い名前の Secret は削除される。プロジェクトの CI を止めないよう、次の順に進めた（kaidoki と nostr-backup は完了）。
  1. 一時的な変数 `legacy_secret_names` で、新旧両方の名前を書き込む
  2. プロジェクトのワークフローを新しい名前に切り替える
  3. `legacy_secret_names` を変数ごと消し、古い名前の Secret を消す
  - 今後 Secret の名前を変えるときも、同じ順に進める。
  - platform 自身の Environment Secrets（手動で管理する秘密）も、同じ付け方に変えた（`TFSTATE_R2_*`、`TERRAFORM_CLOUDFLARE_API_TOKEN`）。こちらは Terraform では書き込まないので、新しい名前の Secret を手で足し、ワークフローを切り替えてから、古い名前の Secret を手で消した。

## 18. プロジェクトのマージは承認ではなく CI の成功を条件にする

- **決定**: `modules/github-repository` が作る ruleset で、必須の承認を0件にし、管理者のバイパスをなくす。CI があるプロジェクトでは `required_status_checks` を必ず指定する。platform リポジトリ自身の ruleset は対象外（手動で管理する）。
- **理由**:
  - 途中で人が止まらず、AI が実装からデプロイまで進め、本人は完成品を確認する形にしたい。
  - 本人名義で動く AI（web 版の Claude Code など）は、管理者のバイパスで CI が失敗していてもマージできた。承認が要らなければバイパスも要らないので、なくして CI の成功を全員に必須にする。
- **受け入れること**:
  - 人が見ていない変更が main に入り、デプロイと、プロジェクトの Terraform の apply まで進む。
  - 自作の AI 用 App も、CI が通ればマージできる。
  - CI の中身を PR で変えられる場合、CI の成功は品質の確認であって、悪意への守りにはならない。
- **注意**: 消えたら困るデータを持つリソース（D1、R2 バケットなど）には、プロジェクト側の Terraform で `prevent_destroy` を付ける。

## 19. projects.yaml だけの変更は人の確認なしで通す

- **決定**:
  - プロジェクトの定義を `projects.yaml` に移し、それだけを変える PR は、条件を満たせば `/plan` も人の確認もなしでマージしてよい（[workflow](workflow.md#自動で通す変更)）。
  - 公式の Claude GitHub App を platform でも使い、web 版の Claude Code で作業できるようにする。
  - それ以外の変更（Terraform のコード、ワークフロー、ツールのバージョン、削除や作り直し、一覧にない権限）は、これまでどおり人が確認する。
- **理由**:
  - アプリの実装から、インフラの用意、デプロイまでを AI に任せ、本人は完成品を確認する形にしたい。
  - これまで `/plan` の前に差分を確認していたのは、plan が PR のコードを動かすため。HCL をデータ（YAML）に置き換え、main のコードで plan すれば、PR のコードは動かないので、この確認が要らなくなる。
- **受け入れること**:
  - 本人名義で動く AI は、仕組みの上では `/plan` もバイパスでのマージもできる。人が確認する変更で AI を止めるのは AGENTS.md のルールだけになる。破られた場合、最悪は全プロジェクトの鍵が漏れる。
  - 自動で通る範囲でも、一覧にある権限を持つトークンやリポジトリは、人が見ないまま作られる。
- **`pull_request_target` を使わない理由**: GitHub が公開リポジトリで既定でブロックするようになったため。`workflow_run` で、check の完了をきっかけに main のワークフローを動かす。

## 今後の検討

まだ決めていないが、今後置き換えたいもの。

- **GitHub の PAT を短期トークンにする**: `GH_ADMIN_TOKEN` と `GH_READ_TOKEN` を、CI 専用の GitHub App と `actions/create-github-app-token` で発行する短期トークンに置き換える。PAT のように長く有効な鍵を Environment Secrets に置かずに済む。
- **Cloudflare のトークンを OIDC で払い出す**: Cloudflare のトークンを、GitHub Actions の OIDC トークンと引き換えに短期トークンを払い出す方式に移行する。
  - Cloudflare が公式の仕組みを出したら、それを使う。
  - 出なければ、GitHub の OIDC トークンを検証して Cloudflare のトークンを発行する Worker を自作することを検討する。
- **それまでの運用**: 手動で作る Cloudflare のトークンには有効期限を付け、定期的に作り直す（[secrets](secrets.md#ローテーション)）。
