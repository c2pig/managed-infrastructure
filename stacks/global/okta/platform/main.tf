data "terraform_remote_state" "entra_applications" {
  backend = "gcs"
  config = {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/entra-applications"
  }
}

resource "okta_group" "temp_security_pass" {
  name        = "temp-security-pass"
  description = "12-hour Security Pass visitors JIT-provisioned via Entra External ID"
}

resource "okta_idp_oidc" "entra_security_pass" {
  name                  = "Entra Security Pass"
  authorization_url     = "https://${var.entra_ext_subdomain}.ciamlogin.com/${var.entra_ext_tenant_id}/oauth2/v2.0/authorize"
  authorization_binding = "HTTP-REDIRECT"
  token_url             = "https://${var.entra_ext_subdomain}.ciamlogin.com/${var.entra_ext_tenant_id}/oauth2/v2.0/token"
  token_binding         = "HTTP-POST"
  jwks_url              = "https://${var.entra_ext_subdomain}.ciamlogin.com/${var.entra_ext_tenant_id}/discovery/v2.0/keys"
  jwks_binding          = "HTTP-REDIRECT"
  user_info_url         = "https://graph.microsoft.com/oidc/userinfo"
  user_info_binding     = "HTTP-REDIRECT"
  issuer_url            = "https://${var.entra_ext_tenant_id}.ciamlogin.com/${var.entra_ext_tenant_id}/v2.0"

  client_id               = data.terraform_remote_state.entra_applications.outputs.okta_federation_client_id
  client_secret           = var.entra_okta_federation_client_secret
  scopes                  = ["openid", "profile", "email"]
  protocol_type           = "OIDC"
  request_signature_scope = "NONE"

  provisioning_action = "AUTO"
  groups_action       = "ASSIGN"
  groups_assignment   = [okta_group.temp_security_pass.id]
  profile_master      = false
  username_template   = "idpuser.email"
  account_link_action = "AUTO"

  lifecycle {
    precondition {
      condition     = var.entra_okta_federation_client_secret != ""
      error_message = "Set TF_VAR_entra_okta_federation_client_secret (secrets.ENTRA_OKTA_FEDERATION_CLIENT_SECRET) — plaintext remote_state secret outputs have been removed."
    }
  }
}

data "okta_user_profile_mapping_source" "user" {}

# Ensure JIT provisioning succeeds when Entra External ID only collects email + displayName
resource "okta_profile_mapping" "entra_to_okta" {
  source_id = okta_idp_oidc.entra_security_pass.id
  target_id = data.okta_user_profile_mapping_source.user.id

  mappings {
    id         = "login"
    expression = "appuser.email"
  }

  mappings {
    id         = "email"
    expression = "appuser.email"
  }

  mappings {
    id         = "displayName"
    expression = "appuser.displayName"
  }

  mappings {
    id         = "firstName"
    expression = "appuser.firstName == null || appuser.firstName == \"\" ? (appuser.displayName == null || appuser.displayName == \"\" ? \"Visitor\" : appuser.displayName) : appuser.firstName"
  }

  mappings {
    id         = "lastName"
    expression = "appuser.lastName == null || appuser.lastName == \"\" ? \"SecurityPass\" : appuser.lastName"
  }
}

data "okta_policy" "idp_discovery" {
  name = "Idp Discovery Policy"
  type = "IDP_DISCOVERY"
}

resource "okta_policy_rule_idp_discovery" "entra_security_pass" {
  policy_id          = data.okta_policy.idp_discovery.id
  name               = "Route Visitors to Entra Security Pass"
  status             = "ACTIVE"
  priority           = 1
  network_connection = "ANYWHERE"

  idp_providers {
    id   = okta_idp_oidc.entra_security_pass.id
    type = "OIDC"
  }
}

resource "okta_app_oauth" "cloudflare_access" {
  label                      = "cloudflare-access"
  type                       = "web"
  grant_types                = ["authorization_code"]
  response_types             = ["code"]
  redirect_uris              = [var.cloudflare_access_callback_uri]
  token_endpoint_auth_method = "client_secret_basic"
  authentication_policy      = okta_app_signon_policy.security_pass.id

  groups_claim {
    type        = "FILTER"
    filter_type = "EQUALS"
    name        = "groups"
    value       = okta_group.temp_security_pass.name
  }
}

resource "okta_app_group_assignment" "cloudflare_access_temp_pass" {
  app_id   = okta_app_oauth.cloudflare_access.id
  group_id = okta_group.temp_security_pass.id
}

# Read-only API Service app for zerotrust-collector (private_key_jwt signed by Cloud KMS; no stored secret).
resource "okta_app_oauth" "telemetry_collector" {
  label                      = "0trust-telemetry-collector"
  type                       = "service"
  grant_types                = ["client_credentials"]
  token_endpoint_auth_method = "private_key_jwt"
  omit_secret                = true

  jwks {
    kid = var.collector_jwk_kid
    kty = "RSA"
    n   = var.collector_jwk_n
    e   = var.collector_jwk_e
  }
}

