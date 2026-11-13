# Cloudflare — Zero Trust Access

Access applications, policies, and Entra identity providers are **not** managed in this repository.

They belong to the application layer. For the lab, that is **iam-demo**:

- `infra/terraform/modules/cloudflare-entra-idp`
- `infra/terraform/modules/cloudflare-access-app`
- `infra/terraform/modules/cloudflare-access-payments`
- `infra/terraform/modules/cloudflare-access-pam`

Platform outputs the account ID and zone IDs from [../platform](../platform). The Access team domain is `c2pig.cloudflareaccess.com`.

See [design/cloudflare.md](../../../../design/cloudflare.md).
