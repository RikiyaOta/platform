variable "name" {
  description = "リポジトリ名（プロジェクト名。例: example-app）"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name は英小文字・数字・ハイフンだけにし、先頭と末尾は英小文字か数字にすること。"
  }
}

variable "description" {
  description = "リポジトリの説明"
  type        = string
}

variable "homepage_url" {
  description = "リポジトリの About に出す URL。null なら設定しない"
  type        = string
  default     = null
}

variable "visibility" {
  description = "public か private"
  type        = string
  default     = "public"

  validation {
    condition     = contains(["public", "private"], var.visibility)
    error_message = "visibility は public か private にすること。"
  }
}

variable "required_status_checks" {
  description = "main へのマージ前に成功が必要な、GitHub Actions のジョブ名（チェック名）。例: [\"check\"]"
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.required_status_checks) == length(distinct(var.required_status_checks))
    error_message = "required_status_checks に同じ名前を2回書かないこと。"
  }
}

variable "environment" {
  description = "鍵を書き込む Environment の名前。main ブランチのワークフローからだけ使える"
  type        = string
  default     = "production"
}

variable "environment_secrets" {
  description = <<-EOT
    Environment に書き込む Secrets（名前 => 値）。
    Cloudflare を使うプロジェクトは、cloudflare-credentials（と cloudflare-tfstate）モジュールの environment_secrets を渡す。
    名前は plan の時点で決まっている必要がある（for_each のキーに使うため）。
  EOT
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "environment_variables" {
  description = <<-EOT
    Environment に書き込む、秘密でない値（名前 => 値）。
    Cloudflare を使うプロジェクトは、cloudflare-credentials（と cloudflare-tfstate）モジュールの environment_variables（CLOUDFLARE_ACCOUNT_ID）を含める。
    共有の Access ポリシーの ID などもここで渡す。
  EOT
  type        = map(string)
  default     = {}
}
