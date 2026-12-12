terraform {
  required_version = ">= 1.11.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/grafana"
  }

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 4.0"
    }
  }
}

provider "grafana" {
  url  = var.grafana_url
  auth = var.grafana_token
}
