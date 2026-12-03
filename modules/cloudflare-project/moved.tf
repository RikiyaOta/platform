# issue_credentials（鍵を発行しない設定）を消したときの、state の移動。
# モジュールの中に書いているので、このモジュールを使うすべてのプロジェクトに効く。消さずに残しておいてよい
# （古い state のまま apply しても、作り直しにならないようにするため）。

moved {
  from = terraform_data.token_rotation[0]
  to   = terraform_data.token_rotation
}

moved {
  from = cloudflare_account_token.tfstate[0]
  to   = cloudflare_account_token.tfstate
}
