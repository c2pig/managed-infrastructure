# Microsoft Entra — Applications (`0trust-okta-federation`)

This stack provisions the Entra External ID (`0trustlab.ciamlogin.com`, tenant `3127abc7-4737-4bf9-add4-601c3f4ab2d8`) OIDC application registration **`0trust-okta-federation`** used by Okta (`stacks/global/okta/platform`) as an external OIDC Identity Provider for the **12-hour Security Pass** visitor flow.

- **GCS state prefix**: `platform/entra-applications` (bucket `0trust-dev-tfstate`)
- **Redirect URI**: `https://integrator-7711076.okta.com/oauth2/v1/authorize/callback`
- **Token & Grant Policy**: Authorization Code only (implicit grant disabled), `requested_access_token_version = 2`, optional `email` & `name` claims, delegated `openid profile email` scopes with tenant-wide admin consent, and a 180-day (`4320h`) client secret.

> **Note**: Lab 1's own CIAM application (`0trust-dev-lab1-ciam`) remains in [`stacks/showcase/entra-external-lab1`](../../showcase/entra-external-lab1).

## Email OTP Self-Service Sign-Up User Flow (IaC via `microsoft/msgraph`)

Because `hashicorp/azuread` lacks `authenticationEventsFlows` and `az` CLI's first-party token lacks `EventListener.ReadWrite.All`, this stack provisions a dedicated least-privilege Graph SP (`0trust-entra-userflow-admin` with `EventListener.ReadWrite.All` + `Application.Read.All`) and uses `microsoft/msgraph` to manage:

- `msgraph_resource.email_otp_signup_flow`: `0trust Security Pass Email OTP` (`EmailOtpSignup-OAUTH` identity provider, `isSignUpAllowed = true`, collecting `email` + `displayName`).
- `msgraph_resource_action.attach_okta_federation`: Attaches `0trust-okta-federation` (`2f2f27d9-570b-4302-b26c-0eb6750a7956`) to the Email OTP user flow.

## 12-Hour Cleanup Service Principal (`0trust-campus-cleanup`)

- `azuread_application.campus_cleanup` + `azuread_service_principal.campus_cleanup`: Least-privilege App Registration with Microsoft Graph **Application** permission `User.ReadWrite.All` (admin-consented via `azuread_app_role_assignment.campus_cleanup`) and a 180-day (`4320h`) client secret.
- Consumed by `workers/campus-cleanup/` (`0trust-campus-cleanup` hourly Cloudflare Worker Cron) to delete expired (`> 12h`) temporary Security Pass users from Entra External ID.
