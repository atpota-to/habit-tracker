#!/usr/bin/env node
/**
 * check-account-contact — accepting the terms and the account's email address
 * (D-39, D-40; lib/account-contact.js, api/account/contact.js, sql/034).
 *
 * What it holds to: which granted scopes let the app read an address; what
 * ENABLE_EMAIL adds to a sign-in and to the client metadata, and that a host
 * refusing the word is asked again without it (and without the `space:` words
 * first); the library over a fake database (the first acceptance stands, an
 * address and the news choice never overwrite each other, a host that fails,
 * hangs or sends nonsense is read as no address); and the endpoint's every
 * answer, with no address taken from a client and none in a log line.
 * What the SQL does to these rows on a deletion is check-account-sql.mjs's.
 *
 *   node scripts/check-account-contact.mjs     (npm run check runs it too)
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

const S = require('../lib/scopes.js');
const C = require('../lib/account-contact.js');
const { handleContact } = require('../api/account/contact.js');

const ANN = 'did:plc:ann';
const BEN = 'did:plc:ben';
const ADDRESS = 'ann@mail.example';

/* ── A Supabase client over plain arrays ─────────────────────────────────── */

const KEYS = { trackerapp_terms_acceptances: ['did', 'version'], trackerapp_account_emails: ['did'] };
const DEFAULTS = { trackerapp_account_emails: { email: null, confirmed: null, news: false } };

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
        if (at < 0) rows.push({ ...(DEFAULTS[table] || {}), ...op.row });
        else if (!op.options.ignoreDuplicates) rows[at] = { ...rows[at], ...op.row };
        return { data: null, error: null };
      }
      let hit = rows.filter((r) => where.every((f) => f(r)));
      if (sort) hit = [...hit].sort((a, b) => (a[sort.c] - b[sort.c]) * (sort.up ? 1 : -1));
      hit = hit.slice(0, max).map((r) => ({ ...r }));
      return { data: one ? hit[0] || null : hit, error: null };
    };
    const q = {
      select: () => q,
      upsert: (row, options = {}) => { op = { kind: 'upsert', row, options }; return q; },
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

/* ── Which grants read an address ────────────────────────────────────────── */

await group('which granted scopes let the app read the address', () => {
  ok(S.EMAIL_SCOPE === 'account:email', 'the word');
  for (const yes of ['account:email', 'atproto account:email blob:image/*', 'account:email?action=read', 'account:email?action=manage', 'account?attr=email', 'account?attr=email&action=read', 'transition:email']) {
    ok(S.allowsEmail(yes) === true, `yes: ${yes}`);
  }
  for (const no of ['', null, undefined, 'atproto', 'transition:generic', 'account:repo', 'account:status', 'account:email?action=write', 'account:email?attr=email', 'accounts:email', 'repo:account.email', 'include:app.ethogram.authFull']) {
    ok(S.allowsEmail(no) === false, `no: ${no}`);
  }
  ok(S.allowsEmail(S.baseScopeTokens().join(' ')) === false, 'the base alone never does');
  ok(S.allowsEmail(S.baseScopeTokens({ extraTokens: [S.EMAIL_SCOPE] }).join(' ')), 'the base with the word does');
});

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

/* ── The library ─────────────────────────────────────────────────────────── */

await group('an acceptance: what is taken', () => {
  same(C.validAcceptance({ version: 1, policyDate: 'December 31, 2026' }), { version: 1, policyDate: 'December 31, 2026', client: 'web' }, 'the least');
  same(C.validAcceptance({ version: 3, policyDate: ' 1 May 2027 ', client: 'ios', news: true }), { version: 3, policyDate: '1 May 2027', client: 'ios', news: true }, 'the most');
  for (const bad of [null, [], 'x', {}, { version: 1 }, { policyDate: 'x' }, { version: 0, policyDate: 'x' }, { version: -1, policyDate: 'x' }, { version: 1.5, policyDate: 'x' }, { version: '1', policyDate: 'x' },
    { version: 1001, policyDate: 'x' }, { version: 1, policyDate: '' }, { version: 1, policyDate: '   ' }, { version: 1, policyDate: 5 }, { version: 1, policyDate: 'x'.repeat(41) },
    { version: 1, policyDate: 'a\nb' }, { version: 1, policyDate: 'x', client: 'android' }, { version: 1, policyDate: 'x', news: 'yes' }, { version: 1, policyDate: 'x', news: 1 }]) {
    ok(typeof C.validAcceptance(bad).error === 'string', `refused: ${JSON.stringify(bad)}`);
  }
});

await group('acceptances: the first of a version stands, the newest is the one read', async () => {
  const db = database();
  same(await C.acceptedVersion(db, ANN), { known: true, version: 0 }, 'none yet');
  await C.recordAcceptance(db, ANN, { version: 1, policyDate: 'December 31, 2026', client: 'web' });
  await C.recordAcceptance(db, ANN, { version: 1, policyDate: 'some other day', client: 'ios' });
  same(db.rowsOf('trackerapp_terms_acceptances'), [{ did: ANN, version: 1, policy_date: 'December 31, 2026', client: 'web' }], 'accepted twice: one row, the first');
  await C.recordAcceptance(db, ANN, { version: 3, policyDate: 'May 1, 2027', client: 'web' });
  await C.recordAcceptance(db, ANN, { version: 2, policyDate: 'March 1, 2027', client: 'web' });
  same(await C.acceptedVersion(db, ANN), { known: true, version: 3 }, 'the newest, whatever order they came in');
  same(await C.acceptedVersion(db, BEN), { known: true, version: 0 }, 'someone else: none');
  same(await C.acceptedVersion(database({ missing: true }), ANN), { known: false, missing: true }, 'no table: unknown, and said so');
  same(await C.acceptedVersion(database({ down: true }), ANN), { known: false, missing: false }, 'a failed read: unknown');
  const fails = async (p) => { try { await p; return null; } catch (e) { return e; } };
  const noTable = await fails(C.recordAcceptance(database({ missing: true }), ANN, { version: 1, policyDate: 'x', client: 'web' }));
  ok(noTable instanceof C.ContactError && noTable.code === 'not_configured', 'kept nowhere: not_configured');
  const blip = await fails(C.recordAcceptance(database({ down: true }), ANN, { version: 1, policyDate: 'x', client: 'web' }));
  ok(blip instanceof C.ContactError && blip.code === 'store_failed', 'a failed write: store_failed');
});

await group('an address and the news choice never overwrite each other', async () => {
  const db = database();
  same(await C.contactOf(db, ANN), { known: true, address: null, confirmed: null, news: false }, 'nothing kept');
  await C.setNews(db, ANN, true);
  same(await C.contactOf(db, ANN), { known: true, address: null, confirmed: null, news: true }, 'the choice alone');
  await C.keepEmail(db, ANN, { email: ADDRESS, confirmed: true });
  same(await C.contactOf(db, ANN), { known: true, address: ADDRESS, confirmed: true, news: true }, 'the address beside it');
  await C.keepEmail(db, ANN, { email: 'new@mail.example', confirmed: false });
  same(await C.contactOf(db, ANN), { known: true, address: 'new@mail.example', confirmed: false, news: true }, 'a changed address, the choice kept');
  await C.setNews(db, ANN, false);
  same(await C.contactOf(db, ANN), { known: true, address: 'new@mail.example', confirmed: false, news: false }, 'the choice changed, the address kept');
  ok(db.rowsOf('trackerapp_account_emails').length === 1 && typeof db.rowsOf('trackerapp_account_emails')[0].news_at === 'string' && typeof db.rowsOf('trackerapp_account_emails')[0].read_at === 'string', 'one row, with when each was set');
  await C.keepEmail(db, BEN, { email: 'ben@mail.example', confirmed: null });
  same(await C.contactOf(db, BEN), { known: true, address: 'ben@mail.example', confirmed: null, news: false }, 'a new row starts with no news');
  same(await C.contactOf(database({ missing: true }), ANN), { known: false, missing: true }, 'no table: unknown');
});

await group('what a host says is an address', async () => {
  for (const [value, want] of [[ADDRESS, ADDRESS], [`  ${ADDRESS} `, ADDRESS], ['', null], ['   ', null], [null, null], [undefined, null], [5, null], [{}, null], ['no-at-sign', null], ['two words@x.example', null], ['a@b@c', null], [`${'x'.repeat(320)}@x.example`, null]]) {
    ok(C.cleanEmail(value) === want, `${JSON.stringify(value)} → ${want}`);
  }
  same(await C.readHostEmail(hostSession({ did: ANN, email: ADDRESS, emailConfirmed: true })), { email: ADDRESS, confirmed: true }, 'an address, confirmed');
  same(await C.readHostEmail(hostSession({ did: ANN, email: ADDRESS })), { email: ADDRESS, confirmed: null }, 'the host does not say whether it is confirmed');
  const s = hostSession({ did: ANN, handle: 'ann.example' });
  ok(await C.readHostEmail(s) === null && s.path === '/xrpc/com.atproto.server.getSession', 'a sign-in with no grant for it: the host leaves it out, read as none');
  for (const how of ['throws', 'refuses', 'page']) ok(await C.readHostEmail(hostSession({ email: ADDRESS }, how)) === null, `a host that ${how}: none`);
  const before = Date.now();
  ok(await C.readHostEmail(hostSession({ email: ADDRESS }, 'hangs'), { timeoutMs: 40 }) === null && Date.now() - before < 2000, 'a host that never answers: none, in time');
  ok(await C.readHostEmail(null) === null && await C.readHostEmail({}) === null, 'no sign-in: none');
});

await group('reading and keeping: only when asked for, and granted', async () => {
  const granted = 'atproto account:email';
  const host = () => hostSession({ email: ADDRESS, emailConfirmed: false });
  let db = database(); let s = host();
  ok(await C.refreshEmail({ db, did: ANN, session: s, granted, enabled: false }) === false && s.calls === 0 && db.writes === 0, 'the deployment does not ask: the host is never called');
  s = host();
  ok(await C.refreshEmail({ db, did: ANN, session: s, granted: 'atproto transition:generic', enabled: true }) === false && s.calls === 0, 'no grant for it: never called');
  s = host();
  ok(await C.refreshEmail({ db, did: ANN, session: s, granted, enabled: true }) === true && s.calls === 1, 'granted: read');
  same(await C.contactOf(db, ANN), { known: true, address: ADDRESS, confirmed: false, news: false }, 'and kept');
  ok(await C.refreshEmail({ db, did: ANN, session: hostSession({}, 'throws'), granted, enabled: true }) === false, 'a host that fails: not kept');
  same((await C.contactOf(db, ANN)).address, ADDRESS, 'and what was kept stays');
  ok(await C.refreshEmail({ db: database({ down: true }), did: ANN, session: host(), granted, enabled: true }) === false, 'a store that fails: false, never a throw');
  ok(await C.refreshEmail({ db: null, did: ANN, session: host(), granted, enabled: true }) === false, 'no store: false');
});

/* ── The endpoint ────────────────────────────────────────────────────────── */

function world({ emailEnabled = true, scope = 'atproto account:email', host = { email: ADDRESS, emailConfirmed: true }, how = 'ok', db = database() } = {}) {
  const session = hostSession(host, how);
  const tokens = { 'ann-phone': { userDid: ANN, error: null }, 'ben-phone': { userDid: BEN, error: null }, gone: { userDid: null, error: null, dataDeleted: true }, blip: { userDid: null, error: 'QUERY_ERROR' } };
  const deps = {
    db,
    emailEnabled,
    validateSession: async (t) => tokens[t] || { userDid: null, error: null },
    grantOf: async () => (scope === 'throws' ? Promise.reject(new Error('refresh failed')) : scope === null ? null : { session, scope }),
  };
  const ask = async (what, { method = 'POST', token = 'ann-phone', body, type = 'application/json' } = {}) => {
    const out = { status: 200, headers: {}, body: undefined };
    const res = {
      setHeader: (k, v) => { out.headers[k.toLowerCase()] = v; },
      status: (n) => { out.status = n; return res; },
      json: (b) => { out.body = b; return res; },
      end: () => res,
    };
    const req = { method, query: { what }, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(type ? { 'content-type': type } : {}) }, body };
    await handleContact(req, res, deps);
    return out;
  };
  return { ask, db, session, deps };
}
const terms = { version: 1, policyDate: 'December 31, 2026' };
const codeOf = (r) => `${r.status} ${r.body && r.body.code}`;

