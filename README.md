# managed-infrastructure

### Multi-Cloud Platform Engineering & Zero-Trust Infrastructure as Code
*Foundational Terraform/HCL stacks and reusable modules powering **AWS**, **GCP**, **Cloudflare**, **Auth0**, and **Microsoft Entra** across **All Labs (1–9)** of the [0trust.dev](https://0trust.dev) ecosystem.*

---

[![Terraform](https://img.shields.io/badge/IaC-Terraform%20%2F%20OpenTofu-blue.svg)](#directory-layout)
[![Multi-Cloud](https://img.shields.io/badge/Clouds-AWS%20%7C%20GCP%20%7C%20Cloudflare-orange.svg)](#provider-map)
[![Identity Providers](https://img.shields.io/badge/Identity-Auth0%20%7C%20Entra-purple.svg)](#provider-map)
[![Zero Trust](https://img.shields.io/badge/Security-Zero%20Trust%20Architecture-brightgreen.svg)](#stack-operating-rules)

---

## Architectural Purpose

This repository is the **infrastructure control plane** for the [`0trust.dev`](https://github.com/c2pig/0trust.dev) hub and all 9 standalone `0trust-lab-*` repositories.

Rather than deploying a monolithic, tightly-coupled Terraform state, this repository enforces **modularized, independent GCS remote-state stacks** (`bucket = "0trust-dev-tfstate"`) and **reusable Terraform modules** consumed by downstream labs.

```mermaid
flowchart TD
    subgraph Global ["Global Platform Baselines (stacks/global)"]
        CF["cloudflare/platform:<br/>Zones, SSL Strict & Shared STATE_KV"]
        Entra["entra/platform:<br/>Tenant Contract (Read-only)"]
        Auth0["auth0/platform:<br/>Tenant OIDC Contract (Read-only)"]
    end

    subgraph Prod ["Production Foundation (stacks/envs/prod)"]
        GCP["gcp/foundation:<br/>Project zerotrust-dev-c2pig, GCS tfstate,<br/>Firestore Native + TTL, Artifact Registry,<br/>Secret Shells & Locked-Down GitHub WIF OIDC"]
    end

    subgraph Showcase ["Showcase Stacks (stacks/showcase)"]
        CIAM["entra-external-lab1:<br/>Lab 1 Entra External ID CIAM + JIT Group"]
        CC["cross-cloud-agent-identity:<br/>GCP SA -> AWS STS OIDC + Lambda PoC"]
    end

    subgraph Modules ["Reusable Modules (modules/)"]
        M_CR["cloud-run-lab (Zero-Idle Cloud Run v2)"]
        M_CF["cloudflare-pages-lab (Static SPA + Isolated KV)"]
        M_CIAM["entra-external-ciam (Auth Code + PKCE)"]
        M_OIDC["aws-gcp-oidc-trust (STS Web Identity)"]
    end

    subgraph Labs ["Downstream Repositories (All Labs 1–9 + Hub)"]
        Hub["c2pig/0trust.dev (Hub + Router Worker)"]
        LabRepos["c2pig/0trust-lab-* (9 Lab Repos)"]
    end

    GCP --> LabRepos
    CF --> Hub
    M_CR --> LabRepos
    M_CF --> LabRepos
    M_CIAM --> CIAM
    M_OIDC --> CC
```

---

## Directory Layout

```text
managed-infrastructure/
├── .github/workflows/
│   ├── diagram-check.yml                 # Enforces docs/ARCHITECTURE.md sync on infra PRs
│   └── terraform-ci.yml                  # fmt, matrix validate (6 stacks + 4 modules), tflint, trivy
├── design/                               # Platform architectural specs (Cloudflare, Entra, Auth0)
├── docs/                                 # ARCHITECTURE.md, state-backends.md, secrets.md, import-playbook.md
├── modules/                              # Reusable Terraform modules
│   ├── aws-gcp-oidc-trust/               # Cryptographic federation: GCP Service Account -> AWS IAM Role
│   ├── cloud-run-lab/                    # Zero-idle Cloud Run v2 + least-privilege SA + per-service IAM
│   ├── cloudflare-pages-lab/             # Model 1 Cloudflare Pages SPA + conditional/isolated STATE_KV
│   └── entra-external-ciam/              # Entra External ID CIAM (Auth Code + PKCE, 180d secret, JIT group)
├── stacks/                               # Independent GCS remote-state stacks
│   ├── envs/
│   │   ├── nonprod/                      # App-owned nonprod README stubs (aws, gcp, auth0)
│   │   └── prod/
│   │       ├── auth0/                    # App-owned README stub (contract in stacks/global/auth0/platform)
│   │       ├── aws/                      # App-owned README stub
│   │       └── gcp/foundation/           # Shared GCP project, GCS tfstate, Firestore, AR, Secrets, WIF OIDC
│   ├── global/
│   │   ├── auth0/platform/               # Auth0 tenant contract (read-only OIDC)
│   │   ├── cloudflare/platform/          # Cloudflare zone baseline (ssl=strict) & shared STATE_KV
│   │   └── entra/platform/               # Microsoft Entra tenant contract (read-only)
│   └── showcase/
│       ├── cross-cloud-agent-identity/   # AWS/GCP OIDC trust + Python 3.12 Lambda + export-env.sh
│       └── entra-external-lab1/          # Lab 1 Entra External ID CIAM wrapper (calls modules/entra-external-ciam)
└── scripts/                              # Automation and inventory generation helpers
```

---

## Stack Operating Rules

| Rule | Implementation & Rationale |
| :--- | :--- |
| **Independent GCS State Boundaries** | Every active stack uses its own prefix in `gs://0trust-dev-tfstate` (`platform/*`, `hub/*`, `labs/*`) with per-SA IAM Conditions to minimize blast radius. |
| **Keyless WIF OIDC Only** | Zero long-lived cloud keys in GitHub Actions. OIDC tokens are restricted to `refs/heads/main` and an explicit allowlist of `c2pig` repositories. |
| **Zero Secrets or Live IDs in Git** | No credentials, tokens, personal emails, or live tenant/account IDs are committed. Secret versions are populated out-of-band or via Terraform write-only attributes (`secret_data_wo`). |
| **Zero Idle Cost Invariant** | All Cloud Run services enforce `min_instance_count = 0`, `cpu_idle = true`, and no always-on VPC connectors, Redis, or GCP Load Balancers. |

---

## Provider Map

| Platform | Terraform Provider | Primary Placement |
| :--- | :--- | :--- |
| **AWS** | `hashicorp/aws` (`~> 5.0`) | `modules/aws-gcp-oidc-trust`, `stacks/showcase/cross-cloud-agent-identity` |
| **GCP** | `hashicorp/google` (`>= 6.26.0, < 7.0.0` / `~> 6.0`) | `stacks/envs/prod/gcp/foundation`, `modules/cloud-run-lab`, `stacks/showcase/cross-cloud-agent-identity` |
| **Cloudflare** | `cloudflare/cloudflare` (`~> 5.0`) | `stacks/global/cloudflare/platform`, `modules/cloudflare-pages-lab` |
| **Auth0** | `hashicorp/http` (`~> 3.0`) | `stacks/global/auth0/platform` (read-only OIDC contract) |
| **Microsoft Entra** | `hashicorp/azuread` (`~> 3.0`) | `stacks/global/entra/platform`, `modules/entra-external-ciam`, `stacks/showcase/entra-external-lab1` |

---

## Related Documentation

- [Local Architecture & Diagram](docs/ARCHITECTURE.md)
- [GCS State Backends & Migration Runbook](docs/state-backends.md)
- [Secrets & Credential Management](docs/secrets.md)
- [Import Playbook](docs/import-playbook.md)
- [Cloudflare Design Specification](design/cloudflare.md)
- [Microsoft Entra Design Specification](design/entra.md)
- [Auth0 Tenant Contract Design](design/auth0.md)
