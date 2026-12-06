# `workforce-ciam` Stack (Entra External ID CIAM — Lab 1)

Provisions the Microsoft Entra External ID App Registration (`0trust-dev-lab1-ciam`), Service Principal, Microsoft Graph App Permissions (`User.ReadWrite.All`, `GroupMember.ReadWrite.All`), and `0trust-lab1-jit-privileged` group for **Workforce Journey** on [`lab.0trust.dev/workforce-journey`](https://lab.0trust.dev/workforce-journey).

- **GCS state prefix**: `platform/workforce-ciam` (bucket `0trust-dev-tfstate`, relocating from `platform/entra-external-lab1`)

## 1-Time Manual Prerequisites (Azure / Entra Admin Center)
1. Create a free **Microsoft Entra External ID** (External) tenant (`50,000 MAUs` free).
2. Under **External Identities → User flows**, create a **Sign up and sign in** flow using **Email with one-time passcode (OTP)** and associate it with `0trust-dev-lab1-ciam` after `terraform apply`.

## Apply
```bash
az login --tenant <EXTERNAL_TENANT_ID> --allow-no-subscriptions
terraform init
terraform apply \
  -var="tenant_id=<EXTERNAL_TENANT_ID>" \
  -var="tenant_subdomain=<EXTERNAL_SUBDOMAIN>"
```

Copy the outputs (`entra_ext_tenant_id`, `entra_ext_client_id`, `entra_ext_authority`, `privileged_group_id`) into `c2pig/0trust.dev` GitHub Actions Secrets and run `Provision 0trust.dev Infrastructure (Terraform)` (`apply`).
