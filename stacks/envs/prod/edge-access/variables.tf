variable "account_id" {
  type        = string
  default     = "8c9754c0369355205dc5bbd30dc023f3"
  description = "Cloudflare account ID owning the Zero Trust organization (c2pig.cloudflareaccess.com)."
}

variable "okta_account" {
  type        = string
  default     = "https://integrator-7711076.okta.com"
  description = "Okta organization base URL."
}

variable "okta_group_name" {
  type        = string
  default     = "temp-security-pass"
  description = "Okta group required for 12-hour Security Pass access to Lab 1."
}

variable "app_domain" {
  type        = string
  default     = "lab.0trust.dev/workforce-journey*"
  description = "Protected Cloudflare Access self-hosted application destination (Lab 1 only)."
}

variable "session_duration" {
  type        = string
  default     = "12h"
  description = "Cloudflare Access session duration for Lab 1."
}

variable "custom_deny_url" {
  type        = string
  default     = "https://0trust.dev/campus"
  description = "Redirect URL when a visitor is denied access."
}

variable "public_labs" {
  type = list(object({
    id         = string
    repo       = string
    route_path = string
  }))
  default = [
    {
      id         = "workforce-journey"
      repo       = "c2pig/0trust-lab-workforce-journey"
      route_path = "/workforce-journey"
    },
    {
      id         = "agentic-transaction"
      repo       = "c2pig/0trust-lab-agentic-transaction"
      route_path = "/agentic-transaction"
    },
    {
      id         = "secops-resilience"
      repo       = "c2pig/0trust-lab-secops-resilience"
      route_path = "/secops-resilience"
    },
    {
      id         = "devsecops-gatekeeper"
      repo       = "c2pig/0trust-lab-devsecops-gatekeeper"
      route_path = "/devsecops-gatekeeper"
    },
    {
      id         = "sase-tunnel"
      repo       = "c2pig/0trust-lab-sase-tunnel"
      route_path = "/sase-tunnel"
    },
    {
      id         = "secops-soar"
      repo       = "c2pig/0trust-lab-secops-soar"
      route_path = "/secops-soar"
    },
    {
      id         = "data-byok"
      repo       = "c2pig/0trust-lab-data-byok"
      route_path = "/data-byok"
    },
    {
      id         = "grc-compliance"
      repo       = "c2pig/0trust-lab-grc-compliance"
      route_path = "/grc-compliance"
    },
    {
      id         = "resilience-tabletop"
      repo       = "c2pig/0trust-lab-resilience-tabletop"
      route_path = "/resilience-tabletop"
    }
  ]
  description = "Public labs generated from @c2pig/lab-contracts (labs.auto.tfvars.json), gated by Okta temp-security-pass."
}

variable "private_labs" {
  type = list(object({
    id         = string
    repo       = string
    route_path = string
  }))
  default     = []
  description = "Private labs generated from @c2pig/lab-contracts (labs.auto.tfvars.json), gated by internal allowlist policy."
}

variable "new_labs" {
  type = list(object({
    id         = string
    repo       = string
    route_path = string
  }))
  default = [
    {
      id         = "agentic-ai"
      repo       = "c2pig/0trust-agentic-ai-security"
      route_path = "/agentic-ai"
    },
    {
      id         = "workforce-identity"
      repo       = "c2pig/0trust-workforce-identity"
      route_path = "/workforce-identity"
    },
    {
      id         = "devsecops-supply-chain"
      repo       = "c2pig/0trust-devsecops-supply-chain"
      route_path = "/devsecops-supply-chain"
    },
    {
      id         = "sase-data-secops"
      repo       = "c2pig/0trust-sase-data-secops"
      route_path = "/sase-data-secops"
    },
    {
      id         = "agent-federated-identity"
      repo       = "c2pig/0trust-agent-federated-identity"
      route_path = "/agent-federated-identity"
    }
  ]
  description = "Parallel workbenches served under new-lab.0trust.dev/*, gated by Okta temp-security-pass."
}

variable "internal_allowlist_emails" {
  type        = list(string)
  default     = []
  description = "Explicit operator email addresses allowed to access private_labs."
}

variable "internal_allowlist_domains" {
  type        = list(string)
  default     = []
  description = "Email domains allowed to access private_labs."
}

variable "okta_client_secret" {
  type        = string
  sensitive   = true
  default     = ""
  description = "Okta cloudflare-access OAuth client secret (supply via TF_VAR_okta_client_secret)."
}
