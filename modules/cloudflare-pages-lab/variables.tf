variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare Account ID (from stacks/global/cloudflare/platform)."
}

variable "cloudflare_zone_id" {
  type        = string
  default     = ""
  description = "Cloudflare Zone ID for 0trust.dev (required when enable_custom_domain is true)."
}

variable "state_kv_namespace_id" {
  type        = string
  default     = ""
  description = "Optional production STATE_KV namespace ID (from stacks/global/cloudflare/platform). Bound to production deployments only when non-empty."
}

variable "preview_state_kv_namespace_id" {
  type        = string
  default     = ""
  description = "Optional isolated preview STATE_KV namespace ID. Bound to preview deployments only when non-empty (production STATE_KV is never bound to preview)."
}

variable "pages_project_name" {
  type        = string
  description = "Cloudflare Pages project name (e.g., 0trust-lab-workforce-journey)."
}

variable "enable_custom_domain" {
  type        = bool
  default     = false
  description = "Whether to attach a custom domain and DNS CNAME record. False for Model 1 labs served behind 0trust-lab-router (lab.0trust.dev/*)."
}

variable "subdomain_prefix" {
  type        = string
  default     = ""
  description = "Subdomain under 0trust.dev (e.g., lab-workforce-journey). Required when enable_custom_domain is true."
}

variable "domain_name" {
  type        = string
  default     = "0trust.dev"
  description = "Base zone apex domain."
}

variable "plain_env_vars" {
  type        = map(string)
  default     = {}
  description = "Non-secret environment variables bound to the lab's production deployment."
}

variable "secret_env_vars" {
  type        = map(string)
  default     = {}
  sensitive   = true
  description = "Secret environment variables bound to the lab's production deployment."
}
