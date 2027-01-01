#!/usr/bin/env node
/**
 * check-refresh-lock — when the OAuth client takes an account's lock
 * (lib/refresh-lock.js). No network and no Supabase: the real
 * api/oauth/proxy.js, lib/ and @atproto/oauth-client, several copies of them
 * side by side as Vercel runs them, over one in-memory database and one fake
 * host whose refresh tokens work once and whose old tokens stop working then.
 *
 *   node scripts/check-refresh-lock.mjs     (npm run check runs it too)
 *   → exits 0 when every check passes
 *
 * What it holds to: reads at once take no lock, and each still reads the row
 * itself; tokens near their end, past it or refused by the host are refreshed
 * once and every read is answered, and those of a refresh or a sign-in that came
 * meanwhile are left alone; no refresh token is ever spent twice; a
 * sign-out and a deletion wait for a refresh under way and give back what it
 * got; a group's sessions go by the same rules; /oauth/session says where the
 * account's writes go as the row has it now; and the library is the version
 * this was written against, or the server doesn't start.
 */

import Module, { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');
const { JoseKey } = require('@atproto/jwk-jose');
const oauthNode = require('@atproto/oauth-client-node');

const say = console.log.bind(console);
const shout = console.error.bind(console);
for (const level of ['log', 'info', 'warn', 'error', 'debug']) console[level] = () => {};
for (const k of Object.keys(process.env)) if (/^(OAUTH_|ENABLE_|NATIVE_|SUPABASE_|BASE_URL|VERCEL)/.test(k)) delete process.env[k];
Object.assign(process.env, { NODE_ENV: 'test', ENABLE_SPACES: 'true', ENABLE_GROUPS: 'true', FRONTEND_URL: 'https://app.example', OAUTH_CLIENT_ID: 'https://backend.example/oauth-client-metadata.json', OAUTH_REDIRECT_URI: 'https://backend.example/oauth/callback' });

let failures = 0;
let checks = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; shout(`  ✗ ${what}`); } };
async function group(name, fn) {
  const before = failures;
  try {
    await fn();
  } catch (e) {
    failures++;
    shout(`  ✗ ${name} threw: ${e.stack || e}`);
  }
  say(`${failures === before ? '✓' : '✗'} ${name}`);
}
const wait = (ms) => new Promise((resolve) => { setTimeout(resolve, ms); });
const until = async (test) => { for (let i = 0; i < 400 && !test(); i++) await wait(5); return test(); };
const thrown = (work) => work().then(() => null, (e) => e);

const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const CREW = 'did:plc:crewcrewcrewcrewcrewcrew';
const HOST = 'https://host.example';
const MINUTE = 60_000;
const DPOP = (await JoseKey.generate(['ES256'])).privateJwk;
const NEW_DPOP = (await JoseKey.generate(['ES256'])).privateJwk;

/* ── The one database and the one host every copy shares ─────────────────── */

