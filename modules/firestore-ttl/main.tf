resource "google_firestore_field" "this" {
  project    = var.gcp_project_id
  database   = var.database
  collection = var.collection
  field      = var.field

  ttl_config {}
}
