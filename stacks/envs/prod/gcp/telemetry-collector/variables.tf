variable "gcp_project_id" {
  type    = string
  default = "zerotrust-dev-c2pig"
}

variable "gcp_region" {
  type    = string
  default = "us-central1"
}

variable "image" {
  type        = string
  description = "Collector image. The default is a placeholder so the first apply works before an image is built; later deploys use `gcloud run deploy` (the image is ignored by Terraform)."
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "schedule" {
  type        = string
  description = "Cloud Scheduler cron for POST /collect."
  default     = "*/15 * * * *"
}

variable "otlp_endpoint" {
  type    = string
  default = "https://otlp-gateway-prod-ap-southeast-1.grafana.net/otlp"
}

variable "okta_org_url" {
  type    = string
  default = "https://integrator-7711076.okta.com"
}

variable "okta_client_id" {
  type        = string
  default     = "0oa1axcs5zfIshR35698"
  description = "OAuth client ID of the read-only 0trust-telemetry-collector Okta API service app (not a secret)."
}

variable "servicenow_instance_url" {
  type    = string
  default = "https://dev500636.service-now.com"
}

variable "entra_tenant_id" {
  type        = string
  description = "Entra External ID tenant id (not a secret)."
}

variable "entra_client_id" {
  type        = string
  description = "Client id of the read-only 0trust-signin-reader app (not a secret)."
}

variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare account id (an identifier, not a secret). Passed as a plain env var, no Secret Manager shell."
}

variable "max_delivery_attempts" {
  type    = number
  default = 5
}
