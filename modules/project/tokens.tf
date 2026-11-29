# プロジェクト用のトークン。どちらもメインアカウントのアカウントトークンとして発行する（AGENTS.md）。
# 有効期限は付けない。作り直すときは token_rotation を上げる（docs/secrets.md の「ローテーション」）。

locals {
  manage_project_token = local.manage_repository && var.cloudflare_token_permissions != null

  # 権限グループの名前 => ID を、範囲（scope）ごとに作る。
  # 同じ名前でも範囲が違う権限グループがあるので、名前だけでは引けない。
  # 同じ範囲に同じ名前が複数あれば one() がエラーにする（取り違えを防ぐ）
  permission_groups = local.manage_repository ? data.cloudflare_account_api_token_permission_groups_list.all[0].result : []
  permission_group_ids = {
    for scope in ["com.cloudflare.api.account", "com.cloudflare.api.account.zone", "com.cloudflare.edge.r2.bucket"] :
    scope => { for g in local.permission_groups : g.name => g.id... if contains(g.scopes, scope) }
  }

  account_resource = "com.cloudflare.api.account.${var.cloudflare_account_id}"

  # R2 のバケット単位の権限で使うリソース名（jurisdiction は default）
  tfstate_bucket_resource = "com.cloudflare.edge.r2.bucket.${var.cloudflare_account_id}_default_${cloudflare_r2_bucket.tfstate.name}"

  token_account_permissions = local.manage_project_token ? var.cloudflare_token_permissions.account : []
  token_zone_permissions    = local.manage_project_token ? var.cloudflare_token_permissions.zones : {}
}

# token_rotation を変えると、このファイルのトークンをすべて作り直す（Secrets も新しい値で更新される）
resource "terraform_data" "token_rotation" {
  count = local.manage_repository ? 1 : 0

  input = var.token_rotation
}

data "cloudflare_account_api_token_permission_groups_list" "all" {
  count = local.manage_repository ? 1 : 0

  account_id = var.cloudflare_account_id
}

data "cloudflare_zone" "token" {
  for_each = local.token_zone_permissions

  filter = {
    name = each.key
  }
}

# tfstate 用の R2 キー。<name>-tfstate バケットのオブジェクトの読み書きだけができる。
# S3 の Access Key ID はトークンの ID、Secret Access Key はトークン値の SHA-256（docs/architecture.md）
resource "cloudflare_account_token" "tfstate" {
  count = local.manage_repository ? 1 : 0

  account_id = var.cloudflare_account_id
  name       = "${var.name}-tfstate"

  policies = [{
    effect = "allow"
    permission_groups = [{
      id = one(local.permission_group_ids["com.cloudflare.edge.r2.bucket"]["Workers R2 Storage Bucket Item Write"])
    }]
    resources = jsonencode({
      (local.tfstate_bucket_resource) = "*"
    })
  }]

  lifecycle {
    replace_triggered_by = [terraform_data.token_rotation]
  }
}

# プロジェクトの CI 用 Cloudflare トークン
resource "cloudflare_account_token" "project" {
  count = local.manage_project_token ? 1 : 0

  account_id = var.cloudflare_account_id
  name       = "${var.name}-ci"

  policies = concat(
    length(local.token_account_permissions) == 0 ? [] : [{
      effect = "allow"
      permission_groups = [
        for p in local.token_account_permissions : { id = one(local.permission_group_ids["com.cloudflare.api.account"][p]) }
      ]
      resources = jsonencode({
        (local.account_resource) = "*"
      })
    }],
    [for zone, perms in local.token_zone_permissions : {
      effect = "allow"
      permission_groups = [
        for p in perms : { id = one(local.permission_group_ids["com.cloudflare.api.account.zone"][p]) }
      ]
      resources = jsonencode({
        "com.cloudflare.api.account.zone.${data.cloudflare_zone.token[zone].zone_id}" = "*"
      })
    }],
  )

  lifecycle {
    replace_triggered_by = [terraform_data.token_rotation]

    precondition {
      condition = length(setintersection(
        toset(concat(local.token_account_permissions, flatten(values(local.token_zone_permissions)))),
        toset(local.forbidden_permissions),
      )) == 0
      error_message = "プロジェクト用トークンに、トークンやメンバー・アカウント設定を編集できる権限は付けられない（AGENTS.md）。"
    }
  }
}

# アプリ用バケット専用の R2 キー（app_r2_keys）。そのバケットのオブジェクトの読み書き（または読み取り）だけができる。
# CI 用トークン（Workers R2 Storage Write はアカウント内の全バケットに効く）を、外部の依存が動くジョブに渡さないため（docs/decisions.md の決定 15）
resource "cloudflare_account_token" "app_r2" {
  for_each = local.app_r2_keys

  account_id = var.cloudflare_account_id
  name       = "${var.name}-r2-${each.key}"

  policies = [{
    effect = "allow"
    permission_groups = [{
      id = one(local.permission_group_ids["com.cloudflare.edge.r2.bucket"][local.app_r2_permission_groups[each.value.access]])
    }]
    resources = jsonencode({
      "com.cloudflare.edge.r2.bucket.${var.cloudflare_account_id}_default_${each.value.bucket}" = "*"
    })
  }]

  lifecycle {
    replace_triggered_by = [terraform_data.token_rotation]
  }
}

locals {
  # github_repository が null のときは作らない（書き込む先がない。variables.tf の validation でエラーにしている）
  app_r2_keys = local.manage_repository ? var.app_r2_keys : {}

  app_r2_permission_groups = {
    write = "Workers R2 Storage Bucket Item Write"
    read  = "Workers R2 Storage Bucket Item Read"
  }
}

locals {
  # プロジェクトに渡してはいけない権限（AGENTS.md「トークンを作れる権限を付けない」）
  forbidden_permissions = [
    "API Tokens Write",
    "Account API Tokens Write",
    "Account Settings Write",
    "Memberships Write",
  ]
}
