terraform {
  required_version = ">= 1.9.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/cloudflare-access"
  }

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}
