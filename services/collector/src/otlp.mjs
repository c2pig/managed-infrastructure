const attr = (key, v) => ({ key, value: typeof v === 'boolean' ? { boolValue: v } : Number.isInteger(v) ? { intValue: v } : { stringValue: String(v) } });
const BAD = /^(failure|error|failed)$/;

/** Records are { ts, body } where body.event names the record (edge.signin, collector.run, kpi.*). One OTLP log record each. */
export function buildPayload(records) {
  const logRecords = records.map(({ ts, body }) => {
    const bad = BAD.test(String(body.outcome ?? body.status ?? ''));
    const attrs = [attr('event.name', body.event), attr('0trust.layer', 'collector')];
    for (const k of ['source', 'outcome', 'status']) if (body[k] !== undefined) attrs.push(attr(`0trust.${k}`, body[k]));
    return {
      timeUnixNano: `${ts}000000`, observedTimeUnixNano: `${ts}000000`, severityNumber: bad ? 13 : 9, severityText: bad ? 'WARN' : 'INFO',
      body: { stringValue: JSON.stringify(body) }, attributes: attrs
    };
  });
  return {
    resourceLogs: [{
      resource: { attributes: [attr('service.name', '0trust-collector'), attr('deployment.environment', 'production')] },
      scopeLogs: [{ scope: { name: '0trust.collector', version: '1.0.0' }, logRecords }]
    }]
  };
}

export async function exportLogs(env, records, fetchImpl = fetch) {
  const res = await fetchImpl(`${env.OTLP_ENDPOINT.replace(/\/+$/, '')}/v1/logs`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: env.OTLP_AUTH_HEADER }, body: JSON.stringify(buildPayload(records))
  });
  if (!res.ok) throw new Error(`OTLP export failed: HTTP ${res.status} ${(await res.text().catch(() => '')).replace(/\s+/g, ' ').slice(0, 160)}`);
  return records.length;
}
