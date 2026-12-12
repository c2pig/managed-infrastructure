import { createServer } from 'node:http';
import { collect } from './collect.mjs';
import { publish } from './google.mjs';
import { exportLogs } from './otlp.mjs';

const BATCH = 100;

export async function handleCollect(env, deps = {}) {
  const records = await (deps.collect ?? collect)(env);
  const topic = env.PUBSUB_TOPIC;
  if (!topic) throw new Error('PUBSUB_TOPIC is not set');
  const batches = [];
  for (let i = 0; i < records.length; i += BATCH) batches.push({ records: records.slice(i, i + BATCH) });
  await (deps.publish ?? publish)(topic, batches);
  return { records: records.length, messages: batches.length };
}

/** Pub/Sub push body -> records -> Grafana. A non-2xx answer makes Pub/Sub retry, then dead-letter. */
export async function handleProcess(env, pushBody, deps = {}) {
  const data = pushBody?.message?.data;
  if (!data) throw Object.assign(new Error('no message data'), { status: 400 });
  const { records } = JSON.parse(Buffer.from(data, 'base64').toString('utf8'));
  if (!Array.isArray(records)) throw Object.assign(new Error('bad message'), { status: 400 });
  return (deps.exportLogs ?? exportLogs)(env, records);
}

const readBody = (req) => new Promise((resolve, reject) => { const c = []; req.on('data', (d) => c.push(d)); req.on('end', () => resolve(Buffer.concat(c).toString('utf8'))); req.on('error', reject); });

export function createApp(env = process.env, deps = {}) {
  return createServer(async (req, res) => {
    const send = (status, body) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); };
    try {
      if (req.method === 'GET' && req.url === '/healthz') return send(200, { ok: true });
      if (req.method === 'POST' && req.url === '/collect') return send(200, await handleCollect(env, deps));
      if (req.method === 'POST' && req.url === '/process') { const n = await handleProcess(env, JSON.parse((await readBody(req)) || '{}'), deps); return send(200, { exported: n }); }
      return send(404, { error: 'not found' });
    } catch (err) {
      const status = err && typeof err === 'object' && 'status' in err ? err.status : 500;
      console.error(JSON.stringify({ severity: 'ERROR', path: req.url, message: err instanceof Error ? err.message.slice(0, 200) : 'error' }));
      return send(status, { error: 'failed' });
    }
  });
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  createApp().listen(Number(process.env.PORT) || 8080);
}
