/** Google API calls from Cloud Run with the service's own identity. No client libraries: the metadata server token and REST. */
const METADATA = 'http://metadata.google.internal/computeMetadata/v1';

export async function accessToken(fetchImpl = fetch) {
  const res = await fetchImpl(`${METADATA}/instance/service-accounts/default/token`, { headers: { 'Metadata-Flavor': 'Google' } });
  if (!res.ok) throw new Error(`metadata token HTTP ${res.status}`);
  return (await res.json()).access_token;
}

/** Publish JSON messages to a Pub/Sub topic ("projects/p/topics/t"). */
export async function publish(topic, messages, fetchImpl = fetch, token) {
  if (!messages.length) return 0;
  const t = token ?? (await accessToken(fetchImpl));
  const res = await fetchImpl(`https://pubsub.googleapis.com/v1/${topic}:publish`, {
    method: 'POST', headers: { Authorization: `Bearer ${t}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ messages: messages.map((m) => ({ data: Buffer.from(JSON.stringify(m)).toString('base64') })) })
  });
  if (!res.ok) throw new Error(`pubsub publish HTTP ${res.status}`);
  return messages.length;
}

/** Run a standard-SQL BigQuery query and return rows as plain objects. */
export async function bqQuery(project, sql, fetchImpl = fetch, token) {
  const t = token ?? (await accessToken(fetchImpl));
  const res = await fetchImpl(`https://bigquery.googleapis.com/bigquery/v2/projects/${project}/queries`, {
    method: 'POST', headers: { Authorization: `Bearer ${t}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ query: sql, useLegacySql: false, timeoutMs: 20000, maxResults: 1000 })
  });
  if (!res.ok) throw new Error(`bigquery HTTP ${res.status}`);
  const body = await res.json();
  if (body.jobComplete === false) throw new Error('bigquery job did not complete in time');
  const names = (body.schema?.fields ?? []).map((f) => f.name);
  return (body.rows ?? []).map((r) => Object.fromEntries(r.f.map((c, i) => [names[i], c.v])));
}

/** Sign a base64 SHA-256 digest using an asymmetric Cloud KMS key version; returns base64 signature. */
export async function kmsSignSha256(keyVersion, digestBase64, fetchImpl = fetch, token) {
  const t = token ?? (await accessToken(fetchImpl));
  const res = await fetchImpl(`https://cloudkms.googleapis.com/v1/${keyVersion}:asymmetricSign`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${t}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ digest: { sha256: digestBase64 } })
  });
  if (!res.ok) throw new Error(`kms asymmetricSign HTTP ${res.status}`);
  return (await res.json()).signature;
}
