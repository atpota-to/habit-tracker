/**
 * Open Social group hosts (decision D-24): the groups you are in on a host
 * such as opensocial.fyi, and adding the app's space to one.
 *
 * A group there is an atproto account whose PDS is the host; the host is the
 * authority of the group's spaces and decides who reads them (a managedspace).
 * The app reads and writes its own records in a group's space the standard way
 * (lib/spaces.js, the outbox); what only the host can answer is asked here,
 * with three of its methods and nothing else:
 *
 *   getActorGroups  the groups the signed-in user is in, on each configured host
 *   getGroup        one group as the user may see it: their roles and actions,
 *                   the roster (members only), and the app's space if it is there
 *   createSpace     add the app's space to a group, for a member holding
 *                   `space.create`: always at://<group>/space/to.atpota.tracker.hostedGroup/self,
 *                   readable by members, no group-written collections
 *
 * Each call is standard atproto service auth: a token the user's own PDS
 * mints (com.atproto.server.getServiceAuth, covered by transition:generic),
 * fresh for every call, addressed to `<host DID>#opensocial` and to the one
 * method, sent as a Bearer token straight to the host. The host's DID comes
 * from its /.well-known/did.json (kept an hour) and must be the did:web of the
 * host's own name, so a token is never minted for any other audience.
 *
 * Only configured hosts (GROUP_HOSTS) are ever called; a group DID is never
 * resolved to find a host (getGroup asks each configured host in turn). Hosts
 * pass the same outbound rules as the spaces reads (lib/spaces.js#safeFetch).
 * Answers are cut down to the fields the app shows, and errors come back as
 * codes, never a host's text.
 *
 * Calling a host tells it who the user is and that they use this app, so the
 * frontend asks only once the user has turned the lookup on (or their own PDS
 * already lists a hosted group space). docs/SPACES.md says so.
 */

const config = require('./config');
const { SPACE_TYPES } = config;
const { safeFetch, OutboundError, rawXrpc, isDid, delegationRefusal, defaultLookup, OUTBOUND_TIMEOUT_MS } = require('./spaces');

const NS = 'fyi.opensocial';
const GROUP_SPACE_TYPE = SPACE_TYPES.hostedGroup;

// ─── the request the browser may make ───────────────────────────────────────

// Each method and the only params it takes. The backend fills in everything
// else (the actor is always the session's DID; createSpace's input is fixed).
const GROUP_HOST_METHODS = Object.freeze({
  getActorGroups: Object.freeze(['cursor']),
  getGroup: Object.freeze(['group']),
  createSpace: Object.freeze(['group']),
});

/** Pure: `{ ok: true, method, params }` or `{ ok: false, error }`. */
function validateGroupHostRequest(body) {
  const b = body && typeof body === 'object' && !Array.isArray(body) ? body : null;
  if (!b) return { ok: false, error: 'A JSON body is required' };
  const allowed = Object.prototype.hasOwnProperty.call(GROUP_HOST_METHODS, b.method) ? GROUP_HOST_METHODS[b.method] : null;
  if (!allowed) return { ok: false, error: 'Unknown method' };
  const raw = b.params === undefined || b.params === null ? {} : b.params;
  if (typeof raw !== 'object' || Array.isArray(raw)) return { ok: false, error: 'params must be an object' };
  for (const key of Object.keys(raw)) {
    if (!allowed.includes(key)) return { ok: false, error: `${b.method} takes no ${key}` };
  }
  const params = {};
  if (allowed.includes('group')) {
    if (!isDid(raw.group)) return { ok: false, error: 'group must be a DID' };
    params.group = raw.group;
  }
  if (raw.cursor !== undefined) {
    if (typeof raw.cursor !== 'string' || raw.cursor.length > 4096) return { ok: false, error: 'cursor must be a string' };
    params.cursor = raw.cursor;
  }
  return { ok: true, method: b.method, params };
}

/** The app's space in a group: fixed before it exists. */
const hostedSpaceUri = (groupDid) => `at://${groupDid}/space/${GROUP_SPACE_TYPE}/self`;

/** The did:web a host's own name gives: did:web:<host>, a port as %3A<port>. */
function didWebFor(origin) {
  const url = new URL(origin);
  return `did:web:${url.hostname}${url.port ? `%3A${url.port}` : ''}`;
}

// ─── the cursor across hosts ────────────────────────────────────────────────

