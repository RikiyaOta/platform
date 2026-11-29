variable "name" {
  description = "プロジェクト名。リソース名の接頭辞に使う（例: example-app）"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name は英小文字・数字・ハイフンだけにし、先頭と末尾は英小文字か数字にすること。"
  }
}

variable "cloudflare_account_id" {
  description = "リソースを作るメインアカウントの Cloudflare アカウント ID"
  type        = string
}

variable "tfstate_bucket_name" {
  description = "tfstate 用バケットの名前。null なら \"<name>-tfstate\"。既存のバケットを取り込むときに、名前を合わせるために使う"
  type        = string
  default     = null
}

variable "github_repository" {
  description = <<-EOT
    プロジェクトの GitHub リポジトリ（リポジトリ名は name と同じ）。null ならリポジトリを管理せず、
    tfstate 用の R2 キー・プロジェクト用トークン・Secrets も作らない（書き込む先がないため）。
    - environment: 鍵を書き込む Environment の名前。main ブランチのワークフローからだけ使える
  EOT
  type = object({
    description = string
    visibility  = optional(string, "public")
    environment = optional(string, "production")
  })
  default = null

  validation {
    condition     = var.github_repository == null ? true : contains(["public", "private"], var.github_repository.visibility)
    error_message = "visibility は public か private にすること。"
  }
}

variable "cloudflare_token_permissions" {
  description = <<-EOT
    プロジェクトの CI 用 Cloudflare トークン（Secrets の CLOUDFLARE_API_TOKEN）に付ける権限。
    権限グループの名前で書く（例: "Workers Scripts Write"）。null ならトークンを作らない。
    - account: メインアカウント全体に効く権限
    - zones:   ゾーン名 => そのゾーンにだけ効く権限
    トークンを作れる権限（API Tokens Write など）は付けないこと（AGENTS.md）。
  EOT
  type = object({
    account = optional(list(string), [])
    zones   = optional(map(list(string)), {})
  })
  default = null
}

variable "environment_variables" {
  description = "プロジェクトの Environment に書き込む、秘密でない値（名前 => 値）。共有の Access ポリシーの ID などを渡す"
  type        = map(string)
  default     = {}
}

variable "token_rotation" {
  description = "プロジェクト用トークン（Cloudflare のトークン、tfstate 用の R2 キー、app_r2_keys のキー）の世代。値を変えるとすべて作り直す。トークンは無期限なので、漏れた疑いがあるときに上げる"
  type        = number
  default     = 0
}

variable "app_r2_keys" {
  description = <<-EOT
    アプリ用バケット専用の R2 キー（名前 => 設定）。そのバケットのオブジェクトにしか届かないキーを発行し、
    Environment に R2_<NAME>_ACCESS_KEY_ID / R2_<NAME>_SECRET_ACCESS_KEY として書き込む（<NAME> は名前を大文字にしたもの）。
    CI 用トークンを渡したくないジョブ（外部の依存が動く定期実行など）に使う。
    - bucket: 対象のバケット名。"<name>-" で始まる、このプロジェクトのバケットに限る（tfstate 用は不可）
    - access: "write"（読み書き）か "read"（読み取りのみ）
    バケットはプロジェクト側の Terraform で先に作っておくこと。
  EOT
  type = map(object({
    bucket = string
    access = optional(string, "write")
  }))
  default = {}

  validation {
    condition     = alltrue([for k, v in var.app_r2_keys : can(regex("^[a-z][a-z0-9_]*$", k))])
    error_message = "app_r2_keys の名前は英小文字・数字・アンダースコアだけにし、先頭は英小文字にすること。"
  }

  validation {
    condition     = alltrue([for v in values(var.app_r2_keys) : contains(["write", "read"], v.access)])
    error_message = "access は write か read にすること。"
  }

  validation {
    condition     = alltrue([for v in values(var.app_r2_keys) : startswith(v.bucket, "${var.name}-")])
    error_message = "app_r2_keys の bucket は、このプロジェクトのバケット（\"<name>-\" で始まるもの）にすること（decisions 11）。"
  }

  # tfstate 用のバケットには、tfstate 用の R2 キーがすでにある。アプリのジョブに state を触らせない
  validation {
    condition     = alltrue([for v in values(var.app_r2_keys) : v.bucket != coalesce(var.tfstate_bucket_name, "${var.name}-tfstate")])
    error_message = "app_r2_keys の bucket に tfstate 用のバケットは指定できない。"
  }

  # キーを書き込む Environment がないため。
  # precondition ではなく validation で確かめる。github_repository が null だとキーのリソースが1つも作られず、precondition が評価されないため
  validation {
    condition     = length(var.app_r2_keys) == 0 || var.github_repository != null
    error_message = "app_r2_keys を使うには github_repository を指定すること（キーを書き込む Environment がないため）。"
  }
}
