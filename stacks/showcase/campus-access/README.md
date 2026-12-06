# Campus Access — Lab 1 Edge Gate (`stacks/showcase/campus-access`)

Protects **Lab 1 (`lab.0trust.dev/workforce-journey*`)** behind Cloudflare Zero Trust Access (`c2pig.cloudflareaccess.com`) using the **Okta (`integrator-7711076.okta.com`)** OIDC Identity Provider provisioned in [`stacks/global/okta/platform`](../../global/okta/platform).

- **GCS state prefix**: `platform/campus-access` (bucket `0trust-dev-tfstate`)
- **Session duration**: `12h`
- **Authorization**: Allows Okta group `temp-security-pass`; denies all other visitors with redirect to `https://0trust.dev/campus`.
- **Scope**: Protects all 9 standalone labs (`lab.0trust.dev/<slug>*`) and all shared/proxied API endpoints (`lab.0trust.dev/api/*`, including `/api/campus/me`, `/api/lease/*`, and `/api/<slug>/*`). All lab SPAs authenticate via Access on `lab.0trust.dev/<slug>*` before calling `/api/*`.
