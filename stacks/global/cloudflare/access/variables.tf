variable "account_id" {
  type        = string
  description = "Cloudflare account ID that owns the Zero Trust organization."
}

variable "api_token" {
  type        = string
  description = "Cloudflare API token. Leave unset to use CLOUDFLARE_API_TOKEN."
  default     = null
  sensitive   = true
}

variable "auth_domain" {
  type        = string
  description = "Unique subdomain assigned to the Cloudflare Zero Trust team (for example c2pig.cloudflareaccess.com)."
  default     = "c2pig.cloudflareaccess.com"
}

variable "org_name" {
  type        = string
  description = "Display/team name of the Cloudflare Zero Trust organization."
  default     = "lingering-violet-4649.cloudflareaccess.com"
}

variable "allow_authenticate_via_warp" {
  type        = bool
  description = "When true, allows users to authenticate via the WARP client."
  default     = false
}

variable "is_ui_read_only" {
  type        = bool
  description = "Lock all Zero Trust UI settings as read-only (IaC-enforced mode)."
  default     = false
}

variable "warp_auth_non_browser_401" {
  type        = bool
  description = "When true, returns HTTP 401 for non-browser WARP authentication requests."
  default     = false
}

variable "strict_service_token_auth" {
  type        = bool
  description = "When true, enforces strict service token authentication for Access policies."
  default     = true
}

variable "deny_unmatched_requests" {
  type        = bool
  description = "When true, denies requests that do not match an Access application."
  default     = false
}