resource "okta_app_oauth_api_scope" "telemetry_collector_logs" {
  app_id = okta_app_oauth.telemetry_collector.id
  issuer = "https://${var.okta_org_name}.${var.okta_base_url}"
  scopes = ["okta.logs.read"]
}

resource "okta_app_bookmark" "workforce_journey" {
  label                 = "0trust.dev Lab 1 — Workforce Identity"
  url                   = var.lab1_url
  authentication_policy = okta_app_signon_policy.security_pass.id
}

resource "okta_app_group_assignment" "workforce_journey_temp_pass" {
  app_id   = okta_app_bookmark.workforce_journey.id
  group_id = okta_group.temp_security_pass.id
}

locals {
  campus_lab_bookmarks = {
    agentic_transaction = {
      label = "0trust.dev Lab 2 — Agentic Transaction"
      url   = "https://old-lab.0trust.dev/agentic-transaction"
    }
    secops_resilience = {
      label = "0trust.dev Lab 3 — SecOps AI Resilience"
      url   = "https://old-lab.0trust.dev/secops-resilience"
    }
    devsecops_gatekeeper = {
      label = "0trust.dev Lab 4 — DevSecOps Gatekeeper"
      url   = "https://old-lab.0trust.dev/devsecops-gatekeeper"
    }
    sase_tunnel = {
      label = "0trust.dev Lab 5 — SASE & Zero-Trust Tunnel"
      url   = "https://old-lab.0trust.dev/sase-tunnel"
    }
    secops_soar = {
      label = "0trust.dev Lab 6 — SecOps SOAR & Containment"
      url   = "https://old-lab.0trust.dev/secops-soar"
    }
    data_byok = {
      label = "0trust.dev Lab 7 — Data Masking & BYOK"
      url   = "https://old-lab.0trust.dev/data-byok"
    }
    grc_compliance = {
      label = "0trust.dev Lab 8 — GRC Compliance"
      url   = "https://old-lab.0trust.dev/grc-compliance"
    }
    resilience_tabletop = {
      label = "0trust.dev Lab 9 — Resilience Tabletop"
      url   = "https://old-lab.0trust.dev/resilience-tabletop"
    }
  }
}

resource "okta_app_bookmark" "campus_labs" {
  for_each = local.campus_lab_bookmarks

  label                 = each.value.label
  url                   = each.value.url
  authentication_policy = okta_app_signon_policy.security_pass.id
}

resource "okta_app_group_assignment" "campus_labs_temp_pass" {
  for_each = okta_app_bookmark.campus_labs

  app_id   = each.value.id
  group_id = okta_group.temp_security_pass.id
}

resource "okta_app_bookmark" "consultant_workbench_hub" {
  label                 = "0trust.dev — Security Consultant Hub"
  url                   = "https://lab.0trust.dev/"
  authentication_policy = okta_app_signon_policy.security_pass.id
}

resource "okta_app_group_assignment" "consultant_workbench_hub_temp_pass" {
  app_id   = okta_app_bookmark.consultant_workbench_hub.id
  group_id = okta_group.temp_security_pass.id
}

# Skip Okta Verify / Passkey enrollment and 2FA prompts for Entra Security Pass visitors
resource "okta_policy_mfa" "security_pass" {
  name            = "Security Pass — Skip Okta MFA Enrollment"
  status          = "ACTIVE"
  priority        = 1
  is_oie          = true
  groups_included = [okta_group.temp_security_pass.id]

  okta_password = {
    enroll = "REQUIRED"
  }
  okta_email = {
    enroll = "NOT_ALLOWED"
  }
  okta_verify = {
    enroll = "OPTIONAL"
  }
  webauthn = {
    enroll = "OPTIONAL"
  }
}

resource "okta_policy_rule_mfa" "security_pass_skip" {
  policy_id          = okta_policy_mfa.security_pass.id
  name               = "Skip MFA Enrollment for Entra Security Pass"
  status             = "ACTIVE"
  priority           = 1
  enroll             = "NEVER"
  network_connection = "ANYWHERE"
}

resource "okta_app_signon_policy" "security_pass" {
  name        = "Security Pass — 1FA IdP Only"
  description = "Allows temp-security-pass visitors authenticated by Entra External ID without a second Okta factor."
}

resource "okta_app_signon_policy_rule" "security_pass" {
  policy_id                   = okta_app_signon_policy.security_pass.id
  name                        = "Allow Entra Security Pass (1FA)"
  status                      = "ACTIVE"
  priority                    = 1
  access                      = "ALLOW"
  factor_mode                 = "1FA"
  re_authentication_frequency = "PT12H"
  groups_included             = [okta_group.temp_security_pass.id]
}

data "okta_policy" "okta_dashboard" {
  name = "Okta Dashboard"
  type = "ACCESS_POLICY"
}

resource "okta_app_signon_policy_rule" "okta_dashboard_temp_pass" {
  policy_id                   = data.okta_policy.okta_dashboard.id
  name                        = "Allow temp-security-pass to Okta Dashboard (1FA)"
  status                      = "ACTIVE"
  priority                    = 1
  access                      = "ALLOW"
  factor_mode                 = "1FA"
  re_authentication_frequency = "PT12H"
  groups_included             = [okta_group.temp_security_pass.id]
}
