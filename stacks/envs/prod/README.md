# Production (`prod`)

| Stack | Path | Purpose |
|-------|------|---------|
| GCP Foundation | `gcp/foundation/` | Dedicated GCP project (`zerotrust-dev-c2pig`), GCS tfstate, Firestore Native, Artifact Registry, Secret Manager shells, GitHub WIF OIDC |
| Edge Access | `edge-access/` | Cloudflare Access Okta OIDC IdP, workbench gates (`workbenches.json`), Router-only Pages protection |

Global providers (Cloudflare, Entra, Okta, Auth0) live under `stacks/global/`.
