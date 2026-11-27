#!/usr/bin/env bash
# stacks/showcase/cross-cloud-agent-identity/export-env.sh
# Generates the .env file contract for cross-cloud-agent-identity from Terraform outputs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_ENV="${1:-${SCRIPT_DIR}/../../../../cross-cloud-agent-identity/poc/.env}"

# Ensure Terraform runs from SCRIPT_DIR regardless of the caller's working directory
cd "${SCRIPT_DIR}"

echo "Extracting Terraform state outputs from ${SCRIPT_DIR}..."

if ! terraform output -json > /dev/null 2>&1; then
  echo "Error: No Terraform state found. Please run 'terraform apply' first." >&2
  exit 1
fi

TF_OUTPUT=$(terraform output -json)

GCP_PROJECT_ID=$(echo "${TF_OUTPUT}" | jq -r '.gcp_project_id.value // ""')
GCP_LOCATION=$(echo "${TF_OUTPUT}" | jq -r '.gcp_location.value // "us-central1"')
AWS_REGION=$(echo "${TF_OUTPUT}" | jq -r '.aws_region.value // "us-east-1"')
AWS_ROLE_ARN=$(echo "${TF_OUTPUT}" | jq -r '.aws_federated_role_arn.value // ""')
FRONTDOOR_SA=$(echo "${TF_OUTPUT}" | jq -r '.frontdoor_service_account.value // ""')
AGENT_SA=$(echo "${TF_OUTPUT}" | jq -r '.agent_service_account.value // ""')

cat <<EOF > "${TARGET_ENV}"
# =============================================================================
# Generated automatically by managed-infrastructure
# Stack: stacks/showcase/cross-cloud-agent-identity
# Date: $(date -u +"%Y-%m-%dT%H:%M:%SZ")
# =============================================================================

# Google Cloud Configuration
GCP_PROJECT_ID=${GCP_PROJECT_ID}
GCP_LOCATION=${GCP_LOCATION}
FRONTDOOR_SA=${FRONTDOOR_SA}
AGENT_SA=${AGENT_SA}

# AWS Configuration
AWS_REGION=${AWS_REGION}
AWS_ROLE_ARN=${AWS_ROLE_ARN}

# Note: Complete runtime URLs after deploying Cloud Run and Vertex reasoning engine:
# FRONTDOOR_URL=https://...
# REASONING_ENGINE_ID=projects/...
# GATEWAY_MCP_URL=https://...
EOF

echo "✓ Successfully exported environment contract to: ${TARGET_ENV}"
