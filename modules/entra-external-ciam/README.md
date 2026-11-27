# Module: `entra-external-ciam`

Provisions the Microsoft Entra External ID (CIAM) App Registration, Service Principal, bounded-lifetime client secret, Microsoft Graph app role assignments, and 15-minute JIT privileged security group for **Lab 1 (`Workforce Identity Lifecycle`)**.

## Security Controls

- **Authorization Code + PKCE Only**: Both `id_token_issuance_enabled` and `access_token_issuance_enabled` under `implicit_grant` are explicitly `false`, with `requested_access_token_version = 2`.
- **Bounded Client Secret Lifetime**: `client_secret_end_date_relative` defaults to `"4320h"` (180 days) to enforce periodic rotation.
- **Least-Privilege Scoping for Microsoft Graph Permissions**:
  - `User.ReadWrite.All` and `GroupMember.ReadWrite.All` are granted **only** because this module targets a dedicated, isolated Entra External ID (CIAM) demo tenant with no corporate workforce identities.
  - Never deploy this module with tenant-wide Graph application roles into a production workforce Entra ID tenant; in production, scope directory permissions using **Restricted Management Administrative Units (RMAUs)** and **Entra PIM for Groups**.
