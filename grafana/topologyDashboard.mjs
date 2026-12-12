/**
 * Service topology dashboard (service map). Two layers on one page:
 *   1. Tempo service graph: router, workbench services and their dependencies (KMS, DLP, ServiceNow, Tines ...).
 *      Edges come from paired client/server spans (router client span, lab-runtime tracedFetch). No data without them.
 *   2. Identity and edge layer: Cloudflare Access, Okta, Entra. These are not traced calls, so the numbers come from
 *      the collector's sign-in records (edge.signin) and the router's edge signals.
 * Ops telemetry only, never audit evidence.
 */
const LOKI = { type: 'loki', uid: 'grafanacloud-logs' };
const TEMPO = { type: 'tempo', uid: 'grafanacloud-traces' };
const PROM = { type: 'prometheus', uid: 'grafanacloud-prom' };
const SIGNIN = '{service_name=~"0trust-signin-poller|0trust-collector"} |= "event_id" | json';

/** One map per workbench. service = service.name in Tempo (see workbenchDashboards.mjs). */
const WB_MAPS = [
  { n: 1, title: 'Sales Operations', service: 'zerotrust-lab-agentic-ai.*|zerotrust-mcp-gateway.*' },
  { n: 2, title: 'IT and Identity', service: 'zerotrust-lab-workforce-identity' },
  { n: 3, title: 'Engineering', service: 'zerotrust-lab-devsecops' },
  { n: 4, title: 'Security Operations', service: 'zerotrust-lab-sase-data-secops' },
  { n: 5, title: 'Finance', service: 'zerotrust-lab-agent-p2p.*' }
];

/** Selector body for one workbench: the router's edge into this lab, the lab and its modules, and what they call. Other labs are excluded. */
const wbSelector = (w) => {
  const others = WB_MAPS.filter((o) => o !== w).map((o) => o.service).join('|');
  return `client=~"0trust-lab-router|${w.service}",server!~"${others}"`;
};

/** Dependencies a lab can call (see TRACE_PEERS in lab-runtime). */
const PEERS = 'kms|dlp|secretmanager|gcs|servicenow|tines|vertex-ai|ai-gateway|mcp-gateway|mcp-erp';

let id = 1;
const gp = (x, y, w, h) => ({ x, y, w, h });
const stat = (title, expr, x, description, noValue = 'waiting') => ({
  id: id++, type: 'stat', title, description, gridPos: gp(x, 57, 6, 4), datasource: LOKI,
  targets: [{ refId: 'A', datasource: LOKI, expr, queryType: 'instant' }],
  options: { reduceOptions: { calcs: ['lastNotNull'] }, colorMode: 'background' },
  fieldConfig: { defaults: { unit: 'short', noValue, thresholds: { mode: 'absolute', steps: [{ color: 'green', value: null }] } }, overrides: [] }
});

