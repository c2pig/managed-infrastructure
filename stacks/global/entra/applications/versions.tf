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
    msgraph = {
      source  = "microsoft/msgraph"
      version = "~> 0.6"
    }
  }
}

provider "azuread" {
  tenant_id = var.tenant_id
}

provider "msgraph" {
  tenant_id     = var.tenant_id
  client_id     = azuread_application.userflow_admin.client_id
  client_secret = azuread_application_password.userflow_admin.value
  # Authenticate with this app's Terraform-generated secret, not the job-wide ARM_USE_OIDC used by azuread.
  use_oidc = false
}
