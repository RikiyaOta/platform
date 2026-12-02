# プロジェクトごとに、必要なモジュールだけを使う（docs/architecture.md）
# - github-repository:  リポジトリ、ブランチ保護、Environment と Secrets/Variables
# - cloudflare-project: tfstate 用バケット、プロジェクト用の鍵。鍵は github-repository に渡して Environment に書き込む

# リポジトリは platform で管理していない。tfstate 用バケットだけを置く
module "rss_news_site_cloudflare" {
  source = "./modules/cloudflare-project"

  name                  = "rss-news-site"
  cloudflare_account_id = var.cloudflare_account_id
  issue_credentials     = false
}

module "kaidoki_github" {
  source = "./modules/github-repository"

  name        = "kaidoki"
  description = "近所のスーパーのチラシを解析して自分用オススメ情報を教えるシステム。"
  visibility  = "public"

  environment_secrets = module.kaidoki_cloudflare.environment_secrets
  environment_variables = merge(module.kaidoki_cloudflare.environment_variables, {
    # kaidoki の Access アプリケーションが参照する共有ポリシー（access.tf）
    ACCESS_OWNER_POLICY_ID = cloudflare_zero_trust_access_policy.owner.id
  })
}

module "kaidoki_cloudflare" {
  source = "./modules/cloudflare-project"

  name                  = "kaidoki"
  cloudflare_account_id = var.cloudflare_account_id

  # 新しい名前への切り替えが済むまで、古い名前でも書き込む（decisions 17）
  legacy_secret_names = true

  api_tokens = {
    # kaidoki の CI（Terraform と wrangler deploy）で使う
    terraform = {
      account = [
        "Access: Apps Write",       # Access アプリケーション（ポリシーは書き換えられない。共有ポリシーを守るため）
        "Workers Scripts Write",    # wrangler deploy、独自ドメインの割り当て
        "Workers R2 Storage Write", # アプリ用バケット kaidoki-data の作成と読み出し（decisions 10）
      ]
      zones = {
        "rikiyaota.kyoto" = [
          "Zone Read",
          "DNS Write",
          "Workers Routes Write", # 独自ドメイン
        ]
      }
    }
  }
}

module "nostr_backup_github" {
  source = "./modules/github-repository"

  name        = "nostr-backup"
  description = "Nostr の自分のイベントを外部リレーから R2 にバックアップする"
  visibility  = "public"

  environment_secrets   = module.nostr_backup_cloudflare.environment_secrets
  environment_variables = module.nostr_backup_cloudflare.environment_variables
}

module "nostr_backup_cloudflare" {
  source = "./modules/cloudflare-project"

  name                  = "nostr-backup"
  cloudflare_account_id = var.cloudflare_account_id

  # 新しい名前への切り替えが済むまで、古い名前でも書き込む（decisions 17）
  legacy_secret_names = true

  api_tokens = {
    # nostr-backup の CI（Terraform だけ）で使う。日次処理には渡さない
    terraform = {
      account = [
        "Workers R2 Storage Write", # アプリ用バケット nostr-backup-data の作成（decisions 10）
      ]
    }
  }

  # 日次のバックアップ処理（backup.yml / sweep.yml）だけが使う
  r2_keys = {
    backup = { bucket = "nostr-backup-data", access = "write" }
  }
}
