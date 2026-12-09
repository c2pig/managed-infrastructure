#!/usr/bin/env bash
# Create or refresh the telemetry views. Run after the log sink has written its first rows (the stdout table exists) and,
# for the cost views, after Cloud Billing export is enabled. Needs bq and gcloud authenticated with BigQuery Data Editor.
#   PROJECT_ID=zerotrust-dev-c2pig BILLING_TABLE=zerotrust-dev-c2pig.billing_export.gcp_billing_export_v1_XXXXXX_XXXXXX_XXXXXX ./apply-views.sh
set -euo pipefail
: "${PROJECT_ID:?set PROJECT_ID}"
cd "$(dirname "$0")"
for f in 01_task_events.sql 02_finops_cost.sql 03_exec_kpis.sql; do
  if [[ "$f" == 02_* && -z "${BILLING_TABLE:-}" ]]; then echo "skip $f (BILLING_TABLE not set: billing export not enabled yet)"; continue; fi
  echo "apply $f"
  sed -e "s#\${PROJECT_ID}#${PROJECT_ID}#g" -e "s#\${BILLING_TABLE}#${BILLING_TABLE:-}#g" "$f" | bq query --use_legacy_sql=false --project_id="$PROJECT_ID" --quiet
done
