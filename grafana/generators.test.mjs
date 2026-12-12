import assert from 'node:assert/strict';
import { test } from 'node:test';
import { buildAll } from './emit-json.mjs';
import { provision } from './provision-role-dashboards.mjs';

test('generators produce unique uids', () => {
  const { dashboards, alertRules } = buildAll();
  assert.equal(new Set(dashboards.map((x) => x.d.uid)).size, dashboards.length);
  assert.equal(new Set(alertRules.map((r) => r.uid)).size, alertRules.length);
});

test('provision dry-run sends no writes', async () => {
  const calls = [];
  const fetchImpl = async (url, o) => { calls.push(o.method); return { status: 200, text: async () => '{}' }; };
  await provision({ url: 'http://x', token: 't', dryRun: true, fetchImpl, log: () => {} });
  assert.ok(calls.every((m) => m === 'GET'));
});

test('topology dashboard has the service map, operations table and no overlapping panels', async () => {
  const { buildTopologyDashboard } = await import('./topologyDashboard.mjs');
  const d = buildTopologyDashboard();
  assert.ok(d.panels.some((p) => p.type === 'nodeGraph'));
  const wbVar = d.templating.list.find((v) => v.name === 'workbench');
  assert.equal(wbVar.options.length, 6, 'workbench selector');
  // Grafana re-parses `query` by splitting on commas and colons, so values must not contain them (or quotes)
  assert.equal(wbVar.query.split(', ').length, 6, 'query splits into exactly 6 entries');
  for (const o of wbVar.options) assert.ok(!/[,:"=~!]/.test(o.value), `value is clean: ${o.value}`);
  assert.ok(d.panels.some((p) => p.type === 'table' && /Operations/.test(p.title)));
  assert.equal(d.panels.filter((p) => p.type === 'nodeGraph').length, 6, 'overview plus one map per workbench');
  const g = d.panels.map((p) => p.gridPos);
  for (let i = 0; i < g.length; i++) for (let j = i + 1; j < g.length; j++) {
    const a = g[i], b = g[j];
    assert.equal(a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h, false);
  }
});
