# Microsoft Entra — Groups

Lab security groups, memberships, and group-based app assignments are **not** managed in this repository.

They belong to the application layer. For the lab, that is **iam-demo**:

- `infra/terraform/modules/entra-support-app` — `grp-engineers`, `grp-support-engineers`, `grp-payments-approvers`, `grp-payments-privileged`
- `infra/terraform/modules/entra-lab-users` — Sarah, Alex, Pat memberships

Group object IDs are consumed by **cloudflare-access-*** modules in iam-demo for Access policies.

Platform publishes `tenant_id` from [../platform](../platform). See [design/entra.md](../../../../design/entra.md).
