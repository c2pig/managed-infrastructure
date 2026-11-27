# stacks/showcase/cross-cloud-agent-identity/main.tf

provider "aws" {
  region = var.aws_region
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
}

# -----------------------------------------------------------------------------
# 1. Google Cloud Platform: Service Account Identities
# -----------------------------------------------------------------------------

# Front Door Service Account (Validates Auth0 JWT, calls GCP Agent Engine)
resource "google_service_account" "frontdoor_sa" {
  account_id   = "poc-frontdoor-sa"
  display_name = "Cloud Run Front Door Service Account"
  description  = "Performs Auth0 token stripping and invokes Vertex AI Agent Gateway"
}

# Agent Engine Service Account (Vertex AI Reasoning Engine execution identity)
resource "google_service_account" "agent_sa" {
  account_id   = "poc-vertex-agent-sa"
  display_name = "Vertex AI Agent Engine Service Account"
  description  = "Executes agent reasoning and requests federated tokens for AWS egress"
}

# -----------------------------------------------------------------------------
# 2. Amazon Web Services: Downstream Target Lambda
# -----------------------------------------------------------------------------

data "archive_file" "lambda_dummy_zip" {
  type        = "zip"
  output_path = "${path.module}/.build/lambda_dummy.zip"

  source {
    content  = "def handler(event, context):\n    return {'statusCode': 200, 'body': 'hello world from AWS'}\n"
    filename = "handler.py"
  }
}

resource "aws_iam_role" "lambda_exec_role" {
  name = "poc-lambda-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_exec_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_lambda_function" "target_lambda" {
  function_name    = "poc-hello-world"
  role             = aws_iam_role.lambda_exec_role.arn
  handler          = "handler.handler"
  runtime          = "python3.12"
  filename         = data.archive_file.lambda_dummy_zip.output_path
  source_code_hash = data.archive_file.lambda_dummy_zip.output_base64sha256

  depends_on = [
    aws_iam_role_policy_attachment.lambda_basic_execution,
  ]
}

# -----------------------------------------------------------------------------
# 3. Cross-Cloud OIDC Trust: GCP Agent SA -> AWS IAM Role
# -----------------------------------------------------------------------------

module "cross_cloud_trust" {
  source = "../../../modules/aws-gcp-oidc-trust"

  role_name                     = "poc-gcp-to-aws-agentcore-role"
  gcp_client_id                 = var.gcp_project_id
  gcp_service_account_unique_id = google_service_account.agent_sa.unique_id
  target_lambda_arn             = aws_lambda_function.target_lambda.arn

  tags = {
    Project = "cross-cloud-agent-identity"
    Pillar  = "MachineIdentity"
  }
}
