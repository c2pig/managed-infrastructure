# Stacks

Each subdirectory under `stacks/` is intended to become **one Terraform root module = one state file**.

## Global vs environment

| Path | Purpose |
|------|---------|
| `stacks/global/` | Resources shared across envs (DNS apex, Entra apps, org Cloudflare account) |
| `stacks/envs/<env>/` | Per-environment AWS, GCP, Auth0, etc. |

## Current scaffold

Provider folders exist with `README.md` only — no `.tf` files yet.

## Adding a new stack

1. Copy structure from a sibling stack’s `README.md` template.
2. Register the stack in `docs/state-backends.md`.
3. Add inventory rows in `docs/inventory-template.csv` (or a dedicated CSV per env).
