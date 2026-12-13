variable "gcp_project_id" {
  type        = string
  default     = "zerotrust-dev-c2pig"
  description = "GCP project ID for the Cloud Run service and its service account."
}

variable "gcp_region" {
  type        = string
  default     = "us-central1"
  description = "GCP region for the Cloud Run v2 service."
}

variable "service_name" {
  type        = string
  description = "Cloud Run v2 service name."
}

variable "service_account_id" {
  type        = string
  description = "GCP service account ID (6-30 chars) for the service runtime identity."
}

variable "service_account_display_name" {
  type        = string
  description = "Display name for the service runtime SA."
}

variable "service_account_description" {
  type        = string
  default     = ""
  description = "Description for the service runtime SA."
}

variable "image" {
  type        = string
  description = "Container image URI."
}

variable "cpu" {
  type        = string
  default     = "1"
  description = "CPU limit per container instance."
}

variable "memory" {
  type        = string
  default     = "256Mi"
  description = "Memory limit per container instance."
}

variable "max_instances" {
  type        = number
  default     = 2
  description = "Maximum Cloud Run container instances (min_instance_count is always 0)."
}

variable "request_timeout" {
  type        = string
  default     = "30s"
  description = "Maximum request duration."
}

variable "deletion_protection" {
  type        = bool
  default     = false
  description = "Whether to enable deletion protection on the Cloud Run v2 service."
}

variable "labels" {
  type        = map(string)
  default     = {}
  description = "Labels applied to the Cloud Run service."
}

variable "plain_env_vars" {
  type        = map(string)
  default     = {}
  description = "Plain-text environment variables injected into the container."
}

variable "secret_env_vars" {
  type        = map(string)
  default     = {}
  description = "Map of env var name => Secret Manager secret ID."
}

variable "enable_datastore" {
  type        = bool
  default     = false
  description = "When true, grants roles/datastore.user to the service runtime SA."
}

variable "deployer_service_account_email" {
  type        = string
  default     = ""
  description = "Optional deployer SA email granted roles/run.developer and roles/iam.serviceAccountUser."
}

variable "invoker_members" {
  type        = list(string)
  default     = []
  description = "IAM members granted roles/run.invoker on this service (e.g. serviceAccount:...)."
}
