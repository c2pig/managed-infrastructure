@AGENTS.md

## Claude Code Notes
- Follow `c2pig/0trust.dev/AGENTS.md` and `.claude/skills/architecture-diagram-sync/SKILL.md` for scoped architecture diagram sync.
- **Terraform & Production Safety:** Run `terraform validate` / unit tests locally; leave `terraform apply` and live deploys to GitHub Actions CI (`sa-tf-managed-infra` WIF OIDC). Open PRs with green CI and pause for human review before merging Terraform changes to `main`.
