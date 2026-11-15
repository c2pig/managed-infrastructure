# modules/aws-gcp-oidc-trust/variables.tf

variable "create_oidc_provider" {
  type        = bool
  default     = true
  description = "Whether to create the AWS IAM OIDC provider for Google Accounts"
}

variable "existing_oidc_provider_arn" {
  type        = string
  default     = ""
  description = "ARN of an existing AWS IAM OIDC provider for Google if not creating a new one"
}

variable "gcp_client_id" {
  type        = string
  description = "The target Audience (aud) or GCP OAuth Client ID / Project Number expected in Google ID tokens"
}

variable "gcp_service_account_unique_id" {
  type        = string
  description = "The unique numeric ID (sub claim) of the GCP Service Account invoking the AWS role"
}

variable "google_oidc_thumbprints" {
  type        = list(string)
  default     = ["08745487e891c19e3078c1f2a07e452950ef36f6"]
  description = "List of valid thumbprints for Google's OIDC certificate authority"
}

variable "role_name" {
  type        = string
  default     = "cross-cloud-agent-execution-role"
  description = "Name of the AWS IAM role to create"
}

variable "max_session_duration_seconds" {
  type        = number
  default     = 3600
  description = "Maximum session duration in seconds (default: 1 hour for short-lived credentials)"
}

variable "target_lambda_arn" {
  type        = string
  default     = ""
  description = "Optional ARN of the downstream target Lambda function to allow invocation"
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Resource tags to apply"
}
