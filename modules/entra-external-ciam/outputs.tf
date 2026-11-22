output "entra_ext_tenant_id" {
  value       = var.tenant_id
  description = "Maps to ENTRA_EXT_TENANT_ID."
}

output "entra_ext_client_id" {
  value       = azuread_application.ciam.client_id
  description = "Maps to ENTRA_EXT_CLIENT_ID."
}

output "entra_ext_client_secret" {
  value       = azuread_application_password.ciam.value
  sensitive   = true
  description = "Maps to ENTRA_EXT_CLIENT_SECRET."
}

output "entra_ext_authority" {
  value       = "https://${var.tenant_subdomain}.ciamlogin.com/${var.tenant_id}/v2.0"
  description = "Maps to ENTRA_EXT_AUTHORITY."
}

output "privileged_group_id" {
  value       = azuread_group.privileged.object_id
  description = "Maps to PRIVILEGED_GROUP_ID."
}
