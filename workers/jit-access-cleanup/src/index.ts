export interface Env {
  OKTA_BASE_URL: string;
  OKTA_GROUP_ID: string;
  ENTRA_TENANT_ID: string;
  CF_ACCOUNT_ID: string;
  PASS_TTL_HOURS?: string;
  DRY_RUN?: string;
  OKTA_API_TOKEN: string;
  ENTRA_CLEANUP_CLIENT_ID: string;
  ENTRA_CLEANUP_CLIENT_SECRET: string;
  CF_ACCESS_API_TOKEN: string;
}

export interface OktaUser {
  id: string;
  status: string;
  created: string;
  profile?: {
    email?: string;
    login?: string;
  };
}

interface CfAccessUser {
  id?: string;
  uid?: string;
  email?: string;
  seat_uid?: string;
}

interface EntraUser {
  id: string;
  createdDateTime?: string;
  userType?: string;
}

export interface CleanupErrorRecord {
  userHash: string;
  provider: 'cloudflare_access' | 'okta' | 'entra';
  message: string;
}

export interface CleanupSummary {
  dryRun: boolean;
  scanned: number;
  expired: number;
  revokedCf: number;
  deletedOkta: number;
  deletedEntra: number;
  errors: CleanupErrorRecord[];
}

async function sha256Short(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input.toLowerCase());
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return Array.from(new Uint8Array(digest).slice(0, 6))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function parseNextLink(linkHeader: string | null): string | null {
  if (!linkHeader) return null;
  for (const part of linkHeader.split(',')) {
    const match = part.match(/<([^>]+)>;\s*rel="next"/);
    if (match) return match[1];
  }
  return null;
}

async function listOktaGroupUsers(env: Env): Promise<OktaUser[]> {
  const baseUrl = env.OKTA_BASE_URL.replace(/\/+$/, '');
  const users: OktaUser[] = [];
  let nextUrl: string | null =
    `${baseUrl}/api/v1/groups/${encodeURIComponent(env.OKTA_GROUP_ID)}/users?limit=200`;

  while (nextUrl) {
    const res = await fetch(nextUrl, {
      method: 'GET',
      headers: {
        Authorization: `SSWS ${env.OKTA_API_TOKEN}`,
        Accept: 'application/json'
      }
    });
    if (!res.ok) {
      throw new Error(`Okta group list failed (${res.status})`);
    }
    const page = (await res.json()) as OktaUser[];
    users.push(...page);
    nextUrl = parseNextLink(res.headers.get('link'));
  }

  return users;
}

async function revokeCloudflareAccessUser(env: Env, email: string): Promise<boolean> {
  const base = `https://api.cloudflare.com/client/v4/accounts/${encodeURIComponent(env.CF_ACCOUNT_ID)}/access`;
  const headers = {
    Authorization: `Bearer ${env.CF_ACCESS_API_TOKEN}`,
    'Content-Type': 'application/json'
  };

  const lookupRes = await fetch(
    `${base}/users?email=${encodeURIComponent(email)}`,
    { method: 'GET', headers }
  );
  if (!lookupRes.ok) {
    throw new Error(`CF Access user lookup failed (${lookupRes.status})`);
  }

  const lookupBody = (await lookupRes.json()) as {
    success?: boolean;
    result?: CfAccessUser[];
  };
  const cfUsers = lookupBody.result ?? [];
  if (cfUsers.length === 0) {
    return false;
  }

  for (const cfUser of cfUsers) {
    const userUid = cfUser.uid ?? cfUser.id;
    const revokeRes = await fetch(`${base}/organizations/revoke_user`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        email,
        ...(userUid ? { user_uid: userUid } : {}),
        devices: true
      })
    });
    if (!revokeRes.ok) {
      throw new Error(`CF Access revoke_user failed (${revokeRes.status})`);
    }

    if (cfUser.seat_uid) {
      const seatRes = await fetch(`${base}/seats`, {
        method: 'PATCH',
        headers,
        body: JSON.stringify([
          {
            seat_uid: cfUser.seat_uid,
            access_seat: false,
            gateway_seat: false
          }
        ])
      });
      if (!seatRes.ok) {
        throw new Error(`CF Access seat release failed (${seatRes.status})`);
      }
    }
  }

  return true;
}

async function deleteOktaUser(env: Env, user: OktaUser): Promise<void> {
  const baseUrl = env.OKTA_BASE_URL.replace(/\/+$/, '');
  const headers = {
    Authorization: `SSWS ${env.OKTA_API_TOKEN}`,
    Accept: 'application/json'
  };
  const userUrl = `${baseUrl}/api/v1/users/${encodeURIComponent(user.id)}`;

  if (user.status !== 'DEPROVISIONED') {
    const deactivateRes = await fetch(`${userUrl}/lifecycle/deactivate`, {
      method: 'POST',
      headers
    });
    if (!deactivateRes.ok) {
      throw new Error(`Okta deactivate failed (${deactivateRes.status})`);
    }
  }

  const deleteRes = await fetch(userUrl, {
    method: 'DELETE',
    headers
  });
  if (!deleteRes.ok && deleteRes.status !== 404) {
    throw new Error(`Okta delete failed (${deleteRes.status})`);
  }
}

