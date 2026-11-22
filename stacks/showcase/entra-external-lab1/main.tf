data "azuread_client_config" "current" {}

data "azuread_application_published_app_ids" "well_known" {}

resource "azuread_service_principal" "msgraph" {
  client_id    = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
  use_existing = true
}

locals {
  graph_app_roles = {
    "User.ReadWrite.All"        = azuread_service_principal.msgraph.app_role_ids["User.ReadWrite.All"]
    "GroupMember.ReadWrite.All" = azuread_service_principal.msgraph.app_role_ids["GroupMember.ReadWrite.All"]
  }
}

resource "azuread_application" "lab1_ciam" {
  display_name     = var.app_display_name
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]

  api {
    requested_access_token_version = 2
  }

  web {
    redirect_uris = var.redirect_uris
    implicit_grant {
      id_token_issuance_enabled = true
    }
  }

  required_resource_access {
    resource_app_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]

    dynamic "resource_access" {
      for_each = local.graph_app_roles
      content {
        id   = resource_access.value
        type = "Role"
      }
    }
  }
}

resource "azuread_service_principal" "lab1_ciam" {
  client_id                    = azuread_application.lab1_ciam.client_id
  app_role_assignment_required = false
  owners                       = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_password" "lab1_ciam" {
  application_id = azuread_application.lab1_ciam.id
  display_name   = "0trust-dev-cloudflare-pages"
}

resource "azuread_app_role_assignment" "graph_perms" {
  for_each = local.graph_app_roles

  app_role_id         = each.value
  principal_object_id = azuread_service_principal.lab1_ciam.object_id
  resource_object_id  = azuread_service_principal.msgraph.object_id
}

resource "azuread_group" "lab1_privileged" {
  display_name     = var.privileged_group_name
  description      = "15-minute JIT elevated group for 0trust.dev Lab 1 (managed via iam-demo pam-api / Graph)"
  security_enabled = true
  mail_enabled     = false
  owners           = [data.azuread_client_config.current.object_id]
}
