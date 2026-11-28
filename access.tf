# アカウントで共有する Cloudflare Access のポリシー（docs/architecture.md）。
# 各プロジェクトの Access アプリケーションは、このポリシーを ID で参照する。
# ID は modules/project の environment_variables で、プロジェクトの Environment に Variable として渡す。

# オーナーのメールアドレスだけを許可する
resource "cloudflare_zero_trust_access_policy" "owner" {
  account_id = var.cloudflare_account_id
  name       = "オーナーのみ"
  decision   = "allow"

  include = [for email in var.access_allowed_emails : {
    email = { email = email }
  }]
}
