# managed-infrastructure

### Multi-Cloud Platform Engineering & Zero-Trust Infrastructure as Code
*Foundational Terraform/HCL layout powering **AWS**, **GCP**, **Cloudflare**, **Auth0**, and **Microsoft Entra** across the [0trust.dev](https://0trust.dev) enterprise ecosystem.*

---

[![Terraform](https://img.shields.io/badge/IaC-Terraform%20%2F%20OpenTofu-blue.svg)](#layout)
[![Multi-Cloud](https://img.shields.io/badge/Clouds-AWS%20%7C%20GCP%20%7C%20Cloudflare-orange.svg)](#provider-map)
[![Identity Providers](https://img.shields.io/badge/Identity-Auth0%20%7C%20Entra-purple.svg)](#provider-map)
[![Zero Trust](https://img.shields.io/badge/Security-Zero%20Trust%20Architecture-brightgreen.svg)](#the-ecosystem-contract)

---

## Architectural Purpose

This repository is the **infrastructure control plane** for the specialized security and AI repositories in the [`0trust.dev`](https://github.com/c2pig/0trust.dev) portfolio. 

Rather than deploying a monolithic, tightly-coupled Terraform state that is brittle and slow, this repository enforces **modularized, independent state stacks** that map cleanly to each operational domain.

```mermaid
flowchart TD
    subgraph Global ["Global Platform Baselines (stacks/global)"]
        CF["Cloudflare Platform: DNS & Zero Trust Zone Baseline"]
        Entra["Microsoft Entra: Platform Contract (Read-only)"]
        Auth0["Auth0: Tenant OIDC Contract"]
    end

    subgraph Showcase ["Showcase & PoC Stacks (stacks/showcase)"]
        CC_Stack["cross-cloud-agent-identity:<br/>GCP Service Accounts, AWS Lambda, OIDC Trust"]
        IAM_Stack["iam-zero-trust:<br/>SCIM Directory Targets, JIT Roles"]
        Gov_Stack["agent-governance:<br/>MCP Reverse Proxy, OTEL Sinks"]
    end

    subgraph Envs ["Environment Stacks (stacks/envs)"]
        Nonprod["nonprod (aws / gcp)"]
        Prod["prod (aws / gcp)"]
    end

    subgraph Apps ["Downstream Application Repositories"]
        App1["cross-cloud-agent-identity (.env)"]
        App2["iam-demo (config.json)"]
        App3["agent-governance (endpoints.env)"]
    end

    CC_Stack -- "./export-env.sh" --> App1
    IAM_Stack -- "./export-env.sh" --> App2
    Gov_Stack -- "./export-env.sh" --> App3

    classDef platform fill:#e8f0fe,stroke:#4285f4,stroke-width:2px;
    classDef showcase fill:#fef7e0,stroke:#f9ab00,stroke-width:2px;
    classDef apps fill:#e6f4ea,stroke:#34a853,stroke-width:2px;

    class CF,Entra,Auth0 platform;
    class CC_Stack,IAM_Stack,Gov_Stack showcase;
    class App1,App2,App3 apps;
```

---

## Directory Layout

```text
managed-infrastructure/
├── design/               # Platform architectural specifications (Cloudflare, Entra, Auth0)
├── docs/                 # Operational runbooks, state backend specs, import checklists
├── modules/              # Reusable Terraform modules
│   └── aws-gcp-oidc-trust/  # Cryptographic federation: GCP Service Account -> AWS IAM Role
├── stacks/               # One independent remote state per subdirectory
│   ├── global/           # Cross-environment, low-churn shared baselines
│   │   ├── auth0/platform/       # Auth0 tenant contract (read-only OIDC)
│   │   ├── cloudflare/platform/  # Cloudflare zone security baseline & DNS
│   │   └── entra/platform/       # Microsoft Entra tenant contract
│   ├── showcase/         # 1:1 mapped to portfolio application PoCs
│   │   └── cross-cloud-agent-identity/  # AWS/GCP OIDC trust + export-env.sh
│   └── envs/             # Standard tiered enterprise environments
│       ├── nonprod/      # Development & staging resources (AWS / GCP)
│       └── prod/         # Production workloads
└── scripts/              # Automation and inventory generation helpers
```

---

## The Ecosystem Contract (`export-env.sh`)

Every stack in `stacks/showcase/` decouples infrastructure provisioning from application runtime logic:

1. **Infrastructure Provisioning:**
   ```bash
   cd stacks/showcase/cross-cloud-agent-identity
   terraform init
   terraform apply
   ```

2. **Automated Application Contract Generation:**
   ```bash
   # Generates cross-cloud-agent-identity/poc/.env directly from Terraform outputs
   ./export-env.sh
   ```

3. **Application Verification:**
   The downstream application repo can now run its test suite against live cloud infrastructure without any manual credential copy-pasting.

---

## Stack Operating Rules

| Rule | Implementation & Rationale |
| :--- | :--- |
| **Independent State Boundaries** | Every subdirectory under `stacks/` maintains its own isolated Terraform state file to minimize blast radius and allow parallel applies. |
| **Selective Provider Loading** | Stacks load only the providers they strictly require. AWS-only stacks do not initialize Google or Cloudflare providers. |
| **Zero Secrets in Git** | No credentials, private keys, or tokens are committed. All authentication relies on Workload Identity Federation or environment variables. |
| **Short-Lived Delegation** | Cross-cloud roles created via `modules/aws-gcp-oidc-trust` enforce a maximum 1-hour session duration with strict audience/subject claim checks. |

---

## Provider Map

| Platform | Terraform Provider | Primary Placement |
| :--- | :--- | :--- |
| **AWS** | `hashicorp/aws` (~> 5.0) | `stacks/showcase/*`, `stacks/envs/<env>/aws/*` |
| **GCP** | `hashicorp/google` (~> 5.0) | `stacks/showcase/*`, `stacks/envs/<env>/gcp/*` |
| **Cloudflare** | `cloudflare/cloudflare` | `stacks/global/cloudflare/platform` |
| **Auth0** | `hashicorp/http` / `auth0/auth0` | `stacks/global/auth0/platform` (contract) |
| **Microsoft Entra** | `hashicorp/azuread` | `stacks/global/entra/platform` (contract) |

---

## Related Documentation

- [Cloudflare Design Specification](design/cloudflare.md)
- [Microsoft Entra Design Specification](design/entra.md)
- [Auth0 Tenant Contract Design](design/auth0.md)
- [State Backend Strategy](docs/state-backends.md)
- [Secrets & Credential Management](docs/secrets.md)
- [Import Playbook](docs/import-playbook.md)
