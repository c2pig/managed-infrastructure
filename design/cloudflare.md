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

- One Terraform state per platform stack. Cloudflare platform state lives in `stacks/global/cloudflare/platform` (GCS backend `0trust-dev-tfstate`, prefix `platform/cloudflare`), and Zero Trust organization state lives in `stacks/global/cloudflare/access` (GCS backend `0trust-dev-tfstate`, prefix `platform/cloudflare-access`).
- Application state stays in the application repo. Platform stacks do not create Access apps, app-specific IdPs, or application DNS records.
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
| Cloudflare account membership, zone object, nameservers | **managed-infrastructure** (`cloudflare/platform`) |
| Zone settings in the security baseline (`ssl`, `min_tls_version`, `always_use_https`) | **managed-infrastructure** (`cloudflare/platform`) |
| Zero Trust organization (`c2pig.cloudflareaccess.com`) | **managed-infrastructure** (`cloudflare/access`) |
| DNS records for an application hostname | **Application repo** |
| Zero Trust Access applications, policies, tunnels, identity providers | **Application repo** |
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

Team domain (managed in `stacks/global/cloudflare/access` via `cloudflare_zero_trust_organization`): `c2pig.cloudflareaccess.com`.

## Live inventory (2026-11-12)

| Item | Value |
|------|--------|
| Account | `<CLOUDFLARE_ACCOUNT_ID>` (standard) |
| Zone `c2pig.dev` | `<C2PIG_DEV_ZONE_ID>` — Free, active, NS `coen` / `vita` |
| Zone `0trust.dev` | `<0TRUST_DEV_ZONE_ID>` — Free, active |
| Access org | `c2pig.cloudflareaccess.com`; `strict_service_token_auth` true; no tunnels; no service tokens |

**DNS on `c2pig.dev` (application records — not managed here):**

| Record | Target | Record ID |
|--------|--------|-----------|
| `pam.c2pig.dev` | `cname.vercel-dns.com` (proxied) | `<DNS_RECORD_ID_PAM>` |
| `payments.c2pig.dev` | `cname.vercel-dns.com` (proxied) | `<DNS_RECORD_ID_PAYMENTS>` |
| `payments.iam.c2pig.dev` | `cname.vercel-dns.com` (proxied) | `<DNS_RECORD_ID_PAYMENTS_IAM>` |

`pam` and `payments` match iam-demo `dns_hostnames`. `payments.iam.c2pig.dev` is extra (no Access app).

**Observed zone settings before the platform baseline:** SSL `full`, `min_tls_version` **1.0**, `always_use_https` **off**, HTTP/2 and HTTP/3 on, only Cloudflare managed rulesets (no custom firewall).

**Identity drift (iam-demo follow-up, not this stack):**

| IdP ID | Client ID | Used by live Access apps? | In iam-demo state? |
|--------|-----------|----------------------------|--------------------|
| `<CF_IDP_ID_LIVE>` | `<ENTRA_CLIENT_ID_LIVE>` | Yes | No |
| `<CF_IDP_ID_TF>` | `<ENTRA_CLIENT_ID_TF>` | No | Yes (`module.cloudflare_idp`) |

Lab state tracks the IdP only. Access apps and DNS records exist in Cloudflare and are not in that state. Live payments policy group `<ENTRA_GROUP_ID_LIVE>` does not match the lab output `payments_privileged_group_object_id` (`<ENTRA_GROUP_ID_TF>`). Reconcile in iam-demo before the next app apply.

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
| `ssl` | `strict` | Enforces full TLS certificate validation against HTTPS origins (Cloudflare Pages, Cloud Run, Vercel) |
| `min_tls_version` | `1.2` | Live value was `1.0` |
| `always_use_https` | `on` | Live value was `off` |

The first apply changes edge TLS behavior for **every hostname** on both zones, including iam-demo lab hostnames. Confirm the lab still loads after apply.

## Risks

- Zone setting changes affect the whole apex, including application hostnames.
- A second Terraform root that also manages the same zone settings will fight this stack.
- iam-demo lab state is partial. An app `terraform apply` can still drift Access and DNS independently of this repo.

## Future work

- Point iam-demo `cloudflare_zone_id` at `terraform_remote_state` from `stacks/global/cloudflare/platform`.
- Import Access apps and DNS into **iam-demo** state; delete the unused Entra IdP connector.
- Decide whether `payments.iam.c2pig.dev` and Worker `long-flower-4044` stay.
