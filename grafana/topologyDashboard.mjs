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

let id = 1;
const gp = (x, y, w, h) => ({ x, y, w, h });
const stat = (title, expr, x, description, noValue = 'waiting') => ({
  id: id++, type: 'stat', title, description, gridPos: gp(x, 18, 6, 4), datasource: LOKI,
  targets: [{ refId: 'A', datasource: LOKI, expr, queryType: 'instant' }],
  options: { reduceOptions: { calcs: ['lastNotNull'] }, colorMode: 'background' },
  fieldConfig: { defaults: { unit: 'short', noValue, thresholds: { mode: 'absolute', steps: [{ color: 'green', value: null }] } }, overrides: [] }
});

export function buildTopologyDashboard() {
  id = 1;
  const panels = [
    {
      id: id++, type: 'nodeGraph', title: 'Service map (router, workbenches, dependencies)',
      description: 'Nodes show request rate, errors and latency; edges are caller to callee. Dependencies appear as separate nodes once labs call them through tracedFetch. Empty until the router client span is deployed.',
      gridPos: gp(0, 0, 24, 14), datasource: TEMPO,
      targets: [{ refId: 'A', datasource: TEMPO, queryType: 'serviceMap', serviceMapQuery: '{}' }],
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
    templating: { list: [] }, annotations: { list: [] }
  };
}
