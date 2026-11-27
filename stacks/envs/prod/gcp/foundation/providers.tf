provider "google" {
  project               = var.gcp_project_id
  region                = var.gcp_region
  user_project_override = !var.create_gcp_project
  billing_project       = !var.create_gcp_project ? var.gcp_project_id : null
}
