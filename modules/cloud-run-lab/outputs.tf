output "service_name" {
  value       = google_cloud_run_v2_service.lab.name
  description = "Provisioned Cloud Run v2 service name."
}

output "service_uri" {
  value       = google_cloud_run_v2_service.lab.uri
  description = "Cloud Run v2 HTTPS origin URI (configured as cloudRunOrigin in 0trust-lab-router)."
}

output "service_account_email" {
  value       = google_service_account.lab.email
  description = "Dedicated least-privilege runtime service account email for this lab."
}

output "service_account_name" {
  value       = google_service_account.lab.name
  description = "Fully qualified resource name of the lab runtime service account."
}
