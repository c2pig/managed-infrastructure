locals {
  resolved_service_name = var.service_name != "" ? var.service_name : "zerotrust-lab-${var.lab_slug}"
  service_account_id    = "sa-lab-${var.lab_slug}"

  effective_plain_env_vars = merge(
    {
      ENVIRONMENT          = var.environment
      LAB_SLUG             = var.lab_slug
      FIRESTORE_COLLECTION = var.firestore_collection
      OTEL_SERVICE_NAME    = local.resolved_service_name
    },
    var.otlp_endpoint != "" ? { OTLP_ENDPOINT = var.otlp_endpoint } : {},
    var.plain_env_vars
  )

  # LAB_ROUTER_SECRET is always bound so the Cloud Run L7 router-secret
  # middleware fails closed against direct *.run.app origin bypasses.
  effective_secret_env_vars = merge(
    {
      LAB_ROUTER_SECRET = var.lab_router_secret_id
    },
    var.otlp_auth_header_secret_id != "" ? { OTLP_AUTH_HEADER = var.otlp_auth_header_secret_id } : {},
    var.secret_env_vars
  )

  unique_secret_ids = toset(values(local.effective_secret_env_vars))

  effective_labels = merge(
    {
      managed-by  = "terraform"
      environment = var.environment
      lab         = var.lab_slug
    },
    var.labels
  )
}

# Dedicated least-privilege runtime Service Account for this lab
resource "google_service_account" "lab" {
  project      = var.gcp_project_id
  account_id   = local.service_account_id
  display_name = "0trust.dev Cloud Run Runtime (${var.lab_slug})"
  description  = "Least-privilege runtime identity for Cloud Run service ${local.resolved_service_name}."
}

# Firestore Native read/write access (no admin/owner roles)
resource "google_project_iam_member" "datastore_user" {
  project = var.gcp_project_id
  role    = "roles/datastore.user"
  member  = "serviceAccount:${google_service_account.lab.email}"
}

# Strictly per-secret Secret Manager access (never project-wide)
resource "google_secret_manager_secret_iam_member" "secret_accessor" {
  for_each = local.unique_secret_ids

  project   = var.gcp_project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.lab.email}"
}

# Scoped actAs permission so the GitHub Actions deployer SA can deploy revisions
# using this lab's dedicated runtime SA without project-wide ServiceAccountUser.
resource "google_service_account_iam_member" "deployer_act_as" {
  count = var.deployer_service_account_email != "" ? 1 : 0

  service_account_id = google_service_account.lab.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.deployer_service_account_email}"
}

# Cloud Run v2 Service — Zero Idle Cost (min_instance_count = 0, cpu_idle = true,
# no VPC connector, no Memorystore/Redis, no GCP HTTP(S) Load Balancer)
resource "google_cloud_run_v2_service" "lab" {
  project             = var.gcp_project_id
  name                = local.resolved_service_name
  location            = var.gcp_region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.deletion_protection
  labels              = local.effective_labels

  template {
    service_account = google_service_account.lab.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.max_instances
    }

    containers {
      image = var.image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      startup_probe {
        http_get {
          path = "/healthz"
          port = 8080
        }
        initial_delay_seconds = 0
        timeout_seconds       = 3
        period_seconds        = 5
        failure_threshold     = 10
      }

      liveness_probe {
        http_get {
          path = "/healthz"
          port = 8080
        }
        initial_delay_seconds = 10
        timeout_seconds       = 3
        period_seconds        = 30
        failure_threshold     = 3
      }

      dynamic "env" {
        for_each = local.effective_plain_env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = local.effective_secret_env_vars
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

  depends_on = [
    google_project_iam_member.datastore_user,
    google_secret_manager_secret_iam_member.secret_accessor,
  ]
}

# Public HTTP invoker so Cloudflare Workers (0trust-lab-router) can reach Cloud Run
# without static GCP keys; L7 middleware enforces constant-time X-Lab-Router-Secret.
resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.lab.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
