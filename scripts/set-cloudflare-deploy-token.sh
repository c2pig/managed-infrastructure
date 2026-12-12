#!/usr/bin/env bash
# Stores the Cloudflare Pages deploy token in Secret Manager (cloudflare-pages-deploy-token) without the value
# touching shell history, a file or chat. Create the token first in the Cloudflare dashboard (My Profile, API Tokens):
# permission "Account > Cloudflare Pages > Edit" for this account only, with an expiry (for example 1 year).
#
#   scripts/set-cloudflare-deploy-token.sh [gcp-project-id] [rotate-by YYYY-MM-DD]
#
# Run `gcloud secrets` access as an operator. The foundation stack must already have created the shell.
set -euo pipefail

PROJECT="${1:-$(gcloud config get-value project 2>/dev/null)}"
ROTATE_BY="${2:-}"
[ -n "$PROJECT" ] || { echo "usage: $0 <gcp-project-id> [rotate-by YYYY-MM-DD]" >&2; exit 2; }

gcloud secrets describe cloudflare-pages-deploy-token --project "$PROJECT" >/dev/null 2>&1 \
  || { echo "Shell cloudflare-pages-deploy-token is missing; apply the foundation stack first." >&2; exit 1; }

read -r -s -p "Cloudflare Pages deploy token (input hidden): " TOKEN
echo
[ -n "$TOKEN" ] || { echo "empty token" >&2; exit 1; }
printf '%s' "$TOKEN" | gcloud secrets versions add cloudflare-pages-deploy-token --project "$PROJECT" --data-file=- >/dev/null
unset TOKEN
[ -z "$ROTATE_BY" ] || gcloud secrets update cloudflare-pages-deploy-token --project "$PROJECT" --update-labels="rotate-by=${ROTATE_BY}" >/dev/null
echo "Stored a new version of cloudflare-pages-deploy-token in ${PROJECT}."
