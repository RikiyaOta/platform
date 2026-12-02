# github-repository モジュールの environment_secrets / environment_variables にそのまま渡す。
# 名前（map のキー）は設定だけから決まるので、plan の時点で確定している（github-repository の for_each に使う）

output "environment_secrets" {
  description = "プロジェクトの Environment に書き込む鍵（Secret の名前 => 値）。issue_credentials が false なら空"
  sensitive   = true
  value = merge(
    # tfstate 用の R2 キー（S3 互換の認証情報）。S3 の Access Key ID はトークンの ID、Secret Access Key はトークン値の SHA-256（docs/architecture.md）
    { for t in cloudflare_account_token.tfstate : "AWS_ACCESS_KEY_ID" => t.id },
    { for t in cloudflare_account_token.tfstate : "AWS_SECRET_ACCESS_KEY" => sha256(t.value) },
    # プロジェクトの CI 用 Cloudflare トークン
    { for t in cloudflare_account_token.project : "CLOUDFLARE_API_TOKEN" => t.value },
    # アプリ用バケット専用の R2 キー（app_r2_keys）。R2_<NAME>_ACCESS_KEY_ID / R2_<NAME>_SECRET_ACCESS_KEY
    { for k, t in cloudflare_account_token.app_r2 : "R2_${upper(k)}_ACCESS_KEY_ID" => t.id },
    { for k, t in cloudflare_account_token.app_r2 : "R2_${upper(k)}_SECRET_ACCESS_KEY" => sha256(t.value) },
  )
}

output "environment_variables" {
  description = "プロジェクトの Environment に書き込む、秘密でない値（Variable の名前 => 値）。アカウント ID は秘密ではないので Variables に置く（docs/secrets.md）"
  value = var.issue_credentials ? {
    CLOUDFLARE_ACCOUNT_ID = var.cloudflare_account_id
  } : {}
}
