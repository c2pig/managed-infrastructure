# Auth0 — Production

Clients, APIs, connections, and users are **not** managed in this repository.

The live tenant is a development tenant. Its contract is [stacks/global/auth0/platform](../../../global/auth0/platform). Application objects belong to **gemini-agent-poc**. See [design/auth0.md](../../../../design/auth0.md).

If a separate production tenant is added later, add a second platform stack or a `tenant_id` input rather than duplicating clients here.
