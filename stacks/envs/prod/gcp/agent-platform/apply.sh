#!/usr/bin/env bash
# Reconcile the shared Agent Platform layer from agents.json. Idempotent: safe to re-run; it only creates what is missing.
# Run with gcloud logged in as a project owner (the Mac session or an operator). CI's service account is state-only and cannot run it.
#
#   stacks/envs/prod/gcp/agent-platform/apply.sh [--enforce] [--bind] [--only <workbench id>]
#
# Default is DRY_RUN for a NEW extension: logs egress decisions, blocks nothing. An extension that already exists keeps its mode
# unless --enforce is passed. --bind attaches each engine to the gateway; that PERMANENTLY archives the engine's earlier revisions,
# so it is never implicit, and the engine must be redeployed afterwards so the runtime trusts the gateway root certificate.
# The google provider has no Agent Gateway or IAM access policy resources (only google-nightly), so this is scripted, not Terraform.
set -euo pipefail
cd "$(dirname "$0")"
ENFORCE=0; BIND=0; ONLY=""
while [ $# -gt 0 ]; do case "$1" in --enforce) ENFORCE=1 ;; --bind) BIND=1 ;; --only) ONLY="${2:?workbench id}"; shift ;; *) echo "unknown flag $1" >&2; exit 2 ;; esac; shift; done
cfg() { python3 -c 'import json,sys;d=json.load(open("agents.json"));print(eval(sys.argv[1],{"d":d}))' "$1"; }
PROJECT=$(cfg 'd["project"]'); REGION=$(cfg 'd["region"]')
MODE=$(cfg 'd["gateway"].get("mode","dry-run")')
[ "$MODE" = enforce ] && ENFORCE=1
GW=$(cfg 'd["gateway"]["name"]'); EXT=$(cfg 'd["gateway"]["extension"]'); POL=$(cfg 'd["gateway"]["policy"]')
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT

echo "== APIs"
gcloud services enable compute.googleapis.com networksecurity.googleapis.com networkservices.googleapis.com iam.googleapis.com \
  iap.googleapis.com agentregistry.googleapis.com aiplatform.googleapis.com --project "$PROJECT"

echo "== gateway $GW"
cat > "$WORK/gw.yaml" <<YAML
name: $GW
protocols:
  - MCP
googleManaged:
  governedAccessPath: AGENT_TO_ANYWHERE
registries:
  - //agentregistry.googleapis.com/projects/$PROJECT/locations/$REGION
YAML
gcloud network-services agent-gateways import "$GW" --source="$WORK/gw.yaml" --location="$REGION" --project "$PROJECT" --quiet >/dev/null

# The extension mode is gateway-wide: enforcing blocks every bound agent. It is declared in agents.json (gateway.mode: enforce or dry-run);
# --enforce forces enforce for one run. An existing extension is only re-imported when the mode is enforce (switching back to dry-run: delete the extension first).
EXT_EXISTS=0; gcloud beta service-extensions authz-extensions describe "$EXT" --location="$REGION" --project "$PROJECT" >/dev/null 2>&1 && EXT_EXISTS=1
if [ $ENFORCE = 1 ] || [ $EXT_EXISTS = 0 ]; then
  echo "== IAP authorization extension $EXT ($([ $ENFORCE = 1 ] && echo ENFORCE || echo DRY_RUN))"
  { echo "name: $EXT"; echo "service: iap.googleapis.com"; echo "failOpen: false"; echo "timeout: 1s"; echo "metadata:"; echo '  iapPolicyVersion: "V2"'
    [ $ENFORCE = 1 ] || echo '  iamEnforcementMode: "DRY_RUN"'; } > "$WORK/ext.yaml"
  gcloud beta service-extensions authz-extensions import "$EXT" --source="$WORK/ext.yaml" --location="$REGION" --project "$PROJECT" --quiet >/dev/null
else echo "== extension $EXT exists, mode left unchanged (pass --enforce to switch to enforcing)"; fi

echo "== authorization policy $POL"
cat > "$WORK/pol.yaml" <<YAML
name: $POL
target:
  resources:
    - "projects/$PROJECT/locations/$REGION/agentGateways/$GW"
policyProfile: REQUEST_AUTHZ
action: CUSTOM
customProvider:
  authzExtension:
    resources:
      - "projects/$PROJECT/locations/$REGION/authzExtensions/$EXT"
YAML
gcloud network-security authz-policies import "$POL" --source="$WORK/pol.yaml" --location="$REGION" --project "$PROJECT" --quiet >/dev/null

reg_exists() { gcloud agent-registry services describe "$1" --project "$PROJECT" --location "$REGION" >/dev/null 2>&1; }

for WB in $(cfg '" ".join(w["id"] for w in d["workbenches"])'); do
  [ -z "$ONLY" ] || [ "$ONLY" = "$WB" ] || continue
  W="d['workbenches'][[w['id'] for w in d['workbenches']].index('$WB')]"
  PREFIX=$(cfg "$W['prefix']"); BASE=$(cfg "$W['base_url']"); BASE=${BASE%/}; ENGINE=$(cfg "$W.get('engine','')")
  echo "== workbench $WB: registry entries ($PREFIX-*)"
  for I in $(seq 0 $(( $(cfg "len($W['entries'])") - 1 ))); do
    E="$W['entries'][$I]"; NAME="$PREFIX-$(cfg "$E['suffix']")"; URL="$BASE$(cfg "$E['path']")"; KIND=$(cfg "$E['kind']")
    reg_exists "$NAME" && { echo "exists $NAME"; continue; }
    if [ "$KIND" = mcp ]; then
      gcloud agent-registry services create "$NAME" --project "$PROJECT" --location "$REGION" --display-name="$NAME" \
        --mcp-server-spec-type=tool-spec --mcp-server-spec-content="$(cfg "$E['toolspec']")" --interfaces=url="$URL",protocolBinding=jsonrpc --quiet
    else
      gcloud agent-registry services create "$NAME" --project "$PROJECT" --location "$REGION" --display-name="$NAME" \
        --endpoint-spec-type=no-spec --interfaces=url="$URL",protocolBinding=http-json --quiet
    fi
  done
  [ -n "$ENGINE" ] || { echo "no engine for $WB yet: skipping access policy and binding"; continue; }
  case "$ENGINE" in projects/*/locations/*/reasoningEngines/*) ;; *) echo "bad engine resource for $WB" >&2; exit 2 ;; esac
  PROJECT_NUMBER=$(echo "$ENGINE" | cut -d/ -f2); ENGINE_ID=${ENGINE##*/}
  UAP="$PREFIX-uap-$ENGINE_ID"; UAP_BIND="$PREFIX-uap-bind-$ENGINE_ID"
  echo "== access policy $UAP (this agent only: its registered destinations + the runtime's own Google hosts)"
  PRINCIPAL="principal://agents.global.proj-$PROJECT_NUMBER.system.id.goog/resources/aiplatform/projects/$PROJECT_NUMBER/locations/$REGION/reasoningEngines/$ENGINE_ID"
  REGION="$REGION" PRINCIPAL="$PRINCIPAL" python3 - > "$WORK/rules.json" <<'PY'
