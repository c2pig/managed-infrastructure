variable "tenant_id" {
  type        = string
  description = "Entra External ID (CIAM) Tenant ID (GUID)."
}

variable "tenant_subdomain" {
  type        = string
  description = "Entra External ID CIAM subdomain."
}

variable "app_display_name" {
  type        = string
  default     = "0trust-lab-workforce-journey-ciam"
  description = "Display name for the Entra External ID App Registration."
}

variable "redirect_uris" {
  type = list(string)
  default = [
    "https://lab.0trust.dev/api/workforce-journey/entra/callback",
    "https://old-lab.0trust.dev/api/workforce-journey/entra/callback"
  ]
  description = "OIDC Authorization Code + PKCE callback URIs."
}

variable "privileged_group_name" {
  type        = string
  default     = "0trust-lab1-jit-privileged"
  description = "Security group used for 15-minute JIT elevation."
}

variable "client_secret_end_date_relative" {
  type        = string
  default     = "4320h"
  description = "Relative expiry duration for the Entra application client secret (default: 4320h / 180 days)."
}
