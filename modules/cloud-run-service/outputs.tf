output "service_name" {
  value       = google_cloud_run_v2_service.this.name
  description = "Cloud Run v2 service name."
}

output "service_uri" {
  value       = google_cloud_run_v2_service.this.uri
  description = "Cloud Run v2 service URI."
}

output "service_account_email" {
  value       = google_service_account.this.email
  description = "Runtime service account email."
}

output "service_account_name" {
  value       = google_service_account.this.name
  description = "Runtime service account resource name."
}
