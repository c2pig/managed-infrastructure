# Campus Access — Lab 1 Edge Gate (`stacks/showcase/campus-access`)

Protects **Lab 1 (`lab.0trust.dev/workforce-journey*`)** behind Cloudflare Zero Trust Access (`c2pig.cloudflareaccess.com`) using the **Okta (`integrator-7711076.okta.com`)** OIDC Identity Provider provisioned in [`stacks/global/okta/platform`](../../global/okta/platform).

- **GCS state prefix**: `platform/campus-access` (bucket `0trust-dev-tfstate`)
- **Session duration**: `12h`
- **Authorization**: Allows Okta group `temp-security-pass`; denies all other visitors with redirect to `https://0trust.dev/campus`.
- **Scope**: Protects Lab 1 only (Labs 2–9 remain open until Phase 5).
