# アカウントで共有する Cloudflare Access のポリシー（docs/architecture.md）。
# 各プロジェクトの Access アプリケーションは、このポリシーを ID で参照する。
# ID は github-repository モジュールの environment_variables で、プロジェクトの Environment に Variable として渡す。

# オーナーのメールアドレスだけを許可する
resource "cloudflare_zero_trust_access_policy" "owner" {
  account_id = var.cloudflare_account_id
  name       = "オーナーのみ"
  decision   = "allow"

  include = [{
    email = { email = var.access_owner_email }
  }]
}
# test
