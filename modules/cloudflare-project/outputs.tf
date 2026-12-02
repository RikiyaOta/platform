# github-repository モジュールの environment_secrets / environment_variables にそのまま渡す。
# 名前（map のキー）は設定だけから決まるので、plan の時点で確定している（github-repository の for_each に使う）

locals {
  # Secret の名前は <用途>_<サービス>_<種類>（docs/secrets.md）
  environment_secrets = merge(
    # tfstate 用の R2 キー（S3 互換の認証情報）。S3 の Access Key ID はトークンの ID、Secret Access Key はトークン値の SHA-256（docs/architecture.md）
    { for t in cloudflare_account_token.tfstate : "TFSTATE_R2_ACCESS_KEY_ID" => t.id },
    { for t in cloudflare_account_token.tfstate : "TFSTATE_R2_SECRET_ACCESS_KEY" => sha256(t.value) },
    { for k, t in cloudflare_account_token.api : "${upper(k)}_CLOUDFLARE_API_TOKEN" => t.value },
    { for k, t in cloudflare_account_token.r2 : "${upper(k)}_R2_ACCESS_KEY_ID" => t.id },
    { for k, t in cloudflare_account_token.r2 : "${upper(k)}_R2_SECRET_ACCESS_KEY" => sha256(t.value) },
  )

  # 新しい名前に移る間だけ書き込む古い名前（legacy_secret_names）
  legacy_environment_secrets = !var.legacy_secret_names ? {} : merge(
    { for t in cloudflare_account_token.tfstate : "AWS_ACCESS_KEY_ID" => t.id },
    { for t in cloudflare_account_token.tfstate : "AWS_SECRET_ACCESS_KEY" => sha256(t.value) },
    { for k, t in cloudflare_account_token.api : "CLOUDFLARE_API_TOKEN" => t.value if k == "terraform" },
    { for k, t in cloudflare_account_token.r2 : "R2_${upper(k)}_ACCESS_KEY_ID" => t.id },
    { for k, t in cloudflare_account_token.r2 : "R2_${upper(k)}_SECRET_ACCESS_KEY" => sha256(t.value) },
  )
}

output "environment_secrets" {
  description = "プロジェクトの Environment に書き込む鍵（Secret の名前 => 値）。issue_credentials が false なら空"
  sensitive   = true
  value       = merge(local.environment_secrets, local.legacy_environment_secrets)
}

output "environment_variables" {
  description = "プロジェクトの Environment に書き込む、秘密でない値（Variable の名前 => 値）。アカウント ID は秘密ではないので Variables に置く（docs/secrets.md）"
  value = var.issue_credentials ? {
    CLOUDFLARE_ACCOUNT_ID = var.cloudflare_account_id
  } : {}
}