/** Accounts signed in at the host, by the key of the row that holds their tokens: { [key]: { sub, left } }, `left` in ms. */
function world(accounts) {
  const w = { rows: new Map(), locks: new Map(), took: 0, gave: 0, reads: 0, writes: 0, grants: new Map(), refreshed: 0, spentAgain: 0, asked: 0, refused: 0, revoked: [], gate: null, late: null };
  for (const [key, { sub, left }] of Object.entries(accounts)) {
    w.grants.set(key, { n: 0, good: true });
    w.rows.set(key, { authMethod: { method: 'none' }, dpopJwk: DPOP, tokenSet: { iss: HOST, sub, aud: `${HOST}/`, scope: 'atproto', token_type: 'DPoP', access_token: `at/${key}/0`, refresh_token: `rt/${key}/0`, ...(left === null ? {} : { expires_at: new Date(Date.now() + left).toISOString() }) } });
  }

  const sessions = (op) => {
    const hit = [...w.rows.keys()].filter((k) => (op.eq === undefined || k === op.eq) && (op.like === undefined || k.startsWith(op.like.replace(/\\(.)/g, '$1').slice(0, -1))));
    if (op.kind === 'update') { w.writes++; hit.forEach((k) => w.rows.set(k, structuredClone(op.row.session_data))); return { data: hit.map((sub) => ({ sub })), error: null }; }
    if (op.kind === 'delete') { hit.forEach((k) => w.rows.delete(k)); return { data: null, error: null }; }
    if (!op.single) return { data: hit.map((sub) => ({ sub })), error: null };
    w.reads++;
    return hit.length ? { data: { session_data: structuredClone(w.rows.get(hit[0])) }, error: null } : { data: null, error: { code: 'PGRST116' } };
  };
  const from = (table) => {
    const op = { kind: 'select' };
    const answer = () => {
      if (table === 'trackerapp_oauth_sessions') return sessions(op);
      // A sign-in on its way back from the host, `op.eq` its state.
      if (table === 'trackerapp_oauth_state') return op.single && !op.eq.includes(':') ? { data: { state_data: { iss: HOST, authMethod: { method: 'none' }, dpopJwk: NEW_DPOP, verifier: 'v', appState: null }, expires_at: new Date(Date.now() + MINUTE).toISOString() }, error: null } : { data: { state_data: { personDid: ANN }, expires_at: new Date(Date.now() + MINUTE).toISOString() }, error: null };
      if (table === 'trackerapp_frontend_sessions') return { data: { token: op.eq, user_did: op.eq, expires_at: new Date(Date.now() + 1e9).toISOString() }, error: null };
      throw new Error(table);
    };
    const q = {
      select: () => q,
      upsert: (row) => Object.assign(op, { kind: 'update', eq: row.sub, row }) && q,
      update: (row) => Object.assign(op, { kind: 'update', row }) && q,
      delete: () => Object.assign(op, { kind: 'delete' }) && q,
      eq: (_, v) => Object.assign(op, { eq: v }) && q,
      like: (_, v) => Object.assign(op, { like: v }) && q,
      single: () => Object.assign(op, { single: true }) && q,
      then: (yes, no) => wait(2).then(answer).then(yes, no),
    };
    return q;
  };
  const rpc = async (name, { p_key: key, p_holder: holder }) => {
    await wait(1);
    if (name === 'trackerapp_release_oauth_lock') { w.gave++; if (w.locks.get(key) === holder) w.locks.delete(key); return { data: null, error: null }; }
    if (w.locks.has(key)) return { data: false, error: null };
    w.took++;
    w.locks.set(key, holder);
    return { data: true, error: null };
  };
  w.supabase = { getSupabaseClient: () => ({ from, rpc }), isSupabaseAvailable: () => true };

  const json = (status, body, headers = {}) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', ...headers } });
  const ask = async (input, init) => {
    const request = new Request(input, init);
    const url = new URL(request.url);
    const body = request.body ? await request.text() : '';
    await wait(1);
    if (url.pathname === '/.well-known/oauth-protected-resource') return json(200, { resource: HOST, authorization_servers: [HOST] });
    if (url.pathname === '/.well-known/oauth-authorization-server') {
      return json(200, {
        issuer: HOST, authorization_endpoint: `${HOST}/oauth/authorize`, token_endpoint: `${HOST}/oauth/token`, revocation_endpoint: `${HOST}/oauth/revoke`, pushed_authorization_request_endpoint: `${HOST}/oauth/par`, require_pushed_authorization_requests: true,
        response_types_supported: ['code'], token_endpoint_auth_methods_supported: ['none'], dpop_signing_alg_values_supported: ['ES256'], client_id_metadata_document_supported: true, scopes_supported: ['atproto'],
      });
    }
    if (url.hostname === 'plc.directory') return json(200, { id: decodeURIComponent(url.pathname.slice(1)), service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: HOST }] });
    const form = body.startsWith('{') ? JSON.parse(body) : Object.fromEntries(new URLSearchParams(body));
    if (url.pathname === '/oauth/revoke') { w.revoked.push(form.token); return json(200, {}); }
    if (form.grant_type === 'authorization_code') return json(200, { access_token: 'at/new/0', refresh_token: 'rt/new/0', token_type: 'DPoP', scope: 'atproto more', sub: form.code, member: ANN, expires_in: 3600 });
    if (url.pathname === '/oauth/token') {
      const [, key, n] = form.refresh_token.split('/');
      const grant = w.grants.get(key);
      if (Number(n) !== grant.n) { w.spentAgain++; return json(400, { error: 'invalid_grant' }); }
      grant.n++; // spent, and the tokens before it are over
      grant.good = true;
      w.refreshed++;
      await w.gate;
      return json(200, { access_token: `at/${key}/${grant.n}`, refresh_token: `rt/${key}/${grant.n}`, token_type: 'DPoP', scope: 'atproto', sub: w.rows.get(key)?.tokenSet.sub ?? key, expires_in: 3600 });
    }
    w.asked++;
    const [, key, n] = (request.headers.get('authorization') || '').split(' ')[1].split('/');
    const grant = w.grants.get(key);
    const proof = JSON.parse(Buffer.from(request.headers.get('dpop').split('.')[0], 'base64url').toString());
    if (grant.good && Number(n) === grant.n && (!grant.key || proof.jwk.x === grant.key)) return json(200, { records: [], cursor: undefined });
    const late = w.refused++ === 0 && w.late;
    if (late) await late;
    return json(401, { error: 'invalid_token', message: 'Invalid token' }, { 'WWW-Authenticate': 'DPoP error="invalid_token"' });
  };
  w.hosts = { ...require('../lib/hosts.js'), publicFetch: ask, ownHostFetch: ask };
  return w;
}

