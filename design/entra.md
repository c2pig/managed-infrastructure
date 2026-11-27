# Microsoft Entra design

Platform design and live inventory for Microsoft Entra ID. **managed-infrastructure** is the platform repository. Application repositories own lab and product-specific Entra objects on top of the tenant.

Captured from `az` / Microsoft Graph on **2026-11-12**.

## Purpose

| Repo | Role |
|------|------|
| **managed-infrastructure** (this repo) | Tenant contract: published `tenant_id`, default domain, verified domains; future org-wide baseline (Conditional Access, platform automation SP) |
| **Application repos** | App registrations, lab groups, users, app role assignments, SCIM, Cloudflare Access login client |

Root layout: [README.md](../README.md). Platform stack: [stacks/global/entra/platform](../stacks/global/entra/platform).

Parallel pattern: [design/cloudflare.md](cloudflare.md) (platform zones vs iam-demo DNS and Access).

## Design principles

- One Terraform state per platform stack. Entra platform state lives in `stacks/global/entra/platform` (local backend today).
- Application Entra state stays in the application repo. This stack does **not** create lab groups, lab users, or iam-demo app registrations.
- No secrets in Git. Platform plans use **Azure CLI** auth (`az login`); application Terraform uses **`terraform-iam-lab`** (`ARM_*`) from iam-demo bootstrap.
- Do not import the same Entra object into two states (duplicate groups/apps in the tenant are a sign of split ownership drift).

```mermaid
flowchart TB
  subgraph platform [managed-infrastructure]
    TEN[data sources tenant and domains]
    OUT[outputs tenant_id default_domain]
  end
  subgraph app [iam-demo lab TF]
    BOOT[lab-bootstrap terraform-iam-lab]
    ENT[entra-support-app groups apps]
    LOGIN[entra-cloudflare-access-login]
    PAM[entra-pam-api]
    USERS[entra-lab-users]
    CF[cloudflare-entra-idp and access]
  end
  platform -->|tenant_id contract| app
  BOOT --> ENT
  ENT --> USERS
  LOGIN --> CF
  ENT --> CF
  OUT --> CF
```

## Ownership

| Resource | Owner |
|----------|--------|
| Tenant object, default `*.onmicrosoft.com` domain | Microsoft (read-only via data sources in platform stack) |
| Platform-published `tenant_id` / default domain outputs | **managed-infrastructure** |
| `terraform-iam-lab` (Graph automation for lab Terraform) | **iam-demo** (`lab-bootstrap`) |
| Lab security groups (`grp-engineers`, `grp-payments-*`, …) | **iam-demo** |
| Lab users (Sarah, Alex, Pat) | **iam-demo** |
| Customer Support Portal, iam-pam-api, Cloudflare Access login apps | **iam-demo** |
| Enterprise app assignments, SCIM provisioning toggle | **iam-demo** Terraform + portal steps in iam-demo docs |
| Conditional Access, PIM, tenant-wide auth methods | **Platform (future)** when provider coverage and policy warrant a shared stack |
| Cloudflare Access IdP connector and policies | **iam-demo** (consumes Entra group object IDs) |

Platform Terraform must not declare `azuread_group` or `azuread_application` for iam-demo lab names.

## Application layer reference (iam-demo)

Lab roots and modules: see iam-demo `infra/TERRAFORM.md` and `docs/OPERATE.md`.

| iam-demo module | Entra resources |
|-----------------|-----------------|
| `entra-terraform-runner` | App **`terraform-iam-lab`**, service principal, Graph permissions, client secret |
| `entra-support-app` | Customer Support Portal, lab groups, app role assignment to support engineers |
| `entra-lab-users` | Sarah, Alex, Pat, group memberships |
| `entra-pam-api` | **iam-pam-api** registration |
| `entra-cloudflare-access-login` | Cloudflare Access OIDC client (redirect to team domain) |

The lab root passes `azure_tenant_id` (today from `terraform.tfvars` or bootstrap output). **Target:** read `tenant_id` from this platform stack via `terraform_remote_state`.

