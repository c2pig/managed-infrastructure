# Telemetry collector (J09 phase 3): Cloud Scheduler -> Cloud Run /collect -> Pub/Sub -> Cloud Run /process -> Grafana OTLP.
# Scale to zero, request-based billing; Scheduler, Pub/Sub and BigQuery reads stay inside the free tier at demo scale.
# Secret VALUES are never in Terraform. The secrets below must already exist with a version (created with gcloud).

locals {
  project_id = var.gcp_project_id

  # env var => Secret Manager secret id
  secret_env = {
    CF_ACCESS_AUDIT_TOKEN         = "cloudflare-api-token"
    SERVICENOW_READER_CREDENTIALS = "servicenow-reader-credentials"
    OTLP_AUTH_HEADER              = "grafana-otlp-auth-header"
    TELEMETRY_PSEUDONYM_SALT      = "telemetry-pseudonym-salt"
  }
}

data "google_project" "this" {
  project_id = local.project_id
}

resource "google_project_service" "apis" {
  for_each = toset([
    "run.googleapis.com",
    "pubsub.googleapis.com",
    "cloudscheduler.googleapis.com",
    "cloudbuild.googleapis.com",
    "secretmanager.googleapis.com",
    "bigquery.googleapis.com",
  ])
  project            = local.project_id
  service            = each.value
  disable_on_destroy = false
}

# --- identities -------------------------------------------------------------------------------------------------------------

resource "google_service_account" "collector" {
  project      = local.project_id
  account_id   = "sa-collector"
  display_name = "Telemetry collector runtime"
}

resource "google_service_account" "invoker" {
  project      = local.project_id
  account_id   = "sa-collector-invoker"
  display_name = "Calls the collector (Scheduler and Pub/Sub push)"
}

resource "google_secret_manager_secret_iam_member" "read" {
  for_each  = local.secret_env
  project   = local.project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.collector.email}"
}

# Read only the two datasets the KPIs need, plus the right to run query jobs.
resource "google_bigquery_dataset_iam_member" "viewer" {
  for_each   = toset(["telemetry", "billing_export"])
  project    = local.project_id
  dataset_id = each.value
  role       = "roles/bigquery.dataViewer"
  member     = "serviceAccount:${google_service_account.collector.email}"
}

resource "google_project_iam_member" "bq_jobs" {
  project = local.project_id
  role    = "roles/bigquery.jobUser"
  member  = "serviceAccount:${google_service_account.collector.email}"
}

# Asymmetric signing key for Okta OAuth API Service (private_key_jwt, RS256). Private key never leaves Cloud KMS.
module "kms" {
  source = "../../../../../modules/kms-signer"

  gcp_project_id = local.project_id
  gcp_region     = var.gcp_region
  key_ring_name  = "kr-telemetry-collector"
  enable_kms_api = true

  keys = {
    okta_collector_jwt = {
      name      = "okta-collector-jwt"
      purpose   = "ASYMMETRIC_SIGN"
      algorithm = "RSA_SIGN_PKCS1_2048_SHA256"
    }
  }

  iam_bindings = {
    collector_sign = {
      key    = "okta_collector_jwt"
      role   = "roles/cloudkms.signerVerifier"
      member = "serviceAccount:${google_service_account.collector.email}"
    }
  }

  labels = {
    owner = "telemetry-collector"
  }
}

data "google_kms_crypto_key_version" "okta_collector_jwt" {
  crypto_key = module.kms.key_ids["okta_collector_jwt"]
}

# --- queue ------------------------------------------------------------------------------------------------------------------

resource "google_pubsub_topic" "events" {
  project                    = local.project_id
  name                       = "collector-events"
  message_retention_duration = "86400s"
  depends_on                 = [google_project_service.apis]
}

resource "google_pubsub_topic" "dlq" {
  project                    = local.project_id
  name                       = "collector-events-dlq"
  message_retention_duration = "604800s"
  depends_on                 = [google_project_service.apis]
}

resource "google_pubsub_topic_iam_member" "collector_publish" {
  project = local.project_id
  topic   = google_pubsub_topic.events.name
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${google_service_account.collector.email}"
}

# --- service ----------------------------------------------------------------------------------------------------------------

