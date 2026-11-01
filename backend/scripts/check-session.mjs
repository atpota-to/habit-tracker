#!/usr/bin/env node
/**
 * check-session: the OAuth session lock's test bench (lib/oauth-storage.js).
 *
 * Runs the real @atproto/oauth-client SessionGetter (the code that calls our
 * `requestLock` around every token read) against lib/oauth-storage.js's real
 * session store and lock, over an in-memory Supabase that two "instances"
 * share, and a fake PDS whose refresh tokens are single use. It asserts:
 *   - a read of a token that is not near expiry takes no cross-instance lock
 *     (no acquire RPC), and parallel reads share one store read;
 *   - a read made while a refresh runs, here or on another instance, waits
 *     for it and ends on the rotated token;
 *   - a refresh still happens only under the lock: tokens near expiry, forced
 *     refreshes and the jitter window, across two instances, never replay a
 *     refresh token, and every caller ends on the rotated token;
 *   - the stored session never loses its refresh token, a store read outside
 *     the lock's critical section is whole, and a lock key the library may add
 *     later is still locked;
 *   - api/oauth/upload-blob.js answers a session store blip with a 503,
 *     retries an "Invalid token" once on a fresh session, retries a restore
 *     that came back empty as proxy.js does (lib/restore.js), answers a
 *     restore that couldn't be read with a 503 (never a sign-in), and
 *     otherwise keeps the PDS's own status and error code;
 *   - api/oauth/session.js reports a granted scope it couldn't read as
 *     unknown (capabilities.scopeUnknown), never as "no space grant", and a
 *     restore that couldn't be read as a 503, not oauthSessionMissing;
 *   - lib/oauth-client.js#restoreSession in strict mode throws a failure
 *     that says nothing about the grant (the network, a timeout, a 5xx while
 *     refreshing) and answers null for the library's session errors;
 *   - api/oauth/callback.js: of two overlapping requests for one callback,
 *     only the one holding the claim (stateStore.claim) redeems the code, and
 *     the other replays its answer; a space declaration the authorization
 *     server couldn't look up signs in again without spaces but is never
 *     remembered as a server that refuses them.
 * No network, no Supabase.
 *
 *   node scripts/check-session.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
// The callback bench (section 9) waits for a replay; keep its wait short.
// Read by lib/oauth-storage.js when it loads, so set before any instance does.
process.env.OAUTH_CALLBACK_REPLAY_WAIT_MS = '1500';
const { SessionGetter, OAuthResponseError, JoseKey, TokenRefreshError } = require('@atproto/oauth-client-node');

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
  }
}
function group(name) {
  console.log(name);
}

// The store and lock log every call; keep the bench's own output readable.
const realLog = console.log;
const realWarn = console.warn;
const realError = console.error;
const logged = [];
function quiet() {
  console.log = (...a) => logged.push(a.join(' '));
  console.warn = (...a) => logged.push(a.join(' '));
  console.error = (...a) => logged.push(a.join(' '));
}
function loud() {
  console.log = realLog;
  console.warn = realWarn;
  console.error = realError;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));

/* ==========================================================================
   The shared fakes: Supabase (sessions + lock RPCs) and a PDS
   ========================================================================== */

const db = {
  sessions: new Map(),
  locks: new Map(),
  stats: { acquire: 0, release: 0, reads: 0, writes: 0, lockReads: 0 },
  latencyMs: 3,
  lockTableFails: false,
};
const fakeSupabase = {
  from(table) {
    if (table === 'trackerapp_oauth_locks') {
      // The lock row an optimistic read checks for (oauth-storage.js#sectionHeld).
      return {
        select() {
          return {
            eq(_col, key) {
              return {
                async maybeSingle() {
                  await sleep(db.latencyMs);
                  db.stats.lockReads++;
                  if (db.lockTableFails) return { data: null, error: { message: 'fetch failed' } };
                  return { data: db.locks.has(key) ? { key } : null, error: null };
                },
              };
            },
          };
        },
      };
    }
    if (table === 'trackerapp_oauth_state') return stateTable();
    if (table !== 'trackerapp_oauth_sessions') throw new Error(`unexpected table ${table}`);
    return {
      select() {
        return {
          eq(_col, sub) {
            return {
              async single() {
                await sleep(db.latencyMs);
                db.stats.reads++;
                const row = db.sessions.get(sub);
                return row ? { data: { session_data: clone(row) }, error: null } : { data: null, error: { code: 'PGRST116' } };
              },
            };
          },
        };
      },
      async upsert({ sub, session_data }) {
        await sleep(db.latencyMs);
        db.stats.writes++;
        db.sessions.set(sub, clone(session_data));
        return { error: null };
      },
    };
  },
  async rpc(name, args) {
    await sleep(db.latencyMs);
    if (name === 'trackerapp_acquire_oauth_lock') {
      db.stats.acquire++;
      const cur = db.locks.get(args.p_key);
      if (cur && cur.until > Date.now() && cur.holder !== args.p_holder) return { data: false, error: null };
      db.locks.set(args.p_key, { holder: args.p_holder, until: Date.now() + args.p_ttl_seconds * 1000 });
      return { data: true, error: null };
    }
    if (name === 'trackerapp_release_oauth_lock') {
      db.stats.release++;
      const cur = db.locks.get(args.p_key);
      if (cur && cur.holder === args.p_holder) db.locks.delete(args.p_key);
      return { data: true, error: null };
    }
    throw new Error(`unexpected rpc ${name}`);
  },
};

