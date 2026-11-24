# GCP — Production

| Stack (subdir to add) | Scope |
|----------------------|--------|
| `foundation/` | Dedicated GCP project (`zerotrust-dev` / `0trust-dev`), `$10 USD/mo` billing budget, required APIs, Firestore Native (`kv_state.expireAt` TTL), Artifact Registry (`0trust-labs`), Secret Manager shells, GitHub Actions WIF OIDC |
| `iam/` | Project/folder IAM bindings |
| `gke/` | Clusters (if applicable) |
| `data/` | Cloud SQL, GCS, BigQuery |

**Project ID:** `zerotrust-dev` (default for all `0trust.dev` services)

**Folder / org:** _TBD_
