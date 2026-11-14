# Modules

Shared Terraform modules will live here after patterns emerge from stack imports.

**Policy (scaffold):** Do not add modules until at least one stack has stable, repeated resource shapes worth extracting.

## Candidate modules (names only — not implemented)

| Module | Likely source stack |
|--------|---------------------|
| `aws-vpc-baseline` | `stacks/envs/*/aws/networking` |
| `gcp-project-iam-binding` | `stacks/envs/*/gcp/foundation` |
| `cloudflare-zone-dns` | `stacks/global/cloudflare/dns` |
| `auth0-api-resource-server` | gemini-agent-poc (application), not platform |
| `entra-app-registration` | `stacks/global/entra/applications` |

Add a subdirectory per module when you implement it: `modules/<name>/` with `README.md`, `variables.tf`, `main.tf`, `outputs.tf`, `versions.tf`.
