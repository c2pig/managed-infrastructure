# State backends

Scaffold placeholder — decide where remote state lives before any `terraform init` in CI.

## Options

| Backend | Fits if… |
|---------|----------|
| **S3 + DynamoDB** (AWS) | Primary cloud is AWS; teams already on IAM/OIDC |
| **GCS** (GCP) | Primary cloud is GCP |
| **Terraform Cloud / HCP Terraform** | Multi-cloud, built-in RBAC and run history |

## Recommendation process

1. Pick **one** org-wide backend for all stacks (simplest operations).
2. One **state file per stack directory** under `stacks/`.
3. Enable encryption at rest and versioning on the state bucket.
4. CI uses **OIDC** to assume a deploy role; no long-lived access keys in GitHub/GitLab.

## Per-stack backend key (to fill in)

| Stack path | Backend key / workspace name | Owner |
|------------|------------------------------|-------|
| `stacks/global/cloudflare/platform` | local `terraform.tfstate` | Zones `c2pig.dev`, `0trust.dev` and baseline settings |
| `stacks/global/cloudflare/dns` | n/a | Application DNS (iam-demo), not a platform state |
| `stacks/global/cloudflare/access` | n/a | Application Access (iam-demo), not a platform state |
| `stacks/global/entra/platform` | local `terraform.tfstate` | Tenant contract outputs (data-only) |
| `stacks/global/entra/applications` | n/a | Application Entra apps (iam-demo), not platform state |
| `stacks/global/entra/groups` | n/a | Application Entra groups (iam-demo), not platform state |
| `stacks/global/auth0/platform` | local `terraform.tfstate` | Tenant contract outputs (OIDC discovery, data-only) |
| `stacks/global/auth0/applications` | n/a | Application Auth0 clients (gemini-agent-poc), not platform state |
| `stacks/envs/prod/aws/networking` | _TBD_ | |
| `stacks/envs/prod/gcp/foundation` | _TBD_ | |
| `stacks/envs/prod/auth0/tenant` | n/a | Application Auth0; contract is `stacks/global/auth0/platform` |

Add rows as you add stacks.

## Bootstrap order (when implementing)

1. Create state bucket + lock table (or TFC org).
2. Bootstrap stack with local backend once if needed, then migrate (`terraform init -migrate-state`).
3. Document backend config in each stack `README.md` — not in this file alone.