/** One copy of the server: its modules read anew, over `w`. */
function copy(w, more = {}) {
  for (const id of Object.keys(require.cache)) {
    if (id.startsWith(join(BACKEND, 'lib')) || id.startsWith(join(BACKEND, 'api'))) delete require.cache[id];
  }
  const stubs = { './supabase': w.supabase, './hosts': w.hosts, ...more };
  const original = Module._load;
  Module._load = function (request, ...rest) {
    const name = request.startsWith('.') ? `./${request.split('/').pop()}` : request;
    return Object.hasOwn(stubs, name) ? stubs[name] : original.call(this, request, ...rest);
  };
  try {
    return { proxy: require('../api/oauth/proxy.js'), session: require('../api/oauth/session.js'), client: require('../lib/oauth-client.js'), groups: require('../lib/group-oauth.js') };
  } finally {
    Module._load = original;
  }
}

async function get(handler, did, { headers = {}, query = {} } = {}) {
  const res = { statusCode: 200, setHeader: () => res, status: (c) => { res.statusCode = c; return res; }, json: (b) => { res.body = b; return res; }, end: () => res };
  await handler({ method: 'GET', headers: { authorization: `Bearer ${did}`, ...headers }, query }, res);
  return res;
}
/** A read through the proxy, as the app makes it. */
const read = (server, did = ANN) => get(server.proxy, did, { headers: { 'x-xrpc-method': 'com.atproto.repo.listRecords' }, query: { repo: did, collection: 'app.ethogram.entry' } });
const COPIES = 3;
const READS = 12;
const copies = (w) => Array.from({ length: COPIES }, () => copy(w));
const readAll = async (servers) => (await Promise.all(Array.from({ length: READS }, (_, i) => read(servers[i % servers.length])))).filter((r) => r.statusCode === 200).length;

/* ── Reading ─────────────────────────────────────────────────────────────── */

await group(`${READS} reads at once over ${COPIES} copies, tokens good: no lock, and the row read for each`, async () => {
  for (const left of [50 * MINUTE, 50_000]) {
    const w = world({ [ANN]: { sub: ANN, left } });
    const servers = copies(w);
    ok(await readAll(servers) === READS && w.asked === READS, 'every one is answered');
    ok(w.took === 0, `no copy takes the lock to begin with (${w.took} did, ${left / 1000} s left)`);
    w.reads = 0;
    ok(await readAll(servers) === READS && w.took === 0, `nor once its session is held (${w.took})`);
    ok(w.reads === READS, `each reads the row, none shares another's (${w.reads})`);
    ok(w.refreshed === 0 && w.writes === 0, 'and nothing is refreshed');
  }
});

await group('a session held here does nothing once its row is gone', async () => {
  const w = world({ [ANN]: { sub: ANN, left: 50 * MINUTE } });
  const server = copy(w);
  ok((await read(server)).statusCode === 200 && w.asked === 1, 'a first read, and the session is held');
  w.rows.delete(ANN);
  ok((await read(server)).statusCode !== 200 && w.asked === 1, 'the next never reaches the host');
  // A row that is someone else's, or that can't be read: the library's own refusal.
  const odd = world({ [ANN]: { sub: BEN, left: 50 * MINUTE } });
  ok((await thrown(async () => (await copy(odd).client.ensureInitialized()).sessionGetter.getSession(ANN))) instanceof Error && odd.asked === 0, 'tokens that name another account are refused');
});

