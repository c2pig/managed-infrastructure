# Microsoft Entra — Applications

**State:** Not configured (scaffold)

**Intended scope**

- App registrations (`azuread_application`)
- Service principals (`azuread_service_principal`)
- App role assignments
- Federated identity credentials (workload → Entra)

**Out of scope initially (often manual or partial TF)**

- Conditional Access (evaluate per-policy)
- PIM, B2B guest settings

**Provider:** `hashicorp/azuread`
