#!/usr/bin/env node
/**
 * check-account-terms — accepting the terms, and what the terms step and the
 * on/off switch add to the account's email address (D-40, D-41;
 * lib/account-terms.js, api/account/terms.js, lib/account-email.js, sql/034).
 *
 * What it holds to: what ENABLE_EMAIL adds to a sign-in and to the client
 * metadata, and that a host refusing the word is asked again without it (and
 * without the `space:` words first); the terms library over a fake database
 * (the first acceptance stands); what a sign-in keeps of an address (a new
 * one keeps the choices, a host that fails or hangs never holds the sign-in,
 * an account marked `withheld` keeps its mark and no address); the endpoint's
 * every answer, the newsletter's tick included; and that no address is in a
 * log line or in the session answer.
 * The scope words, the choices and the sending are ../../scripts/
 * check-oauth-scopes.mjs's; what the SQL does is check-account-sql.mjs's.
 *
 *   node scripts/check-account-terms.mjs     (npm run check runs it too)
 */

import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { inspect } from 'node:util';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');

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
const ADDRESS = 'ann@mail.example';
const EMAILS = 'trackerapp_account_emails';
const TERMS = 'trackerapp_terms_acceptances';

/* ── A Supabase client over plain arrays ─────────────────────────────────── */

const KEYS = { [TERMS]: ['did', 'version'], [EMAILS]: ['did'] };
const DEFAULTS = { [EMAILS]: { email: null, email_confirmed: false, news_opt_in: false, notify_opt_in: false, withheld: false } };
// What sql/034's trigger does to a row marked `withheld`.
const settle = (table, row) => (table === EMAILS && row.withheld
  ? Object.assign(row, { email: null, email_confirmed: false, news_opt_in: false, notify_opt_in: false })
  : row);

function database({ missing = false, down = false } = {}) {
  const tables = new Map();
  const rowsOf = (t) => { if (!tables.has(t)) tables.set(t, []); return tables.get(t); };
  const db = { tables, rowsOf, missing, down, writes: 0 };
  db.from = (table) => {
    let op = { kind: 'select' };
    const where = [];
    let sort = null;
    let max = Infinity;
    let one = false;
    const run = () => {
      if (db.down) return { data: null, error: { message: 'connection refused', code: '08006' } };
      if (db.missing) return { data: null, error: { message: 'no such table', code: 'PGRST205' } };
      const rows = rowsOf(table);
      if (op.kind === 'upsert') {
        db.writes++;
        const key = KEYS[table];
        const at = rows.findIndex((r) => key.every((k) => r[k] === op.row[k]));
        if (at < 0) rows.push(settle(table, { ...(DEFAULTS[table] || {}), ...op.row }));
        else if (!op.options.ignoreDuplicates) rows[at] = settle(table, { ...rows[at], ...op.row });
        return { data: null, error: null };
      }
      const hit = rows.filter((r) => where.every((f) => f(r)));
      if (op.kind === 'update') {
        db.writes++;
        hit.forEach((r) => settle(table, Object.assign(r, op.patch)));
        const out = hit.map((r) => ({ ...r }));
        return { data: one ? out[0] || null : out, error: null };
      }
      if (op.kind === 'delete') {
        db.writes++;
        for (const r of hit) rows.splice(rows.indexOf(r), 1);
        return { data: null, error: null };
      }
      let out = hit;
      if (sort) out = [...out].sort((a, b) => (a[sort.c] - b[sort.c]) * (sort.up ? 1 : -1));
      out = out.slice(0, max).map((r) => ({ ...r }));
      return { data: one ? out[0] || null : out, error: null };
    };
    const q = {
      select: () => q,
      upsert: (row, options = {}) => { op = { kind: 'upsert', row, options }; return q; },
      update: (patch) => { op = { kind: 'update', patch }; return q; },
      delete: () => { op = { kind: 'delete' }; return q; },
      eq: (c, v) => { where.push((r) => r[c] === v); return q; },
      order: (c, { ascending = true } = {}) => { sort = { c, up: ascending }; return q; },
      limit: (n) => { max = n; return q; },
      maybeSingle: () => { one = true; return q; },
      then: (yes, no) => Promise.resolve().then(run).then(yes, no),
    };
    return q;
  };
  return db;
}

