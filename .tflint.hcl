# tflint の設定。PR の check ワークフローで `tflint --recursive` を実行する。
# Cloudflare と GitHub のルールセットはないので、tflint に組み込みの Terraform 用ルールだけを使う
# （組み込みなので `tflint --init` でのダウンロードは要らない）。

config {
  # ローカルの module（modules/ 以下）を呼び出している箇所も調べる
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# recommended に含まれないルールのうち、今の書き方に合うものを足す

# 名前は snake_case にする
rule "terraform_naming_convention" {
  enabled = true
}

# variable と output には description を書く
rule "terraform_documented_variables" {
  enabled = true
}

rule "terraform_documented_outputs" {
  enabled = true
}

# コメントは # で書く（// は使わない）
rule "terraform_comment_syntax" {
  enabled = true
}
