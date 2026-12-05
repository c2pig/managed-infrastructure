data "azuread_client_config" "current" {}

data "azuread_application_published_app_ids" "well_known" {}

resource "azuread_service_principal" "msgraph" {
  client_id    = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]
  use_existing = true
}

locals {
  delegated_scopes = {
    "openid"  = azuread_service_principal.msgraph.oauth2_permission_scope_ids["openid"]
    "profile" = azuread_service_principal.msgraph.oauth2_permission_scope_ids["profile"]
    "email"   = azuread_service_principal.msgraph.oauth2_permission_scope_ids["email"]
  }
}

resource "azuread_application" "okta_federation" {
  display_name     = var.app_display_name
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]

  api {
    requested_access_token_version = 2
  }

  # Authorization Code flow only — legacy implicit grant disabled.
  web {
    redirect_uris = [var.okta_callback_uri]
    implicit_grant {
      id_token_issuance_enabled     = false
      access_token_issuance_enabled = false
    }
  }

  optional_claims {
    id_token {
      name = "email"
    }
    id_token {
      name = "name"
    }
    access_token {
      name = "email"
    }
    access_token {
      name = "name"
    }
  }

  required_resource_access {
    resource_app_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]

    dynamic "resource_access" {
      for_each = local.delegated_scopes
      content {
        id   = resource_access.value
        type = "Scope"
      }
    }
  }
}

resource "azuread_service_principal" "okta_federation" {
  client_id                    = azuread_application.okta_federation.client_id
  app_role_assignment_required = false
  owners                       = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal_delegated_permission_grant" "okta_federation" {
  service_principal_object_id          = azuread_service_principal.okta_federation.object_id
  resource_service_principal_object_id = azuread_service_principal.msgraph.object_id
  claim_values                         = ["openid", "profile", "email"]
}

resource "azuread_application_password" "okta_federation" {
  application_id    = azuread_application.okta_federation.id
  display_name      = "${var.app_display_name}-okta"
  end_date_relative = var.client_secret_end_date_relative
}
