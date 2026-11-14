# Global stacks

Cross-environment infrastructure with low coupling to `prod` / `nonprod` lifecycles.

| Stack | Path | Status |
|-------|------|--------|
| Cloudflare zones + baseline | `cloudflare/platform` | Implemented — [design](../../design/cloudflare.md) |
| Cloudflare DNS records | `cloudflare/dns` | Application layer (iam-demo). See design doc |
| Cloudflare Zero Trust Access | `cloudflare/access` | Application layer (iam-demo). See design doc |
| Cloudflare account extras | `cloudflare/account` | Scaffold (Workers, org settings not in v1) |
| Entra tenant contract | `entra/platform` | Implemented — [design](../../design/entra.md) |
| Auth0 tenant contract | `auth0/platform` | Implemented — [design](../../design/auth0.md) |
| Auth0 clients and APIs | `auth0/applications` | Application layer (gemini-agent-poc). See design doc |
| Entra applications & SPs | `entra/applications` | Application layer (iam-demo). See design doc |
| Entra groups & access | `entra/groups` | Application layer (iam-demo). See design doc |
