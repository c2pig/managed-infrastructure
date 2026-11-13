output "tenant_id" {
  description = "Entra tenant ID for application stacks (iam-demo azure_tenant_id)."
  value       = data.azuread_client_config.current.tenant_id
}

output "default_domain" {
  description = "Default sign-in domain for the tenant."
  value       = one(local.default_domains)
}

output "initial_domain" {
  description = "Initial onmicrosoft.com domain for the tenant."
  value       = one(local.initial_domains)
}

output "verified_domains" {
  description = "Verified domain FQDNs in the tenant."
  value       = local.managed_domains
}

output "cloudflare_access_team_domain" {
  description = "Documented Access team hostname; see design/cloudflare.md."
  value       = var.cloudflare_access_team_domain
}
