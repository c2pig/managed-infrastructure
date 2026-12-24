# Secrets and credentials

No secrets belong in this repository.

## Provider authentication (target model)

| Provider | Preferred auth | Notes |
|----------|----------------|-------|
| AWS | OIDC → IAM role | CI and humans via SSO; no static keys |
| GCP | Workload identity / SA impersonation | Short-lived tokens |
| Cloudflare | API token | Least privilege per account/zone |
| Auth0 | Machine-to-machine or CI secret store | Management API scopes minimized |
| Entra (`azuread`) | App registration + federated credentials | Avoid client secrets in repos |

## Local development

- Use a `.env` file (gitignored) or your org’s secret manager CLI.
- Never commit `*.auto.tfvars` with secrets; use `*.auto.tfvars.example` with dummy values only.

## After Auth0 / Entra import

- Client secrets and signing material may need **rotation** once represented in Terraform.
- Prefer referencing secret **names/ARNs** in TF, values in Vault/SSM/Secret Manager.

## Inventory exports

JSON/CSV dumps from consoles often embed IDs tied to live systems. Store them outside Git or in a private, access-controlled location.

## Secret Manager conventions

- **Naming:** `<owner>-<service>-<purpose>`, lower case with hyphens (for example `sds-tines-hmac-secret`). Shared platform secrets drop the owner prefix (`grafana-otlp-auth-header`).
- **Labels (required):** `owner` (a workbench id, lab slug, `platform` or `telemetry-collector`), `scope` (`shared` or `lab`), `managed-by` (`terraform`, `script` or `manual`). Add `rotate-by=YYYY-MM-DD` for anything with a known expiry (Entra app secrets, Cloudflare Access tokens, API tokens).
- **Ownership:** a lab-exclusive secret belongs in that lab's own Terraform (shell) with its value added out of band by a script; shared secrets stay in `gcp/foundation`. Terraform never holds a value (use write-only versions or scripts).
- **One store per secret:** Secret Manager is the source. A GitHub secret may copy a value only when a workflow cannot read Secret Manager (no keyless path); list the copy in the secret's description.
- **Keyless first:** GitHub Actions to GCP uses WIF; Entra uses federated credentials; static tokens only where the provider has no OIDC (Cloudflare, Okta, Grafana).
- **Never in chat, logs or tfvars committed to git.** Mask values in workflows (`::add-mask::`). If a value is exposed, rotate it and disable the old version the same day.

## Rotation runbook

1. Add the new version (`gcloud secrets versions add <name> --data-file=-`, value piped from the provider, never typed into chat).
2. Confirm consumers read `latest` (Cloud Run restarts pick it up; workflows read at job time).
3. Verify one run or request end to end.
4. Disable the old version (`gcloud secrets versions disable <n> --secret=<name>`); destroy it after a week.
5. Update `rotate-by` on the secret.

## Audit

`scripts/audit-secrets.sh [project]` lists names, owners, scopes and rotation dates (metadata only, never values) and exits non-zero on missing labels, unknown owners or past-due rotations. Run it before and after any lab retirement.