// lib/account-email.js asks lib/supabase.js for its client when first needed:
// answer with whichever fake the group at hand is using.
let live = database();
require.cache[require.resolve('../lib/supabase.js')] = {
  id: require.resolve('../lib/supabase.js'),
  filename: require.resolve('../lib/supabase.js'),
  loaded: true,
  exports: { getSupabaseClient: () => live },
};

const S = require('../lib/scopes.js');
const T = require('../lib/account-terms.js');
const E = require('../lib/account-email.js');
const { handleTerms } = require('../api/account/terms.js');

/** A sign-in at a host that answers getSession with `body` (or does `how`). */
function hostSession(body, how = 'ok') {
  const s = { calls: 0 };
  s.fetchHandler = async (path) => {
    s.calls++;
    s.path = path;
    if (how === 'throws') throw new Error('socket hang up');
    if (how === 'hangs') return new Promise(() => {});
    if (how === 'refuses') return { ok: false, status: 401, json: async () => ({ error: 'InvalidToken' }) };
    if (how === 'page') return { ok: true, status: 200, json: async () => { throw new SyntaxError('Unexpected token <'); } };
    return { ok: true, status: 200, json: async () => body };
  };
  return s;
}

/* ── What ENABLE_EMAIL changes ───────────────────────────────────────────── */

// The backend under an env, in a process of its own: its config is read once.
function backendUnder(env) {
  const script = `
    for (const l of ['log','info','warn','error','debug']) console[l] = () => {};
    const config = require('./lib/config.js');
    const oauthClient = require('./lib/oauth-client.js');
    oauthClient.resolveDid = async () => null;
    const login = require('./api/oauth/login.js');
    login.signInScopes('ann.example').then((rungs) => {
      process.stdout.write(JSON.stringify({
        enabled: config.emailEnabled, scope: config.OAUTH_SCOPE, declared: config.clientMetadata.scope,
        extra: config.EXTRA_SCOPE_TOKENS, emailTokens: config.EMAIL_SCOPE_TOKENS, rungs,
      }));
      process.exit(0);
    });`;
  const clean = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(ENABLE_|SUPABASE_|OAUTH_|NATIVE_|GROUP_)/.test(k)));
  return JSON.parse(execFileSync(process.execPath, ['-e', script], { cwd: BACKEND, env: { ...clean, NODE_ENV: 'development', ...env }, encoding: 'utf8' }));
}
const words = (scope) => scope.split(' ');
const uniq = (list) => [...new Set(list)];

await group('off by default: a sign-in asks for nothing new', () => {
  const b = backendUnder({ ENABLE_SPACES: 'true' });
  ok(b.enabled === false && b.emailTokens.length === 0, 'the flag is off');
  ok(!words(b.scope).some((w) => w.startsWith('account')) && !words(b.declared).some((w) => w.startsWith('account')), 'no account word asked for or declared');
  same(uniq(b.rungs).length, 4, 'four ways to ask, as before');
  ok(b.rungs.every((r) => !S.allowsEmail(r)), 'none of them for the address');
  const none = backendUnder({ ENABLE_EMAIL: 'TRUE' });
  ok(none.enabled === false, "only the exact 'true' turns it on");
});

