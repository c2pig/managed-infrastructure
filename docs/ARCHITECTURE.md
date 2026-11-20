# `managed-infrastructure` Local Architecture

> **Global Ecosystem Role:** Provisions multi-cloud Terraform stacks for **All Labs (1–3)** on [`0trust.dev`](https://github.com/c2pig/0trust.dev/blob/main/docs/ECOSYSTEM_MAP.md).

```mermaid
flowchart TB
    TF["Modular Terraform / OpenTofu Stacks"]
    S1["iam-zero-trust (SCIM / JIT / Entra / Okta SP)"]
    S2["cross-cloud-trust (AWS STS OIDC + Bedrock IAM)"]
    S3["agent-runtime (GCP Cloud Run / Vertex / MCP Proxy)"]
    S4["cloudflare (Pages / KV / D1 / DNS)"]

    TF --> S1
    TF --> S2
    TF --> S3
    TF --> S4
```

- **Global Diagrams**: [`0trust.dev/docs/diagrams/platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/platform_capability_zoomin.svg) · [`0trust.dev/docs/diagrams/lab1_platform_capability_zoomin.svg`](https://github.com/c2pig/0trust.dev/blob/main/docs/diagrams/lab1_platform_capability_zoomin.svg)