await group('refusals', async () => {
  const w = world();
  same(codeOf(await w.ask('other', { body: terms })), '404 NOT_FOUND', 'neither of the two');
  same(codeOf(await w.ask('terms', { method: 'GET' })), '405 METHOD_NOT_ALLOWED', 'the terms are only posted');
  same(codeOf(await w.ask('email', { method: 'DELETE' })), '405 METHOD_NOT_ALLOWED', 'the email: GET or POST');
  same(codeOf(await w.ask('terms', { body: terms, type: 'text/plain' })), '415 UNSUPPORTED_MEDIA_TYPE', 'not JSON');
  same(codeOf(await w.ask('terms', { body: terms, token: null })), '401 FRONTEND_SESSION_INVALID', 'no token');
  same(codeOf(await w.ask('terms', { body: terms, token: 'nobody' })), '401 FRONTEND_SESSION_INVALID', 'a token of no session');
  const gone = await w.ask('terms', { body: terms, token: 'gone' });
  ok(codeOf(gone) === '401 DATA_DELETED' && gone.body.authenticated === false, 'an account whose data was deleted');
  same(codeOf(await w.ask('terms', { body: terms, token: 'blip' })), '503 VALIDATION_TRANSIENT_ERROR', 'a session that couldn\'t be checked');
  for (const body of [undefined, null, 'x', [], {}, { version: 0, policyDate: 'x' }, { version: 1 }, { ...terms, news: 'yes' }]) {
    same(codeOf(await w.ask('terms', { body })), '400 BAD_REQUEST', `a bad acceptance ${JSON.stringify(body)}`);
  }
  for (const body of [{}, { news: 'yes' }, { news: null }, { address: 'x@y.example' }]) same(codeOf(await w.ask('email', { body })), '400 BAD_REQUEST', `a bad choice ${JSON.stringify(body)}`);
  ok(w.db.writes === 0 && w.session.calls === 0, 'and none of them kept or asked anything');
  same(codeOf(await world({ db: null }).ask('terms', { body: terms })), '503 not_configured', 'nowhere to keep it');
  same(codeOf(await world({ db: database({ missing: true }) }).ask('terms', { body: terms })), '503 not_configured', 'sql/034 not applied');
  same(codeOf(await world({ db: database({ down: true }) }).ask('terms', { body: terms })), '503 STORE_FAILED', 'a store that fails: try again');
  same(codeOf(await world({ emailEnabled: false }).ask('email', { method: 'GET' })), '503 not_configured', 'the deployment keeps no addresses: no email endpoint');
  same(codeOf(await world({ emailEnabled: false }).ask('email', { body: { news: true } })), '503 not_configured', 'nor a news choice');
  const o = await w.ask('terms', { method: 'OPTIONS' });
  ok(o.status === 200 && o.headers['access-control-allow-methods'] === 'GET, POST, OPTIONS' && o.body === undefined, 'a preflight');
});