resource "google_cloud_run_v2_service" "collector" {
  project             = local.project_id
  location            = var.gcp_region
  name                = "zerotrust-collector"
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.collector.email
    timeout         = "120s"

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image = var.image

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle = true
      }

      env {
        name  = "GCP_PROJECT_ID"
        value = local.project_id
      }
      env {
        name  = "PUBSUB_TOPIC"
        value = "projects/${local.project_id}/topics/${google_pubsub_topic.events.name}"
      }
      env {
        name  = "OTLP_ENDPOINT"
        value = var.otlp_endpoint
      }
      env {
        name  = "OKTA_ORG_URL"
        value = var.okta_org_url
      }
      env {
        name  = "OKTA_CLIENT_ID"
        value = var.okta_client_id
      }
      env {
        name  = "OKTA_KMS_KEY_VERSION"
        value = module.kms.key_version_ids["okta_collector_jwt"]
      }
      env {
        name  = "OKTA_KMS_KEY_ID"
        value = "okta-collector-jwt-v1"
      }
      env {
        name  = "OKTA_ASSERTION"
        value = "on"
      }
      env {
        name  = "SERVICENOW_INSTANCE_URL"
        value = var.servicenow_instance_url
      }
      env {
        name  = "ENTRA_TENANT_ID"
        value = var.entra_tenant_id
      }
      env {
        name  = "ENTRA_CLIENT_ID"
        value = var.entra_client_id
      }
      # No stored Entra secret: the collector signs in with its Google ID token (federated credential gcp-collector-cloudrun).
      env {
        name  = "ENTRA_ASSERTION"
        value = "on"
      }
      env {
        name  = "CF_ACCOUNT_ID"
        value = var.cloudflare_account_id
      }

      dynamic "env" {
        for_each = local.secret_env
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value
              version = "latest"
            }
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [template[0].containers[0].image, client, client_version]
  }

  depends_on = [google_project_service.apis, google_secret_manager_secret_iam_member.read]
}

# deploy-collector.yml (sa-tf-managed-infra) updates only this service's image: run.developer scoped to the
# service, plus actAs on the collector's runtime service account. No project-wide role.
locals {
  infra_tf_deployer = "serviceAccount:sa-tf-managed-infra@${local.project_id}.iam.gserviceaccount.com"
}

resource "google_cloud_run_v2_service_iam_member" "deployer" {
  project  = local.project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.collector.name
  role     = "roles/run.developer"
  member   = local.infra_tf_deployer
}

resource "google_service_account_iam_member" "deployer_act_as_collector" {
  service_account_id = google_service_account.collector.name
  role               = "roles/iam.serviceAccountUser"
  member             = local.infra_tf_deployer
}

resource "google_cloud_run_v2_service_iam_member" "invoker" {
  project  = local.project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.collector.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.invoker.email}"
}

# --- triggers ---------------------------------------------------------------------------------------------------------------

resource "google_cloud_scheduler_job" "collect" {
  project          = local.project_id
  region           = var.gcp_region
  name             = "collector-collect"
  description      = "Pull sign-in logs and KPIs and queue them (telemetry collector)."
  schedule         = var.schedule
  time_zone        = "Etc/UTC"
  attempt_deadline = "120s"

  retry_config {
    retry_count = 1
  }

  http_target {
    http_method = "POST"
    uri         = "${google_cloud_run_v2_service.collector.uri}/collect"

    oidc_token {
      service_account_email = google_service_account.invoker.email
      audience              = google_cloud_run_v2_service.collector.uri
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_pubsub_subscription" "process" {
  project              = local.project_id
  name                 = "collector-events-process"
  topic                = google_pubsub_topic.events.id
  ack_deadline_seconds = 60

  push_config {
    push_endpoint = "${google_cloud_run_v2_service.collector.uri}/process"

    oidc_token {
      service_account_email = google_service_account.invoker.email
      audience              = google_cloud_run_v2_service.collector.uri
    }
  }

  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "300s"
  }

  dead_letter_policy {
    dead_letter_topic     = google_pubsub_topic.dlq.id
    max_delivery_attempts = var.max_delivery_attempts
  }

  expiration_policy {
    ttl = ""
  }
}

# The Pub/Sub service agent forwards failed messages to the dead-letter topic.
resource "google_pubsub_topic_iam_member" "dlq_publisher" {
  project = local.project_id
  topic   = google_pubsub_topic.dlq.name
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

resource "google_pubsub_subscription_iam_member" "dlq_subscriber" {
  project      = local.project_id
  subscription = google_pubsub_subscription.process.name
  role         = "roles/pubsub.subscriber"
  member       = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}
