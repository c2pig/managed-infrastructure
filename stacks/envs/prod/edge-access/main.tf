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
  public_lab_destinations = concat(
    [
      for lab in var.public_labs : {
        type = "public"
        uri  = "lab.0trust.dev${lab.route_path}*"
      }
    ],
    [
      {
        type = "public"
        uri  = "lab.0trust.dev/api/*"
      }
    ],
    length(var.new_labs) > 0 ? [
      {
        type = "public"
        uri  = "new-lab.0trust.dev/*"
      }
    ] : []
  )

  private_lab_destinations = [
    for lab in var.private_labs : {
      type = "public"
      uri  = "lab.0trust.dev${lab.route_path}*"
    }
  ]

  # Cloudflare rejects an Access destination for a Pages project that does not exist yet
  # ("domain does not belong to zone"). Remove a repo from this list once its project is created.
  repos_without_pages_project = ["c2pig/0trust-workforce-identity", "c2pig/0trust-agent-federated-identity"] # agent-federated-identity: remove (and add to repos_with_gated_deployment_hosts) once its Pages project exists

  # Every Pages deployment also gets its own <id>.<project>.pages.dev host, which the exact
  # project hostname does not cover. Repos listed here have those hosts gated too.
  repos_with_gated_deployment_hosts = [
    "c2pig/0trust-sase-data-secops",
    "c2pig/0trust-devsecops-supply-chain",
    "c2pig/0trust-agentic-ai-security",
    "c2pig/0trust-lab-workforce-journey",
    "c2pig/0trust-lab-agentic-transaction",
    "c2pig/0trust-lab-secops-resilience",
    "c2pig/0trust-lab-devsecops-gatekeeper",
    "c2pig/0trust-lab-sase-tunnel",
    "c2pig/0trust-lab-secops-soar",
    "c2pig/0trust-lab-data-byok",
    "c2pig/0trust-lab-grc-compliance",
    "c2pig/0trust-lab-resilience-tabletop",
  ]

  all_lab_pages_destinations = concat(
    [
      for lab in concat(var.public_labs, var.private_labs, var.new_labs) : {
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
      id         = cloudflare_zero_trust_access_policy.deny_others.id
      precedence = 2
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
  domain                    = "lab.0trust.dev${var.private_labs[0].route_path}*"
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