await group('/oauth/session: the address of the account\'s host, as its row has it now', async () => {
  const real = globalThis.fetch;
  globalThis.fetch = async () => new Response('{}', { status: 502 }); // no profile
  try {
    const w = world({ [ANN]: { sub: ANN, left: 50 * MINUTE } });
    const server = copy(w);
    const { tokenSet } = w.rows.get(ANN);
    const pds = async () => {
      const { statusCode, body } = await get(server.session, ANN);
      ok(statusCode === 200 && body.authenticated === true && body.oauthSessionMissing === false && Object.hasOwn(body, 'pds'), 'signed in, and it says');
      ok(!/(at|rt)\/did/.test(JSON.stringify(body)), 'and never a token');
      return body.pds;
    };
    ok(await pds() === HOST, 'an https origin with no slash at the end, to put a path after');
    // The session is held here now. They sign in again elsewhere, at a new host.
    for (const [aud, says] of [
      ['https://new.example/', 'https://new.example'], ['https://home.example:8443/', 'https://home.example:8443'], ['http://localhost:2583/', null],
      ['https://a:b@new.example/', null], ['did:web:new.example', null], ['', null], [undefined, null],
    ]) {
      w.rows.get(ANN).tokenSet = { ...tokenSet, aud };
      const said = await pds();
      ok(said === says, `${aud}: ${said}`);
    }
    w.rows.delete(ANN);
    ok((await get(server.session, ANN)).body.pds === null, 'no row: null');
  } finally {
    globalThis.fetch = real;
  }
});

/* ── Refreshing ──────────────────────────────────────────────────────────── */

await group('tokens near their end, or past it: one refresh between all the copies, and every read answered', async () => {
  for (const [name, left] of [['five seconds left', 5000], ['an hour past', -60 * MINUTE]]) {
    const w = world({ [ANN]: { sub: ANN, left } });
    const answered = await readAll(copies(w));
    ok(answered === READS, `${name}: ${answered} of ${READS} answered`);
    ok(w.refreshed === 1 && w.spentAgain === 0, `${name}: the refresh token is spent once (${w.refreshed} refreshes, ${w.spentAgain} again)`);
    ok(w.took > 0 && w.took === w.gave, `${name}: under the lock, which is given back`);
    ok(w.refused === 0, `${name}: the host is never asked with the old tokens (${w.refused})`);
  }
  // Between the library's 40 seconds and ours: under the lock, and left alone.
  const w = world({ [ANN]: { sub: ANN, left: 42_500 } });
  ok((await read(copy(w))).statusCode === 200 && w.took > 0 && w.refreshed === 0, '42 seconds left: read under the lock, not refreshed');
  const undated = world({ [ANN]: { sub: ANN, left: null } });
  ok((await read(copy(undated))).statusCode === 200 && undated.took > 0, 'tokens that don\'t say when they end: the library\'s own way');
});

await group('tokens the host refuses though they have time left: one refresh between all the copies, and every read answered', async () => {
  const w = world({ [ANN]: { sub: ANN, left: 50 * MINUTE } });
  const servers = copies(w);
  await readAll(servers);
  w.grants.get(ANN).good = false;
  let open;
  w.gate = new Promise((resolve) => { open = resolve; });
  const reading = readAll(servers);
  ok(await until(() => w.refused === READS && w.refreshed === 1), `every copy is refused before the first refresh ends (${w.refused})`);
  await wait(60);
  open();
  ok(await reading === READS, 'every one is answered');
  ok(w.refreshed === 1 && w.spentAgain === 0, `${w.refreshed} refreshes, no token spent again (${w.spentAgain})`);
  w.grants.get(ANN).good = false;
  ok(await readAll(servers) === READS && w.refreshed > 1 && w.spentAgain === 0, 'the new tokens refused in their turn are replaced too');
});

