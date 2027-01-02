#!/usr/bin/env node
/**
 * check-account-delete — deleting an account on the server
 * (docs/design/account-deletion.md §9, §16). No network, no Supabase, no
 * Stripe: the real handlers and lib/ over an in-memory Supabase client whose
 * two SQL functions are small twins of sql/028's (the SQL itself is run by
 * check-account-sql.mjs), a fake host and a fake Stripe.
 *
 *   node scripts/check-account-delete.mjs     → exits 0 when all pass
 *
 * What it holds to: every row of §9.1's table; nothing deleted without the
 * session, the account and the host agreeing; a token anywhere but in the
 * header; the second call; §9.3's marked sessions and which endpoints may use
 * the cache; §9.4's store; §9.5's webhook, cancel and its retry; the proxy's
 * limits and a host's borrowed error names; and that no table of sql/ is
 * missing from the list of what a deletion does (scripts/account-tables.mjs).
 */

import Module, { createRequire } from 'node:module';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { inspect } from 'node:util';
import { ACCOUNT_TABLES, RENAMED } from './account-tables.mjs';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');
const SQL = join(BACKEND, '..', 'sql');

// The modules log freely; every line is kept (no token may be in one).
const say = console.log.bind(console);
const shout = console.error.bind(console);
const logs = [];
for (const level of ['log', 'info', 'warn', 'error', 'debug']) {
  console[level] = (...args) => logs.push(args.map((a) => (typeof a === 'string' ? a : inspect(a, { depth: 6 }))).join(' '));
}

