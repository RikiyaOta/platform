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

variable "issue_credentials" {
  description = <<-EOT
    プロジェクト用の鍵（tfstate 用の R2 キー、api_tokens、r2_keys）を発行するか。
    発行した鍵は output の environment_secrets で返すので、github-repository モジュールに渡して Environment に書き込む。
    false にすると tfstate 用バケットだけを作る（rss-news-site のように、リポジトリを platform で管理していないプロジェクト向け）。
  EOT
  type        = bool
  default     = true
}

variable "api_tokens" {
  description = <<-EOT
    Cloudflare API トークン（名前 => 権限）。Environment に <NAME>_CLOUDFLARE_API_TOKEN として書き込む（<NAME> は名前を大文字にしたもの）。
    用途ごとに分けて、それぞれ必要な権限だけを付ける（例: terraform = Terraform の plan / apply、deploy = wrangler deploy）。
    権限は権限グループの名前で書く（例: "Workers Scripts Write"）。
    - account: メインアカウント全体に効く権限
    - zones:   ゾーン名 => そのゾーンにだけ効く権限
    トークンを作れる権限（API Tokens Write など）は付けないこと（AGENTS.md）。
  EOT
  type = map(object({
    account = optional(list(string), [])
    zones   = optional(map(list(string)), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.api_tokens) : can(regex("^[a-z][a-z0-9_]*$", k))])
    error_message = "api_tokens の名前は英小文字・数字・アンダースコアだけにし、先頭は英小文字にすること。"
  }

  validation {
    condition     = alltrue([for t in values(var.api_tokens) : length(t.account) + length(t.zones) > 0])
    error_message = "api_tokens の各トークンには、account か zones の権限を1つ以上書くこと。"
  }

  # precondition ではなく validation で確かめる。issue_credentials が false だとトークンが1つも作られず、precondition が評価されないため
  validation {
    condition     = length(var.api_tokens) == 0 || var.issue_credentials
    error_message = "api_tokens を使うには issue_credentials を true にすること。"
  }
}

variable "r2_keys" {
  description = <<-EOT
    アプリ用バケット専用の R2 キー（名前 => 設定）。そのバケットのオブジェクトにしか届かないキーを発行し、
    Environment に <NAME>_R2_ACCESS_KEY_ID / <NAME>_R2_SECRET_ACCESS_KEY として書き込む（<NAME> は名前を大文字にしたもの）。
    広い権限のトークンを渡したくないジョブ（外部の依存が動く定期実行など）に使う。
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
    condition     = alltrue([for k in keys(var.r2_keys) : can(regex("^[a-z][a-z0-9_]*$", k))])
    error_message = "r2_keys の名前は英小文字・数字・アンダースコアだけにし、先頭は英小文字にすること。"
  }

  # TFSTATE_R2_* は tfstate 用の R2 キーが使う
  validation {
    condition     = !contains(keys(var.r2_keys), "tfstate")
    error_message = "r2_keys の名前に tfstate は使えない（tfstate 用の R2 キーと Secret の名前がぶつかるため）。"
  }

  validation {
    condition     = alltrue([for v in values(var.r2_keys) : contains(["write", "read"], v.access)])
    error_message = "access は write か read にすること。"
  }

  validation {
    condition     = alltrue([for v in values(var.r2_keys) : startswith(v.bucket, "${var.name}-")])
    error_message = "r2_keys の bucket は、このプロジェクトのバケット（\"<name>-\" で始まるもの）にすること（decisions 11）。"
  }

  # tfstate 用のバケットには、tfstate 用の R2 キーがすでにある。アプリのジョブに state を触らせない
  validation {
    condition     = alltrue([for v in values(var.r2_keys) : v.bucket != coalesce(var.tfstate_bucket_name, "${var.name}-tfstate")])
    error_message = "r2_keys の bucket に tfstate 用のバケットは指定できない。"
  }

  # precondition ではなく validation で確かめる。issue_credentials が false だとキーが1つも作られず、precondition が評価されないため
  validation {
    condition     = length(var.r2_keys) == 0 || var.issue_credentials
    error_message = "r2_keys を使うには issue_credentials を true にすること。"
  }
}

variable "legacy_secret_names" {
  description = <<-EOT
    古い名前の Secrets（AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY、CLOUDFLARE_API_TOKEN、R2_<NAME>_*）も書き込むか。
    新しい名前に移る間だけ true にする。プロジェクトのワークフローを新しい名前に切り替えたら false に戻す（docs/decisions.md の決定 17）。
    CLOUDFLARE_API_TOKEN には api_tokens の terraform を書き込む。
  EOT
  type        = bool
  default     = false
}

variable "token_rotation" {
  description = "プロジェクト用の鍵（tfstate 用の R2 キー、api_tokens、r2_keys）の世代。値を変えるとすべて作り直す。トークンは無期限なので、漏れた疑いがあるときに上げる"
  type        = number
  default     = 0
}
