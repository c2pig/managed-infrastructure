#!/usr/bin/env bash
# Read-only audit of Secret Manager metadata (names, labels, version counts, dates). Never reads a secret value.
#
#   scripts/audit-secrets.sh [gcp-project-id]        # uses `gcloud secrets list`
#   AUDIT_INPUT=secrets.json scripts/audit-secrets.sh # offline: a saved `gcloud secrets list --format=json`
#
# Flags: missing owner/scope labels, owner not in the registry, past-due rotate-by, secret with no label at all.
# Exit code 1 when anything is flagged, so a scheduled job can fail loudly.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="${1:-$(gcloud config get-value project 2>/dev/null || true)}"

if [ -n "${AUDIT_INPUT:-}" ]; then
  INPUT="$(cat "$AUDIT_INPUT")"
else
  [ -n "$PROJECT" ] || { echo "usage: $0 <gcp-project-id>" >&2; exit 2; }
  INPUT="$(gcloud secrets list --project "$PROJECT" --format=json)"
fi

# Owners allowed on a secret: fixed platform owners plus every workbench id and legacy lab slug.
OWNERS="$(node -e '
  const fs = require("fs");
  const reg = JSON.parse(fs.readFileSync(process.argv[1] + "/stacks/envs/prod/workbenches.json", "utf8"));
  const ids = reg.workbenches.map((w) => w.id);
  let labs = [];
  try { labs = JSON.parse(fs.readFileSync(process.argv[1] + "/stacks/envs/prod/gcp/foundation/labs.auto.tfvars.json", "utf8")).github_lab_repos || []; } catch {}
  const slugs = labs.map((r) => r.split("/").pop().replace(/^0trust-lab-/, ""));
  console.log(["platform", "telemetry-collector", ...ids, ...slugs].join(","));
' "$ROOT")"

printf '%s' "$INPUT" | OWNERS="$OWNERS" TODAY="$(date -u +%F)" node -e '
  const secrets = JSON.parse(require("fs").readFileSync(0, "utf8"));
  const owners = new Set(process.env.OWNERS.split(","));
  const today = process.env.TODAY;
  const rows = [];
  for (const s of secrets) {
    const name = s.name.split("/").pop();
    const l = s.labels || {};
    const problems = [];
    if (!l.owner) problems.push("no owner label");
    else if (!owners.has(l.owner) && !owners.has(l.lab)) problems.push(`owner "${l.owner}" not in registry`);
    if (!l.scope) problems.push("no scope label");
    if (l["rotate-by"] && l["rotate-by"] < today) problems.push(`rotate-by ${l["rotate-by"]} is past due`);
    rows.push({ name, owner: l.owner || l.lab || "-", scope: l.scope || "-", rotateBy: l["rotate-by"] || "-", problems });
  }
  rows.sort((a, b) => a.name.localeCompare(b.name));
  console.log("| secret | owner | scope | rotate-by | problems |\n|---|---|---|---|---|");
  for (const r of rows) console.log(`| ${r.name} | ${r.owner} | ${r.scope} | ${r.rotateBy} | ${r.problems.join("; ") || "ok"} |`);
  const bad = rows.filter((r) => r.problems.length);
  console.log(`\n${rows.length} secrets, ${bad.length} flagged`);
  process.exit(bad.length ? 1 : 0);
'
