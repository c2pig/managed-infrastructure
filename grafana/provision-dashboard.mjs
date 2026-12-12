#!/usr/bin/env node
/**
 * Provision the 0trust.dev Zero Trust Observability dashboard in Grafana Cloud. The dashboard stays private unless you pass
 * --public, which creates or enables its read-only public link (anyone with the link can read the panels, audit log stream included).
 * The upload overwrites the dashboard: a panel added in the Grafana UI is lost unless it is also in the JSON file.
 *
 * Required environment variables:
 *   GRAFANA_URL      e.g. https://c2pig.grafana.net
 *   GRAFANA_SA_TOKEN Grafana Service Account token with dashboards:write (plus public-dashboards:write for --public)
 */
import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const dashboardPath = resolve(__dirname, 'dashboard-zero-trust-observability.json');

// Grafana Cloud has several Loki datasources (alert state history, usage insights, logs) and may list the logs one last.
function pickLogsDatasource(datasources) {
  const loki = datasources.filter((ds) => ds?.type === 'loki');
  return loki.find((ds) => ds.uid === 'grafanacloud-logs')
    || loki.find((ds) => ds.name?.endsWith('-logs'))
    || loki.find((ds) => !/alert-state-history|usage-insights/.test(`${ds.uid} ${ds.name}`));
}

async function resolveDatasourceUids({ grafanaUrl, headers, fetchImpl }) {
  const fallback = {
    lokiUid: 'grafanacloud-logs',
    tempoUid: 'grafanacloud-traces',
    tempoName: 'grafanacloud-traces'
  };

  try {
    const res = await fetchImpl(`${grafanaUrl}/api/datasources`, { method: 'GET', headers });
    if (!res.ok) {
      console.warn(`Could not list datasources (${res.status}); using default UIDs.`);
      return fallback;
    }
    const datasources = await res.json();
    if (!Array.isArray(datasources)) return fallback;

    const lokiDs = pickLogsDatasource(datasources);
    const tempoDs = datasources.find((ds) => ds?.type === 'tempo');

    return {
      lokiUid: lokiDs?.uid || fallback.lokiUid,
      tempoUid: tempoDs?.uid || fallback.tempoUid,
      tempoName: tempoDs?.name || fallback.tempoName
    };
  } catch (err) {
    console.warn(`Datasource lookup failed (${err?.message || err}); using default UIDs.`);
    return fallback;
  }
}

function applyDatasourceUids(dash, { lokiUid, tempoUid, tempoName }) {
  for (const panel of dash.panels || []) {
    if (panel?.datasource?.type === 'loki') {
      panel.datasource.uid = lokiUid;
    }
    if (panel?.datasource?.type === 'tempo') {
      panel.datasource.uid = tempoUid;
    }
    for (const link of panel?.fieldConfig?.defaults?.links || []) {
      if (link?.internal?.datasourceUid) {
        link.internal.datasourceUid = tempoUid;
        link.internal.datasourceName = tempoName;
      }
    }
  }
}

export async function provision({ url: grafanaUrl, token, publish = false, fetchImpl = fetch, log = console.log }) {
  const headers = { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` };
  const dashboard = JSON.parse(readFileSync(dashboardPath, 'utf8'));
  const dsUids = await resolveDatasourceUids({ grafanaUrl, headers, fetchImpl });
  applyDatasourceUids(dashboard, dsUids);
  log(`Resolved datasources: loki=${dsUids.lokiUid}, tempo=${dsUids.tempoUid}`);

  const upsertRes = await fetchImpl(`${grafanaUrl}/api/dashboards/db`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      dashboard,
      overwrite: true,
      message: 'Provision 0trust.dev Zero Trust Live Observability dashboard'
    })
  });

  if (!upsertRes.ok) {
    throw new Error(`Failed to upsert dashboard (${upsertRes.status}): ${await upsertRes.text()}`);
  }

  const upsertData = await upsertRes.json();
  const uid = upsertData.uid || dashboard.uid;
  log(`Dashboard provisioned: uid=${uid}, url=${grafanaUrl}${upsertData.url || ''}`);

  if (!publish) {
    log('Public link not touched (pass --public to create or enable it).');
    return;
  }

  const pubEndpoint = `${grafanaUrl}/api/dashboards/uid/${encodeURIComponent(uid)}/public-dashboards`;
  const desiredPubConfig = {
    isEnabled: true,
    timeSelectionEnabled: true,
    annotationsEnabled: false
  };

  const existingPubRes = await fetchImpl(pubEndpoint, { method: 'GET', headers });
  let pubRes;
  if (existingPubRes.ok) {
    const existingPub = await existingPubRes.json();
    const patchUrl = existingPub?.uid
      ? `${pubEndpoint}/${encodeURIComponent(existingPub.uid)}`
      : pubEndpoint;
    pubRes = await fetchImpl(patchUrl, {
      method: 'PATCH',
      headers,
      body: JSON.stringify(desiredPubConfig)
    });
  } else if (existingPubRes.status === 404) {
    pubRes = await fetchImpl(pubEndpoint, {
      method: 'POST',
      headers,
      body: JSON.stringify(desiredPubConfig)
    });
  } else {
    throw new Error(`Failed to check public dashboard (${existingPubRes.status}): ${await existingPubRes.text()}`);
  }

  if (!pubRes.ok) {
    throw new Error(`Failed to enable public dashboard (${pubRes.status}): ${await pubRes.text()}`);
  }

  const pubData = await pubRes.json();
  if (pubData.accessToken) {
    log(`Public Dashboard URL: ${grafanaUrl}/public-dashboards/${pubData.accessToken}`);
  } else {
    log(`Public Dashboard enabled: ${JSON.stringify(pubData)}`);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const url = (process.env.GRAFANA_URL || '').trim().replace(/\/+$/, '');
  const token = (process.env.GRAFANA_SA_TOKEN || '').trim();
  if (!url || !token) {
    console.error('Error: GRAFANA_URL and GRAFANA_SA_TOKEN environment variables are required.');
    process.exit(1);
  }
  provision({ url, token, publish: process.argv.includes('--public') }).catch((err) => {
    console.error('Error provisioning Grafana dashboard:', err?.message || err);
    process.exit(1);
  });
}
