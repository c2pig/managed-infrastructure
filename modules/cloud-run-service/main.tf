locals {
  unique_secret_ids = toset(values(var.secret_env_vars))
}

resource "google_service_account" "this" {
  project      = var.gcp_project_id
  account_id   = var.service_account_id
  display_name = var.service_account_display_name
  description  = var.service_account_description
}

resource "google_project_iam_member" "datastore_user" {
  count = var.enable_datastore ? 1 : 0

  project = var.gcp_project_id
  role    = "roles/datastore.user"
  member  = "serviceAccount:${google_service_account.this.email}"
}

resource "google_secret_manager_secret_iam_member" "secret_accessor" {
  for_each = local.unique_secret_ids

  project   = var.gcp_project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.this.email}"
}

resource "google_service_account_iam_member" "deployer_act_as" {
  count = var.deployer_service_account_email != "" ? 1 : 0

  service_account_id = google_service_account.this.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${var.deployer_service_account_email}"
}

resource "google_cloud_run_v2_service" "this" {
  project             = var.gcp_project_id
  name                = var.service_name
  location            = var.gcp_region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.deletion_protection
  labels              = var.labels

  template {
    service_account = google_service_account.this.email
    timeout         = var.request_timeout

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

      dynamic "env" {
        for_each = var.plain_env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = var.secret_env_vars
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
}

resource "google_cloud_run_v2_service_iam_member" "deployer_run_developer" {
  count = var.deployer_service_account_email != "" ? 1 : 0

  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.developer"
  member   = "serviceAccount:${var.deployer_service_account_email}"
}

resource "google_cloud_run_v2_service_iam_member" "invokers" {
  for_each = toset(var.invoker_members)

  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = each.value
}