// trackerapp_oauth_state: the state, replay and claim rows (SupabaseStateStore).
// An upsert with ignoreDuplicates inserts only when the key is absent, in one
// step, as Postgres's ON CONFLICT DO NOTHING does.
db.state = new Map();
db.stateFails = null;
function stateTable() {
  let op = 'select';
  let row = null;
  let opts = {};
  let key = null;
  let returning = false;
  const run = async () => {
    await sleep(db.latencyMs);
    if (db.stateFails && db.stateFails(op, opts)) return { data: null, error: { message: 'fetch failed' } };
    if (op === 'select') {
      const hit = db.state.get(key);
      return hit ? { data: clone(hit), error: null } : { data: null, error: { code: 'PGRST116' } };
    }
    if (op === 'upsert') {
      if (db.state.has(row.key) && opts.ignoreDuplicates) return { data: returning ? [] : null, error: null };
      db.state.set(row.key, clone(row));
      return { data: returning ? [{ key: row.key }] : null, error: null };
    }
    if (op === 'delete') {
      if (key != null) db.state.delete(key);
      return { data: null, error: null };
    }
    throw new Error(`unexpected op ${op}`);
  };
  const api = {
    select() {
      if (op !== 'select') returning = true;
      return api;
    },
    eq(_col, value) {
      key = value;
      return api;
    },
    lt() {
      return api;
    },
    upsert(r, o = {}) {
      op = 'upsert';
      row = r;
      opts = o;
      return api;
    },
    delete() {
      op = 'delete';
      return api;
    },
    single: run,
    then(resolve, reject) {
      return run().then(resolve, reject);
    },
  };
  return api;
}

const supabasePath = require.resolve('../lib/supabase.js');
require.cache[supabasePath] = {
  id: supabasePath,
  filename: supabasePath,
  loaded: true,
  exports: { getSupabaseClient: () => fakeSupabase, isSupabaseAvailable: () => true },
};

// Each "instance" is its own copy of lib/oauth-storage.js (its own in-process
// lock and scope), as two serverless instances are.
const storagePath = require.resolve('../lib/oauth-storage.js');
function loadInstance() {
  delete require.cache[storagePath];
  quiet();
  const storage = require('../lib/oauth-storage.js');
  loud();
  return storage;
}

// A PDS whose refresh tokens are single use: presenting a rotated one is a
// replay, the failure the lock exists to prevent.
const pds = { n: 1, refreshes: 0, replays: 0, refuse: false, latencyMs: 15 };
const ISS = 'https://pds.example';
const serverFactory = {
  async fromIssuer(_iss, authMethod) {
    return {
      authMethod,
      async refresh(tokenSet) {
        await sleep(pds.latencyMs);
        if (pds.refuse || tokenSet.refresh_token !== `rt-${pds.n}`) {
          if (!pds.refuse) pds.replays++;
          throw new OAuthResponseError(new Response(null, { status: 400 }), { error: 'invalid_grant', error_description: 'refresh token replayed' });
        }
        pds.refreshes++;
        pds.n++;
        return { ...tokenSet, access_token: `at-${pds.n}`, refresh_token: `rt-${pds.n}`, expires_at: new Date(Date.now() + 15 * 60e3).toISOString() };
      },
    };
  },
};

// node-dpop-store.js#toDpopKeyStore, which NodeOAuthClient wraps the session
// store in (not exported by the package, so mirrored here).
function toDpopKeyStore(store) {
  return {
    async set(sub, { dpopKey, ...data }) {
      await store.set(sub, { ...data, dpopJwk: dpopKey.privateJwk });
    },
    async get(sub) {
      const result = await store.get(sub);
      if (!result) return undefined;
      const { dpopJwk, ...data } = result;
      return { ...data, dpopKey: await JoseKey.fromJWK(dpopJwk) };
    },
    del: store.del.bind(store),
  };
}

function getterFor(storage) {
  // Runtime#usingLock is the configured requestLock (runtime.js).
  const runtime = { usingLock: storage.requestLock, hasImplementationLock: true };
  return new SessionGetter(toDpopKeyStore(storage.sessionStore), serverFactory, runtime);
}

const DID = 'did:plc:checksessionaaaaaaaaaaaa';
const dpopKey = await JoseKey.generate(['ES256']);
function seed(expiresInMs) {
  db.sessions.set(DID, {
    dpopJwk: dpopKey.privateJwk,
    authMethod: { method: 'private_key_jwt', kid: 'k1' },
    tokenSet: {
      sub: DID,
      iss: ISS,
      aud: ISS,
      scope: 'atproto transition:generic',
      token_type: 'DPoP',
      access_token: `at-${pds.n}`,
      refresh_token: `rt-${pds.n}`,
      expires_at: new Date(Date.now() + expiresInMs).toISOString(),
    },
  });
}
function resetStats() {
  db.stats = { acquire: 0, release: 0, reads: 0, writes: 0, lockReads: 0 };
  pds.refreshes = 0;
  pds.replays = 0;
  db.locks.clear();
}
async function settle(promises) {
  quiet();
  try {
    return await Promise.allSettled(promises);
  } finally {
    loud();
  }
}
const values = (results) => results.filter((r) => r.status === 'fulfilled').map((r) => r.value);
const errors = (results) => results.filter((r) => r.status === 'rejected').map((r) => r.reason);

