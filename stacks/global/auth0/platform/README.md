# Auth0 platform

Tenant contract for Auth0. Design: [design/auth0.md](../../../../design/auth0.md).

## Owns

- Public OIDC discovery for the configured tenant (`hashicorp/http`)
- Published outputs: `auth0_domain`, `default_api_audience`, `issuer`, `jwks_uri`, `authorization_endpoint`, `token_endpoint`

## Does not own

Clients, resource servers, connections, grants, users, or actions. Those stay in the application repo **gemini-agent-poc** (`cross-cloud-agent-identity`). See [../applications](../applications).

## Auth

No Management API token. Copy the example values (no secrets):

```bash
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars` is gitignored.

## Commands

```bash
terraform init
terraform validate
terraform plan    # fetches OIDC discovery; expect output-only changes
terraform apply   # stores contract outputs in local state
```

State is local (`terraform.tfstate`, gitignored).

## Outputs for gemini-agent-poc

| Output | Use |
|--------|-----|
| `auth0_domain` | `AUTH0_DOMAIN`, `VITE_AUTH0_DOMAIN`, Terraform `auth0_domain` |
| `default_api_audience` | `AUTH0_AUDIENCE`, frontdoor JWT audience |
| `issuer` / `jwks_uri` | Token validation |

Until remote state is wired, copy values from `terraform output` or keep using the application repo’s env files.
