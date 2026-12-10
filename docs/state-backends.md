# State Backends & GCS Migration Runbook

All active Terraform stacks across `managed-infrastructure`, `0trust.dev`, and the 9 `0trust-lab-*` repositories standardize on **Google Cloud Storage (GCS)** native remote state (`bucket = "0trust-dev-tfstate"`).

- **Bucket**: `0trust-dev-tfstate` (provisioned by `stacks/envs/prod/gcp/foundation`)
- **Region & Cost**: Single-region `US-CENTRAL1`, `STANDARD` storage class — stays within GCP's **Always Free** tier (5 GiB/month, `$0/mo`).
- **Security Controls**:
  - `uniform_bucket_level_access = true`
  - `public_access_prevention = "enforced"`
  - `versioning.enabled = true` (lifecycle rule prunes archived noncurrent versions after 30 days / keeping 5 newer versions)
  - `force_destroy = false` and `lifecycle { prevent_destroy = true }`
  - **Per-repo IAM Condition isolation**: Each GitHub Actions OIDC deployer SA (`sa-tf-managed-infra`, `sa-tf-0trust-dev`, `sa-deploy-<slug>`) receives `roles/storage.objectAdmin` restricted strictly via CEL IAM Condition (`resource.name.startsWith("projects/_/buckets/0trust-dev-tfstate/objects/<prefix>/")`) plus `roles/storage.legacyBucketReader`.

---

## Canonical GCS State Prefix Table

| Repository / Stack Path | GCS Bucket | GCS Prefix | Deployer OIDC SA |
| :--- | :--- | :--- | :--- |
| `managed-infrastructure/stacks/envs/prod/gcp/foundation` | `0trust-dev-tfstate` | `platform/gcp-foundation` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/global/cloudflare/platform` | `0trust-dev-tfstate` | `platform/cloudflare` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/global/cloudflare/access` | `0trust-dev-tfstate` | `platform/cloudflare-access` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/global/entra/platform` | `0trust-dev-tfstate` | `platform/entra` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/global/entra/applications` | `0trust-dev-tfstate` | `platform/entra-applications` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/global/auth0/platform` | `0trust-dev-tfstate` | `platform/auth0` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/global/okta/platform` | `0trust-dev-tfstate` | `platform/okta` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/envs/prod/workforce-ciam` | `0trust-dev-tfstate` | `platform/workforce-ciam` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/showcase/cross-cloud-agent-identity` | `0trust-dev-tfstate` | `platform/cross-cloud-agent-identity` | `sa-tf-managed-infra` |
| `managed-infrastructure/stacks/envs/prod/edge-access` | `0trust-dev-tfstate` | `platform/edge-access` | `sa-tf-managed-infra` |
| `0trust.dev/infra/terraform` | `0trust-dev-tfstate` | `hub/0trust-dev` | `sa-tf-0trust-dev` |
| `0trust-lab-workforce-journey/infra/terraform` | `0trust-dev-tfstate` | `labs/workforce-journey` | `sa-deploy-workforce-journey` |
| `0trust-lab-agentic-transaction/infra/terraform` | `0trust-dev-tfstate` | `labs/agentic-transaction` | `sa-deploy-agentic-transaction` |
| `0trust-lab-secops-resilience/infra/terraform` | `0trust-dev-tfstate` | `labs/secops-resilience` | `sa-deploy-secops-resilience` |
| `0trust-lab-devsecops-gatekeeper/infra/terraform` | `0trust-dev-tfstate` | `labs/devsecops-gatekeeper` | `sa-deploy-devsecops-gatekeeper` |
| `0trust-lab-sase-tunnel/infra/terraform` | `0trust-dev-tfstate` | `labs/sase-tunnel` | `sa-deploy-sase-tunnel` |
| `0trust-lab-secops-soar/infra/terraform` | `0trust-dev-tfstate` | `labs/secops-soar` | `sa-deploy-secops-soar` |
| `0trust-lab-data-byok/infra/terraform` | `0trust-dev-tfstate` | `labs/data-byok` | `sa-deploy-data-byok` |
| `0trust-lab-grc-compliance/infra/terraform` | `0trust-dev-tfstate` | `labs/grc-compliance` | `sa-deploy-grc-compliance` |
| `0trust-lab-resilience-tabletop/infra/terraform` | `0trust-dev-tfstate` | `labs/resilience-tabletop` | `sa-deploy-resilience-tabletop` |

---

## Operator Runbook: First-Time GCS Bootstrap & State Migration

> **Prerequisite**: Authenticate locally with `gcloud auth application-default login` using a GCP principal that has Project Owner / Storage Admin on `zerotrust-dev-c2pig`.

### Step 1: Create the GCS State Bucket (Chicken-and-Egg Bootstrap)

Because `stacks/envs/prod/gcp/foundation` now declares `backend "gcs" { bucket = "0trust-dev-tfstate" }`, create the bucket once (or target it before migrating state):

