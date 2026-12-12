#!/usr/bin/env node
/**
 * Provision the role dashboards and alert rules (infra/grafana/roleDashboards.mjs) in Grafana Cloud. Not public: unlike the
 * demo observability dashboard, these are for the signed-in team only.
 *   GRAFANA_URL, GRAFANA_SA_TOKEN (Editor service account token)
 *   --dry-run   print what would be sent and change nothing
 */
import { buildAlertRules, buildDashboards } from './roleDashboards.mjs';
import { buildTopologyDashboard } from './topologyDashboard.mjs';
import { buildAgentContentDashboard, buildWorkbenchDashboards } from './workbenchDashboards.mjs';

const FOLDER_UID = '0trust-roles';
const FOLDER_TITLE = '0trust roles';
const WB_FOLDER_UID = '0trust-workbenches';
const WB_FOLDER_TITLE = '0trust workbenches';
const PRIVATE_FOLDER_UID = '0trust-private';
const PRIVATE_FOLDER_TITLE = '0trust private (admin only)';

export async function provision({ url, token, dryRun = false, fetchImpl = fetch, log = console.log }) {
  const headers = { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` };
  const call = async (method, path, body) => {
    if (dryRun && method !== 'GET') { log(`[dry-run] ${method} ${path}`); return { status: 200, body: {} }; }
    const res = await fetchImpl(`${url}${path}`, { method, headers, body: body ? JSON.stringify(body) : undefined });
    const text = await res.text();
    return { status: res.status, body: text ? (() => { try { return JSON.parse(text); } catch { return text; } })() : {} };
  };

  const ensureFolder = async (uid, title) => {
    const folder = await call('GET', `/api/folders/${uid}`);
    if (folder.status === 404) {
      const made = await call('POST', '/api/folders', { uid, title });
      if (made.status >= 300) throw new Error(`create folder failed (${made.status})`);
    } else if (folder.status >= 300) throw new Error(`read folder failed (${folder.status}); check the token role`);
  };
  await ensureFolder(FOLDER_UID, FOLDER_TITLE);
  await ensureFolder(WB_FOLDER_UID, WB_FOLDER_TITLE);
  await ensureFolder(PRIVATE_FOLDER_UID, PRIVATE_FOLDER_TITLE);
  // Best effort: an empty permission list removes the default Viewer and Editor access, leaving admins only.
  const locked = await call('POST', `/api/folders/${PRIVATE_FOLDER_UID}/permissions`, { items: [] });
  log(`private folder permissions: ${locked.status < 300 ? 'admin only' : `not changed (${locked.status})`}`);

  const urls = [];
  const all = [...buildDashboards().map((d) => [d, FOLDER_UID]), ...buildWorkbenchDashboards().map((d) => [d, WB_FOLDER_UID]), [buildTopologyDashboard(), WB_FOLDER_UID], [buildAgentContentDashboard(), PRIVATE_FOLDER_UID]];
  for (const [d, folderUid] of all) {
    const r = await call('POST', '/api/dashboards/db', { dashboard: d, folderUid, overwrite: true, message: 'Provision dashboard (J09)' });
    if (r.status >= 300) throw new Error(`dashboard ${d.uid} failed (${r.status}): ${JSON.stringify(r.body).slice(0, 300)}`);
    urls.push(`${url}${r.body.url ?? `/d/${d.uid}`}`);
    log(`dashboard ${d.uid}: ok`);
  }
  for (const rule of buildAlertRules(FOLDER_UID)) {
    const exists = await call('GET', `/api/v1/provisioning/alert-rules/${rule.uid}`);
    const r = exists.status === 200 ? await call('PUT', `/api/v1/provisioning/alert-rules/${rule.uid}`, rule) : await call('POST', '/api/v1/provisioning/alert-rules', rule);
    if (r.status >= 300) throw new Error(`alert ${rule.uid} failed (${r.status}): ${JSON.stringify(r.body).slice(0, 300)}`);
    log(`alert ${rule.uid}: ok`);
  }
  return urls;
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const url = (process.env.GRAFANA_URL || '').trim().replace(/\/+$/, '');
  const token = (process.env.GRAFANA_SA_TOKEN || '').trim();
  if (!url || !token) { console.error('GRAFANA_URL and GRAFANA_SA_TOKEN are required.'); process.exit(1); }
  provision({ url, token, dryRun: process.argv.includes('--dry-run') }).then((urls) => urls.forEach((u) => console.log(u))).catch((e) => { console.error(e.message); process.exit(1); });
}
