#!/usr/bin/env node
/**
 * Generates (or drift-checks) Terraform labs.auto.tfvars.json files from
 * @c2pig/lab-contracts (LIVE_LAB_MANIFESTS):
 *   - stacks/envs/prod/gcp/foundation/labs.auto.tfvars.json (github_lab_repos)
 *   - stacks/envs/prod/edge-access/labs.auto.tfvars.json (public_labs, private_labs)
 *
 * Usage:
 *   node scripts/generate-labs-tfvars.mjs
 *   node scripts/generate-labs-tfvars.mjs --hub-dir ../0trust.dev
 *   node scripts/generate-labs-tfvars.mjs --hub-dir ../0trust.dev --check
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const INFRA_ROOT = path.resolve(__dirname, '..');

const args = process.argv.slice(2);
const checkMode = args.includes('--check');
const hubDirIdx = args.indexOf('--hub-dir');
const explicitHubDir =
  (hubDirIdx !== -1 && args[hubDirIdx + 1]) || process.env.HUB_DIR?.trim() || '';

// Preserve canonical Lab 1..9 ordering so existing WIF CEL conditions and
// Cloudflare Access destination lists do not undergo spurious reordering diffs.
const CANONICAL_LAB_ORDER = [
  'workforce-journey',
  'agentic-transaction',
  'secops-resilience',
  'devsecops-gatekeeper',
  'sase-tunnel',
  'secops-soar',
  'data-byok',
  'grc-compliance',
  'resilience-tabletop'
];

function orderIndex(id) {
  const idx = CANONICAL_LAB_ORDER.indexOf(id);
  return idx === -1 ? Number.MAX_SAFE_INTEGER : idx;
}

function resolveContractsModulePath() {
  const candidates = [];
  if (explicitHubDir) {
    const absHub = path.resolve(INFRA_ROOT, explicitHubDir);
    candidates.push(path.join(absHub, 'packages/lab-contracts/src/labManifest.ts'));
    candidates.push(path.join(absHub, 'packages/lab-contracts/dist/labManifest.js'));
  }
  candidates.push(path.resolve(INFRA_ROOT, '../0trust.dev/packages/lab-contracts/src/labManifest.ts'));
  candidates.push(path.resolve(INFRA_ROOT, '../0trust.dev/packages/lab-contracts/dist/labManifest.js'));
  candidates.push(path.join(INFRA_ROOT, 'node_modules/@c2pig/lab-contracts/dist/labManifest.js'));

  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(
    `Could not locate @c2pig/lab-contracts. Pass --hub-dir <path-to-0trust.dev> or install @c2pig/lab-contracts. Checked:\n  - ${candidates.join('\n  - ')}`
  );
}

async function loadManifests() {
  const modulePath = resolveContractsModulePath();
  const mod = await import(pathToFileURL(modulePath).href);
  if (!mod.LIVE_LAB_MANIFESTS || typeof mod.LIVE_LAB_MANIFESTS !== 'object') {
    throw new Error(`LIVE_LAB_MANIFESTS export not found in ${modulePath}`);
  }
  return Object.values(mod.LIVE_LAB_MANIFESTS).sort((a, b) => {
    const diff = orderIndex(a.id) - orderIndex(b.id);
    return diff !== 0 ? diff : a.id.localeCompare(b.id);
  });
}

function isLabPublic(manifest) {
  return manifest.visibility !== 'private';
}

const manifests = await loadManifests();

const gcpFoundationTfvars = {
  github_lab_repos: manifests.map((m) => m.repo)
};

const toEdgeLabEntry = (m) => ({
  id: m.id,
  repo: m.repo,
  route_path: m.routePath
});

const edgeAccessTfvars = {
  public_labs: manifests.filter((m) => isLabPublic(m)).map(toEdgeLabEntry),
  private_labs: manifests.filter((m) => !isLabPublic(m)).map(toEdgeLabEntry)
};

const targets = [
  {
    filePath: path.join(INFRA_ROOT, 'stacks/envs/prod/gcp/foundation/labs.auto.tfvars.json'),
    content: `${JSON.stringify(gcpFoundationTfvars, null, 2)}\n`
  },
  {
    filePath: path.join(INFRA_ROOT, 'stacks/envs/prod/edge-access/labs.auto.tfvars.json'),
    content: `${JSON.stringify(edgeAccessTfvars, null, 2)}\n`
  }
];

let drifted = false;
for (const { filePath, content } of targets) {
  const relPath = path.relative(INFRA_ROOT, filePath);
  if (checkMode) {
    const existing = fs.existsSync(filePath) ? fs.readFileSync(filePath, 'utf8') : null;
    if (existing !== content) {
      drifted = true;
      console.error(`DRIFT: ${relPath} is out of sync with @c2pig/lab-contracts. Run: node scripts/generate-labs-tfvars.mjs`);
    } else {
      console.log(`OK: ${relPath} matches @c2pig/lab-contracts`);
    }
  } else {
    fs.writeFileSync(filePath, content, 'utf8');
    console.log(`WROTE: ${relPath}`);
  }
}

if (checkMode && drifted) {
  process.exit(1);
}
