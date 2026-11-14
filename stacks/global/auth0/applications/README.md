# Auth0 — Applications

Clients, APIs, connections, grants, and users are **not** managed in this repository.

They belong to the application layer. For the current tenant, that is **gemini-agent-poc** (`cross-cloud-agent-identity`):

- SPA **Gemini Agent POC**
- API **Gemini Agent POC API** (`https://gemini-agent-poc/api`)
- Frontdoor OBO and related clients
- Google and database connections

GCP infra in that repo only consumes `auth0_domain` and `auth0_audience` today. Platform publishes those from [../platform](../platform). See [design/auth0.md](../../../../design/auth0.md).
