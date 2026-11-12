# Conventions

## Naming

- **Stacks**: lowercase, hyphenated — `stacks/envs/prod/aws/networking`
- **Modules**: lowercase, hyphenated — `modules/s3-bucket-baseline`
- **Terraform resources**: follow provider docs; prefer descriptive names over account IDs in resource labels

## Stack contents (when implemented)

Each stack directory should eventually contain only what that state needs:

```text
stacks/envs/prod/aws/networking/
├── README.md           # What this state owns, backend key, how to plan
├── versions.tf         # terraform + required_providers
├── backend.tf          # remote backend
├── providers.tf        # provider configuration
├── main.tf             # resources (or split by domain)
├── variables.tf
├── outputs.tf
└── imports/            # optional: import blocks, ID lists (no secrets)
```

Until import work starts, stacks may contain only `README.md` and `.gitkeep`.

## State keys (example pattern)

Use a consistent remote key per stack, e.g.:

- `envs/prod/aws/networking/terraform.tfstate`
- `global/cloudflare/dns/terraform.tfstate`
- `global/entra/applications/terraform.tfstate`

Document the actual bucket/prefix in [state-backends.md](state-backends.md) once chosen.

## Dependencies between stacks

- Prefer **data sources** and **well-defined outputs** over `terraform_remote_state` unless coupling is intentional.
- Document cross-stack dependencies in each stack’s `README.md`.

## Generated code

Tools (cf-terraforming, terraformer, Former2) output draft HCL. Policy:

1. Land generated files under `imports/raw/` (gitignored) or a short-lived branch.
2. Curate into `main.tf` or modules; do not treat generated output as the long-term source of truth.

## Tags and metadata

When coding AWS/GCP resources, agree on a minimal tag set (e.g. `environment`, `managed-by=terraform`, `service`) and record it here before bulk import.