await group('POST /account/terms', async () => {
  const w = world();
  const first = await w.ask('terms', { body: terms });
  same([first.status, first.body], [200, { success: true, accepted: 1 }], 'kept');
  ok(first.headers['cache-control'] === 'no-store', 'never cached');
  same(w.db.rowsOf('trackerapp_terms_acceptances'), [{ did: ANN, version: 1, policy_date: 'December 31, 2026', client: 'web' }], 'the row, for the session\'s account');
  same(await C.contactOf(w.db, ANN), { known: true, address: ADDRESS, confirmed: true, news: false }, 'no address was kept yet, the sign-in may read one: read and kept, no news');
  ok(w.session.calls === 1, 'the host asked once');
  await w.ask('terms', { body: { ...terms, policyDate: 'another day' } });
  ok(w.db.rowsOf('trackerapp_terms_acceptances').length === 1 && w.db.rowsOf('trackerapp_terms_acceptances')[0].policy_date === 'December 31, 2026' && w.session.calls === 1, 'again: the first stands, and the host isn\'t asked for an address already kept');
  same((await w.ask('terms', { body: { version: 2, policyDate: 'March 1, 2027', client: 'ios' } })).body, { success: true, accepted: 2 }, 'a later version');
  same((await w.ask('terms', { body: terms })).body, { success: true, accepted: 2 }, 'an older one after it: the newest is still the answer');
  // Whose it is comes from the session alone.
  await w.ask('terms', { body: { ...terms, did: BEN, email: 'someone@else.example', address: 'someone@else.example' } });
  ok(!w.db.rowsOf('trackerapp_terms_acceptances').some((r) => r.did === BEN) && !w.db.rowsOf('trackerapp_account_emails').some((r) => r.did === BEN || r.email !== ADDRESS), 'a DID or an address in the body is never used');
  const yes = world();
  await yes.ask('terms', { body: { ...terms, news: true } });
  same(await C.contactOf(yes.db, ANN), { known: true, address: ADDRESS, confirmed: true, news: true }, 'news asked for: kept beside the address');
  const no = world();
  await no.ask('terms', { body: { ...terms, news: false } });
  same((await C.contactOf(no.db, ANN)).news, false, 'not asked for: no');
  const old = world({ scope: 'atproto transition:generic' });
  ok((await old.ask('terms', { body: { ...terms, news: true } })).status === 200 && old.session.calls === 0, 'a sign-in from before the grant: accepted, the host never asked');
  same(await C.contactOf(old.db, ANN), { known: true, address: null, confirmed: null, news: true }, 'and the choice waits for the address');
  for (const scope of [null, 'throws']) {
    const w2 = world({ scope });
    ok((await w2.ask('terms', { body: terms })).status === 200 && w2.db.rowsOf('trackerapp_terms_acceptances').length === 1, `no sign-in at the host to ask (${scope}): accepted all the same`);
  }
  for (const how of ['throws', 'refuses', 'page']) {
    const w2 = world({ how });
    ok((await w2.ask('terms', { body: terms })).status === 200 && (await C.contactOf(w2.db, ANN)).address === null, `a host that ${how}: accepted, no address`);
  }
  const off = world({ emailEnabled: false });
  same((await off.ask('terms', { body: { ...terms, news: true } })).body, { success: true, accepted: 1 }, 'a deployment that keeps no addresses still keeps acceptances');
  ok(off.session.calls === 0 && off.db.rowsOf('trackerapp_account_emails').length === 0, 'and neither asks the host nor keeps a choice');
});

