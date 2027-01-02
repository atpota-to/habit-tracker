#!/usr/bin/env node
/**
 * check-session — GET /oauth/session, which every launch of the app waits for
 * (api/oauth/session.js). No network and no Supabase: the real handler over
 * reads that answer when the check says so.
 *
 *   node scripts/check-session.mjs     (npm run check runs it too)
 *   → exits 0 when every check passes
 *
 * What it holds to: nothing is read for a session that isn't good; what needs
 * only the account's DID starts together; the answer is the same whichever
 * comes back last; and one that fails, before anyone waits for it, leaves its
 * own part unknown and the server running. And that a browser keeps the
 * answer to the question it asks before each call (vercel.json).
 */

import Module, { createRequire } from 'node:module';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { isDeepStrictEqual } from 'node:util';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');

const say = console.log.bind(console);
const shout = console.error.bind(console);
for (const level of ['log', 'info', 'warn', 'error', 'debug']) console[level] = () => {};

let failures = 0;
let checks = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; shout(`  ✗ ${what}`); } };
const same = (got, want, what) => ok(isDeepStrictEqual(got, want), `${what}: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`);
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

const unhandled = [];
process.on('unhandledRejection', (e) => unhandled.push(e?.message || e));

const ANN = 'did:plc:annannannannannannannann';
const SIGNED_IN = { userDid: ANN, canDelete: true };
const ANSWERS = {
  validate: SIGNED_IN,
  restore: {},
  signIn: { scope: 'atproto', issuer: 'https://entry.example', pds: 'https://pds.example' },
  profile: { did: ANN, handle: 'ann.example', displayName: 'Ann' },
  terms: { known: true, version: 2 },
  email: { known: true, held: true },
  seen: undefined, // an open counted (lib/usage.js): the answer carries nothing of it
};
const TOGETHER = ['email', 'profile', 'restore', 'seen', 'terms'];

/** The handler asked once: `reads` in the order they started, and `answer(name, value | Error)` for each. */
function asked({ email = true, db = true, token = 'Bearer t' } = {}) {
  const reads = [];
  const open = {};
  const read = (name) => () => new Promise((resolve, reject) => {
    reads.push(name);
    open[name] = (value) => (value instanceof Error ? reject(value) : resolve(value));
  });
  const stubs = {
    './config': { ...require('../lib/config.js'), emailEnabled: email },
    './supabase': { getSupabaseClient: () => (db ? {} : null), isSupabaseAvailable: () => db },
    './oauth-storage': { frontendSessionStore: { validateWithDetails: read('validate') } },
    './oauth-client': { restoreSession: read('restore'), signInOf: read('signIn') },
    './account-terms': { acceptedVersion: read('terms') },
    './account-email': { emailHeld: read('email') },
    './usage': { noteSeen: read('seen') },
  };
  const file = join(BACKEND, 'api/oauth/session.js');
  delete require.cache[file];
  const load = Module._load;
  Module._load = function (request, ...rest) {
    const name = `./${request.split('/').pop()}`;
    return Object.hasOwn(stubs, name) ? stubs[name] : load.call(this, request, ...rest);
  };
  let handler;
  try {
    handler = require(file);
  } finally {
    Module._load = load;
  }
  const profile = read('profile');
  globalThis.fetch = async () => Response.json(await profile());
  const res = { statusCode: 200, headersSent: 0, setHeader: () => res, status: (c) => { res.statusCode = c; return res; }, json: (b) => { res.headersSent++; res.body = JSON.parse(JSON.stringify(b)); return res; }, end: () => res };
  const done = handler({ method: 'GET', headers: { authorization: token }, query: {} }, res);
  return { reads, res, done, answer: async (name, value = ANSWERS[name]) => { open[name](value); await wait(1); } };
}

await group('a session that isn\'t good: answered, and nothing else is read', async () => {
  for (const [what, validation, status, code] of [
    ['none such', { userDid: null }, 401, 'FRONTEND_SESSION_INVALID'],
    ['its account\'s data deleted', { userDid: null, dataDeleted: true }, 401, 'DATA_DELETED'],
    ['one that couldn\'t be looked up', { userDid: null, error: 'x' }, 503, 'VALIDATION_TRANSIENT_ERROR'],
  ]) {
    const a = asked();
    await wait(1);
    same(a.reads, ['validate'], `${what}: looked up first, alone`);
    await a.answer('validate', validation);
    await a.done;
    ok(a.res.statusCode === status && a.res.body.code === code && a.res.body.authenticated === false, `${what}: ${a.res.statusCode} ${a.res.body?.code}`);
    same(a.reads, ['validate'], `${what}: and no more`);
  }
  const a = asked({ token: '' });
  await a.done;
  ok(a.res.statusCode === 401 && a.reads.length === 0, 'no token: nothing at all');
});