const A = loadInstance();
const B = loadInstance();
const getA = getterFor(A);
const getB = getterFor(B);

/* ==========================================================================
   1. A token that is not near expiry is read without the lock
   ========================================================================== */
group('1. reads of a fresh token take no lock');
{
  seed(10 * 60e3);
  resetStats();
  const t0 = Date.now();
  const results = await settle([
    ...Array.from({ length: 20 }, () => getA.getSession(DID)),
    ...Array.from({ length: 10 }, () => getB.getSession(DID)),
  ]);
  const elapsed = Date.now() - t0;
  ok(errors(results).length === 0, `no read failed (${errors(results).map((e) => e.message).join('; ')})`);
  ok(values(results).every((s) => s.tokenSet.access_token === `at-${pds.n}`), 'every read has the current access token');
  ok(db.stats.acquire === 0, `no cross-instance lock was taken (acquire RPCs: ${db.stats.acquire})`);
  ok(db.stats.release === 0, `no lock was released (release RPCs: ${db.stats.release})`);
  ok(db.stats.reads <= 2, `parallel reads share a store read per instance (reads: ${db.stats.reads})`);
  ok(db.stats.lockReads <= 2, `and one look at the lock table per instance (lock reads: ${db.stats.lockReads})`);
  ok(pds.refreshes === 0, 'nothing refreshed');
  ok(elapsed < 150, `30 parallel reads finish quickly (${elapsed} ms)`);
  ok(!!db.sessions.get(DID).tokenSet.refresh_token, 'the stored session keeps its refresh token');
}

/* ==========================================================================
   2. A token near expiry refreshes once, under the lock, across instances
   ========================================================================== */
group('2. a token near expiry refreshes exactly once');
{
  seed(5e3);
  resetStats();
  const before = pds.n;
  const results = await settle([
    ...Array.from({ length: 10 }, () => getA.getSession(DID)),
    ...Array.from({ length: 10 }, () => getB.getSession(DID)),
  ]);
  ok(errors(results).length === 0, `no read failed (${errors(results).map((e) => e.message).join('; ')})`);
  ok(pds.refreshes === 1, `one refresh for twenty callers on two instances (refreshes: ${pds.refreshes})`);
  ok(pds.replays === 0, `no refresh token was replayed (replays: ${pds.replays})`);
  ok(db.stats.acquire > 0, 'the refresh took the cross-instance lock');
  ok(values(results).every((s) => s.tokenSet.access_token === `at-${before + 1}`), 'every caller ends on the rotated access token');
  ok(db.sessions.get(DID).tokenSet.refresh_token === `rt-${pds.n}`, 'the stored refresh token is the live one');
  ok(!logged.some((l) => l.includes('Ignoring library delete request')), 'a refresh deferred to the lock is not logged as a delete');
}

/* ==========================================================================
   3. Forced refreshes (after an invalid_token) stay serialized
   ========================================================================== */
group('3. forced refreshes on two instances never replay');
{
  seed(10 * 60e3);
  resetStats();
  logged.length = 0;
  const results = await settle([
    ...Array.from({ length: 3 }, () => getA.getSession(DID, true)),
    ...Array.from({ length: 3 }, () => getB.getSession(DID, true)),
  ]);
  ok(errors(results).length === 0, `no forced refresh failed (${errors(results).map((e) => e.message).join('; ')})`);
  ok(pds.replays === 0, `no refresh token was replayed (replays: ${pds.replays})`);
  ok(pds.refreshes >= 1, `the forced refresh happened (refreshes: ${pds.refreshes})`);
  ok(db.stats.acquire > 0, 'forced refreshes took the cross-instance lock');
  ok(db.sessions.get(DID).tokenSet.refresh_token === `rt-${pds.n}`, 'the stored refresh token is the live one');
  ok(!logged.some((l) => l.includes('Ignoring library delete request')), 'a forced refresh is not logged as a delete');
}

/* ==========================================================================
   4. A read while a refresh runs waits for its rotated token
   ========================================================================== */
group('4. a read during a refresh elsewhere waits for it');
{
  // A forced refresh comes while the token is far from expiry, so only the
  // lock table (or this instance's own lock) says one is running. A read that
  // went ahead would get the token being replaced, which the PDS stops
  // honouring once it has rotated.
  for (let round = 0; round < 5; round++) {
    seed(10 * 60e3);
    resetStats();
    pds.latencyMs = 120;
    const before = pds.n;
    // The reads start once B holds the lock, mid-refresh.
    const holding = (async () => {
      while (!db.locks.size) await sleep(1);
    })();
    const results = await settle([
      getB.getSession(DID, true),
      holding.then(() => getA.getSession(DID)),
      holding.then(() => getB.getSession(DID)),
    ]);
    pds.latencyMs = 15;
    ok(errors(results).length === 0, `round ${round}: no call failed (${errors(results).map((e) => e.message).join('; ')})`);
    ok(pds.refreshes === 1 && pds.replays === 0, `round ${round}: one refresh, no replay (refreshes ${pds.refreshes}, replays ${pds.replays})`);
    const reads = values(results).slice(1).map((s) => s.tokenSet.access_token);
    ok(reads.length === 2 && reads.every((t) => t === `at-${before + 1}`), `round ${round}: reads on either instance end on the rotated token (${reads.join(', ')})`);
  }

  // Once it is over, reads go back to taking no lock.
  resetStats();
  const [after] = await settle([getA.getSession(DID)]);
  ok(after.status === 'fulfilled' && db.stats.acquire === 0, `after the refresh a read takes no lock again (acquire RPCs: ${db.stats.acquire})`);

  // A lock table that can't be read is not taken to mean free.
  db.lockTableFails = true;
  resetStats();
  const [blind] = await settle([getA.getSession(DID)]);
  db.lockTableFails = false;
  ok(blind.status === 'fulfilled' && db.stats.acquire > 0, `a lock table that can't be read sends the read through the lock (acquire RPCs: ${db.stats.acquire})`);
}

