import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { collect } from './src/collect.mjs';
import { entraAccessToken, normalizeEntraEvent } from './src/entra.mjs';
import { oktaAuthHeader } from './src/signin-poller.mjs';
import { buildPayload } from './src/otlp.mjs';
import { handleCollect, handleProcess } from './src/server.mjs';

const SALT = 'test-salt';
const entraRow = { id: 'abc', createdDateTime: '2026-12-11T10:00:00Z', appDisplayName: 'Lab hub', userPrincipalName: 'visitor@example.com', status: { errorCode: 50126, failureReason: 'Invalid username or password' }, location: { countryOrRegion: 'MY' }, ipAddress: '203.0.113.9' };

import { costKpis } from './src/kpis.mjs';

describe('collector', () => {
  it('cost records are dated at the start of their UTC day: never in the future and never older than Grafana accepts', async () => {
    const now = Date.parse('2026-12-11T00:30:00Z');
    const bq = (rows) => ({ jobComplete: true, schema: { fields: Object.keys(rows[0]).map((name) => ({ name })) }, rows: rows.map((r) => ({ f: Object.values(r).map((v) => ({ v })) })) });
    let call = 0;
    const fetchImpl = async (url) => {
      if (url.includes('metadata.google.internal')) return Response.json({ access_token: 't' });
      call++;
      if (call === 1) return Response.json(bq([{ amount: '0.5', currency: 'MYR' }]));
      if (call === 2) return Response.json(bq([{ day: '2026-12-11', service: 'Cloud Run', amount: '0.1', currency: 'MYR' }, { day: '2026-12-08', service: 'Cloud Run', amount: '0.2', currency: 'MYR' }]));
      return Response.json(bq([{ day: '2026-12-10', net_cost: '0.3', tasks: '10', cost_per_task: '0.03' }]));
    };
    const recs = await costKpis({ GCP_PROJECT_ID: 'p' }, fetchImpl, now);
    for (const r of recs) { assert.ok(r.ts <= now, `${r.body.event} is in the future`); assert.ok(r.ts >= now - 6 * 86400000, `${r.body.event} is too old`); }
    assert.deepEqual(recs.map((r) => r.body.event), ['kpi.cost_mtd', 'kpi.daily_cost', 'kpi.daily_cost', 'kpi.cost_per_task']);
  });

  it('normalizes Entra sign-ins without email or IP, with a stable pseudonym', () => {
    const e = normalizeEntraEvent(entraRow, SALT);
    assert.equal(e.outcome, 'failure');
    assert.equal(e.source, 'entra');
    assert.match(e.user, /^u_[0-9a-f]{12}$/);
    assert.doesNotMatch(JSON.stringify(e), /example\.com|203\.0\.113/);
    assert.equal(normalizeEntraEvent({ ...entraRow, status: { errorCode: 0 } }, SALT).outcome, 'success');
    assert.equal(normalizeEntraEvent({ ...entraRow, createdDateTime: 'x' }, SALT), null);
  });

  it('isolates sources: unconfigured sources skip, a failing source does not stop the others, and the heartbeat is complete', async () => {
    const env = { TELEMETRY_PSEUDONYM_SALT: SALT, ENTRA_TENANT_ID: 't', ENTRA_CLIENT_ID: 'c', ENTRA_CLIENT_SECRET: 's' };
    const fetchImpl = async (url) => {
      if (url.includes('login.microsoftonline.com')) return Response.json({ access_token: 'tok' });
      if (url.includes('graph.microsoft.com')) return Response.json({ value: [entraRow] });
      throw new Error('unexpected ' + url);
    };
    const records = await collect(env, fetchImpl, Date.parse('2026-12-11T10:05:00Z'));
    const runs = records.filter((r) => r.body.event === 'collector.run');
    assert.deepEqual(runs.map((r) => `${r.body.source}:${r.body.status}`), ['cloudflare_access:skipped', 'okta:skipped', 'entra:ok', 'billing:skipped', 'servicenow:skipped']);
    assert.equal(records.filter((r) => r.body.event === 'edge.signin').length, 1);
    const failing = await collect({ ...env }, (async () => new Response('no', { status: 500 })));
    assert.equal(failing.find((r) => r.body.source === 'entra').body.status, 'failed');
  });

  it('skips sign-in sources when the pseudonym salt is missing, never emitting raw identities', async () => {
    const records = await collect({ ENTRA_TENANT_ID: 't', ENTRA_CLIENT_ID: 'c', ENTRA_CLIENT_SECRET: 's' }, (async () => { throw new Error('should not fetch'); }));
    assert.ok(records.every((r) => r.body.event === 'collector.run'));
  });

  it('error text never carries tokens', async () => {
    const records = await collect({ TELEMETRY_PSEUDONYM_SALT: SALT, OKTA_ORG_URL: 'https://x.okta.com', OKTA_API_TOKEN: 'secret' }, (async () => { throw new Error('boom SSWS abc123 Bearer zzz'); }));
    const run = records.find((r) => r.body.source === 'okta');
    assert.equal(run.body.status, 'failed');
    assert.doesNotMatch(run.body.error, /abc123|zzz/);
  });

  it('OTLP payload carries one record per event, JSON body, warn severity for failures', () => {
    const p = buildPayload([{ ts: 1700000000000, body: { event: 'edge.signin', outcome: 'failure', source: 'okta' } }, { ts: 1700000001000, body: { event: 'collector.run', status: 'ok', source: 'okta', count: 1 } }]);
    const recs = p.resourceLogs[0].scopeLogs[0].logRecords;
    assert.equal(recs.length, 2);
    assert.equal(recs[0].severityText, 'WARN');
    assert.equal(recs[1].severityText, 'INFO');
    assert.equal(p.resourceLogs[0].resource.attributes[0].value.stringValue, '0trust-collector');
    assert.equal(JSON.parse(recs[0].body.stringValue).event, 'edge.signin');
  });

  it('collect publishes batches of 100, process exports them, and a bad push body is a 400', async () => {
    const records = Array.from({ length: 250 }, (_, i) => ({ ts: i, body: { event: 'x' } }));
    const published = [];
    const out = await handleCollect({ PUBSUB_TOPIC: 'projects/p/topics/t' }, { collect: async () => records, publish: async (_t, m) => { published.push(...m); } });
    assert.deepEqual(out, { records: 250, messages: 3 });
    const data = Buffer.from(JSON.stringify(published[0])).toString('base64');
    assert.equal(await handleProcess({}, { message: { data } }, { exportLogs: async (_e, r) => r.length }), 100);
    await assert.rejects(() => handleProcess({}, {}, {}), (e) => e.status === 400);
    await assert.rejects(() => handleCollect({}, { collect: async () => [] }), /PUBSUB_TOPIC/);
  });
});

