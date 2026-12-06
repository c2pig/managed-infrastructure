output "okta_federation_client_id" {
  value       = azuread_application.okta_federation.client_id
  description = "Application (client) ID for 0trust-okta-federation, consumed by stacks/global/okta/platform."
}

output "entra_ext_authority" {
  value       = "https://${var.tenant_subdomain}.ciamlogin.com/${var.tenant_id}/v2.0"
  description = "OIDC v2.0 issuer authority for the Entra External ID tenant."
}

output "cleanup_client_id" {
  value       = azuread_application.campus_cleanup.client_id
  description = "Application (client) ID for 0trust-campus-cleanup (Graph User.ReadWrite.All)."
}

output "entra_tenant_id" {
  value       = var.tenant_id
  description = "Entra External ID tenant ID hosting 0trust-campus-cleanup."
}
