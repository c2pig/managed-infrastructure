#!/usr/bin/env node
/**
 * Sign-in log poller (J09 phase 1b). Reads Cloudflare Access authentication logs and the Okta System Log, replaces every email with a
 * salted pseudonym, drops IP addresses, and writes one OTLP log record per sign-in event to Grafana Cloud (Loki).
 * Logpush is an Enterprise feature, so this polls the two APIs instead (both work on free plans).
 *
 * Environment (a source with missing settings is skipped with a notice, never a failure):
 *   TELEMETRY_PSEUDONYM_SALT              required for any source
 *   OTLP_ENDPOINT, OTLP_AUTH_HEADER       Grafana OTLP gateway (required)
 *   CF_ACCOUNT_ID, CF_ACCESS_AUDIT_TOKEN  Access source (token needs "Access: Audit Logs Read")
 *   OKTA_ORG_URL                          Okta org base URL
 *   OKTA_CLIENT_ID, OKTA_KMS_KEY_VERSION  Okta OAuth API Service (private_key_jwt via Cloud KMS)
 *   OKTA_API_TOKEN                        Okta SSWS fallback token (read-only)
 *   POLL_WINDOW_MINUTES                   default 20; runs overlap on purpose, repeated records carry the same timestamp and body so Loki drops them
 * Output: one `edge.signin` record per event plus one `edge.signin_poller.run` health record per source and run.
 */
import { createHash, createHmac, randomUUID } from 'node:crypto';
import { kmsSignSha256 } from './google.mjs';

export function pseudonym(salt, identity) {
  if (!identity) return 'u_anonymous';
  return `u_${createHmac('sha256', salt).update(String(identity).trim().toLowerCase()).digest('hex').slice(0, 12)}`;
}

/** Cloudflare Access authentication log row -> normalized event. No email, no IP. */
export function normalizeAccessEvent(row, salt) {
  const ts = Date.parse(row.created_at);
  if (!Number.isFinite(ts)) return null;
  return {
    event_id: `access:${row.ray_id ?? ''}:${row.created_at}`,
    ts,
    source: 'cloudflare_access',
    app: row.app_domain ?? row.app_uid ?? 'unknown',
    idp: row.connection ?? 'unknown',
    action: row.action ?? 'login',
    outcome: row.allowed === true ? 'success' : 'failure',
    country: undefined,
    user: pseudonym(salt, row.user_email)
  };
}

const OKTA_FAIL = /FAILURE|DENY|CHALLENGE/i;
/** Okta System Log event -> normalized event. No email, no IP; keeps the country Okta resolved. */
export function normalizeOktaEvent(ev, salt) {
  const ts = Date.parse(ev.published);
  if (!Number.isFinite(ts)) return null;
  const result = ev.outcome?.result ?? 'UNKNOWN';
  return {
    event_id: `okta:${ev.uuid}`,
    ts,
    source: 'okta',
    app: ev.target?.find((t) => t.type === 'AppInstance')?.displayName ?? 'okta',
    idp: 'okta',
    action: ev.eventType,
    outcome: OKTA_FAIL.test(result) ? 'failure' : result === 'SUCCESS' || result === 'ALLOW' ? 'success' : 'unknown',
    reason: ev.outcome?.reason ? String(ev.outcome.reason).slice(0, 120) : undefined,
    country: ev.client?.geographicalContext?.country,
    user: pseudonym(salt, ev.actor?.alternateId)
  };
}

const sevFor = (e) => (e.outcome === 'failure' ? [13, 'WARN'] : [9, 'INFO']);
const attr = (key, v) => ({ key, value: typeof v === 'boolean' ? { boolValue: v } : Number.isInteger(v) ? { intValue: v } : { stringValue: String(v) } });

