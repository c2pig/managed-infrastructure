#!/usr/bin/env node
/**
 * Writes the generated Grafana objects as JSON for the Terraform stack (stacks/envs/prod/grafana).
 *   node grafana/emit-json.mjs <outDir>
 * Files: dashboards/<folder>/<uid>.json and alert-rules/<uid>.json
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { buildAlertRules, buildDashboards } from './roleDashboards.mjs';
import { buildTopologyDashboard } from './topologyDashboard.mjs';
import { buildAgentContentDashboard, buildWorkbenchDashboards } from './workbenchDashboards.mjs';

export const FOLDERS = {
  roles: { uid: '0trust-roles', title: '0trust roles' },
  workbenches: { uid: '0trust-workbenches', title: '0trust workbenches' },
  private: { uid: '0trust-private', title: '0trust private (admin only)' },
};

export function buildAll() {
  return {
    folders: FOLDERS,
    dashboards: [
      ...buildDashboards().map((d) => ({ folder: 'roles', d })),
      ...buildWorkbenchDashboards().map((d) => ({ folder: 'workbenches', d })),
      { folder: 'workbenches', d: buildTopologyDashboard() },
      { folder: 'private', d: buildAgentContentDashboard() },
    ],
    alertRules: buildAlertRules(FOLDERS.roles.uid),
  };
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const out = process.argv[2];
  if (!out) { console.error('usage: emit-json.mjs <outDir>'); process.exit(1); }
  const { dashboards, alertRules } = buildAll();
  for (const { folder, d } of dashboards) {
    mkdirSync(join(out, 'dashboards', folder), { recursive: true });
    writeFileSync(join(out, 'dashboards', folder, `${d.uid}.json`), JSON.stringify(d, null, 2));
  }
  mkdirSync(join(out, 'alert-rules'), { recursive: true });
  for (const r of alertRules) writeFileSync(join(out, 'alert-rules', `${r.uid}.json`), JSON.stringify(r, null, 2));
  console.log(`wrote ${dashboards.length} dashboards and ${alertRules.length} alert rules to ${out}`);
}