/** Opaque to the browser: each host still to continue, and its own cursor. */
function encodeCursor(byHost) {
  return Buffer.from(JSON.stringify(byHost), 'utf8').toString('base64url');
}

function decodeCursor(cursor, hosts) {
  try {
    const obj = JSON.parse(Buffer.from(String(cursor), 'base64url').toString('utf8'));
    if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return null;
    const out = {};
    for (const [host, c] of Object.entries(obj)) {
      if (!hosts.includes(host) || typeof c !== 'string' || c.length > 512) return null;
      out[host] = c;
    }
    return out;
  } catch {
    return null;
  }
}

// ─── what of an answer goes back ────────────────────────────────────────────

const str = (v, max) => (typeof v === 'string' && v.length > 0 ? v.slice(0, max) : undefined);
const strList = (v, maxItems, maxLen) =>
  Array.isArray(v) ? v.filter((x) => typeof x === 'string' && x.length > 0 && x.length <= maxLen).slice(0, maxItems) : undefined;
const CID_RE = /^[a-zA-Z0-9]{8,128}$/;
const HANDLE_RE = /^[a-zA-Z0-9.-]{1,253}$/;

function httpsUrl(v) {
  if (typeof v !== 'string' || v.length > 2048) return undefined;
  try {
    const u = new URL(v);
    return u.protocol === 'https:' && !u.username && !u.password ? u.href : undefined;
  } catch {
    return undefined;
  }
}

function prune(obj) {
  for (const k of Object.keys(obj)) if (obj[k] === undefined) delete obj[k];
  return obj;
}

function actorView(a) {
  if (!a || !isDid(a.did)) return null;
  return prune({
    did: a.did,
    handle: typeof a.handle === 'string' && HANDLE_RE.test(a.handle) ? a.handle : undefined,
    displayName: str(a.displayName, 640),
    // A picture the host serves: only an https address goes to the browser.
    avatar: httpsUrl(a.avatar),
  });
}

/** A group as getActorGroups lists it (groupViewBasic), cut down. */
function groupBasic(g, host) {
  if (!g || !isDid(g.did) || typeof g.handle !== 'string' || !HANDLE_RE.test(g.handle)) return null;
  return prune({
    did: g.did,
    handle: g.handle,
    displayName: str(g.displayName, 640),
    avatar: typeof g.avatar === 'string' && CID_RE.test(g.avatar) ? g.avatar : undefined,
    url: httpsUrl(g.url),
    memberCount: Number.isInteger(g.memberCount) && g.memberCount >= 0 ? g.memberCount : undefined,
    host,
  });
}

/**
 * getGroup's answer, cut down to what the app reads: the group and the
 * viewer's place in it, the roster when the host shows it (members only), and
 * the app's own space with its access, when the group's index lists it. Only
 * the exact URI (at://<group>/space/to.atpota.tracker.hostedGroup/self) counts:
 * a space of the same type under another skey (made on the group's site,
 * perhaps readable by anyone) is never taken for the app's.
 */
function groupDetailed(body, host) {
  const g = body?.group;
  if (!g || !isDid(g.did) || typeof g.handle !== 'string' || !HANDLE_RE.test(g.handle)) return null;
  const viewer = g.viewer && typeof g.viewer === 'object'
    ? {
        member: g.viewer.member === true,
        roles: strList(g.viewer.roles, 50, 128) || [],
        actions: strList(g.viewer.actions, 200, 128) || [],
      }
    : undefined;
  const group = prune({
    did: g.did,
    handle: g.handle,
    displayName: str(g.displayName, 640),
    description: str(g.description, 3000),
    url: httpsUrl(g.url),
    avatar: typeof g.avatar === 'string' && CID_RE.test(g.avatar) ? g.avatar : undefined,
    deactivated: g.deactivated === true ? true : undefined,
    viewer,
  });
  const out = { host, group };
  if (Array.isArray(body.members)) {
    out.members = body.members
      .slice(0, 10_000)
      .map((m) => {
        const actor = actorView(m?.actor);
        return actor ? { actor, roles: strList(m.roles, 50, 128) || [] } : null;
      })
      .filter(Boolean);
  }
  if (Array.isArray(body.spaces)) {
    out.spaces = body.spaces
      .filter((s) => s && s.uri === hostedSpaceUri(g.did))
      .slice(0, 1)
      .map((s) =>
        prune({
          uri: s.uri.slice(0, 2048),
          type: GROUP_SPACE_TYPE,
          name: str(s.name, 640),
          readableBy: strList(s.readableBy, 50, 128),
          writableBy: strList(s.writableBy, 50, 128),
          credentialScopes: Array.isArray(s.credentialScopes)
            ? s.credentialScopes
                .filter((c) => c && typeof c.role === 'string')
                .slice(0, 50)
                .map((c) => ({ role: c.role.slice(0, 128), scopes: strList(c.scopes, 100, 317) || [] }))
            : undefined,
        })
      );
  }
  return out;
}

