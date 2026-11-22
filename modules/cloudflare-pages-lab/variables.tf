variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare Account ID (from stacks/global/cloudflare/platform)."
}

variable "cloudflare_zone_id" {
  type        = string
  description = "Cloudflare Zone ID for 0trust.dev (from stacks/global/cloudflare/platform)."
}

variable "state_kv_namespace_id" {
  type        = string
  description = "Shared STATE_KV namespace ID (from stacks/global/cloudflare/platform)."
}

variable "pages_project_name" {
  type        = string
  description = "Cloudflare Pages project name (e.g., 0trust-lab-workforce-journey)."
}

variable "subdomain_prefix" {
  type        = string
  description = "Subdomain under 0trust.dev (e.g., workforce-journey.lab)."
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
