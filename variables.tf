variable "cloudflare_account_id" {
  description = "メインアカウントの Cloudflare アカウント ID（ワークフローが TF_VAR_cloudflare_account_id で渡す）"
  type        = string
}

variable "access_owner_email" {
  description = "共有の Access ポリシー「オーナーのみ」で許可するメールアドレス（1つ）。公開リポジトリなので、値はリポジトリの Secret ACCESS_OWNER_EMAIL から TF_VAR_access_owner_email で渡す（docs/secrets.md）"
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s\"\\[\\],]+@[^@\\s\"\\[\\],]+$", var.access_owner_email))
    error_message = "access_owner_email がメールアドレス1つの形になっていない（未登録だと空になる。JSON の配列ではなく、アドレスをそのまま登録する）。"
  }
}
