# `managed-infrastructure` Local Architecture

> **Global Ecosystem Role:** Provisions multi-cloud Terraform stacks for **All Labs (1–3)** on [`0trust.dev`](https://github.com/c2pig/0trust.dev/blob/main/docs/ECOSYSTEM_MAP.md).

```mermaid
flowchart TB
    TF["Modular Terraform / OpenTofu Stacks"]
    S1["iam-zero-trust (SCIM / JIT / Entra / Okta SP)"]
    S2["cross-cloud-trust (AWS STS OIDC + Bedrock IAM)"]
    S3["agent-runtime (GCP Cloud Run / Vertex / MCP Proxy)"]
    S4["cloudflare (Zones + Shared STATE_KV + DNS)"]
    S5["showcase/entra-external-lab1 (Entra External ID CIAM + Email OTP + JIT Group)"]
    S6["envs/prod/gcp/foundation (Project zerotrust-dev + $10/mo Budget, Firestore Native + TTL, Artifact Registry, Secret Shells, GitHub WIF OIDC)"]
    M1["modules/cloudflare-pages-lab (Model 1 Lab Pages + KV + Optional Domain)"]
    M2["modules/entra-external-ciam (Reusable Lab 1 CIAM + JIT Group)"]
    M3["modules/cloud-run-lab (Zero-Idle Cloud Run v2 + Least-Privilege SA + Per-Secret IAM)"]

    TF --> S1
    TF --> S2
    TF --> S3
    TF --> S4
    TF --> S5
    TF --> S6
    TF --> M1
    TF --> M2
    TF --> M3
```

- **Shared Cloudflare Platform (`stacks/global/cloudflare/platform`)**: Provisions and exports `account_id`, `zone_ids`, and the shared `state_kv_namespace_id` (`0trust-dev-state-kv`) consumed by `0trust.dev` and `0trust-lab-*` static SPA deployments.
- **Shared GCP Foundation (`stacks/envs/prod/gcp/foundation`)**: Provisions the dedicated `0trust.dev` GCP project (`zerotrust-dev-c2pig`, display name `0trust-dev`, `auto_create_network = false`) with a `$10 USD/month` `google_billing_budget` (50%/80%/100% actual & 100% forecasted alerts), enables required APIs (`run`, `firestore`, `artifactregistry`, `secretmanager`, `iam`, `iamcredentials`, `sts`, `billingbudgets`), provisions Firestore (Native mode) `(default)` with a `google_firestore_field` background TTL policy on `kv_state.expireAt`, provisions Artifact Registry Docker repo `zerotrust-labs` (`cleanup_policy_dry_run = false`, keep 3 recent versions, delete untagged images >24h), creates Secret Manager secret shells (including `grafana-otlp-auth-header` for Grafana Cloud OTLP export, with optional write-only `secret_data_wo` provisioning via `TF_VAR_grafana_otlp_auth_header` + `TF_VAR_grafana_otlp_auth_header_version` so zero plaintext secrets enter Terraform state), and configures keyless GitHub Actions Workload Identity Federation (`github-actions-pool` / `github-oidc`, `assertion.repository_owner == 'c2pig'`) bound strictly to `c2pig/0trust-lab-*` repositories via `github-cloudrun-deployer`. All `0trust.dev` services (`modules/cloud-run-lab`) default to `gcp_project_id = "zerotrust-dev-c2pig"`.
- **Reusable Lab Modules**:
  - [`modules/cloud-run-lab`](../modules/cloud-run-lab/main.tf): Provisions a per-lab `google_cloud_run_v2_service` (`zerotrust-lab-<slug>`, `min_instance_count = 0`, `cpu_idle = true`, port `8080`, `/healthz` startup/liveness probes, `INGRESS_TRAFFIC_ALL`, `allUsers` `roles/run.invoker`, no VPC connector/Memorystore/GCP LB) with a dedicated least-privilege runtime SA (`sa-lab-<slug>`, `roles/datastore.user`, per-secret `roles/secretmanager.secretAccessor` always including `LAB_ROUTER_SECRET` and `OTLP_AUTH_HEADER` via `grafana-otlp-auth-header`, and optional scoped `roles/iam.serviceAccountUser` for `github-cloudrun-deployer`). Also injects `OTEL_SERVICE_NAME` (`zerotrust-lab-<slug>`) and `OTLP_ENDPOINT` (defaulting to Grafana Cloud OTLP) before caller overrides.
  - [`modules/cloudflare-pages-lab`](../modules/cloudflare-pages-lab/main.tf) and [`modules/entra-external-ciam`](../modules/entra-external-ciam/main.tf): Allow each Model 1 `0trust-lab-*` repository to provision its Pages project (default `enable_custom_domain = false` behind `0trust-lab-router` at `lab.0trust.dev/<lab-slug>`) and lab-scoped identity resources without duplicating platform IaC.
- **Workforce Journey CIAM Stack**: [`stacks/showcase/entra-external-lab1/`](../stacks/showcase/entra-external-lab1/README.md) provisions `0trust-dev-lab1-ciam` (`requested_access_token_version = 2`, `ENTRA_EXT_*` + `PRIVILEGED_GROUP_ID`, callbacks `https://lab.0trust.dev/api/workforce-journey/entra/callback` & `https://0trust.dev/api/workforce-journey/entra/callback`) consumed by `0trust.dev` Cloudflare Pages.
- **Global Diagrams**: [`0trust.dev/docs/diagrams/platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/platform_capability_zoomin.svg) · [`0trust.dev/docs/diagrams/workforce_journey_platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/workforce_journey_platform_capability_zoomin.svg)