await group('on: asked for at sign-in, declared, and never in the way', () => {
  const b = backendUnder({ ENABLE_EMAIL: 'true', ENABLE_SPACES: 'true' });
  ok(b.enabled === true, 'the flag is on');
  same(b.emailTokens, ['account:email'], 'one word, to read');
  ok(words(b.scope).includes('account:email') && words(b.declared).includes('account:email'), 'asked for, and declared word for word');
  ok(!words(b.declared).some((w) => /^account:email\?/.test(w) || w === 'transition:email' || w === 'account:repo' || w === 'account:status'), 'nothing to change it, and no other account word');
  const rungs = uniq(b.rungs);
  same(rungs.length, 6, 'six ways to ask');
  ok(rungs[0] === b.scope && S.allowsEmail(rungs[0]) && words(rungs[0]).some((w) => w.startsWith('space:')), 'first: everything');
  ok(S.allowsEmail(rungs[1]) && words(rungs[1]).some((w) => w.startsWith('space:')) && !words(rungs[1]).includes(S.APP_SET_SCOPE), 'then word by word');
  ok([rungs[2], rungs[3]].every((r) => S.allowsEmail(r) && !words(r).some((w) => w.startsWith('space:'))), 'then without the space words, the address kept');
  ok(words(rungs[2]).includes(S.APP_SET_SCOPE) && !words(rungs[3]).includes(S.APP_SET_SCOPE), 'as the set, then word by word');
  ok([rungs[4], rungs[5]].every((r) => !S.allowsEmail(r) && !words(r).some((w) => w.startsWith('space:') || w.startsWith('account'))), 'last without it: what a sign-in asked before');
  same([rungs[4], rungs[5]], [S.baseScopeTokens().join(' '), S.baseScopeTokens({ plain: true }).join(' ')], 'the base, both forms');
  ok(rungs.every((r) => words(r).every((w) => words(b.declared).includes(w))), 'every word of every rung is declared');
  const alone = backendUnder({ ENABLE_EMAIL: 'true' });
  ok(words(alone.scope).includes('account:email') && !words(alone.scope).some((w) => w.startsWith('space:')), 'on without spaces');
  same(uniq(alone.rungs).length, 4, 'four ways then: with it twice, without it twice');
});

/* ── The terms library ───────────────────────────────────────────────────── */

await group('an acceptance: what is taken', () => {
  same(T.validAcceptance({ version: 1, policyDate: 'December 31, 2026' }), { version: 1, policyDate: 'December 31, 2026', client: 'web' }, 'the least');
  same(T.validAcceptance({ version: 3, policyDate: ' 1 May 2027 ', client: 'ios', news: true }), { version: 3, policyDate: '1 May 2027', client: 'ios', news: true }, 'the most');
  for (const bad of [null, [], 'x', {}, { version: 1 }, { policyDate: 'x' }, { version: 0, policyDate: 'x' }, { version: -1, policyDate: 'x' }, { version: 1.5, policyDate: 'x' }, { version: '1', policyDate: 'x' },
    { version: 1001, policyDate: 'x' }, { version: 1, policyDate: '' }, { version: 1, policyDate: '   ' }, { version: 1, policyDate: 5 }, { version: 1, policyDate: 'x'.repeat(41) },
    { version: 1, policyDate: 'a\nb' }, { version: 1, policyDate: 'x', client: 'android' }, { version: 1, policyDate: 'x', news: 'yes' }, { version: 1, policyDate: 'x', news: 1 }]) {
    ok(typeof T.validAcceptance(bad).error === 'string', `refused: ${JSON.stringify(bad)}`);
  }
});

