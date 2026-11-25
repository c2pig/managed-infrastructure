locals {
  project_id     = var.create_gcp_project ? google_project.this[0].project_id : data.google_project.existing[0].project_id
  project_number = var.create_gcp_project ? google_project.this[0].number : data.google_project.existing[0].number

  required_apis = toset([
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "run.googleapis.com",
    "firestore.googleapis.com",
    "artifactregistry.googleapis.com",
    "secretmanager.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "billingbudgets.googleapis.com",
  ])
}

# 0. Dedicated GCP Project for all 0trust.dev services + $10/month Billing Budget
resource "google_project" "this" {
  count = var.create_gcp_project ? 1 : 0

  name                = var.gcp_project_name
  project_id          = var.gcp_project_id
  billing_account     = var.gcp_billing_account_id != "" ? var.gcp_billing_account_id : null
  org_id              = var.gcp_org_id != "" ? var.gcp_org_id : null
  folder_id           = var.gcp_folder_id != "" ? var.gcp_folder_id : null
  auto_create_network = false

  labels = {
    managed-by  = "terraform"
    environment = "production"
    ecosystem   = "0trust-dev"
  }
}

data "google_project" "existing" {
  count = var.create_gcp_project ? 0 : 1

  project_id = var.gcp_project_id
}

# 1. Enable required GCP APIs
resource "google_project_service" "apis" {
  for_each = local.required_apis

  project            = local.project_id
  service            = each.value
  disable_on_destroy = false

  depends_on = [
    google_project.this,
  ]
}

# 1b. Monthly Billing Budget Alert ($10 USD default) scoped to this project
resource "google_billing_budget" "monthly_cap" {
  count = var.gcp_billing_account_id != "" ? 1 : 0

  billing_account = var.gcp_billing_account_id
  display_name    = "${var.gcp_project_name}-monthly-${var.monthly_budget_usd}usd"

  budget_filter {
    projects = ["projects/${local.project_number}"]
  }

  amount {
    specified_amount {
      currency_code = var.gcp_budget_currency
      units         = tostring(var.monthly_budget_usd)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 0.8
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  depends_on = [
    google_project_service.apis["billingbudgets.googleapis.com"],
  ]
}

# 2. Firestore (Native mode) default database + background TTL policy on kv_state.expireAt
resource "google_firestore_database" "default" {
  project     = local.project_id
  name        = "(default)"
  location_id = var.gcp_region
  type        = "FIRESTORE_NATIVE"

  depends_on = [
    google_project_service.apis["firestore.googleapis.com"],
  ]
}

resource "google_firestore_field" "kv_ttl" {
  project    = local.project_id
  database   = google_firestore_database.default.name
  collection = "kv_state"
  field      = "expireAt"

  ttl_config {}

  depends_on = [
    google_firestore_database.default,
  ]
}

# 3. Artifact Registry Docker repository with active cleanup policies (zero-bloat / free-tier)
resource "google_artifact_registry_repository" "labs" {
  project                = local.project_id
  location               = var.gcp_region
  repository_id          = "zerotrust-labs"
  description            = "Container images for 0trust.dev Cloud Run lab backends."
  format                 = "DOCKER"
  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"

    most_recent_versions {
      keep_count = var.artifact_registry_keep_count
    }
  }

  cleanup_policies {
    id     = "delete-old-untagged"
    action = "DELETE"

    condition {
      tag_state  = "UNTAGGED"
      older_than = "86400s"
    }
  }

  depends_on = [
    google_project_service.apis["artifactregistry.googleapis.com"],
  ]
}

# 4. Secret Manager shells (NO secret values in Terraform state; versions populated out-of-band)
resource "google_secret_manager_secret" "shells" {
  for_each = toset(var.secret_ids)

  project   = local.project_id
  secret_id = each.value

  replication {
    auto {}
  }

  labels = {
    managed-by  = "terraform"
    environment = "production"
  }

  depends_on = [
    google_project_service.apis["secretmanager.googleapis.com"],
  ]
}

# 4b. Optional write-only version for grafana-otlp-auth-header (zero plaintext in terraform.tfstate)
resource "google_secret_manager_secret_version" "grafana_otlp_auth_header" {
  count = var.grafana_otlp_auth_header_version > 0 ? 1 : 0

  secret                 = google_secret_manager_secret.shells["grafana-otlp-auth-header"].id
  secret_data_wo         = var.grafana_otlp_auth_header
  secret_data_wo_version = var.grafana_otlp_auth_header_version
}

# 5. GitHub Actions Workload Identity Federation (OIDC -> GCP) + Deployer SA
resource "google_iam_workload_identity_pool" "github" {
  project                   = local.project_id
  workload_identity_pool_id = "github-actions-pool"
  display_name              = "GitHub Actions OIDC Pool"
  description               = "Keyless OIDC federation pool for ${var.github_org} GitHub Actions workflows."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
    google_project_service.apis["iamcredentials.googleapis.com"],
    google_project_service.apis["sts.googleapis.com"],
  ]
}

resource "google_iam_workload_identity_pool_provider" "github_oidc" {
  project                            = local.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-oidc"
  display_name                       = "GitHub Actions OIDC Provider"
  description                        = "OIDC provider restricted to ${var.github_org} repositories."

  attribute_condition = "assertion.repository_owner == '${var.github_org}'"

  attribute_mapping = {
    "google.subject"             = "assertion.sub"
    "attribute.actor"            = "assertion.actor"
    "attribute.repository"       = "assertion.repository"
    "attribute.repository_owner" = "assertion.repository_owner"
  }

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "github_cloudrun_deployer" {
  project      = local.project_id
  account_id   = "github-cloudrun-deployer"
  display_name = "GitHub Actions Cloud Run Deployer"
  description  = "Keyless OIDC deployer SA for ${var.github_org}/0trust-lab-* Cloud Run services."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
  ]
}

# Allow deployer SA to deploy Cloud Run services/revisions
resource "google_project_iam_member" "deployer_run_developer" {
  project = local.project_id
  role    = "roles/run.developer"
  member  = "serviceAccount:${google_service_account.github_cloudrun_deployer.email}"
}

# Scoped Artifact Registry writer permission strictly on the 0trust-labs repository
resource "google_artifact_registry_repository_iam_member" "deployer_ar_writer" {
  project    = local.project_id
  location   = google_artifact_registry_repository.labs.location
  repository = google_artifact_registry_repository.labs.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.github_cloudrun_deployer.email}"
}

# Optional scoped ServiceAccountUser bindings for lab runtime SAs (never project-wide)
resource "google_service_account_iam_member" "deployer_act_as_lab" {
  for_each = var.lab_service_account_names

  service_account_id = each.value
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.github_cloudrun_deployer.email}"
}

# Bind Workload Identity User strictly to the explicit list of c2pig/0trust-lab-* repos
resource "google_service_account_iam_member" "github_wif_binding" {
  for_each = toset(var.github_lab_repos)

  service_account_id = google_service_account.github_cloudrun_deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${each.value}"
}
