/**
 * One dashboard per workbench, generated from one template (J09 follow-up). Rows are the same on every workbench so they read the
 * same way; only the workbench-specific row changes. Every query reads JSON log bodies or router span metrics, like the role dashboards.
 *   Row 1 Health      visits, visit length, 5xx, route latency and errors (router spans)
 *   Row 2 Decisions   allow/deny over time, denial reasons, severity (afi.event/v1 events)
 *   Row 3 Controls    workbench-specific panels
 *   Row 4 Evidence    event log and slowest traces
 */
import { kit, resetPanelIds } from './roleDashboards.mjs';

const { LOKI, ROUTER, ROUTER_LINE, stat, series, prom, logs, traces } = kit;

/** slug = route and router lab name; service = Cloud Run service name in Loki. */
export const WORKBENCHES = [
  { uid: '0trust-wb-agentic-ai', n: 1, title: 'Agentic AI and MCP security gateway', slug: 'agentic-ai', service: 'zerotrust-lab-agentic-ai|zerotrust-mcp-gateway', controls: 'generic', agent: 'gateway' },
  { uid: '0trust-wb-workforce-identity', n: 2, title: 'Workforce identity', slug: 'workforce-identity', service: 'zerotrust-lab-workforce-identity', controls: 'wb2' },
  { uid: '0trust-wb-devsecops-supply-chain', n: 3, title: 'DevSecOps and supply chain', slug: 'devsecops-supply-chain', service: 'zerotrust-lab-devsecops', controls: 'wb3' },
  { uid: '0trust-wb-sase-data-secops', n: 4, title: 'SASE, data security and SecOps', slug: 'sase-data-secops', service: 'zerotrust-lab-sase-data-secops', controls: 'wb4' },
  { uid: '0trust-wb-agent-federated-identity', n: 5, title: 'Agent federated identity (procure to pay)', slug: 'agent-federated-identity', service: 'zerotrust-lab-agent-p2p', controls: 'wb5', agent: 'engine' }
];

const sel = (w) => (w.service.includes('|') ? `{service_name=~"${w.service}"}` : `{service_name="${w.service}"}`);
const events = (w) => `${sel(w)} |= "afi.event/v1" | json`;
const spans = (w) => `span_name=~".*/api/${w.slug}/.*"`;

function controlsRow(w, y) {
  if (w.controls === 'wb5') {
    const e = events(w);
    return [
      stat('Approvals granted', `sum(count_over_time(${e} | type="approval.granted" [$__range]))`, 0, y, { description: 'Counts only. The signed ledger is the evidence of record.' }),
      stat('Token exchanges', `sum(count_over_time(${e} | type="token.exchanged" [$__range]))`, 6, y, { description: 'One hardened exchange per agent task step.' }),
      stat('Ledger write failures', `sum(count_over_time(${e} | type="ledger.append_failed" [$__range]))`, 12, y, { color: 'red', thresholds: [{ color: 'green', value: null }, { color: 'red', value: 1 }] }),
      stat('Events not on the ledger', `sum(count_over_time(${e} | ledger_written="false" | type!~"ledger.append_failed" [$__range]))`, 18, y, { description: 'Includes actions while the ledger policy is off (the broken-by-default missions).' }),
      series('Decisions by type (top 5)', `topk(5, sum by (type) (count_over_time(${e} [$__auto])))`, 0, y + 4, 12, 'Token exchanges, approvals, tool calls and control tests.', '{{type}}'),
      prom('Evidence writes by result', 'sum by (kind, result) (increase(afi_evidence_writes_total[$__rate_interval]))', 12, y + 4, 12, 'Signed ledger and evidence storage writes.', '{{kind}} {{result}}')
    ];
  }
  const e = events(w);
  const specific = {
    wb2: [
      ['JIT tokens minted', 'reason_code="JIT_TOKEN_MINTED"', 'Short-lived access granted just in time.'],
      ['JIT requests waiting for approval', 'reason_code=~"JIT_REQUEST_PENDING|JIT_APPROVAL_REQUIRED"', 'Requests that need a person.'],
      ['Sessions revoked (CAEP)', 'reason_code="CAEP_SET_ISSUED"', 'Continuous access evaluation events issued.'],
      ['Denied actions', 'decision="deny"', 'Actions the identity controls refused.']
    ],
    wb3: [
      ['GRC sign-offs', 'reason_code="SIGNED_OFF"', 'Controls signed off through the gate.'],
      ['Evidence drift blocked', 'reason_code="EVIDENCE_DRIFT_MISMATCH"', 'Sign-off refused because evidence changed.'],
      ['Admissions denied', 'type="admission.decided" | decision="deny"', 'Pull requests the admission policy refused.'],
      ['Posture changes', 'type="posture.changed"', 'Cloud posture drift events.']
    ],
    wb4: [
      ['Secrets caught by DLP', 'reason_code="DLP_SECRET_DETECTED"', 'Findings stopped before leaving.'],
      ['Awaiting data protection officer', 'reason_code="PENDING_DPO"', 'Requests held for approval.'],
      ['Denied decisions', 'decision="deny"', 'Actions refused by the data and SecOps controls.'],
      ['Decisions', 'type=~".+"', 'All decisions from this workbench.']
    ]
  }[w.controls];
  if (specific) {
    return [
      ...specific.map(([title, f, d], i) => stat(title, `sum(count_over_time(${e} | ${f} [$__range]))`, i * 6, y, { description: d })),
      series('Decisions by action (top 5)', `topk(5, sum by (action) (count_over_time(${e} [$__auto])))`, 0, y + 4, 12, 'What visitors asked this workbench to do.', '{{action}}'),
      series('Decisions by reason (top 5)', `topk(5, sum by (reason_code) (count_over_time(${e} [$__auto])))`, 12, y + 4, 12, undefined, '{{reason_code}}')
    ];
  }
  return [
    series('Decisions by type (top 5)', `topk(5, sum by (type) (count_over_time(${e} [$__auto])))`, 0, y, 12, 'Richer, workbench-specific panels arrive when this workbench emits more than the basic decision event.', '{{type}}'),
    series('Decisions by action (top 5)', `topk(5, sum by (action) (count_over_time(${e} [$__auto])))`, 12, y, 12, undefined, '{{action}}')
  ];
}

