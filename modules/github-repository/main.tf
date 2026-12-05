# プロジェクトの GitHub リポジトリ
resource "github_repository" "this" {
  name        = var.name
  description = var.description
  # リポジトリの About に出る URL。null なら設定しない
  homepage_url = var.homepage_url
  visibility   = var.visibility

  has_issues      = true
  has_projects    = false
  has_wiki        = false
  has_discussions = false

  allow_merge_commit     = true
  allow_squash_merge     = true
  allow_rebase_merge     = true
  delete_branch_on_merge = true

  # main を作っておく（ブランチ保護があるので、中身は PR で入れる）。作成時にしか効かない
  auto_init = true

  # 誤って destroy されても消さずにアーカイブする（AGENTS.md）
  archive_on_destroy = true

  # シークレットスキャンと push protection（公開リポジトリなら無料）。
  # 注意: provider は visibility より先にこれを更新するので、既存の private リポジトリを public に変える
  # apply では有効にできない。そのときは visibility の変更を先に apply してから足す。
  dynamic "security_and_analysis" {
    for_each = var.visibility == "public" ? [1] : []
    content {
      secret_scanning {
        status = "enabled"
      }
      secret_scanning_push_protection {
        status = "enabled"
      }
    }
  }

  lifecycle {
    prevent_destroy = true

    # マージ設定は、Contents の read と write の両方を持つトークンでないと API が返さない。
    # plan 用の GH_READ_TOKEN（読み取り専用）では読めず、毎回差分が出るので、作成後は見ない。
    # マージ設定を Terraform から変えたいときは、ここから外して apply する。
    ignore_changes = [
      allow_merge_commit,
      allow_squash_merge,
      allow_rebase_merge,
      delete_branch_on_merge,
      merge_commit_message,
      merge_commit_title,
      squash_merge_commit_message,
      squash_merge_commit_title,
    ]
  }
}

# main のブランチ保護
# - 直接 push・force push・削除を禁止し、PR を必須にする
# - マージには1件以上の承認が必要（AI 用の GitHub App は自分の PR を承認できない）
# - required_status_checks に書いた CI のジョブが成功していないとマージできない
# - リポジトリの管理者（本人）は、PR のマージに限って承認なしでマージできる。自分の PR は自分で承認できないため。
#   直接 push は管理者でもできない（bypass_mode = "pull_request"）。自作の AI 用 App は Administration 権限を
#   持たないので、バイパスできない（docs/decisions.md の決定 14）
resource "github_repository_ruleset" "main" {
  name        = "main"
  repository  = github_repository.this.name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  bypass_actors {
    actor_type  = "RepositoryRole"
    actor_id    = 5 # Repository admin
    bypass_mode = "pull_request"
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      allowed_merge_methods           = ["merge", "squash"]
      required_approving_review_count = 1
    }

    # マージ前に成功が必要な CI のジョブ（required_status_checks）。指定がなければ付けない
    dynamic "required_status_checks" {
      for_each = length(var.required_status_checks) == 0 ? [] : [1]
      content {
        dynamic "required_check" {
          for_each = var.required_status_checks
          content {
            context        = required_check.value
            integration_id = 15368 # GitHub Actions。他のアプリのチェックで満たせないようにする
          }
        }
      }
    }
  }

  # 無料プランの private リポジトリでは ruleset を作れないので、visibility の変更が済んでから作る
  depends_on = [github_repository.this]
}

# プロジェクトの CI に鍵を渡す Environment。main のワークフローからしか使えないようにする。
# PR のブランチや AI が push したブランチのワークフローからは、鍵を読めない。
resource "github_repository_environment" "ci" {
  repository  = github_repository.this.name
  environment = var.environment

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }

  # 無料プランの private リポジトリでは Environment を作れないので、visibility の変更が済んでから作る
  depends_on = [github_repository.this]
}

resource "github_repository_environment_deployment_policy" "ci_main" {
  repository     = github_repository.this.name
  environment    = github_repository_environment.ci.environment
  branch_pattern = "main"
}

# 秘密でない値（アカウント ID、共有の Access ポリシーの ID など）。docs/secrets.md
resource "github_actions_environment_variable" "this" {
  for_each = var.environment_variables

  repository    = github_repository.this.name
  environment   = github_repository_environment.ci.environment
  variable_name = each.key
  value         = each.value
}

# 鍵（cloudflare-project モジュールの environment_secrets など）。
# sensitive な値は for_each に使えないので、名前だけを外して回す（名前は秘密ではない）
resource "github_actions_environment_secret" "this" {
  for_each = nonsensitive(toset(keys(var.environment_secrets)))

  repository  = github_repository.this.name
  environment = github_repository_environment.ci.environment
  secret_name = each.key
  value       = var.environment_secrets[each.key]
}
