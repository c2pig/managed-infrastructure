terraform {
  required_version = ">= 1.11.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/gcp-foundation"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.26.0, < 7.0.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7.0, < 4.0.0"
    }
  }
}
