data "azuread_client_config" "current" {}

data "azuread_application_published_app_ids" "well_known" {}

resource "azuread_service_principal" "msgraph" {
  client_id    = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
  use_existing = true
}

# Microsoft Graph application permissions required for Lab 1 CIAM SCIM / JIT demo:
# - User.ReadWrite.All: create/update/disable ephemeral lab users in the dedicated CIAM tenant.
# - GroupMember.ReadWrite.All: add/remove lab users in the 15-minute JIT privileged security group.
# Least-privilege note: this app MUST only be provisioned inside a dedicated, isolated Entra
# External ID (CIAM) demo tenant (never a production workforce tenant). In production tenants,
# replace tenant-wide Graph app roles with Administrative Unit (AU)-scoped custom roles or
# PIM for Groups.
locals {
  graph_app_roles = {
    "User.ReadWrite.All"        = azuread_service_principal.msgraph.app_role_ids["User.ReadWrite.All"]
    "GroupMember.ReadWrite.All" = azuread_service_principal.msgraph.app_role_ids["GroupMember.ReadWrite.All"]
  }
}

resource "azuread_application" "ciam" {
  display_name     = var.app_display_name
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]

  api {
    requested_access_token_version = 2
  }

  # Auth Code + PKCE only — legacy OAuth implicit grant disabled.
  web {
    redirect_uris = var.redirect_uris
    implicit_grant {
      id_token_issuance_enabled     = false
      access_token_issuance_enabled = false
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

resource "azuread_service_principal" "ciam" {
  client_id                    = azuread_application.ciam.client_id
  app_role_assignment_required = false
  owners                       = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_password" "ciam" {
  application_id    = azuread_application.ciam.id
  display_name      = "${var.app_display_name}-pages"
  end_date_relative = var.client_secret_end_date_relative

  lifecycle {
    ignore_changes = [
      display_name,
      end_date_relative,
    ]
  }
}

resource "azuread_app_role_assignment" "graph_perms" {
  for_each = local.graph_app_roles

  app_role_id         = each.value
  principal_object_id = azuread_service_principal.ciam.object_id
  resource_object_id  = azuread_service_principal.msgraph.object_id
}

resource "azuread_group" "privileged" {
  display_name     = var.privileged_group_name
  description      = "15-minute JIT elevated group for Workforce Identity Lifecycle lab"
  security_enabled = true
  mail_enabled     = false
  owners           = [data.azuread_client_config.current.object_id]

  lifecycle {
    ignore_changes = [owners]
  }
}
