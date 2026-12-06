import { describe, it, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { runCleanup, type Env, type OktaUser } from './index.ts';

interface CapturedCall {
  method: string;
  url: string;
  body?: string;
}

const BASE_ENV: Env = {
  OKTA_BASE_URL: 'https://integrator-7711076.okta.com',
  OKTA_GROUP_ID: '00g1amr4pg2XEj9MW698',
  ENTRA_TENANT_ID: '3127abc7-4737-4bf9-add4-601c3f4ab2d8',
  CF_ACCOUNT_ID: '8c9754c0369355205dc5bbd30dc023f3',
  PASS_TTL_HOURS: '12',
  DRY_RUN: 'false',
  OKTA_API_TOKEN: 'test-okta-token',
  ENTRA_CLEANUP_CLIENT_ID: 'test-entra-client-id',
  ENTRA_CLEANUP_CLIENT_SECRET: 'test-entra-client-secret',
  CF_ACCESS_API_TOKEN: 'test-cf-token'
};

const NOW_MS = Date.parse('2026-12-05T12:00:00.000Z');
const EXPIRED_CREATED = '2026-12-04T23:00:00.000Z'; // 13h old
const FRESH_CREATED = '2026-12-05T06:00:00.000Z';   // 6h old

describe('0trust-jit-access-cleanup worker', () => {
  const originalFetch = globalThis.fetch;
  const originalLog = console.log;
  let calls: CapturedCall[];
  let logs: string[];

  beforeEach(() => {
    calls = [];
    logs = [];
    console.log = (msg?: unknown) => {
      logs.push(String(msg ?? ''));
    };
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    console.log = originalLog;
  });

  function installFetchMock(
    groupUsers: OktaUser[],
    options?: {
      cfLookupFailForEmail?: string;
      entraIsAdminEmail?: string;
    }
  ): void {
    globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
      const url =
        typeof input === 'string' ? input : input instanceof URL ? input.toString() : input.url;
      const method = (init?.method ?? 'GET').toUpperCase();
      const body = typeof init?.body === 'string' ? init.body : undefined;
      calls.push({ method, url, body });

      // 1. Okta group users list
      if (method === 'GET' && url.includes(`/api/v1/groups/${BASE_ENV.OKTA_GROUP_ID}/users`)) {
        return new Response(JSON.stringify(groupUsers), { status: 200 });
      }

      // 2. Okta deactivate & delete
      if (method === 'POST' && url.includes('/lifecycle/deactivate')) {
        return new Response(null, { status: 200 });
      }
      if (method === 'DELETE' && url.includes('/api/v1/users/')) {
        return new Response(null, { status: 204 });
      }

      // 3. Cloudflare Access lookup, revoke_user, seats
      if (method === 'GET' && url.includes('/access/users?email=')) {
        const emailParam = decodeURIComponent(url.split('email=')[1] ?? '');
        if (options?.cfLookupFailForEmail && emailParam === options.cfLookupFailForEmail) {
          return new Response(JSON.stringify({ success: false }), { status: 500 });
        }
        return new Response(
          JSON.stringify({
            success: true,
            result: [
              {
                id: `cf-${emailParam}`,
                uid: `uid-${emailParam}`,
                email: emailParam,
                seat_uid: `seat-${emailParam}`
              }
            ]
          }),
          { status: 200 }
        );
      }
      if (method === 'POST' && url.endsWith('/access/organizations/revoke_user')) {
        return new Response(JSON.stringify({ success: true }), { status: 200 });
      }
      if (method === 'PATCH' && url.endsWith('/access/seats')) {
        return new Response(JSON.stringify({ success: true }), { status: 200 });
      }

      // 4. Entra token
      if (method === 'POST' && url.includes('/oauth2/v2.0/token')) {
        return new Response(JSON.stringify({ access_token: 'mock-graph-token' }), {
          status: 200
        });
      }

      // 5. Entra user search
      if (method === 'GET' && url.startsWith('https://graph.microsoft.com/v1.0/users?$filter=')) {
        const match = decodeURIComponent(url).match(/mail eq '([^']+)'/);
        const email = match?.[1] ?? 'unknown';
        return new Response(
          JSON.stringify({
            value: [
              {
                id: `entra-${email}`,
                createdDateTime: EXPIRED_CREATED,
                userType: 'Member'
              }
            ]
          }),
          { status: 200 }
        );
      }

      // 6. Entra memberOf
      if (method === 'GET' && url.includes('/memberOf')) {
        const isAdmin =
          options?.entraIsAdminEmail &&
          url.includes(encodeURIComponent(`entra-${options.entraIsAdminEmail}`));
        return new Response(
          JSON.stringify({
            value: isAdmin
              ? [{ '@odata.type': '#microsoft.graph.directoryRole', id: 'role-admin' }]
              : []
          }),
          { status: 200 }
        );
      }

      // 7. Entra delete
      if (method === 'DELETE' && url.startsWith('https://graph.microsoft.com/v1.0/users/')) {
        return new Response(null, { status: 204 });
      }

      return new Response('Not Found', { status: 404 });
    }) as typeof fetch;
  }

  it('skips users younger than 12 hours', async () => {
    installFetchMock([
      {
        id: 'okta-fresh-1',
        status: 'ACTIVE',
        created: FRESH_CREATED,
        profile: { email: 'fresh@example.com' }
      }
    ]);

    const summary = await runCleanup(BASE_ENV, NOW_MS);
    assert.equal(summary.scanned, 1);
    assert.equal(summary.expired, 0);
    assert.equal(summary.revokedCf, 0);
    assert.equal(summary.deletedOkta, 0);
    assert.equal(summary.deletedEntra, 0);
    assert.equal(calls.length, 1); // Only the Okta group list GET
  });

  it('deprovisions expired (>12h) users across CF Access, Okta, and Entra without logging raw emails', async () => {
    installFetchMock([
      {
        id: 'okta-exp-1',
        status: 'ACTIVE',
        created: EXPIRED_CREATED,
        profile: { email: 'visitor@example.com' }
      }
    ]);

    const summary = await runCleanup(BASE_ENV, NOW_MS);
    assert.equal(summary.scanned, 1);
    assert.equal(summary.expired, 1);
    assert.equal(summary.revokedCf, 1);
    assert.equal(summary.deletedOkta, 1);
    assert.equal(summary.deletedEntra, 1);
    assert.deepEqual(summary.errors, []);

    assert.ok(
      calls.some(
        (c) => c.method === 'POST' && c.url.endsWith('/access/organizations/revoke_user')
      )
    );
    assert.ok(calls.some((c) => c.method === 'PATCH' && c.url.endsWith('/access/seats')));
    assert.ok(
      calls.some(
        (c) => c.method === 'POST' && c.url.endsWith('/api/v1/users/okta-exp-1/lifecycle/deactivate')
      )
    );
    assert.ok(
      calls.some((c) => c.method === 'DELETE' && c.url.endsWith('/api/v1/users/okta-exp-1'))
    );
    assert.ok(
      calls.some(
        (c) =>
          c.method === 'DELETE' &&
          c.url === 'https://graph.microsoft.com/v1.0/users/entra-visitor%40example.com'
      )
    );

    // Ensure no raw email PII is logged
    assert.equal(logs.some((l) => l.includes('visitor@example.com')), false);
  });

  it('deletes already-DEPROVISIONED Okta users directly without calling deactivate', async () => {
    installFetchMock([
      {
        id: 'okta-deprov-1',
        status: 'DEPROVISIONED',
        created: EXPIRED_CREATED,
        profile: { email: 'deprov@example.com' }
      }
    ]);

    const summary = await runCleanup(BASE_ENV, NOW_MS);
    assert.equal(summary.deletedOkta, 1);
    assert.equal(
      calls.some((c) => c.url.includes('/lifecycle/deactivate')),
      false
    );
    assert.ok(
      calls.some((c) => c.method === 'DELETE' && c.url.endsWith('/api/v1/users/okta-deprov-1'))
    );
  });

  it('records provider errors without aborting remaining users in the batch', async () => {
    installFetchMock(
      [
        {
          id: 'okta-err-1',
          status: 'ACTIVE',
          created: EXPIRED_CREATED,
          profile: { email: 'broken@example.com' }
        },
        {
          id: 'okta-ok-2',
          status: 'ACTIVE',
          created: EXPIRED_CREATED,
          profile: { email: 'healthy@example.com' }
        }
      ],
      { cfLookupFailForEmail: 'broken@example.com' }
    );

    const summary = await runCleanup(BASE_ENV, NOW_MS);
    assert.equal(summary.scanned, 2);
    assert.equal(summary.expired, 2);
    assert.equal(summary.revokedCf, 1);
    assert.equal(summary.deletedOkta, 2);
    assert.equal(summary.deletedEntra, 2);
    assert.equal(summary.errors.length, 1);
    assert.equal(summary.errors[0].provider, 'cloudflare_access');
  });

  it('performs zero POST/PATCH/DELETE mutations when DRY_RUN is true', async () => {
    installFetchMock([
      {
        id: 'okta-dry-1',
        status: 'ACTIVE',
        created: EXPIRED_CREATED,
        profile: { email: 'dryrun@example.com' }
      }
    ]);

    const summary = await runCleanup({ ...BASE_ENV, DRY_RUN: 'true' }, NOW_MS);
    assert.equal(summary.dryRun, true);
    assert.equal(summary.scanned, 1);
    assert.equal(summary.expired, 1);
    assert.equal(summary.revokedCf, 0);
    assert.equal(summary.deletedOkta, 0);
    assert.equal(summary.deletedEntra, 0);
    assert.equal(
      calls.some((c) => c.method !== 'GET'),
      false
    );
  });

  it('skips Entra deletion if user holds a directoryRole (admin protection)', async () => {
    installFetchMock(
      [
        {
          id: 'okta-admin-1',
          status: 'ACTIVE',
          created: EXPIRED_CREATED,
          profile: { email: 'admin@example.com' }
        }
      ],
      { entraIsAdminEmail: 'admin@example.com' }
    );

    const summary = await runCleanup(BASE_ENV, NOW_MS);
    assert.equal(summary.deletedEntra, 0);
    assert.equal(
      calls.some(
        (c) => c.method === 'DELETE' && c.url.startsWith('https://graph.microsoft.com/')
      ),
      false
    );
  });
});
