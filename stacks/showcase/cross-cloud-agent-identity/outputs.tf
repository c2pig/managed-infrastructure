# stacks/showcase/cross-cloud-agent-identity/outputs.tf

output "gcp_project_id" {
  value       = var.gcp_project_id
  description = "GCP Project ID hosting Vertex AI Reasoning Engine"
}

output "gcp_location" {
  value       = var.gcp_region
  description = "GCP Location for Reasoning Engine"
}

output "frontdoor_service_account" {
  value       = google_service_account.frontdoor_sa.email
  description = "Service account used by Cloud Run frontdoor"
}

output "agent_service_account" {
  value       = google_service_account.agent_sa.email
  description = "Service account used by Vertex AI Agent Engine"
}

output "aws_federated_role_arn" {
  value       = module.cross_cloud_trust.role_arn
  description = "AWS IAM Role ARN assumed by GCP agent"
}

output "aws_lambda_target_name" {
  value       = aws_lambda_function.target_lambda.function_name
  description = "Name of the target Lambda function"
}

output "aws_region" {
  value       = var.aws_region
  description = "AWS Region hosting target Lambda"
}
