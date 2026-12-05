terraform {
  required_version = ">= 1.9.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/entra-applications"
  }

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }
}

provider "azuread" {
  tenant_id = var.tenant_id
}
