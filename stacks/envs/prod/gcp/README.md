# GCP — Production

| Stack (subdir to add) | Scope |
|----------------------|--------|
| `foundation/` | Dedicated GCP project (`zerotrust-dev` / `0trust-dev`), `$10 USD/mo` billing budget, required APIs, Firestore Native (`kv_state.expireAt` TTL), Artifact Registry (`0trust-labs`), Secret Manager shells, GitHub Actions WIF OIDC |
| `iam/` | Project/folder IAM bindings |
| `gke/` | Clusters (if applicable) |
| `data/` | Cloud SQL, GCS, BigQuery |

**Project ID:** `zerotrust-dev` (default for all `0trust.dev` services)

**Folder / org:** _TBD_

## Planning gcp/foundation from a workstation

- Plan and apply this stack from a trusted workstation only. Use `terraform plan -lock=false -input=false` for read-only checks.
- With Application Default Credentials, reading the billing budget returns a 403 unless a quota project is set: `export GOOGLE_CLOUD_QUOTA_PROJECT=zerotrust-dev-c2pig`.
- The billing account bills in MYR. The budget defaults (45 MYR) match the live budget, so a clean plan shows no changes.
- Keep `terraform.tfvars` free of removed variables (`grafana_otlp_auth_header_version`, `lab1_jwt_secret_version`).
