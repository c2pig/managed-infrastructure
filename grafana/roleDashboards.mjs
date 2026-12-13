/**
 * Role dashboards and alert rules as code (J09 phase 2). Every query reads the JSON body of the log records the platform emits
 * (`| json`), so nothing depends on how Grafana renames OTLP attributes:
 *   engine decisions  schema "afi.event/v1"            (Workbench 5, services/telemetry)
 *   edge signals      body {event,outcome,reason,...}   (router, securitySignals.ts)
 *   sign-ins          body {event_id,source,outcome...} (scripts/telemetry/signin-poller.mjs)
 * Grafana is operational telemetry. The Auditor dashboard shows control status and links to evidence; it is never the evidence.
 */
import { readFileSync } from 'node:fs';

const LOKI = { type: 'loki', uid: 'grafanacloud-logs' };
const TEMPO = { type: 'tempo', uid: 'grafanacloud-traces' };
const PROM = { type: 'prometheus', uid: 'grafanacloud-prom' };

const CATALOG = JSON.parse(readFileSync(new URL('./workbench-observability.json', import.meta.url), 'utf8'));
const uniq = (xs) => [...new Set(xs)];
const wb5Entry = CATALOG.find((w) => w.controlsMode === 'wb5');
const WB5_SERVICES = uniq([...(wb5Entry ? wb5Entry.serviceRegex.split('|') : []), 'agent-federated-identity']).join('|');
const ALL_WB_SERVICES = uniq([...CATALOG.flatMap((w) => w.serviceRegex.split('|')), 'agent-federated-identity']).join('|');
const PLATFORM_SERVICES = uniq(['0trust-.*', ...ALL_WB_SERVICES.split('|')]).join('|');

const ENGINE = `{service_name=~"${WB5_SERVICES}"} |= "afi.event/v1" | json`;
// Decision events from every workbench (WB1-WB6 share the afi.event/v1 schema). ENGINE stays WB5 only: ledger, approval and evidence fields exist there alone.
const ALL = `{service_name=~"${ALL_WB_SERVICES}"} |= "afi.event/v1" | json`;
const ALL_LINE = '| line_format "{{.at}} {{.severity}} lab={{.lab}} {{.system}} {{.action}} {{.decision}} {{.reason_code}}"';
const ROUTER = '{service_name="0trust-lab-router"} |= "\\"event\\":" | json';
const SIGNIN = '{service_name=~"0trust-signin-poller|0trust-collector"} |= "event_id"';
const COLLECTOR = '{service_name="0trust-collector"}';
const KPI = (name) => `${COLLECTOR} |= "${name}" | json`;
/** One readable line per log event. Without this Grafana shows the JSON body and the logfmt copy of the same event. */
const ENGINE_LINE = '| line_format "{{.at}} {{.severity}} {{.system}} {{.action}} {{.decision}} {{.reason_code}} actor={{.actor_user}} ledger_written={{.ledger_written}}"';
const ROUTER_LINE = '| line_format "{{.event}} {{.outcome}} lab={{.lab}} severity={{.severity}} reason={{.reason}}"';

let nextId = 1;
export const resetPanelIds = () => { nextId = 1; };
const target = (expr, extra = {}) => ({ refId: 'A', datasource: LOKI, expr, queryType: 'range', ...extra });
const base = (type, title, x, y, w, h, description) => ({ id: nextId++, type, title, description, gridPos: { x, y, w, h } });

const stat = (title, expr, x, y, { color = 'green', description, thresholds, unit = 'short', noValue = '0', w = 6, decimals } = {}) => ({
  ...base('stat', title, x, y, w, 4, description), datasource: LOKI, targets: [target(expr, { queryType: 'instant' })],
  options: { reduceOptions: { calcs: ['lastNotNull'] }, colorMode: 'background' },
  fieldConfig: { defaults: { unit, noValue, ...(decimals === undefined ? {} : { decimals }), thresholds: { mode: 'absolute', steps: thresholds ?? [{ color, value: null }] } }, overrides: [] }
});
const series = (title, expr, x, y, w = 12, description, legend = '{{reason_code}}') => ({
  ...base('timeseries', title, x, y, w, 8, description), datasource: LOKI, targets: [target(expr, { legendFormat: legend })],
  fieldConfig: { defaults: { custom: { drawStyle: 'bars', stacking: { mode: 'normal' } } }, overrides: [] }
});
const logs = (title, expr, x, y, w = 24, description) => ({
  ...base('logs', title, x, y, w, 9, description), datasource: LOKI, targets: [target(expr)],
  options: { showTime: true, wrapLogMessage: true, sortOrder: 'Descending' }
});
const traces = (title, query, x, y, w = 24, description) => ({
  ...base('table', title, x, y, w, 9, description), datasource: TEMPO, targets: [{ refId: 'A', datasource: TEMPO, queryType: 'traceql', query, limit: 50, tableType: 'spans' }]
});
const prom = (title, expr, x, y, w = 12, description, legend = '{{signal}} {{result}}') => ({
  ...base('timeseries', title, x, y, w, 8, description), datasource: PROM, targets: [{ refId: 'A', datasource: PROM, expr, legendFormat: legend }]
});

