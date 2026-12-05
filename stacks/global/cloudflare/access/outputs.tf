output "account_id" {
  description = "Cloudflare account ID owning the Zero Trust organization."
  value       = cloudflare_zero_trust_organization.this.account_id
}

output "auth_domain" {
  description = "Cloudflare Zero Trust team auth domain."
  value       = cloudflare_zero_trust_organization.this.auth_domain
}

output "org_name" {
  description = "Cloudflare Zero Trust organization name."
  value       = cloudflare_zero_trust_organization.this.name
}
