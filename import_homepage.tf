# homepage の GitHub リポジトリと main の ruleset を取り込む（docs/migration.md）。
# apply が済んだら、このファイルは消してよい。

import {
  to = module.homepage_github.github_repository.this
  id = "homepage"
}

import {
  to = module.homepage_github.github_repository_ruleset.main
  id = "homepage:24553906"
}
