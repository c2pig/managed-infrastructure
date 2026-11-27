# GCP Production Foundation Stack (`stacks/envs/prod/gcp/foundation`)

Provisions the shared, zero-idle-cost GCP project, GCS Terraform remote state bucket, and keyless OIDC foundation for all `0trust-lab-*` Cloud Run backends, `0trust.dev`, and `managed-infrastructure`:

- **GCP Project & Billing Budget**: Creates or adopts project `zerotrust-dev-c2pig` (display name `0trust-dev`, `auto_create_network = false`, `prevent_destroy = true`), links `var.gcp_billing_account_id`, and configures a `$10 USD/month` `google_billing_budget` (alerts at 50%, 80%, 100% actual and 100% forecasted spend, plus optional `billing_notification_channels` and `billing_pubsub_topic`). All `0trust.dev` Cloud Run services (`modules/cloud-run-lab`) default to `gcp_project_id = "zerotrust-dev-c2pig"`.
- **APIs**: `cloudresourcemanager`, `serviceusage`, `run`, `firestore`, `artifactregistry`, `secretmanager`, `storage`, `iam`, `iamcredentials`, `sts`, `billingbudgets`.
- **GCS Remote State Bucket (`0trust-dev-tfstate`)**: Always Free single-region `US-CENTRAL1`, `STANDARD`, `uniform_bucket_level_access = true`, `public_access_prevention = "enforced"`, `versioning.enabled = true`, `force_destroy = false`, `prevent_destroy = true`, lifecycle rule pruning archived noncurrent versions (`num_newer_versions = 5`, `age = 30`). State prefix for this stack: `platform/gcp-foundation`.
- **Firestore (Native mode)**: `(default)` database in `var.gcp_region` (`us-central1` free-tier eligible, `prevent_destroy = true`) + `google_firestore_field` background TTL policy on `kv_state.expireAt`.
- **Artifact Registry**: Docker repository `zerotrust-labs` with active cleanup policies (`cleanup_policy_dry_run = false`, `keep-recent` retaining 3 versions, `delete-old-untagged` deleting untagged images older than 24h).
- **Secret Manager Shells**: Metadata shells only (`lab-router-secret`, `lab1-jwt-secret`, `lab1-pam-api-token`, `lab1-entra-ext-client-secret`, `lab2-sn-agent-callback-token`, `grafana-otlp-auth-header`). Secret values are provisioned out-of-band per [`docs/secrets.md`](../../../../../docs/secrets.md) or via write-only `secret_data_wo` and never stored in Terraform state.
- **GitHub Actions WIF OIDC Lockdown**: Workload Identity Pool `github-actions-pool`, OIDC provider `github-oidc` restricted to `assertion.repository_owner == 'c2pig' && assertion.ref == 'refs/heads/main'` and an explicit allowlist of `github_lab_repos` + `github_hub_repo` + `github_infra_repo`.
  - **Per-Lab Deployer SAs (`sa-deploy-<slug>`)**: Dedicated SA per lab repo with `roles/iam.workloadIdentityUser` bound strictly to its own repository, repo-scoped `roles/artifactregistry.writer` on `zerotrust-labs`, and GCS IAM Condition restricting `roles/storage.objectAdmin` to `objects/labs/<slug>/`.
  - **Hub & Infra Terraform SAs**: `sa-tf-0trust-dev` (`objects/hub/`) and `sa-tf-managed-infra` (`objects/platform/`).
  - **Legacy Shared SA (`github-cloudrun-deployer`)**: Gated behind `enable_legacy_shared_deployer` (default `true` for zero-downtime cutover; set `false` after all 9 lab workflows migrate to `sa-deploy-<slug>`).

## Zero Idle Cost Invariant

This stack intentionally provisions **no** VPC connectors, **no** Memorystore/Redis instances, **no** Cloud SQL databases, and **no** GCP HTTP(S) Load Balancers.

## Usage & Remote State Bootstrap

See [`docs/state-backends.md`](../../../../../docs/state-backends.md) for the complete GCS state bootstrap and `terraform init -migrate-state` runbook.

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform plan
terraform apply
```

Populate secret versions out-of-band after `apply`:

```bash
printf '%s' "$LAB_ROUTER_SECRET" | gcloud secrets versions add lab-router-secret --data-file=-
```
