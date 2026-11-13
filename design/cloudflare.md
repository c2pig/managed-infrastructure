# Cloudflare design

Platform design and live inventory for Cloudflare. **managed-infrastructure** is the platform repository. Application repositories own their own Cloudflare deployment on top of platform zones.

Entra ownership for Access login and lab groups: [design/entra.md](entra.md).

Captured from the live API on **2026-11-12**.

## Purpose

| Repo | Role |
|------|------|
| **managed-infrastructure** (this repo) | Account capacity: zones, zone-level security baseline, published zone IDs |
| **Application repos** | Hostnames, DNS records, Zero Trust Access, identity connectors, origins |

Root layout: [README.md](../README.md). Platform stack: [stacks/global/cloudflare/platform](../stacks/global/cloudflare/platform).

## Design principles

- One Terraform state per platform stack. Cloudflare platform state lives in `stacks/global/cloudflare/platform` (local backend today).
- Application state stays in the application repo. This stack does not create Access apps, IdPs, or DNS records.
- No secrets in Git. The Cloudflare API token is `CLOUDFLARE_API_TOKEN` (or an optional sensitive variable).
- Import existing zones before changing them. Zone resources use `prevent_destroy`.

```mermaid
flowchart TB
  subgraph platform [managed-infrastructure]
    Z[cloudflare_zone per apex]
    S[zone baseline settings]
    OUT[outputs zone_id map account_id]
  end
  subgraph app [iam-demo lab TF]
    IDP[cloudflare-entra-idp]
    ACC[cloudflare-access-app]
    DNS[cloudflare-dns-vercel records]
  end
  platform -->|zone_id contract| app
  IDP --> ACC
  DNS --> Z
  ACC --> DNS
```

## Ownership

| Resource | Owner |
|----------|--------|
| Cloudflare account membership, zone object, nameservers | **managed-infrastructure** |
| Zone settings in the security baseline (`ssl`, `min_tls_version`, `always_use_https`) | **managed-infrastructure** |
| DNS records for an application hostname | **Application repo** |
| Zero Trust Access applications, policies, identity providers | **Application repo** |
| Entra app registration used as the Access login client | **Application repo** |
| Origin (Vercel projects, JWT `AUD`, custom domains) | **Application repo** |
| Workers, tunnels, account WAF custom rules | Out of scope for platform v1 |

Platform Terraform must not declare `cloudflare_dns_record` for application names such as `pam.*` or `payments.*`.

## Application layer reference (iam-demo)

Lab root: `~/repo/iam-demo/infra/terraform/environments/lab`  
Module index: `~/repo/iam-demo/infra/TERRAFORM.md`

| iam-demo module | Path | Cloudflare resources |
|-----------------|------|----------------------|
| `entra-cloudflare-access-login` | `infra/terraform/modules/entra-cloudflare-access-login` | Entra app only (redirect to the Access team domain). Not a Cloudflare resource. |
| `cloudflare-entra-idp` | `infra/terraform/modules/cloudflare-entra-idp` | `cloudflare_zero_trust_access_identity_provider` (Azure AD, `support_groups`) |
| `cloudflare-access-app` | `infra/terraform/modules/cloudflare-access-app` | `cloudflare_zero_trust_access_application` plus inline allow policy (Entra group object IDs) |
| `cloudflare-access-payments` | `infra/terraform/modules/cloudflare-access-payments` | Wrapper around `cloudflare-access-app` for the privileged payments path |
| `cloudflare-access-pam` | `infra/terraform/modules/cloudflare-access-pam` | Wrapper around `cloudflare-access-app` for the PAM hostname |
| `cloudflare-dns-vercel` | `infra/terraform/modules/cloudflare-dns-vercel` | Proxied `cloudflare_dns_record` CNAMEs to `cname.vercel-dns.com` |

