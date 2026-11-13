variable "tenant_id" {
  type        = string
  description = "Entra tenant ID. Leave empty to use the tenant from az login."
  default     = ""
}

variable "cloudflare_access_team_domain" {
  type        = string
  description = "Zero Trust team domain for iam-demo Access JWT validation. Not an Entra resource."
  default     = "c2pig.cloudflareaccess.com"
}
