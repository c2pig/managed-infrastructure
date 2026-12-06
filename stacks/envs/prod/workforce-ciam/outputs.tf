output "entra_ext_tenant_id" {
  value       = module.entra_ciam.entra_ext_tenant_id
  description = "Maps to ENTRA_EXT_TENANT_ID in 0trust.dev Cloudflare Pages."
}

output "entra_ext_client_id" {
  value       = module.entra_ciam.entra_ext_client_id
  description = "Maps to ENTRA_EXT_CLIENT_ID in 0trust.dev Cloudflare Pages."
}

output "entra_ext_client_secret" {
  value       = module.entra_ciam.entra_ext_client_secret
  sensitive   = true
  description = "Maps to ENTRA_EXT_CLIENT_SECRET in 0trust.dev Cloudflare Pages."
}

output "entra_ext_authority" {
  value       = module.entra_ciam.entra_ext_authority
  description = "Maps to ENTRA_EXT_AUTHORITY in 0trust.dev Cloudflare Pages."
}

output "privileged_group_id" {
  value       = module.entra_ciam.privileged_group_id
  description = "Maps to PRIVILEGED_GROUP_ID in 0trust.dev Cloudflare Pages & iam-demo pam-api."
}
