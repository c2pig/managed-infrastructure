# Microsoft Entra platform

Tenant contract for Microsoft Entra ID. Design: [design/entra.md](../../../../design/entra.md).

## Owns

- Read-only data sources: signed-in tenant (`azuread_client_config`), verified domains (`azuread_domains`)
- Published outputs: `tenant_id`, `default_domain`, `initial_domain`, `verified_domains`

## Does not own

Lab app registrations, security groups, users, `terraform-iam-lab`, SCIM, or Cloudflare Access login clients. Those stay in the application repo **iam-demo**:

- `infra/terraform/environments/lab-bootstrap`
- `infra/terraform/environments/lab`
- `infra/terraform/modules/entra-*`

See also [../applications](../applications) and [../groups](../groups) (application layer stubs).

## Auth

```bash
az login
az account show   # confirm homeTenantId / tenantId
cp terraform.tfvars.example terraform.tfvars   # optional tenant_id pin
```

Requires **Directory.Read.All** (or Global Reader / Global Admin) for domain enumeration via Graph.

## Commands

```bash
terraform init
terraform validate
terraform plan    # expect no changes (data-only)
terraform apply   # refreshes outputs; no Entra mutations
```

State is local (`terraform.tfstate`, gitignored).

## Outputs for iam-demo

| Output | iam-demo use |
|--------|----------------|
| `tenant_id` | `azure_tenant_id`, `ARM_TENANT_ID` |
| `default_domain` | `lab_tenant_domain` when unset |
| `cloudflare_access_team_domain` | JWT issuer host (documented constant) |

Until remote state is wired, copy values from `terraform output` or keep using `terraform.tfvars` in iam-demo.
