# Module: `cloud-run-lab`

Provisions a zero-idle-cost **GCP Cloud Run v2** backend service for a `0trust-lab-*` repository with a dedicated least-privilege runtime service account.

## Security & Cost Invariants

- **Zero Idle Cost**: `min_instance_count = 0`, `cpu_idle = true`, no VPC connector, no Memorystore/Redis, no Cloud SQL, no GCP HTTP(S) Load Balancer.
- **Least-Privilege Runtime SA (`sa-lab-<slug>`)**:
  - `roles/datastore.user` for Firestore Native `kv_state` reads/writes.
  - Per-secret `roles/secretmanager.secretAccessor` bound strictly to `lab_router_secret_id` + `values(secret_env_vars)` (never project-wide).
  - Optional per-SA `roles/iam.serviceAccountUser` for `deployer_service_account_email`.
- **Direct Origin Protection**: Always mounts `LAB_ROUTER_SECRET` from Secret Manager so the container's L7 middleware enforces constant-time `X-Lab-Router-Secret` validation on `/api/*` while exempting `/healthz` for Cloud Run kubelet probes.
- **Grafana Cloud OTLP Observability**:
  - `otlp_endpoint` (default `https://otlp-gateway-prod-ap-southeast-1.grafana.net/otlp`) is injected as `OTLP_ENDPOINT` alongside `OTEL_SERVICE_NAME` (`zerotrust-lab-<lab_slug>`) before `plain_env_vars`, allowing per-lab overrides.
  - `otlp_auth_header_secret_id` (default `grafana-otlp-auth-header`) is mounted as `OTLP_AUTH_HEADER` before `secret_env_vars` and automatically receives a per-secret `roles/secretmanager.secretAccessor` binding for `sa-lab-<slug>`.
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