/* ==========================================================================
   5. The jitter window: some callers would refresh, some not
   ========================================================================== */
group('5. the jitter window is read under the lock');
{
  for (let round = 0; round < 5; round++) {
    seed(35e3);
    resetStats();
    const results = await settle([
      ...Array.from({ length: 8 }, () => getA.getSession(DID)),
      ...Array.from({ length: 8 }, () => getB.getSession(DID)),
    ]);
    ok(errors(results).length === 0, `round ${round}: no read failed (${errors(results).map((e) => e.message).join('; ')})`);
    ok(pds.replays === 0, `round ${round}: no refresh token was replayed (replays: ${pds.replays})`);
    ok(pds.refreshes <= 1, `round ${round}: at most one refresh (refreshes: ${pds.refreshes})`);
    ok(db.stats.acquire > 0, `round ${round}: a read near expiry waits on the lock`);
  }
}

/* ==========================================================================
   6. The edges: refused refreshes, allowStale, other keys, outside reads
   ========================================================================== */
group('6. edges');
{
  // A refresh the PDS refuses for good surfaces as the library's error, once.
  seed(5e3);
  resetStats();
  pds.refuse = true;
  const [refused] = await settle([getA.getSession(DID)]);
  pds.refuse = false;
  ok(refused.status === 'rejected' && refused.reason instanceof TokenRefreshError, 'a refused refresh rejects with TokenRefreshError');
  ok(db.stats.acquire > 0, 'the refused refresh was attempted under the lock');
  ok(!!db.sessions.get(DID).tokenSet.refresh_token, 'a refused refresh leaves the stored session whole');

  // allowStale (signOut, revoke) never refreshes. An expired token is inside
  // the refresh window, so the read itself waits on the lock.
  seed(-60e3);
  resetStats();
  const [stale] = await settle([getA.getSession(DID, false)]);
  ok(stale.status === 'fulfilled' && stale.value.tokenSet.access_token === `at-${pds.n}`, 'an allowStale read returns the stored token');
  ok(pds.refreshes === 0, 'an allowStale read never refreshes');

  // A store read outside any critical section is the whole session.
  seed(10 * 60e3);
  quiet();
  const outside = await A.sessionStore.get(DID);
  loud();
  ok(outside?.tokenSet?.refresh_token === `rt-${pds.n}`, 'a read outside the lock keeps the refresh token');

  // A lock key the library may add later is always locked.
  resetStats();
  quiet();
  const other = await A.requestLock('some-other-critical-section', async () => 'ran');
  loud();
  ok(other === 'ran', 'an unknown key runs its section');
  ok(db.stats.acquire === 1 && db.stats.release === 1, `an unknown key takes and releases the lock (acquire ${db.stats.acquire}, release ${db.stats.release})`);
}

/* ==========================================================================
   7. upload-blob reads session failures as what they are
   ========================================================================== */
