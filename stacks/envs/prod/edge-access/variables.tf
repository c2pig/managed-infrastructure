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
  description = "Okta group required for 12-hour Security Pass access to the workbenches."
}

variable "app_domain" {
  type        = string
  default     = "lab.0trust.dev/agentic-ai*"
  description = "Primary destination of the workbench Access application."
}

variable "session_duration" {
  type        = string
  default     = "12h"
  description = "Cloudflare Access session duration for the workbenches."
}

variable "custom_deny_url" {
  type        = string
  default     = "https://0trust.dev/campus"
  description = "Redirect URL when a visitor is denied access."
}

variable "okta_client_secret" {
  type        = string
  sensitive   = true
  default     = ""
  description = "Okta cloudflare-access OAuth client secret (supply via TF_VAR_okta_client_secret)."
}