await group('refused, and the answer comes back once another copy has refreshed: what it got is used, not replaced', async () => {
  const w = world({ [ANN]: { sub: ANN, left: 50 * MINUTE } });
  const [here, there] = copies(w);
  await Promise.all([read(here), read(there)]);
  w.grants.get(ANN).good = false;
  let answer;
  w.late = new Promise((resolve) => { answer = resolve; });
  const slow = read(here);
  ok(await until(() => w.refused === 1), 'one is refused, and its answer is on its way');
  ok((await read(there)).statusCode === 200 && w.refreshed === 1, 'another copy refreshes meanwhile');
  const took = w.took;
  answer();
  ok((await slow).statusCode === 200 && w.refreshed === 1 && w.took === took, `the first is answered with those tokens, no lock taken (${w.refreshed} refreshes)`);
});

await group('a session held from before a new sign-in: refused for its key, and the new tokens are left alone', async () => {
  const w = world({ [ANN]: { sub: ANN, left: 50 * MINUTE } });
  const servers = copies(w);
  await readAll(servers);
  w.rows.get(ANN).dpopJwk = NEW_DPOP;
  w.grants.get(ANN).key = NEW_DPOP.x;
  ok(await readAll(servers) === READS && w.refused > 0, 'every read is answered');
  ok(w.refreshed === 0 && w.took === 0, `nothing is refreshed, and no lock taken (${w.refreshed}, ${w.took})`);
});

await group('the library never refreshes on its own with as long left as we read without the lock', async () => {
  const { FRESH_MS } = require('../lib/refresh-lock.js');
  const { sessionGetter } = await copy(world({})).client.ensureInitialized();
  const real = Math.random;
  try {
    Math.random = () => 1 - Number.EPSILON;
    const stale = (left) => sessionGetter.options.isStale(ANN, { tokenSet: { expires_at: new Date(Date.now() + left).toISOString() } });
    ok(stale(FRESH_MS - 5000 - 500) === true && stale(FRESH_MS - 5000 + 500) === false, 'at most 40 seconds, which leaves five');
  } finally {
    Math.random = real;
  }
});

/* ── Signing out ─────────────────────────────────────────────────────────── */

/** `end` while another copy's refresh waits at the host: what was given back, before it ended and after. */
async function endWhileRefreshing(w, refresh, end) {
  let open;
  w.gate = new Promise((resolve) => { open = resolve; });
  const refreshing = refresh();
  ok(await until(() => w.refreshed === 1), 'a refresh is under way');
  const ending = end();
  await wait(60);
  const early = [...w.revoked];
  open();
  await Promise.all([refreshing, ending]);
  return { early, revoked: w.revoked };
}

await group('a sign-out and a deletion wait for a refresh under way, and give back what it got', async () => {
  for (const [why, left] of [['past their end', -MINUTE], ['refused with time left', 50 * MINUTE]]) {
    for (const [name, end] of [['a sign-out', (c) => c.revokeSession(ANN)], ['a deletion', (c) => c.endTokens(ANN)]]) {
      const w = world({ [ANN]: { sub: ANN, left } });
      w.grants.get(ANN).good = false;
      const [here, there] = [copy(w), copy(w)];
      const { early, revoked } = await endWhileRefreshing(w, () => read(there), () => end(here.client));
      ok(early.length === 0, `${name}, tokens ${why}: nothing is given back while it lasts (${early})`);
      ok(revoked.join() === `at/${ANN}/1`, `${name}, tokens ${why}: the new tokens are (${revoked})`);
      ok(w.rows.get(ANN).tokenSet.access_token === `at/${ANN}/1`, `${name}, tokens ${why}: which were kept`);
    }
  }
});

/* ── Sessions as a group ─────────────────────────────────────────────────── */

const keyOf = (person) => `group:${person}::${CREW}`;