let failures = 0;
let checks = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; shout(`  ✗ ${what}`); } };
const same = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: ${JSON.stringify(a)}`);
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

const ANN = 'did:plc:ann';
const BEN = 'did:plc:ben';
const NS = 'app.ethogram';
const DAY = 86400_000;
const inDays = (n) => new Date(Date.now() + n * DAY).toISOString();

/* ── A Supabase client over plain arrays ─────────────────────────────────── */

const KEYS = {
  trackerapp_oauth_sessions: 'sub', trackerapp_frontend_sessions: 'token', trackerapp_push_subscriptions: 'endpoint',
  trackerapp_supporter_entitlements: 'external_id', trackerapp_oauth_locks: 'key',
};
function database(seed = {}) {
  const S = require('../lib/supporters.js');
  const tables = new Map(Object.entries(seed).map(([k, rows]) => [`trackerapp_${k}`, rows.map((r) => ({ ...r }))]));
  const rowsOf = (t) => { if (!tables.has(t)) tables.set(t, []); return tables.get(t); };
  const asked = [];
  const db = { tables, asked, down: null, rpcs: {}, forgets: 0 };
  function query(table) {
    let op = { kind: 'select' };
    const where = [];
    let sort = null;
    let max = Infinity;
    let one = null;
    const run = () => {
      asked.push({ table, kind: op.kind });
      if (db.down && db.down(table, op.kind)) return { data: null, error: { message: 'connection refused', code: '08006' } };
      const rows = rowsOf(table);
      if (op.kind === 'upsert' || op.kind === 'insert') {
        const key = KEYS[table];
        const at = op.kind === 'upsert' ? rows.findIndex((r) => r[key] === op.row[key]) : -1;
        if (at >= 0) rows[at] = { ...rows[at], ...op.row }; else rows.push({ ...op.row });
        return { data: op.returns ? [op.row] : null, error: null };
      }
      let hit = rows.filter((r) => where.every((f) => f(r)));
      if (op.kind === 'delete') { tables.set(table, rows.filter((r) => !hit.includes(r))); return { data: null, error: null }; }
      if (op.kind === 'update') { hit.forEach((r) => Object.assign(r, op.row)); return { data: op.returns ? hit.map((r) => ({ ...r })) : null, error: null }; }
      if (sort) hit = [...hit].sort((a, b) => (a[sort] < b[sort] ? -1 : a[sort] > b[sort] ? 1 : 0));
      hit = hit.slice(0, max).map((r) => ({ ...r }));
      if (one === 'single' && hit.length !== 1) return { data: null, error: { code: 'PGRST116', message: 'no rows' } };
      return { data: one ? hit[0] || null : hit, error: null };
    };
    const q = {
      select: () => { op.returns = true; return q; },
      update: (row) => { op = { kind: 'update', row }; return q; },
      upsert: (row) => { op = { kind: 'upsert', row }; return q; },
      insert: (row) => { op = { kind: 'insert', row }; return q; },
      delete: () => { op = { kind: 'delete' }; return q; },
      eq: (c, v) => { where.push((r) => r[c] === v); return q; },
      is: (c, v) => { where.push((r) => (r[c] ?? null) === v); return q; },
      in: (c, list) => { where.push((r) => list.includes(r[c])); return q; },
      not: (c, how, v) => { if (how !== 'like') throw new Error(how); where.push((r) => !String(r[c]).startsWith(v.replace('%', ''))); return q; },
      like: (c, v) => {
        const re = new RegExp(`^${v.replace(/\\([\\%_])|([.*+?^${}()|[\]])|%|_/g, (m, lit, special) => (lit ? `\\${lit}` : special ? `\\${special}` : m === '%' ? '.*' : '.'))}$`);
        where.push((r) => re.test(String(r[c])));
        return q;
      },
      order: (c) => { sort = c; return q; },
      limit: (n) => { max = n; return q; },
      single: () => { one = 'single'; return q; },
      maybeSingle: () => { one = 'maybe'; return q; },
      then: (yes, no) => Promise.resolve().then(run).then(yes, no),
    };
    return q;
  }
  const entitlements = () => rowsOf('trackerapp_supporter_entitlements');
  // The twins. What each really does to every table is check-account-sql.mjs's.
  const forgetPrivate = (did) => {
    const now = new Date().toISOString();
    const support = entitlements().filter((r) => r.did === did && ['active', 'grace', 'billing_retry'].includes(r.state))
      .map((r) => ({ provider: r.provider, id: r.external_id, renews: r.will_renew ?? null, until: r.expires_at ?? null }));
    tables.set('trackerapp_supporter_entitlements', entitlements()
      .filter((r) => !(r.did === did && (r.provider === 'patreon' || r.external_id.startsWith('legacy:'))))
      .map((r) => (r.did === did ? { ...r, did: null, customer_ref: null, updated_at: now } : r)));
    tables.set('trackerapp_push_subscriptions', rowsOf('trackerapp_push_subscriptions').filter((r) => r.did !== did));
    return support;
  };
  const rpcs = {
    trackerapp_delete_account({ p_did, p_token }) {
      db.forgets++;
      const live = rowsOf('trackerapp_frontend_sessions').some((r) => r.token === p_token && r.user_did === p_did && Date.parse(r.expires_at) > Date.now());
      if (!live) return null;
      const board = rowsOf('board').some((r) => r.did === p_did);
      for (const r of rowsOf('trackerapp_frontend_sessions')) if (r.user_did === p_did) Object.assign(r, { user_did: '', data_deleted: true, expires_at: inDays(365) });
      tables.set('trackerapp_oauth_sessions', rowsOf('trackerapp_oauth_sessions').filter((r) => r.sub !== p_did));
      return { board, rows: 3, support: forgetPrivate(p_did) };
    },
    trackerapp_forget_private({ p_did, p_late }) {
      if (p_late !== true) throw new Error('late only');
      if (rowsOf('trackerapp_oauth_sessions').some((r) => r.sub === p_did) || rowsOf('trackerapp_frontend_sessions').some((r) => r.user_did === p_did)) return null;
      return forgetPrivate(p_did);
    },
    trackerapp_refresh_leaderboard: () => { db.refreshed = (db.refreshed || 0) + 1; return null; },
    trackerapp_apply_entitlement(p) {
      const incoming = Object.fromEntries(Object.entries(p).map(([k, v]) => [k.slice(2), v]));
      const at = entitlements().findIndex((r) => r.provider === p.p_provider && r.external_id === p.p_external_id);
      const { row, applied } = S.mergeEntitlement(at < 0 ? null : entitlements()[at], incoming, Date.now());
      if (!applied) return [];
      if (at < 0) entitlements().push(row); else entitlements()[at] = row;
      return [row];
    },
  };
  db.client = {
    from: query,
    rpc: async (name, args) => {
      asked.push({ rpc: name, args });
      if (db.down && db.down(name, 'rpc')) return { data: null, error: { message: 'canceling statement due to statement timeout' } };
      try {
        return { data: (db.rpcs[name] || rpcs[name])(args || {}), error: null };
      } catch (e) {
        return { data: null, error: { message: e.message } };
      }
    },
  };
  return db;
}

/** A backend module, read anew, with these in place of what it requires: './x' for one of ours, wherever it is. */
function load(rel, stubs = {}) {
  for (const id of Object.keys(require.cache)) {
    if (id.startsWith(join(BACKEND, 'lib')) || id.startsWith(join(BACKEND, 'api'))) delete require.cache[id];
  }
  const original = Module._load;
  Module._load = function (request, ...rest) {
    const name = request.startsWith('.') ? `./${request.split('/').pop()}` : request;
    return Object.hasOwn(stubs, name) ? stubs[name] : original.call(this, request, ...rest);
  };
  try {
    return require(join(BACKEND, rel));
  } finally {
    Module._load = original;
  }
}
const supabase = (db) => ({ getSupabaseClient: () => (db ? db.client : null), isSupabaseAvailable: () => !!db });
const storage = (db) => load('lib/oauth-storage.js', { './supabase': supabase(db) });

function response() {
  const r = { statusCode: 200, body: null, headers: {} };
  r.status = (c) => { r.statusCode = c; return r; };
  r.json = (b) => { r.body = b; return r; };
  r.end = () => r;
  r.setHeader = (k, v) => { r.headers[k.toLowerCase()] = v; return r; };
  return r;
}
async function call(handler, req, deps) {
  const res = response();
  req.query ??= {};
  req.headers ??= {};
  await handler(req, res, deps); // never a copy: `body` may be a getter that throws
  return res;
}

/* ── The list ────────────────────────────────────────────────────────────── */

await group('every table of sql/ is in the list, and 028 (or 031, 032, 034, 037, 038, 040, 041, 042) names it where the list says', () => {
  const files = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f));
  const made = new Set();
  for (const f of files) {
    const text = readFileSync(join(SQL, f), 'utf8').replace(/--.*$/gm, '');
    for (const m of text.matchAll(/CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:trackerapp\.)?"?(\w+)/gi)) made.add(RENAMED[m[1]] || m[1]);
  }
  ok(made.size > 20, `(${made.size} tables found)`);
  const listed = new Map(ACCOUNT_TABLES.map((t) => [t.table, t]));
  for (const t of made) ok(listed.has(t), `${t} is in scripts/account-tables.mjs (and §3.2)`);
  for (const t of listed.keys()) ok(made.has(t), `${t} is a table of sql/`);
  // As the last file to make each function has it: 028, or one after it (031, 032, 034, 037, 038, 040, 041, 042).
  const last = files.sort().filter((f) => f >= '028').map((f) => readFileSync(join(SQL, f), 'utf8').replace(/--.*$/gm, '')).reverse();
  const body = (fn) => { const at = (t) => t.indexOf(`FUNCTION trackerapp.${fn}(`); const t = last.find((x) => at(x) >= 0); return t ? t.slice(at(t), t.indexOf('$$;', at(t))) : ''; };
  ok(/starts_with\(sub, 'group:' \|\| p_did/.test(body('trackerapp_forget_private')), 'their sessions as groups go with them');
  for (const t of ACCOUNT_TABLES) if (t.in) ok(new RegExp(`\\b${t.table}\\b`).test(body(t.in)), `${t.in} names ${t.table}`);
  // What was given by hand goes before anything looks at what may still bill them.
  const whole = body('trackerapp_delete_account');
  const given = whole.search(/DELETE FROM trackerapp\.trackerapp_supporter_entitlements\s+WHERE provider = 'grant'/);
  ok(given > 0 && given < whole.indexOf('trackerapp_forget_private(p_did)'), 'full access given by hand goes, and first (sql/037)');
  const priv = body('trackerapp_forget_private');
  const earned = priv.search(/DELETE FROM trackerapp\.trackerapp_supporter_entitlements\s+WHERE provider = 'invites'/);
  ok(earned > 0 && earned < priv.indexOf('INTO v_support'), 'the months invites earned go before anything says what may still bill them (sql/042)');
  ok(/trackerapp_forget_private\(p_did\)/.test(body('trackerapp_delete_account')) && /trackerapp_forget_index\(p_did\)/.test(body('trackerapp_delete_account')), 'and the deletion calls both');
});

/* ── POST /account/delete ────────────────────────────────────────────────── */

const { handleAccountDelete } = require('../api/account/delete.js');
const D = require('../lib/account-delete.js');

/** The endpoint's dependencies over `db`, a clock that only the waits move. */
function world({ host = [{ collections: [] }], entitlements = [], stripe = null, sessions = null } = {}) {
  const db = database({
    frontend_sessions: sessions || [
      { token: 'ann-phone', user_did: ANN, expires_at: inDays(20) },
      { token: 'ann-laptop', user_did: ANN, expires_at: inDays(3) },
      { token: 'ann-old', user_did: ANN, expires_at: inDays(-1) },
      { token: 'ben-phone', user_did: BEN, expires_at: inDays(20) },
    ],
    oauth_sessions: [{ sub: ANN, session_data: {} }, { sub: BEN, session_data: {} }],
    push_subscriptions: [{ did: ANN, endpoint: 'a' }, { did: BEN, endpoint: 'b' }],
    supporter_entitlements: entitlements,
  });
  db.tables.set('board', [{ did: ANN }]);
  const steps = [];
  const looks = [...host];
  const { frontendSessionStore } = storage(db);
  const w = { db, steps, at: Date.now(), slept: null };
  w.deps = {
    configured: true,
    validateSession: (t) => { steps.push('session'); return frontendSessionStore.validateWithDetails(t); },
    lookAtHost: async () => { steps.push('host'); const x = looks.length > 1 ? looks.shift() : looks[0]; if (x instanceof Error) throw x; return x; },
    endTokens: async (did) => { steps.push(`tokens ${did}`); },
    ...D.liveDatabase(() => db.client),
    cancelUnowned: async ({ ids }) => { steps.push(`stripe ${ids}`); return stripe ? stripe(ids) : { cancelled: ids, failed: [] }; },
    now: () => w.at,
    sleep: async (ms) => { w.slept = ms; w.at += ms; steps.push('wait'); },
  };
  for (const name of ['forget', 'forgetLate', 'refreshLeaderboard']) {
    const live = w.deps[name];
    w.deps[name] = async (...a) => { steps.push(name); return live(...a); };
  }
  w.ask = (body = { did: ANN }, { token = 'ann-phone', ...req } = {}) => call(handleAccountDelete, {
    method: 'POST', body, headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) }, ...req,
  }, w.deps);
  w.untouched = (what) => {
    ok(db.forgets === 0 && !steps.some((x) => /tokens|forget|stripe|wait/.test(x)), `${what}: nothing begun (${steps})`);
    ok(db.tables.get('trackerapp_oauth_sessions').length === 2 && db.tables.get('trackerapp_frontend_sessions').every((r) => !r.data_deleted), `${what}: nothing deleted`);
  };
  return w;
}
const stripeRow = (id, more = {}) => ({ provider: 'stripe', external_id: id, did: ANN, state: 'active', tier: 'monthly', customer_ref: 'cus_ann', expires_at: null, will_renew: null, updated_at: '2026-01-01T00:00:00Z', ...more });

await group('it works: in order, once, and says what is so', async () => {
  const w = world({ entitlements: [stripeRow('sub_1'), { provider: 'apple', external_id: '200', did: ANN, state: 'active', will_renew: true, expires_at: '2036-03-03T00:00:00+00:00', updated_at: '2026-01-01T00:00:00Z' }] });
  const r = await w.ask();
  ok(r.statusCode === 200, `200 (${r.statusCode} ${JSON.stringify(r.body)})`);
  same(r.body, {
    success: true, again: false, recordsLeft: [],
    support: { stripe: 'cancelled', billing: [{ provider: 'stripe', renews: null, until: null }, { provider: 'apple', renews: true, until: '2036-03-03T00:00:00.000Z' }] },
  }, "§9.1's answer, exactly");
  same(w.steps.filter((s) => !/^stripe|^refresh|^wait/.test(s)), ['session', 'host', `tokens ${ANN}`, 'forget', 'forgetLate', 'host'], 'session, host, tokens, the rows, what was under way, host');
  ok(w.steps.includes('stripe sub_1') && w.steps.includes('refreshLeaderboard') && w.steps.indexOf('wait') < w.steps.indexOf('forgetLate'), `Stripe, the board and the wait (${w.steps})`);
  ok(w.slept > 31_900 && w.slept <= 32_000, `waits 32 s after the rows went (${w.slept})`);
  const t = w.db.tables;
  ok(t.get('trackerapp_oauth_sessions').map((x) => x.sub).join() === BEN && t.get('trackerapp_push_subscriptions').map((x) => x.did).join() === BEN, 'Ben is untouched');
  ok(t.get('trackerapp_frontend_sessions').find((x) => x.token === 'ben-phone').user_did === BEN, 'and still signed in');
  ok(r.headers['cache-control'] === 'no-store', 'never cached');
  ok(!logs.some((l) => l.includes('ann-phone')), 'the token is in no log line');
  ok(logs.some((l) => /Account delete\] 200/.test(l)) && !logs.some((l) => /Account delete/.test(l) && l.includes(ANN)), 'the code and counts are, the account isn\'t');
});

await group('every refusal, and nothing deleted by one', async () => {
  const row = async (what, status, code, more, make, ask) => {
    const w = world(make);
    const r = await ask(w);
    ok(r.statusCode === status && r.body.code === code && r.body.success === false, `${what}: ${status} ${code} (${r.statusCode} ${JSON.stringify(r.body)})`);
    for (const [k, v] of Object.entries(more)) same(r.body[k], v, `${what}: ${k}`);
    w.untouched(what);
  };
  await row('GET', 405, 'METHOD_NOT_ALLOWED', {}, {}, (w) => w.ask({ did: ANN }, { method: 'GET' }));
  for (const type of [undefined, 'text/plain', 'application/x-www-form-urlencoded', 'multipart/form-data; boundary=x', 'application/jsonp']) {
    await row(`content type ${type}`, 415, 'UNSUPPORTED_MEDIA_TYPE', {}, {}, (w) => w.ask({ did: ANN }, { headers: { ...(type ? { 'content-type': type } : {}), authorization: 'Bearer ann-phone' } }));
  }
  for (const body of [null, '', 'did', [], {}, { did: '' }, { did: 7 }, { did: 'ann.example' }, { did: 'did:plc:' }, { did: ANN, recordsKept: 'true' }, { did: ANN, recordsKept: 1 }]) {
    await row(`body ${JSON.stringify(body)}`, 400, 'BAD_REQUEST', {}, {}, (w) => w.ask(body));
  }
  await row('a body Vercel can\'t parse', 400, 'BAD_REQUEST', {}, {}, (w) => call(handleAccountDelete, {
    method: 'POST', headers: { 'content-type': 'application/json', authorization: 'Bearer ann-phone' }, get body() { throw new Error('Invalid JSON'); },
  }, w.deps));
  await row('no Supabase', 503, 'not_configured', {}, {}, (w) => { w.deps.configured = false; return w.ask(); });
  await row('a token that is nobody\'s', 401, 'FRONTEND_SESSION_INVALID', { authenticated: false }, {}, (w) => w.ask(undefined, { token: 'nope' }));
  await row('a session that ran out', 401, 'FRONTEND_SESSION_INVALID', {}, {}, (w) => w.ask(undefined, { token: 'ann-old' }));
  await row('another account\'s session', 409, 'WRONG_ACCOUNT', {}, {}, (w) => w.ask({ did: ANN }, { token: 'ben-phone' }));
  await row('another account\'s session, records kept', 409, 'WRONG_ACCOUNT', {}, {}, (w) => w.ask({ did: ANN, recordsKept: true }, { token: 'ben-phone' }));
  await row('records left', 409, 'RECORDS_LEFT', { collections: [`${NS}.entry`] }, { host: [{ collections: [`${NS}.entry`] }] }, (w) => w.ask());
  await row('recordsKept: false is not kept', 409, 'RECORDS_LEFT', {}, { host: [{ collections: [`${NS}.entry`] }] }, (w) => w.ask({ did: ANN, recordsKept: false }));
  for (const reason of ['deactivated', 'barred']) await row(`the host says ${reason}`, 409, 'HOST_REFUSES', { reason }, { host: [{ refuses: reason }] }, (w) => w.ask());
  await row('the host doesn\'t answer', 503, 'HOST_UNREACHABLE', {}, { host: [{ unreachable: true }] }, (w) => w.ask());
  await row('the sessions can\'t be read', 503, 'VALIDATION_TRANSIENT_ERROR', {}, {}, (w) => { w.db.down = (t) => t === 'trackerapp_frontend_sessions'; return w.ask(); });
  // 500: it was asked and nothing went.
  const w = world();
  w.db.down = (name) => name === 'trackerapp_delete_account';
  const r = await w.ask();
  ok(r.statusCode === 500 && r.body.code === 'SERVER_DELETE_FAILED', `the database fails: 500 (${r.statusCode} ${JSON.stringify(r.body)})`);
  ok(!w.steps.includes('wait') && w.db.tables.get('trackerapp_oauth_sessions').length === 2, 'and nothing went');
  w.db.down = null;
  ok((await w.ask()).statusCode === 200, 'asked again, it works');
  ok(logs.length > 0 && !logs.some((l) => /ann-phone|ben-phone|Bearer/.test(l)), 'no token in a log line, whatever it answered');
});

await group('the token is read from the header and nowhere else', async () => {
  const json = { 'content-type': 'application/json' };
  const ways = {
    'a query': { query: { session: 'ann-phone', session_token: 'ann-phone', token: 'ann-phone' }, url: '/account/delete?session=ann-phone', headers: json, body: { did: ANN } },
    'the body': { headers: json, body: { did: ANN, session_token: 'ann-phone', token: 'ann-phone' } },
    'a cookie': { headers: { ...json, cookie: 'session=ann-phone; session_token=ann-phone' }, cookies: { session: 'ann-phone' }, body: { did: ANN } },
    'Basic': { headers: { ...json, authorization: 'Basic ann-phone' }, body: { did: ANN } },
    'an empty Bearer': { headers: { ...json, authorization: 'Bearer ' }, body: { did: ANN } },
  };
  for (const [what, req] of Object.entries(ways)) {
    const w = world();
    const r = await call(handleAccountDelete, { method: 'POST', ...req }, w.deps);
    ok(r.statusCode === 401 && r.body.code === 'FRONTEND_SESSION_INVALID', `${what}: 401 (${r.statusCode})`);
    w.untouched(what);
  }
  const form = world();
  const r = await call(handleAccountDelete, { method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: { did: ANN, session_token: 'ann-phone' } }, form.deps);
  ok(r.statusCode === 415, 'a form: 415');
  form.untouched('a form');
});

await group('asked again after it worked: 200, and only what is left of the wait', async () => {
  const w = world({ entitlements: [stripeRow('sub_1')] });
  await w.ask();
  const forgot = w.db.forgets;
  for (const [token, ago, wait] of [['ann-phone', 5_000, 27_000], ['ann-laptop', 60_000, 0]]) {
    const row = w.db.tables.get('trackerapp_frontend_sessions').find((x) => x.token === token);
    row.expires_at = new Date(w.at - ago + 365 * DAY).toISOString();
    w.steps.length = 0;
    w.db.refreshed = 0;
    const r = await w.ask(undefined, { token });
    ok(r.statusCode === 200, `${token}: 200`);
    same(r.body, { success: true, again: true, recordsLeft: [], support: null }, `${token}: again, support null`);
    ok(Math.abs(w.slept - wait) < 50, `${token}: waits ${wait} ms (${w.slept})`);
    ok(!w.steps.some((x) => /forget|tokens|stripe/.test(x)) && w.db.forgets === forgot, `${token}: nothing asked of the database again (${w.steps})`);
    ok(w.db.refreshed === 1, `${token}: the standings are worked out, in case the first call never got there`);
  }
  // A marked session lasts a year: it is no way to keep the database busy.
  w.db.tables.get('trackerapp_frontend_sessions').find((x) => x.token === 'ann-laptop').expires_at = new Date(w.at - 2 * 3_600_000 + 365 * DAY).toISOString();
  w.db.refreshed = 0;
  ok((await w.ask(undefined, { token: 'ann-laptop' })).statusCode === 200 && w.db.refreshed === 0, 'two hours on, the standings are left to the consumer');
  // The clock of a marked session can't make it wait longer than the 32 s.
  w.db.tables.get('trackerapp_frontend_sessions').find((x) => x.token === 'ann-phone').expires_at = new Date(w.at + 366 * DAY).toISOString();
  await w.ask();
  ok(w.slept === 32_000, `never more than 32 s (${w.slept})`);
  // A marked session no longer says whose it was: nothing of the DID it names is touched.
  w.db.tables.get('trackerapp_frontend_sessions').forEach((x) => { if (x.token === 'ben-phone') x.token = 'ben-away'; });
  w.steps.length = 0;
  ok((await w.ask({ did: BEN })).body.again === true && !w.steps.some((x) => /forget/.test(x)) && w.db.tables.get('trackerapp_push_subscriptions').some((x) => x.did === BEN), 'a marked session naming another account does nothing to it');
});

await group('the session ends while it is asked', async () => {
  // The other device's call won: NULL, then the mark is seen.
  const w = world();
  let first = true;
  const live = w.deps.forget;
  w.deps.forget = async (did, token) => { if (first) { first = false; await live(did, 'ann-laptop'); } return live(did, token); };
  const r = await w.ask();
  ok(r.statusCode === 200 && r.body.again === true && r.body.support === null, `the other device's call worked first: again (${JSON.stringify(r.body)})`);
  // Signed out meanwhile.
  const out = world();
  out.deps.forget = async () => { out.db.tables.set('trackerapp_frontend_sessions', []); return null; };
  const s = await out.ask();
  ok(s.statusCode === 401 && s.body.code === 'FRONTEND_SESSION_INVALID', 'signed out meanwhile: 401');
  // It keeps saying NULL to a live session: once more, then a failure, never a 200.
  const odd = world();
  let asked = 0;
  odd.deps.forget = async () => { asked++; return null; };
  const o = await odd.ask();
  ok(o.statusCode === 500 && o.body.code === 'SERVER_DELETE_FAILED' && asked === 2, `NULL twice: 500 (${o.statusCode}, asked ${asked})`);
});

