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
