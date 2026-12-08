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

## Onboarding a new workbench (new-lab.0trust.dev)
Add one entry to [`envs/prod/workbenches.json`](envs/prod/workbenches.json) (append at the end): `id`, `repo`, `route_path`, `pages_project` (false until the Cloudflare Pages project exists), and `deployer_sa_slug` only when `sa-deploy-<slug>` would exceed 30 characters. Then plan and apply `envs/prod/gcp/foundation` (WIF allow-list + deployer SA) and `envs/prod/edge-access` (Access destinations + pages.dev gating). No other file in this repo needs editing.
