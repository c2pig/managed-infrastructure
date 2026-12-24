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
    client_secret    = var.okta_client_secret
    scopes           = ["openid", "email", "profile", "groups"]
    claims           = ["name", "groups"]
    email_claim_name = "email"
    pkce_enabled     = true
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = var.okta_client_secret != ""
      error_message = "Set TF_VAR_okta_client_secret (secrets.OKTA_CLOUDFLARE_CLIENT_SECRET) — plaintext remote_state secret outputs have been removed."
    }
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

locals {
  # Workbenches (lab.0trust.dev) come from the shared registry.
  workbenches = jsondecode(file("${path.module}/../workbenches.json")).workbenches

  # Host that serves the workbenches. Its hub page stays public; only workbench paths and /api/* are gated.
  workbench_host = "lab.0trust.dev"

  public_lab_destinations = concat(
    [
      for lab in local.workbenches : {
        type = "public"
        uri  = "${local.workbench_host}${lab.route_path}*"
      }
    ],
    [
      {
        type = "public"
        uri  = "${local.workbench_host}/api/*"
      }
    ]
  )

  # Cloudflare rejects an Access destination for a Pages project that does not exist yet
  # ("domain does not belong to zone"). Set "pages_project": true in workbenches.json once it exists.
  # Every Pages deployment also gets its own <id>.<project>.pages.dev host, which the exact
  # project hostname does not cover, so those hosts are gated too.
  pages_repos = [for w in local.workbenches : w.repo if w.pages_project]

  all_lab_pages_destinations = concat(
    [
      for repo in local.pages_repos : {
        type = "public"
        uri  = "${trimprefix(repo, "c2pig/")}.pages.dev"
      }
    ],
    # Workbenches are listed newest first to keep the existing Access destination order.
    [
      for repo in reverse(local.pages_repos) : {
        type = "public"
        uri  = "*.${trimprefix(repo, "c2pig/")}.pages.dev"
      }
    ]
  )
}

resource "cloudflare_zero_trust_access_application" "lab1_workforce_journey" {
  account_id                = var.account_id
  name                      = "0trust.dev Campus Labs — Security Pass"
  type                      = "self_hosted"
  domain                    = var.app_domain
  destinations              = local.public_lab_destinations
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
      id         = cloudflare_zero_trust_access_policy.allow_e2e_service_token.id
      precedence = 2
    },
    {
      id         = cloudflare_zero_trust_access_policy.deny_others.id
      precedence = 3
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
  account_id      = var.account_id
  name            = "0trust.dev Raw Pages Origins (Router-Only)"
  type            = "self_hosted"
  domain          = local.all_lab_pages_destinations[0].uri
  destinations    = local.all_lab_pages_destinations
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

# Automated end-to-end tests (Playwright / smoke scripts) authenticate to the lab Access app
# with this token instead of an interactive login. Distinct from the router's Pages-origin token
# so it can be rotated or revoked on its own. Secret is exposed only as a sensitive output.
resource "cloudflare_zero_trust_access_service_token" "e2e_tests" {
  account_id = var.account_id
  name       = "0trust.dev E2E Tests Service Token"
  duration   = "8760h"
}

resource "cloudflare_zero_trust_access_policy" "allow_e2e_service_token" {
  account_id = var.account_id
  name       = "Allow E2E Tests Service Token"
  decision   = "non_identity"

  include = [
    {
      service_token = {
        token_id = cloudflare_zero_trust_access_service_token.e2e_tests.id
      }
    }
  ]
}
