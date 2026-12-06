# Production (`prod`)

| Stack | Path | Purpose |
|-------|------|---------|
| GCP Foundation | `gcp/foundation/` | Dedicated GCP project (`zerotrust-dev-c2pig`), GCS tfstate, Firestore Native, Artifact Registry, Secret Manager shells, GitHub WIF OIDC |
| Edge Access | `edge-access/` | Cloudflare Access Okta OIDC IdP, public/private lab gates (`labs.auto.tfvars.json`), Router-only Pages protection |
| Workforce CIAM | `workforce-ciam/` | Lab 1 Entra External ID CIAM app & JIT group (`modules/entra-external-ciam`) |

Global providers (Cloudflare, Entra, Okta, Auth0) live under `stacks/global/`.