export function buildLogsPayload(events, runMeta = []) {
  const record = (name, ts, body, attrs, sev) => ({
    timeUnixNano: `${ts}000000`, observedTimeUnixNano: `${ts}000000`, severityNumber: sev[0], severityText: sev[1],
    body: { stringValue: JSON.stringify(body) }, attributes: [attr('event.name', name), attr('0trust.layer', 'edge'), ...Object.entries(attrs).filter(([, v]) => v !== undefined).map(([k, v]) => attr(k, v))]
  });
  const logRecords = [
    ...events.map((e) => record('edge.signin', e.ts, { event_id: e.event_id, source: e.source, app: e.app, idp: e.idp, action: e.action, outcome: e.outcome, country: e.country, user: e.user },
      { '0trust.source': e.source, '0trust.app': e.app, '0trust.idp': e.idp, '0trust.outcome': e.outcome, '0trust.action': e.action, 'geo.country': e.country, 'enduser.pseudo_id': e.user, '0trust.reason': e.reason }, sevFor(e))),
    ...runMeta.map((m) => record('edge.signin_poller.run', m.ts, m, { '0trust.source': m.source, '0trust.status': m.status, '0trust.count': m.count }, m.status === 'ok' ? [9, 'INFO'] : m.status === 'skipped' ? [13, 'WARN'] : [17, 'ERROR']))
  ];
  return { resourceLogs: [{ resource: { attributes: [attr('service.name', '0trust-signin-poller'), attr('deployment.environment', 'production')] }, scopeLogs: [{ scope: { name: '0trust.edge.signin', version: '1.0.0' }, logRecords }] }] };
}

async function getJson(fetchImpl, url, headers) {
  const res = await fetchImpl(url, { headers });
  if (!res.ok) throw new Error(`HTTP ${res.status} from ${new URL(url).host}`);
  return { body: await res.json(), link: res.headers.get('link') };
}

export async function pollAccess(env, sinceIso, untilIso, fetchImpl = fetch) {
  const url = `https://api.cloudflare.com/client/v4/accounts/${env.CF_ACCOUNT_ID}/access/logs/access_requests?${new URLSearchParams({ since: sinceIso, until: untilIso, limit: '1000', direction: 'asc' })}`;
  const { body } = await getJson(fetchImpl, url, { Authorization: `Bearer ${env.CF_ACCESS_AUDIT_TOKEN}` });
  if (body.success === false) throw new Error('Cloudflare API reported failure');
  return (body.result ?? []).map((r) => normalizeAccessEvent(r, env.TELEMETRY_PSEUDONYM_SALT)).filter(Boolean);
}

const b64u = (v) => Buffer.from(v).toString('base64url');

/**
 * Okta OAuth API Service token via Cloud KMS RS256 private_key_jwt (scope okta.logs.read).
 */
export async function oktaAccessToken(env, fetchImpl = fetch, now = Date.now()) {
  const base = env.OKTA_ORG_URL.replace(/\/+$/, '');
  const tokenEndpoint = `${base}/oauth2/v1/token`;
  const iat = Math.floor(now / 1000);
  const header = { alg: 'RS256', typ: 'JWT', ...(env.OKTA_KMS_KEY_ID ? { kid: env.OKTA_KMS_KEY_ID } : {}) };
  const payload = { iss: env.OKTA_CLIENT_ID, sub: env.OKTA_CLIENT_ID, aud: tokenEndpoint, iat, exp: iat + 300, jti: randomUUID() };
  const signingInput = `${b64u(JSON.stringify(header))}.${b64u(JSON.stringify(payload))}`;
  const digestBase64 = createHash('sha256').update(signingInput).digest('base64');
  const sigBase64 = await kmsSignSha256(env.OKTA_KMS_KEY_VERSION, digestBase64, fetchImpl);
  const assertion = `${signingInput}.${Buffer.from(sigBase64, 'base64').toString('base64url')}`;
  const res = await fetchImpl(tokenEndpoint, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Accept: 'application/json' },
    body: new URLSearchParams({
      grant_type: 'client_credentials',
      scope: 'okta.logs.read',
      client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer',
      client_assertion: assertion
    })
  });
  if (!res.ok) throw new Error(`Okta token HTTP ${res.status}`);
  return (await res.json()).access_token;
}

