terraform {
  # 実際のバージョンは呼び出し側（root の terraform.tf と .terraform.lock.hcl）で固定する。
  # module 側には、動作を確かめた下限だけを書く
  required_version = ">= 1.17"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = ">= 5.29"
    }
    github = {
      source  = "integrations/github"
      version = ">= 6.13"
    }
  }
}
