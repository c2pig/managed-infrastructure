variable "okta_org_name" {
  type        = string
  default     = "integrator-7711076"
  description = "Okta organization subdomain (<okta_org_name>.okta.com)."
}

variable "okta_base_url" {
  type        = string
  default     = "okta.com"
  description = "Okta base domain."
}

variable "entra_ext_tenant_id" {
  type        = string
  default     = "3127abc7-4737-4bf9-add4-601c3f4ab2d8"
  description = "Entra External ID tenant ID (used in OIDC issuer URL)."
}

variable "entra_ext_subdomain" {
  type        = string
  default     = "0trustlab"
  description = "Entra External ID CIAM subdomain (<subdomain>.ciamlogin.com)."
}

variable "cloudflare_access_callback_uri" {
  type        = string
  default     = "https://c2pig.cloudflareaccess.com/cdn-cgi/access/callback"
  description = "Cloudflare Zero Trust Access OIDC callback URI."
}

variable "lab1_url" {
  type        = string
  default     = "https://old-lab.0trust.dev/workforce-journey"
  description = "Lab 1 URL for the optional Okta bookmark tile."
}

variable "entra_okta_federation_client_secret" {
  type        = string
  sensitive   = true
  default     = ""
  description = "Entra 0trust-okta-federation OIDC client secret (supply via TF_VAR_entra_okta_federation_client_secret)."
}
