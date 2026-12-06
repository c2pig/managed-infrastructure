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
        S_GCP["gcp/foundation<br/>(Project zerotrust-dev-c2pig, $10/mo Budget, GCS tfstate,<br/>Firestore Native + TTL, Artifact Registry, Secret Shells,<br/>Locked-Down GitHub WIF OIDC + Per-Lab SAs)"]
    end

    subgraph ShowcaseStacks ["Showcase Stacks (stacks/showcase)"]
        S_CIAM["entra-external-lab1<br/>(Wraps modules/entra-external-ciam + moved blocks)"]
        S_CC["cross-cloud-agent-identity<br/>(GCP SA -> AWS STS OIDC + Python 3.12 Lambda)"]
        S_CAMPUS["campus-access<br/>(CF Access Okta OIDC IdP + 12h Lab 1 Gate)"]
    end

    subgraph Workers ["Platform Workers (workers/)"]
        W_CLEANUP["0trust-campus-cleanup<br/>(Hourly Cron 0 * * * * -> CF Access / Okta / Entra Graph)"]
    end

    subgraph ReusableModules ["Reusable Modules (modules/)"]
        M1["cloud-run-lab<br/>(Zero-Idle Cloud Run v2, Per-Service run.developer,<br/>ignore_changes image, 30s timeout, OTLP, Optional Vertex AI + Quarantine SA)"]
        M2["cloudflare-pages-lab<br/>(Model 1 Lab Pages, Optional Prod/Preview KV Isolation)"]
        M3["entra-external-ciam<br/>(Auth Code + PKCE Only, 180d Secret Expiry, JIT Group)"]
        M4["aws-gcp-oidc-trust<br/>(GCP SA -> AWS IAM Role Web Identity Trust)"]
    end

    TF --> GlobalStacks
    TF --> EnvStacks
    TF --> ShowcaseStacks
    TF --> ReusableModules
    S_CIAM --> M3
    S_CC --> M4
    W_CLEANUP -.->|"Deprovisions >12h Security Pass"| GlobalStacks
    W_CLEANUP -.->|"Revokes Access Sessions & Seats"| S_CAMPUS
