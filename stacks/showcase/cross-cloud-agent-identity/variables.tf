# stacks/showcase/cross-cloud-agent-identity/variables.tf

variable "aws_region" {
  type        = string
  default     = "us-east-1"
  description = "AWS Region for downstream AgentCore Gateway and Lambda"
}

variable "gcp_project_id" {
  type        = string
  description = "Google Cloud Project ID hosting Vertex AI Reasoning Engine and Cloud Run"
}

variable "gcp_region" {
  type        = string
  default     = "us-central1"
  description = "Google Cloud Region for Vertex AI and Cloud Run"
}
