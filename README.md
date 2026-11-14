# managed-infrastructure

Terraform layout for existing infrastructure across **AWS**, **GCP**, **Cloudflare**, **Auth0**, and **Microsoft Entra**.

Cloudflare zones and the zone security baseline are implemented in `stacks/global/cloudflare/platform`. Application DNS and Zero Trust stay in application repositories. See [design/cloudflare.md](design/cloudflare.md).

Entra tenant contract (read-only) is in `stacks/global/entra/platform`. Lab apps, groups, and users stay in application repositories. See [design/entra.md](design/entra.md).

Auth0 tenant contract (read-only OIDC) is in `stacks/global/auth0/platform`. Clients, APIs, and connections stay in application repositories. See [design/auth0.md](design/auth0.md).

## Layout

```text
├── design/               # Platform design (Cloudflare, Entra, Auth0: design/*.md)
├── docs/                 # Runbooks, inventory templates, import checklists
├── modules/              # Shared Terraform modules (empty until extracted)
├── stacks/               # One state boundary per directory (see below)
│   ├── global/           # Cross-environment, low-churn shared config
│   └── envs/
│       ├── prod/
│       └── nonprod/
└── scripts/              # Optional helpers (inventory, codegen); not required yet
```

## Stack rules

| Rule | Rationale |
|------|-----------|
| **One remote state per stack directory** | Smaller blast radius, parallel applies, easier imports |
| **Stacks own providers they need** | Avoid loading all five providers in a single root module |
| **No secrets in Git** | Use env vars, OIDC in CI, or a secrets manager; see `docs/secrets.md` |
| **Import before refactor** | Match live IDs first; modularize after `plan` is clean |

## Provider map

| Platform | Terraform provider | Typical stack placement |
|----------|-------------------|-------------------------|
| AWS | `hashicorp/aws` | `stacks/envs/<env>/aws/*` |
| GCP | `hashicorp/google`, `google-beta` | `stacks/envs/<env>/gcp/*` |
| Cloudflare | `cloudflare/cloudflare` | `stacks/global/cloudflare/*`, env-specific if needed |
| Auth0 | `hashicorp/http` (contract); `auth0/auth0` in app repos | `stacks/global/auth0/platform` (contract); app clients in gemini-agent-poc |
| Microsoft Entra | `hashicorp/azuread` | `stacks/global/entra/platform` (contract); app Entra in iam-demo |

## Suggested import order

1. Platform contracts: `stacks/global/entra/platform`, `stacks/global/cloudflare/platform`, `stacks/global/auth0/platform`
2. Application Entra and Cloudflare Access/DNS in **iam-demo**; Auth0 clients and APIs in **gemini-agent-poc**
3. AWS / GCP networking
4. Data stores and IAM bindings
5. Compute and app-specific resources

Details: [docs/import-playbook.md](docs/import-playbook.md)

## Getting started (when you add code)

1. Pick one stack (e.g. `stacks/global/cloudflare/platform`).
2. Add `versions.tf`, `backend.tf`, and provider config in that stack only.
3. Inventory → generate or hand-write HCL → `import` → `plan` until clean.
4. Enable CI `terraform fmt`, `validate`, and read-only `plan`.

## Related docs

- [Cloudflare design](design/cloudflare.md)
- [Entra design](design/entra.md)
- [Auth0 design](design/auth0.md)
- [Conventions](docs/conventions.md)
- [State backends](docs/state-backends.md)
- [Secrets](docs/secrets.md)
- [Import playbook](docs/import-playbook.md)
- [Inventory template](docs/inventory-template.csv)