await group('GET and POST /account/email', async () => {
  const w = world();
  const got = await w.ask('email', { method: 'GET' });
  same([got.status, got.body], [200, { success: true, address: ADDRESS, confirmed: true, news: false, granted: true }], 'read from the host and shown');
  ok(got.headers['cache-control'] === 'no-store', 'never cached');
  w.session.fetchHandler = async () => ({ ok: true, json: async () => ({ email: 'moved@mail.example', emailConfirmed: false }) });
  same((await w.ask('email', { method: 'GET' })).body, { success: true, address: 'moved@mail.example', confirmed: false, news: false, granted: true }, 'changed at the host: the new one');
  same((await w.ask('email', { body: { news: true } })).body, { success: true, news: true }, 'news on');
  same((await w.ask('email', { method: 'GET' })).body.news, true, 'and read back');
  same((await w.ask('email', { body: { news: false } })).body, { success: true, news: false }, 'news off');
  same((await w.ask('email', { method: 'GET', token: 'ben-phone' })).body.news, false, 'someone else\'s choice is their own');
  const old = world({ scope: 'atproto transition:generic' });
  same((await old.ask('email', { method: 'GET' })).body, { success: true, address: null, confirmed: null, news: false, granted: false }, 'a sign-in from before the grant: none, and said why');
  ok(old.session.calls === 0, 'the host never asked');
  for (const scope of [null, 'throws']) same((await world({ scope }).ask('email', { method: 'GET' })).body.granted, null, `a grant that couldn't be read (${scope}): unknown, never "sign in again"`);
  const down = world({ how: 'throws' });
  same((await down.ask('email', { method: 'GET' })).body, { success: true, address: null, confirmed: null, news: false, granted: true }, 'a host that fails: none kept, still an answer');
  same(codeOf(await world({ db: database({ down: true }) }).ask('email', { method: 'GET' })), '503 STORE_FAILED', 'a store that fails');
  same(codeOf(await world({ db: database({ missing: true }) }).ask('email', { method: 'GET' })), '503 not_configured', 'no table');
  same(codeOf(await world({ db: database({ down: true }) }).ask('email', { body: { news: true } })), '503 STORE_FAILED', 'a choice that couldn\'t be kept');
});

