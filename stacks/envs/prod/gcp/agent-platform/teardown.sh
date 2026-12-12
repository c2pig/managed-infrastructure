#!/usr/bin/env bash
# Remove ONE workbench's registry entries and access policy (never the shared gateway unless --gateway is given).
#   teardown.sh <workbench id> [--gateway]
# --gateway also deletes the shared gateway, extension and policy: that stops egress governance for EVERY bound agent.
# Unbind engines first if they must keep running (PATCH spec.deploymentSpec.agentGatewayConfig to {}).
set -uo pipefail
cd "$(dirname "$0")"
WB="${1:?workbench id}"; ALL=0; [ "${2:-}" = "--gateway" ] && ALL=1
cfg() { python3 -c 'import json,sys;d=json.load(open("agents.json"));print(eval(sys.argv[1],{"d":d}))' "$1"; }
PROJECT=$(cfg 'd["project"]'); REGION=$(cfg 'd["region"]'); GW=$(cfg 'd["gateway"]["name"]'); EXT=$(cfg 'd["gateway"]["extension"]'); POL=$(cfg 'd["gateway"]["policy"]')
W="d['workbenches'][[w['id'] for w in d['workbenches']].index('$WB')]"
PREFIX=$(cfg "$W['prefix']"); ENGINE=$(cfg "$W.get('engine','')"); ENGINE_ID=${ENGINE##*/}
run() { "$@" >/dev/null 2>&1 && echo "deleted: $*" | cut -c1-90 || echo "skip (absent or failed): $(echo "$*" | cut -c1-70)"; }
[ -z "$ENGINE" ] || { run gcloud iam policy-bindings delete "$PREFIX-uap-bind-$ENGINE_ID" --project "$PROJECT" --location=global --quiet
  run gcloud iam access-policies delete "$PREFIX-uap-$ENGINE_ID" --project "$PROJECT" --location=global --quiet; }
for S in $(cfg "' '.join(e['suffix'] for e in $W['entries'])"); do run gcloud agent-registry services delete "$PREFIX-$S" --project "$PROJECT" --location="$REGION" --quiet; done
if [ $ALL = 1 ]; then
  run gcloud network-security authz-policies delete "$POL" --location="$REGION" --project "$PROJECT" --quiet
  run gcloud service-extensions authz-extensions delete "$EXT" --location="$REGION" --project "$PROJECT" --quiet
  run gcloud network-services agent-gateways delete "$GW" --location="$REGION" --project "$PROJECT" --quiet
fi
