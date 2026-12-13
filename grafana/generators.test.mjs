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

test('golden: contract-driven dashboards match pre-refactor SHA-256 snapshots', async () => {
  const { createHash } = await import('node:crypto');
  const expected = {
    '0trust-wb-agentic-ai': '847af0f1385b9044ee63b93b475397e7d442bae1cb5480dad787294d512e6220',
    '0trust-wb-workforce-identity': '4a05e44edca99c9f1c22606fcc2169109ff86cbfbe783d21ce6fec1648b75b3f',
    '0trust-wb-devsecops-supply-chain': 'c3e462f1cdd45f4b37f2aea35548e73b996acf36c809c9f9360613d39f1c5563',
    '0trust-wb-sase-data-secops': 'cdd570af559557a95951eac726697b7cbffe17b606a04565bf904f894a94f547',
    '0trust-wb-agent-federated-identity': '4f0a2a58d7cf2ccc5ea38445e3d74cc5ab9d3aacee14c68c7ddefe27cd65f715',
    '0trust-service-topology': '690c54affab379f987faaa3daa23a44b0d521f335a278e56123447b8b60a109e',
    '0trust-agent-content': 'f1d9c73180a0811315218d2684cdefd9e8c8dac45f2b074e1ca6f3fe8fce1d58'
  };
  const { dashboards } = buildAll();
  for (const [uid, hash] of Object.entries(expected)) {
    const found = dashboards.find((x) => x.d.uid === uid);
    assert.ok(found, `missing ${uid}`);
    const actual = createHash('sha256').update(JSON.stringify(found.d)).digest('hex');
    assert.equal(actual, hash, `golden hash mismatch for ${uid}`);
  }
});