await group('nothing private in a log, and the session answer never carries an address', () => {
  const all = logs.join('\n');
  ok(logs.length > 20, `(${logs.length} lines)`);
  for (const secret of [ADDRESS, 'moved@mail.example', 'mail.example', 'ann-phone', 'ben-phone', ANN, BEN]) ok(!all.includes(secret), `no log line holds ${secret}`);
  const session = readFileSync(join(BACKEND, 'api/oauth/session.js'), 'utf8').replace(/^\s*(\/\/|\*).*$/gm, '');
  ok(/email: kept\.known \? \{ held: !!kept\.address, news: kept\.news === true \} : null/.test(session), 'held and news only');
  ok([...session.matchAll(/kept\.address/g)].length === 1 && !/kept\.confirmed|address:/.test(session), 'the address itself is read nowhere else there');
  const callback = readFileSync(join(BACKEND, 'api/oauth/callback.js'), 'utf8');
  ok(/if \(config\.emailEnabled && granted\) \{\s*const kept = await refreshEmail\(/.test(callback), 'the callback reads it only where the deployment asks, and waits for it before the redirect');
  ok(callback.indexOf('await refreshEmail(') < callback.indexOf('frontendSessionStore.create('), 'before the session is handed over');
});

await group('vercel.json', () => {
  const v = JSON.parse(readFileSync(join(BACKEND, 'vercel.json'), 'utf8'));
  ok(v.rewrites.some((r) => r.source === '/account/terms' && r.destination === '/api/account/contact?what=terms'), 'the terms');
  ok(v.rewrites.some((r) => r.source === '/account/email' && r.destination === '/api/account/contact?what=email'), 'the email');
  const h = v.headers.find((x) => x.source === '/account/(.*)');
  ok(h && /GET, POST, OPTIONS/.test(JSON.stringify(h)), 'under the account headers');
});

say(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
