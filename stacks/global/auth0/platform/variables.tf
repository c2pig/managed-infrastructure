variable "auth0_domain" {
  type        = string
  description = "Auth0 tenant domain without scheme, for example tenant.us.auth0.com."

  validation {
    condition     = !strcontains(var.auth0_domain, "://") && length(var.auth0_domain) > 0
    error_message = "auth0_domain must be a hostname, not a URL."
  }
}

variable "default_api_audience" {
  type        = string
  description = "Default API identifier application stacks use as the access-token audience. This stack does not create the API."

  validation {
    condition     = length(var.default_api_audience) > 0
    error_message = "default_api_audience must be set."
  }
}
