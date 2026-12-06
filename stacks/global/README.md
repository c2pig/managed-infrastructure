# Global stacks

Cross-environment infrastructure with low coupling to `prod` / `nonprod` lifecycles.

| Stack | Path | Status |
|-------|------|--------|
| Cloudflare zones + baseline | `cloudflare/platform` | Implemented — [design](../../design/cloudflare.md) |
| Cloudflare Zero Trust Access | `cloudflare/access` | Implemented — Zero Trust organization |
| Entra tenant contract | `entra/platform` | Implemented — [design](../../design/entra.md) |
| Entra applications & SPs | `entra/applications` | Implemented — Okta federation, Email OTP flow & cleanup SP |
| Auth0 tenant contract | `auth0/platform` | Implemented — [design](../../design/auth0.md) |
| Okta platform | `okta/platform` | Implemented — `temp-security-pass`, Entra OIDC IdP, 1FA policies & lab bookmarks |
