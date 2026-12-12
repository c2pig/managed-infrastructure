variable "gcp_project_id" {
  type        = string
  default     = "zerotrust-dev-c2pig"
  description = "GCP project ID."
}

variable "database" {
  type        = string
  default     = "(default)"
  description = "Firestore Native database ID."
}

variable "collection" {
  type        = string
  description = "Firestore collection name."
}

variable "field" {
  type        = string
  default     = "expireAt"
  description = "TTL timestamp field name."
}
