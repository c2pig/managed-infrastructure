variable "gcp_project_id" {
  type        = string
  description = "GCP project ID hosting the 0trust.dev Cloud Run lab backends and Firestore Native database."
}

variable "gcp_region" {
  type        = string
  default     = "us-central1"
  description = "Free-tier eligible GCP region for Firestore Native, Artifact Registry, and Cloud Run services."
}

variable "github_org" {
  type        = string
  default     = "c2pig"
  description = "GitHub repository owner allowed by the Workload Identity Federation OIDC provider attribute condition."
}

variable "github_lab_repos" {
  type = list(string)
  default = [
    "c2pig/0trust-lab-workforce-journey",
    "c2pig/0trust-lab-agentic-transaction",
    "c2pig/0trust-lab-secops-resilience",
    "c2pig/0trust-lab-devsecops-gatekeeper",
    "c2pig/0trust-lab-sase-tunnel",
    "c2pig/0trust-lab-secops-soar",
    "c2pig/0trust-lab-data-byok",
    "c2pig/0trust-lab-grc-compliance",
    "c2pig/0trust-lab-resilience-tabletop",
  ]
  description = "Explicit list of c2pig/0trust-lab-* repositories permitted to impersonate github-cloudrun-deployer via WIF OIDC."

  validation {
    condition     = alltrue([for repo in var.github_lab_repos : can(regex("^[a-zA-Z0-9-]+/0trust-lab-[a-z0-9-]+$", repo))])
    error_message = "Every entry in github_lab_repos must match <owner>/0trust-lab-<slug>."
  }
}

variable "secret_ids" {
  type = list(string)
  default = [
    "lab-router-secret",
    "lab1-jwt-secret",
    "lab1-pam-api-token",
    "lab1-entra-ext-client-secret",
    "lab2-sn-agent-callback-token",
    "otlp-auth-header",
  ]
  description = "Secret Manager secret shell IDs to provision (metadata only; secret versions are populated out-of-band per docs/secrets.md)."
}

variable "artifact_registry_keep_count" {
  type        = number
  default     = 3
  description = "Number of most recent container image versions to retain per package in Artifact Registry."

  validation {
    condition     = var.artifact_registry_keep_count >= 1 && var.artifact_registry_keep_count <= 10
    error_message = "artifact_registry_keep_count must be between 1 and 10."
  }
}

variable "lab_service_account_names" {
  type        = set(string)
  default     = []
  description = "Optional set of fully qualified lab runtime service account resource names (projects/<project>/serviceAccounts/<email>) to grant scoped roles/iam.serviceAccountUser to github-cloudrun-deployer from this stack (modules/cloud-run-lab also supports binding per lab)."
}
