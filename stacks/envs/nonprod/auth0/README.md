# Auth0 — Non-production

This environment does not have its own Auth0 Terraform state.

The current tenant (`<AUTH0_TENANT_DOMAIN>.us.auth0.com`) is published from [stacks/global/auth0/platform](../../../global/auth0/platform). Application clients stay in **gemini-agent-poc**. See [design/auth0.md](../../../../design/auth0.md).
