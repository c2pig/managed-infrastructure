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
  # Workbenches (new-lab.0trust.dev) come from the shared registry; legacy labs from labs.auto.tfvars.json.
  workbenches = jsondecode(file("${path.module}/../workbenches.json")).workbenches
  new_labs    = [for w in local.workbenches : { id = w.id, repo = w.repo, route_path = w.route_path }]

  # Hosts that serve the nine legacy labs. One list drives every legacy destination below.
  # lab. stays in the list until the cleanup step so its legacy paths remain gated during the swap.
  legacy_lab_hosts = ["lab.0trust.dev", "old-lab.0trust.dev"]

  # Host that is about to serve the workbenches. Its hub page stays public; only workbench paths and /api/* are gated.
  workbench_host = "lab.0trust.dev"

  public_lab_destinations = concat(
    flatten([
      for host in local.legacy_lab_hosts : [
        for lab in var.public_labs : {
          type = "public"
          uri  = "${host}${lab.route_path}*"
        }
      ]
    ]),
    [
      for host in local.legacy_lab_hosts : {
        type = "public"
        uri  = "${host}/api/*"
      }
    ],
    [
      for lab in local.new_labs : {
        type = "public"
        uri  = "${local.workbench_host}${lab.route_path}*"
      }
    ],
    # ${local.workbench_host}/api/* is already covered by the legacy host list above.
    length(local.new_labs) > 0 ? [
      {
        type = "public"
        uri  = "new-lab.0trust.dev/*"
      }
    ] : []
  )

  private_lab_destinations = flatten([
    for host in local.legacy_lab_hosts : [
      for lab in var.private_labs : {
        type = "public"
        uri  = "${host}${lab.route_path}*"
      }
    ]
  ])

  # Cloudflare rejects an Access destination for a Pages project that does not exist yet
  # ("domain does not belong to zone"). Set "pages_project": true in workbenches.json once it exists.
  repos_without_pages_project = [for w in local.workbenches : w.repo if !w.pages_project]

  # Every Pages deployment also gets its own <id>.<project>.pages.dev host, which the exact
  # project hostname does not cover, so every lab with a Pages project has those hosts gated.
  # Workbenches are listed newest first to keep the existing Access destination order.
  repos_with_gated_deployment_hosts = concat(
    reverse([for w in local.workbenches : w.repo if w.pages_project]),
    [for lab in concat(var.public_labs, var.private_labs) : lab.repo],
  )

  all_lab_pages_destinations = concat(
    [
      for lab in concat(var.public_labs, var.private_labs, local.new_labs) : {
        type = "public"
        uri  = "${trimprefix(lab.repo, "c2pig/")}.pages.dev"
      } if !contains(local.repos_without_pages_project, lab.repo)
    ],
    [
      for repo in local.repos_with_gated_deployment_hosts : {
        type = "public"
        uri  = "*.${trimprefix(repo, "c2pig/")}.pages.dev"
      }
    ]
  )

  internal_allowlist_includes = concat(
    [
      for email in var.internal_allowlist_emails : {
        email = {
          email = email
        }
      }
    ],
    [
      for domain in var.internal_allowlist_domains : {
        email_domain = {
          domain = domain
        }
      }
    ]
  )

  private_lab_policies = concat(
    length(local.internal_allowlist_includes) > 0 ? [
      {
        id         = cloudflare_zero_trust_access_policy.allow_internal_labs[0].id
        precedence = 1
      }
    ] : [],
    [
      {
        id         = cloudflare_zero_trust_access_policy.deny_others.id
        precedence = length(local.internal_allowlist_includes) > 0 ? 2 : 1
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

resource "cloudflare_zero_trust_access_policy" "allow_internal_labs" {
  count = length(var.private_labs) > 0 && length(local.internal_allowlist_includes) > 0 ? 1 : 0

  account_id       = var.account_id
  name             = "Allow Internal Operators (Private Labs)"
  decision         = "allow"
  session_duration = var.session_duration
  include          = local.internal_allowlist_includes
}

resource "cloudflare_zero_trust_access_application" "private_labs" {
  count = length(var.private_labs) > 0 ? 1 : 0

  account_id                = var.account_id
  name                      = "0trust.dev Private Labs — Internal Allowlist"
  type                      = "self_hosted"
  domain                    = "${local.legacy_lab_hosts[0]}${var.private_labs[0].route_path}*"
  destinations              = local.private_lab_destinations
  session_duration          = var.session_duration
  allowed_idps              = [cloudflare_zero_trust_access_identity_provider.okta.id]
  auto_redirect_to_identity = true
  custom_deny_url           = var.custom_deny_url
  policies                  = local.private_lab_policies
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
  domain          = "0trust-lab-workforce-journey.pages.dev"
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
