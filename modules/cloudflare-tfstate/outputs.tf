# github-repository モジュールの environment_secrets / environment_variables に渡す。
# cloudflare-credentials の output と merge して渡してよい（名前はぶつからない）

output "environment_secrets" {
  description = "プロジェクトの Environment に書き込む tfstate 用の R2 キー（Secret の名前 => 値）"
  sensitive   = true
  # S3 互換の認証情報。S3 の Access Key ID はトークンの ID、Secret Access Key はトークン値の SHA-256（docs/architecture.md）。
  # Secret の名前は <用途>_<サービス>_<種類>（docs/secrets.md）
  value = {
    TFSTATE_R2_ACCESS_KEY_ID     = cloudflare_account_token.tfstate.id
    TFSTATE_R2_SECRET_ACCESS_KEY = sha256(cloudflare_account_token.tfstate.value)
  }
}

output "environment_variables" {
  description = "プロジェクトの Environment に書き込む、秘密でない値（Variable の名前 => 値）。S3 backend の接続先（R2 のエンドポイント）にアカウント ID が要る"
  value = {
    CLOUDFLARE_ACCOUNT_ID = var.cloudflare_account_id
  }
}