/** Is the app's space listed in the group's index (the exact URI)? */
const listsAppSpace = (view, groupDid) => !!view?.spaces?.some((s) => s.uri === hostedSpaceUri(groupDid));

// ─── errors ─────────────────────────────────────────────────────────────────

/** A host failure, as a code for the browser. */
class GroupHostError extends Error {
  constructor(code, status = 502) {
    super(`group host: ${code}`);
    this.name = 'GroupHostError';
    this.code = code;
    this.status = status;
  }
}

/** A request to a host that didn't complete (an OutboundError), as a code (pure). */
function outboundCode(err) {
  if (err?.code === 'timeout' || err?.code === 'unreachable') return 'host-unreachable';
  return 'host-error';
}

/** The host's /.well-known/did.json that couldn't be read, as a code (pure). */
function hostDidCode(err) {
  if (err?.code === 'timeout' || err?.code === 'unreachable') return 'host-unreachable';
  if (err?.code === 'budget') return 'host-error';
  return 'host-misconfigured'; // a blocked address, an answer too large, not JSON
}

/** A host's error answer as a code (pure). */
function hostErrorCode(res) {
  const err = typeof res?.json?.error === 'string' ? res.json.error : '';
  if (err === 'GroupNotFound') return 'not-here';
  if (err === 'SpaceAlreadyExists') return 'exists';
  if (err === 'Forbidden') return 'forbidden';
  if (res?.status === 401 || /^(AuthRequired|AuthMissing|BadJwt|InvalidToken)/.test(err)) return 'host-auth';
  if (res?.status >= 500) return 'host-unreachable';
  return 'host-error';
}

// ─── the client ─────────────────────────────────────────────────────────────

const HOST_DID_TTL_MS = 60 * 60 * 1000;
const GROUP_TTL_MS = 60 * 1000;
const PAGE_LIMIT = 100;
const MAX_PAGES = 3;
const CALL_BUDGET = 40;
const STUCK_WAIT_MS = 3000;

/**
 * Over injectable `fetch`, `lookup`, `now`, `sleep`, `hosts`, `allowInsecure`
 * and `appName`; the module's default instance uses the real ones.
 */