await group('acceptances: the first of a version stands, the newest is the one read', async () => {
  const db = database();
  same(await T.acceptedVersion(db, ANN), { known: true, version: 0 }, 'none yet');
  await T.recordAcceptance(db, ANN, { version: 1, policyDate: 'December 31, 2026', client: 'web' });
  await T.recordAcceptance(db, ANN, { version: 1, policyDate: 'some other day', client: 'ios' });
  same(db.rowsOf(TERMS), [{ did: ANN, version: 1, policy_date: 'December 31, 2026', client: 'web' }], 'accepted twice: one row, the first');
  await T.recordAcceptance(db, ANN, { version: 3, policyDate: 'May 1, 2027', client: 'web' });
  await T.recordAcceptance(db, ANN, { version: 2, policyDate: 'March 1, 2027', client: 'web' });
  same(await T.acceptedVersion(db, ANN), { known: true, version: 3 }, 'the newest, whatever order they came in');
  same(await T.acceptedVersion(db, BEN), { known: true, version: 0 }, 'someone else: none');
  same(await T.acceptedVersion(database({ missing: true }), ANN), { known: false, missing: true }, 'no table: unknown, and said so');
  same(await T.acceptedVersion(database({ down: true }), ANN), { known: false, missing: false }, 'a failed read: unknown');
  const fails = async (p) => { try { await p; return null; } catch (e) { return e; } };
  const noTable = await fails(T.recordAcceptance(database({ missing: true }), ANN, { version: 1, policyDate: 'x', client: 'web' }));
  ok(noTable instanceof T.TermsError && noTable.code === 'not_configured', 'kept nowhere: not_configured');
  const blip = await fails(T.recordAcceptance(database({ down: true }), ANN, { version: 1, policyDate: 'x', client: 'web' }));
  ok(blip instanceof T.TermsError && blip.code === 'store_failed', 'a failed write: store_failed');
});

/* ── What a sign-in keeps of an address ──────────────────────────────────── */

const rowOf = (did) => live.rowsOf(EMAILS).find((r) => r.did === did) || null;

await group('a sign-in: the address is kept, a new one keeps the choices', async () => {
  live = database();
  const host = (body) => hostSession(body);
  let s = host({ did: ANN, email: ADDRESS, emailConfirmed: true });
  same(await E.recordAccountEmail(ANN, s, { allowed: false }), 'not-granted', 'no grant for it');
  ok(s.calls === 0 && live.writes === 0, 'the host is never asked, nothing is written');
  same(await E.recordAccountEmail(ANN, s, { allowed: true }), 'saved', 'granted: kept');
  ok(s.path === '/xrpc/com.atproto.server.getSession' && s.calls === 1, 'asked of getSession, once');
  same([rowOf(ANN).email, rowOf(ANN).email_confirmed, rowOf(ANN).news_opt_in, rowOf(ANN).notify_opt_in], [ADDRESS, true, false, false], 'the address, confirmed, both choices off');
  same(await E.emailHeld(ANN), { known: true, held: true }, 'held');
  same(await E.emailHeld(BEN), { known: true, held: false }, 'someone else: not');
  same((await E.setEmailChoices(ANN, { news: true })).news, true, 'the newsletter on');
  await E.recordAccountEmail(ANN, host({ email: 'new@mail.example' }), { allowed: true });
  same([rowOf(ANN).email, rowOf(ANN).email_confirmed, rowOf(ANN).news_opt_in], ['new@mail.example', false, true], 'a changed address, unconfirmed now, the choice kept');
  same(await E.recordAccountEmail(ANN, host({ did: ANN }), { allowed: true }), 'none', 'the account has no address any more');
  ok(rowOf(ANN) === null, 'the row goes, choices included');
  same(await E.setEmailChoices(ANN, { news: true }), null, 'no address: nothing to choose, nothing written');
  ok(rowOf(ANN) === null, 'and no row made for the choice alone');
});