group('7. upload-blob: session and upload errors');
{
  // B is the oauth-storage copy in require.cache, the one the handler loads.
  const validations = [];
  let validation = { userDid: DID, error: null };
  B.frontendSessionStore.validateWithDetails = async (token) => {
    validations.push(token);
    return validation;
  };

  // The OAuth sessions the handler restores: a real @atproto/api Agent runs
  // over each one's fetchHandler, so errors arrive as real XRPCErrors.
  const restores = [];
  const evicted = [];
  let pdsAnswers = [];
  // Restores that come back empty before one works (a store blip, a refresh race).
  let restoreMisses = 0;
  // Restores that throw (strict mode: couldn't be read), and the strict flag each was asked with.
  let restoreThrows = 0;
  let throwFresh = false;
  const stricts = [];
  const xrpcJson = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  const blobRef = { $type: 'blob', ref: { $link: 'bafkreibme22gw2h7y2h7tg2fhqotaqjucnbc24deqo72b6mkl2egezxhvy' }, mimeType: 'image/jpeg', size: 3 };
  const oauthClientPath = require.resolve('../lib/oauth-client.js');
  require.cache[oauthClientPath] = {
    id: oauthClientPath,
    filename: oauthClientPath,
    loaded: true,
    exports: {
      async restoreSession(did, { fresh = false, strict = false } = {}) {
        restores.push(fresh ? 'fresh' : 'cached');
        stricts.push(strict);
        if (restoreThrows > 0 && (!throwFresh || fresh)) {
          restoreThrows--;
          throw new Error('the authorization server did not answer');
        }
        if (restoreMisses > 0) {
          restoreMisses--;
          return null;
        }
        return {
          did,
          async fetchHandler() {
            const next = pdsAnswers.shift();
            return next ? next() : xrpcJson(200, { blob: blobRef });
          },
        };
      },
      evictSession(did) {
        evicted.push(did);
      },
    },
  };
  const handlerPath = require.resolve('../api/oauth/upload-blob.js');
  delete require.cache[handlerPath];
  const uploadBlob = require('../api/oauth/upload-blob.js');

  async function upload() {
    const req = {
      method: 'POST',
      headers: { authorization: 'Bearer tok-1' },
      body: { blob: Buffer.from('abc').toString('base64'), encoding: 'image/jpeg' },
    };
    // Answered once the handler settles, so its logs stay quiet to the end.
    let answer = { status: 'no answer' };
    const resolve = (value) => {
      answer = value;
    };
    {
      const res = {
        statusCode: 200,
        headers: {},
        setHeader(k, v) {
          this.headers[k] = v;
        },
        status(code) {
          this.statusCode = code;
          return this;
        },
        json(body) {
          // What the client receives: a BlobRef serializes to { ref: { $link } }.
          resolve({ status: this.statusCode, body: JSON.parse(JSON.stringify(body)) });
        },
        end() {
          resolve({ status: this.statusCode, body: null });
        },
      };
      quiet();
      try {
        await uploadBlob(req, res);
      } finally {
        loud();
      }
    }
    return answer;
  }
  const invalidToken = () => xrpcJson(401, { error: 'InvalidToken', message: 'Invalid token' });

  validation = { userDid: null, error: 'QUERY_ERROR' };
  let r = await upload();
  ok(r.status === 503 && r.body.code === 'VALIDATION_TRANSIENT_ERROR', `a session store blip is a 503, not a dead session (got ${r.status} ${r.body?.code})`);

  validation = { userDid: null, error: null };
  r = await upload();
  ok(r.status === 401 && r.body.code === 'FRONTEND_SESSION_INVALID', `an unknown session token is 401 FRONTEND_SESSION_INVALID (got ${r.status} ${r.body?.code})`);

  validation = { userDid: DID, error: null };
  restores.length = 0;
  pdsAnswers = [invalidToken];
  r = await upload();
  ok(r.status === 200 && r.body?.data?.blob?.ref?.$link === blobRef.ref.$link, `an Invalid token is retried once on a fresh session (got ${r.status} ${r.body?.code})`);
  ok(restores.join(',') === 'cached,fresh', `the retry re-restores the session fresh (restores: ${restores.join(',')})`);

  restores.length = 0;
  evicted.length = 0;
  pdsAnswers = [invalidToken, invalidToken];
  r = await upload();
  ok(r.status === 401 && r.body.code === 'OAUTH_SESSION_MISSING', `Invalid token twice asks to sign in again (got ${r.status} ${r.body?.code})`);
  ok(evicted.length === 1, 'a dead session is evicted from the per-instance cache');

  pdsAnswers = [() => xrpcJson(400, { error: 'InvalidMimeType', message: 'Invalid mime type: text/html' })];
  r = await upload();
  ok(r.status === 400 && r.body.code === 'InvalidMimeType', `a refused upload keeps its status and code, whatever its words (got ${r.status} ${r.body?.code})`);

  pdsAnswers = [() => xrpcJson(400, { error: 'BlobTooLarge', message: 'This file is too large' })];
  r = await upload();
  ok(r.status === 400 && r.body.code === 'BlobTooLarge', `a blob too large stays a 400 BlobTooLarge (got ${r.status} ${r.body?.code})`);

  pdsAnswers = [() => xrpcJson(401, { error: 'AuthMissing', message: 'Authentication Required' })];
  r = await upload();
  ok(r.status === 401 && r.body.code === 'AuthMissing', `a 401 that is not about the token is passed on, not read as an expired session (got ${r.status} ${r.body?.code})`);

  // A network failure has no HTTP status (XRPCError status 1): it is retried.
  pdsAnswers = [
    () => {
      throw new TypeError('fetch failed');
    },
  ];
  r = await upload();
  ok(r.status === 200 && !!r.body?.data?.blob, `a network failure is retried, not answered with status 1 (got ${r.status} ${r.body?.code})`);

  // B3-3: one restore that comes back empty is retried, as proxy.js does.
  restores.length = 0;
  restoreMisses = 1;
  r = await upload();
  ok(r.status === 200 && !!r.body?.data?.blob, `a restore that misses once is retried, not a sign-in prompt (got ${r.status} ${r.body?.code})`);
  ok(restores.join(',') === 'cached,cached', `the restore ran again (restores: ${restores.join(',')})`);
  restores.length = 0;
  restoreMisses = 3;
  r = await upload();
  ok(r.status === 401 && r.body.code === 'OAUTH_SESSION_MISSING', `still missing after three restores asks to sign in again (got ${r.status} ${r.body?.code})`);
  ok(restores.length === 3, `after three attempts, as proxy.js (restores: ${restores.length})`);
  restoreMisses = 0;

  // B13: a restore that couldn't be read (strict mode throws) is a 503 to try again, never a sign-in.
  restores.length = 0;
  stricts.length = 0;
  restoreThrows = 3;
  r = await upload();
  ok(r.status === 503 && r.body.code === 'VALIDATION_TRANSIENT_ERROR', `a restore that keeps failing to read is a 503, not OAUTH_SESSION_MISSING (got ${r.status} ${r.body?.code})`);
  ok(restores.length === 3 && stricts.length === 3 && stricts.every(Boolean), `tried three times, each in strict mode (restores: ${restores.length}, strict: ${stricts.join(',')})`);
  restoreThrows = 3;
  throwFresh = true;
  restores.length = 0;
  pdsAnswers = [invalidToken];
  r = await upload();
  ok(r.status === 503 && r.body.code === 'VALIDATION_TRANSIENT_ERROR', `an Invalid token whose fresh restore can't be read is a 503, not a dead grant (got ${r.status} ${r.body?.code})`);
  ok(restores.join(',') === 'cached,fresh,fresh,fresh', `the fresh restore tried three times (restores: ${restores.join(',')})`);
  restoreThrows = 0;
  throwFresh = false;
  pdsAnswers = [];
}

