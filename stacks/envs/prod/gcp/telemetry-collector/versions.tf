terraform {
  required_version = ">= 1.11.0"

  backend "gcs" {
    bucket = "0trust-dev-tfstate"
    prefix = "platform/telemetry-collector"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.26.0, < 7.0.0"
    }
  }
}

provider "google" {
  project               = var.gcp_project_id
  region                = var.gcp_region
  user_project_override = true
  billing_project       = var.gcp_project_id
}
