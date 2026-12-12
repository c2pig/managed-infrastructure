output "gcp_project_id" {
  value       = local.project_id
  description = "GCP project ID for the foundation stack."
}

output "gcp_project_number" {
  value       = local.project_number
  description = "GCP project number for the 0trust.dev project."
}

output "monthly_budget_usd" {
  value       = var.monthly_budget_usd
  description = "Configured monthly billing budget limit in USD."
}

output "billing_budget_name" {
  value       = length(google_billing_budget.monthly_cap) > 0 ? google_billing_budget.monthly_cap[0].name : ""
  description = "Resource name of the GCP Billing Budget (when gcp_billing_account_id is set)."
}

output "gcp_region" {
  value       = var.gcp_region
  description = "GCP region for Firestore Native, Artifact Registry, and Cloud Run services."
}

output "tfstate_bucket_name" {
  value       = google_storage_bucket.tfstate.name
  description = "GCS remote state bucket name for all platform, hub, and lab Terraform stacks."
}

output "firestore_database_name" {
  value       = google_firestore_database.default.name
  description = "Firestore Native database name."
}

output "artifact_registry_repository_url" {
  value       = "${var.gcp_region}-docker.pkg.dev/${local.project_id}/${google_artifact_registry_repository.labs.repository_id}"
  description = "Docker image base URL for 0trust-lab-* container pushes."
}

output "workload_identity_provider" {
  value       = google_iam_workload_identity_pool_provider.github_oidc.name
  description = "Full Workload Identity Provider resource name for google-github-actions/auth@v2."
}

output "hub_tf_deployer_service_account_email" {
  value       = google_service_account.hub_tf_deployer.email
  description = "Dedicated GitHub Actions Terraform deployer SA email for c2pig/0trust.dev (GCS prefix hub/)."
}

output "infra_tf_deployer_service_account_email" {
  value       = google_service_account.infra_tf_deployer.email
  description = "Dedicated GitHub Actions Terraform deployer SA email for c2pig/managed-infrastructure (GCS prefix platform/)."
}

output "lab_deployer_service_account_emails" {
  value       = { for repo, sa in google_service_account.lab_deployer : local.lab_repo_slugs[repo] => sa.email }
  description = "Map of lab slug => dedicated per-lab GitHub Actions keyless deployer service account email."
}

output "secret_ids" {
  value       = [for s in google_secret_manager_secret.shells : s.secret_id]
  description = "Provisioned Secret Manager secret shell IDs."
}

output "telemetry_dataset" {
  value       = "${local.project_id}:${google_bigquery_dataset.telemetry.dataset_id}"
  description = "BigQuery dataset with decision events and audit logs."
}

output "billing_export_dataset" {
  value       = "${local.project_id}:${google_bigquery_dataset.billing_export.dataset_id}"
  description = "Pick this dataset when enabling Cloud Billing standard usage cost export in the console."
}

output "hub_reset_service_account_email" {
  value       = google_service_account.hub_reset.email
  description = "Hub weekly reset SA (keyless, Firestore writer). Set as the GCP_RESET_SA repository variable in c2pig/0trust.dev."
}
