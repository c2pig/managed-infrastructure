variable "tenant_id" {
  type        = string
  default     = "3127abc7-4737-4bf9-add4-601c3f4ab2d8"
  description = "Entra External ID (CIAM) tenant ID shared with stacks/showcase/entra-external-lab1."
}

variable "tenant_subdomain" {
  type        = string
  default     = "0trustlab"
  description = "Entra External ID CIAM subdomain (<tenant_subdomain>.ciamlogin.com)."
}

variable "app_display_name" {
  type        = string
  default     = "0trust-okta-federation"
  description = "Display name of the Entra External ID OIDC application for Okta federation."
}

variable "okta_callback_uri" {
  type        = string
  default     = "https://integrator-7711076.okta.com/oauth2/v1/authorize/callback"
  description = "Okta OIDC IdP authorization callback URI."
}

variable "client_secret_end_date_relative" {
  type        = string
  default     = "4320h"
  description = "Relative expiration duration for the Entra application client secret (4320h = 180 days)."
}
