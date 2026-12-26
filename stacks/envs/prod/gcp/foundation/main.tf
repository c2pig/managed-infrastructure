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
    "aiplatform.googleapis.com",
    "cloudkms.googleapis.com",
    "dlp.googleapis.com",
    "bigquery.googleapis.com",
  ])

  # Workbenches (lab.0trust.dev) come from the shared registry.
  workbenches   = jsondecode(file("${path.module}/../../workbenches.json")).workbenches
  all_lab_repos = [for w in local.workbenches : w.repo]

  lab_repo_slugs = {
    for repo in local.all_lab_repos :
    repo => trimprefix(trimprefix(split("/", repo)[1], "0trust-lab-"), "0trust-")
  }

  # GCP service account IDs are limited to 30 chars, so long repo slugs set `deployer_sa_slug` in workbenches.json.
  # It overrides ONLY the SA account_id; the slug itself still drives the tfstate prefix (labs/<slug>/) and WIF bindings.
  lab_deployer_sa_slug_overrides = {
    for w in local.workbenches : w.repo => w.deployer_sa_slug if try(w.deployer_sa_slug, null) != null
  }

  # Org-move support: each lab repo is also accepted under the additional owners (same repo name).
  # Resources stay keyed by the original repo name; only the WIF principal bindings gain aliases.
  lab_repo_aliases = {
    for pair in flatten([
      for repo in local.all_lab_repos : [
        for owner in var.github_additional_owners : {
          alias = "${owner}/${split("/", repo)[1]}"
          repo  = repo
        }
      ]
    ]) : pair.alias => pair.repo
  }

  allowed_github_owners = concat([var.github_org], var.github_additional_owners)
  allowed_owners_cel    = join(", ", [for o in local.allowed_github_owners : "'${o}'"])

  allowed_github_repos = concat(
    local.all_lab_repos,
    keys(local.lab_repo_aliases),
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
    # A shell without TF_VAR_gcp_billing_account_id would plan to unlink billing.
    # Link or move billing deliberately, outside a routine apply.
    ignore_changes = [billing_account]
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

# 1b. Monthly Billing Budget Alert (45 MYR default; display name keeps the legacy "usd" suffix to avoid a rename) scoped to this project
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

  lifecycle {
    # The provider cannot read back an empty all_updates_rule and always plans to re-add it.
    ignore_changes = [all_updates_rule]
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

  # owner/scope drive scripts/audit-secrets.sh (orphan and rotation checks). Every shell here is a shared platform
  # secret. Add rotate-by=YYYY-MM-DD with a manual label when a rotation is due.
  labels = {
    managed-by  = "terraform"
    environment = "production"
    owner       = "platform"
    scope       = "shared"
  }

  depends_on = [
    google_project_service.apis["secretmanager.googleapis.com"],
  ]
}

# 4b. grafana-otlp-auth-header versions are no longer managed by Terraform. A plain
# apply from a workstation without the write-only variables used to plan a destroy of
# the live version. Add new versions out of band (gcloud secrets versions add); the
# removed block forgets any existing version in state without destroying it.
removed {
  from = google_secret_manager_secret_version.grafana_otlp_auth_header

  lifecycle {
    destroy = false
  }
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

  attribute_condition = "assertion.repository_owner in [${local.allowed_owners_cel}] && assertion.ref == 'refs/heads/main' && assertion.repository in [${local.allowed_repos_cel}]"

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
  account_id   = "sa-deploy-${lookup(local.lab_deployer_sa_slug_overrides, each.key, each.value)}"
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

# Same deployer SA, reachable from the repo's name under additional owners (GitHub org move).
resource "google_service_account_iam_member" "lab_deployer_wif_alias" {
  for_each = local.lab_repo_aliases

  service_account_id = google_service_account.lab_deployer[each.value].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${each.key}"
}

# 5a-2. Cloudflare Pages deploy token: stored once in Secret Manager and read by each lab's deploy workflow over
# GitHub OIDC (WIF, main branch only), replacing a per-repo CLOUDFLARE_API_TOKEN copy. Value set out of band with
# scripts/set-cloudflare-deploy-token.sh.
resource "google_secret_manager_secret_iam_member" "lab_deployer_cloudflare_pages_token" {
  for_each = local.lab_repo_slugs

  project   = local.project_id
  secret_id = google_secret_manager_secret.shells["cloudflare-pages-deploy-token"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.lab_deployer[each.key].email}"
}

resource "google_artifact_registry_repository_iam_member" "lab_deployer_ar_writer" {
  for_each = local.lab_repo_slugs

  project    = local.project_id
  location   = google_artifact_registry_repository.labs.location
  repository = google_artifact_registry_repository.labs.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.lab_deployer[each.key].email}"
}

# The collector deploy workflow (deploy-collector.yml) pushes its image as sa-tf-managed-infra.
resource "google_artifact_registry_repository_iam_member" "infra_tf_deployer_ar_writer" {
  project    = local.project_id
  location   = google_artifact_registry_repository.labs.location
  repository = google_artifact_registry_repository.labs.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.infra_tf_deployer.email}"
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

# 5b-2. Hub weekly reset SA (c2pig/0trust.dev weekly-reset workflow -> Firestore kv_state).
# Replaces the static GCP_SERVICE_ACCOUNT_JSON key that Cloudflare Pages used for the canonical reset write.
# Keyless: the workflow impersonates it through the same WIF pool (main branch of the hub repo only).
resource "google_service_account" "hub_reset" {
  project      = local.project_id
  account_id   = "sa-reset-0trust-dev"
  display_name = "Hub weekly reset (0trust.dev)"
  description  = "Keyless writer of the hub canonical reset documents in Firestore for ${var.github_hub_repo}."

  depends_on = [
    google_project_service.apis["iam.googleapis.com"],
  ]
}

resource "google_service_account_iam_member" "hub_reset_wif" {
  service_account_id = google_service_account.hub_reset.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_hub_repo}"
}

# Firestore has no per-collection IAM; the SA has no other roles and no key, so it can only be used from the
# hub repo's main branch.
resource "google_project_iam_member" "hub_reset_datastore" {
  project = local.project_id
  role    = "roles/datastore.user"
  member  = "serviceAccount:${google_service_account.hub_reset.email}"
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

# Bucket-level list only (GCS list cannot be prefix-conditioned); object read/write stays strictly
# scoped to the platform/ prefix above. Splitting SAs per stack was considered and rejected (single owner).
resource "google_storage_bucket_iam_member" "infra_tf_deployer_tfstate_bucket_reader" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${google_service_account.infra_tf_deployer.email}"
}

# 5d. Grafana provisioning: the CI deployer may read only the hand-created Grafana service account token.
# (Secret is created by hand; Terraform manages the IAM binding only.) Applied from a trusted workstation.
resource "google_secret_manager_secret_iam_member" "infra_tf_deployer_grafana_sa_token" {
  project   = local.project_id
  secret_id = "grafana-sa-token"
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.infra_tf_deployer.email}"
}