```

- **GCS Remote State Control Plane (`0trust-dev-tfstate`)**: Single-region `US-CENTRAL1` Always Free GCS bucket (`uniform_bucket_level_access = true`, `public_access_prevention = "enforced"`, `versioning.enabled = true`, `prevent_destroy = true`, 30-day archived lifecycle pruning). Every platform stack (`platform/*`), hub stack (`hub/0trust-dev`), and lab stack (`labs/<slug>`) uses an isolated GCS prefix guarded by per-SA IAM Conditions. See [`docs/state-backends.md`](state-backends.md).
- **Shared Cloudflare Platform (`stacks/global/cloudflare/platform`)**: Provisions and exports `account_id`, `zone_ids`, and the shared `state_kv_namespace_id` (`0trust-dev-state-kv`), enforcing zone security baseline `ssl = "strict"`, `min_tls_version = "1.2"`, `always_use_https = "on"`.
- **Shared Cloudflare Zero Trust (`stacks/global/cloudflare/access`)**: Manages the account-wide `cloudflare_zero_trust_organization` (`c2pig.cloudflareaccess.com`) in GCS prefix `platform/cloudflare-access`; application-specific Access apps, policies, tunnels, and IdPs stay in their respective lab/app repositories.
- **Entra External ID Applications (`stacks/global/entra/applications`)**: Provisions the `0trust-okta-federation` OIDC app registration (`4320h` client secret, Auth Code only, `openid profile email`), `0trust Security Pass Email OTP` self-service sign-up user flow (via `microsoft/msgraph`), and the least-privilege `0trust-campus-cleanup` SP (`User.ReadWrite.All`, `4320h` secret) in `0trustlab.ciamlogin.com` (`platform/entra-applications`).
- **Okta Platform (`stacks/global/okta/platform`)**: Provisions `temp-security-pass`, the `Entra Security Pass` OIDC IdP (`request_signature_scope = "NONE"`, JIT `AUTO` + `firstName`/`lastName` profile mapping fallback), IdP Discovery Policy routing, 1FA app sign-on (for `cloudflare-access`, Lab 1 bookmark, and Okta Dashboard) + skip-MFA-enrollment policies for `temp-security-pass`, the `cloudflare-access` OIDC app (`groups` claim), and Lab 1 bookmark tile in `integrator-7711076.okta.com` (`platform/okta`).
- **Campus Access Edge Gate (`stacks/showcase/campus-access`)**: Protects `lab.0trust.dev/workforce-journey*` (Lab 1 only) behind Cloudflare Access (`c2pig.cloudflareaccess.com`) using the Okta OIDC IdP (`type = "oidc"`, `claims = ["name", "groups"]`, `12h` session, allows `temp-security-pass`, denies others to `https://0trust.dev/campus`) in GCS prefix `platform/campus-access`.
- **12-Hour Campus Cleanup Worker (`workers/campus-cleanup`)**: Hourly Cloudflare Worker Cron (`0 * * * *`, `0trust-campus-cleanup`) that scans Okta group `temp-security-pass` (`00g1amr4pg2XEj9MW698`), filters visitors older than `PASS_TTL_HOURS` (`12h`), and deprovisions expired visitors across Cloudflare Access (`revoke_user` + `PATCH /access/seats`), Okta (`deactivate` + `DELETE`), and Entra External ID (`User.ReadWrite.All` `DELETE`, skipping directory admins). CI/CD via `.github/workflows/campus-cleanup-worker.yml`.
- **Shared GCP Foundation (`stacks/envs/prod/gcp/foundation`)**:
  - Provisions or adopts `zerotrust-dev-c2pig` (`prevent_destroy = true`, `auto_create_network = false`, conditional `user_project_override = !var.create_gcp_project`, mutual-exclusion check on `gcp_org_id`/`gcp_folder_id`) with `$10 USD/month` `google_billing_budget` and optional `all_updates_rule` notification channels / Pub/Sub topic.
  - Enables required APIs (`cloudresourcemanager`, `serviceusage`, `run`, `firestore`, `artifactregistry`, `secretmanager`, `storage`, `iam`, `iamcredentials`, `sts`, `billingbudgets`, `aiplatform`).
  - Provisions Firestore Native `(default)` (`prevent_destroy = true`) with background TTL policy on `kv_state.expireAt`, Artifact Registry Docker repo `zerotrust-labs` (keep 3 versions, delete untagged >24h), and Secret Manager shells (including generic `cloudflare-api-token` for Cloudflare One / WAF / Posture labs, `okta-api-token` for Okta platform provisioning, `lab3-github-token` for Lab 3 Cloud Run `GITHUB_TOKEN`, plus optional write-only `secret_data_wo` for `grafana-otlp-auth-header` and ephemeral `random_bytes` + `secret_data_wo` for `lab1-jwt-secret`).
  - **Keyless GitHub Actions WIF OIDC Lockdown**: `github-oidc` restricts tokens to `assertion.repository_owner == 'c2pig' && assertion.ref == 'refs/heads/main'` AND an explicit repository allowlist (`github_lab_repos` + `github_hub_repo` + `github_infra_repo`). Provisions dedicated per-lab deployer SAs (`sa-deploy-<slug>`, max 30 chars) with prefix-scoped GCS state IAM (`objects/labs/<slug>/`) and repo-scoped `roles/artifactregistry.writer`, plus `sa-tf-0trust-dev` (`objects/hub/`) and `sa-tf-managed-infra` (`objects/platform/`).
- **Reusable Modules (`modules/`)**:
  - [`modules/cloud-run-lab`](../modules/cloud-run-lab/main.tf): Zero-idle Cloud Run v2 (`min_instance_count = 0`, `cpu_idle = true`, `timeout = "30s"`, `max_instance_request_concurrency = 40`, `lifecycle { ignore_changes = [template[0].containers[0].image] }`), dedicated runtime SA `sa-lab-<slug>`, per-secret `roles/secretmanager.secretAccessor`, optional pinned `otlp_auth_header_secret_version`, per-service `roles/run.developer` + `roles/iam.serviceAccountUser` for `deployer_service_account_email`, optional `enable_vertex_ai` (`roles/aiplatform.user` + `GCP_PROJECT_ID`/`GCP_REGION`/`VERTEX_MODEL`), and optional `enable_quarantine_target_sa` (zero-permission disposable sandbox SA + resource-scoped `roles/iam.serviceAccountAdmin` + `AGENT_RUNTIME_SA_EMAIL`).
  - [`modules/cloudflare-pages-lab`](../modules/cloudflare-pages-lab/main.tf): Static SPA Pages project with conditional production `STATE_KV` and isolated optional `preview_state_kv_namespace_id` (production KV is never bound to preview).
  - [`modules/entra-external-ciam`](../modules/entra-external-ciam/main.tf): Auth Code + PKCE only (`implicit_grant` disabled), `requested_access_token_version = 2`, 180-day bounded client secret expiry (`4320h`), canonical `https://lab.0trust.dev/api/workforce-journey/entra/callback` default redirect URI.
  - [`modules/aws-gcp-oidc-trust`](../modules/aws-gcp-oidc-trust/main.tf): Cross-cloud GCP SA → AWS IAM Role Web Identity trust with `existing_oidc_provider_arn` precondition guard.
- **CI Validation, Plan/Apply & Security Scanning**: [`.github/workflows/terraform-ci.yml`](../.github/workflows/terraform-ci.yml) runs `terraform fmt -check -recursive`, matrix `terraform init -backend=false && terraform validate` across all 10 active stacks and 4 modules, `tflint`, and `trivy config`. [`.github/workflows/terraform.yml`](../.github/workflows/terraform.yml) adds path-filtered `terraform plan` on PRs/`workflow_dispatch` and `environment: production`-gated `terraform apply` on `main`/`workflow_dispatch` via `sa-tf-managed-infra` WIF OIDC (`GCP_WIF_PROVIDER` + `GCP_TF_SERVICE_ACCOUNT`; note `github-oidc` currently restricts OIDC assertions to `refs/heads/main`).
- **Global Diagrams**: [`0trust.dev/docs/diagrams/platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/platform_capability_zoomin.svg) · [`0trust.dev/docs/diagrams/workforce_journey_platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/workforce_journey_platform_capability_zoomin.svg)