await group('what else can go wrong changes no answer, and never says too much', async () => {
  const slow = world({ entitlements: [stripeRow('sub_1')], stripe: (ids) => ({ cancelled: [], failed: ids }) });
  ok((await slow.ask()).body.support.stripe === 'pending', 'a subscription that couldn\'t be cancelled: pending');
  const thrown = world({ entitlements: [stripeRow('sub_1')], stripe: () => { throw new Error('down'); } });
  ok((await thrown.ask()).body.support.stripe === 'pending', 'the rows couldn\'t be read: pending');
  const partly = world({ entitlements: [stripeRow('sub_1'), stripeRow('sub_2')], stripe: () => ({ cancelled: ['sub_1'], failed: ['sub_2'] }) });
  ok((await partly.ask()).body.support.stripe === 'pending', 'one of two: pending');
  const webhook = world({ entitlements: [stripeRow('sub_1')], stripe: () => ({ cancelled: [], failed: [] }) });
  ok((await webhook.ask()).body.support.stripe === 'cancelled', 'cancelled by its webhook meanwhile: cancelled');
  const old = world({ entitlements: [stripeRow(`legacy:${ANN}`)] });
  const l = await old.ask();
  ok(l.body.support.stripe === null && l.body.support.billing.length === 1 && !old.steps.some((x) => x.startsWith('stripe')), "016's legacy row is said, never sent to Stripe");
  const none = world();
  same((await none.ask()).body.support, { stripe: null, billing: [] }, 'no support: null and none');
  for (const broken of ['trackerapp_refresh_leaderboard', 'trackerapp_forget_private']) {
    const w = world();
    w.db.down = (name) => name === broken;
    ok((await w.ask()).statusCode === 200, `${broken} fails: still 200, logged`);
  }
  const token = world();
  token.deps.endTokens = async () => { throw new Error('host down'); };
  ok((await token.ask()).statusCode === 200, 'the tokens couldn\'t be revoked at the host: goes on');
  // The last look.
  const saved = world({ host: [{ collections: [] }, { collections: [`${NS}.entry`] }] });
  const s = await saved.ask();
  ok(s.statusCode === 200 && s.body.recordsLeft.join() === `${NS}.entry`, 'something saved while it finished is said');
  for (const last of [{ unreachable: true }, { refuses: 'deactivated' }, new Error('x')]) {
    const w = world({ host: [{ collections: [] }, last] });
    const r = await w.ask();
    ok(r.statusCode === 200 && r.body.recordsLeft.length === 0, `no answer to the last look: [] (${JSON.stringify(last)})`);
  }
  // Left on purpose: the host is never asked.
  const kept = world({ host: [{ collections: [`${NS}.entry`] }] });
  const k = await kept.ask({ did: ANN, recordsKept: true });
  ok(k.statusCode === 200 && k.body.recordsLeft.length === 0 && !kept.steps.includes('host'), 'records kept: the host isn\'t asked');
});

