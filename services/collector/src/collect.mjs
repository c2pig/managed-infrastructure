import { pollAccess, pollOkta } from './signin-poller.mjs';
import { pollEntra } from './entra.mjs';
import { costKpis, servicenowKpi } from './kpis.mjs';

const signinRecord = (e) => ({ ts: e.ts, body: { event: 'edge.signin', event_id: e.event_id, source: e.source, app: e.app, idp: e.idp, action: e.action, outcome: e.outcome, reason: e.reason, country: e.country, user: e.user } });

/**
 * One collection pass. Every source is isolated: a failing or unconfigured source is reported in its own collector.run record and
 * never stops the others. Returns the records to publish. Overlapping windows are safe: identical records dedupe in Loki.
 */
export async function collect(env, fetchImpl = fetch, now = Date.now()) {
  const windowMs = (Number(env.POLL_WINDOW_MINUTES) || 20) * 60_000;
  const since = new Date(now - windowMs).toISOString(), until = new Date(now).toISOString();
  const records = [];
  const run = (source, status, count, error) => records.push({ ts: now, body: { event: 'collector.run', source, status, count, ...(error ? { error } : {}) } });
  const clean = (err) => (err instanceof Error ? err.message : String(err)).replace(/Bearer\s+\S+|SSWS\s+\S+|Basic\s+\S+/g, '***').slice(0, 200);

  const sources = [
    ['cloudflare_access', Boolean(env.CF_ACCOUNT_ID && env.CF_ACCESS_AUDIT_TOKEN), true, async () => (await pollAccess(env, since, until, fetchImpl)).map(signinRecord)],
    ['okta', Boolean(env.OKTA_ORG_URL && env.OKTA_API_TOKEN), true, async () => (await pollOkta(env, since, until, fetchImpl)).map(signinRecord)],
    ['entra', Boolean(env.ENTRA_TENANT_ID && env.ENTRA_CLIENT_ID && (env.ENTRA_CLIENT_SECRET || env.ENTRA_ASSERTION === 'on')), true, async () => (await pollEntra(env, since, fetchImpl)).map(signinRecord)],
    ['billing', Boolean(env.GCP_PROJECT_ID), false, () => costKpis(env, fetchImpl, now)],
    ['servicenow', Boolean(env.SERVICENOW_READER_CREDENTIALS && env.SERVICENOW_INSTANCE_URL && env.GCP_PROJECT_ID), false, () => servicenowKpi(env, fetchImpl, now)]
  ];
  for (const [name, configured, needsSalt, pull] of sources) {
    if (needsSalt && !env.TELEMETRY_PSEUDONYM_SALT) { run(name, 'skipped', 0, 'TELEMETRY_PSEUDONYM_SALT is not set'); continue; }
    if (!configured) { run(name, 'skipped', 0, 'credentials not configured'); continue; }
    try { const got = await pull(); records.push(...got); run(name, 'ok', got.length); }
    catch (err) { run(name, 'failed', 0, clean(err)); }
  }
  return records;
}
