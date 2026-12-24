# Module: `cloud-run-lab`

Provisions a zero-idle-cost **GCP Cloud Run v2** backend service for a `0trust-lab-*` repository with a dedicated least-privilege runtime service account.

## Security & Cost Invariants

- **Zero Idle Cost**: `min_instance_count = 0`, `cpu_idle = true`, `request_timeout = "30s"`, `max_instance_request_concurrency = 40`, no VPC connector, no Memorystore/Redis, no Cloud SQL, no GCP HTTP(S) Load Balancer.
- **CI Image Drift Safety**: `lifecycle { ignore_changes = [template[0].containers[0].image] }` prevents Terraform from rolling back container digests pushed by CI/CD workflows.
- **Least-Privilege Runtime SA (`sa-lab-<slug>`)**:
  - `roles/datastore.user` for Firestore Native `kv_state` reads/writes.
  - Per-secret `roles/secretmanager.secretAccessor` bound strictly to `values(secret_env_vars)` (plus `lab_router_secret_id` when set) (never project-wide).
  - Optional per-service `roles/run.developer` and per-SA `roles/iam.serviceAccountUser` for `deployer_service_account_email` (eliminating project-wide `roles/run.developer`).
  - Optional Vertex AI (`enable_vertex_ai = true`): grants `roles/aiplatform.user` on `var.gcp_project_id` and injects `GCP_PROJECT_ID`, `GCP_REGION`, and `VERTEX_MODEL` (`gemini-2.5-flash-lite` default).
  - Optional Tier-2 Quarantine Target SA (`enable_quarantine_target_sa = true`): provisions a disposable sandbox agent SA (e.g., `sa-lab3-agent-runtime`) with zero project-wide permissions, grants `sa-lab-<slug>` `roles/iam.serviceAccountAdmin` **scoped strictly to that disposable SA resource**, and injects `AGENT_RUNTIME_SA_EMAIL`.
- **Firestore Cross-Lab Isolation & `$0/mo` Free-Tier Analysis**:
  - GCP's Always Free Firestore tier (1 GiB storage, 50k reads / 20k writes / 20k deletes per day) applies **only** to the `(default)` database.
  - Creating separate named Firestore databases per lab would exit the free tier and incur monthly cost across all 9 labs.
  - Labs therefore share `(default)` with strict key-prefix isolation (`lab1:*`, `lab2:*`, ...) in `KvAdapter`. Paid environments requiring hard database-level IAM isolation can set `firestore_database` to a named database ID.
- **Direct Origin Protection**: `/api/*` accepts only calls that carry a valid ES256 `X-Lab-Router-Token` from the router (`@c2pig/lab-runtime` >= 0.4.4, public keys at `https://lab.0trust.dev/.well-known/router-jwks.json`). `/healthz` is exempt for Cloud Run probes. The legacy `LAB_ROUTER_SECRET` mount is optional and off by default.
- **Fast Cold Start**: the startup probe runs every second (50 attempts). Cloud Run holds traffic until it passes, so a longer period adds directly to the first request after idle.
- **Grafana Cloud OTLP Observability**:
  - `otlp_endpoint` (default `https://otlp-gateway-prod-ap-southeast-1.grafana.net/otlp`) is injected as `OTLP_ENDPOINT` alongside `OTEL_SERVICE_NAME` (`zerotrust-lab-<lab_slug>`) before `plain_env_vars`, allowing per-lab overrides.
  - `otlp_auth_header_secret_id` (default `grafana-otlp-auth-header`, version controlled via `otlp_auth_header_secret_version`, default `"latest"`) is mounted as `OTLP_AUTH_HEADER` before `secret_env_vars` and automatically receives a per-secret `roles/secretmanager.secretAccessor` binding for `sa-lab-<slug>`.
  - **Secret Format (`grafana-otlp-auth-header`)**: Must store `Basic <base64(instanceId:glc_token)>` (NOT `Authorization=Basic ...`).

## Usage

```hcl
module "cloud_run_lab" {
  source = "git::https://github.com/c2pig/managed-infrastructure.git//modules/cloud-run-lab?ref=main"

  gcp_project_id                 = var.gcp_project_id
  gcp_region                     = var.gcp_region
  lab_slug                       = "workforce-journey"
  image                          = var.container_image
  deployer_service_account_email = var.deployer_service_account_email

  plain_env_vars = {
    ENTRA_EXT_AUTHORITY = var.entra_ext_authority
    ENTRA_EXT_CLIENT_ID = var.entra_ext_client_id
    ENTRA_EXT_TENANT_ID = var.entra_ext_tenant_id
    PRIVILEGED_GROUP_ID = var.privileged_group_id
    PAM_API_URL         = var.pam_api_url
  }

  secret_env_vars = {
    LAB1_JWT_SECRET         = "lab1-jwt-secret"
    PAM_API_TOKEN           = "lab1-pam-api-token"
    ENTRA_EXT_CLIENT_SECRET = "lab1-entra-ext-client-secret"
  }
}
```
