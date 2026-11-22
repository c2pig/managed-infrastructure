# `managed-infrastructure` Local Architecture

> **Global Ecosystem Role:** Provisions multi-cloud Terraform stacks for **All Labs (1–3)** on [`0trust.dev`](https://github.com/c2pig/0trust.dev/blob/main/docs/ECOSYSTEM_MAP.md).

```mermaid
flowchart TB
    TF["Modular Terraform / OpenTofu Stacks"]
    S1["iam-zero-trust (SCIM / JIT / Entra / Okta SP)"]
    S2["cross-cloud-trust (AWS STS OIDC + Bedrock IAM)"]
    S3["agent-runtime (GCP Cloud Run / Vertex / MCP Proxy)"]
    S4["cloudflare (Pages / KV / D1 / DNS)"]
    S5["showcase/entra-external-lab1 (Entra External ID CIAM + Email OTP + JIT Group)"]

    TF --> S1
    TF --> S2
    TF --> S3
    TF --> S4
    TF --> S5
```

- **Workforce Journey CIAM Stack**: [`stacks/showcase/entra-external-lab1/`](../stacks/showcase/entra-external-lab1/README.md) provisions `0trust-dev-lab1-ciam` (`requested_access_token_version = 2`, `ENTRA_EXT_*` + `PRIVILEGED_GROUP_ID`, callbacks `https://lab.0trust.dev/api/workforce-journey/entra/callback` & `https://0trust.dev/api/workforce-journey/entra/callback`) consumed by `0trust.dev` Cloudflare Pages.
- **Global Diagrams**: [`0trust.dev/docs/diagrams/platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/platform_capability_zoomin.svg) · [`0trust.dev/docs/diagrams/workforce_journey_platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/workforce_journey_platform_capability_zoomin.svg)