let whole;
await group('a good one: what needs only the DID starts together, and any order gives one answer', async () => {
  for (const order of [TOGETHER, [...TOGETHER].reverse(), ['restore', 'email', 'terms', 'seen', 'profile'], ['profile', 'restore', 'terms', 'email', 'seen']]) {
    const a = asked();
    await a.answer('validate');
    same([...a.reads].sort(), [...TOGETHER, 'validate'], 'all five, before any has answered');
    for (const name of order) {
      ok(!a.res.headersSent, 'not answered yet');
      await a.answer(name);
      if (name === 'restore') {
        ok(a.reads.at(-1) === 'signIn', 'what the sign-in says follows it');
        await a.answer('signIn');
      }
    }
    await a.done;
    whole ??= a.res.body;
    same([a.res.statusCode, a.res.body], [200, whole], order.join(', '));
  }
  same([whole.user, whole.terms, whole.email, whole.issuer, whole.pds, whole.grants.scope, whole.oauthSessionMissing], [ANSWERS.profile, { accepted: 2 }, { held: true }, 'https://entry.example', 'https://pds.example', 'atproto', false], 'all of it is there');
});

await group('one that fails while the sign-in is still being restored: its part is unknown, the rest as before', async () => {
  const unknown = { profile: { user: { did: ANN } }, terms: { terms: null }, email: { email: null }, seen: {} };
  for (const failing of [['profile'], ['terms'], ['email'], ['seen'], ['profile', 'terms', 'email', 'seen']]) {
    const a = asked();
    await a.answer('validate');
    for (const name of failing) await a.answer(name, new Error(`${name} failed`));
    await wait(5);
    ok(!a.res.headersSent, `${failing}: still waiting for the sign-in`);
    for (const name of TOGETHER) if (!failing.includes(name)) await a.answer(name);
    await a.answer('signIn');
    await a.done;
    const capabilities = { ...whole.capabilities, terms: !failing.includes('terms'), email: !failing.includes('email') };
    same([a.res.statusCode, a.res.body], [200, { ...whole, ...Object.assign({}, ...failing.map((f) => unknown[f])), capabilities }], `${failing}`);
  }
  await wait(5);
  same(unhandled, [], 'and none of them was left for the server to fall over');
});

await group('no sign-in to restore: three tries, and the rest of the answer', async () => {
  const later = globalThis.setTimeout;
  globalThis.setTimeout = (fn, ms, ...rest) => later(fn, ms >= 800 && ms <= 1600 ? 1 : ms, ...rest);
  try {
    const a = asked();
    await a.answer('validate');
    for (const name of ['profile', 'terms', 'email', 'seen']) await a.answer(name);
    for (const gone of [null, new Error('x'), null]) { await a.answer('restore', gone); await wait(10); }
    await a.done;
    ok(a.reads.filter((r) => r === 'restore').length === 3 && !a.reads.includes('signIn'), `tried three times (${a.reads})`);
    same(a.res.body, { ...whole, oauthSessionMissing: true, grants: null, issuer: null, pds: null }, 'signed in, its sign-in missing');
  } finally {
    globalThis.setTimeout = later;
  }
});

await group('what this server doesn\'t keep isn\'t asked for', async () => {
  for (const [what, options, without] of [['addresses off', { email: false }, ['email']], ['no database', { db: false }, ['email', 'seen', 'terms']]]) {
    const a = asked(options);
    await a.answer('validate');
    const left = TOGETHER.filter((name) => !without.includes(name));
    same([...a.reads].sort(), [...left, 'validate'], what);
    for (const name of left) await a.answer(name);
    await a.answer('signIn');
    await a.done;
    ok(a.res.statusCode === 200 && a.res.body.email === null && (a.res.body.terms === null) === without.includes('terms'), `${what}: unknown (${JSON.stringify(a.res.body)})`);
  }
});

await group('vercel.json: a browser keeps the answer to its preflight for two hours, on every route', () => {
  const { headers } = JSON.parse(readFileSync(join(BACKEND, 'vercel.json'), 'utf8'));
  const cors = headers.filter((h) => h.headers.some((x) => x.key === 'Access-Control-Allow-Headers'));
  ok(cors.length >= 7, `(${cors.length} blocks)`);
  for (const { source, headers: sent } of cors) same(sent.filter((x) => x.key === 'Access-Control-Max-Age').map((x) => x.value), ['7200'], source);
  // A header a handler sets itself takes the place of the file's.
  const files = readdirSync(join(BACKEND, 'api'), { recursive: true }).filter((f) => f.endsWith('.js'));
  for (const f of files) ok(!/Access-Control-Max-Age/i.test(readFileSync(join(BACKEND, 'api', f), 'utf8')), `api/${f} leaves it to vercel.json`);
});

say(`\n${checks - failures} of ${checks} checks passed`);
process.exit(failures ? 1 : 0);
