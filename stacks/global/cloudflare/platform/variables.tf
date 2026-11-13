variable "account_id" {
  type        = string
  description = "Cloudflare account that owns the platform zones."
}

variable "access_team_domain" {
  type        = string
  description = "Zero Trust team hostname. Documented for application repos; this stack does not create the Access organization."
  default     = "c2pig.cloudflareaccess.com"
}

variable "zones" {
  type = map(object({
    zone_id = string
  }))
  description = "Zone apex => existing zone ID. Keys are DNS names such as c2pig.dev."
}

variable "zone_settings" {
  type        = map(string)
  description = "Zone setting id => value applied to every platform zone."
  default = {
    ssl              = "full"
    min_tls_version  = "1.2"
    always_use_https = "on"
  }
}

variable "api_token" {
  type        = string
  description = "Cloudflare API token. Leave unset to use CLOUDFLARE_API_TOKEN."
  default     = null
  sensitive   = true
}
