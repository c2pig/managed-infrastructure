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
  type       = "oidc"

  config = {
    auth_url         = "${var.okta_account}/oauth2/v1/authorize"
    token_url        = "${var.okta_account}/oauth2/v1/token"
    certs_url        = "${var.okta_account}/oauth2/v1/keys"
    client_id        = data.terraform_remote_state.okta.outputs.cloudflare_app_client_id
    client_secret    = data.terraform_remote_state.okta.outputs.cloudflare_app_client_secret
    scopes           = ["openid", "email", "profile", "groups"]
    claims           = ["name", "groups"]
    email_claim_name = "email"
    pkce_enabled     = true
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "cloudflare_zero_trust_access_policy" "allow_temp_security_pass" {
  account_id       = var.account_id
  name             = "Allow Okta temp-security-pass"
  decision         = "allow"
  session_duration = var.session_duration

  include = [
    {
      oidc = {
        identity_provider_id = cloudflare_zero_trust_access_identity_provider.okta.id
        claim_name           = "groups"
        claim_value          = var.okta_group_name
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
  account_id = var.account_id
  name       = "0trust.dev Campus Labs — Security Pass"
  type       = "self_hosted"
  domain     = var.app_domain
  destinations = [
    {
      type = "public"
      uri  = "lab.0trust.dev/workforce-journey*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/agentic-transaction*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/secops-resilience*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/devsecops-gatekeeper*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/sase-tunnel*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/secops-soar*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/data-byok*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/grc-compliance*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/resilience-tabletop*"
    },
    {
      type = "public"
      uri  = "lab.0trust.dev/api/*"
    },
  ]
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

resource "cloudflare_zero_trust_access_service_token" "lab_router_pages_origin" {
  account_id = var.account_id
  name       = "0trust-lab-router Pages Origin Service Token"
  duration   = "forever"
}

resource "cloudflare_zero_trust_access_policy" "allow_lab_router_service_token" {
  account_id = var.account_id
  name       = "Allow 0trust-lab-router Service Token"
  decision   = "non_identity"

  include = [
    {
      service_token = {
        token_id = cloudflare_zero_trust_access_service_token.lab_router_pages_origin.id
      }
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "pages_origins" {
  account_id = var.account_id
  name       = "0trust.dev Raw Pages Origins (Router-Only)"
  type       = "self_hosted"
  domain     = "0trust-lab-workforce-journey.pages.dev"
  destinations = [
    {
      type = "public"
      uri  = "0trust-lab-workforce-journey.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-agentic-transaction.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-secops-resilience.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-devsecops-gatekeeper.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-sase-tunnel.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-secops-soar.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-data-byok.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-grc-compliance.pages.dev"
    },
    {
      type = "public"
      uri  = "0trust-lab-resilience-tabletop.pages.dev"
    },
  ]
  custom_deny_url = var.custom_deny_url

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.allow_lab_router_service_token.id
      precedence = 1
    },
    {
      id         = cloudflare_zero_trust_access_policy.deny_others.id
      precedence = 2
    }
  ]
}