/** Agent behaviour row (agentic workbenches): what the agent tried, on whose behalf, and what the gateway decided. Ids, names and counts only. */
function agentRow(w, y) {
  const gateway = w.agent === 'gateway';
  const t = `${events(w)} | ${gateway ? 'type="tool.call"' : 'type=~"action.allowed|action.denied|action.executed|token.denied"'}`;
  const byTool = gateway ? 'tool' : 'action';
  const blocked = [{ color: 'green', value: null }, { color: 'orange', value: 1 }];
  return [
    stat('Agent actions', `sum(count_over_time(${t} [$__range]))`, 0, y, { description: gateway ? 'One event per tool call through the gateway.' : 'Allowed, denied and executed agent actions.' }),
    stat('Blocked actions', `sum(count_over_time(${t} | decision="deny" [$__range]))`, 6, y, { color: 'orange', thresholds: blocked }),
    gateway
      ? stat('Loop breaker trips', `sum(count_over_time(${t} | loop_breaker="true" [$__range]))`, 12, y, { color: 'red', thresholds: [{ color: 'green', value: null }, { color: 'red', value: 1 }], description: 'Runs cut off for too many hops.' })
      : stat('Token denials', `sum(count_over_time(${t} | type="token.denied" [$__range]))`, 12, y, { color: 'orange', thresholds: blocked, description: 'Delegated token requests refused.' }),
    gateway
      ? stat('Max hops in a run', `max(max_over_time(${t} | unwrap hop [$__range]))`, 18, y, { description: 'Highest hop count seen. High values mean looping.' })
      : stat('Executed actions', `sum(count_over_time(${t} | type="action.executed" [$__range]))`, 18, y),
    series(`Actions by ${byTool} and verdict`, `sum by (${byTool}, decision) (count_over_time(${t} [$__auto]))`, 0, y + 4, 12, 'What the agent tried and what happened.', `{{${byTool}}} {{decision}}`),
    series('Blocked actions by reason', `sum by (reason_code) (count_over_time(${t} | decision="deny" [$__auto]))`, 12, y + 4, 12, undefined, '{{reason_code}}'),
    ...(gateway ? [
      series('Tool call latency p95 (ms)', `quantile_over_time(0.95, ${t} | unwrap latency_ms [$__auto]) by (tool)`, 0, y + 12, 12, 'Gateway time per tool call.', '{{tool}}'),
      series('Calls by agent and user', `topk(8, sum by (agent_id, actor_user) (count_over_time(${t} [$__auto])))`, 12, y + 12, 12, 'Which agent acted for which synthetic user.', '{{agent_id}} {{actor_user}}')
    ] : [])
  ];
}

