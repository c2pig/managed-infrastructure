# Okta Platform (`integrator-7711076`)

Provisions the Okta Workforce Identity Cloud org (`integrator-7711076.okta.com`) as the federation broker between **Entra External ID** (`0trust-okta-federation`) and **Cloudflare Zero Trust Access** (`c2pig.cloudflareaccess.com`) for the **12-hour Security Pass** visitor flow.

- **GCS state prefix**: `platform/okta` (bucket `0trust-dev-tfstate`)
- **Free-tier guardrails**: Okta Integrator Free (≤ 10 active users). Uses **JIT provisioning** (`provisioning_action = "AUTO"`) into `temp-security-pass` — **do not enable SCIM**.
- **Authentication**: Reads `OKTA_API_TOKEN` from environment (stored out-of-band in GCP Secret Manager `okta-api-token`):
  ```bash
  export OKTA_API_TOKEN="$(gcloud secrets versions access latest --secret=okta-api-token --project=zerotrust-dev-c2pig)"
  ```

## Resources

- `okta_group.temp_security_pass`: `temp-security-pass` group for JIT-provisioned visitors.
- `okta_idp_oidc.entra_security_pass`: External OIDC IdP connected to `0trustlab.ciamlogin.com` (`3127abc7-4737-4bf9-add4-601c3f4ab2d8`), auto-assigning JIT users to `temp-security-pass` (`username_template = "idpuser.email"`, `account_link_action = "AUTO"`).
- `okta_profile_mapping.entra_to_okta`: Maps `firstName` (falling back to `displayName` / `"Visitor"`) and `lastName` (`"SecurityPass"`) so JIT succeeds when Entra only collects `email` + `displayName`.
- `okta_policy_rule_idp_discovery.entra_security_pass`: Default IdP Discovery Policy rule routing visitors to Entra External ID so Okta does not prompt for a local password.
- `okta_app_oauth.cloudflare_access`: Web OIDC app (`authorization_code`) for Cloudflare Access with `groups` claim filtered to `temp-security-pass`.
- `okta_app_bookmark.workforce_journey`: Bookmark tile pointing to `https://lab.0trust.dev/workforce-journey`.
