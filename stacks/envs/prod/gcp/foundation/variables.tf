variable "gcp_project_id" {
  type        = string
  default     = "zerotrust-dev-c2pig"
  description = "GCP project ID hosting the 0trust.dev Cloud Run lab backends and Firestore Native database (must start with a lowercase letter)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.gcp_project_id))
    error_message = "gcp_project_id must be 6-30 lowercase letters, digits, or hyphens and start with a lowercase letter."
  }
}

variable "gcp_project_name" {
  type        = string
  default     = "0trust-dev"
  description = "GCP project display name (GCP Resource Manager disallows dots, so '0trust-dev' represents 0trust.dev)."
}

variable "create_gcp_project" {
  type        = bool
  default     = true
  description = "When true, creates the GCP project via Terraform; set false to adopt an existing project."
}

variable "gcp_billing_account_id" {
  type        = string
  default     = ""
  description = "GCP Billing Account ID (XXXXXX-XXXXXX-XXXXXX) linked to the project and used for the monthly USD budget."
}

variable "gcp_org_id" {
  type        = string
  default     = ""
  description = "Optional GCP Organization ID for project placement (mutually exclusive with gcp_folder_id)."
}

variable "gcp_folder_id" {
  type        = string
  default     = ""
  description = "Optional GCP Folder ID for project placement (mutually exclusive with gcp_org_id)."

  validation {
    condition     = !(var.gcp_org_id != "" && var.gcp_folder_id != "")
    error_message = "gcp_org_id and gcp_folder_id are mutually exclusive; specify at most one."
  }
}

variable "monthly_budget_usd" {
  type        = number
  default     = 10
  description = "Monthly GCP billing budget limit (in gcp_budget_currency; e.g., 10 USD or ~45 MYR) for the 0trust.dev project."

  validation {
    condition     = var.monthly_budget_usd >= 1
    error_message = "monthly_budget_usd must be at least 1."
  }
}

variable "gcp_budget_currency" {
  type        = string
  default     = "USD"
  description = "ISO-4217 currency code matching the GCP Billing Account currency (e.g., USD or MYR)."
}

variable "billing_notification_channels" {
  type        = list(string)
  default     = []
  description = "Optional list of Cloud Monitoring notification channel resource names for billing budget alerts."
}

variable "billing_pubsub_topic" {
  type        = string
  default     = ""
  description = "Optional Pub/Sub topic resource name (projects/<project>/topics/<topic>) for programmatic billing budget notifications."
}

variable "gcp_region" {
  type        = string
  default     = "us-central1"
  description = "Free-tier eligible GCP region for Firestore Native, Artifact Registry, and Cloud Run services."
}

variable "tfstate_bucket_name" {
  type        = string
  default     = "0trust-dev-tfstate"
  description = "Globally unique GCS bucket name for Terraform remote state across managed-infrastructure, 0trust.dev, and all 0trust-lab-* repositories."
}

variable "github_org" {
  type        = string
  default     = "c2pig"
  description = "GitHub repository owner allowed by the Workload Identity Federation OIDC provider attribute condition."
}

variable "github_hub_repo" {
  type        = string
  default     = "c2pig/0trust.dev"
  description = "GitHub hub repository permitted to impersonate sa-tf-0trust-dev via WIF OIDC."
}

variable "github_infra_repo" {
  type        = string
  default     = "c2pig/managed-infrastructure"
  description = "GitHub infrastructure repository permitted to impersonate sa-tf-managed-infra via WIF OIDC."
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
    "c2pig/0trust-agentic-ai-security",
    "c2pig/0trust-workforce-identity",
    "c2pig/0trust-devsecops-supply-chain",
    "c2pig/0trust-sase-data-secops",
    "c2pig/0trust-agent-federated-identity",
  ]
  description = "Explicit list of c2pig/0trust-lab-* (and 0trust-agentic-ai-security) repositories permitted to impersonate their dedicated per-lab deployer SA via WIF OIDC."

  validation {
    condition     = alltrue([for repo in var.github_lab_repos : can(regex("^[a-zA-Z0-9-]+/0trust-(lab-)?[a-z0-9-]+$", repo))])
    error_message = "Every entry in github_lab_repos must match <owner>/0trust-lab-<slug> or <owner>/0trust-<slug>."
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
    "lab3-github-token",
    "okta-api-token",
    "cloudflare-api-token",
    "cloudflare-pages-deploy-token",
    "grafana-otlp-auth-header",
  ]
  description = "Secret Manager secret shell IDs to provision (metadata only; secret versions are populated out-of-band per docs/secrets.md)."

  validation {
    condition     = contains(var.secret_ids, "grafana-otlp-auth-header")
    error_message = "secret_ids must include \"grafana-otlp-auth-header\" for Grafana Cloud OTLP observability."
  }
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

variable "grafana_otlp_auth_header_version" {
  type        = number
  default     = 0
  description = "Write-only version counter for grafana-otlp-auth-header. Set >= 1 (e.g. TF_VAR_grafana_otlp_auth_header_version=1) and pass TF_VAR_grafana_otlp_auth_header at apply time to provision/rotate without storing the secret in Terraform state."

  validation {
    condition     = var.grafana_otlp_auth_header_version >= 0
    error_message = "grafana_otlp_auth_header_version must be >= 0."
  }
}

variable "grafana_otlp_auth_header" {
  type        = string
  ephemeral   = true
  sensitive   = true
  default     = ""
  description = "Write-only Grafana Cloud OTLP Authorization header (format: Basic <base64(instanceId:glc_token)>). Supply via TF_VAR_grafana_otlp_auth_header; never stored in state or committed to Git."
}

variable "lab1_jwt_secret_version" {
  type        = number
  default     = 0
  description = "Write-only version counter for lab1-jwt-secret. Set >= 1 (e.g. TF_VAR_lab1_jwt_secret_version=1) to ephemerally generate and write a 32-byte (64-hex-char) signing key without storing it in Terraform state; increment to rotate."

  validation {
    condition     = var.lab1_jwt_secret_version >= 0
    error_message = "lab1_jwt_secret_version must be >= 0."
  }
}

variable "telemetry_dataset_location" {
  type        = string
  default     = "US"
  description = "BigQuery location of the telemetry and billing_export datasets (J09 phase 4). Billing export must be enabled by hand in the console into billing_export, in this same location."
}

variable "telemetry_retention_days" {
  type        = number
  default     = 400
  description = "Default table expiry in the telemetry dataset (about 13 months, year over year FinOps). Caps storage cost."
}

variable "enable_data_access_logs" {
  type        = bool
  default     = false
  description = "Turn on Data Access audit logs for Cloud KMS and Secret Manager (who signed, who read a secret). Billable log ingestion above the free allocation, so it is off until approved."
}