/** Prefers Cloud KMS private_key_jwt; falls back to SSWS OKTA_API_TOKEN when configured. */
export async function oktaAuthHeader(env, fetchImpl = fetch, now = Date.now()) {
  if (env.OKTA_ASSERTION !== 'off' && env.OKTA_CLIENT_ID && env.OKTA_KMS_KEY_VERSION) {
    try {
      return `Bearer ${await oktaAccessToken(env, fetchImpl, now)}`;
    } catch (err) {
      if (!env.OKTA_API_TOKEN) throw err;
    }
  }
  if (!env.OKTA_API_TOKEN) throw new Error('Okta credential not configured');
  return `SSWS ${env.OKTA_API_TOKEN}`;
}

export const isOktaConfigured = (env) => Boolean(env.OKTA_ORG_URL && (env.OKTA_API_TOKEN || (env.OKTA_ASSERTION !== 'off' && env.OKTA_CLIENT_ID && env.OKTA_KMS_KEY_VERSION)));

const OKTA_FILTER = ['user.session.start', 'user.authentication.sso', 'user.authentication.auth_via_mfa', 'user.account.lock', 'policy.evaluate_sign_on'].map((t) => `eventType eq "${t}"`).join(' or ');
export async function pollOkta(env, sinceIso, untilIso, fetchImpl = fetch, maxPages = 5) {
  const base = env.OKTA_ORG_URL.replace(/\/+$/, '');
  const auth = await oktaAuthHeader(env, fetchImpl);
  let url = `${base}/api/v1/logs?${new URLSearchParams({ since: sinceIso, until: untilIso, limit: '1000', sortOrder: 'ASCENDING', filter: OKTA_FILTER })}`;
  const out = [];
  for (let page = 0; url && page < maxPages; page++) {
    const { body, link } = await getJson(fetchImpl, url, { Authorization: auth, Accept: 'application/json' });
    out.push(...body.map((e) => normalizeOktaEvent(e, env.TELEMETRY_PSEUDONYM_SALT)).filter(Boolean));
    url = /<([^>]+)>;\s*rel="next"/.exec(link ?? '')?.[1] ?? null;
  }
  return out;
}

export async function run(env, fetchImpl = fetch, now = Date.now()) {
  const windowMs = (Number(env.POLL_WINDOW_MINUTES) || 20) * 60_000;
  const since = new Date(now - windowMs).toISOString(), until = new Date(now).toISOString();
  const events = [], meta = [];
  const note = (source, status, count, detail) => meta.push({ ts: now, source, status, count, ...(detail ? { detail } : {}) });
  if (!env.OTLP_ENDPOINT || !env.OTLP_AUTH_HEADER) throw new Error('OTLP_ENDPOINT and OTLP_AUTH_HEADER are required');

  const sources = [
    ['cloudflare_access', Boolean(env.CF_ACCOUNT_ID && env.CF_ACCESS_AUDIT_TOKEN), () => pollAccess(env, since, until, fetchImpl)],
    ['okta', isOktaConfigured(env), () => pollOkta(env, since, until, fetchImpl)]
  ];
  for (const [name, configured, poll] of sources) {
    if (!env.TELEMETRY_PSEUDONYM_SALT) { note(name, 'skipped', 0, 'TELEMETRY_PSEUDONYM_SALT is not set'); continue; }
    if (!configured) { note(name, 'skipped', 0, 'credentials not configured'); continue; }
    try { const got = await poll(); events.push(...got); note(name, 'ok', got.length); }
    catch (err) { note(name, 'error', 0, err instanceof Error ? err.message.replace(/Bearer\s+\S+|SSWS\s+\S+/g, '***') : 'error'); }
  }

  const res = await fetchImpl(`${env.OTLP_ENDPOINT.replace(/\/+$/, '')}/v1/logs`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: env.OTLP_AUTH_HEADER }, body: JSON.stringify(buildLogsPayload(events, meta))
  });
  if (!res.ok) throw new Error(`OTLP export failed: HTTP ${res.status}`);
  return { events: events.length, meta };
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  run(process.env).then(({ events, meta }) => {
    for (const m of meta) console.log(`${m.source}: ${m.status}${m.detail ? ` (${m.detail})` : ''}, ${m.count} events`);
    console.log(`exported ${events} sign-in events`);
    if (meta.some((m) => m.status === 'error')) process.exitCode = 1;
  }).catch((err) => { console.error(err instanceof Error ? err.message : err); process.exit(1); });
}
