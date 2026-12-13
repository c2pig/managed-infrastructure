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

export async function pollEntra(env, sinceIso, fetchImpl = fetch, maxPages = 5) {
  const tokenRes = await fetchImpl(`https://login.microsoftonline.com/${encodeURIComponent(env.ENTRA_TENANT_ID)}/oauth2/v2.0/token`, {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: env.ENTRA_CLIENT_ID, client_secret: env.ENTRA_CLIENT_SECRET, scope: 'https://graph.microsoft.com/.default', grant_type: 'client_credentials' })
  });
  if (!tokenRes.ok) throw new Error(`Entra token HTTP ${tokenRes.status}`);
  const { access_token: token } = await tokenRes.json();
  let url = `https://graph.microsoft.com/v1.0/auditLogs/signIns?${new URLSearchParams({ $filter: `createdDateTime ge ${sinceIso}`, $top: '500', $orderby: 'createdDateTime asc' })}`;
  const out = [];
  for (let page = 0; url && page < maxPages; page++) {
    const body = await getJson(fetchImpl, url, { Authorization: `Bearer ${token}` });
    out.push(...(body.value ?? []).map((r) => normalizeEntraEvent(r, env.TELEMETRY_PSEUDONYM_SALT)).filter(Boolean));
    url = body['@odata.nextLink'] ?? null;
  }
  return out;
}