// The handlers below read lib/config.js, which reads these when it first loads.
process.env.ENABLE_SPACES = 'true';
process.env.FRONTEND_URL = 'https://app.example';
process.env.OAUTH_REDIRECT_URI = 'https://api.example/oauth/callback';
delete process.env.GROUP_HOSTS;
delete process.env.SPACE_SCOPES;
const putModule = (rel, exports) => {
  const file = require.resolve(rel);
  require.cache[file] = { id: file, filename: file, loaded: true, exports };
};
function fakeRes() {
  let answer = { status: 'no answer' };
  const res = {
    statusCode: 200,
    setHeader() {},
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(body) {
      answer = { status: this.statusCode, body: JSON.parse(JSON.stringify(body)) };
    },
    redirect(code, url) {
      answer = typeof code === 'number' ? { status: code, location: url } : { status: 302, location: code };
    },
    end() {
      answer = { status: this.statusCode, body: null };
    },
  };
  return { res, answer: () => answer };
}

/* ==========================================================================
   8. /oauth/session: a scope it couldn't read is unknown (B1-4)
   ========================================================================== */
group('8. session: an unread scope is unknown, not "no grant"');
{
  B.frontendSessionStore.validateWithDetails = async () => ({ userDid: DID, error: null });
  const stateReads = [];
  const realStateGet = B.stateStore.get.bind(B.stateStore);
  B.stateStore.get = async (key) => {
    stateReads.push(key);
    return realStateGet(key);
  };
  let tokenInfo = async () => {
    throw new Error('The session was deleted by another process');
  };
  let restoreAnswers = [];
  const profileJson = () => new Response(JSON.stringify({ did: DID, handle: 'me.test' }), { status: 200, headers: { 'content-type': 'application/json' } });
  putModule('../lib/oauth-client.js', {
    async restoreSession() {
      const next = restoreAnswers.length ? restoreAnswers.shift() : undefined;
      if (next instanceof Error) throw next;
      if (next === null) return null;
      return { did: DID, fetchHandler: async () => profileJson(), getTokenInfo: (...a) => tokenInfo(...a) };
    },
    evictSession() {},
  });
  const sessionPath = require.resolve('../api/oauth/session.js');
  delete require.cache[sessionPath];
  quiet();
  const sessionApi = require('../api/oauth/session.js');
  loud();
  async function ask() {
    const { res, answer } = fakeRes();
    quiet();
    try {
      await sessionApi({ method: 'GET', headers: { authorization: 'Bearer tok-1' } }, res);
    } finally {
      loud();
    }
    return answer();
  }

  stateReads.length = 0;
  let r = await ask();
  const c = r.body?.capabilities || {};
  ok(r.status === 200 && r.body.oauthSessionMissing === false, `the session itself is fine (got ${r.status} ${r.body?.oauthSessionMissing})`);
  ok(c.scopeUnknown === true && c.spaces === null && c.spaceTypes?.personal === null && c.groups === null, `a scope that couldn't be read is unknown, not false (got ${JSON.stringify(c)})`);
  ok(c.spacesEnv === true && c.spacesRefused === false, 'what the deployment says is still known');
  ok(!stateReads.some((k) => k.startsWith('spaces-refused:')), 'and "refused" is not looked up for a scope nobody read');

  tokenInfo = async () => ({ scope: 'atproto transition:generic' });
  stateReads.length = 0;
  r = await ask();
  const k = r.body?.capabilities || {};
  ok(k.spaces === false && !('scopeUnknown' in k) && k.spaceTypes?.personal === false, `a scope read without a space grant is a known no (got ${JSON.stringify(k)})`);
  ok(stateReads.some((x) => x.startsWith('spaces-refused:')), 'and only then is "refused" looked up');

  restoreAnswers = [null, null, null];
  r = await ask();
  const m = r.body?.capabilities || {};
  ok(r.body?.oauthSessionMissing === true && m.scopeUnknown === true && m.spaces === null, `no OAuth session: missing, and its scope unknown (got ${JSON.stringify(m)})`);

  // B13: a restore that couldn't be read says nothing about the session: a 503, as a store blip is.
  const unread = () => new Error('the authorization server did not answer');
  restoreAnswers = [unread(), unread(), unread()];
  r = await ask();
  ok(r.status === 503 && r.body?.code === 'VALIDATION_TRANSIENT_ERROR' && r.body?.oauthSessionMissing === undefined, `a restore that couldn't be read is a 503, not oauthSessionMissing (got ${r.status} ${r.body?.code} ${r.body?.oauthSessionMissing})`);
  restoreAnswers = [unread(), null, { did: DID }];
  r = await ask();
  ok(r.status === 200 && r.body?.oauthSessionMissing === false, `one failed read, then the session: restored (got ${r.status} ${r.body?.oauthSessionMissing})`);
  restoreAnswers = [];

  B.stateStore.get = realStateGet;
}

