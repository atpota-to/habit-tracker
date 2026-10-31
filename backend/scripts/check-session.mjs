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
 *     retries an "Invalid token" once on a fresh session, and otherwise keeps
 *     the PDS's own status and error code.
 * No network, no Supabase.
 *
 *   node scripts/check-session.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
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
  const xrpcJson = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  const blobRef = { $type: 'blob', ref: { $link: 'bafkreibme22gw2h7y2h7tg2fhqotaqjucnbc24deqo72b6mkl2egezxhvy' }, mimeType: 'image/jpeg', size: 3 };
  const oauthClientPath = require.resolve('../lib/oauth-client.js');
  require.cache[oauthClientPath] = {
    id: oauthClientPath,
    filename: oauthClientPath,
    loaded: true,
    exports: {
      async restoreSession(did, { fresh = false } = {}) {
        restores.push(fresh ? 'fresh' : 'cached');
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
}

console.log('');
if (failures) {
  console.error(`check-session: ${failures} of ${checks} checks failed`);
  process.exit(1);
}
console.log(`check-session: ${checks} checks passed`);
