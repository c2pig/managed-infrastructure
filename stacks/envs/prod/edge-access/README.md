# Edge Access Gate (`stacks/envs/prod/edge-access`)

Protects all `0trust.dev` labs (`lab.0trust.dev/<slug>*`) and `/api/*` behind Cloudflare Zero Trust Access (`c2pig.cloudflareaccess.com`) using the **Okta (`integrator-7711076.okta.com`)** OIDC Identity Provider provisioned in [`stacks/global/okta/platform`](../../../global/okta/platform), plus Router-Only Service Token protection on raw `*.pages.dev` origins.

- **GCS state prefix**: `platform/edge-access` (bucket `0trust-dev-tfstate`, migrated from `platform/campus-access`)
- **Session duration**: `12h`
- **Public vs Private Lab Routing**: `labs.auto.tfvars.json` is generated from `@c2pig/lab-contracts` (`scripts/generate-labs-tfvars.mjs`):
  - `public_labs` -> gated by Okta group `temp-security-pass` (`lab.0trust.dev/<slug>*` + `lab.0trust.dev/api/*`).
  - `private_labs` -> gated by internal operator allowlist (`internal_allowlist_emails` / `internal_allowlist_domains`, failing closed to `deny_others` when empty).
  - All labs' raw `0trust-lab-*.pages.dev` origins require `0trust-lab-router`'s Cloudflare Access Service Token.
