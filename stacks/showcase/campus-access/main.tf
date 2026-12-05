data "terraform_remote_state" "okta" {
  backend = "gcs"
  config = {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/okta"
  }
}

data "terraform_remote_state" "cloudflare_access" {
  backend = "gcs"
  config = {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/cloudflare-access"
  }
}

resource "cloudflare_zero_trust_access_identity_provider" "okta" {
  account_id = var.account_id
  name       = "Okta (0trust.dev Security Pass)"
  type       = "okta"

  config = {
    okta_account  = var.okta_account
    client_id     = data.terraform_remote_state.okta.outputs.cloudflare_app_client_id
    client_secret = data.terraform_remote_state.okta.outputs.cloudflare_app_client_secret
  }
}

resource "cloudflare_zero_trust_access_policy" "allow_temp_security_pass" {
  account_id       = var.account_id
  name             = "Allow Okta temp-security-pass"
  decision         = "allow"
  session_duration = var.session_duration

  include = [
    {
      okta = {
        identity_provider_id = cloudflare_zero_trust_access_identity_provider.okta.id
        name                 = var.okta_group_name
      }
    }
  ]
}

resource "cloudflare_zero_trust_access_policy" "deny_others" {
  account_id = var.account_id
  name       = "Deny non-pass visitors"
  decision   = "deny"

  include = [
    {
      everyone = {}
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "lab1_workforce_journey" {
  account_id                = var.account_id
  name                      = "0trust.dev Lab 1 — Workforce Identity"
  type                      = "self_hosted"
  domain                    = var.app_domain
  session_duration          = var.session_duration
  allowed_idps              = [cloudflare_zero_trust_access_identity_provider.okta.id]
  auto_redirect_to_identity = true
  custom_deny_url           = var.custom_deny_url

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.allow_temp_security_pass.id
      precedence = 1
    },
    {
      id         = cloudflare_zero_trust_access_policy.deny_others.id
      precedence = 2
    }
  ]
}
