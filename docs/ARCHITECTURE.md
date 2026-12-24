# `managed-infrastructure` Local Architecture

> **Global Ecosystem Role:** Provisions multi-cloud Terraform stacks and reusable modules for **All Labs (1–9)** on [`0trust.dev`](https://github.com/c2pig/0trust.dev/blob/main/docs/ECOSYSTEM_MAP.md).

```mermaid
flowchart TB
    TF["Modular Terraform Stacks (GCS Remote State: 0trust-dev-tfstate)"]

    subgraph GlobalStacks ["Global Platform Stacks (stacks/global)"]
        S_CF["cloudflare/platform<br/>(Zones + SSL Strict + Shared STATE_KV)"]
        S_CF_ACC["cloudflare/access<br/>(Zero Trust Organization)"]
        S_ENTRA["entra/platform<br/>(Read-Only Tenant Contract)"]
        S_AUTH0["auth0/platform<br/>(Read-Only OIDC Contract)"]
    end

    subgraph EnvStacks ["Environment Stacks (stacks/envs/prod)"]
        S_GCP["gcp/foundation<br/>(Project zerotrust-dev-c2pig, $10/mo Budget, GCS tfstate,<br/>Firestore Native + TTL, Artifact Registry, Secret Shells,<br/>Locked-Down GitHub WIF OIDC + Per-Lab SAs + labs.auto.tfvars.json)"]
        S_EDGE["edge-access<br/>(CF Access Okta OIDC IdP + 12h Public/Private Lab Gates)"]
        S_CIAM["workforce-ciam<br/>(Wraps modules/entra-external-ciam + moved blocks)"]
        S_COLL["gcp/telemetry-collector<br/>(Cloud Run collector + Scheduler 15 min + Pub/Sub + DLQ,<br/>read-only sign-in, billing and ServiceNow pulls to Grafana OTLP;<br/>Cloudflare account id is a plain env var, not a secret)"]
    end

    subgraph ShowcaseStacks ["Showcase Stacks (stacks/showcase)"]
        S_CC["cross-cloud-agent-identity<br/>(GCP SA -> AWS STS OIDC + Python 3.12 Lambda)"]
    end

    subgraph Workers ["Platform Workers (workers/)"]
        W_CLEANUP["0trust-jit-access-cleanup (Live · DRY_RUN=false)<br/>(Hourly Cron 0 * * * * -> CF Access / Okta / Entra Graph)"]
    end

    subgraph ReusableModules ["Reusable Modules (modules/)"]
        M1["cloud-run-lab<br/>(Zero-Idle Cloud Run v2, Per-Service run.developer,<br/>ignore_changes image, 30s timeout, OTLP, Optional Vertex AI + Quarantine SA)"]
        M2["cloudflare-pages-lab<br/>(Model 1 Lab Pages, Optional Prod/Preview KV Isolation)"]
        M3["entra-external-ciam<br/>(Auth Code + PKCE Only, 180d Secret Expiry, JIT Group)"]
        M4["aws-gcp-oidc-trust<br/>(GCP SA -> AWS IAM Role Web Identity Trust)"]
    end

    TF --> GlobalStacks
    TF --> EnvStacks
    S_COLL -.->|reads| S_GCP
    TF --> ShowcaseStacks
    TF --> ReusableModules
    S_CIAM --> M3
    S_CC --> M4
    W_CLEANUP -.->|"Deprovisions >12h Security Pass"| GlobalStacks
    W_CLEANUP -.->|"Revokes Access Sessions & Seats"| S_EDGE
```

- **GCS Remote State Control Plane (`0trust-dev-tfstate`)**: Single-region `US-CENTRAL1` Always Free GCS bucket (`uniform_bucket_level_access = true`, `public_access_prevention = "enforced"`, `versioning.enabled = true`, `prevent_destroy = true`, 30-day archived lifecycle pruning). Every platform stack (`platform/*`), hub stack (`hub/0trust-dev`), and lab stack (`labs/<slug>`) uses an isolated GCS prefix guarded by per-SA IAM Conditions. See [`docs/state-backends.md`](state-backends.md).
- **Shared Cloudflare Platform (`stacks/global/cloudflare/platform`)**: Provisions and exports `account_id`, `zone_ids`, and the shared `state_kv_namespace_id` (`0trust-dev-state-kv`), enforcing zone security baseline `ssl = "strict"`, `min_tls_version = "1.2"`, `always_use_https = "on"`.
- **Shared Cloudflare Zero Trust (`stacks/global/cloudflare/access`)**: Manages the account-wide `cloudflare_zero_trust_organization` (`c2pig.cloudflareaccess.com`) in GCS prefix `platform/cloudflare-access`; application-specific Access apps, policies, tunnels, and IdPs stay in their respective lab/app repositories.
- **Entra External ID Applications (`stacks/global/entra/applications`)**: Provisions the `0trust-okta-federation` OIDC app registration (`4320h` client secret, Auth Code only, `openid profile email`), `0trust Security Pass Email OTP` self-service sign-up user flow (via `microsoft/msgraph`), and the least-privilege `0trust-campus-cleanup` SP (`User.ReadWrite.All`, `4320h` secret) in `0trustlab.ciamlogin.com` (`platform/entra-applications`). Cross-stack plaintext `client_secret` outputs are disabled.
- **Okta Platform (`stacks/global/okta/platform`)**: Provisions `temp-security-pass`, the `Entra Security Pass` OIDC IdP (`request_signature_scope = "NONE"`, JIT `AUTO` + `firstName`/`lastName` profile mapping fallback), IdP Discovery Policy routing, 1FA app sign-on (for `cloudflare-access`, Lab 1 bookmark, and Okta Dashboard) + skip-MFA-enrollment policies for `temp-security-pass`, the `cloudflare-access` OIDC app (`groups` claim), legacy Lab 1–9 bookmark tiles (pointing at `old-lab.0trust.dev`), and the `0trust.dev — Security Consultant Hub` (`https://lab.0trust.dev/`) bookmark tile in `integrator-7711076.okta.com` (`platform/okta`). Consumes `TF_VAR_entra_okta_federation_client_secret` instead of cross-stack `remote_state` secret outputs; plaintext `cloudflare_app_client_secret` output is removed.
- **Edge Access Gate (`stacks/envs/prod/edge-access`)**: Protects the workbench paths and `/api/*` on `lab.0trust.dev` (the hub page `/` stays public) and the legacy labs on the hidden host `old-lab.0trust.dev` (`<slug>*` and `/api/*`, one `legacy_lab_hosts` list) behind Cloudflare Access (`c2pig.cloudflareaccess.com`) using the Okta OIDC IdP (`type = "oidc"`, `claims = ["name", "groups"]`, `12h` session), consuming `labs.auto.tfvars.json` generated from `@c2pig/lab-contracts` (`scripts/generate-labs-tfvars.mjs`) to route `public_labs` + the workbenches from the shared registry [`stacks/envs/prod/workbenches.json`](../stacks/envs/prod/workbenches.json) under `temp-security-pass` and `private_labs` under an internal operator allowlist (`deny_others` fallback) in GCS prefix `platform/edge-access`. Consumes `TF_VAR_okta_client_secret` instead of cross-stack `remote_state` secret outputs; plaintext `lab_router_service_token_client_secret` output is removed. A separate `0trust.dev E2E Tests Service Token` with a `non_identity` Service Auth policy (precedence 2, before `deny_others`) lets automated Playwright/smoke tests pass the lab Access app without interactive login; its secret is a sensitive output published by `scripts/publish-e2e-secrets.sh` to GitHub Actions secrets and Secret Manager. The raw `*.pages.dev` origins are gated by a separate router-only Access app; a workbench with `"pages_project": false` in the registry is left out until its Pages project exists. Per-deployment hosts (`*.<project>.pages.dev`) are gated for every lab and workbench with a Pages project, derived from the same registry.
- **Workforce CIAM (`stacks/envs/prod/workforce-ciam`)**: Wraps `modules/entra-external-ciam` with `moved {}` blocks in GCS prefix `platform/workforce-ciam`.
- **12-Hour Cleanup Worker (`workers/jit-access-cleanup` -> `0trust-jit-access-cleanup`)**: Hourly Cloudflare Worker Cron (`0 * * * *`, `DRY_RUN = "false"`) scanning Okta group `temp-security-pass` (`00g1amr4pg2XEj9MW698`) and deprovisioning visitors older than `PASS_TTL_HOURS` (`12h`) across Cloudflare Access, Okta, and Entra External ID. Replaced legacy `0trust-campus-cleanup` (`workers/campus-cleanup/`, retired in Wave 6).
- **Shared GCP Foundation (`stacks/envs/prod/gcp/foundation`)**:
  - Provisions or adopts `zerotrust-dev-c2pig` (`prevent_destroy = true`, `auto_create_network = false`, conditional `user_project_override = !var.create_gcp_project`, mutual-exclusion check on `gcp_org_id`/`gcp_folder_id`) with `$10 USD/month` `google_billing_budget` and optional `all_updates_rule` notification channels / Pub/Sub topic.
  - Enables required APIs (`cloudresourcemanager`, `serviceusage`, `run`, `firestore`, `artifactregistry`, `secretmanager`, `storage`, `iam`, `iamcredentials`, `sts`, `billingbudgets`, `aiplatform`).
  - Provisions Firestore Native `(default)` (`prevent_destroy = true`) with background TTL policy on `kv_state.expireAt`, Artifact Registry Docker repo `zerotrust-labs` (keep 3 versions, delete untagged >24h), and Secret Manager shells (including generic `cloudflare-api-token` for Cloudflare One / WAF / Posture labs, `okta-api-token` for Okta platform provisioning, `lab3-github-token` for Lab 3 Cloud Run `GITHUB_TOKEN`, `cloudflare-pages-deploy-token` (read by every lab deployer SA over GitHub OIDC so lab repos hold no Cloudflare deploy secret), plus optional write-only `secret_data_wo` for `grafana-otlp-auth-header`; the lab1 session JWT key is now derived by Cloud KMS, so `lab1-jwt-secret` no longer exists).
  - **Keyless GitHub Actions WIF OIDC Lockdown**: `github-oidc` restricts tokens to `assertion.repository_owner == 'c2pig' && assertion.ref == 'refs/heads/main'` AND an explicit repository allowlist (`github_lab_repos` synced from `@c2pig/lab-contracts` via `labs.auto.tfvars.json` + `github_hub_repo` + `github_infra_repo`). Provisions dedicated per-lab deployer SAs (`sa-deploy-<slug>`, max 30 chars; long workbench slugs set `deployer_sa_slug` in `workbenches.json`: `c2pig/0trust-devsecops-supply-chain` uses the slug `devsecops-sc` → `sa-deploy-devsecops-sc`, while its tfstate prefix stays `labs/devsecops-supply-chain/`; `c2pig/0trust-sase-data-secops` fits without override → `sa-deploy-sase-data-secops`, prefix `labs/sase-data-secops/`; `c2pig/0trust-agent-federated-identity` uses the override `agent-fed-id` → `sa-deploy-agent-fed-id`, prefix `labs/agent-federated-identity/`). with prefix-scoped GCS state IAM (`objects/labs/<slug>/`) and repo-scoped `roles/artifactregistry.writer`, plus `sa-tf-0trust-dev` (`objects/hub/`) and `sa-tf-managed-infra` (`objects/platform/`). The foundation `required_apis` list also enables `cloudkms.googleapis.com` and `dlp.googleapis.com` (Workbench 4 BYOK master key + Cloud DLP).
  - **Hub weekly reset SA**: `sa-reset-0trust-dev` (keyless, WIF from `c2pig/0trust.dev` main only, `roles/datastore.user`, no key) writes the canonical reset documents to Firestore from the `weekly-reset` workflow. It replaces the static `GCP_SERVICE_ACCOUNT_JSON` key that Cloudflare Pages used; its email is output `hub_reset_service_account_email`.
  - **Secret Manager conventions**: every secret shell carries `owner`, `scope` and `managed-by` labels (foundation sets them from `local.secret_owners`; unlisted shells default to `owner=platform`, `scope=shared`). `scripts/audit-secrets.sh` reports unlabeled, orphaned and past-due secrets from metadata only. See `docs/secrets.md`.
  - **Telemetry (`foundation/telemetry.tf`)**: BigQuery datasets `telemetry` (decision-event and platform audit-log sink tables, `telemetry_retention_days = 400`) and `billing_export` (target of the console-enabled Cloud Billing export), Cloud Logging sinks `afi-decision-events-to-bq` (Cloud Run stdout `afi.event/v1` rows) and `platform-audit-to-bq` with unique writer identities granted `roles/bigquery.dataEditor` on the telemetry dataset only, and optional Data Access audit configs behind `enable_data_access_logs` (default `false`). Views live in `scripts/bq` and are applied by `scripts/bq/apply-views.sh`. Audit evidence stays in the lab's retention-locked bucket, never in BigQuery.
- **Reusable Modules (`modules/`)**:
  - [`modules/cloud-run-lab`](../modules/cloud-run-lab/main.tf): Zero-idle Cloud Run v2 (`min_instance_count = 0`, `cpu_idle = true`, `timeout = "30s"`, `max_instance_request_concurrency = 40`, `lifecycle { ignore_changes = [template[0].containers[0].image] }`), startup probe every 1 s (keeps the first request after idle short), router calls verified by signed `X-Lab-Router-Token` (`lab_router_secret_id` is optional and off by default), dedicated runtime SA `sa-lab-<slug>`, per-secret `roles/secretmanager.secretAccessor`, optional pinned `otlp_auth_header_secret_version`, per-service `roles/run.developer` + `roles/iam.serviceAccountUser` for `deployer_service_account_email`, optional `enable_vertex_ai` (`roles/aiplatform.user` + `GCP_PROJECT_ID`/`GCP_REGION`/`VERTEX_MODEL`), and optional `enable_quarantine_target_sa` (zero-permission disposable sandbox SA + resource-scoped `roles/iam.serviceAccountAdmin` + `AGENT_RUNTIME_SA_EMAIL`).
  - [`modules/cloudflare-pages-lab`](../modules/cloudflare-pages-lab/main.tf): Static SPA Pages project with conditional production `STATE_KV` and isolated optional `preview_state_kv_namespace_id` (production KV is never bound to preview).
  - [`modules/entra-external-ciam`](../modules/entra-external-ciam/main.tf): Auth Code + PKCE only (`implicit_grant` disabled), `requested_access_token_version = 2`, 180-day bounded client secret expiry (`4320h`, `ignore_changes = [display_name, end_date_relative]` to prevent replacing adopted live secrets, and `ignore_changes = [owners]` on the adopted JIT group), canonical `https://lab.0trust.dev/api/workforce-journey/entra/callback` default redirect URI.
  - [`modules/aws-gcp-oidc-trust`](../modules/aws-gcp-oidc-trust/main.tf): Cross-cloud GCP SA → AWS IAM Role Web Identity trust with `existing_oidc_provider_arn` precondition guard.
  - [`modules/cloud-run-service`](../modules/cloud-run-service/main.tf): Generic zero-idle Cloud Run v2 service (`min_instance_count = 0`, `cpu_idle = true`), dedicated SA, optional Firestore `datastore.user`, per-secret access, deployer IAM, and explicit `invoker_members`.
  - [`modules/kms-signer`](../modules/kms-signer/main.tf): Cloud KMS key ring, `for_each` crypto keys (`ASYMMETRIC_SIGN` / `ENCRYPT_DECRYPT`), and per-key IAM bindings.
  - [`modules/firestore-ttl`](../modules/firestore-ttl/main.tf): Firestore Native `expireAt` TTL policy (`google_firestore_field`).
- **CI Validation, Plan/Apply & Security Scanning**: [`.github/workflows/terraform-ci.yml`](../.github/workflows/terraform-ci.yml) runs `terraform fmt -check -recursive`, matrix `terraform init -backend=false && terraform validate` across all 10 active stacks and 7 modules, `@c2pig/lab-contracts` `labs.auto.tfvars.json` parity check, `tflint`, and `trivy config`. [`.github/workflows/terraform.yml`](../.github/workflows/terraform.yml) runs `workflow_dispatch` `terraform plan` and `environment: production`-gated `terraform apply` on `refs/heads/main` via `sa-tf-managed-infra` WIF OIDC (`GCP_WIF_PROVIDER` + `GCP_TF_SERVICE_ACCOUNT`).
- **Global Diagrams**: [`0trust.dev/docs/diagrams/platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/platform_capability_zoomin.svg) · [`0trust.dev/docs/diagrams/workforce_journey_platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/workforce_journey_platform_capability_zoomin.svg)

## Grafana as code (`grafana/`, `stacks/envs/prod/grafana`)

Dashboard and alert generators live in `grafana/` (moved from `c2pig/0trust.dev` `infra/grafana`). Workflow `.github/workflows/grafana.yml` tests them on PRs, upserts via the Grafana API on merge to `main` (phase 1) and runs a nightly `terraform plan` of `stacks/envs/prod/grafana` as drift detection (phase 2). The token is read from Secret Manager `grafana-sa-token` through keyless WIF (`sa-tf-managed-infra`, accessor binding in foundation); no GitHub secret holds it. Repo variable `GRAFANA_URL` is required.

## Telemetry Collector (`services/collector/`, `stacks/envs/prod/gcp/telemetry-collector`)

The telemetry collector service (`services/collector/`, moved from `c2pig/0trust.dev`) runs on Cloud Run (`zerotrust-collector`) and is tested on PRs and deployed on `main` by `.github/workflows/deploy-collector.yml`.

## Agent Platform (shared egress governance)

`stacks/envs/prod/gcp/agent-platform/` owns one egress Agent Gateway (`agent-egress-gw`), its IAP authorization extension and policy, and the reconcile scripts. Workbenches own their agent (Agent Runtime engine) and MCP endpoint and declare them, with a short prefix, in `agents.json`. Registry entries and a per-agent access policy are created per workbench; the gateway allows an agent to reach only its own registered destinations plus the runtime's Google hosts. It is scripted because the Agent Gateway resource exists only in `google-nightly`. Setup and run order: that stack's README.

```mermaid
flowchart LR
  A5["WB5 agent (Agent Runtime)"] --> GW["agent-egress-gw (managed)"]
  A1["WB1 agent (Agent Runtime)"] --> GW
  A6["WB6 agent (Agent Runtime)"] --> GW
  GW --> AZ["IAP authz extension and policy"]
  GW -.->|"registered only"| REG["Agent Registry (per workbench entries)"]
  REG -.-> M5["WB5 MCP endpoint"]
  REG -.-> M1["WB1 MCP endpoint"]
  REG -.-> M6["WB6 MCP endpoint"]
```

Agent Platform stack: the extension mode (`enforce` or `dry-run`) is declared in `stacks/envs/prod/gcp/agent-platform/agents.json` (`gateway.mode`, live `enforce`), and the README documents the gateway migration order.

Entra applications stack: the `azuread` provider authenticates in CI through a GitHub OIDC federated credential on `0trust-terraform-ci` (no stored client secret on the plan job), while the `msgraph` provider keeps `use_oidc = false` and uses the client secret Terraform generates for `0trust-entra-userflow-admin`.

Telemetry collector Entra access: the collector first presents the Cloud Run service account's Google ID token (audience `api://AzureADTokenExchange`) as a `client_assertion` to the `0trust-signin-reader` federated credential, and the service runs with `ENTRA_ASSERTION=on` and no stored Entra secret (`entra-signin-reader-secret` is retired). The code still falls back to `ENTRA_CLIENT_SECRET` if one is ever configured.

Telemetry collector Okta access: the collector builds a `private_key_jwt` assertion signed by Cloud KMS (`kr-telemetry-collector/okta-collector-jwt`, RS256, `roles/cloudkms.signerVerifier` on `sa-collector`) and exchanges it at `/oauth2/v1/token` for a short-lived `okta.logs.read` token, falling back to `SSWS OKTA_API_TOKEN` only if configured and the exchange fails. Set `OKTA_ASSERTION=off` to force the fallback token.

Foundation: `sa-tf-managed-infra` also holds `roles/artifactregistry.writer` on the `zerotrust-labs` repository so `deploy-collector.yml` can push the collector image (repository-scoped, no project-wide role).

Collector stack: `sa-tf-managed-infra` holds `roles/run.developer` on the `zerotrust-collector` service and `roles/iam.serviceAccountUser` on `sa-collector` only, so `deploy-collector.yml` can update the image.