Cloudflare consumer wiring is documented in [design/cloudflare.md](cloudflare.md): group object IDs from iam-demo Entra modules feed `cloudflare-access-app` policies.

## Live inventory (2026-11-12)

| Item | Value |
|------|--------|
| Tenant display name | Default Directory |
| Tenant ID | `<ENTRA_TENANT_GUID>` |
| Default domain | `<ENTRA_TENANT_SUBDOMAIN>.onmicrosoft.com` |
| Country | MY |
| Directory quota used | 115 / 50,000 |
| Verified custom domains | None (initial domain only) |
| Conditional Access policies | 0 |
| Users (lab) | 4 (3 members + 1 external admin) |

**Lab users (application — not managed here):**

| Display name | UPN |
|--------------|-----|
| Lab Admin (External) | `<ADMIN_UPN>#EXT#@<ENTRA_TENANT_SUBDOMAIN>.onmicrosoft.com` |
| Alex Engineer | `alex.engineer@<ENTRA_TENANT_SUBDOMAIN>.onmicrosoft.com` |
| Sarah Chen | `sarah.chen@<ENTRA_TENANT_SUBDOMAIN>.onmicrosoft.com` |
| Pat Approver | `pat.approver@<ENTRA_TENANT_SUBDOMAIN>.onmicrosoft.com` |

**Lab groups (application — duplicate sets observed; reconcile in iam-demo):**

| Name | Notes |
|------|--------|
| `grp-engineers` | Alex (Oct 2026 set); empty duplicate Nov 2026 |
| `grp-support-engineers` | Sarah |
| `grp-payments-approvers` | Pat |
| `grp-payments-privileged` | Used in Cloudflare payments policy |

**Application registrations (application — duplicates exist):**

| Name | Count in tenant | Purpose |
|------|-----------------|--------|
| `terraform-iam-lab` | 1 | iam-demo Terraform runner |
| `Cloudflare Access` / `Cloudflare Access SSO (iam-demo lab)` | 2 generations | SSO to `c2pig.cloudflareaccess.com` |
| `Customer Support Portal` | 3 | SCIM / support lab |
| `iam-pam-api` | 2 | PAM / Option C |

## Consumer contract

After `terraform apply` in `stacks/global/entra/platform` (data-only today; no Entra mutations):

| Output | Use |
|--------|-----|
| `tenant_id` | iam-demo `azure_tenant_id`, `ARM_TENANT_ID` |
| `default_domain` | `lab_tenant_domain` / UPN suffix when empty in iam-demo |
| `initial_domain` | Same as default for single-domain tenants |
| `verified_domains` | Inventory and future custom-domain work |
| `cloudflare_access_team_domain` | Cross-link for Access JWT issuer (constant; not an Entra resource) |

## Security notes

- **`terraform-iam-lab`** holds broad Graph **application** permissions (Application.ReadWrite.All, Directory.ReadWrite.All, …). That identity is appropriate for **lab automation** in iam-demo, not for this read-only platform stack.
- Global Administrator is assigned to the external admin user. Prefer break-glass and PIM before production patterns.
- Reconcile duplicate groups and apps in **iam-demo state** before the next full apply; do not re-import the same display names into `managed-infrastructure`.

## Risks

- Two Terraform roots managing the same Entra object names will recreate duplicates (observed Nov 2026).
- iam-demo partial state vs live Cloudflare/Entra (see [design/cloudflare.md](cloudflare.md) identity drift table) can break Access group checks until outputs match live group object IDs.

## Future work

- Move platform state to a remote backend ([docs/state-backends.md](../docs/state-backends.md)).
- Wire iam-demo `azure_tenant_id` from `terraform_remote_state` of this stack.
- Add platform-only resources when needed: org Conditional Access, shared CI federation for **this** repo (distinct from `terraform-iam-lab`).
- Import and retire duplicate lab objects in iam-demo; align `payments_privileged_group_object_id` with live Access.
