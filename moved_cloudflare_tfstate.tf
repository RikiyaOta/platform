# cloudflare-project を cloudflare-tfstate と cloudflare-credentials に分けたときの、state の移動。
# tfstate 用バケットと、その R2 キーを <project>_cloudflare から <project>_tfstate に移す（作り直さない）。
# apply が済んだら、このファイルは消してよい。
#
# cloudflare-tfstate の terraform_data.token_rotation は新しく作られる。
# 作られても replace_triggered_by は動かないので、tfstate 用の R2 キーは作り直されない。

moved {
  from = module.rss_news_site_cloudflare.cloudflare_r2_bucket.tfstate
  to   = module.rss_news_site_tfstate.cloudflare_r2_bucket.tfstate
}

moved {
  from = module.rss_news_site_cloudflare.cloudflare_account_token.tfstate
  to   = module.rss_news_site_tfstate.cloudflare_account_token.tfstate
}

moved {
  from = module.kaidoki_cloudflare.cloudflare_r2_bucket.tfstate
  to   = module.kaidoki_tfstate.cloudflare_r2_bucket.tfstate
}

moved {
  from = module.kaidoki_cloudflare.cloudflare_account_token.tfstate
  to   = module.kaidoki_tfstate.cloudflare_account_token.tfstate
}

moved {
  from = module.nostr_backup_cloudflare.cloudflare_r2_bucket.tfstate
  to   = module.nostr_backup_tfstate.cloudflare_r2_bucket.tfstate
}

moved {
  from = module.nostr_backup_cloudflare.cloudflare_account_token.tfstate
  to   = module.nostr_backup_tfstate.cloudflare_account_token.tfstate
}
