# ==============================================================================
# Telemetry analytics (J09 phase 4): BigQuery datasets and log sinks.
#   telemetry      decision events from the Workbench 5 engine (Cloud Run stdout, afi.event/v1) and GCP audit logs
#   billing_export Cloud Billing standard usage cost export. Terraform cannot enable the export: a billing admin turns it on in the
#                  console (Billing > Billing export > BigQuery export > Standard usage cost) and picks this dataset.
# Cost at demo scale is inside the BigQuery free tier. Tables expire after telemetry_retention_days.
# Views (cost per task, daily cost, exec KPIs) live in scripts/bq/*.sql and are created once the export table exists.
# ==============================================================================
resource "google_bigquery_dataset" "telemetry" {
  project                     = local.project_id
  dataset_id                  = "telemetry"
  friendly_name               = "0trust telemetry"
  description                 = "Decision events and GCP audit logs mirrored from Cloud Logging. Pseudonymous ids and hashes only."
  location                    = var.telemetry_dataset_location
  default_table_expiration_ms = var.telemetry_retention_days * 86400000
  delete_contents_on_destroy  = false

  labels = {
    managed-by = "terraform"
    purpose    = "telemetry"
  }

  depends_on = [google_project_service.apis["bigquery.googleapis.com"]]
}

resource "google_bigquery_dataset" "billing_export" {
  project                    = local.project_id
  dataset_id                 = "billing_export"
  friendly_name              = "Cloud Billing export"
  description                = "Cloud Billing standard usage cost export (enabled by hand in the console)."
  location                   = var.telemetry_dataset_location
  delete_contents_on_destroy = false

  labels = {
    managed-by = "terraform"
    purpose    = "finops"
  }

  depends_on = [google_project_service.apis["bigquery.googleapis.com"]]
}

# Workbench 5 decision events: one structured JSON line per event on Cloud Run stdout.
resource "google_logging_project_sink" "afi_events" {
  project                = local.project_id
  name                   = "afi-decision-events-to-bq"
  destination            = "bigquery.googleapis.com/projects/${local.project_id}/datasets/${google_bigquery_dataset.telemetry.dataset_id}"
  filter                 = "resource.type=\"cloud_run_revision\" AND jsonPayload.afi_event.schema=\"afi.event/v1\""
  unique_writer_identity = true

  bigquery_options {
    use_partitioned_tables = true
  }
}

# Platform changes: Admin Activity audit logs (always on, free) for the services that hold trust: KMS, secrets, IAM, Cloud Run, storage.
# Data Access logs (KMS sign, secret reads) join automatically when enable_data_access_logs is true.
resource "google_logging_project_sink" "platform_audit" {
  project                = local.project_id
  name                   = "platform-audit-to-bq"
  destination            = "bigquery.googleapis.com/projects/${local.project_id}/datasets/${google_bigquery_dataset.telemetry.dataset_id}"
  filter                 = "logName:\"cloudaudit.googleapis.com\" AND protoPayload.serviceName=(\"cloudkms.googleapis.com\" OR \"secretmanager.googleapis.com\" OR \"iam.googleapis.com\" OR \"run.googleapis.com\" OR \"storage.googleapis.com\" OR \"cloudresourcemanager.googleapis.com\" OR \"serviceusage.googleapis.com\")"
  unique_writer_identity = true

  bigquery_options {
    use_partitioned_tables = true
  }
}

resource "google_bigquery_dataset_iam_member" "sink_writers" {
  for_each = {
    afi_events     = google_logging_project_sink.afi_events.writer_identity
    platform_audit = google_logging_project_sink.platform_audit.writer_identity
  }

  project    = local.project_id
  dataset_id = google_bigquery_dataset.telemetry.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = each.value
}

resource "google_project_iam_audit_config" "kms_data_access" {
  count = var.enable_data_access_logs ? 1 : 0

  project = local.project_id
  service = "cloudkms.googleapis.com"

  audit_log_config {
    log_type = "DATA_READ"
  }
  audit_log_config {
    log_type = "DATA_WRITE"
  }
}

resource "google_project_iam_audit_config" "secretmanager_data_access" {
  count = var.enable_data_access_logs ? 1 : 0

  project = local.project_id
  service = "secretmanager.googleapis.com"

  audit_log_config {
    log_type = "DATA_READ"
  }
}

