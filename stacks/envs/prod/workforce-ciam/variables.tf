variable "tenant_id" {
  type        = string
  description = "Entra External ID (CIAM) Tenant ID (GUID)."
}

variable "tenant_subdomain" {
  type        = string
  description = "Entra External ID CIAM subdomain (the <subdomain> in https://<subdomain>.ciamlogin.com)."
}

variable "app_display_name" {
  type        = string
  default     = "0trust-dev-lab1-ciam"
  description = "Display name for the Lab 1 Entra External ID App Registration."
}

variable "redirect_uris" {
  type = list(string)
  default = [
    "https://lab.0trust.dev/api/workforce-journey/entra/callback",
    "https://old-lab.0trust.dev/api/workforce-journey/entra/callback",
    "https://0trust.dev/api/workforce-journey/entra/callback"
  ]
  description = "OIDC Authorization Code + PKCE callback URIs."
}

variable "privileged_group_name" {
  type        = string
  default     = "0trust-lab1-jit-privileged"
  description = "Security group used for 15-minute JIT elevation in Lab 1."
}
