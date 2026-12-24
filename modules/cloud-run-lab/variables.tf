variable "gcp_project_id" {
  type        = string
  default     = "zerotrust-dev-c2pig"
  description = "GCP project ID where the Cloud Run service and its service account will be provisioned (defaults to the 0trust.dev project)."
}

variable "gcp_region" {
  type        = string
  default     = "us-central1"
  description = "GCP region for the Cloud Run v2 service (free-tier eligible region recommended)."
}

variable "lab_slug" {
  type        = string
  description = "Short lab slug (e.g., workforce-journey). Used for naming the service (zerotrust-lab-<slug>), service account (sa-lab-<slug>), and LAB_SLUG env var."

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,22}$", var.lab_slug))
    error_message = "lab_slug must be lowercase alphanumeric/hyphens and at most 23 characters so sa-lab-<slug> stays within GCP's 30-char service account ID limit."
  }
}

variable "service_name" {
  type        = string
  default     = ""
  description = "Optional override for the Cloud Run service name. Defaults to zerotrust-lab-<lab_slug>."
}

variable "image" {
  type        = string
  description = "Container image URI to deploy (e.g., us-central1-docker.pkg.dev/<project>/zerotrust-labs/<slug>:<tag>)."
}

variable "environment" {
  type        = string
  default     = "production"
  description = "Runtime ENVIRONMENT value injected into the container."
}

variable "firestore_database" {
  type        = string
  default     = "(default)"
  description = "Firestore Native database ID. Defaults to '(default)' to stay within GCP's Always Free tier ($0/mo); named Firestore databases incur per-operation/storage charges outside the free tier. Cross-lab isolation uses collection/document-prefix scoping on '(default)'."
}

variable "firestore_collection" {
  type        = string
  default     = "kv_state"
  description = "Firestore Native collection name used by the lab's KvAdapter (must match foundation TTL policy)."
}

variable "lab_router_secret_id" {
  type        = string
  default     = ""
  description = "Optional Secret Manager secret ID for the legacy X-Lab-Router-Secret header, mounted as LAB_ROUTER_SECRET when non-empty. Leave empty: labs on lab-runtime >= 0.4.4 verify the signed X-Lab-Router-Token instead."
}

variable "otlp_endpoint" {
  type        = string
  default     = "https://otlp-gateway-prod-ap-southeast-1.grafana.net/otlp"
  description = "Grafana Cloud OTLP/HTTP endpoint injected as OTLP_ENDPOINT when non-empty."
}

variable "otlp_auth_header_secret_id" {
  type        = string
  default     = "grafana-otlp-auth-header"
  description = "Secret Manager secret ID for the Grafana Cloud OTLP Basic auth header (mounted as OTLP_AUTH_HEADER when non-empty)."
}

variable "otlp_auth_header_secret_version" {
  type        = string
  default     = "latest"
  description = "Secret Manager version for OTLP_AUTH_HEADER (set to a numeric version string to pin against unintended rotation drift)."
}

variable "plain_env_vars" {
  type        = map(string)
  default     = {}
  description = "Additional non-secret environment variables injected into the Cloud Run container."
}

variable "secret_env_vars" {
  type        = map(string)
  default     = {}
  description = "Map of container environment variable name => GCP Secret Manager secret ID. Each secret receives a per-secret roles/secretmanager.secretAccessor binding for this lab's dedicated service account."
}

variable "max_instances" {
  type        = number
  default     = 2
  description = "Maximum Cloud Run container instances (min_instance_count is always 0 for $0 idle cost)."

  validation {
    condition     = var.max_instances >= 1 && var.max_instances <= 10
    error_message = "max_instances must be between 1 and 10."
  }
}

variable "request_timeout" {
  type        = string
  default     = "30s"
  description = "Maximum duration a Cloud Run request is allowed to take before timing out (e.g., '30s')."
}

variable "max_instance_request_concurrency" {
  type        = number
  default     = 40
  description = "Maximum number of concurrent requests routed to a single Cloud Run container instance."

  validation {
    condition     = var.max_instance_request_concurrency >= 1 && var.max_instance_request_concurrency <= 1000
    error_message = "max_instance_request_concurrency must be between 1 and 1000."
  }
}

variable "cpu" {
  type        = string
  default     = "1"
  description = "CPU limit per container instance (request-based billing with cpu_idle = true)."
}

variable "memory" {
  type        = string
  default     = "512Mi"
  description = "Memory limit per container instance."
}

variable "deployer_service_account_email" {
  type        = string
  default     = ""
  description = "Optional GitHub Actions deployer SA email (from stacks/envs/prod/gcp/foundation). When set, grants per-service roles/run.developer on this Cloud Run service and roles/iam.serviceAccountUser scoped strictly to this lab's runtime service account."
}

variable "deletion_protection" {
  type        = bool
  default     = false
  description = "Whether to enable deletion protection on the Cloud Run v2 service."
}

variable "labels" {
  type        = map(string)
  default     = {}
  description = "Optional labels merged onto the Cloud Run service."
}

variable "enable_vertex_ai" {
  type        = bool
  default     = false
  description = "When true, grants roles/aiplatform.user to the lab runtime SA on var.gcp_project_id and injects GCP_PROJECT_ID, GCP_REGION, and VERTEX_MODEL into Cloud Run."
}

variable "vertex_model" {
  type        = string
  default     = "gemini-2.5-flash-lite"
  description = "Vertex AI Gemini model ID injected as VERTEX_MODEL when enable_vertex_ai is true."
}

variable "enable_quarantine_target_sa" {
  type        = bool
  default     = false
  description = "When true, provisions a disposable sandbox agent service account with zero project-wide permissions and grants the lab runtime SA roles/iam.serviceAccountAdmin scoped strictly to that service account."
}

variable "quarantine_target_sa_id" {
  type        = string
  default     = ""
  description = "Optional GCP service account ID for the disposable quarantine target SA (6-30 chars). Defaults to sa-<lab_slug>-agent when enable_quarantine_target_sa is true."

  validation {
    condition     = var.quarantine_target_sa_id == "" || can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.quarantine_target_sa_id))
    error_message = "quarantine_target_sa_id must be 6-30 characters, start with a lowercase letter, contain only lowercase letters, digits, or hyphens, and end with an alphanumeric character."
  }
}

variable "quarantine_target_sa_display_name" {
  type        = string
  default     = ""
  description = "Optional display name for the disposable quarantine target service account."
}