await group('sessions as a group: two people at once take no lock, and what they give back is the latest', async () => {
  const w = world({ [keyOf(ANN)]: { sub: CREW, left: 50 * MINUTE }, [keyOf(BEN)]: { sub: CREW, left: 50 * MINUTE } });
  const servers = copies(w);
  const sessions = await Promise.all(servers.flatMap((s) => [s.groups.restoreGroupSession(ANN, CREW), s.groups.restoreGroupSession(BEN, CREW)]));
  const answers = await Promise.all(sessions.map((s) => s.fetchHandler('/xrpc/com.atproto.space.listRecords')));
  ok(answers.every((a) => a.status === 200) && w.took === 0, `each is answered, with no lock (${w.took})`);
  for (const [name, end] of [['one group', (s) => s.groups.forgetGroupSession(ANN, CREW)], ['every group', (s) => s.groups.forgetAllGroupSessions(ANN)]]) {
    const g = world({ [keyOf(ANN)]: { sub: CREW, left: 50 * MINUTE }, [keyOf(BEN)]: { sub: CREW, left: 50 * MINUTE } });
    g.grants.get(keyOf(ANN)).good = false;
    const [here, there] = [copy(g), copy(g)];
    const session = await there.groups.restoreGroupSession(ANN, CREW);
    const { early, revoked } = await endWhileRefreshing(g, () => session.fetchHandler('/xrpc/com.atproto.space.listRecords'), () => end(here));
    ok(early.length === 0 && revoked.join() === `at/${keyOf(ANN)}/1`, `leaving ${name}: once the refresh has ended, with what it got (${early}; ${revoked})`);
    ok(!g.rows.has(keyOf(ANN)) && g.rows.has(keyOf(BEN)), `leaving ${name}: their row goes, and nobody else's`);
  }
});

await group('a new sign-in waits for a refresh under way too, and its own tokens are what is kept', async () => {
  const back = (did) => new URLSearchParams({ state: 'returning', code: did });
  for (const [name, key, sub, end] of [
    ['an account', ANN, ANN, (s) => s.client.handleCallback(back(ANN))],
    ['a group', keyOf(ANN), CREW, (s) => s.groups.finishGroupSignIn(back(CREW))],
  ]) {
    const w = world({ [key]: { sub, left: 50 * MINUTE } });
    w.grants.get(key).good = false;
    const [here, there] = [copy(w), copy(w)];
    const session = await (sub === ANN ? there.client.restoreSession(ANN) : there.groups.restoreGroupSession(ANN, CREW));
    const { early, revoked } = await endWhileRefreshing(w, () => session.fetchHandler('/xrpc/com.atproto.repo.listRecords'), () => end(here));
    ok(early.length === 0 && revoked.join() === `at/${key}/1`, `${name}: the sign-in before is given back as the refresh left it (${early}; ${revoked})`);
    ok(w.rows.get(key).tokenSet.access_token === 'at/new/0', `${name}: and the new one is kept (${w.rows.get(key).tokenSet.access_token})`);
  }
});

/* ── The library ─────────────────────────────────────────────────────────── */

await group('a library without what this stands in for: the server says so and doesn\'t start', async () => {
  for (const missing of ['getSession', 'getStored', 'options', 'sessionGetter', 'fetch']) {
    class Other extends oauthNode.NodeOAuthClient {
      constructor(options) {
        super(options);
        if (missing === 'sessionGetter' || missing === 'fetch') delete this[missing];
        else this.sessionGetter[missing] = undefined;
      }
    }
    const server = copy(world({ [keyOf(ANN)]: { sub: CREW, left: 50 * MINUTE } }), { '@atproto/oauth-client-node': { ...oauthNode, NodeOAuthClient: Other } });
    const main = await thrown(() => server.client.ensureInitialized());
    ok(/refresh-lock/.test(main?.message), `no ${missing}: the sign-in client (${main})`);
    const asGroup = await thrown(() => server.groups.restoreGroupSession(ANN, CREW));
    ok(/refresh-lock/.test(asGroup?.message), `no ${missing}: a session as a group (${asGroup})`);
  }
  const { dependencies } = require('../package.json');
  const at = (name) => require(join(BACKEND, 'node_modules', name, 'package.json')).version;
  for (const name of ['@atproto/oauth-client', '@atproto/oauth-client-node']) ok(dependencies[name] === at(name), `${name} is pinned at the version that is installed (${dependencies[name]}, ${at(name)})`);
  const inner = createRequire(require.resolve('@atproto/oauth-client-node')).resolve('@atproto/oauth-client');
  ok(inner === require.resolve('@atproto/oauth-client'), 'and there is one copy of it');
});

say(`\n${checks - failures} of ${checks} checks passed`);
process.exit(failures ? 1 : 0);
