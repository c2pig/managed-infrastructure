# Microsoft Entra — Applications

App registrations, service principals, app role assignments, and federated credentials for the **iam-demo** lab are **not** managed in this repository.

They belong to the application layer. For the lab, that is **iam-demo**:

- `infra/terraform/environments/lab-bootstrap` — `terraform-iam-lab`
- `infra/terraform/modules/entra-terraform-runner`
- `infra/terraform/modules/entra-support-app`
- `infra/terraform/modules/entra-pam-api`
- `infra/terraform/modules/entra-cloudflare-access-login`

Platform publishes `tenant_id` from [../platform](../platform). See [design/entra.md](../../../../design/entra.md).
