terraform {
  required_version = ">= 1.9.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/entra"
  }

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }
}