await group('a request already under way when the rows went', async () => {
  const w = world();
  const sleep = w.deps.sleep;
  w.deps.sleep = async (ms) => { w.db.tables.get('trackerapp_push_subscriptions').push({ did: ANN, endpoint: 'late' }); return sleep(ms); };
  await w.ask();
  ok(!w.db.tables.get('trackerapp_push_subscriptions').some((x) => x.did === ANN), 'what it wrote is gone too');
  const back = world();
  const s2 = back.deps.sleep;
  back.deps.sleep = async (ms) => {
    back.db.tables.get('trackerapp_frontend_sessions').push({ token: 'ann-new', user_did: ANN, expires_at: inDays(30) });
    back.db.tables.get('trackerapp_push_subscriptions').push({ did: ANN, endpoint: 'new' });
    return s2(ms);
  };
  await back.ask();
  ok(back.db.tables.get('trackerapp_push_subscriptions').some((x) => x.endpoint === 'new'), 'signed in again meanwhile: what they set since stays');
});

await group('what counts as the host\'s answer', async () => {
  const asked = [];
  const answer = (status, body, type = 'application/json') => async (url, init) => {
    asked.push({ url: String(url), init });
    return new Response(typeof body === 'string' ? body : JSON.stringify(body), { status, headers: { 'content-type': type } });
  };
  const look = (ask, pdsFor = async (did, o) => { asked.push({ did, ...o }); return 'https://pds.example/'; }, timeoutMs = 400) => D.lookAtHost(ANN, { pdsFor, fetch: ask, timeoutMs });
  same(await look(answer(200, { did: ANN, handle: 'x', collections: [`${NS}.entry`, 'app.bsky.feed.post', `${NS}.checkin`, `${NS}.other`] })), { collections: [`${NS}.entry`, `${NS}.checkin`].sort((a, b) => require('../lib/scopes.js').APP_COLLECTIONS.indexOf(a) - require('../lib/scopes.js').APP_COLLECTIONS.indexOf(b)) }, 'ours it lists, and only ours');
  ok(asked[0].fresh === true, 'at the host in a fresh DID document');
  ok(asked[1].url === `https://pds.example/xrpc/com.atproto.repo.describeRepo?repo=${encodeURIComponent(ANN)}` && !JSON.stringify(asked[1].init).toLowerCase().includes('authorization'), `with no sign-in (${asked[1].url})`);
  ok(asked[1].init.redirect === 'error', 'and nowhere it sends us on to');
  same(await look(answer(200, { collections: [] })), { collections: [] }, 'none');
  for (const [what, a] of Object.entries({
    'a page of HTML with a 200': answer(200, '<html>Welcome</html>', 'text/html'),
    'JSON with no collections': answer(200, { ok: true }),
    'collections that aren\'t a list': answer(200, { collections: 'none' }),
    'a list by itself': answer(200, []),
    'null': answer(200, 'null'),
    'another account\'s': answer(200, { did: BEN, collections: [] }),
    'a 500': answer(500, { error: 'RepoDeactivated' }),
    'a 502 page': answer(502, '<html>', 'text/html'),
    'a 404 page': answer(404, '<html>RepoNotFound</html>', 'text/html'),
    'a 400 that says nothing we know': answer(400, { error: 'InvalidRequest', message: 'Could not find user' }),
    'an error named after a method of every object': answer(400, { error: 'constructor' }),
    'a 429': answer(429, { error: 'RateLimitExceeded' }),
    'an answer larger than any host\'s': answer(200, { collections: [], pad: 'x'.repeat(1_100_000) }),
    'a dropped connection': async () => { throw new TypeError('fetch failed'); },
    'an answer that never comes': () => new Promise(() => {}),
  })) same(await look(a), { unreachable: true }, what);
  for (const [name, reason] of Object.entries({ RepoDeactivated: 'deactivated', AccountDeactivated: 'deactivated', RepoSuspended: 'barred', RepoTakendown: 'barred', AccountTakedown: 'barred', RepoNotFound: 'barred' })) {
    same(await look(answer(400, { error: name, message: 'x' })), { refuses: reason }, name);
  }
  same(await look(answer(200, { collections: [] }), async () => { const e = new Error('gone'); e.status = 410; throw e; }), { refuses: 'barred' }, 'the directory says 410');
  same(await look(answer(200, { collections: [] }), async () => { throw new Error('plc down'); }), { unreachable: true }, 'the directory is down');
  same(await look(answer(200, { collections: [] }), async () => null), { unreachable: true }, 'no host in the document');
  same(await look(answer(200, { collections: [] }), async () => 'http://pds.example'), { unreachable: true }, 'a host that isn\'t https');
  same(await look(answer(200, { collections: [] }), () => new Promise(() => {})), { unreachable: true }, 'a directory that never answers');
});

await group('pdsFor: fresh asks the directory again, and passes its 410 on', async () => {
  let reads = 0;
  let next = null;
  const hosts = require('../lib/hosts.js');
  const didDocument = async (did) => {
    reads++;
    if (next) throw next;
    return { id: did, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: `https://pds${reads}.example/` }] };
  };
  const push = load('lib/push.js', { './supabase': supabase(null), './hosts': { ...hosts, didDocument } });
  ok(await push.pdsFor(ANN) === 'https://pds1.example' && await push.pdsFor(ANN) === 'https://pds1.example' && reads === 1, 'kept for a while');
  ok(await push.pdsFor(ANN, { fresh: true }) === 'https://pds2.example' && reads === 2, 'fresh: read now');
  ok(await push.pdsFor(ANN) === 'https://pds2.example', 'and kept');
});

/* ── Sessions, and the store ─────────────────────────────────────────────── */

await group('sessions: the table, the cache and the mark', async () => {
  const db = database({ frontend_sessions: [
    { token: 't', user_did: ANN, expires_at: inDays(20) },
    { token: 'deleted', user_did: '', data_deleted: true, expires_at: inDays(364) },
    { token: 'blank', user_did: '', expires_at: inDays(364) },
    { token: 'old', user_did: ANN, expires_at: inDays(-1) },
  ] });
  const { frontendSessionStore: s } = storage(db);
  const reads = () => db.asked.filter((x) => x.table === 'trackerapp_frontend_sessions' && x.kind === 'select').length;
  ok((await s.validateWithDetails('t', { cached: true })).userDid === ANN && reads() === 1, 'read once');
  ok((await s.validateWithDetails('t', { cached: true })).userDid === ANN && reads() === 1, 'then from the cache, for a call to the host');
  ok((await s.validateWithDetails('t')).userDid === ANN && reads() === 2, 'without it, from the table each time');
  ok(await s.validate('t') === ANN && reads() === 3 && await s.validate('t', { cached: true }) === ANN && reads() === 3, 'validate() the same');
  db.tables.set('trackerapp_frontend_sessions', db.tables.get('trackerapp_frontend_sessions').filter((r) => r.token !== 't'));
  ok((await s.validateWithDetails('t')).userDid === null, 'signed out on another copy of the server: seen at once');
  ok((await s.validateWithDetails('t', { cached: true })).userDid === null, 'and it leaves the cache');
  const d = await s.validateWithDetails('deleted', { cached: true });
  ok(d.userDid === null && d.error === null && d.dataDeleted === true && Math.abs(d.expiresAt - Date.now() - 364 * DAY) < 5000, `a marked session (${JSON.stringify(d)})`);
  ok((await s.validateWithDetails('deleted', { cached: true })).dataDeleted === true && await s.validate('deleted') === null, 'never cached as anybody\'s');
  ok((await s.validateWithDetails('blank')).userDid === null, 'a row with no account on it is nobody\'s');
  const o = await s.validateWithDetails('old');
  ok(o.userDid === null && !o.dataDeleted && !db.tables.get('trackerapp_frontend_sessions').some((r) => r.token === 'old'), 'one that ran out is deleted, as today');
});

