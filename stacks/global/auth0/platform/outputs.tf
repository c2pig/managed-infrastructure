output "auth0_domain" {
  description = "Auth0 tenant domain for application stacks."
  value       = var.auth0_domain
}

output "default_api_audience" {
  description = "Default API identifier (access-token audience). Not created by this stack."
  value       = var.default_api_audience
}

output "issuer" {
  description = "OIDC issuer application validators should expect."
  value       = local.oidc.issuer
}

output "jwks_uri" {
  description = "JWKS URI for access-token signature checks."
  value       = local.oidc.jwks_uri
}

output "authorization_endpoint" {
  description = "OIDC authorization endpoint."
  value       = local.oidc.authorization_endpoint
}

output "token_endpoint" {
  description = "OIDC token endpoint."
  value       = local.oidc.token_endpoint
}
