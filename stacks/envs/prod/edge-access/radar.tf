# Threat radar: a private Pages site (0trust-Learn-It/0trust-threat-radar) behind Cloudflare Access.
# Not a lab: no router path, no GCP deployer. Only the named person may open it, signed in with Okta.

variable "radar_pages_project" {
  type        = string
  default     = "0trust-threat-radar"
  description = "Cloudflare Pages project that serves the threat radar."
}

variable "radar_allowed_email" {
  type        = string
  default     = ""
  description = "Email allowed to open the threat radar (supply via TF_VAR_radar_allowed_email; never commit)."
}

resource "cloudflare_zero_trust_access_policy" "allow_radar_owner" {
  account_id       = var.account_id
  name             = "Allow threat radar owner"
  decision         = "allow"
  session_duration = var.session_duration

  include = [
    {
      email = {
        email = var.radar_allowed_email
      }
    }
  ]

  lifecycle {
    precondition {
      condition     = var.radar_allowed_email != ""
      error_message = "Set TF_VAR_radar_allowed_email to the person allowed to open the threat radar."
    }
  }
}

resource "cloudflare_zero_trust_access_application" "threat_radar" {
  account_id                = var.account_id
  name                      = "0trust.dev Threat Radar (private)"
  type                      = "self_hosted"
  domain                    = "${var.radar_pages_project}.pages.dev"
  session_duration          = var.session_duration
  allowed_idps              = [cloudflare_zero_trust_access_identity_provider.okta.id]
  auto_redirect_to_identity = true
  custom_deny_url           = var.custom_deny_url

  # The production host and every per-deployment preview host.
  destinations = [
    {
      type = "public"
      uri  = "${var.radar_pages_project}.pages.dev"
    },
    {
      type = "public"
      uri  = "*.${var.radar_pages_project}.pages.dev"
    }
  ]

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.allow_radar_owner.id
      precedence = 1
    },
    {
      id         = cloudflare_zero_trust_access_policy.deny_others.id
      precedence = 2
    }
  ]
}