/* ==========================================================================
   9. /oauth/callback: two requests for one callback redeem the code once (B3-4)
   ========================================================================== */
group('9. callback: one redemption per state');
{
  // The claim itself: of concurrent claims, exactly one wins.
  quiet();
  const claims = await Promise.all([1, 2, 3].map(() => B.stateStore.claim('pending:race', { at: 1 }, 60e3)));
  loud();
  ok(claims.filter(Boolean).length === 1, `one of three concurrent claims wins (got ${claims.join(',')})`);

  // handleCallback as the library runs it: read the state, delete it, then
  // redeem the code at the authorization server (slowly).
  const exchanges = [];
  let exchangeMs = 300;
  let minted = 0;
  B.frontendSessionStore.create = async () => `fs-token-${++minted}`;
  putModule('../lib/oauth-client.js', {
    async handleCallback(params) {
      const key = params.get('state');
      const stored = await B.stateStore.get(key);
      if (!stored) throw Object.assign(new Error('Authentication failed: Unknown authorization session "x"'), { state: null });
      await B.stateStore.del(key);
      exchanges.push(key);
      await sleep(exchangeMs);
      return { userDID: DID, state: JSON.stringify({ redirect_uri: 'https://app.example/x?signin=n1', spaces: 'off', handle: 'me.test' }) };
    },
  });
  putModule('../lib/oauth-storage.js', B);
  const callbackPath = require.resolve('../api/oauth/callback.js');
  delete require.cache[callbackPath];
  quiet();
  const callback = require('../api/oauth/callback.js');
  loud();
  async function call(state, ua = 'ua-phone') {
    const { res, answer } = fakeRes();
    await callback({ method: 'GET', url: `/oauth/callback?state=${state}&code=c&iss=x`, headers: { 'user-agent': ua } }, res);
    return answer();
  }
  const sessionOf = (r) => (r.location ? new URL(r.location).searchParams.get('session') : null);

  db.state.set('st-1', { key: 'st-1', state_data: { iss: 'x' }, expires_at: new Date(Date.now() + 60e3).toISOString() });
  quiet();
  const [one, two] = await Promise.all([call('st-1'), call('st-1')]);
  loud();
  ok(exchanges.filter((k) => k === 'st-1').length === 1, `two overlapping callbacks redeem the code once (redeemed ${exchanges.filter((k) => k === 'st-1').length} times)`);
  ok(sessionOf(one) && sessionOf(one) === sessionOf(two) && minted === 1, `both land signed in on the one session (got ${sessionOf(one)}, ${sessionOf(two)}; ${minted} minted)`);
  ok(new URL(two.location).searchParams.get('signin') === 'n1', 'the replay keeps the return address');

  // The request holding the claim died before redeeming anything: after the
  // wait, the other redeems the code itself.
  db.state.set('st-2', { key: 'st-2', state_data: { iss: 'x' }, expires_at: new Date(Date.now() + 60e3).toISOString() });
  db.state.set('pending:st-2', { key: 'pending:st-2', state_data: { at: 1 }, expires_at: new Date(Date.now() + 60e3).toISOString() });
  quiet();
  const orphan = await call('st-2');
  loud();
  ok(exchanges.includes('st-2') && !!sessionOf(orphan), `an abandoned claim does not strand the sign-in (got ${orphan.status} ${orphan.location})`);

  // A store that can't take the claim: the sign-in goes on, as before claims.
  db.state.set('st-3', { key: 'st-3', state_data: { iss: 'x' }, expires_at: new Date(Date.now() + 60e3).toISOString() });
  db.stateFails = (op, opts) => op === 'upsert' && opts.ignoreDuplicates;
  quiet();
  const unclaimed = await call('st-3');
  loud();
  db.stateFails = null;
  ok(exchanges.includes('st-3') && !!sessionOf(unclaimed), `a claim the store refuses does not refuse the sign-in (got ${unclaimed.status} ${unclaimed.location})`);

  // A made-up state still answers at once.
  const t = Date.now();
  quiet();
  const junk = await call('st-junk');
  loud();
  ok(Date.now() - t < 1000 && new URL(junk.location).searchParams.get('error') === 'expired', `a state we never issued answers at once (${Date.now() - t} ms, ${junk.location})`);
}

/* ==========================================================================
   10. A space declaration that couldn't be looked up is not a refusal (critic-2)
   ========================================================================== */