export function buildTopologyDashboard() {
  id = 1;
  const panels = [
    {
      id: id++, type: 'nodeGraph', title: 'Service map (use the Workbench selector above to focus on one)',
      description: 'Nodes show request rate, errors and latency; edges are caller to callee. Dependencies appear as separate nodes once labs call them through tracedFetch. Empty until the router client span is deployed.',
      gridPos: gp(0, 0, 24, 14), datasource: TEMPO,
      targets: [{ refId: 'A', datasource: TEMPO, queryType: 'serviceMap', serviceMapQuery: '{client=~"0trust-lab-router|${workbench:raw}",server=~"${workbench:raw}|' + PEERS + '"}' }],
      options: { nodes: { mainStatUnit: 'none', secondaryStatUnit: 'none' }, edges: { mainStatUnit: 'none' } }
    },
    {
      id: id++, type: 'timeseries', title: 'Calls between services (per second)',
      description: 'From Tempo service graph metrics: traces_service_graph_request_total by client and server.',
      gridPos: gp(0, 14, 12, 4), datasource: PROM,
      targets: [{ refId: 'A', datasource: PROM, expr: 'sum by (client, server) (rate(traces_service_graph_request_total[$__rate_interval]))', legendFormat: '{{client}} to {{server}}' }]
    },
    {
      id: id++, type: 'timeseries', title: 'Failed calls between services (per second)',
      gridPos: gp(12, 14, 12, 4), datasource: PROM,
      targets: [{ refId: 'A', datasource: PROM, expr: 'sum by (client, server) (rate(traces_service_graph_request_failed_total[$__rate_interval]))', legendFormat: '{{client}} to {{server}}' }]
    },
    {
      id: id++, type: 'table', title: 'Operations (rate, error rate, p90 duration)',
      description: 'Per service and operation, from Tempo span metrics (traces_spanmetrics_*). Same view as Explore with the Service Graph query. Empty if span metrics are not generated for this stack.',
      gridPos: gp(0, 22, 24, 8), datasource: PROM,
      targets: [
        { refId: 'A', datasource: PROM, instant: true, format: 'table', expr: 'sum by (service, span_name) (rate(traces_spanmetrics_calls_total{span_kind="SPAN_KIND_SERVER"}[$__range]))' },
        { refId: 'B', datasource: PROM, instant: true, format: 'table', expr: 'sum by (service, span_name) (rate(traces_spanmetrics_calls_total{span_kind="SPAN_KIND_SERVER", status_code="STATUS_CODE_ERROR"}[$__range]))' },
        { refId: 'C', datasource: PROM, instant: true, format: 'table', expr: 'histogram_quantile(0.9, sum by (le, service, span_name) (rate(traces_spanmetrics_latency_bucket{span_kind="SPAN_KIND_SERVER"}[$__range])))' }
      ],
      transformations: [
        { id: 'joinByField', options: { byField: 'span_name', mode: 'outer' } },
        { id: 'organize', options: { excludeByName: { Time: true, 'Time 1': true, 'Time 2': true, 'Time 3': true }, renameByName: { service: 'Service', span_name: 'Operation', 'Value #A': 'Rate (req/s)', 'Value #B': 'Error rate (req/s)', 'Value #C': 'Duration p90 (s)' } } }
      ],
      fieldConfig: { defaults: { noValue: 'waiting for traffic' }, overrides: [] }
    },
    ...WB_MAPS.map((w, i) => ({
      id: id++, type: 'nodeGraph', title: `WB${w.n} ${w.title}: this lab, its modules and what they call`,
      description: 'This workbench service and the dependencies it calls (KMS, DLP, Vertex AI and so on). The router to lab edge is on the overview map above. Empty until the lab has made traced calls.',
      gridPos: gp((i % 2) * 12, 30 + Math.floor(i / 2) * 9, 12, 9), datasource: TEMPO,
      targets: [{ refId: 'A', datasource: TEMPO, queryType: 'serviceMap', serviceMapQuery: `{${wbSelector(w)}}` }],
      options: { nodes: { mainStatUnit: 'none', secondaryStatUnit: 'none' }, edges: { mainStatUnit: 'none' } }
    })),
    stat('Cloudflare Access sign-ins', `sum(count_over_time(${SIGNIN} | source="cloudflare_access" [$__range]))`, 0, 'Sign-ins at the edge. Collector data, not a traced call. Empty when nobody signed in.'),
    stat('Okta sign-ins', `sum(count_over_time(${SIGNIN} | source="okta" [$__range]))`, 6, 'Identity provider logins seen by the collector.'),
    stat('Entra sign-ins', `sum(count_over_time(${SIGNIN} | source="entra" [$__range]))`, 12, 'Entra ID sign-ins seen by the collector.'),
    stat('Failed sign-ins (all)', `sum(count_over_time(${SIGNIN} | outcome="failure" [$__range]))`, 18, 'Failures across Cloudflare Access, Okta and Entra.', '0')
  ];
  return {
    uid: '0trust-service-topology', title: 'Service topology (service map)', tags: ['0trust', 'workbench', 'topology'],
    description: 'Datadog-style service map: Tempo service graph plus the identity layer from collector sign-in data.',
    timezone: 'browser', schemaVersion: 39, version: 1, editable: true, time: { from: 'now-6h', to: 'now' }, refresh: '1m',
    panels, links: [{ title: 'Workbench dashboards', type: 'dashboards', tags: ['workbench'], asDropdown: false, includeVars: false, keepTime: true }],
    templating: { list: [{
      name: 'workbench', label: 'Workbench', type: 'custom', multi: false, includeAll: false,
      query: ['All workbenches : .*', ...WB_MAPS.map((w) => `WB${w.n} ${w.title} : ${w.service}`)].join(', '),
      current: { text: 'All workbenches', value: '.*', selected: true },
      options: [{ text: 'All workbenches', value: '.*', selected: true }, ...WB_MAPS.map((w) => ({ text: `WB${w.n} ${w.title}`, value: w.service, selected: false }))]
    }] }, annotations: { list: [] }
  };
}
