# Global stacks

Cross-environment infrastructure with low coupling to `prod` / `nonprod` lifecycles.

| Stack | Path | Status |
|-------|------|--------|
| Cloudflare zones + baseline | `cloudflare/platform` | Implemented — [design](../../design/cloudflare.md) |
| Cloudflare DNS records | `cloudflare/dns` | Application layer (iam-demo). See design doc |
| Cloudflare Zero Trust Access | `cloudflare/access` | Application layer (iam-demo). See design doc |
| Cloudflare account extras | `cloudflare/account` | Scaffold (Workers, org settings not in v1) |
| Entra applications & SPs | `entra/applications` | Scaffold |
| Entra groups & access | `entra/groups` | Scaffold |
