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