```bash
gcloud storage buckets create gs://0trust-dev-tfstate \
  --project=zerotrust-dev-c2pig \
  --location=us-central1 \
  --default-storage-class=STANDARD \
  --uniform-bucket-level-access \
  --public-access-prevention

gcloud storage buckets update gs://0trust-dev-tfstate --versioning
```

### Step 2: Migrate `gcp/foundation` Local State to GCS

```bash
cd stacks/envs/prod/gcp/foundation

# Copy existing local terraform.tfstate into GCS prefix platform/gcp-foundation
terraform init -migrate-state

# Import the bootstrapped bucket into state so Terraform manages its lifecycle & IAM
terraform import google_storage_bucket.tfstate zerotrust-dev-c2pig/0trust-dev-tfstate

# Review plan carefully — confirm zero unintended destroys
terraform plan
terraform apply
```

### Step 3: Migrate Remaining Platform Stacks to GCS

Run in each active stack that previously used local `terraform.tfstate`:

```bash
for stack in \
  stacks/global/cloudflare/platform \
  stacks/global/cloudflare/access \
  stacks/global/entra/platform \
  stacks/global/auth0/platform \
  stacks/envs/prod/workforce-ciam \
  stacks/envs/prod/edge-access \
  stacks/showcase/cross-cloud-agent-identity; do
  (
    cd "$stack"
    terraform init -migrate-state
    terraform plan
  )
done
```

> **Note for `stacks/envs/prod/workforce-ciam`**: `moved {}` blocks automatically relocate existing state addresses into `module.entra_ciam.*` with zero resource recreation.

### Step 4: Remove Duplicate Secret Shell (If Previously Applied)

If the legacy duplicate secret `otlp-auth-header` existed in your prior `gcp/foundation` state and you prefer to retain it out-of-band without Terraform deleting it:

```bash
cd stacks/envs/prod/gcp/foundation
terraform state rm 'google_secret_manager_secret.shells["otlp-auth-header"]'
```

### Step 5: Configure GitHub Repository Variables for Per-Lab OIDC Deployers

Read the newly provisioned per-repo OIDC SA emails from `gcp/foundation`:

```bash
cd stacks/envs/prod/gcp/foundation
terraform output -json lab_deployer_service_account_emails
terraform output -raw hub_tf_deployer_service_account_email
terraform output -raw infra_tf_deployer_service_account_email
terraform output -raw workload_identity_provider
```

Update each repository's GitHub Actions variables/secrets:
- Each `c2pig/0trust-lab-<slug>`: set `GCP_DEPLOYER_SERVICE_ACCOUNT` (or `GCP_SERVICE_ACCOUNT`) to `sa-deploy-<slug>@zerotrust-dev-c2pig.iam.gserviceaccount.com` and `GCP_WORKLOAD_IDENTITY_PROVIDER` to `workload_identity_provider`.
- `c2pig/0trust.dev`: set `GCP_TF_SERVICE_ACCOUNT` to `sa-tf-0trust-dev@zerotrust-dev-c2pig.iam.gserviceaccount.com`.
- `c2pig/managed-infrastructure`: set `GCP_TF_SERVICE_ACCOUNT` to `sa-tf-managed-infra@zerotrust-dev-c2pig.iam.gserviceaccount.com`.

### Step 6: Legacy Shared Deployer SA Status

The legacy shared `github-cloudrun-deployer` SA and its project-wide `roles/run.developer` binding have been permanently retired and removed from `stacks/envs/prod/gcp/foundation` following cutover to per-lab `sa-deploy-<slug>` service accounts.

### Step 7: Post-Migration Verification

```bash
# Confirm state objects exist in GCS with versioning enabled
gcloud storage ls -l -a gs://0trust-dev-tfstate/platform/

# Confirm no local state files remain uncommitted
git status
```

> **Wave 6 State Migration Status (Completed 2026-12-06)**:
> - `platform/campus-access/default.tfstate` → `platform/edge-access/default.tfstate` (migrated, `terraform plan` = `No changes`, legacy object deleted, backup stored in `platform/_backups/`).
> - `platform/entra-external-lab1/default.tfstate` → `platform/workforce-ciam/default.tfstate` (migrated with `moved {}` blocks, `terraform plan` = `No changes`, legacy object deleted, backup stored in `platform/_backups/`).

## Why `gcp/foundation` is not in the CI workflow

`sa-tf-managed-infra` is intentionally limited to the `platform/` state prefix of `0trust-dev-tfstate`. It holds no project-level roles, so it cannot read `google_project`, IAM, WIF or billing resources, and a CI plan of `gcp/foundation` fails with `the user does not have permission to access Project "zerotrust-dev-c2pig"`. Granting it that access would let a CI token manage IAM and the WIF trust boundary, so the foundation stack is plan/applied from a trusted workstation (`terraform plan`/`apply` with the owner's gcloud credentials) and is not offered in `terraform.yml`. `terraform-ci.yml` still runs fmt/validate/lint/scan on it.
