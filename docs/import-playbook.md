# Import playbook

High-level steps per platform. Implementation lives in each stack when you start coding.

## Shared workflow

1. **Inventory** — use [inventory-template.csv](inventory-template.csv)
2. **Choose one stack** — smallest vertical slice (e.g. one Cloudflare zone)
3. **Draft HCL** — hand-write, `import` blocks, or provider-specific codegen (then curate)
4. **Import state** — `terraform import` or `import {}` blocks (Terraform ≥ 1.5)
5. **Plan to zero** — fix attributes, order, `depends_on`; use `ignore_changes` only when justified
6. **Freeze console edits** for imported resources

## Cloudflare

- Tool: [cf-terraforming](https://github.com/cloudflare/cf-terraforming)
- Stacks: `stacks/global/cloudflare/*`
- Start with: zones, DNS records, then rules / Access

## AWS

- Tools: Terraformer, Former2, or manual + import
- Stacks: split by account and concern (`networking`, `iam`, `data`, `compute`)
- Start with: VPC/subnets (if applicable), then IAM roles used by workloads

## GCP

- Tools: Terraformer, `gcloud asset` inventory
- Stacks: per project — `foundation`, `gke`, `data`
- Start with: project IAM and VPC; enable APIs before import

## Auth0

- Tool: public OIDC discovery for the platform contract; `auth0` provider and Deploy CLI when importing application objects
- **Platform stack:** `stacks/global/auth0/platform` — tenant domain, issuer, JWKS, default API audience (`hashicorp/http`; no Management API secret)
- **Application Auth0 (gemini-agent-poc):** clients, resource servers, connections, grants — import in that repo, not this one

## Microsoft Entra

- Tool: `azuread` provider; Graph for gaps
- **Platform stack:** `stacks/global/entra/platform` — tenant contract (data sources + outputs); `az login`
- **Application Entra (iam-demo):** app registrations, groups, users, `terraform-iam-lab` — import in iam-demo lab state, not this repo
- Platform future: Conditional Access, org-wide auth when provider coverage matches

## Checklist per stack

- [ ] Stack `README.md` lists resource scope and backend
- [ ] Inventory CSV rows linked to Terraform addresses
- [ ] Import completed and recorded in PR description
- [ ] `terraform plan` clean (or documented acceptable drift)
- [ ] CI read-only plan enabled