await group('which endpoints may use the cache', () => {
  const files = readdirSync(join(BACKEND, 'api'), { recursive: true }).filter((f) => f.endsWith('.js'));
  const uses = [];
  for (const f of files) {
    const text = readFileSync(join(BACKEND, 'api', f), 'utf8').replace(/^\s*(\/\/|\*).*$/gm, '');
    const calls = [...text.matchAll(/[sS]essionStore\.validate(?:WithDetails)?\(/g)].length;
    const cached = [...text.matchAll(/cached: true/g)].length;
    if (cached) uses.push(f);
    if (cached) ok(cached === calls, `${f}: every one of its ${calls}`);
  }
  same(uses.sort(), ['oauth/proxy.js', 'oauth/upload-blob.js', 'spaces/blob.js', 'spaces/read.js'], 'the four that go to the account\'s host');
});

await group('the tokens can\'t come back: only a sign-in makes a row', async () => {
  const db = database({ oauth_sessions: [{ sub: BEN, session_data: { n: 1 } }] });
  const { sessionStore } = storage(db);
  const rows = () => db.tables.get('trackerapp_oauth_sessions');
  const fails = async (fn) => { try { await fn(); return null; } catch (e) { return e; } };
  ok(await fails(() => sessionStore.set(ANN, { n: 2 })) instanceof Error && !rows().some((r) => r.sub === ANN), 'a refresh under way when the row went: refused, no row');
  await sessionStore.set(BEN, { n: 2 });
  ok(rows().find((r) => r.sub === BEN).session_data.n === 2, 'a refresh of one that is there goes on');
  await sessionStore.whileSigningIn(async () => { await new Promise((r) => setTimeout(r, 1)); await sessionStore.set(ANN, { n: 3 }); });
  ok(rows().find((r) => r.sub === ANN).session_data.n === 3, 'a sign-in makes one');
  // One going on beside a sign-in is not inside it.
  let go;
  const gate = new Promise((r) => { go = r; });
  const CAT = 'did:plc:cat';
  const refresh = fails(async () => { await gate; await sessionStore.set(CAT, {}); });
  await sessionStore.whileSigningIn(async () => { go(); await new Promise((r) => setTimeout(r, 5)); });
  ok(await refresh instanceof Error && !rows().some((r) => r.sub === CAT), 'a refresh beside someone\'s sign-in still can\'t');
  db.down = (t) => t === 'trackerapp_oauth_sessions';
  ok(await fails(() => sessionStore.set(BEN, {})) !== null, 'and a store that can\'t be reached throws');
  // Who calls it so.
  const uses = [...readdirSync(join(BACKEND, 'api'), { recursive: true }).map((f) => join('api', f)), ...readdirSync(join(BACKEND, 'lib')).map((f) => join('lib', f))]
    .filter((f) => f.endsWith('.js') && /whileSigningIn\(\(\)/.test(readFileSync(join(BACKEND, f), 'utf8')));
  same(uses, ['lib/group-oauth.js', 'lib/oauth-client.js'], 'the two callbacks, and nothing else');
});

await group('the real library: a refresh under way when the row goes keeps nothing, and revokes what it got', async () => {
  const { SessionGetter } = createRequire(require.resolve('@atproto/oauth-client-node'))(join(dirname(createRequire(require.resolve('@atproto/oauth-client-node')).resolve('@atproto/oauth-client')), 'session-getter.js'));
  const set = (n, more = {}) => ({ sub: ANN, iss: 'https://pds.example', aud: 'https://pds.example', scope: 'atproto', token_type: 'DPoP', access_token: `at-${n}`, refresh_token: `rt-${n}`, expires_at: inDays(-1), ...more });
  for (const goes of [true, false]) {
    const db = database({ oauth_sessions: [{ sub: ANN, session_data: { dpopKey: {}, authMethod: {}, tokenSet: set(1) } }] });
    const { sessionStore } = storage(db);
    const revoked = [];
    const server = {
      authMethod: {},
      refresh: async () => { if (goes) db.tables.set('trackerapp_oauth_sessions', []); return set(2, { expires_at: inDays(1) }); },
      revoke: async (token) => { revoked.push(token); },
    };
    const getter = new SessionGetter(sessionStore, { fromIssuer: async () => server }, { hasImplementationLock: true, usingLock: (_, fn) => fn() });
    const out = await getter.get(ANN).then((s) => s.tokenSet.access_token, (e) => e);
    const kept = db.tables.get('trackerapp_oauth_sessions').map((r) => r.session_data.tokenSet.access_token);
    if (goes) ok(out instanceof Error && !kept.length && revoked.join() === 'rt-2', `the row went: no row, and the new tokens are revoked (${out}, ${revoked})`);
    else ok(out === 'at-2' && kept.join() === 'at-2' && !revoked.length, `it stayed: refreshed as ever (${out}, ${kept})`);
  }
});

await group('the OAuth client: the callback, the issuer, and ending the tokens', async () => {
  const db = database({ frontend_sessions: [], oauth_sessions: [] });
  const wrapper = load('lib/oauth-client.js', { './supabase': supabase(db) });
  const { sessionStore } = require('../lib/oauth-storage.js');
  const did = ANN;
  const calls = [];
  const session = { did, sub: did, getTokenInfo: async (refresh) => { calls.push(`info ${refresh}`); return { scope: 'atproto', iss: 'https://bsky.social', aud: 'https://pds.example/' }; }, signOut: async () => { calls.push('signOut'); } };
  await wrapper.ensureInitialized().catch(() => {}); // it builds the real one first
  wrapper.client = {
    callback: async () => { await sessionStore.set(did, { tokenSet: {} }); return { session, state: null }; },
    restore: async (d, refresh) => { calls.push(`restore ${d} ${refresh}`); if (d !== did) throw new Error('no such session'); return session; },
  };
  const { restore } = wrapper.client;
  try { await wrapper.handleCallback(new URLSearchParams('code=x&state=y')); } catch { /* what follows a sign-in isn't asserted here */ }
  ok(db.tables.get('trackerapp_oauth_sessions').some((r) => r.sub === did), 'a sign-in through the callback stores its tokens');
  // This copy of the server knew them already, from the sign-in before.
  const before = { ...session };
  wrapper.client.restore = async () => before;
  ok(await wrapper.restoreSession(did) === before, 'a session is held between calls');
  try { await wrapper.handleCallback(new URLSearchParams('code=z&state=y')); } catch { /* as above */ }
  wrapper.client.restore = restore;
  ok(await wrapper.restoreSession(did) === session, 'and let go of when they sign in again: it has another key');
  calls.length = 0;
  const signIn = await wrapper.signInOf(did, session);
  ok(signIn.issuer === 'https://bsky.social' && calls.includes('info false') && !calls.includes('info auto'), 'the issuer is the token\'s iss, read with no refresh');
  calls.length = 0;
  await wrapper.endTokens(did);
  same(calls, [`restore ${did} false`, 'signOut'], 'ending the tokens: what is stored, no refresh, then signOut');
  calls.length = 0;
  await wrapper.endTokens('did:plc:nobody');
  ok(true, 'no such session: no throw');
  session.signOut = () => new Promise(() => {});
  const at = Date.now();
  await wrapper.endTokens(did, { timeoutMs: 40 });
  ok(Date.now() - at < 1000, 'a host that never answers is given up on');
  session.getTokenInfo = async () => { throw new Error('x'); };
  wrapper.forgetGrant(did);
  same(await wrapper.signInOf(did, session), { scope: null, issuer: null, pds: null }, 'a sign-in that can\'t be read is null, each part of it');
});

await group('a session as a group: kept by its sign-in alone, and given back on the way out', async () => {
  const [CREW, CLUB, ODD] = ['did:plc:crew', 'did:plc:club', 'did:web:odd%3A8080'];
  const db = database({ oauth_sessions: [{ sub: ANN, session_data: {} }, { sub: `group:${BEN}::${CREW}`, session_data: {} }], oauth_state: [], space_notify: [{ did: ANN, token: 'a' }, { did: BEN, token: 'b' }] });
  const rows = () => db.tables.get('trackerapp_oauth_sessions').map((r) => r.sub).sort();
  const said = [];
  class Client {
    constructor(options) { this.sessions = options.sessionStore; this.fetch = options.fetch; this.sessionGetter = { getSession: async () => {}, getStored: async () => {}, options: { isStale: () => false } }; }

    session(did) { return { did, sub: did, getTokenInfo: async () => ({ scope: 'atproto' }), signOut: async () => { said.push(`out ${did}`); if (did === CLUB) await new Promise(() => {}); } }; }

    async callback(params) { const did = params.get('group'); await this.fetch('https://group.example/oauth/token', { method: 'POST' }); await this.sessions.set(did, { tokenSet: { sub: did } }); return { session: this.session(did), state: '{}' }; }

    async restore(did, refresh) { said.push(`restore ${did} ${refresh}`); if (!(await this.sessions.get(did))) throw new Error('none'); return this.session(did); }
  }
  const oauth = createRequire(import.meta.url)('@atproto/oauth-client-node');
  // The host names who approved: Ann, who asked.
  const hosts = { ...require('../lib/hosts.js'), publicFetch: async () => new Response(JSON.stringify({ member: ANN })) };
  const groups = load('lib/group-oauth.js', { './supabase': supabase(db), './hosts': hosts, '@atproto/oauth-client-node': { ...oauth, NodeOAuthClient: Client } });
  const { stateStore, sessionStore } = require('../lib/oauth-storage.js');
  const signIn = async (did) => {
    await stateStore.set(`${groups.OWNER_PREFIX}s-${did}`, { personDid: ANN });
    return groups.finishGroupSignIn(new URLSearchParams({ state: `s-${did}`, group: did }));
  };
  for (const did of [CREW, CLUB, ODD]) ok((await signIn(did)).groupDid === did, `signed in as ${did}`);
  same(rows(), [ANN, ...[CLUB, CREW, ODD].map((g) => `group:${ANN}::${g}`), `group:${BEN}::${CREW}`].sort(), 'each kept under the person and the group');
  ok((await sessionStore.keysUnder(`group:${ANN}::`)).length === 3 && (await sessionStore.keysUnder('group:%')).length === 0, 'a wildcard in a key is itself');
  const at = Date.now();
  ok(await groups.forgetAllGroupSessions(ANN, { timeoutMs: 60 }) === 3 && Date.now() - at < 2000, 'every one of theirs, whatever a host does');
  same(rows(), [ANN, `group:${BEN}::${CREW}`].sort(), 'gone; Ben\'s and their own sign-in stay');
  ok(said.includes(`out ${CREW}`) && said.includes(`restore ${CREW} false`), 'the group\'s host is told, with no refresh first');
  ok(await groups.forgetAllGroupSessions(ANN) === 0, 'none: nothing to do');
  let kept = null;
  try { await sessionStore.set(`group:${ANN}::${CREW}`, {}); kept = true; } catch { kept = false; }
  ok(kept === false && rows().length === 2, 'a refresh under way then can\'t bring one back');
  // Without sql/029 there is no table to forget anything in.
  const notify = load('lib/space-notify.js', { './supabase': supabase(db) });
  await notify.forgetAccount(ANN);
  same(db.tables.get('trackerapp_space_notify').map((r) => r.did), [BEN], 'and their inbox is asked about no more');
  const none = { getSupabaseClient: () => ({ from: () => { const q = { select: () => q, delete: () => q, eq: () => q, maybeSingle: () => q, then: (yes) => yes({ data: null, error: { code: 'PGRST205', message: 'no such table' } }) }; return q; } }) };
  const bare = load('lib/space-notify.js', { './supabase': none });
  await bare.forgetAccount(ANN);
  same(await bare.registerInbox({}, ANN, { deps: { config: { enabled: true } } }), { registered: false, reason: 'no_table' }, 'no table: said, not thrown');
});

/* ── The other answers ───────────────────────────────────────────────────── */

await group('/oauth/session: a marked session, the capability and the issuer', async () => {
  const db = database({ frontend_sessions: [{ token: 'ann', user_did: ANN, data_deleted: false, expires_at: inDays(9) }, { token: 'before', user_did: ANN, expires_at: inDays(9) }, { token: 'deleted', user_did: '', data_deleted: true, expires_at: inDays(364) }] });
  const realFetch = globalThis.fetch;
  globalThis.fetch = async () => new Response('{}', { status: 502 });
  try {
    const client = { restoreSession: async () => ({}), signInOf: async () => ({ scope: 'atproto', issuer: 'https://bsky.social', pds: 'https://pds.example' }) };
    const handler = load('api/oauth/session.js', { './supabase': supabase(db), './oauth-client': client });
    const get = (token) => call(handler, { method: 'GET', headers: { authorization: `Bearer ${token}` } });
    let r = await get('ann');
    ok(r.statusCode === 200 && r.body.capabilities.accountDeletion === true && r.body.issuer === 'https://bsky.social' && r.body.user.did === ANN, `signed in (${JSON.stringify(r.body)})`);
    r = await get('before');
    ok(r.statusCode === 200 && r.body.authenticated === true && r.body.capabilities.accountDeletion === false, `before sql/028: signed in, and nothing can be deleted (${JSON.stringify(r.body.capabilities)})`);
    r = await get('deleted');
    ok(r.statusCode === 401 && r.body.code === 'DATA_DELETED' && r.body.authenticated === false, `marked: 401 DATA_DELETED (${JSON.stringify(r.body)})`);
    r = await get('nobody');
    ok(r.statusCode === 401 && r.body.code === 'FRONTEND_SESSION_INVALID', 'another: as today');
  } finally {
    globalThis.fetch = realFetch;
  }
});

await group('reading a host\'s limits', () => {
  const H = require('../lib/host-answer.js');
  const now = Date.parse('2026-12-26T10:00:00Z');
  const date = new Date(now - 3600_000).toUTCString(); // its clock is an hour behind ours
  const at = Math.floor(now / 1000) - 3600;
  const base = { 'ratelimit-limit': '5000', 'ratelimit-remaining': '612', 'ratelimit-reset': String(at + 1840), 'ratelimit-policy': '5000;w=3600', date };
  same(H.rateLimitOf(base, now), { limit: 5000, remaining: 612, resetIn: 1840 }, 'the reset less the same answer\'s Date');
  same(H.rateLimitOf(new Headers(base), now), { limit: 5000, remaining: 612, resetIn: 1840 }, 'from a Headers too');
  same(H.rateLimitOf({ ...base, 'ratelimit-reset': '1840' }, now), { limit: 5000, remaining: 612, resetIn: 1840 }, 'already a number of seconds');
  same(H.rateLimitOf({ ...base, 'ratelimit-reset': String(at - 9) }, now).resetIn, 0, 'a reset that has passed is 0');
  ok(H.rateLimitOf({ ...base, date: undefined }, now).resetIn === 0, 'no Date: our clock');
  for (const headers of [undefined, null, {}, { ...base, 'ratelimit-remaining': undefined }, { ...base, 'ratelimit-limit': 'lots' }, { ...base, 'ratelimit-remaining': '-1' }]) ok(H.rateLimitOf(headers, now) === null, `none, or one that can't be read: null (${JSON.stringify(headers)})`);
  ok(H.retryAfterOf({ ...base, 'retry-after': '7' }, now) === 7, 'Retry-After in seconds');
  ok(H.retryAfterOf({ ...base, 'retry-after': new Date(now - 3600_000 + 90_000).toUTCString() }, now) === 90, 'Retry-After as a date, by the host\'s clock');
  ok(H.retryAfterOf(base, now) === 1840, 'else when the limit resets');
  ok(H.retryAfterOf({}, now) === 60 && H.retryAfterOf(undefined, now) === 60, 'else a minute');
});

await group('/oauth/proxy: the limit beside each write, and a host\'s borrowed names', async () => {
  const db = database({ frontend_sessions: [{ token: 'ann', user_did: ANN, expires_at: inDays(9) }] });
  const headers = { 'content-type': 'application/json', 'ratelimit-limit': '5000', 'ratelimit-remaining': '612', 'ratelimit-reset': '1840' };
  let host = null;
  const session = { did: ANN, sub: ANN, fetchHandler: async (path, init) => host(path, init) };
  const client = { restoreSession: async () => session, grantedScope: async () => null, forgetGrant: () => {}, evictSession: () => {} };
  const handler = load('api/oauth/proxy.js', { './supabase': supabase(db), './oauth-client': client });
  const send = (method, nsid, more = {}) => call(handler, { method, headers: { authorization: 'Bearer ann', 'x-xrpc-method': nsid }, body: method === 'POST' ? { repo: ANN, writes: [], collection: `${NS}.entry`, rkey: 'x', space: 'at://x' } : undefined, ...more });
  const says = (status, body, h = headers) => async () => new Response(JSON.stringify(body), { status, headers: h });
  const LIMIT = { limit: 5000, remaining: 612, resetIn: 1840 };
  for (const nsid of ['com.atproto.repo.applyWrites', 'com.atproto.repo.deleteRecord', 'com.atproto.space.deleteRecord']) {
    host = says(200, { results: [] });
    let r = await send('POST', nsid);
    ok(r.statusCode === 200 && r.body.success && r.body.data, `${nsid}: 200 (${r.statusCode} ${JSON.stringify(r.body)})`);
    same(r.body.limit, LIMIT, `${nsid}: its limit beside data`);
    host = says(200, { results: [] }, { 'content-type': 'application/json' });
    ok(!('limit' in (await send('POST', nsid)).body), `${nsid}: no headers, no limit`);
    host = says(429, { error: 'RateLimitExceeded', message: 'slow down' }, { ...headers, 'retry-after': '12' });
    r = await send('POST', nsid);
    ok(r.statusCode === 429 && r.body.code === 'RateLimitExceeded' && r.body.retryAfter === 12, `${nsid}: a 429 says how long (${JSON.stringify(r.body)})`);
    same(r.body.limit, LIMIT, `${nsid}: and its limit beside the error`);
    host = says(429, { error: 'RateLimitExceeded', message: 'x' }, { 'content-type': 'application/json' });
    ok((await send('POST', nsid)).body.retryAfter === 60, `${nsid}: a 429 that says nothing: a minute`);
  }
  host = says(200, { did: ANN, handle: 'ann.example', didDoc: {}, handleIsCorrect: true, collections: [] });
  const read = await send('GET', 'com.atproto.repo.describeRepo', { query: { repo: ANN } });
  ok(read.statusCode === 200 && !('limit' in read.body), `a read has none (${JSON.stringify(read.body)})`);
  for (const [name, as] of [['DATA_DELETED', 'HOST_ERROR'], ['FRONTEND_SESSION_INVALID', 'HOST_ERROR'], ['OAUTH_SESSION_MISSING', 'HOST_ERROR'], ['SCOPE_MISSING', 'HOST_ERROR'], ['RepoNotFound', 'RepoNotFound']]) {
    host = says(400, { error: name, message: 'x' });
    ok((await send('POST', 'com.atproto.repo.applyWrites')).body.code === as, `the host says ${name}: ${as}`);
    ok((await send('POST', 'com.atproto.space.deleteRecord')).body.code === as, `the host says ${name} to a space write: ${as}`);
  }
});

await group('/oauth/proxy: a copy of the server that still holds the sign-in before this one', async () => {
  const db = database({ frontend_sessions: [{ token: 'ann', user_did: ANN, expires_at: inDays(9) }] });
  const answer = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  const NOW = globalThis.setTimeout;
  for (const [method, nsid] of [['GET', 'com.atproto.repo.listRecords'], ['POST', 'com.atproto.repo.applyWrites'], ['POST', 'com.atproto.space.deleteRecord']]) {
    for (const isDead of [false, true]) {
      const asked = [];
      const evicted = [];
      const signedIn = (key) => ({ did: ANN, sub: ANN, fetchHandler: async () => {
        asked.push(key);
        return key === 'new' && !isDead ? answer(200, { records: [], results: [] }) : answer(401, { error: 'invalid_token', message: 'Invalid DPoP key binding' });
      } });
      const client = { restoreSession: async (did, { fresh = false } = {}) => signedIn(fresh ? 'new' : 'old'), grantedScope: async () => null, forgetGrant: () => {}, evictSession: (did) => { evicted.push(did); } };
      const handler = load('api/oauth/proxy.js', { './supabase': supabase(db), './oauth-client': client });
      globalThis.setTimeout = (fn, ms, ...rest) => NOW(fn, Math.min(ms, 5), ...rest);
      let r;
      try {
        r = await call(handler, {
          method, headers: { authorization: 'Bearer ann', 'x-xrpc-method': nsid }, query: method === 'GET' ? { repo: ANN, collection: `${NS}.entry` } : {},
          body: method === 'POST' ? { repo: ANN, writes: [], collection: `${NS}.entry`, rkey: 'x', space: 'at://x' } : undefined,
        });
      } finally { globalThis.setTimeout = NOW; }
      same(asked, ['old', 'new'], `${nsid}: the host refuses the old key, and is asked with the one stored now`);
      if (isDead) ok(r.statusCode === 401 && r.body.code === 'OAUTH_SESSION_MISSING' && evicted.join() === ANN, `${nsid}: refused as well, sign in again (${r.statusCode} ${JSON.stringify(r.body)})`);
      else ok(r.statusCode === 200 && r.body.success, `${nsid}: 200 (${r.statusCode} ${JSON.stringify(r.body)})`);
    }
  }
});

await group('/oauth/proxy: a host that isn\'t there, or answers something else', async () => {
  const db = database({ frontend_sessions: [{ token: 'ann', user_did: ANN, expires_at: inDays(9) }] });
  let host = null;
  const session = { did: ANN, sub: ANN, fetchHandler: async () => host() };
  const client = { restoreSession: async () => session, grantedScope: async () => null, forgetGrant: () => {}, evictSession: () => {} };
  const handler = load('api/oauth/proxy.js', { './supabase': supabase(db), './oauth-client': client });
  for (const [how, answers] of [
    ['the connection drops', async () => { throw new TypeError('fetch failed'); }],
    ['a page', async () => new Response('<html>', { status: 200, headers: { 'content-type': 'text/html' } })],
    ['nothing that was asked for', async () => new Response('{}', { status: 200, headers: { 'content-type': 'application/json' } })],
  ]) {
    host = answers;
    const r = await call(handler, { method: 'GET', headers: { authorization: 'Bearer ann', 'x-xrpc-method': 'com.atproto.repo.describeRepo' }, query: { repo: ANN } });
    ok(r.statusCode === 502 && r.body.success === false && !('code' in r.body && r.body.code === 'DATA_DELETED'), `${how}: a 502 to try again after (${r.statusCode} ${JSON.stringify(r.body)})`);
  }
});

await group('/spaces/read: a host\'s borrowed names', async () => {
  const db = database({ frontend_sessions: [{ token: 'ann', user_did: ANN, expires_at: inDays(9) }] });
  const fail = (name) => { const e = new Error('x'); e.status = 400; e.error = name; throw e; };
  let name;
  const handler = load('api/spaces/read.js', { './supabase': supabase(db), './oauth-client': { restoreSession: async () => ({}) },
    './spaces': { readSpace: async () => fail(name), parseSpaceUri: (spaceUri) => ({ spaceUri }), evictCredentials() {} } });
  for (const [host, as] of [['DATA_DELETED', 'HOST_ERROR'], ['SCOPE_MISSING', 'HOST_ERROR'], ['SpaceNotFound', 'SpaceNotFound']]) {
    name = host;
    const r = await call(handler, { method: 'POST', headers: { authorization: 'Bearer ann' }, body: { space: 'at:space/x', collections: [`${NS}.entry`] } });
    ok(r.body.code === as, `${host}: ${as} (${JSON.stringify(r.body)})`);
  }
});

/* ── Stripe ──────────────────────────────────────────────────────────────── */

const ENV = { STRIPE_SECRET_KEY: 'sk_test_check', STRIPE_WEBHOOK_SECRET: 'whsec_check', STRIPE_PRICE_MONTHLY: 'price_monthly', STRIPE_PRICE_YEARLY: 'price_yearly', CRON_SECRET: 'cron', NODE_ENV: 'production' };
for (const k of Object.keys(process.env)) if (/^VAPID/.test(k)) delete process.env[k]; // reminders not set up
async function withEnv(env, fn) {
  const saved = Object.fromEntries(Object.keys(env).map((k) => [k, process.env[k]]));
  const put = (o) => { for (const [k, v] of Object.entries(o)) { if (v === undefined) delete process.env[k]; else process.env[k] = v; } };
  put(env);
  try { return await fn(); } finally { put(saved); }
}
/** Stripe with these subscriptions: `{ sub_1: { status, price } }`. */
function fakeStripe(subs, { cancel } = {}) {
  const calls = [];
  const missing = () => Object.assign(new Error('No such subscription'), { type: 'StripeInvalidRequestError', code: 'resource_missing', statusCode: 404 });
  const client = {
    webhooks: { constructEvent: (raw, sig) => { if (sig !== 'good') throw new Error('bad signature'); return JSON.parse(raw.toString()); } },
    customers: { retrieve: async (id) => { calls.push(`customer ${id}`); return { metadata: { ethogram_did: ANN } }; } },
    checkout: { sessions: { list: async () => { calls.push('sessions'); return { data: [] }; }, create: async (a) => { calls.push(a); return { url: 'https://x.test' }; } } },
    subscriptions: {
      retrieve: async (id) => { calls.push(`retrieve ${id}`); if (!subs[id]) throw missing(); return { id, status: subs[id].status, items: { data: [{ price: { id: subs[id].price || 'price_monthly' } }] } }; },
      cancel: async (id, args, options) => {
        calls.push(`cancel ${id}`);
        client.args = args;
        client.options = options;
        if (cancel) await cancel(id);
        if (!subs[id]) throw missing();
        if (subs[id].status === 'canceled') throw Object.assign(new Error('already canceled'), { type: 'StripeInvalidRequestError', statusCode: 400 });
        subs[id].status = 'canceled';
        return { id, status: 'canceled' };
      },
    },
  };
  return { package: () => client, client, calls };
}
const nobody = (id, more = {}) => stripeRow(id, { did: null, customer_ref: null, ...more });
const stateOf = (db, id) => db.tables.get('trackerapp_supporter_entitlements').find((r) => r.external_id === id)?.state;

await group('cancelling what a deleted account left at Stripe', () => withEnv(ENV, async () => {
  const subs = { sub_1: { status: 'active' }, sub_done: { status: 'canceled' }, sub_other: { status: 'active', price: 'price_else' }, sub_016: { status: 'active' }, sub_ann: { status: 'active' }, sub_down: { status: 'active' } };
  let down = true;
  const stripe = fakeStripe(subs, { cancel: async (id) => { if (id === 'sub_down' && down) throw Object.assign(new Error('timeout'), { type: 'StripeConnectionError' }); } });
  const db = database({ supporter_entitlements: [
    nobody('sub_down', { updated_at: '2026-01-01T00:00:00Z' }), nobody('sub_1', { updated_at: '2026-01-02T00:00:00Z' }), nobody('sub_done'), nobody('sub_gone', { state: 'grace' }),
    nobody('sub_other', { tier: null }), nobody('sub_016', { tier: null }), nobody('sub_over', { state: 'inactive' }),
    stripeRow('sub_ann'), nobody(`legacy:${ANN}`), { ...nobody('200'), provider: 'apple' },
  ] });
  const L = load('lib/stripe.js', { stripe: stripe.package, './supabase': supabase(db) });
  const out = await L.cancelUnowned();
  same(out.cancelled.sort(), ['sub_016', 'sub_1', 'sub_done', 'sub_gone', 'sub_other'], 'cancelled, or over already');
  same(out.failed, ['sub_down'], 'one Stripe didn\'t answer for');
  same(stripe.client.args, { invoice_now: false, prorate: false }, 'at once, no last invoice, no refund');
  ok(stripe.client.options.timeout <= 8000, 'and never longer than the endpoint waits');
  ok(subs.sub_1.status === 'canceled' && subs.sub_016.status === 'canceled', 'really cancelled');
  ok(subs.sub_other.status === 'active' && !stripe.calls.includes('cancel sub_other'), 'one on another product\'s price is left alone at Stripe');
  ok(subs.sub_ann.status === 'active' && stateOf(db, 'sub_ann') === 'active', 'an account\'s own is never touched');
  ok(!stripe.calls.some((c) => /legacy|200|sub_over/.test(c)), 'nor is 016\'s legacy row, Apple\'s or one that is over ever sent');
  ok(['sub_1', 'sub_done', 'sub_gone', 'sub_other', 'sub_016'].every((id) => stateOf(db, id) === 'inactive') && stateOf(db, 'sub_down') === 'active', 'each is inactive, but the one that failed');
  const row = db.tables.get('trackerapp_supporter_entitlements').find((r) => r.external_id === 'sub_down');
  ok(Date.now() - Date.parse(row.updated_at) < 5000, 'which goes to the end of the line');
  same(await L.cancelUnowned({ ids: ['sub_ann'] }), { cancelled: [], failed: [] }, 'asked for an account\'s own: nothing');
  same(await L.cancelUnowned({ ids: [] }), { cancelled: [], failed: [] }, 'asked for none: nothing, not everyone\'s');
  // /push/send, with reminders not set up here.
  down = false;
  const send = load('api/push/send.js', { stripe: stripe.package, './supabase': supabase(db) });
  let r = await call(send, { method: 'POST', headers: { authorization: 'Bearer wrong' } });
  ok(r.statusCode === 401 && stateOf(db, 'sub_down') === 'active', '/push/send with the wrong secret: nothing');
  r = await call(send, { method: 'POST', headers: { authorization: 'Bearer cron' } });
  ok(r.statusCode === 503 && r.body.configured === false && stateOf(db, 'sub_down') === 'inactive' && subs.sub_down.status === 'canceled', `/push/send tries it again, with reminders not set up (${r.statusCode})`);
}));

await group('a test key where a live one belongs', () => withEnv(ENV, async () => {
  const stripe = fakeStripe({});
  const no = (mode, other) => Object.assign(new Error(`No such subscription: 'sub_1'; a similar object exists in ${mode} mode, but a ${other} mode key was used to make this request.`), { type: 'StripeInvalidRequestError', code: 'resource_missing', statusCode: 404 });
  const db = database({ supporter_entitlements: [nobody('sub_1')] });
  const L = load('lib/stripe.js', { stripe: stripe.package, './supabase': supabase(db) });
  let error = no('live', 'test');
  stripe.client.subscriptions.retrieve = async () => { throw error; };
  stripe.client.subscriptions.cancel = async () => { throw error; };
  same(await L.cancelUnowned(), { cancelled: [], failed: ['sub_1'] }, 'it is there, and is still charged for');
  ok(stateOf(db, 'sub_1') === 'active', 'so it stays to be cancelled');
  error = no('test', 'live');
  same(await L.cancelUnowned(), { cancelled: ['sub_1'], failed: [] }, 'a test one was never money');
}));

await group('Stripe not set up: the ids are logged for the owner, and stay', () => withEnv({ ...ENV, STRIPE_SECRET_KEY: undefined }, async () => {
  const db = database({ supporter_entitlements: [nobody('sub_1')] });
  const L = load('lib/stripe.js', { stripe: () => { throw new Error('no key'); }, './supabase': supabase(db) });
  logs.length = 0;
  same(await L.cancelUnowned(), { cancelled: [], failed: ['sub_1'] }, 'none cancelled');
  ok(stateOf(db, 'sub_1') === 'active' && logs.some((l) => l.includes('sub_1')), 'still to do, and said');
}));

await group('the webhook, before anything is written', () => withEnv(ENV, async () => {
  const at = Math.floor(Date.now() / 1000);
  const run = async (rows, sub, { type = 'customer.subscription.updated', known = [], subs = null, cancel } = {}) => {
    const db = database({ supporter_entitlements: rows, account_dids: known.map((did) => ({ did })) });
    const stripe = fakeStripe(subs || { [sub.id]: { status: sub.status, price: sub.items.data[0].price.id } }, { cancel });
    const handler = load('api/stripe/webhooks.js', { stripe: stripe.package, './supabase': supabase(db) });
    const res = response();
    await handler({ method: 'POST', headers: { 'stripe-signature': 'good' }, async *[Symbol.asyncIterator]() { yield Buffer.from(JSON.stringify({ type, created: at, data: { object: sub } })); } }, res);
    return { res, db, stripe, row: db.tables.get('trackerapp_supporter_entitlements').find((r) => r.external_id === sub.id) };
  };
  const sub = (more = {}) => ({ id: 'sub_1', status: 'active', customer: 'cus_ann', metadata: { ethogram_did: ANN }, items: { data: [{ price: { id: 'price_monthly' } }] }, ...more });

  let r = await run([nobody('sub_1')], sub({ metadata: {} }));
  ok(r.res.statusCode === 200 && r.row.did === null && r.row.customer_ref === null, 'a row with no account: 200, and it gets none');
  ok(!r.stripe.calls.some((c) => /customer|sessions/.test(c)), 'its account is never looked up');
  ok(r.stripe.calls.includes('cancel sub_1') && r.row.state === 'inactive', 'and it is cancelled');
  r = await run([nobody('sub_1')], sub({ status: 'canceled', metadata: {} }), { type: 'customer.subscription.deleted' });
  ok(r.res.statusCode === 200 && r.row.state === 'inactive' && !r.row.did && !r.stripe.calls.length, `its end: inactive, nobody looked up, nothing to cancel (${r.stripe.calls})`);
  r = await run([nobody('sub_1')], sub(), { cancel: async () => { throw Object.assign(new Error('x'), { type: 'StripeAPIError' }); } });
  ok(r.res.statusCode === 200 && r.row.state === 'active' && !r.row.did, 'a cancel that fails: 200, and left for /push/send');
  r = await run([nobody('sub_1')], sub({ items: { data: [{ price: { id: 'price_old' } }] } }));
  ok(r.stripe.calls.includes('cancel sub_1'), 'a plan of ours whose price has changed since is still ours');

  r = await run([], sub());
  ok(r.res.statusCode === 200 && r.row && !r.row.did && !r.row.customer_ref && r.stripe.calls.includes('cancel sub_1') && r.row.state === 'inactive', 'no row, and nothing here of its account: written with nobody on it, and cancelled');
  r = await run([], sub({ items: { data: [{ price: { id: 'price_else' } }] } }));
  ok(r.res.statusCode === 200 && !r.row && !r.stripe.calls.some((c) => /cancel/.test(c)), 'the same on another product\'s price: not ours to write or cancel');
  r = await run([], sub({ status: 'canceled' }), { type: 'customer.subscription.deleted' });
  ok(r.res.statusCode === 200 && !r.row, 'the end of one we hold nothing of: nothing kept');

  r = await run([], sub(), { known: [ANN] });
  ok(r.row.did === ANN && r.row.state === 'active' && r.row.customer_ref === 'cus_ann' && !r.stripe.calls.includes('cancel sub_1'), 'a first payment of someone we know: as today');
  r = await run([stripeRow('sub_1')], sub({ status: 'past_due' }));
  ok(r.row.did === ANN && r.row.state === 'active' && !r.stripe.calls.includes('cancel sub_1'), 'a row with its account: as today');
  r = await run([stripeRow('sub_1')], sub({ status: 'canceled' }), { type: 'customer.subscription.deleted' });
  ok(r.row.did === ANN && r.row.state === 'inactive', 'and its end');

  for (const table of ['trackerapp_supporter_entitlements', 'trackerapp_account_dids']) {
    const db = database({});
    db.down = (t) => t === table;
    const stripe = fakeStripe({ sub_1: { status: 'active' } });
    const handler = load('api/stripe/webhooks.js', { stripe: stripe.package, './supabase': supabase(db) });
    const res = response();
    await handler({ method: 'POST', headers: { 'stripe-signature': 'good' }, async *[Symbol.asyncIterator]() { yield Buffer.from(JSON.stringify({ type: 'customer.subscription.created', created: at, data: { object: sub() } })); } }, res);
    ok(res.statusCode === 500 && !stripe.calls.some((c) => /cancel/.test(c)), `${table} can't be read: 500, so Stripe asks again, and nothing is cancelled on a guess`);
  }
}));

await group('the payment page, and what still bills', () => withEnv({ ...ENV, NODE_ENV: undefined, FRONTEND_URL: 'https://app.example' }, async () => {
  const db = database({ frontend_sessions: [{ token: 'ann', user_did: ANN, expires_at: inDays(9) }], supporter_entitlements: [
    stripeRow('sub_1'), stripeRow('sub_over', { state: 'inactive' }),
    { provider: 'apple', external_id: '200', did: ANN, state: 'billing_retry', counts: false, environment: 'Sandbox', will_renew: false, expires_at: inDays(-30), updated_at: '2026-01-01T00:00:00Z' },
    { provider: 'apple', external_id: '201', did: ANN, state: 'active', will_renew: true, expires_at: inDays(-61), updated_at: '2026-01-01T00:00:00Z' },
    { provider: 'patreon', external_id: 'p', did: BEN, state: 'active', updated_at: '2026-01-01T00:00:00Z' },
  ] });
  const stripe = fakeStripe({});
  const checkout = load('api/stripe/create-checkout-session.js', { stripe: stripe.package, './supabase': supabase(db) });
  const res = { ...response(), redirect: () => {} };
  await checkout({ method: 'POST', headers: {}, query: {}, body: { plan: 'monthly', session_token: 'ann' } }, res);
  const made = stripe.calls.find((c) => typeof c === 'object');
  ok(made && Math.abs(made.expires_at - Date.now() / 1000 - 31 * 60) < 5, `an open payment page ends in 31 minutes (${made && made.expires_at})`);
  const status = load('api/stripe/status.js', { stripe: stripe.package, './supabase': supabase(db) });
  const get = async (token) => (await call(status, { method: 'GET', headers: { authorization: `Bearer ${token}` } })).body;
  const b = (await get('ann')).billing;
  same(b.map((x) => [x.provider, x.renews, x.until && Math.round((Date.parse(x.until) - Date.now()) / DAY)]), [['stripe', null, null], ['apple', false, -30]], 'every row not over, a Sandbox one too, none of anyone else\'s');
  db.tables.set('trackerapp_supporter_entitlements', []);
  const none = await get('ann');
  ok(none.supporter === null && Array.isArray(none.billing) && none.billing.length === 0, 'nothing bills them: []');
}));

await group('vercel.json', () => {
  const v = JSON.parse(readFileSync(join(BACKEND, 'vercel.json'), 'utf8'));
  ok(v.rewrites.some((r) => r.source === '/account/delete' && r.destination === '/api/account/delete'), 'the rewrite');
  ok(v.headers.some((h) => h.source === '/account/(.*)'), 'the headers');
  ok(v.functions['api/account/delete.js'].maxDuration === 120 && Object.keys(v.functions).indexOf('api/account/delete.js') < Object.keys(v.functions).indexOf('api/**/*.js'), '120 s, before the glob');
});

say(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
