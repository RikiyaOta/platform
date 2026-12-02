# modules/project を github-repository と cloudflare-project に分けたときの state の移動（docs/decisions.md の決定 16）。
# apply が済んだら、このファイルは消してよい（この state はほかから参照されていない）。

# rss_news_site（tfstate 用バケットだけ）

moved {
  from = module.rss_news_site.cloudflare_r2_bucket.tfstate
  to   = module.rss_news_site_cloudflare.cloudflare_r2_bucket.tfstate
}

# kaidoki

moved {
  from = module.kaidoki.github_repository.this[0]
  to   = module.kaidoki_github.github_repository.this
}

moved {
  from = module.kaidoki.github_repository_ruleset.main[0]
  to   = module.kaidoki_github.github_repository_ruleset.main
}

moved {
  from = module.kaidoki.github_repository_environment.ci[0]
  to   = module.kaidoki_github.github_repository_environment.ci
}

moved {
  from = module.kaidoki.github_repository_environment_deployment_policy.ci_main[0]
  to   = module.kaidoki_github.github_repository_environment_deployment_policy.ci_main
}

moved {
  from = module.kaidoki.github_actions_environment_variable.cloudflare_account_id[0]
  to   = module.kaidoki_github.github_actions_environment_variable.this["CLOUDFLARE_ACCOUNT_ID"]
}

moved {
  from = module.kaidoki.github_actions_environment_variable.extra["ACCESS_OWNER_POLICY_ID"]
  to   = module.kaidoki_github.github_actions_environment_variable.this["ACCESS_OWNER_POLICY_ID"]
}

moved {
  from = module.kaidoki.github_actions_environment_secret.tfstate_access_key_id[0]
  to   = module.kaidoki_github.github_actions_environment_secret.this["AWS_ACCESS_KEY_ID"]
}

moved {
  from = module.kaidoki.github_actions_environment_secret.tfstate_secret_access_key[0]
  to   = module.kaidoki_github.github_actions_environment_secret.this["AWS_SECRET_ACCESS_KEY"]
}

moved {
  from = module.kaidoki.github_actions_environment_secret.cloudflare_api_token[0]
  to   = module.kaidoki_github.github_actions_environment_secret.this["CLOUDFLARE_API_TOKEN"]
}

moved {
  from = module.kaidoki.cloudflare_r2_bucket.tfstate
  to   = module.kaidoki_cloudflare.cloudflare_r2_bucket.tfstate
}

moved {
  from = module.kaidoki.terraform_data.token_rotation[0]
  to   = module.kaidoki_cloudflare.terraform_data.token_rotation[0]
}

moved {
  from = module.kaidoki.cloudflare_account_token.tfstate[0]
  to   = module.kaidoki_cloudflare.cloudflare_account_token.tfstate[0]
}

moved {
  from = module.kaidoki.cloudflare_account_token.project[0]
  to   = module.kaidoki_cloudflare.cloudflare_account_token.project[0]
}

# nostr_backup

moved {
  from = module.nostr_backup.github_repository.this[0]
  to   = module.nostr_backup_github.github_repository.this
}

moved {
  from = module.nostr_backup.github_repository_ruleset.main[0]
  to   = module.nostr_backup_github.github_repository_ruleset.main
}

moved {
  from = module.nostr_backup.github_repository_environment.ci[0]
  to   = module.nostr_backup_github.github_repository_environment.ci
}

moved {
  from = module.nostr_backup.github_repository_environment_deployment_policy.ci_main[0]
  to   = module.nostr_backup_github.github_repository_environment_deployment_policy.ci_main
}

moved {
  from = module.nostr_backup.github_actions_environment_variable.cloudflare_account_id[0]
  to   = module.nostr_backup_github.github_actions_environment_variable.this["CLOUDFLARE_ACCOUNT_ID"]
}

moved {
  from = module.nostr_backup.github_actions_environment_secret.tfstate_access_key_id[0]
  to   = module.nostr_backup_github.github_actions_environment_secret.this["AWS_ACCESS_KEY_ID"]
}

moved {
  from = module.nostr_backup.github_actions_environment_secret.tfstate_secret_access_key[0]
  to   = module.nostr_backup_github.github_actions_environment_secret.this["AWS_SECRET_ACCESS_KEY"]
}

moved {
  from = module.nostr_backup.github_actions_environment_secret.cloudflare_api_token[0]
  to   = module.nostr_backup_github.github_actions_environment_secret.this["CLOUDFLARE_API_TOKEN"]
}

moved {
  from = module.nostr_backup.github_actions_environment_secret.app_r2_access_key_id["backup"]
  to   = module.nostr_backup_github.github_actions_environment_secret.this["R2_BACKUP_ACCESS_KEY_ID"]
}

moved {
  from = module.nostr_backup.github_actions_environment_secret.app_r2_secret_access_key["backup"]
  to   = module.nostr_backup_github.github_actions_environment_secret.this["R2_BACKUP_SECRET_ACCESS_KEY"]
}

moved {
  from = module.nostr_backup.cloudflare_r2_bucket.tfstate
  to   = module.nostr_backup_cloudflare.cloudflare_r2_bucket.tfstate
}

moved {
  from = module.nostr_backup.terraform_data.token_rotation[0]
  to   = module.nostr_backup_cloudflare.terraform_data.token_rotation[0]
}

moved {
  from = module.nostr_backup.cloudflare_account_token.tfstate[0]
  to   = module.nostr_backup_cloudflare.cloudflare_account_token.tfstate[0]
}

moved {
  from = module.nostr_backup.cloudflare_account_token.project[0]
  to   = module.nostr_backup_cloudflare.cloudflare_account_token.project[0]
}

moved {
  from = module.nostr_backup.cloudflare_account_token.app_r2["backup"]
  to   = module.nostr_backup_cloudflare.cloudflare_account_token.app_r2["backup"]
}