function createGroupHostClient(deps = {}) {
  const fetchImpl = deps.fetch || ((...args) => globalThis.fetch(...args));
  const lookup = deps.lookup === undefined ? defaultLookup : deps.lookup;
  const now = deps.now || Date.now;
  const sleep = deps.sleep || ((ms) => new Promise((r) => setTimeout(r, ms)));
  const hosts = deps.hosts || config.groupHosts;
  const allowInsecure = deps.allowInsecure ?? config.spacesAllowInsecureHosts;
  const appName = deps.appName || config.appName;

  const hostDids = new Map(); // origin -> { did, at }
  const groups = new Map(); // `${userDid} ${groupDid}` -> { value, at }

  const outbound = (signal = null) => ({ fetch: fetchImpl, lookup, allowInsecure, budget: { left: CALL_BUDGET }, signal });

  const hostname = (origin) => new URL(origin).hostname;

  async function hostDid(origin, out) {
    const hit = hostDids.get(origin);
    if (hit && now() - hit.at < HOST_DID_TTL_MS) return hit.did;
    const res = await safeFetch(`${origin}/.well-known/did.json`, { headers: { accept: 'application/json' } }, out);
    const expected = didWebFor(origin);
    if (!res.ok || res.json?.id !== expected) throw new GroupHostError('host-misconfigured');
    hostDids.set(origin, { did: expected, at: now() });
    return expected;
  }

  async function serviceAuth(session, aud, lxm, signal = null) {
    let data;
    try {
      ({ data } = await rawXrpc(session, 'com.atproto.server.getServiceAuth', {
        method: 'GET',
        params: { aud, lxm },
        signal,
        timeoutMs: OUTBOUND_TIMEOUT_MS,
      }));
    } catch (err) {
      if (delegationRefusal(err) === 'scope') throw new GroupHostError('scope', 403);
      if (err?.status === 401) throw Object.assign(new GroupHostError('session', 401), { cause: err });
      throw new GroupHostError('service-auth');
    }
    if (typeof data?.token !== 'string' || !data.token) throw new GroupHostError('service-auth');
    return data.token;
  }

  /**
   * One host method, with a fresh service-auth token for it. Resolves the
   * safeFetch result. Any failure to reach the host, its did.json included,
   * is a GroupHostError, so the next configured host is still asked.
   */
  async function call(session, origin, method, { params, body } = {}, out = outbound()) {
    const lxm = `${NS}.${method}`;
    let did;
    try {
      did = await hostDid(origin, out);
    } catch (err) {
      if (err instanceof OutboundError) throw new GroupHostError(hostDidCode(err));
      throw err;
    }
    const token = await serviceAuth(session, `${did}#opensocial`, lxm, out.signal);
    const url = new URL(`/xrpc/${lxm}`, origin);
    for (const [k, v] of Object.entries(params || {})) if (v !== undefined && v !== null) url.searchParams.set(k, String(v));
    const headers = { authorization: `Bearer ${token}`, accept: 'application/json' };
    const init = body ? { method: 'POST', headers: { ...headers, 'content-type': 'application/json' }, body: JSON.stringify(body) } : { method: 'GET', headers };
    try {
      return await safeFetch(url.href, init, out);
    } catch (err) {
      if (err instanceof OutboundError) throw new GroupHostError(outboundCode(err));
      throw err;
    }
  }

  /** The groups the user is in, across the configured hosts (each up to MAX_PAGES pages). */
  async function getActorGroups(session, userDid, { cursor } = {}) {
    let continuing = null;
    if (cursor !== undefined) {
      continuing = decodeCursor(cursor, hosts);
      if (!continuing) throw new GroupHostError('bad-request', 400);
    }
    const asked = continuing ? hosts.filter((h) => h in continuing) : hosts;
    const seen = new Set();
    const groupsOut = [];
    const failures = [];
    const next = {};
    for (const origin of asked) {
      let c = continuing ? continuing[origin] : undefined;
      try {
        for (let page = 0; ; page++) {
          if (page >= MAX_PAGES) {
            next[origin] = c;
            break;
          }
          const res = await call(session, origin, 'getActorGroups', { params: { actor: userDid, limit: PAGE_LIMIT, cursor: c } });
          if (!res.ok) throw new GroupHostError(hostErrorCode(res));
          const list = Array.isArray(res.json?.groups) ? res.json.groups : null;
          if (!list) throw new GroupHostError('bad-response');
          for (const g of list) {
            const view = groupBasic(g, hostname(origin));
            if (view && !seen.has(view.did)) {
              seen.add(view.did);
              groupsOut.push(view);
            }
          }
          const nc = typeof res.json.cursor === 'string' && res.json.cursor ? res.json.cursor : null;
          if (!nc || list.length < PAGE_LIMIT || nc === c) break;
          c = nc;
        }
      } catch (err) {
        if (!(err instanceof GroupHostError) || err.code === 'session' || err.code === 'scope') throw err;
        failures.push({ host: hostname(origin), code: err.code });
      }
    }
    if (asked.length > 0 && failures.length === asked.length) throw new GroupHostError(failures[0].code);
    const truncated = Object.keys(next).length > 0;
    return {
      groups: groupsOut,
      truncated,
      ...(truncated ? { cursor: encodeCursor(next) } : {}),
      partial: failures.length > 0,
      failures,
    };
  }

  /**
   * One group as the user may see it, from whichever configured host has it:
   * `{ origin, view }`, or `{ refused: 'unknown-host' }` when every host
   * answered that it hasn't the group. A host that failed makes it an error,
   * not "unknown". Kept a minute per (user, group). `signal` stops it (a
   * /spaces/read whose deadline came).
   */
  async function findGroup(session, userDid, groupDid, { fresh = false, signal = null } = {}) {
    const key = `${userDid} ${groupDid}`;
    const hit = groups.get(key);
    if (!fresh && hit && now() - hit.at < GROUP_TTL_MS) return hit.value;
    let failure = null;
    let value = null;
    for (const origin of hosts) {
      let res;
      try {
        res = await call(session, origin, 'getGroup', { params: { group: groupDid } }, outbound(signal));
      } catch (err) {
        if (!(err instanceof GroupHostError) || err.code === 'session' || err.code === 'scope') throw err;
        failure = failure || err;
        continue;
      }
      if (res.ok) {
        const view = groupDetailed(res.json, hostname(origin));
        if (!view || view.group.did !== groupDid) {
          failure = failure || new GroupHostError('bad-response');
          continue;
        }
        value = { origin, view };
        break;
      }
      const code = hostErrorCode(res);
      if (code === 'not-here') continue;
      failure = failure || new GroupHostError(code);
    }
    if (!value) {
      if (failure) throw failure;
      value = { refused: 'unknown-host' };
    }
    if (groups.size > 5000) groups.clear();
    groups.set(key, { value, at: now() });
    return value;
  }

  async function getGroup(session, userDid, { group }) {
    const found = await findGroup(session, userDid, group);
    return found.refused ? { refused: found.refused } : found.view;
  }

  /**
   * Add the app's space to a group. Already there is success. SpaceAlreadyExists
   * with no index entry means the host half-made it, or an admin removed it on
   * the group's site: re-read now and once more a few seconds later, then say
   * `stuck` (neither can be put right from the app).
   */
  async function createSpace(session, userDid, { group }) {
    const found = await findGroup(session, userDid, group, { fresh: true });
    if (found.refused) return { refused: found.refused };
    if (found.view.group.deactivated) return { refused: 'deactivated' };
    const uri = hostedSpaceUri(group);
    if (listsAppSpace(found.view, group)) return { uri };

    const res = await call(session, found.origin, 'createSpace', {
      body: { group, type: GROUP_SPACE_TYPE, skey: 'self', name: appName, readableBy: ['member'] },
    });
    groups.delete(`${userDid} ${group}`);
    if (res.ok) return { uri };
    const code = hostErrorCode(res);
    if (code === 'forbidden') return { refused: 'forbidden' };
    if (code !== 'exists') throw new GroupHostError(code);
    for (let i = 0; i < 2; i++) {
      if (i > 0) await sleep(STUCK_WAIT_MS);
      const again = await findGroup(session, userDid, group, { fresh: true });
      if (again.refused) return { refused: again.refused };
      if (listsAppSpace(again.view, group)) return { uri };
    }
    return { refused: 'stuck' };
  }

  /**
   * A hosted group's current roster, for /spaces/read: `{ roster: Set }`
   * (members' DIDs), or `{ refused }` (unknown-host, deactivated, not-member).
   * Throws when the host couldn't be asked: never read as "everyone". `signal`
   * bounds it (the read's deadline).
   */
  async function rosterFor(session, userDid, groupDid, { signal = null } = {}) {
    const found = await findGroup(session, userDid, groupDid, { signal });
    if (found.refused) return { refused: found.refused };
    const { group, members } = found.view;
    if (group.deactivated) return { refused: 'deactivated' };
    if (!group.viewer || group.viewer.member !== true) return { refused: 'not-member' };
    if (!Array.isArray(members)) throw new GroupHostError('roster-unavailable');
    return { roster: new Set(members.map((m) => m.actor.did)) };
  }

  /** Forget a user's cached groups (sign-out). */
  function evictUser(userDid) {
    for (const key of [...groups.keys()]) if (key.startsWith(`${userDid} `)) groups.delete(key);
  }

  async function dispatch(session, userDid, method, params) {
    if (method === 'getActorGroups') return getActorGroups(session, userDid, params);
    if (method === 'getGroup') return getGroup(session, userDid, params);
    if (method === 'createSpace') return createSpace(session, userDid, params);
    throw new GroupHostError('bad-request', 400);
  }

  return { dispatch, getActorGroups, getGroup, createSpace, rosterFor, evictUser, findGroup };
}

const defaultClient = createGroupHostClient();

module.exports = {
  GROUP_HOST_METHODS,
  validateGroupHostRequest,
  hostedSpaceUri,
  didWebFor,
  encodeCursor,
  decodeCursor,
  groupBasic,
  groupDetailed,
  listsAppSpace,
  hostErrorCode,
  hostDidCode,
  GroupHostError,
  createGroupHostClient,
  dispatch: defaultClient.dispatch,
  rosterFor: defaultClient.rosterFor,
  evictUser: defaultClient.evictUser,
};