The lab root passes `cloudflare_zone_id` and `cloudflare_zone_name` into DNS ([variables.tf](file:///Users/user/repo/iam-demo/infra/terraform/environments/lab/variables.tf), [terraform.tfvars.example](file:///Users/user/repo/iam-demo/infra/terraform/environments/lab/terraform.tfvars.example)). DNS is skipped when those values are empty. **Today** those values stay in iam-demo tfvars. A later change can read this stack’s `zone_ids` output via remote state.

Live Access (owned by iam-demo, not this stack):

| Name | URL | Session |
|------|-----|---------|
| `payments-privileged-api` | `payments.c2pig.dev/api/privileged` | 2h |
| `pam-api` | `pam.c2pig.dev` | 8h |

Team domain (documented constant, not a Terraform resource yet): `c2pig.cloudflareaccess.com`.

## Live inventory (2026-11-12)

| Item | Value |
|------|--------|
| Account | `8c9754c0369355205dc5bbd30dc023f3` (standard) |
| Zone `c2pig.dev` | `25d17474fc353975980861e5feaede6a` — Free, active, NS `coen` / `vita` |
| Zone `0trust.dev` | `887eb432b70c1fe1324f0b03aba1f23c` — Free, active, **no DNS records** |
| Access org | `c2pig.cloudflareaccess.com`; `strict_service_token_auth` true; no tunnels; no service tokens |

**DNS on `c2pig.dev` (application records — not managed here):**

| Record | Target | Record ID |
|--------|--------|-----------|
| `pam.c2pig.dev` | `cname.vercel-dns.com` (proxied) | `99a600f309fe61057acb352016b0e770` |
| `payments.c2pig.dev` | `cname.vercel-dns.com` (proxied) | `950e42b61a7d37b4f88ae5118bedc311` |
| `payments.iam.c2pig.dev` | `cname.vercel-dns.com` (proxied) | `cf4531212414a223a40bdeaed72c6fd5` |

`pam` and `payments` match iam-demo `dns_hostnames`. `payments.iam.c2pig.dev` is extra (no Access app).

**Observed zone settings before the platform baseline:** SSL `full`, `min_tls_version` **1.0**, `always_use_https` **off**, HTTP/2 and HTTP/3 on, only Cloudflare managed rulesets (no custom firewall).

**Identity drift (iam-demo follow-up, not this stack):**

| IdP ID | Client ID | Used by live Access apps? | In iam-demo state? |
|--------|-----------|----------------------------|--------------------|
| `9e7019cb-a292-4b13-afcd-0483ce6a3484` | `e6f55169-b828-4f99-a10d-2586e269e327` | Yes | No |
| `991e3fc6-0367-4d80-bf6b-0c5b6f0f8edf` | `51d6022a-cc59-4299-94c3-398efda2399c` | No | Yes (`module.cloudflare_idp`) |

Lab state tracks the IdP only. Access apps and DNS records exist in Cloudflare and are not in that state. Live payments policy group `ea40a943-048a-4e4d-bc14-88a6fb4f9fa4` does not match the lab output `payments_privileged_group_object_id` (`f653f9db-...`). Reconcile in iam-demo before the next app apply.

Orphan Worker `long-flower-4044` has no routes. Leave it out of platform Terraform.

## Consumer contract

After `terraform apply` in `stacks/global/cloudflare/platform`:

| Output | Use |
|--------|-----|
| `account_id` | Access and IdP resources in the app repo |
| `zone_ids["c2pig.dev"]` | iam-demo `cloudflare_zone_id` |
| `zone_ids["0trust.dev"]` | Reserved; no app records yet |
| `access_team_domain` | JWT issuer host (`c2pig.cloudflareaccess.com`) — constant output, not created by Terraform |

## Security baseline (enforced by platform Terraform)

| Setting | Target | Why |
|---------|--------|-----|
| `ssl` | `full` | Matches current mode; origin is HTTPS (Vercel) |
| `min_tls_version` | `1.2` | Live value was `1.0` |
| `always_use_https` | `on` | Live value was `off` |

The first apply changes edge TLS behavior for **every hostname** on both zones, including iam-demo lab hostnames. Confirm the lab still loads after apply.

## Risks

- Zone setting changes affect the whole apex, including application hostnames.
- A second Terraform root that also manages the same zone settings will fight this stack.
- iam-demo lab state is partial. An app `terraform apply` can still drift Access and DNS independently of this repo.

## Future work

- Move platform state to a remote backend (see [docs/state-backends.md](../docs/state-backends.md)).
- Point iam-demo `cloudflare_zone_id` at `terraform_remote_state` from this stack.
- Import Access apps and DNS into **iam-demo** state; delete the unused Entra IdP connector.
- Decide whether `payments.iam.c2pig.dev` and Worker `long-flower-4044` stay.
- Codify Zero Trust organization settings only if more than one app needs a shared policy.
