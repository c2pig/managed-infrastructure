# Secrets and credentials

No secrets belong in this repository.

## Provider authentication (target model)

| Provider | Preferred auth | Notes |
|----------|----------------|-------|
| AWS | OIDC → IAM role | CI and humans via SSO; no static keys |
| GCP | Workload identity / SA impersonation | Short-lived tokens |
| Cloudflare | API token | Least privilege per account/zone |
| Auth0 | Machine-to-machine or CI secret store | Management API scopes minimized |
| Entra (`azuread`) | App registration + federated credentials | Avoid client secrets in repos |

## Local development

- Use a `.env` file (gitignored) or your org’s secret manager CLI.
- Never commit `*.auto.tfvars` with secrets; use `*.auto.tfvars.example` with dummy values only.

## After Auth0 / Entra import

- Client secrets and signing material may need **rotation** once represented in Terraform.
- Prefer referencing secret **names/ARNs** in TF, values in Vault/SSM/Secret Manager.

## Inventory exports

JSON/CSV dumps from consoles often embed IDs tied to live systems. Store them outside Git or in a private, access-controlled location.
