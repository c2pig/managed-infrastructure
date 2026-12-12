variable "grafana_url" {
  type        = string
  description = "Grafana Cloud stack URL, e.g. https://<stack>.grafana.net"
}

variable "grafana_token" {
  type        = string
  sensitive   = true
  description = "Service account token (Secret Manager grafana-sa-token). Supply via TF_VAR_grafana_token."
}
