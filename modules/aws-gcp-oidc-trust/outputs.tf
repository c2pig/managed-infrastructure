# modules/aws-gcp-oidc-trust/outputs.tf

output "role_arn" {
  value       = aws_iam_role.cross_cloud_agent_role.arn
  description = "The ARN of the IAM role assumed by the GCP Service Account via Web Identity"
}

output "role_name" {
  value       = aws_iam_role.cross_cloud_agent_role.name
  description = "The name of the IAM role assumed by the GCP Service Account"
}

output "oidc_provider_arn" {
  value       = local.oidc_provider_arn
  description = "The ARN of the Google OIDC Identity Provider in AWS IAM"
}
