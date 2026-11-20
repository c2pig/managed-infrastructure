output "entra_ext_tenant_id" {
  value       = var.tenant_id
  description = "Maps to ENTRA_EXT_TENANT_ID in 0trust.dev Cloudflare Pages."
}

output "entra_ext_client_id" {
  value       = azuread_application.lab1_ciam.client_id
  description = "Maps to ENTRA_EXT_CLIENT_ID in 0trust.dev Cloudflare Pages."
}

output "entra_ext_client_secret" {
  value       = azuread_application_password.lab1_ciam.value
  sensitive   = true
  description = "Maps to ENTRA_EXT_CLIENT_SECRET in 0trust.dev Cloudflare Pages."
}

output "entra_ext_authority" {
  value       = "https://${var.tenant_subdomain}.ciamlogin.com/${var.tenant_id}/v2.0"
  description = "Maps to ENTRA_EXT_AUTHORITY in 0trust.dev Cloudflare Pages."
}

output "privileged_group_id" {
  value       = azuread_group.lab1_privileged.object_id
  description = "Maps to PRIVILEGED_GROUP_ID in 0trust.dev Cloudflare Pages & iam-demo pam-api."
}
