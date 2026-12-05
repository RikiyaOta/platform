# tfstate 用の R2 キー。<name>-tfstate バケットのオブジェクトの読み書きだけができる。
# メインアカウントのアカウントトークンとして発行する（AGENTS.md）。
# 有効期限は付けない。作り直すときは token_rotation を上げる（docs/secrets.md の「ローテーション」）。

# token_rotation を変えると、tfstate 用の R2 キーを作り直す（Secrets も新しい値で更新される）
resource "terraform_data" "token_rotation" {
  input = var.token_rotation
}

data "cloudflare_account_api_token_permission_groups_list" "all" {
  account_id = var.cloudflare_account_id
}

locals {
  # R2 のバケット単位の権限グループ。同じ名前が複数あれば one() がエラーにする（取り違えを防ぐ）
  bucket_item_write = one([
    for g in data.cloudflare_account_api_token_permission_groups_list.all.result : g.id
    if g.name == "Workers R2 Storage Bucket Item Write" && contains(g.scopes, "com.cloudflare.edge.r2.bucket")
  ])

  # R2 のバケット単位の権限で使うリソース名（jurisdiction は default）
  tfstate_bucket_resource = "com.cloudflare.edge.r2.bucket.${var.cloudflare_account_id}_default_${cloudflare_r2_bucket.tfstate.name}"
}

resource "cloudflare_account_token" "tfstate" {
  account_id = var.cloudflare_account_id
  name       = "${var.name}-tfstate"

  policies = [{
    effect            = "allow"
    permission_groups = [{ id = local.bucket_item_write }]
    resources = jsonencode({
      (local.tfstate_bucket_resource) = "*"
    })
  }]

  lifecycle {
    replace_triggered_by = [terraform_data.token_rotation]
  }
}
