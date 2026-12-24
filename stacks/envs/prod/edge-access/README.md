# Edge Access Gate (`stacks/envs/prod/edge-access`)

Protects the workbenches (`lab.0trust.dev/<slug>*`) and `/api/*` behind Cloudflare Zero Trust Access (`c2pig.cloudflareaccess.com`) using the **Okta (`integrator-7711076.okta.com`)** OIDC Identity Provider provisioned in [`stacks/global/okta/platform`](../../../global/okta/platform), plus Router-Only Service Token protection on raw `*.pages.dev` origins.

- **GCS state prefix**: `platform/edge-access` (bucket `0trust-dev-tfstate`, migrated from `platform/campus-access`)
- **Session duration**: `12h`
- **Routing**: [`workbenches.json`](../workbenches.json) lists the workbenches. Their paths and `/api/*` are gated by the Okta group `temp-security-pass`, and their raw `*.pages.dev` origins require the router's Cloudflare Access service token.
