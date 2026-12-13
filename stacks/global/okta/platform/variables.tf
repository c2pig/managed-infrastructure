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

variable "collector_jwk_kid" {
  type        = string
  default     = "okta-collector-jwt-v1"
  description = "Key ID (kid) of the Cloud KMS RSA public key used by zerotrust-collector for private_key_jwt."
}

variable "collector_jwk_n" {
  type        = string
  default     = "78n0aU4vGoUzof5Zr7P7EpTNtmM50eL4OoMg27t6RCPq8EGfVccBaZOXdEP3w8johRC6xjdnjY206R8c4Eo_i0EMPCRPghojrd3qwnhpC2C30kmr9EaBTRPmDmb66c-XLB4wPMQQ4iU8vKNJoQYSK9ZvzzAa1JiMcdYsCXfy9bQBNzFoh9ydni_GFIeXtm3A3yOpqfxCkj3x-jHSnF2NF6yA5l0U2HGvf3aw0ouaHZ0w3gLNHwca3yG3Uo89gcnRhSMRuzq3jhhPh1ugGcuQ4xO8xU_kwNTL2gAs2pXusK9mCJX2TyjcuxGpWKXpE4Y0zt97IktedY9e65Cvop3TvQ"
  description = "Base64url RSA modulus (n) of the Cloud KMS public key (not a secret)."
}

variable "collector_jwk_e" {
  type        = string
  default     = "AQAB"
  description = "Base64url RSA exponent (e) of the Cloud KMS public key."
}
