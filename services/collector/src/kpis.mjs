import { bqQuery } from './google.mjs';

const BILLING_TABLE_VIEW = 'telemetry.daily_cost';

/** Records are stamped with the run time: Loki rejects entries that are far behind the newest entry of the same stream.
 * The daily cost record carries only the latest billed day, with the day in the body.
 * Cost KPIs from the billing views (they net credits, so the amount can be zero or slightly negative). */
export async function costKpis(env, fetchImpl = fetch, now = Date.now()) {
  const project = env.GCP_PROJECT_ID;
  const dataset = `\`${project}.${BILLING_TABLE_VIEW}\``;
  const month = new Date(now).toISOString().slice(0, 7);
  const [mtd] = await bqQuery(project, `SELECT IFNULL(SUM(net_cost),0) AS amount, ANY_VALUE(currency) AS currency FROM ${dataset} WHERE FORMAT_DATE('%Y-%m', day) = '${month}'`, fetchImpl);
  const daily = await bqQuery(project, `SELECT CAST(day AS STRING) AS day, service, net_cost AS amount, currency FROM ${dataset} WHERE day = (SELECT MAX(day) FROM ${dataset})`, fetchImpl);
  const perTask = await bqQuery(project, `SELECT CAST(day AS STRING) AS day, net_cost, tasks, cost_per_task FROM \`${project}.telemetry.cost_per_task\` ORDER BY day DESC LIMIT 1`, fetchImpl);
  const records = [];
  if (mtd) records.push({ ts: now, body: { event: 'kpi.cost_mtd', month, amount: Number(mtd.amount), currency: mtd.currency ?? 'unknown' } });
  for (const d of daily) records.push({ ts: now, body: { event: 'kpi.daily_cost', day: d.day, service: d.service, amount: Number(d.amount), currency: d.currency } });
  if (perTask[0] && perTask[0].cost_per_task !== null) records.push({ ts: now, body: { event: 'kpi.cost_per_task', day: perTask[0].day, tasks: Number(perTask[0].tasks), amount_per_task: Number(perTask[0].cost_per_task) } });
  return records;
}

/** ServiceNow reader: records created in the last 24h, compared with ledger-backed create actions. Count based, so indicative. */
export async function servicenowKpi(env, fetchImpl = fetch, now = Date.now()) {
  const creds = JSON.parse(env.SERVICENOW_READER_CREDENTIALS);
  const user = creds.user ?? creds.username, password = creds.password;
  const base = env.SERVICENOW_INSTANCE_URL.replace(/\/+$/, '');
  const since = new Date(now - 24 * 3600_000).toISOString().replace('T', ' ').slice(0, 19);
  const res = await fetchImpl(`${base}/api/now/stats/sc_request?${new URLSearchParams({ sysparm_count: 'true', sysparm_query: `sys_created_on>=${since}` })}`, {
    headers: { Accept: 'application/json', Authorization: `Basic ${Buffer.from(`${user}:${password}`).toString('base64')}` }
  });
  if (!res.ok) throw new Error(`ServiceNow HTTP ${res.status}`);
  const snow = Number((await res.json()).result?.stats?.count ?? 0);
  const [ledger] = await bqQuery(env.GCP_PROJECT_ID, `SELECT COUNTIF(ledger_written) AS ledgered, COUNT(*) AS total FROM \`${env.GCP_PROJECT_ID}.telemetry.afi_events\` WHERE system = 'servicenow' AND action = 'request:create' AND timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR)`, fetchImpl);
  const ledgered = Number(ledger?.ledgered ?? 0);
  return [{ ts: now, body: { event: 'kpi.servicenow_unmatched', window_h: 24, servicenow_records: snow, ledger_backed_creates: ledgered, unmatched: Math.max(0, snow - ledgered) } }];
}