group('10. callback: a failed declaration lookup is never remembered as "refused"');
{
  const callback = require('../api/oauth/callback.js');
  const login = require('../api/oauth/login.js');
  const allowed = (u) => {
    try {
      return new URL(u).origin === 'https://app.example';
    } catch {
      return false;
    }
  };
  const base = { frontendUrl: 'https://app.example', loginUrl: 'https://api.example/oauth/login', isAllowedFrontend: allowed };
  const st = { handle: 'alice.test', redirect_uri: 'https://app.example/x?signin=n2', spaces: 'on' };
  const D = (o) => callback.callbackFailureRedirect({ ...base, appState: st, ...o });
  // What the retry's own state says, read as login.js reads its query.
  const retryState = (decision) => {
    const q = Object.fromEntries(new URL(decision.location).searchParams);
    return login.loginPlan(q, { spacesEnabled: true, frontendUrl: 'https://app.example', isAllowedFrontend: allowed }).state;
  };

  const lookup = D({ errorCode: 'invalid_scope', errorDescription: 'Unable to retrieve space declarations' });
  ok(lookup.kind === 'retry-without-spaces' && lookup.remembered === false, `a declaration lookup that failed at consent: sign in without spaces, not remembered (got ${lookup.kind} ${lookup.remembered})`);
  ok(new URL(lookup.location).searchParams.get('spaces') === 'off' && retryState(lookup).fallback === undefined, `... its retry is no fallback, so no "refused" flag (got ${new URL(lookup.location).search})`);
  const atToken = D({ errorCode: 'invalid_request', errorDescription: 'Could not resolve Lexicon for NSID to.atpota.tracker.group' });
  ok(atToken.kind === 'retry-without-spaces' && retryState(atToken).fallback === undefined, 'a declaration lookup that failed at token issuance: the same');

  const refused = D({ errorCode: 'invalid_scope', errorDescription: 'Unsupported scope "space:to.atpota.tracker.personal"' });
  ok(refused.kind === 'retry-without-spaces' && refused.remembered === true && retryState(refused).fallback === true, `a server that refuses the grants themselves is remembered (got ${refused.remembered} ${retryState(refused).fallback})`);
  ok(D({ errorCode: 'invalid_scope' }).remembered === true, 'an invalid_scope with no description is a refusal');
}

/* ==========================================================================
   11. lib/oauth-client.js: a restore that couldn't be read, in strict mode (B13)
   ========================================================================== */
group('11. oauth-client: strict restores throw what says nothing about the grant');
{
  const { FetchRequestError, OAuthResponseError: OAuthError, TokenRefreshError: RefreshError, TokenRevokedError } = require('@atproto/oauth-client-node');
  const clientPath = require.resolve('../lib/oauth-client.js');
  const savedClient = require.cache[clientPath];
  delete require.cache[clientPath];
  quiet();
  const oc = require('../lib/oauth-client.js');
  await oc.initPromise;
  loud();
  const T = typeof oc.isTransientRestoreError === 'function' ? oc.isTransientRestoreError : () => 'missing';
  const DIDX = 'did:plc:checksessionstrictaaaaa';
  const refused = new RefreshError(DIDX, 'The session was deleted by another process');
  const down = new FetchRequestError(new Request('https://pds.example/oauth/token'), undefined, undefined, { cause: Object.assign(new Error('connect'), { code: 'ECONNREFUSED' }) });
  const busy = new OAuthError(new Response(null, { status: 503 }), { error: 'server_error' });
  const badClient = new OAuthError(new Response(null, { status: 400 }), { error: 'invalid_client' });
  ok(T(refused) === false, 'no stored session (TokenRefreshError) is not transient');
  ok(T(new TokenRevokedError(DIDX)) === false, 'a revoked token is not transient');
  ok(T(down) === true, `the network failing during a refresh is transient (got ${T(down)})`);
  ok(T(busy) === true, `an authorization server answering 503 is transient (got ${T(busy)})`);
  ok(T(badClient) === false, 'a 400 from the authorization server is a definite answer, not transient');
  ok(T(Object.assign(new Error('timed out'), { name: 'TimeoutError' })) === true, 'a timeout is transient');
  ok(T(new Error('wrapped', { cause: busy })) === true, 'found down the causes');
  ok(T(new RefreshError(DIDX, 'The session was revoked', { cause: busy })) === false, 'a session error stays one whatever its cause');

  const answers = [];
  const savedImpl = oc.client;
  oc.client = { async restore() { const a = answers.shift(); if (a instanceof Error) throw a; return a; } };
  const tryRestore = async (opts) => {
    quiet();
    try {
      return { session: await oc.restoreSession(DIDX, opts) };
    } catch (e) {
      return { threw: e };
    } finally {
      loud();
    }
  };
  answers.push(down);
  let x = await tryRestore({ fresh: true, strict: true });
  ok(x.threw === down, `strict: a network failure is thrown (got ${x.threw ? 'thrown' : JSON.stringify(x.session)})`);
  answers.push(down);
  x = await tryRestore({ fresh: true });
  ok(!x.threw && x.session === null, 'not strict: still null, as before');
  answers.push(refused);
  x = await tryRestore({ fresh: true, strict: true });
  ok(!x.threw && x.session === null, 'strict: no stored session is null (missing), not thrown');
  answers.push(badClient);
  x = await tryRestore({ fresh: true, strict: true });
  ok(!x.threw && x.session === null, 'strict: a definite refusal is null');
  oc.client = savedImpl;
  if (savedClient) require.cache[clientPath] = savedClient;
  else delete require.cache[clientPath];
}

console.log('');
if (failures) {
  console.error(`check-session: ${failures} of ${checks} checks failed`);
  process.exit(1);
}
console.log(`check-session: ${checks} checks passed`);