await group('a host that fails or hangs never holds the sign-in', async () => {
  live = database();
  await E.recordAccountEmail(ANN, hostSession({ email: ADDRESS, emailConfirmed: true }), { allowed: true });
  for (const how of ['throws', 'refuses']) {
    same(await E.recordAccountEmail(ANN, hostSession({ email: 'x@y.example' }, how), { allowed: true }), 'failed', `a host that ${how}: failed, never a throw`);
  }
  same(rowOf(ANN).email, ADDRESS, 'and what was kept stays');
  const before = Date.now();
  same(await E.recordAccountEmail(ANN, hostSession({ email: 'x@y.example' }, 'hangs'), { allowed: true, timeoutMs: 40 }), 'failed', 'a host that never answers: failed');
  ok(Date.now() - before < 2000, 'in time');
  ok(E.HOST_MS > 0 && E.HOST_MS <= 5000, 'a few seconds at most by default');
  same(rowOf(ANN).email, ADDRESS, 'the address kept before still stands');
  live = database({ down: true });
  same(await E.recordAccountEmail(ANN, hostSession({ email: ADDRESS }), { allowed: true }), 'failed', 'a store that fails: failed, never a throw');
  same(await E.emailHeld(ANN), { known: false }, 'and whether one is held is unknown');
  live = database({ missing: true });
  same(await E.emailHeld(ANN), { known: false }, 'no table: unknown');
});

await group('withheld: someone who asked us not to keep their address', async () => {
  live = database();
  await E.recordAccountEmail(ANN, hostSession({ email: ADDRESS, emailConfirmed: true }), { allowed: true });
  await E.setEmailChoices(ANN, { news: true, notifications: true });
  // Set by hand, in the database (docs/EMAIL.md); the trigger then empties it.
  settle(EMAILS, Object.assign(live.rowsOf(EMAILS)[0], { withheld: true }));
  same([rowOf(ANN).email, rowOf(ANN).news_opt_in, rowOf(ANN).notify_opt_in], [null, false, false], 'no address, both choices off');
  same(await E.recordAccountEmail(ANN, hostSession({ email: ADDRESS, emailConfirmed: true }), { allowed: true }), 'saved', 'a later sign-in writes as ever');
  same([rowOf(ANN).email, rowOf(ANN).withheld], [null, true], 'and the row still holds no address');
  same(await E.emailHeld(ANN), { known: true, held: false }, 'not held');
  same(await E.setEmailChoices(ANN, { news: true }), null, 'no choices to turn on');
  same((await E.getEmailChoices(ANN)).email, null, 'Settings is told there is no address');
  same(await E.recordAccountEmail(ANN, hostSession({ did: ANN }), { allowed: true }), 'none', 'a sign-in with no address');
  ok(rowOf(ANN) && rowOf(ANN).withheld === true, 'never deletes the mark');
  const forget = readFileSync(join(BACKEND, 'lib/account-email.js'), 'utf8');
  ok(/\.delete\(\)\.eq\('did', did\)\.eq\('withheld', false\)/.test(forget), 'forgetAccountEmail leaves a withheld row');
});

/* ── The endpoint ────────────────────────────────────────────────────────── */

function world({ emailEnabled = true, db = database(), held = true } = {}) {
  live = db;
  if (held && db && !db.missing && !db.down) db.rowsOf(EMAILS).push({ ...DEFAULTS[EMAILS], did: ANN, email: ADDRESS, email_confirmed: true });
  const tokens = { 'ann-phone': { userDid: ANN, error: null }, 'ben-phone': { userDid: BEN, error: null }, gone: { userDid: null, error: null, dataDeleted: true }, blip: { userDid: null, error: 'QUERY_ERROR' } };
  const deps = {
    db,
    emailEnabled,
    validateSession: async (t) => tokens[t] || { userDid: null, error: null },
    setEmailChoices: E.setEmailChoices,
  };
  const ask = async ({ method = 'POST', token = 'ann-phone', body, type = 'application/json' } = {}) => {
    const out = { status: 200, headers: {}, body: undefined };
    const res = {
      setHeader: (k, v) => { out.headers[k.toLowerCase()] = v; },
      status: (n) => { out.status = n; return res; },
      json: (b) => { out.body = b; return res; },
      end: () => res,
    };
    const req = { method, query: {}, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(type ? { 'content-type': type } : {}) }, body };
    await handleTerms(req, res, deps);
    return out;
  };
  return { ask, db, deps };
}
const terms = { version: 1, policyDate: 'December 31, 2026' };
const codeOf = (r) => `${r.status} ${r.body && r.body.code}`;

