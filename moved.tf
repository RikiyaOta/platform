# projects.tf にプロジェクトごとの module を書いていたときの state を、projects.yaml から作る module に移す。
# apply したあとは消してもよい

moved {
  from = module.rss_news_site_github
  to   = module.github["rss-news-site"]
}

moved {
  from = module.rss_news_site_cloudflare
  to   = module.cloudflare["rss-news-site"]
}

moved {
  from = module.kaidoki_github
  to   = module.github["kaidoki"]
}

moved {
  from = module.kaidoki_cloudflare
  to   = module.cloudflare["kaidoki"]
}

moved {
  from = module.nostr_backup_github
  to   = module.github["nostr-backup"]
}

moved {
  from = module.nostr_backup_cloudflare
  to   = module.cloudflare["nostr-backup"]
}

moved {
  from = module.homepage_github
  to   = module.github["homepage"]
}
