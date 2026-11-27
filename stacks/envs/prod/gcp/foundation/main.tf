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
    "storage.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "billingbudgets.googleapis.com",
  ])

  lab_repo_slugs = {
    for repo in var.github_lab_repos :
    repo => trimprefix(split("/", repo)[1], "0trust-lab-")
  }

  allowed_github_repos = concat(
    var.github_lab_repos,
    [var.github_hub_repo, var.github_infra_repo]
  )

  allowed_repos_cel = join(", ", [for repo in local.allowed_github_repos : "'${repo}'"])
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

  lifecycle {
    prevent_destroy = true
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

  all_updates_rule {
    disable_default_iam_recipients   = false
    monitoring_notification_channels = var.billing_notification_channels
    pubsub_topic                     = var.billing_pubsub_topic != "" ? var.billing_pubsub_topic : null
  }

  depends_on = [
    google_project_service.apis["billingbudgets.googleapis.com"],
  ]
}

# 1c. GCS Remote State Bucket (Always Free single-region US-CENTRAL1, uniform IAM, versioned)
resource "google_storage_bucket" "tfstate" {
  project                     = local.project_id
  name                        = var.tfstate_bucket_name
  location                    = "US-CENTRAL1"
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 5
      age                = 30
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  labels = {
    managed-by  = "terraform"
    environment = "production"
    purpose     = "terraform-state"
  }

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [
    google_project_service.apis["storage.googleapis.com"],
  ]
}

# 2. Firestore (Native mode) default database + background TTL policy on kv_state.expireAt
resource "google_firestore_database" "default" {
  project     = local.project_id
  name        = "(default)"
  location_id = var.gcp_region
  type        = "FIRESTORE_NATIVE"

  lifecycle {
    prevent_destroy = true
  }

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

# 5. GitHub Actions Workload Identity Federation (OIDC -> GCP) + Per-Repo Least-Privilege Deployer SAs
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
  description                        = "OIDC provider restricted to refs/heads/main on explicit ${var.github_org} allowlisted repositories."

  attribute_condition = "assertion.repository_owner == '${var.github_org}' && assertion.ref == 'refs/heads/main' && assertion.repository in [${local.allowed_repos_cel}]"

  attribute_mapping = {
    "google.subject"             = "assertion.sub"
    "attribute.actor"            = "assertion.actor"
    "attribute.repository"       = "assertion.repository"
    "attribute.repository_owner" = "assertion.repository_owner"
    "attribute.ref"              = "assertion.ref"
    "attribute.ref_type"         = "assertion.ref_type"
  }

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# 5a. Dedicated Per-Lab Deployer Service Accounts (sa-deploy-<slug>)
resource "google_service_account" "lab_deployer" {
  for_each = local.lab_repo_slugs

  project      = local.project_id
  account_id   = "sa-deploy-${each.value}"
  display_name = "GitHub Actions Deployer (${each.value})"
  description  = "Dedicated keyless OIDC deployer SA for ${each.key}."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
  ]
}

resource "google_service_account_iam_member" "lab_deployer_wif" {
  for_each = local.lab_repo_slugs

  service_account_id = google_service_account.lab_deployer[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${each.key}"
}

resource "google_artifact_registry_repository_iam_member" "lab_deployer_ar_writer" {
  for_each = local.lab_repo_slugs

  project    = local.project_id
  location   = google_artifact_registry_repository.labs.location
  repository = google_artifact_registry_repository.labs.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.lab_deployer[each.key].email}"
}

resource "google_storage_bucket_iam_member" "lab_deployer_tfstate_object_admin" {
  for_each = local.lab_repo_slugs

  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.lab_deployer[each.key].email}"

  condition {
    title       = "tfstate-prefix-labs-${each.value}"
    description = "Restrict Terraform state access strictly to labs/${each.value}/ prefix."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.tfstate.name}/objects/labs/${each.value}/\")"
  }
}

resource "google_storage_bucket_iam_member" "lab_deployer_tfstate_bucket_reader" {
  for_each = local.lab_repo_slugs

  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${google_service_account.lab_deployer[each.key].email}"
}

