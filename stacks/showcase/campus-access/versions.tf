terraform {
  required_version = ">= 1.9.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/campus-access"
  }

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

provider "cloudflare" {
  # Reads CLOUDFLARE_API_TOKEN from environment variable; never hardcode or commit tokens.
}
