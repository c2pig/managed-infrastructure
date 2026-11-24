output "gcp_project_id" {
  value       = var.gcp_project_id
  description = "GCP project ID for the foundation stack."
}

output "gcp_region" {
  value       = var.gcp_region
  description = "GCP region for Firestore Native, Artifact Registry, and Cloud Run services."
}

output "firestore_database_name" {
  value       = google_firestore_database.default.name
  description = "Firestore Native database name."
}

output "artifact_registry_repository_url" {
  value       = "${var.gcp_region}-docker.pkg.dev/${var.gcp_project_id}/${google_artifact_registry_repository.labs.repository_id}"
  description = "Docker image base URL for 0trust-lab-* container pushes."
}

output "workload_identity_provider" {
  value       = google_iam_workload_identity_pool_provider.github_oidc.name
  description = "Full Workload Identity Provider resource name for google-github-actions/auth@v2."
}

output "deployer_service_account_email" {
  value       = google_service_account.github_cloudrun_deployer.email
  description = "GitHub Actions keyless deployer service account email."
}

output "secret_ids" {
  value       = [for s in google_secret_manager_secret.shells : s.secret_id]
  description = "Provisioned Secret Manager secret shell IDs."
}