describe('entraAccessToken', () => {
  const base = { ENTRA_TENANT_ID: 't', ENTRA_CLIENT_ID: 'c' };
  const calls = [];
  const mk = ({ metadataOk = true, assertionOk = true, secretOk = true } = {}) => async (url, init) => {
    calls.push(url);
    if (url.includes('metadata.google.internal')) return metadataOk ? new Response('google.jwt') : new Response('no', { status: 404 });
    const body = String(init?.body ?? '');
    if (body.includes('client_assertion=google.jwt')) return assertionOk ? Response.json({ access_token: 'via-assertion' }) : new Response('no', { status: 401 });
    if (body.includes('client_secret=s')) return secretOk ? Response.json({ access_token: 'via-secret' }) : new Response('no', { status: 401 });
    throw new Error('unexpected ' + url);
  };

  it('uses the Google ID token as client_assertion when available, without sending the secret', async () => {
    calls.length = 0;
    assert.equal(await entraAccessToken({ ...base, ENTRA_CLIENT_SECRET: 's' }, mk()), 'via-assertion');
    assert.equal(calls.filter((u) => u.includes('login.microsoftonline.com')).length, 1);
  });

  it('falls back to the secret when the metadata server or Entra rejects the assertion', async () => {
    assert.equal(await entraAccessToken({ ...base, ENTRA_CLIENT_SECRET: 's' }, mk({ metadataOk: false })), 'via-secret');
    assert.equal(await entraAccessToken({ ...base, ENTRA_CLIENT_SECRET: 's' }, mk({ assertionOk: false })), 'via-secret');
  });

  it('fails without a fallback secret, and ENTRA_ASSERTION=off skips the assertion path', async () => {
    await assert.rejects(entraAccessToken(base, mk({ assertionOk: false })), /HTTP 401/);
    calls.length = 0;
    assert.equal(await entraAccessToken({ ...base, ENTRA_CLIENT_SECRET: 's', ENTRA_ASSERTION: 'off' }, mk()), 'via-secret');
    assert.equal(calls.some((u) => u.includes('metadata.google.internal')), false);
  });
});

