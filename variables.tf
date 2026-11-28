variable "cloudflare_account_id" {
  description = "メインアカウントの Cloudflare アカウント ID（ワークフローが TF_VAR_cloudflare_account_id で渡す）"
  type        = string
}

variable "access_allowed_emails" {
  description = "共有の Access ポリシー「オーナーのみ」で許可するメールアドレス（JSON の配列）。公開リポジトリなので、値は両方の Environment の Secret TF_VAR_access_allowed_emails から渡す"
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.access_allowed_emails) > 0
    error_message = "access_allowed_emails が空です。"
  }
}
