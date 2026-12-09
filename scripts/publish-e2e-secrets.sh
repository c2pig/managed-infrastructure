#!/usr/bin/env bash
# Publishes the E2E Access service token (edge-access stack outputs) to GitHub Actions secrets
# and Secret Manager. Run on a machine with terraform state access, gh and gcloud signed in.
# Usage: scripts/publish-e2e-secrets.sh [repo ...]   (default: every c2pig lab/workbench repo listed below)
set -euo pipefail
cd "$(dirname "$0")/../stacks/envs/prod/edge-access"
ID=$(terraform output -raw e2e_service_token_client_id)
SECRET=$(terraform output -raw e2e_service_token_client_secret)
REPOS=("$@")
[ ${#REPOS[@]} -eq 0 ] && REPOS=(0trust-devsecops-supply-chain 0trust-sase-data-secops 0trust-agent-federated-identity 0trust-workforce-identity 0trust-agentic-ai-security 0trust.dev)
for r in "${REPOS[@]}"; do
  printf %s "$ID" | gh secret set CF_ACCESS_CLIENT_ID --repo "c2pig/$r"
  printf %s "$SECRET" | gh secret set CF_ACCESS_CLIENT_SECRET --repo "c2pig/$r"
done
for n in e2e-cf-access-client-id:"$ID" e2e-cf-access-client-secret:"$SECRET"; do
  name=${n%%:*}; val=${n#*:}
  gcloud secrets describe "$name" >/dev/null 2>&1 || gcloud secrets create "$name" --replication-policy=automatic
  printf %s "$val" | gcloud secrets versions add "$name" --data-file=-
done
echo "Published E2E service token to ${#REPOS[@]} repos and Secret Manager."
