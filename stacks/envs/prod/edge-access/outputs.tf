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

output "lab_router_service_token_client_id" {
  value       = cloudflare_zero_trust_access_service_token.lab_router_pages_origin.client_id
  description = "CF-Access-Client-Id for 0trust-lab-router -> *.pages.dev origin requests."
}

output "e2e_service_token_client_id" {
  value       = cloudflare_zero_trust_access_service_token.e2e_tests.client_id
  description = "CF-Access-Client-Id for automated E2E tests against the lab Access app."
}

output "e2e_service_token_client_secret" {
  value       = cloudflare_zero_trust_access_service_token.e2e_tests.client_secret
  sensitive   = true
  description = "CF-Access-Client-Secret for automated E2E tests. Publish with scripts/publish-e2e-secrets.sh."
}