# 5b. Dedicated Hub Terraform Deployer SA (c2pig/0trust.dev -> GCS prefix hub/)
resource "google_service_account" "hub_tf_deployer" {
  project      = local.project_id
  account_id   = "sa-tf-0trust-dev"
  display_name = "GitHub Actions Terraform Deployer (0trust.dev)"
  description  = "Keyless OIDC Terraform state & hub deployer SA for ${var.github_hub_repo}."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
  ]
}

resource "google_service_account_iam_member" "hub_tf_deployer_wif" {
  service_account_id = google_service_account.hub_tf_deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_hub_repo}"
}

resource "google_storage_bucket_iam_member" "hub_tf_deployer_tfstate_object_admin" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.hub_tf_deployer.email}"

  condition {
    title       = "tfstate-prefix-hub"
    description = "Restrict Terraform state access strictly to hub/ prefix."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.tfstate.name}/objects/hub/\")"
  }
}

resource "google_storage_bucket_iam_member" "hub_tf_deployer_tfstate_bucket_reader" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${google_service_account.hub_tf_deployer.email}"
}

# 5c. Dedicated Platform Infra Terraform Deployer SA (c2pig/managed-infrastructure -> GCS prefix platform/)
resource "google_service_account" "infra_tf_deployer" {
  project      = local.project_id
  account_id   = "sa-tf-managed-infra"
  display_name = "GitHub Actions Terraform Deployer (managed-infrastructure)"
  description  = "Keyless OIDC Terraform state & platform deployer SA for ${var.github_infra_repo}."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
  ]
}

resource "google_service_account_iam_member" "infra_tf_deployer_wif" {
  service_account_id = google_service_account.infra_tf_deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_infra_repo}"
}

resource "google_storage_bucket_iam_member" "infra_tf_deployer_tfstate_object_admin" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.infra_tf_deployer.email}"

  condition {
    title       = "tfstate-prefix-platform"
    description = "Restrict Terraform state access strictly to platform/ prefix."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.tfstate.name}/objects/platform/\")"
  }
}

resource "google_storage_bucket_iam_member" "infra_tf_deployer_tfstate_bucket_reader" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${google_service_account.infra_tf_deployer.email}"
}

# 5d. Legacy Shared Deployer SA (gated for zero-downtime cutover to per-lab sa-deploy-<slug>)
resource "google_service_account" "github_cloudrun_deployer" {
  count = var.enable_legacy_shared_deployer ? 1 : 0

  project      = local.project_id
  account_id   = "github-cloudrun-deployer"
  display_name = "GitHub Actions Cloud Run Deployer (Legacy Shared)"
  description  = "Legacy shared OIDC deployer SA for ${var.github_org}/0trust-lab-* Cloud Run services. Disable after cutover to sa-deploy-<slug>."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
  ]
}

resource "google_project_iam_member" "deployer_run_developer" {
  count = var.enable_legacy_shared_deployer ? 1 : 0

  project = local.project_id
  role    = "roles/run.developer"
  member  = "serviceAccount:${google_service_account.github_cloudrun_deployer[0].email}"
}

resource "google_artifact_registry_repository_iam_member" "deployer_ar_writer" {
  count = var.enable_legacy_shared_deployer ? 1 : 0

  project    = local.project_id
  location   = google_artifact_registry_repository.labs.location
  repository = google_artifact_registry_repository.labs.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.github_cloudrun_deployer[0].email}"
}

resource "google_service_account_iam_member" "deployer_act_as_lab" {
  for_each = var.enable_legacy_shared_deployer ? var.lab_service_account_names : toset([])

  service_account_id = each.value
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.github_cloudrun_deployer[0].email}"
}

resource "google_service_account_iam_member" "github_wif_binding" {
  for_each = var.enable_legacy_shared_deployer ? toset(var.github_lab_repos) : toset([])

  service_account_id = google_service_account.github_cloudrun_deployer[0].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${each.value}"
}
