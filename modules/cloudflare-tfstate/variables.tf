variable "name" {
  description = "プロジェクト名。バケット名（<name>-tfstate）とトークン名に使う（例: example-app）"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name は英小文字・数字・ハイフンだけにし、先頭と末尾は英小文字か数字にすること。"
  }
}

variable "cloudflare_account_id" {
  description = "バケットとトークンを作るメインアカウントの Cloudflare アカウント ID"
  type        = string
}

variable "token_rotation" {
  description = "tfstate 用の R2 キーの世代。値を変えると作り直す。トークンは無期限なので、漏れた疑いがあるときに上げる"
  type        = number
  default     = 0
}
