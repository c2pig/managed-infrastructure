# Auth0 design

Platform design and live inventory for Auth0. **managed-infrastructure** is the platform repository. Application repositories own clients, APIs, connections, and users on top of the tenant.

Captured from the Auth0 CLI and public OIDC discovery on **2026-11-13**.

## Purpose

| Repo | Role |
|------|------|
| **managed-infrastructure** (this repo) | Tenant contract: published domain, issuer, JWKS, and the default API audience |
| **Application repos** | Clients, resource servers, connections, grants, users, actions |

Root layout: [README.md](../README.md). Platform stack: [stacks/global/auth0/platform](../stacks/global/auth0/platform).

Parallel pattern: [design/entra.md](entra.md) (tenant contract vs iam-demo apps) and [design/cloudflare.md](cloudflare.md) (zones vs application DNS).

## Design principles

- One Terraform state per platform stack. Auth0 platform state lives in `stacks/global/auth0/platform` (local backend today).
- Application Auth0 state stays in the application repo. This stack does **not** create clients, APIs, connections, or users.
- No secrets in Git. Platform v1 uses the public OIDC discovery document (`hashicorp/http`). The Auth0 Management API is not required.
- Do not import the same Auth0 client or API into two states.

```mermaid
flowchart TB
  subgraph platform [managed-infrastructure]
    OIDC["http: OIDC discovery"]
    VARS["vars domain and audience"]
    OUT[outputs issuer jwks audience]
  end
  subgraph app [gemini-agent-poc]
    SPA[Auth0 SPA client]
    API[resource_server API]
    OBO[OBO clients]
    GCP[infra passes AUTH0_DOMAIN AUDIENCE]
  end
  platform -->|remote_state or copy outputs| app
```

## Ownership

| Resource | Owner |
|----------|--------|
| Tenant domain and public OIDC endpoints | Auth0 (read via HTTP in the platform stack) |
| Published `auth0_domain`, `issuer`, `jwks_uri`, `default_api_audience` | **managed-infrastructure** |
| SPA **Gemini Agent POC** | **gemini-agent-poc** (application) |
| API **Gemini Agent POC API** (`https://gemini-agent-poc/api`) | **gemini-agent-poc** |
| Frontdoor OBO client, ROPG spike client | **gemini-agent-poc** |
| Connections (Google, Username-Password-Authentication) | **gemini-agent-poc** |
| Users | **gemini-agent-poc** or dashboard; not this stack |
| **Gemini Agent POC Terraform** M2M | Application bootstrap (secret never in Git) |
| Default App | Not managed; review or retire in the dashboard |

Platform Terraform must not declare `auth0_client` or `auth0_resource_server`.

## Application layer reference (gemini-agent-poc)

Repo: `cross-cloud-agent-identity/gemini-agent-poc`.

Today the GCP stack only receives `auth0_domain` and `auth0_audience` as variables (`infra/variables.tf`, `infra/cloud_run.tf`). Auth0 objects were created in the dashboard. A later change can read this stack’s outputs via `terraform_remote_state`.

Frontdoor validates JWTs with issuer `https://${AUTH0_DOMAIN}/` and audience `AUTH0_AUDIENCE` (`packages/frontdoor/src/auth0.js`).

**iam-demo** does not use this tenant.

## Live inventory (2026-11-13)

| Item | Value |
|------|--------|
| Tenant domain | `dev-w1l51ci6zjjdb3de.us.auth0.com` |
| Default API audience | `https://gemini-agent-poc/api` |
| API name | Gemini Agent POC API (RS256, scope `preference:write`, 60s access token) |
| SPA | Gemini Agent POC — client ID `PQR8JYTZrZJIIhi7HVdziEk4ipvTxIw1` |
| SPA URLs | `http://localhost:5173`, `https://gemini-poc-frontend-3jr65s33wq-uc.a.run.app` |
| Connections | `google-oauth2`, `Username-Password-Authentication` |
| Actions / rules / roles | None |
| Users | 3 (2 Google, 1 database spike user) |

Other clients present and **not** in this stack: Default App, Gemini Agent POC Frontdoor OBO, Gemini Agent POC OBO Spike ROPG (password grant), Gemini Agent POC Terraform (M2M).

## Consumer contract

After `terraform apply` in `stacks/global/auth0/platform` (no Auth0 mutations):

| Output | Use |
|--------|-----|
| `auth0_domain` | gemini-agent-poc `AUTH0_DOMAIN`, `VITE_AUTH0_DOMAIN`, Terraform `auth0_domain` |
| `default_api_audience` | `AUTH0_AUDIENCE`, frontdoor JWT `aud` |
| `issuer` | Expected `iss` claim |
| `jwks_uri` | JWT signature verification |
| `authorization_endpoint` / `token_endpoint` | Login and token flows |

## Risks

- The ROPG spike client allows the password grant. Leave it out of platform Terraform; disable or delete it in the application repo when the spike is finished.
- A second Terraform root that also manages the same clients will drift against dashboard objects.
- Platform v1 does not read tenant flags (Universal Login, attack protection). Those need the Auth0 provider and a Management API client.

## Future work

- Move platform state to a remote backend ([docs/state-backends.md](../docs/state-backends.md)).
- Point gemini-agent-poc `auth0_domain` and `auth0_audience` at `terraform_remote_state` from this stack.
- Import the SPA, API, and OBO client into **gemini-agent-poc** state.
- Optional `data "auth0_tenant"` when a least-privilege M2M is available for this repo.