const dash = (uid, title, tags, panels, description) => ({
  uid, title, tags: ['0trust', 'role', ...tags], description, timezone: 'browser', schemaVersion: 39, version: 1, editable: true,
  time: { from: 'now-24h', to: 'now' }, refresh: '1m', panels, links: [{ title: 'Role dashboards', type: 'dashboards', tags: ['role'], asDropdown: false, includeVars: false, keepTime: true }, { title: 'Workbench dashboards', type: 'dashboards', tags: ['workbench'], asDropdown: false, includeVars: false, keepTime: true }], templating: { list: [] }, annotations: { list: [] }
});

export function buildDashboards() {
  nextId = 1;
  const eng = (filter, win = '$__auto') => `topk(5, sum by (reason_code) (count_over_time(${ALL} | ${filter} [${win}])))`;
  const RED = [{ color: 'green', value: null }, { color: 'red', value: 1 }];
  const AMBER = [{ color: 'green', value: null }, { color: 'orange', value: 1 }];
  const security = dash('0trust-role-security', 'Security: are we being attacked?', ['security'], [
    stat('Critical decisions (period)', `sum(count_over_time(${ALL} | severity="critical" [$__range]))`, 0, 0, { color: 'red', thresholds: RED, description: 'Scope escalation, SoD violation, approval replay, tamper, evidence gap, failed ledger writes. Lab missions trigger some of these on purpose.' }),
    stat('Denials (period)', `sum(count_over_time(${ALL} | decision="deny" [$__range]))`, 6, 0, { color: 'orange', thresholds: AMBER }),
    stat('E2E token used outside CI', `sum(count_over_time(${ROUTER} | event="e2e.bypass" | severity="critical" [$__range]))`, 12, 0, { color: 'red', thresholds: RED, description: 'Any value above 0 means the E2E service token was used without a run id. Automated test runs must send X-CI-Run-Id. Otherwise treat it as an incident and rotate the token.' }),
    stat('Ledger write failures', `sum(count_over_time(${ENGINE} | type="ledger.append_failed" [$__range]))`, 18, 0, { color: 'red', thresholds: RED, description: 'Demo fails open, so a failure means an evidence gap.' }),
    series('Denials by workbench', `sum by (lab) (count_over_time(${ALL} | decision="deny" [$__auto]))`, 0, 46, 24, 'Which workbench is refusing the most, from the shared decision events.', '{{lab}}'),
    series('Top 5 denial reasons', eng('decision="deny"'), 0, 4, 12, 'Stable reason codes, not HTTP status. Only the five largest are drawn.'),
    series('Decisions by system and outcome (top 5)', `topk(5, sum by (system, decision) (count_over_time(${ALL} [$__auto])))`, 12, 4, 12, undefined, '{{system}} {{decision}}'),
    series('Turnstile bot-check results', `sum by (outcome, reason) (count_over_time(${ROUTER} | event="turnstile.lease" [$__auto]))`, 0, 12, 12, 'Bot pressure and a broken lease flow show here.', '{{outcome}} {{reason}}'),
    series('Requests refused for no lease', `sum by (reason) (count_over_time(${ROUTER} | event="lease.denied" [$__auto]))`, 12, 12, 12, undefined, '{{reason}}'),
    series('Sign-in failures by source', `sum by (source) (count_over_time(${SIGNIN} | json | outcome="failure" [$__auto]))`, 0, 20, 12, 'Cloudflare Access, Okta and Entra. Waiting on the sign-in collector if empty. Users are pseudonyms.', '{{source}}'),
    series('Top failing users (pseudonym)', `topk(10, sum by (user) (count_over_time(${SIGNIN} | json | outcome="failure" [$__range])))`, 12, 20, 12, 'Bursts here are brute force or a broken client.', '{{user}}'),
    logs('Critical and denied decisions', `${ALL} | severity=~"critical|warn" | decision="deny" or severity="critical" ${ALL_LINE}`, 0, 28, 24, 'Newest first. One line per event.'),
    logs('Edge security events', `${ROUTER} | severity=~"critical|warn" ${ROUTER_LINE}`, 0, 37, 24)
  ], 'Identity, delegation and access path abuse.');

  const sre = dash('0trust-role-engineering-sre', 'Engineering and SRE: is it healthy?', ['engineering', 'sre'], [
    stat('Decisions (period)', `sum(count_over_time(${ALL} [$__range]))`, 0, 0),
    stat('Events not written to the ledger', `sum(count_over_time(${ENGINE} | ledger_written="false" | type!~"ledger.append_failed" [$__range]))`, 6, 0, { description: 'Includes actions while the ledger policy is off (the broken-by-default missions). A rise with the policy on is a fault.' }),
    stat('Ledger append failures', `sum(count_over_time(${ENGINE} | type="ledger.append_failed" [$__range]))`, 12, 0, { color: 'red', thresholds: RED }),
    stat('Unclassified reason codes', `sum(count_over_time(${ENGINE} | reason_code="UNCLASSIFIED" [$__range]))`, 18, 0, { color: 'orange', thresholds: AMBER, description: 'The engine produced an outcome code that is not in the taxonomy.' }),
    prom('Request latency p95 by route (router spans)', 'topk(8, histogram_quantile(0.95, sum by (span_name) (rate(traces_spanmetrics_latency[$__rate_interval]))))', 0, 46, 12, 'Seconds per lab route, from the router traces. Top 8 routes.', '{{span_name}}'),
    prom('Request errors by route (router spans)', 'topk(8, sum by (span_name) (increase(traces_spanmetrics_calls_total{status_code="STATUS_CODE_ERROR"}[$__rate_interval])))', 12, 46, 12, 'Failed spans per lab route. Includes 4xx and 5xx at the router.', '{{span_name}}'),
    series('Allow, deny and pending over time', `sum by (decision) (count_over_time(${ALL} [$__auto]))`, 0, 4, 12, undefined, '{{decision}}'),
    series('Ledger append latency p95 (ms)', `quantile_over_time(0.95, ${ENGINE} | ledger_append_ms!="" | unwrap ledger_append_ms [$__auto])`, 12, 4, 12, 'KMS sign plus append.', 'p95'),
    prom('Exporter health (engine to Grafana)', 'sum by (signal, result) (increase(afi_otlp_export_total[$__rate_interval]))', 0, 12, 12, 'Drops and errors mean telemetry is incomplete. The count also shows on /status.'),
    series('Server errors (5xx) by service', `sum by (service_name) (count_over_time({service_name=~"${PLATFORM_SERVICES}"} | json | status=~"5.." [$__auto]))`, 12, 12, 12, '5xx per service from the per-request logs.', '{{service_name}}'),
    series('Collector runs by source and status', `sum by (source, status) (count_over_time(${COLLECTOR} |= "collector.run" | json [$__auto]))`, 0, 20, 24, 'One record per source per run. Fails and skips show here.', '{{source}} {{status}}'),
    traces('Engine spans (task, broker, gateway, approval, ledger)', '{ name =~ "task|broker.exchange|gateway.decision|tool.call|approval.decide|ledger.append|chain.verify" }', 0, 28, 24, 'Slowest first. Each task is one trace.'),
    logs('Failures and unclassified events', `${ENGINE} | severity="critical" or reason_code="UNCLASSIFIED" ${ENGINE_LINE}`, 0, 37)
  ], 'Is it healthy, and where is time or error spent.');

  const auditor = dash('0trust-role-auditor', 'Auditor and Compliance: are controls working?', ['auditor', 'grc'], [
    stat('Approvals granted', `sum(count_over_time(${ENGINE} | type="approval.granted" [$__range]))`, 0, 0, { description: 'Counts only. The signed ledger is the evidence of record.' }),
    stat('Approval replays and edits blocked', `sum(count_over_time(${ENGINE} | reason_code=~"APPROVAL_CONSUMED|APPROVAL_ARGS_MISMATCH|SUMMARY_ARGS_MISMATCH" [$__range]))`, 6, 0),
    stat('Segregation of duties denials', `sum(count_over_time(${ENGINE} | reason_code="SOD_VIOLATION" [$__range]))`, 12, 0),
    stat('Tamper or evidence gap findings (lab missions)', `sum(count_over_time(${ENGINE} | reason_code=~"LEDGER_TAMPER_DETECTED|EVIDENCE_GAP" [$__range]))`, 18, 0, { color: 'red', thresholds: RED, description: 'Raised by the auditor verify and reconcile actions. Every finding today comes from a visitor-run lab mission (insider action), not a real incident. A separate real-versus-mission field is not emitted yet.' }),
    series('Control test results (verify, sample, export, reconcile)', `sum by (action, outcome) (count_over_time(${ENGINE} | type="control.test" [$__auto]))`, 0, 4, 12, 'Chain verification and reconciliation outcomes over time.', '{{action}} {{outcome}}'),
    series('Denials by workbench and reason (top 5)', `topk(5, sum by (lab, reason_code) (count_over_time(${ALL} | decision="deny" [$__auto])))`, 0, 38, 24, 'Controls refusing actions, across all workbenches.', '{{lab}} {{reason_code}}'),
    series('Policy changes and kill switch', `sum by (type) (count_over_time(${ENGINE} | type=~"policy.changed|revocation.set" [$__auto]))`, 12, 4, 12, 'Change history of controls. Before and after hashes are in the ledger.', '{{type}}'),
    logs('Approval decisions (who, what, outcome)', `${ENGINE} | type=~"approval.granted|approval.rejected|approval.requested" | line_format "{{.at}} {{.type}} actor={{.actor_user}} action={{.action}} outcome={{.outcome}} ledger_seq={{.ledger_seq}} args={{.args_digest}}"`, 0, 12, 24, 'Pseudonymous actors and argument hashes only. Verify against the ledger export pack.'),
    logs('Insider actions and out-of-band changes', `${ENGINE} | type=~"insider.action|target.payment" ${ENGINE_LINE}`, 0, 21, 24, 'Actions that bypass the ledger writer. Each should appear as a finding.'),
    series('ServiceNow records without a ledger row', `max(max_over_time(${KPI('kpi.servicenow_unmatched')} | unwrap unmatched [$__auto]))`, 0, 30, 24, 'Reconciliation of the ServiceNow instance against the signed ledger. Fed by the collector once ServiceNow reconciliation is on.', 'unmatched')
  ], 'Control operation and evidence status. Evidence itself lives in the signed ledger and the retention-locked bucket.');

  const finops = dash('0trust-role-finops', 'FinOps: what does it cost?', ['finops'], [
    stat('Cost this month (billing currency)', `last_over_time(${KPI('kpi.cost_mtd')} | unwrap amount [$__range])`, 0, 0, { w: 8, noValue: 'waiting', decimals: 2, description: 'Month to date, net of credits, in the billing account currency. From the billing export through the collector.' }),
    stat('Cost per task (billing currency)', `last_over_time(${KPI('kpi.cost_per_task')} | unwrap amount_per_task [$__range])`, 8, 0, { w: 8, noValue: 'waiting', decimals: 4, description: 'Latest day: cost divided by tasks run.' }),
    stat('Tasks run (period)', `sum(count_over_time(${ENGINE} | type="token.exchanged" [$__range]))`, 16, 0, { w: 8, description: 'Proxy: one hardened token exchange per task step.' }),
    series('Cost by service, latest day (billing currency)', `sum by (service) (max_over_time(${KPI('kpi.daily_cost')} | unwrap amount [30m]))`, 0, 4, 12, 'From the billing export, refreshed every 15 minutes by the collector.', '{{service}}'),
    series('Ledger rows written per hour', `sum(count_over_time(${ENGINE} | ledger_written="true" [1h]))`, 12, 4, 12, 'Each row is one Cloud KMS sign (plus one per approval, token and batch).', 'ledger rows'),
    stat('Telemetry log volume (bytes)', `sum(bytes_over_time({service_name=~"${PLATFORM_SERVICES}"} [$__range]))`, 0, 12, { description: 'Against the Grafana Cloud free tier log allowance.' }),
    stat('Events per task step', `sum(count_over_time(${ENGINE} [$__range])) / sum(count_over_time(${ENGINE} | type="token.exchanged" [$__range]))`, 6, 12, { description: 'Engine events divided by token exchanges. Shows blank if no task ran.' }),
    series('Log volume by service', `sum by (service_name) (bytes_over_time({service_name=~"${PLATFORM_SERVICES}"} [$__auto]))`, 0, 16, 24, undefined, '{{service_name}}'),
    logs('Billing collector runs', `${COLLECTOR} |= "collector.run" |= "billing" | line_format "{{.event}} {{.source}} status={{.status}} count={{.count}}"`, 0, 24, 24, 'One line per 15 minute collector run. Shows when the cost feed last worked.')
  ], 'What the platform costs against the $10 monthly budget, and what drives it.');

  const product = dash('0trust-role-product-ux', 'Product and UX: do visitors succeed?', ['product', 'ux'], [
    stat('Lab visits (period)', `sum(count_over_time(${ROUTER} | event="lease.started" [$__range]))`, 0, 0, { description: 'One per lease granted at the router.' }),
    stat('Average visit length (s)', `avg(avg_over_time(${ROUTER} | event="lease.ended" | unwrap duration_s [$__range]))`, 6, 0, { unit: 's', noValue: 'no visits', description: 'Lease duration from start to release or expiry.' }),
    stat('Visits that ran out of time', `sum(count_over_time(${ROUTER} | event="lease.ended" | outcome="expired" [$__range]))`, 12, 0, { color: 'orange', thresholds: AMBER, description: 'Lease expired instead of being ended by the visitor. A high share means the time limit is too short or visitors leave.' }),
    stat('Requests refused for no lease', `sum(count_over_time(${ROUTER} | event="lease.denied" [$__range]))`, 18, 0, { color: 'orange', thresholds: AMBER }),
    series('Visits per workbench', `sum by (lab) (count_over_time(${ROUTER} | event="lease.started" [$__auto]))`, 0, 4, 12, undefined, '{{lab}}'),
    series('Slowest visits, p95 by workbench (s)', `quantile_over_time(0.95, ${ROUTER} | event="lease.ended" | unwrap duration_s [$__auto]) by (lab)`, 0, 37, 24, 'The long end of visit length. Compare with the lease limit.', '{{lab}}'),
    series('Visit length by workbench (s)', `avg by (lab) (avg_over_time(${ROUTER} | event="lease.ended" | unwrap duration_s [$__auto]))`, 12, 4, 12, undefined, '{{lab}}'),
    series('Visit outcomes (released or expired)', `sum by (outcome) (count_over_time(${ROUTER} | event="lease.ended" [$__auto]))`, 0, 12, 12, undefined, '{{outcome}}'),
    series('Bot-check results', `sum by (outcome, reason) (count_over_time(${ROUTER} | event="turnstile.lease" [$__auto]))`, 12, 12, 12, 'A rise in failures means visitors are stuck at the first screen.', '{{outcome}} {{reason}}'),
    series('Server errors (5xx) by service', `sum by (service_name) (count_over_time({service_name=~"${PLATFORM_SERVICES}"} | json | status=~"5.." [$__auto]))`, 0, 20, 24, 'Errors a visitor would see, per service.', '{{service_name}}'),
    logs('Visit events', `${ROUTER} | event=~"lease.started|lease.ended|lease.denied" ${ROUTER_LINE}`, 0, 28, 24)
  ], 'Onboarding smoothness and time spent in the labs. Counts only, no visitor identity.');

  const identity = dash('0trust-role-identity-admin', 'Identity admin: is login healthy?', ['identity'], [
    stat('Sign-ins (period)', `sum(count_over_time(${SIGNIN} | json | outcome=~"success|failure" [$__range]))`, 0, 0, { noValue: 'waiting', description: 'All sources together. Empty until the sign-in collector runs.' }),
    stat('Failed sign-ins (period)', `sum(count_over_time(${SIGNIN} | json | outcome="failure" [$__range]))`, 6, 0, { color: 'orange', thresholds: AMBER, noValue: 'waiting' }),
    stat('Sources reporting (last hour)', `count(sum by (source) (count_over_time(${COLLECTOR} |= "collector.run" | json | status="ok" [1h])))`, 12, 0, { noValue: '0', description: 'Cloudflare Access, Okta and Entra. Three is healthy.' }),
    stat('Collector runs that failed (period)', `sum(count_over_time(${COLLECTOR} |= "collector.run" | json | status="failed" [$__range]))`, 18, 0, { color: 'red', thresholds: RED }),
    series('Sign-ins by source and outcome', `sum by (source, outcome) (count_over_time(${SIGNIN} | json | outcome=~"success|failure" [$__auto]))`, 0, 4, 12, undefined, '{{source}} {{outcome}}'),
    series('Failures by app', `topk(5, sum by (app) (count_over_time(${SIGNIN} | json | outcome="failure" [$__auto])))`, 12, 4, 12, undefined, '{{app}}'),
    series('Failures by country (Okta and Entra)', `topk(5, sum by (country) (count_over_time(${SIGNIN} | json | outcome="failure" | country!="" [$__auto])))`, 0, 12, 12, undefined, '{{country}}'),
    series('Top failing users (pseudonym)', `topk(10, sum by (user) (count_over_time(${SIGNIN} | json | outcome="failure" [$__range])))`, 12, 12, 12, 'Pseudonyms only. No emails or IP addresses are stored.', '{{user}}'),
    logs('Sign-in events', `${SIGNIN} | json | line_format "{{.source}} {{.app}} {{.action}} {{.outcome}} user={{.user}} country={{.country}}"`, 0, 20, 24),
    logs('Collector run records', `${COLLECTOR} |= "collector.run" | json | line_format "{{.source}} {{.status}} count={{.count}} {{.error}}"`, 0, 29, 24, 'One line per source per run.')
  ], 'Health of workforce and visitor sign-in. Pseudonymous, read from the collector.');

  const exec = dash('0trust-role-executive', 'Executive: is it safe, working and affordable?', ['executive'], [
    stat('Decisions (period)', `sum(count_over_time(${ALL} [$__range]))`, 0, 0, { w: 4, description: 'Every authorize, approve and execute decision across the agent journeys.' }),
    stat('Unsafe actions stopped', `sum(count_over_time(${ALL} | decision="deny" [$__range]))`, 4, 0, { w: 4, color: 'orange', thresholds: AMBER, description: 'Denied by policy, scope or separation of duties.' }),
    stat('Needs a person', `sum(count_over_time(${ALL} | severity="critical" [$__range]))`, 8, 0, { w: 4, color: 'red', thresholds: RED, description: 'Critical events. Many today come from lab missions that trigger them on purpose.' }),
    stat('Lab visits', `sum(count_over_time(${ROUTER} | event="lease.started" [$__range]))`, 12, 0, { w: 4, description: 'Visitors who started a lab.' }),
    stat('Cost this month', `last_over_time(${KPI('kpi.cost_mtd')} | unwrap amount [$__range])`, 16, 0, { w: 4, noValue: 'waiting', decimals: 2, description: 'Billing account currency, net of credits. Detail on the FinOps page.' }),
    stat('Failed sign-ins', `sum(count_over_time(${SIGNIN} | json | outcome="failure" [$__range]))`, 20, 0, { w: 4, color: 'orange', thresholds: AMBER, noValue: 'waiting', description: 'Cloudflare Access, Okta and Entra. Detail on the Identity admin page.' }),
    series('Decisions per hour', `sum(count_over_time(${ALL} [1h]))`, 0, 4, 12, undefined, 'decisions'),
    series('Decisions by severity', `sum by (severity) (count_over_time(${ALL} [$__auto]))`, 0, 20, 12, 'All workbenches. Warn means denied, critical means a person must look.', '{{severity}}'),
    series('Allowed vs denied', `sum by (decision) (count_over_time(${ALL} [$__auto]))`, 12, 4, 12, undefined, '{{decision}}'),
    series('Decisions by workbench', `sum by (lab) (count_over_time({service_name=~"${PLATFORM_SERVICES}"} |= "afi.event/v1" | json [$__auto]))`, 0, 12, 12, 'Each workbench writes the same event schema. Only workbenches that export events appear.', '{{lab}}'),
    series('Visits per workbench', `sum by (lab) (count_over_time(${ROUTER} | event="lease.started" [$__auto]))`, 12, 12, 12, undefined, '{{lab}}')
  ], 'One page for leadership. Click a role in the links above for detail.');

  return [exec, security, sre, auditor, finops, product, identity];
}

