# Non-production (`nonprod`)

Same layout as `prod/`. Add stacks only for accounts/projects/tenants that actually exist.

Duplicate **Cloudflare** here if nonprod uses separate zones; otherwise reference global stacks. Auth0 for the current tenant is [stacks/global/auth0/platform](../global/auth0/platform).
