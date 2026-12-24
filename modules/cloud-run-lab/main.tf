locals {
  resolved_service_name                   = var.service_name != "" ? var.service_name : "zerotrust-lab-${var.lab_slug}"
  service_account_id                      = "sa-lab-${var.lab_slug}"
  resolved_quarantine_target_sa_id        = var.quarantine_target_sa_id != "" ? var.quarantine_target_sa_id : "sa-${substr(var.lab_slug, 0, 20)}-agent"
  resolved_quarantine_target_display_name = var.quarantine_target_sa_display_name != "" ? var.quarantine_target_sa_display_name : "Agent Runtime Sandbox Quarantine Target (${var.lab_slug})"

  effective_plain_env_vars = merge(
    {
      ENVIRONMENT          = var.environment
      LAB_SLUG             = var.lab_slug
      FIRESTORE_COLLECTION = var.firestore_collection
      OTEL_SERVICE_NAME    = local.resolved_service_name
    },
    var.firestore_database != "(default)" ? { FIRESTORE_DATABASE = var.firestore_database } : {},
    var.otlp_endpoint != "" ? { OTLP_ENDPOINT = var.otlp_endpoint } : {},
    var.enable_vertex_ai ? {
      GCP_PROJECT_ID = var.gcp_project_id
      GCP_REGION     = var.gcp_region
      VERTEX_MODEL   = var.vertex_model
    } : {},
    var.enable_quarantine_target_sa ? {
      AGENT_RUNTIME_SA_EMAIL = google_service_account.quarantine_target[0].email
    } : {},
    var.plain_env_vars
  )

  # Labs authenticate the router with a signed X-Lab-Router-Token (lab-runtime >= 0.4.4) and reject
  # direct *.run.app calls without any shared secret. LAB_ROUTER_SECRET is mounted only when a
  # caller still passes an existing secret ID.
  effective_secret_env_vars = merge(
    var.lab_router_secret_id != "" ? { LAB_ROUTER_SECRET = var.lab_router_secret_id } : {},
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

# Firestore Native read/write access (no admin/owner roles).
# NOTE on cross-lab Firestore isolation & $0/mo free-tier analysis:
# GCP's Always Free Firestore quota (1 GiB storage, 50k reads / 20k writes / 20k deletes per day)
# applies ONLY to the '(default)' database. Provisioning a separate named Firestore database per lab
# would exit the free tier and incur monthly charges across 9 labs. Labs therefore share '(default)'
# with strict application-level key-prefix isolation (e.g., lab1:*, lab2:*, ...) enforced in KvAdapter.
# Callers requiring hard database-level isolation in paid environments may override var.firestore_database.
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

# Optional Vertex AI user role for labs running Gemini runtime inference.
resource "google_project_iam_member" "vertex_ai_user" {
  count = var.enable_vertex_ai ? 1 : 0

  project = var.gcp_project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_service_account.lab.email}"
}

# Optional disposable sandbox agent SA with zero project-wide permissions.
# Exists solely as a Tier-2 IAM quarantine target (disable/enable).
resource "google_service_account" "quarantine_target" {
  count = var.enable_quarantine_target_sa ? 1 : 0

  project      = var.gcp_project_id
  account_id   = local.resolved_quarantine_target_sa_id
  display_name = local.resolved_quarantine_target_display_name
  description  = "Disposable sandbox agent SA for ${local.resolved_service_name} Tier-2 IAM quarantine (zero project permissions)."
}

# Strictly resource-scoped ServiceAccountAdmin so the lab runtime SA can
# disable/re-enable ONLY the disposable quarantine target SA (never project-wide).
resource "google_service_account_iam_member" "quarantine_target_admin" {
  count = var.enable_quarantine_target_sa ? 1 : 0

  service_account_id = google_service_account.quarantine_target[0].name
  role               = "roles/iam.serviceAccountAdmin"
  member             = "serviceAccount:${google_service_account.lab.email}"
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
    service_account                  = google_service_account.lab.email
    timeout                          = var.request_timeout
    max_instance_request_concurrency = var.max_instance_request_concurrency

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
        # Cloud Run holds traffic until this passes, so the period sets the cold-start floor.
        # The servers are ready in under 0.5 s; 1 s x 50 keeps the same 50 s startup budget.
        initial_delay_seconds = 0
        timeout_seconds       = 1
        period_seconds        = 1
        failure_threshold     = 50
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
              version = env.key == "OTLP_AUTH_HEADER" ? var.otlp_auth_header_secret_version : "latest"
            }
          }
        }
      }
    }
  }

  # The deploy workflow (google-github-actions/deploy-cloudrun) owns the image and stamps its own
  # labels and client fields on every deploy. Ignoring them keeps lab plans clean instead of
  # rolling a new revision just to strip deploy metadata.
  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      labels,
      template[0].labels,
      client,
      client_version,
      scaling,
    ]
  }

  depends_on = [
    google_project_iam_member.datastore_user,
    google_project_iam_member.vertex_ai_user,
    google_secret_manager_secret_iam_member.secret_accessor,
    google_service_account_iam_member.quarantine_target_admin,
  ]
}

# Scoped per-service roles/run.developer so each lab's dedicated deployer SA
# (sa-deploy-<slug>) can deploy revisions ONLY to its own Cloud Run service.
resource "google_cloud_run_v2_service_iam_member" "deployer_run_developer" {
  count = var.deployer_service_account_email != "" ? 1 : 0

  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.lab.name
  role     = "roles/run.developer"
  member   = "serviceAccount:${var.deployer_service_account_email}"
}

# Public HTTP invoker so Cloudflare Workers (0trust-lab-router) can reach Cloud Run
# without static GCP keys; L7 middleware verifies the signed X-Lab-Router-Token.
resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.lab.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
