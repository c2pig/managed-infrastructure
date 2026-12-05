output "access_app_id" {
  value       = cloudflare_zero_trust_access_application.lab1_workforce_journey.id
  description = "Cloudflare Zero Trust Access Application ID for Lab 1."
}

output "access_app_aud" {
  value       = cloudflare_zero_trust_access_application.lab1_workforce_journey.aud
  description = "Application Audience (AUD) tag for Cf-Access-Jwt-Assertion verification in Phase 3."
}

output "auth_domain" {
  value       = data.terraform_remote_state.cloudflare_access.outputs.auth_domain
  description = "Cloudflare Zero Trust team domain."
}