await group('refusals', async () => {
  const w = world();
  same(codeOf(await w.ask({ method: 'GET' })), '405 METHOD_NOT_ALLOWED', 'the terms are only posted');
  same(codeOf(await w.ask({ method: 'DELETE' })), '405 METHOD_NOT_ALLOWED', 'nor deleted');
  same(codeOf(await w.ask({ body: terms, type: 'text/plain' })), '415 UNSUPPORTED_MEDIA_TYPE', 'not JSON');
  same(codeOf(await w.ask({ body: terms, token: null })), '401 FRONTEND_SESSION_INVALID', 'no token');
  same(codeOf(await w.ask({ body: terms, token: 'nobody' })), '401 FRONTEND_SESSION_INVALID', 'a token of no session');
  const gone = await w.ask({ body: terms, token: 'gone' });
  ok(codeOf(gone) === '401 DATA_DELETED' && gone.body.authenticated === false, 'an account whose data was deleted');
  same(codeOf(await w.ask({ body: terms, token: 'blip' })), '503 VALIDATION_TRANSIENT_ERROR', 'a session that couldn\'t be checked');
  for (const body of [undefined, null, 'x', [], {}, { version: 0, policyDate: 'x' }, { version: 1 }, { ...terms, news: 'yes' }]) {
    same(codeOf(await w.ask({ body })), '400 BAD_REQUEST', `a bad acceptance ${JSON.stringify(body)}`);
  }
  ok(w.db.writes === 0, 'and none of them kept anything');
  same(codeOf(await world({ db: null }).ask({ body: terms })), '503 not_configured', 'nowhere to keep it');
  same(codeOf(await world({ db: database({ missing: true }) }).ask({ body: terms })), '503 not_configured', 'sql/034 not applied');
  same(codeOf(await world({ db: database({ down: true }) }).ask({ body: terms })), '503 STORE_FAILED', 'a store that fails: try again');
  same(codeOf(await world({ db: database({ down: true }) }).ask({ body: { ...terms, news: true } })), '503 STORE_FAILED', 'nor is the tick alone kept');
  const o = await w.ask({ method: 'OPTIONS' });
  ok(o.status === 200 && o.headers['access-control-allow-methods'] === 'POST, OPTIONS' && o.body === undefined, 'a preflight');
});

await group('POST /account/terms', async () => {
  const w = world();
  const first = await w.ask({ body: terms });
  same([first.status, first.body], [200, { success: true, accepted: 1, news: false }], 'kept, the newsletter left off');
  ok(first.headers['cache-control'] === 'no-store', 'never cached');
  same(w.db.rowsOf(TERMS), [{ did: ANN, version: 1, policy_date: 'December 31, 2026', client: 'web' }], 'the row, for the session\'s account');
  same(rowOf(ANN).news_opt_in, false, 'no tick: the newsletter stays off');
  await w.ask({ body: { ...terms, policyDate: 'another day' } });
  ok(w.db.rowsOf(TERMS).length === 1 && w.db.rowsOf(TERMS)[0].policy_date === 'December 31, 2026', 'again: the first stands');
  same((await w.ask({ body: { version: 2, policyDate: 'March 1, 2027', client: 'ios' } })).body, { success: true, accepted: 2, news: false }, 'a later version');
  same((await w.ask({ body: terms })).body.accepted, 2, 'an older one after it: the newest is still the answer');
  // Whose it is comes from the session alone.
  await w.ask({ body: { ...terms, did: BEN, email: 'someone@else.example', address: 'someone@else.example', news: true } });
  ok(!w.db.rowsOf(TERMS).some((r) => r.did === BEN) && !w.db.rowsOf(EMAILS).some((r) => r.did === BEN || r.email !== ADDRESS), 'a DID or an address in the body is never used');

  const yes = world();
  same((await yes.ask({ body: { ...terms, news: true } })).body, { success: true, accepted: 1, news: true }, 'the tick: the newsletter on');
  ok(rowOf(ANN).news_opt_in === true && typeof rowOf(ANN).news_opt_in_at === 'string' && rowOf(ANN).notify_opt_in === false, 'kept beside the address with when, email notifications untouched');
  const no = world();
  await no.ask({ body: { ...terms, news: true } });
  same((await no.ask({ body: { version: 2, policyDate: 'March 1, 2027', news: false } })).body, { success: true, accepted: 2, news: false }, 'a later acceptance without the tick');
  same(rowOf(ANN).news_opt_in, true, 'never turns the newsletter off');
  const none = world({ held: false });
  same((await none.ask({ body: { ...terms, news: true } })).body, { success: true, accepted: 1, news: false }, 'no address kept: accepted, the tick dropped');
  ok(none.db.rowsOf(EMAILS).length === 0, 'and no row made for it');
  const off = world({ emailEnabled: false });
  same((await off.ask({ body: { ...terms, news: true } })).body, { success: true, accepted: 1, news: false }, 'a deployment that keeps no addresses still keeps acceptances');
  same(rowOf(ANN).news_opt_in, false, 'and turns nothing on');
  const other = world();
  await other.ask({ body: { ...terms, news: true }, token: 'ben-phone' });
  ok(other.db.rowsOf(TERMS)[0].did === BEN && rowOf(ANN).news_opt_in === false, 'someone else\'s tick is their own');
});

