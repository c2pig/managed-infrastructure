output "account_id" {
  description = "Cloudflare account ID for application stacks."
  value       = var.account_id
}

output "access_team_domain" {
  description = "Zero Trust team domain application repos use for JWT validation."
  value       = var.access_team_domain
}

output "zone_ids" {
  description = "Zone apex name to zone ID."
  value       = { for name, zone in cloudflare_zone.this : name => zone.id }
}

output "zones" {
  description = "Zone apex name to id and name."
  value = {
    for name, zone in cloudflare_zone.this : name => {
      id   = zone.id
      name = zone.name
    }
  }
}

output "state_kv_namespace_id" {
  description = "Shared Workers KV Namespace ID (STATE_KV) consumed by 0trust.dev and all 0trust-lab-* services."
  value       = cloudflare_workers_kv_namespace.state.id
}
