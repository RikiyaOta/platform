# rss-news-site の GitHub リポジトリと main の ruleset を取り込む（docs/migration.md）。
# apply が済んだら、このファイルは消してよい。

import {
  to = module.rss_news_site_github.github_repository.this
  id = "rss-news-site"
}

import {
  to = module.rss_news_site_github.github_repository_ruleset.main
  id = "rss-news-site:21024434"
}