/* ── What leaves the server ──────────────────────────────────────────────── */

await group('nothing private in a log, and the session answer never carries an address', () => {
  const all = logs.join('\n');
  ok(logs.length > 20, `(${logs.length} lines)`);
  for (const secret of [ADDRESS, 'new@mail.example', 'mail.example', 'ann-phone', 'ben-phone', ANN, BEN]) ok(!all.includes(secret), `no log line holds ${secret}`);
  const code = (file) => readFileSync(join(BACKEND, file), 'utf8').replace(/^\s*(\/\/|\*).*$/gm, '');
  const session = code('api/oauth/session.js');
  ok(/email: kept\.known \? \{ held: kept\.held === true \} : null/.test(session), 'held, and nothing else');
  ok(!/kept\.(email|address|confirmed)|getEmailChoices|\.email_confirmed/.test(session), 'the address itself is read nowhere there');
  ok(/db && config\.emailEnabled \? emailHeld\(userDid\)/.test(session) && session.match(/emailHeld\(/g).length === 1, 'asked only where the deployment keeps addresses');
  const held = code('lib/account-email.js').match(/async function emailHeld[\s\S]*?\n}\n/)[0];
  ok(/return \{ known: true, held: !!choices\.email \}/.test(held) && !/return \{[^}]*email:/.test(held), 'emailHeld answers a yes or no');
  const callback = code('api/oauth/callback.js');
  ok(/allowed: config\.emailEnabled === true && scopes\.allowsEmail\(granted\)/.test(callback), 'the callback reads it only where the deployment asks and the grant covers it');
  ok(callback.indexOf('await recordAccountEmail(') > 0 && callback.indexOf('await recordAccountEmail(') < callback.indexOf('frontendSessionStore.create('), 'and waits for it before the session is handed over');
});

await group('vercel.json', () => {
  const v = JSON.parse(readFileSync(join(BACKEND, 'vercel.json'), 'utf8'));
  same(v.rewrites.filter((r) => r.source === '/account/terms').map((r) => r.destination), ['/api/account/terms'], 'the terms, once');
  same(v.rewrites.filter((r) => r.source === '/account/email').map((r) => r.destination), ['/api/account/email'], 'the email choices, once');
  const h = v.headers.find((x) => x.source === '/account/(.*)');
  ok(h && /GET, POST, OPTIONS/.test(JSON.stringify(h)), 'under the account headers');
});

say(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
