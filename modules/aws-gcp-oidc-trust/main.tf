# modules/aws-gcp-oidc-trust/main.tf
# Establishes cryptographic trust between Google Cloud Platform (GCP) and AWS IAM.
# Allows a specific GCP Service Account to assume an AWS IAM role via STS AssumeRoleWithWebIdentity.

# AWS IAM OIDC Identity Provider for Google Accounts
# Note: Google's OIDC issuer URL is https://accounts.google.com
resource "aws_iam_openid_connect_provider" "google_oidc" {
  count           = var.create_oidc_provider ? 1 : 0
  url             = "https://accounts.google.com"
  client_id_list  = [var.gcp_client_id]
  thumbprint_list = var.google_oidc_thumbprints
}

locals {
  oidc_provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.google_oidc[0].arn : var.existing_oidc_provider_arn
}

# IAM Trust Policy allowing GCP Service Account to assume role
data "aws_iam_policy_document" "assume_role_with_web_identity" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "accounts.google.com:sub"
      values   = [var.gcp_service_account_unique_id]
    }

    condition {
      test     = "StringEquals"
      variable = "accounts.google.com:aud"
      values   = [var.gcp_client_id]
    }
  }
}

# AWS IAM Role for Cross-Cloud Execution
resource "aws_iam_role" "cross_cloud_agent_role" {
  name                 = var.role_name
  assume_role_policy   = data.aws_iam_policy_document.assume_role_with_web_identity.json
  max_session_duration = var.max_session_duration_seconds

  tags = merge(
    var.tags,
    {
      "SecurityPosture"  = "ZeroTrust"
      "FederationSource" = "GCP-VertexAI"
      "ManagedBy"        = "Terraform"
    }
  )

  lifecycle {
    precondition {
      condition     = var.create_oidc_provider || var.existing_oidc_provider_arn != ""
      error_message = "existing_oidc_provider_arn must be non-empty when create_oidc_provider is false."
    }
  }
}

# Optional policy attachment for target Lambda execution
resource "aws_iam_policy" "lambda_invoke_policy" {
  count       = var.target_lambda_arn != "" ? 1 : 0
  name        = "${var.role_name}-lambda-invoke"
  description = "Allows the federated GCP agent to invoke the downstream target Lambda"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["lambda:InvokeFunction"]
        Resource = var.target_lambda_arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_invoke_attach" {
  count      = var.target_lambda_arn != "" ? 1 : 0
  role       = aws_iam_role.cross_cloud_agent_role.name
  policy_arn = aws_iam_policy.lambda_invoke_policy[0].arn
}