describe('oktaAuthHeader', () => {
  const base = { OKTA_ORG_URL: 'https://x.okta.com', OKTA_CLIENT_ID: '0oa123', OKTA_KMS_KEY_VERSION: 'projects/p/locations/l/keyRings/r/cryptoKeys/k/cryptoKeyVersions/1', OKTA_KMS_KEY_ID: 'v1' };
  const mk = ({ metaOk = true, kmsOk = true, tokenOk = true } = {}) => {
    const calls = [];
    const fetchImpl = async (url, init) => {
      calls.push({ url, init });
      if (url.includes('metadata.google.internal')) return metaOk ? Response.json({ access_token: 'g-tok' }) : new Response('no', { status: 404 });
      if (url.includes(':asymmetricSign')) return kmsOk ? Response.json({ signature: Buffer.from('sig-bytes').toString('base64') }) : new Response('no', { status: 403 });
      if (url.endsWith('/oauth2/v1/token')) {
        const body = String(init?.body ?? '');
        assert.match(body, /scope=okta\.logs\.read/);
        assert.match(body, /client_assertion_type=urn%3Aietf%3Aparams%3Aoauth%3Aclient-assertion-type%3Ajwt-bearer/);
        const assertion = new URLSearchParams(body).get('client_assertion');
        const [h, p] = assertion.split('.').slice(0, 2).map((s) => JSON.parse(Buffer.from(s, 'base64url').toString('utf8')));
        assert.deepEqual(h, { alg: 'RS256', typ: 'JWT', kid: 'v1' });
        assert.equal(p.iss, '0oa123');
        assert.equal(p.sub, '0oa123');
        assert.equal(p.aud, 'https://x.okta.com/oauth2/v1/token');
        return tokenOk ? Response.json({ access_token: 'okta-bearer' }) : new Response('no', { status: 401 });
      }
      throw new Error('unexpected ' + url);
    };
    return { calls, fetchImpl };
  };

  it('signs a client_assertion via Cloud KMS and exchanges it for an Okta Bearer token', async () => {
    const { calls, fetchImpl } = mk();
    assert.equal(await oktaAuthHeader({ ...base, OKTA_API_TOKEN: 'ssws-fallback' }, fetchImpl, 1_700_000_000_000), 'Bearer okta-bearer');
    assert.equal(calls.some((c) => c.url.includes(':asymmetricSign')), true);
  });

  it('falls back to SSWS OKTA_API_TOKEN when KMS or Okta token exchange fails', async () => {
    assert.equal(await oktaAuthHeader({ ...base, OKTA_API_TOKEN: 'ssws-fallback' }, mk({ kmsOk: false }).fetchImpl), 'SSWS ssws-fallback');
    assert.equal(await oktaAuthHeader({ ...base, OKTA_API_TOKEN: 'ssws-fallback' }, mk({ tokenOk: false }).fetchImpl), 'SSWS ssws-fallback');
  });

  it('fails without fallback token and honors OKTA_ASSERTION=off', async () => {
    await assert.rejects(oktaAuthHeader(base, mk({ tokenOk: false }).fetchImpl), /Okta token HTTP 401/);
    const { calls, fetchImpl } = mk();
    assert.equal(await oktaAuthHeader({ ...base, OKTA_API_TOKEN: 'ssws-fallback', OKTA_ASSERTION: 'off' }, fetchImpl), 'SSWS ssws-fallback');
    assert.equal(calls.length, 0);
  });
});
