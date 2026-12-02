# cloudflare-project の鍵を api_tokens / r2_keys に一般化したときの state の移動（docs/decisions.md の決定 17）。
# トークンは作り直さない。apply が済んだら、このファイルは消してよい。

moved {
  from = module.kaidoki_cloudflare.cloudflare_account_token.project[0]
  to   = module.kaidoki_cloudflare.cloudflare_account_token.api["terraform"]
}

moved {
  from = module.nostr_backup_cloudflare.cloudflare_account_token.project[0]
  to   = module.nostr_backup_cloudflare.cloudflare_account_token.api["terraform"]
}

moved {
  from = module.nostr_backup_cloudflare.cloudflare_account_token.app_r2["backup"]
  to   = module.nostr_backup_cloudflare.cloudflare_account_token.r2["backup"]
}
