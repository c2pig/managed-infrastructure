variable "gcp_project_id" {
  type        = string
  default     = "zerotrust-dev-c2pig"
  description = "GCP project ID for the KMS key ring and keys."
}

variable "gcp_region" {
  type        = string
  default     = "us-central1"
  description = "GCP location for the KMS key ring."
}

variable "key_ring_name" {
  type        = string
  description = "Name of the Cloud KMS key ring (cannot be deleted once created)."
}

variable "keys" {
  type = map(object({
    name             = string
    purpose          = optional(string, "ASYMMETRIC_SIGN")
    algorithm        = optional(string, "EC_SIGN_P256_SHA256")
    protection_level = optional(string, "SOFTWARE")
  }))
  description = "Map of logical key ID => KMS crypto key configuration."
}

variable "iam_bindings" {
  type = map(object({
    key    = string
    role   = string
    member = string
  }))
  default     = {}
  description = "Map of binding ID => { key (logical key in var.keys), role, member } for per-key IAM."
}

variable "labels" {
  type        = map(string)
  default     = {}
  description = "Labels applied to each KMS crypto key."
}

variable "enable_kms_api" {
  type        = bool
  default     = false
  description = "When true, ensures cloudkms.googleapis.com is enabled before creating the key ring."
}