/** Grafana-managed alert rules (Loki queries). Evaluated every minute over a 10 minute window. */
export function buildAlertRules(folderUid) {
  const rule = (uid, title, expr, { threshold = 0, severity = 'critical', summary, runbook, noData = 'OK', forDur = '0m' }) => ({
    uid, title, folderUID: folderUid, ruleGroup: '0trust-telemetry', orgID: 1, for: forDur, noDataState: noData, execErrState: 'Error',
    condition: 'C', labels: { severity, source: 'telemetry-j09' }, annotations: { summary, ...(runbook ? { runbook_url: runbook } : {}) },
    data: [
      { refId: 'A', relativeTimeRange: { from: 600, to: 0 }, datasourceUid: LOKI.uid, model: { refId: 'A', expr, queryType: 'instant', intervalMs: 1000, maxDataPoints: 43200 } },
      { refId: 'B', datasourceUid: '__expr__', model: { refId: 'B', type: 'reduce', expression: 'A', reducer: 'last', settings: { mode: 'replaceNN', replaceWithValue: 0 } } },
      { refId: 'C', datasourceUid: '__expr__', model: { refId: 'C', type: 'threshold', expression: 'B', conditions: [{ evaluator: { type: 'gt', params: [threshold] } }] } }
    ]
  });
  return [
    rule('0trust-alert-ledger-append-failed', 'Ledger append failed (evidence gap)', `sum(count_over_time(${ENGINE} | type="ledger.append_failed" [10m]))`, { summary: 'A ledger write failed and the demo continued (fail open). Check Cloud KMS and the Workbench 5 logs.' }),
    rule('0trust-alert-e2e-outside-ci', 'E2E service token used outside CI', `sum(count_over_time(${ROUTER} | event="e2e.bypass" | severity="critical" [10m]))`, { summary: 'The E2E Access service token skipped the lease without a CI run id. Treat as an incident and rotate the token.', runbook: 'https://github.com/c2pig/0trust.dev/blob/main/docs/ARCHITECTURE.md#edge-security-signals-and-sign-in-feed-j09-phase-1b' }),
    rule('0trust-alert-turnstile-errors', 'Turnstile lease failures or errors spiking', `sum(count_over_time(${ROUTER} | event="turnstile.lease" | outcome=~"fail|error" [10m]))`, { threshold: 20, severity: 'warning', summary: 'More than 20 Turnstile failures or errors in 10 minutes: bot pressure or a broken challenge.' }),
    rule('0trust-alert-signin-poller-silent', 'Collector has not reported', `sum(count_over_time(${COLLECTOR} |= "collector.run" [45m]))`, { threshold: 0, severity: 'warning', noData: 'Alerting', summary: 'No collector run in 45 minutes. Cloud Scheduler or the collector job may be disabled or failing.' }),
    rule('0trust-alert-agent-loop', 'Agent loop: too many hops in one run', `max(max_over_time(${ALL} | type="tool.call" | unwrap hop [10m]))`, { threshold: 5, severity: 'warning', summary: 'A gateway tool call reached more than 5 hops in one run. Loop breaker should cut it off; check the Agent behaviour row on the Agentic AI dashboard.' }),
    rule('0trust-alert-agent-denied-spike', 'Agent denied-call spike', `sum(count_over_time(${ALL} | type=~"tool.call|action.denied|token.denied" | decision="deny" [10m]))`, { threshold: 20, severity: 'warning', summary: 'More than 20 denied agent calls in 10 minutes. Lab missions cause some; a sustained rise from one user or tool is worth a look.' }),
    rule('0trust-alert-agent-new-tool', 'Agent called a tool outside the registry', `sum(count_over_time(${ALL} | type="tool.call" | tool!~"get_order_status|summarize_ticket|draft_reply|export_customers" [10m]))`, { threshold: 0, severity: 'warning', summary: 'A gateway tool call named a tool that is not one of the four registered tools. Possible rug pull or a new tool added without updating this rule.' })
  ].map((r) => (r.uid === '0trust-alert-signin-poller-silent'
    // "No runs" must alert: invert to fire when the count is zero (lt 1) and treat no data as alerting.
    ? { ...r, data: [{ ...r.data[0], relativeTimeRange: { from: 2700, to: 0 } }, r.data[1], { ...r.data[2], model: { ...r.data[2].model, conditions: [{ evaluator: { type: 'lt', params: [1] } }] } }] }
    : r));
}

/** Shared building blocks for the per-workbench dashboards (workbenchDashboards.mjs). */
export const kit = { LOKI, TEMPO, PROM, ROUTER, ROUTER_LINE, stat, series, prom, logs, traces };
