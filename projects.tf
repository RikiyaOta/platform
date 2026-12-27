# プロジェクトの定義は projects.yaml に書く。ここは、それをモジュールに渡すだけ（docs/architecture.md）
# - github:     リポジトリ、ブランチ保護、Environment と Secrets/Variables
# - cloudflare: tfstate 用バケット、プロジェクト用の鍵。鍵は同じプロジェクトの github に渡して Environment に書き込む

locals {
  projects = yamldecode(file("${path.module}/projects.yaml")).projects
}

module "github" {
  source   = "./modules/github-repository"
  for_each = local.projects

  name                   = each.key
  description            = each.value.github.description
  homepage_url           = try(each.value.github.homepage_url, null)
  visibility             = try(each.value.github.visibility, "public")
  required_status_checks = try(each.value.github.required_status_checks, [])

  # 同じ名前の cloudflare モジュールの鍵だけを受け取る。Cloudflare を使わないプロジェクトでは空になる。
  # 新しい鍵の値は apply まで決まらないので、try() ではなく for で選ぶ（try() だと Secret の名前まで未確定になる）
  environment_secrets = merge([for name, m in module.cloudflare : m.environment_secrets if name == each.key]...)
  environment_variables = merge(concat(
    [for name, m in module.cloudflare : m.environment_variables if name == each.key],
    [for enabled in [try(each.value.github.access_owner_policy, false)] : {
      ACCESS_OWNER_POLICY_ID = cloudflare_zero_trust_access_policy.owner.id # access.tf
    } if enabled],
  )...)
}

module "cloudflare" {
  source   = "./modules/cloudflare-project"
  for_each = { for name, p in local.projects : name => p.cloudflare if can(p.cloudflare) }

  name                  = each.key
  cloudflare_account_id = var.cloudflare_account_id
  api_tokens            = try(each.value.api_tokens, {})
  r2_keys               = try(each.value.r2_keys, {})
  token_rotation        = try(each.value.token_rotation, 0)
}
