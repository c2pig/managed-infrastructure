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

# Dedicated least-privilege SP for managing Entra External ID user flows via microsoft/msgraph
# (az CLI's first-party token lacks EventListener.ReadWrite.All).
locals {
  userflow_admin_app_roles = {
    "EventListener.ReadWrite.All" = azuread_service_principal.msgraph.app_role_ids["EventListener.ReadWrite.All"]
    "Application.Read.All"        = azuread_service_principal.msgraph.app_role_ids["Application.Read.All"]
  }
}

resource "azuread_application" "userflow_admin" {
  display_name     = "0trust-entra-userflow-admin"
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]

  api {
    requested_access_token_version = 2
  }

  required_resource_access {
    resource_app_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]

    dynamic "resource_access" {
      for_each = local.userflow_admin_app_roles
      content {
        id   = resource_access.value
        type = "Role"
      }
    }
  }
}

resource "azuread_service_principal" "userflow_admin" {
  client_id                    = azuread_application.userflow_admin.client_id
  app_role_assignment_required = false
  owners                       = [data.azuread_client_config.current.object_id]
}

resource "azuread_app_role_assignment" "userflow_admin" {
  for_each = local.userflow_admin_app_roles

  app_role_id         = each.value
  principal_object_id = azuread_service_principal.userflow_admin.object_id
  resource_object_id  = azuread_service_principal.msgraph.object_id
}

resource "azuread_application_password" "userflow_admin" {
  application_id    = azuread_application.userflow_admin.id
  display_name      = "0trust-entra-userflow-admin-msgraph"
  end_date_relative = var.client_secret_end_date_relative
}

resource "msgraph_resource" "email_otp_signup_flow" {
  url = "identity/authenticationEventsFlows"

  body = {
    "@odata.type" = "#microsoft.graph.externalUsersSelfServiceSignUpEventsFlow"
    displayName   = "0trust Security Pass Email OTP"
    description   = "Self-service sign-up and sign-in with Email OTP for 0trust-okta-federation"
    onAuthenticationMethodLoadStart = {
      "@odata.type" = "#microsoft.graph.onAuthenticationMethodLoadStartExternalUsersSelfServiceSignUp"
      identityProviders = [
        {
          id = "EmailOtpSignup-OAUTH"
        }
      ]
    }
    onInteractiveAuthFlowStart = {
      "@odata.type"   = "#microsoft.graph.onInteractiveAuthFlowStartExternalUsersSelfServiceSignUp"
      isSignUpAllowed = true
    }
    onAttributeCollection = {
      "@odata.type" = "#microsoft.graph.onAttributeCollectionExternalUsersSelfServiceSignUp"
      attributes = [
        {
          id = "email"
        },
        {
          id = "displayName"
        }
      ]
      attributeCollectionPage = {
        views = [
          {
            title = "Create your 0trust Security Pass"
            inputs = [
              {
                attribute        = "email"
                label            = "Email Address"
                inputType        = "text"
                required         = true
                hidden           = false
                editable         = false
                writeToDirectory = true
              },
              {
                attribute        = "displayName"
                label            = "Display Name"
                inputType        = "text"
                required         = true
                hidden           = false
                editable         = true
                writeToDirectory = true
              }
            ]
          }
        ]
      }
    }
    onUserCreateStart = {
      "@odata.type"    = "#microsoft.graph.onUserCreateStartExternalUsersSelfServiceSignUp"
      userTypeToCreate = "member"
    }
  }

  depends_on = [azuread_app_role_assignment.userflow_admin]

  lifecycle {
    ignore_changes = [body]
  }
}

resource "msgraph_resource_action" "attach_okta_federation" {
  resource_url = "identity/authenticationEventsFlows/${msgraph_resource.email_otp_signup_flow.id}/conditions/applications"
  action       = "includeApplications"
  method       = "POST"

  body = {
    "@odata.type" = "#microsoft.graph.authenticationConditionApplication"
    appId         = azuread_application.okta_federation.client_id
  }
}

# Dedicated least-privilege SP for the 12-Hour Campus Cleanup Cloudflare Worker
# (Phase 4: User.ReadWrite.All only, bounded 180d client secret).
locals {
  campus_cleanup_app_roles = {
    "User.ReadWrite.All" = azuread_service_principal.msgraph.app_role_ids["User.ReadWrite.All"]
  }
}

resource "azuread_application" "campus_cleanup" {
  display_name     = "0trust-campus-cleanup"
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]

  api {
    requested_access_token_version = 2
  }

  required_resource_access {
    resource_app_id = data.azuread_application_published_app_ids.well_known.result["MicrosoftGraph"]

    dynamic "resource_access" {
      for_each = local.campus_cleanup_app_roles
      content {
        id   = resource_access.value
        type = "Role"
      }
    }
  }
}

resource "azuread_service_principal" "campus_cleanup" {
  client_id                    = azuread_application.campus_cleanup.client_id
  app_role_assignment_required = false
  owners                       = [data.azuread_client_config.current.object_id]
}

resource "azuread_app_role_assignment" "campus_cleanup" {
  for_each = local.campus_cleanup_app_roles

  app_role_id         = each.value
  principal_object_id = azuread_service_principal.campus_cleanup.object_id
  resource_object_id  = azuread_service_principal.msgraph.object_id
}

resource "azuread_application_password" "campus_cleanup" {
  application_id    = azuread_application.campus_cleanup.id
  display_name      = "0trust-campus-cleanup-msgraph"
  end_date_relative = var.client_secret_end_date_relative
}