import json, os
region, pr = os.environ["REGION"], os.environ["PRINCIPAL"]
hosts = []
for h in ["agentregistry", "logging", "telemetry", "cloudtrace", "monitoring", "secretmanager", "cloudresourcemanager", "iamcredentials", "aiplatform"]:
    hosts += [f"{h}.googleapis.com", f"{h}.mtls.googleapis.com"]
hosts += [f"{region}-aiplatform.googleapis.com", f"{region}-aiplatform.mtls.googleapis.com", f"aiplatform.{region}.rep.googleapis.com"]
perm = {"permissions": ["iap.googleapis.com/resources.egressViaIAP"]}
def rule(desc, expr):
    return {"description": desc, "effect": "ALLOW", "principals": [pr], "operation": perm, "conditions": {"iap.googleapis.com": {"expression": expr}}}
rules = [rule("Registered destinations", "destination.is_registered == true")]
for i in range(0, len(hosts), 10):  # a condition list holds at most 10 values
    quoted = ", ".join("'%s'" % h for h in hosts[i:i + 10])
    rules.append(rule("Runtime essential hosts %d" % (i // 10 + 1), "(destination.is_registered == false) && (destination.unregistered.host in [%s])" % quoted))
print(json.dumps(rules))
PY
  gcloud iam access-policies describe "$UAP" --project "$PROJECT" --location=global >/dev/null 2>&1 || \
    gcloud iam access-policies create "$UAP" --project "$PROJECT" --location=global --display-name="$WB agent egress ($ENGINE_ID)" --details-rules="$WORK/rules.json" --quiet
  gcloud iam policy-bindings describe "$UAP_BIND" --project "$PROJECT" --location=global >/dev/null 2>&1 || \
    gcloud iam policy-bindings create "$UAP_BIND" --project "$PROJECT" --location=global --policy-kind=ACCESS \
      --target-resource="//cloudresourcemanager.googleapis.com/projects/$PROJECT" --policy="projects/$PROJECT/locations/global/accessPolicies/$UAP" --quiet
  if [ $BIND = 1 ]; then
    echo "== binding $ENGINE to $GW (archives the engine's earlier revisions)"
    TOKEN=$(gcloud auth print-access-token)
    CUR=$(curl -s -H "Authorization: Bearer $TOKEN" "https://$REGION-aiplatform.googleapis.com/v1/$ENGINE" | python3 -c 'import json,sys;print(json.dumps(json.load(sys.stdin).get("spec",{}).get("deploymentSpec",{}).get("agentGatewayConfig")))')
    if echo "$CUR" | grep -q "$GW"; then echo "already bound"; else
      curl -sf -X PATCH -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json; charset=utf-8" \
        -d "{\"spec\":{\"deploymentSpec\":{\"agentGatewayConfig\":{\"agentToAnywhereConfig\":{\"agentGateway\":\"projects/$PROJECT/locations/$REGION/agentGateways/$GW\"}}}}}" \
        "https://$REGION-aiplatform.googleapis.com/v1/$ENGINE?updateMask=spec.deploymentSpec.agentGatewayConfig" >/dev/null
      echo "bind requested; redeploy the engine afterwards so the runtime picks up the gateway root certificate"
    fi
  fi
done
echo "done."