async function acquireEntraGraphToken(env: Env): Promise<string> {
  const tokenUrl = `https://login.microsoftonline.com/${encodeURIComponent(env.ENTRA_TENANT_ID)}/oauth2/v2.0/token`;
  const body = new URLSearchParams({
    grant_type: 'client_credentials',
    client_id: env.ENTRA_CLEANUP_CLIENT_ID,
    client_secret: env.ENTRA_CLEANUP_CLIENT_SECRET,
    scope: 'https://graph.microsoft.com/.default'
  });

  const res = await fetch(tokenUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: body.toString()
  });
  if (!res.ok) {
    throw new Error(`Entra token request failed (${res.status})`);
  }

  const data = (await res.json()) as { access_token?: string };
  if (!data.access_token) {
    throw new Error('Entra token response missing access_token');
  }
  return data.access_token;
}

async function deleteEntraUser(
  graphToken: string,
  email: string,
  ttlMs: number,
  nowMs: number
): Promise<boolean> {
  const escaped = email.replace(/'/g, "''");
  const filter = `mail eq '${escaped}' or identities/any(c:c/issuerAssignedId eq '${escaped}')`;
  const searchUrl = `https://graph.microsoft.com/v1.0/users?$filter=${encodeURIComponent(filter)}&$select=id,createdDateTime,userType`;
  const headers = {
    Authorization: `Bearer ${graphToken}`,
    Accept: 'application/json'
  };

  const searchRes = await fetch(searchUrl, { method: 'GET', headers });
  if (!searchRes.ok) {
    throw new Error(`Entra user lookup failed (${searchRes.status})`);
  }

  const searchBody = (await searchRes.json()) as { value?: EntraUser[] };
  const matches = searchBody.value ?? [];
  if (matches.length === 0) {
    return false;
  }

  let deletedAny = false;
  for (const entraUser of matches) {
    const createdMs = entraUser.createdDateTime ? Date.parse(entraUser.createdDateTime) : NaN;
    if (!Number.isFinite(createdMs) || nowMs - createdMs <= ttlMs) {
      continue;
    }

    // Protect directory admins: skip any user holding a directoryRole membership.
    const rolesRes = await fetch(
      `https://graph.microsoft.com/v1.0/users/${encodeURIComponent(entraUser.id)}/memberOf?$select=id`,
      { method: 'GET', headers }
    );
    if (!rolesRes.ok) {
      throw new Error(`Entra memberOf check failed (${rolesRes.status})`);
    }
    const rolesBody = (await rolesRes.json()) as {
      value?: Array<{ '@odata.type'?: string }>;
    };
    const isDirectoryAdmin = (rolesBody.value ?? []).some(
      (entry) => entry['@odata.type'] === '#microsoft.graph.directoryRole'
    );
    if (isDirectoryAdmin) {
      continue;
    }

    const delRes = await fetch(
      `https://graph.microsoft.com/v1.0/users/${encodeURIComponent(entraUser.id)}`,
      { method: 'DELETE', headers }
    );
    if (!delRes.ok && delRes.status !== 404) {
      throw new Error(`Entra user delete failed (${delRes.status})`);
    }
    deletedAny = true;
  }

  return deletedAny;
}

export async function runCleanup(env: Env, nowMs = Date.now()): Promise<CleanupSummary> {
  const dryRun = env.DRY_RUN !== 'false';
  const ttlHours = Number(env.PASS_TTL_HOURS ?? '12');
  const ttlMs = (Number.isFinite(ttlHours) && ttlHours > 0 ? ttlHours : 12) * 3_600_000;

  const groupUsers = await listOktaGroupUsers(env);
  const expiredUsers = groupUsers.filter((user) => {
    const createdMs = Date.parse(user.created);
    return Number.isFinite(createdMs) && nowMs - createdMs > ttlMs;
  });

  const summary: CleanupSummary = {
    dryRun,
    scanned: groupUsers.length,
    expired: expiredUsers.length,
    revokedCf: 0,
    deletedOkta: 0,
    deletedEntra: 0,
    errors: []
  };

  if (dryRun || expiredUsers.length === 0) {
    console.log(JSON.stringify({ event: 'jit_access_cleanup_summary', ...summary }));
    return summary;
  }

  let graphToken: string | null = null;
  let graphTokenError: string | null = null;
  try {
    graphToken = await acquireEntraGraphToken(env);
  } catch (err) {
    graphTokenError = err instanceof Error ? err.message : 'Entra token acquisition failed';
  }

  for (const user of expiredUsers) {
    const email = user.profile?.email ?? user.profile?.login ?? '';
    const userHash = await sha256Short(email || user.id);

    if (email) {
      try {
        const revoked = await revokeCloudflareAccessUser(env, email);
        if (revoked) summary.revokedCf += 1;
      } catch (err) {
        summary.errors.push({
          userHash,
          provider: 'cloudflare_access',
          message: err instanceof Error ? err.message : 'Unknown CF Access error'
        });
      }
    }

    try {
      await deleteOktaUser(env, user);
      summary.deletedOkta += 1;
    } catch (err) {
      summary.errors.push({
        userHash,
        provider: 'okta',
        message: err instanceof Error ? err.message : 'Unknown Okta error'
      });
    }

    if (email) {
      if (!graphToken) {
        summary.errors.push({
          userHash,
          provider: 'entra',
          message: graphTokenError ?? 'Missing Entra Graph token'
        });
      } else {
        try {
          const deleted = await deleteEntraUser(graphToken, email, ttlMs, nowMs);
          if (deleted) summary.deletedEntra += 1;
        } catch (err) {
          summary.errors.push({
            userHash,
            provider: 'entra',
            message: err instanceof Error ? err.message : 'Unknown Entra error'
          });
        }
      }
    }
  }

  console.log(JSON.stringify({ event: 'jit_access_cleanup_summary', ...summary }));
  return summary;
}

export default {
  async scheduled(_event: ScheduledController, env: Env, _ctx: ExecutionContext): Promise<void> {
    await runCleanup(env);
  }
};
