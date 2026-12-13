resource "google_project_service" "cloudkms" {
  count = var.enable_kms_api ? 1 : 0

  project            = var.gcp_project_id
  service            = "cloudkms.googleapis.com"
  disable_on_destroy = false
}

resource "google_kms_key_ring" "this" {
  project  = var.gcp_project_id
  name     = var.key_ring_name
  location = var.gcp_region

  depends_on = [google_project_service.cloudkms]
}

resource "google_kms_crypto_key" "this" {
  for_each = var.keys

  name     = each.value.name
  key_ring = google_kms_key_ring.this.id
  purpose  = each.value.purpose

  version_template {
    algorithm        = each.value.algorithm
    protection_level = each.value.protection_level
  }

  labels = merge(
    {
      managed-by = "terraform"
    },
    var.labels
  )
}

resource "google_kms_crypto_key_iam_member" "bindings" {
  for_each = var.iam_bindings

  crypto_key_id = google_kms_crypto_key.this[each.value.key].id
  role          = each.value.role
  member        = each.value.member
}
