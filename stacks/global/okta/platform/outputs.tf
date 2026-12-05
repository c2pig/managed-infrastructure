output "okta_issuer" {
  value       = "https://${var.okta_org_name}.${var.okta_base_url}"
  description = "Okta organization issuer URL."
}

output "cloudflare_app_client_id" {
  value       = okta_app_oauth.cloudflare_access.client_id
  description = "OAuth client ID for Cloudflare Access Okta IdP integration."
}

output "cloudflare_app_client_secret" {
  value       = okta_app_oauth.cloudflare_access.client_secret
  sensitive   = true
  description = "OAuth client secret for Cloudflare Access Okta IdP integration."
}

output "idp_id" {
  value       = okta_idp_oidc.entra_security_pass.id
  description = "Okta external OIDC Identity Provider ID for Entra Security Pass."
}

output "idp_signin_url" {
  value       = "https://${var.okta_org_name}.${var.okta_base_url}/sso/idps/${okta_idp_oidc.entra_security_pass.id}"
  description = "IdP-initiated sign-in URL for the Campus Identity & Badging Desk CTA."
}
