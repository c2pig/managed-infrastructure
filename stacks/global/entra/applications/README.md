# Microsoft Entra — Applications (`0trust-okta-federation`)

This stack provisions the Entra External ID (`0trustlab.ciamlogin.com`, tenant `3127abc7-4737-4bf9-add4-601c3f4ab2d8`) OIDC application registration **`0trust-okta-federation`** used by Okta (`stacks/global/okta/platform`) as an external OIDC Identity Provider for the **12-hour Security Pass** visitor flow.

- **GCS state prefix**: `platform/entra-applications` (bucket `0trust-dev-tfstate`)
- **Redirect URI**: `https://integrator-7711076.okta.com/oauth2/v1/authorize/callback`
- **Token & Grant Policy**: Authorization Code only (implicit grant disabled), `requested_access_token_version = 2`, optional `email` & `name` claims, delegated `openid profile email` scopes with tenant-wide admin consent, and a 180-day (`4320h`) client secret.

> **Note**: Lab 1's own CIAM application (`0trust-dev-lab1-ciam`) remains in [`stacks/showcase/entra-external-lab1`](../../showcase/entra-external-lab1).

## Portal Step: Associate Email OTP Self-Service Sign-Up User Flow

Self-service sign-up user flows with **Email one-time passcode** in Entra External ID are not fully supported in `hashicorp/azuread`. After `terraform apply`, associate the existing Email OTP user flow with `0trust-okta-federation`:

1. Sign in to the [Microsoft Entra admin center](https://entra.microsoft.com/) and switch to the **Entra External ID** directory (`0trustlab` / `3127abc7-4737-4bf9-add4-601c3f4ab2d8`).
2. Go to **External Identities** → **User flows**.
3. Open the existing **Email OTP self-service sign-up** user flow (or create one with **Email with passcode** enabled under *Identity providers* and *Email* / *Display Name* under *User attributes*).
4. Under **Use** → **Applications**, select **Add application**, choose **`0trust-okta-federation`**, and click **Select**.
5. Verify in **App registrations** → **`0trust-okta-federation`** → **Authentication** that `https://integrator-7711076.okta.com/oauth2/v1/authorize/callback` is listed under *Web* redirect URIs and both implicit grant checkboxes remain unchecked.
