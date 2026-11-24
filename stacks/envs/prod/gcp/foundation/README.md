# GCP Production Foundation Stack (`stacks/envs/prod/gcp/foundation`)

Provisions the shared, zero-idle-cost GCP foundation for all `0trust-lab-*` Cloud Run backends:

- **APIs**: `run`, `firestore`, `artifactregistry`, `secretmanager`, `iam`, `iamcredentials`, `sts`.
- **Firestore (Native mode)**: `(default)` database in `var.gcp_region` (`us-central1` free-tier eligible) + `google_firestore_field` background TTL policy on `kv_state.expireAt`.
- **Artifact Registry**: Docker repository `0trust-labs` with active cleanup policies (`cleanup_policy_dry_run = false`, `keep-recent` retaining 3 versions, `delete-old-untagged` deleting untagged images older than 24h).
- **Secret Manager Shells**: Metadata shells only (`lab-router-secret`, `lab1-jwt-secret`, `lab1-pam-api-token`, `lab1-entra-ext-client-secret`, `lab2-sn-agent-callback-token`, `otlp-auth-header`). Secret values are provisioned out-of-band per [`docs/secrets.md`](../../../../../docs/secrets.md) and never stored in Terraform state.
- **GitHub Actions WIF OIDC**: Workload Identity Pool `github-actions-pool`, OIDC provider `github-oidc` (`assertion.repository_owner == 'c2pig'`), and `github-cloudrun-deployer` SA (`roles/run.developer`, repo-scoped `roles/artifactregistry.writer`, per-lab-SA `roles/iam.serviceAccountUser`) bound strictly to `c2pig/0trust-lab-*` repositories.

## Zero Idle Cost Invariant

This stack intentionally provisions **no** VPC connectors, **no** Memorystore/Redis instances, **no** Cloud SQL databases, and **no** GCP HTTP(S) Load Balancers.

## Usage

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
