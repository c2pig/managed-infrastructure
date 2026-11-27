# Agent & Contributor Instructions (`managed-infrastructure`)

## Two-Way Architecture Diagram Sync

This repository provisions the multi-cloud Terraform stacks and reusable modules powering **All Labs (1–9)** on [`0trust.dev`](https://github.com/c2pig/0trust.dev/blob/main/docs/ECOSYSTEM_MAP.md).

Whenever you modify Terraform stacks, modules, or Cloudflare configs:
1. **Local Sync**: Update [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) in the same Pull Request (enforced by [`.github/workflows/diagram-check.yml`](.github/workflows/diagram-check.yml)).
2. **Global Sync**: If stack outputs, IAM/OIDC trust boundaries, or hosted endpoints change, also update `docs/diagrams/platform_capability_zoomin.svg` and the affected `docs/diagrams/lab*_platform_capability_zoomin.svg` in [`c2pig/0trust.dev`](https://github.com/c2pig/0trust.dev).