export function buildWorkbenchDashboards() {
  return WORKBENCHES.map((w) => {
    resetPanelIds();
    const e = events(w);
    const panels = [
      stat('Visits', `sum(count_over_time(${ROUTER} | event="lease.started" | lab="${w.slug}" [$__range]))`, 0, 0, { description: 'Leases granted at the router for this workbench.' }),
      stat('Average visit length (s)', `avg(avg_over_time(${ROUTER} | event="lease.ended" | lab="${w.slug}" | unwrap duration_s [$__range]))`, 6, 0, { unit: 's', noValue: 'no visits' }),
      stat('Server errors (5xx)', `sum(count_over_time(${sel(w)} | json | status=~"5.." [$__range]))`, 12, 0, { color: 'red', thresholds: [{ color: 'green', value: null }, { color: 'red', value: 1 }] }),
      stat('Visits that ran out of time', `sum(count_over_time(${ROUTER} | event="lease.ended" | lab="${w.slug}" | outcome="expired" [$__range]))`, 18, 0, { color: 'orange', thresholds: [{ color: 'green', value: null }, { color: 'orange', value: 1 }] }),
      prom('Request latency p95 by route (s)', `topk(6, histogram_quantile(0.95, sum by (span_name) (rate(traces_spanmetrics_latency{${spans(w)}}[$__rate_interval]))))`, 0, 4, 12, 'From the router spans for this workbench.', '{{span_name}}'),
      prom('Request errors by route', `topk(6, sum by (span_name) (increase(traces_spanmetrics_calls_total{${spans(w)},status_code="STATUS_CODE_ERROR"}[$__rate_interval])))`, 12, 4, 12, 'Failed router spans, including 4xx.', '{{span_name}}'),
      series('Allow, deny and error over time', `sum by (decision) (count_over_time(${e} [$__auto]))`, 0, 12, 12, undefined, '{{decision}}'),
      series('Top 5 denial reasons', `topk(5, sum by (reason_code) (count_over_time(${e} | decision="deny" [$__auto])))`, 12, 12, 12, 'Stable reason codes, not HTTP status.'),
      series('Decisions by severity', `sum by (severity) (count_over_time(${e} [$__auto]))`, 0, 20, 24, 'Warn means denied, critical means a person must look.', '{{severity}}'),
      ...controlsRow(w, 28),
      ...(w.agent ? agentRow(w, 40) : []),
      logs('Decision events', `${e} | line_format "{{.at}} {{.severity}} {{.system}} {{.action}} {{.decision}} {{.reason_code}}"`, 0, w.agent === 'gateway' ? 60 : w.agent ? 52 : 40, 24, 'Newest first. One line per event. Ids and codes only.'),
      traces('Slowest requests (router spans)', `{ resource.service.name = "0trust-lab-router" && name =~ ".*/api/${w.slug}/.*" }`, 0, w.agent === 'gateway' ? 69 : w.agent ? 61 : 49, 24, 'Slowest first. Open a trace to follow it into the workbench.')
    ];
    return {
      uid: w.uid, title: `Workbench ${w.n}: ${w.title}`, tags: ['0trust', 'workbench', w.slug], description: `Health, decisions and controls for ${w.slug}. Counts and codes only.`,
      timezone: 'browser', schemaVersion: 39, version: 1, editable: true, time: { from: 'now-24h', to: 'now' }, refresh: '1m', panels,
      links: [
        { title: 'Role dashboards', type: 'dashboards', tags: ['role'], asDropdown: false, includeVars: false, keepTime: true },
        { title: 'Other workbenches', type: 'dashboards', tags: ['workbench'], asDropdown: false, includeVars: false, keepTime: true }
      ],
      templating: { list: [] }, annotations: { list: [] }
    };
  });
}

/** Prompts and responses (agent.content/v1). Lives in its own folder that only admins can open: it holds text as visitors typed it. */
export function buildAgentContentDashboard() {
  resetPanelIds();
  const c = '{service_name=~"zerotrust-lab-agentic-ai|zerotrust-lab-agent-p2p"} |= "agent.content/v1" | json';
  const panels = [
    stat('Agent conversations', `sum(count_over_time(${c} [$__range]))`, 0, 0, { description: 'One record per agent invoke with prompt, response and tool result.' }),
    stat('Blocked conversations', `sum(count_over_time(${c} | decision="deny" [$__range]))`, 6, 0, { color: 'orange', thresholds: [{ color: 'green', value: null }, { color: 'orange', value: 1 }] }),
    series('Conversations by action and verdict', `sum by (action, decision) (count_over_time(${c} [$__auto]))`, 12, 0, 12, undefined, '{{action}} {{decision}}'),
    logs('Prompts and responses', `${c} | line_format "{{.at}} {{.actor_user}} [{{.decision}} {{.reason_code}}] PROMPT: {{.prompt}} || RESPONSE: {{.response}}"`, 0, 8, 24, 'Newest first, text as sent. Tokens and JWTs are stripped. Open a trace from the Tempo panel on the workbench dashboard.'),
    logs('Blocked conversations with tool result', `${c} | decision="deny" | line_format "{{.at}} {{.action}} {{.reason_code}} PROMPT: {{.prompt}} || TOOL: {{.tool_result}}"`, 0, 17, 24)
  ];
  return {
    uid: '0trust-agent-content', title: 'Agent content: prompts and responses (private)', tags: ['0trust', 'private', 'agent'],
    description: 'Prompts, responses and tool results as sent. Admin only. Counts and codes are on the workbench dashboards.',
    timezone: 'browser', schemaVersion: 39, version: 1, editable: true, time: { from: 'now-24h', to: 'now' }, refresh: '1m', panels, links: [], templating: { list: [] }, annotations: { list: [] }
  };
}
