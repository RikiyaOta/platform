# プロジェクトごとに、必要なモジュールだけを使う（docs/architecture.md）
# - github-repository:  リポジトリ、ブランチ保護、Environment と Secrets/Variables
# - cloudflare-tfstate:     tfstate 用バケットと、その R2 キー。プロジェクトが Terraform を持つときだけ
# - cloudflare-credentials: プロジェクト用の鍵（Cloudflare API トークン、アプリ用バケットの R2 キー）
# 鍵は github-repository に渡して Environment に書き込む

module "rss_news_site_github" {
  source = "./modules/github-repository"

  name        = "rss-news-site"
  description = "RSS で収集した記事をニュースサイトのようにまとめる個人用サイト。RikiyaOtaの個人利用を公開しているだけ。"
  visibility  = "public"

  # ci.yml のジョブ
  required_status_checks = ["check", "e2e"]

  environment_secrets = merge(
    module.rss_news_site_tfstate.environment_secrets,
    module.rss_news_site_cloudflare.environment_secrets,
  )
  environment_variables = merge(
    module.rss_news_site_tfstate.environment_variables,
    module.rss_news_site_cloudflare.environment_variables,
  )
}

module "rss_news_site_tfstate" {
  source = "./modules/cloudflare-tfstate"

  name                  = "rss-news-site"
  cloudflare_account_id = var.cloudflare_account_id
}

module "rss_news_site_cloudflare" {
  source = "./modules/cloudflare-credentials"

  name                  = "rss-news-site"
  cloudflare_account_id = var.cloudflare_account_id

  # D1 の権限はデータベースごとに絞れず、アカウント内のすべての D1 に効く
  api_tokens = {
    # Terraform の plan / apply だけで使う（rss-news-site の Terraform は D1 だけを管理している）
    terraform = {
      account = ["D1 Write"]
    }

    # deploy.yml だけで使う（D1 の migrations と wrangler deploy）
    deploy = {
      account = [
        "Workers Scripts Write",
        "D1 Write", # wrangler d1 migrations apply
      ]
      zones = {
        "rikiyaota.kyoto" = [
          "DNS Write",
          "Workers Routes Write", # wrangler.jsonc の独自ドメイン（rss-news.rikiyaota.kyoto）
        ]
      }
    }

    # 記事の収集（fetch-and-score-pipeline.yml）と再スコア（rescore-articles.yml）だけで使う。
    # 外部の依存（npm）が定期的に動くジョブなので、D1 の読み書きだけにする
    pipeline = {
      account = ["D1 Write"]
    }
  }
}

module "kaidoki_github" {
  source = "./modules/github-repository"

  name        = "kaidoki"
  description = "近所のスーパーのチラシを解析して自分用オススメ情報を教えるシステム。"
  visibility  = "public"

  environment_secrets = merge(
    module.kaidoki_tfstate.environment_secrets,
    module.kaidoki_cloudflare.environment_secrets,
  )
  environment_variables = merge(
    module.kaidoki_tfstate.environment_variables,
    module.kaidoki_cloudflare.environment_variables,
    {
      # kaidoki の Access アプリケーションが参照する共有ポリシー（access.tf）
      ACCESS_OWNER_POLICY_ID = cloudflare_zero_trust_access_policy.owner.id
    },
  )
}

module "kaidoki_tfstate" {
  source = "./modules/cloudflare-tfstate"

  name                  = "kaidoki"
  cloudflare_account_id = var.cloudflare_account_id
}

module "kaidoki_cloudflare" {
  source = "./modules/cloudflare-credentials"

  name                  = "kaidoki"
  cloudflare_account_id = var.cloudflare_account_id

  api_tokens = {
    # Terraform の plan / apply だけで使う
    terraform = {
      account = [
        "Access: Apps Write",       # Access アプリケーション（ポリシーは書き換えられない。共有ポリシーを守るため）
        "Workers Scripts Write",    # 独自ドメインの割り当て
        "Workers R2 Storage Write", # アプリ用バケット kaidoki-data の作成（decisions 10）
      ]
      zones = {
        "rikiyaota.kyoto" = [
          "Zone Read",
          "DNS Write",
          "Workers Routes Write", # 独自ドメイン
        ]
      }
    }

    # deploy.yml の wrangler deploy だけで使う。外部の依存（npm）が動くジョブなので、Terraform 用の強い権限は渡さない（decisions 17）。
    # wrangler.jsonc にルートや独自ドメインがないので、ゾーンの権限は要らない
    deploy = {
      account = ["Workers Scripts Write"]
    }
  }

  r2_keys = {
    # deploy.yml が site-data.json を取るときに使う（読み取りだけ）。
    # アカウント全体に効く R2 の権限をデプロイのジョブに渡さないため（decisions 15）
    deploy = { bucket = "kaidoki-data", access = "read" }
  }
}

module "nostr_backup_github" {
  source = "./modules/github-repository"

  name        = "nostr-backup"
  description = "Nostr の自分のイベントを外部リレーから R2 にバックアップする"
  visibility  = "public"

  environment_secrets = merge(
    module.nostr_backup_tfstate.environment_secrets,
    module.nostr_backup_cloudflare.environment_secrets,
  )
  environment_variables = merge(
    module.nostr_backup_tfstate.environment_variables,
    module.nostr_backup_cloudflare.environment_variables,
  )
}

module "nostr_backup_tfstate" {
  source = "./modules/cloudflare-tfstate"

  name                  = "nostr-backup"
  cloudflare_account_id = var.cloudflare_account_id
}

module "nostr_backup_cloudflare" {
  source = "./modules/cloudflare-credentials"

  name                  = "nostr-backup"
  cloudflare_account_id = var.cloudflare_account_id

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

# デプロイ用のトークンは、今のところリポジトリの Actions Secrets に手動で置いたものを使っている
module "homepage_github" {
  source = "./modules/github-repository"

  name         = "homepage"
  description  = "RikiyaOtaのホームページ"
  homepage_url = "https://rikiyaota.kyoto"
  visibility   = "public"

  # ci.yml のジョブ（name で指定したもの）
  required_status_checks = ["Pinact, Typecheck, Test & Bundle"]
}
