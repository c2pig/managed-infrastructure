import { pseudonym } from './signin-poller.mjs';

/** Entra sign-in log row -> the same normalized shape as the Access and Okta events. No email, no IP. */
export function normalizeEntraEvent(row, salt) {
  const ts = Date.parse(row.createdDateTime);
  if (!Number.isFinite(ts)) return null;
  const code = row.status?.errorCode;
  return {
    event_id: `entra:${row.id}`,
    ts,
    source: 'entra',
    app: row.appDisplayName ?? 'unknown',
    idp: 'entra',
    action: row.isInteractive === false ? 'signin.noninteractive' : 'signin',
    outcome: code === 0 ? 'success' : code === undefined ? 'unknown' : 'failure',
    reason: row.status?.failureReason ? String(row.status.failureReason).slice(0, 120) : undefined,
    country: row.location?.countryOrRegion || undefined,
    user: pseudonym(salt, row.userPrincipalName)
  };
}

async function getJson(fetchImpl, url, headers) {
  const res = await fetchImpl(url, { headers });
  if (!res.ok) throw new Error(`HTTP ${res.status} from ${new URL(url).host}`);
  return res.json();
}

const METADATA_IDENTITY = 'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity';
const EXCHANGE_AUDIENCE = 'api://AzureADTokenExchange';

/** Google ID token for the service account this runs as (Cloud Run metadata server). */
async function metadataIdToken(fetchImpl) {
  const url = `${METADATA_IDENTITY}?${new URLSearchParams({ audience: EXCHANGE_AUDIENCE, format: 'full' })}`;
  const res = await fetchImpl(url, { headers: { 'Metadata-Flavor': 'Google' }, signal: AbortSignal.timeout(2000) });
  if (!res.ok) throw new Error(`metadata HTTP ${res.status}`);
  return (await res.text()).trim();
}

async function requestToken(env, fetchImpl, credential) {
  return fetchImpl(`https://login.microsoftonline.com/${encodeURIComponent(env.ENTRA_TENANT_ID)}/oauth2/v2.0/token`, {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: env.ENTRA_CLIENT_ID, scope: 'https://graph.microsoft.com/.default', grant_type: 'client_credentials', ...credential })
  });
}

/**
 * Graph app token. Prefers a federated credential (Google ID token as client_assertion, no stored secret);
 * falls back to ENTRA_CLIENT_SECRET when the assertion path fails and a secret is still configured.
 */
export async function entraAccessToken(env, fetchImpl = fetch) {
  if (env.ENTRA_ASSERTION !== 'off') {
    try {
      const assertion = await metadataIdToken(fetchImpl);
      const res = await requestToken(env, fetchImpl, { client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer', client_assertion: assertion });
      if (res.ok) return (await res.json()).access_token;
      if (!env.ENTRA_CLIENT_SECRET) throw new Error(`Entra token (assertion) HTTP ${res.status}`);
    } catch (err) {
      if (!env.ENTRA_CLIENT_SECRET) throw err;
    }
  }
  if (!env.ENTRA_CLIENT_SECRET) throw new Error('Entra credential not configured');
  const res = await requestToken(env, fetchImpl, { client_secret: env.ENTRA_CLIENT_SECRET });
  if (!res.ok) throw new Error(`Entra token HTTP ${res.status}`);
  return (await res.json()).access_token;
}

export async function pollEntra(env, sinceIso, fetchImpl = fetch, maxPages = 5) {
  const token = await entraAccessToken(env, fetchImpl);
  let url = `https://graph.microsoft.com/v1.0/auditLogs/signIns?${new URLSearchParams({ $filter: `createdDateTime ge ${sinceIso}`, $top: '500', $orderby: 'createdDateTime asc' })}`;
  const out = [];
  for (let page = 0; url && page < maxPages; page++) {
    const body = await getJson(fetchImpl, url, { Authorization: `Bearer ${token}` });
    out.push(...(body.value ?? []).map((r) => normalizeEntraEvent(r, env.TELEMETRY_PSEUDONYM_SALT)).filter(Boolean));
    url = body['@odata.nextLink'] ?? null;
  }
  return out;
}
