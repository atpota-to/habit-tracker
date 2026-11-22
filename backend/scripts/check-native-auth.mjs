#!/usr/bin/env node
/**
 * check-native-auth: the native sign-in redirect's test bench (the iOS build
 * plan's item S0.5; docs/ios/port/03-services.md §2.5 and §5.15).
 *
 * A native app may name its own custom-scheme callback as the place a sign-in
 * comes back to (NATIVE_REDIRECT_URIS). This asserts lib/config.js's allowlist
 * against hostile spellings, then drives the real api/oauth/login.js and
 * api/oauth/callback.js handlers, lib/oauth-client.js, lib/oauth-storage.js
 * and the installed @atproto/oauth-client-node through whole sign-ins: started
 * from the app and from the web, finished, refused, failed half way, expired
 * and repeated. Every web answer is pinned beside the native one, since the
 * web's trip must not change.
 *
 * Nothing leaves the process. Supabase is a set of in-memory tables, and the
 * two places the OAuth library reaches the network are stubbed (resolving a
 * handle to its host, and exchanging the code there). Its state handling, its
 * errors and the app state they carry are the library's own, which is what
 * the native error redirect rests on.
 *
 * The scheme is the iOS app's: to.atpota.tracker:// (docs/ios/port/00-conventions.md
 * C-15). Redirects answer 307, the status of Vercel's res.redirect(url).
 *
 *   node scripts/check-native-auth.mjs   (or: npm run check:native-auth)  → exits 0 when all pass
 *   CHECK_VERBOSE=1 keeps the backend's own log lines. Needs the backend's
 *   packages (npm install here): the OAuth library is the real one.
 */

import { createRequire } from 'node:module';
import { generateKeyPairSync } from 'node:crypto';
import { validateHeaderValue } from 'node:http';
import { parse as parseQuery } from 'node:querystring';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);

const FRONTEND = 'https://app.example';
const NATIVE = 'to.atpota.tracker://oauth/callback';
const BFF = 'https://bff.example';
const ISSUER = 'https://pds.example';
const DID = 'did:plc:alice';
const UA = 'check-native-auth/1 (iPhone)';
const EXPIRED = 'This sign-in link has expired or was already used. Please sign in again.';
const EXPIRED_AT_ROOT = `${FRONTEND}/?error=This+sign-in+link+has+expired+or+was+already+used.+Please+sign+in+again.`;
const BAD_REDIRECT = { success: false, error: 'Invalid redirect_uri. Must be an allowed frontend URL.' };

/* ==========================================================================
   The bench: env, quiet logs, in-memory Supabase, fake requests
   ========================================================================== */

// lib/config.js is a singleton read at require time, so the env comes first.
// The signing key is made here and thrown away with the process.
for (const k of ['ENABLE_SPACES', 'OAUTH_PRIVATE_KEY_2', 'OAUTH_PRIVATE_KEY_3', 'VERCEL_URL', 'OAUTH_CALLBACK_REPLAY_TTL_MS']) {
  delete process.env[k];
}
Object.assign(process.env, {
  NODE_ENV: 'development',
  FRONTEND_URL: FRONTEND,
  NATIVE_REDIRECT_URIS: NATIVE,
  BASE_URL: BFF,
  OAUTH_CLIENT_ID: `${BFF}/oauth-client-metadata.json`,
  OAUTH_REDIRECT_URI: `${BFF}/oauth/callback`,
  // A duplicate callback waits this long for its original (default 8 s). One
  // look is enough here: nothing in this file runs two requests at once.
  OAUTH_CALLBACK_REPLAY_WAIT_MS: '1',
  OAUTH_PRIVATE_KEY_1: JSON.stringify({
    ...generateKeyPairSync('ec', { namedCurve: 'P-256' }).privateKey.export({ format: 'jwk' }),
    kid: 'check-1',
    alg: 'ES256',
  }),
});

// The backend logs every step. Keep the lines (one check reads them) and print
// only this file's own.
const say = console.log.bind(console);
const complain = console.error.bind(console);
const logged = [];
for (const level of ['log', 'info', 'warn', 'error']) {
  const real = console[level].bind(console);
  console[level] = (...args) => {
    logged.push(args.map((a) => (a instanceof Error ? a.stack : typeof a === 'string' ? a : JSON.stringify(a))).join(' '));
    if (process.env.CHECK_VERBOSE) real(...args);
  };
}

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    complain(`  ✗ ${what}`);
  }
}
function is(got, want, what) {
  ok(got === want, `${what}: got ${JSON.stringify(got)}, wanted ${JSON.stringify(want)}`);
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
async function group(name, fn) {
  say(name);
  try {
    await fn();
  } catch (e) {
    checks++;
    failures++;
    complain(`  ✗ threw: ${e?.stack || e}`);
  }
}
async function withEnv(vars, fn) {
  const saved = {};
  for (const [k, v] of Object.entries(vars)) {
    saved[k] = process.env[k];
    if (v === undefined) delete process.env[k];
    else process.env[k] = v;
  }
  try {
    return await fn();
  } finally {
    for (const [k, v] of Object.entries(saved)) {
      if (v === undefined) delete process.env[k];
      else process.env[k] = v;
    }
  }
}

// Supabase, as much of it as lib/oauth-storage.js asks for: rows held as JSON
// (as Postgres would), `single()` answering PGRST116 without exactly one row.
function fakeSupabase() {
  const tables = new Map();
  const rows = (table) => {
    if (!tables.has(table)) tables.set(table, []);
    return tables.get(table);
  };
  const copy = (v) => JSON.parse(JSON.stringify(v));
  const down = new Set(); // "table:op" pairs answering an error, for one check
  function from(table) {
    const q = { op: 'select', filters: [], row: null, conflict: null, single: false };
    const run = () => {
      if (down.has(`${table}:${q.op}`)) return { data: null, error: { code: 'XX000', message: 'the database is away' } };
      const all = rows(table);
      const hit = (r) => q.filters.every((f) => f(r));
      if (q.op === 'insert') {
        all.push(copy(q.row));
        return { data: null, error: null };
      }
      if (q.op === 'upsert') {
        const at = all.findIndex((r) => r[q.conflict] === q.row[q.conflict]);
        if (at >= 0) all[at] = copy(q.row);
        else all.push(copy(q.row));
        return { data: null, error: null };
      }
      if (q.op === 'delete') {
        tables.set(table, all.filter((r) => !hit(r)));
        return { data: null, error: null };
      }
      const found = all.filter(hit).map(copy);
      if (!q.single) return { data: found, error: null };
      return found.length === 1
        ? { data: found[0], error: null }
        : { data: null, error: { code: 'PGRST116', message: 'no single row' } };
    };
    const api = {
      select: () => api,
      insert: (row) => ((q.op = 'insert'), (q.row = row), api),
      upsert: (row, opts) => ((q.op = 'upsert'), (q.row = row), (q.conflict = opts?.onConflict), api),
      delete: () => ((q.op = 'delete'), api),
      eq: (col, value) => (q.filters.push((r) => r[col] === value), api),
      lt: (col, value) => (q.filters.push((r) => r[col] < value), api),
      single: () => ((q.single = true), api),
      then: (resolve, reject) => Promise.resolve().then(run).then(resolve, reject),
    };
    return api;
  }
  return { rows, down, client: { from, rpc: async () => ({ data: true, error: null }) } };
}

const db = fakeSupabase();
const supabasePath = require.resolve('../lib/supabase.js');
require.cache[supabasePath] = {
  id: supabasePath,
  filename: supabasePath,
  loaded: true,
  exports: { getSupabaseClient: () => db.client, isSupabaseAvailable: () => true },
};

try {
  require.resolve('@atproto/oauth-client-node');
} catch {
  complain('check-native-auth: @atproto/oauth-client-node is not installed. Run npm install in backend/ first.');
  process.exit(1);
}
const config = require('../lib/config.js');
const storage = require('../lib/oauth-storage.js');
const oauthClient = require('../lib/oauth-client.js');
const login = require('../api/oauth/login.js');
const callback = require('../api/oauth/callback.js');
const { OAuthCallbackError } = require('@atproto/oauth-client-node');
const { readCallbackQuery } = await import('../../oauth-client-backend.js');

const STATE = 'trackerapp_oauth_state';
const SESSIONS = 'trackerapp_frontend_sessions';
const stateRow = (key) => db.rows(STATE).find((r) => r.key === key);

// A request and a response as Vercel's Node helpers shape them: `query` parsed
// from the URL (a repeated key is an array), `res.redirect(url)` answering 307
// with the address in Location, where Node refuses a character a header can't
// hold.
function request(url, { headers = {}, method = 'GET' } = {}) {
  return {
    method,
    url,
    headers: { 'user-agent': UA, ...headers },
    query: parseQuery(url.split('?')[1] || ''),
  };
}
function response() {
  const res = { statusCode: 200, headers: {}, body: undefined, ended: false };
  res.setHeader = (name, value) => ((res.headers[name.toLowerCase()] = value), res);
  res.status = (code) => ((res.statusCode = code), res);
  res.json = (body) => ((res.body = body), (res.ended = true), res);
  res.end = () => ((res.ended = true), res);
  res.redirect = (statusOrUrl, url) => {
    if (typeof statusOrUrl === 'string') {
      url = statusOrUrl;
      statusOrUrl = 307;
    }
    validateHeaderValue('Location', url);
    res.statusCode = statusOrUrl;
    res.headers.location = url;
    res.ended = true;
    return res;
  };
  return res;
}
async function call(handler, url, opts) {
  const res = response();
  await handler(request(url, opts), res);
  return res;
}
const q = (params) => new URLSearchParams(params).toString();
const JSON_ACCEPT = { headers: { accept: 'application/json' } };

/* ==========================================================================
   The OAuth library, with its two network calls stubbed
   ========================================================================== */

const client = await oauthClient.ensureInitialized();

const HOST_METADATA = {
  issuer: ISSUER,
  authorization_endpoint: `${ISSUER}/oauth/authorize`,
  token_endpoint: `${ISSUER}/oauth/token`,
  token_endpoint_auth_methods_supported: ['none', 'private_key_jwt'],
  token_endpoint_auth_signing_alg_values_supported: ['ES256'],
  dpop_signing_alg_values_supported: ['ES256'],
  authorization_response_iss_parameter_supported: true,
};

// (1) Resolving the handle to its DID, host and that host's OAuth metadata.
//     With no PAR endpoint in the metadata the library writes the request into
//     the authorize URL itself, so the state key it made can be read there.
// (2) Building the host's client and exchanging the code with it. `net.exchange`
//     is that exchange: it answers the DID, or throws.
const net = { exchange: () => DID, exchanged: [] };
ok(typeof client.oauthResolver?.resolve === 'function' && typeof client.serverFactory?.fromIssuer === 'function',
  'the installed OAuth client still has the two network seams this file stubs (oauthResolver.resolve, serverFactory.fromIssuer)');
client.oauthResolver.resolve = async (input) => ({
  identityInfo: { did: DID, handle: String(input) },
  metadata: HOST_METADATA,
});
client.serverFactory.fromIssuer = async (issuer, authMethod, dpopKey) => ({
  issuer,
  authMethod,
  dpopKey,
  serverMetadata: HOST_METADATA,
  clientMetadata: client.clientMetadata,
  runtime: client.runtime,
  dpopNonces: { get: async () => undefined, set: async () => {}, del: async () => {} },
  revoke: async () => {},
  exchangeCode: async (code, _verifier, redirectUri) => {
    net.exchanged.push({ code, redirectUri });
    const sub = await net.exchange(code);
    return {
      sub,
      iss: issuer,
      aud: ISSUER,
      scope: 'atproto transition:generic',
      token_type: 'DPoP',
      access_token: `access-${code}`,
      refresh_token: `refresh-${code}`,
      expires_at: new Date(Date.now() + 3600e3).toISOString(),
    };
  },
});

// Whether the callback looked for a finished twin of the request (the look
// that, on the real backend, holds an answer for up to 8 s).
const recalls = [];
const realRecall = storage.callbackReplayStore.recall.bind(storage.callbackReplayStore);
storage.callbackReplayStore.recall = (key, opts) => {
  recalls.push(key);
  return realRecall(key, opts);
};

/** A sign-in started through the real login endpoint; `key` is the state the host sends back. */
async function start(redirect, param = 'redirect_uri') {
  const params = { handle: 'alice.test' };
  if (redirect !== undefined) params[param] = redirect;
  const res = await call(login, `/oauth/login?${q(params)}`, JSON_ACCEPT);
  const key = res.statusCode === 200 ? new URL(res.body.authUrl).searchParams.get('state') : null;
  return { res, key };
}

/**
 * A state row as the library writes one, holding an app state login.js would
 * never have written (it refuses the redirect first). For the checks that the
 * callback trusts nothing it finds there.
 */
async function plant(appState) {
  const key = await client.runtime.generateNonce();
  await client.stateStore.set(key, {
    iss: ISSUER,
    dpopKey: await client.runtime.generateKey(['ES256']),
    authMethod: { method: 'private_key_jwt', kid: 'check-1' },
    verifier: 'verifier',
    appState,
  });
  return key;
}
const stateOf = (redirect) => JSON.stringify({ redirect_uri: redirect, timestamp: Date.now() });

const finish = (key, extra = {}, opts) => call(callback, `/oauth/callback?${q({ code: 'code-1', state: key, iss: ISSUER, ...extra })}`, opts);
const refuse = (params, opts) => call(callback, `/oauth/callback?${q(params)}`, opts);
const DENIED = (key) => ({ error: 'access_denied', error_description: 'Denied', state: key });

/** The Location of a redirect, or a note of what came instead. */
function location(res) {
  return res.statusCode === 307 && res.ended ? res.headers.location : `(status ${res.statusCode}, no redirect)`;
}
const SIGNED_IN = /^(.*)[?&]session=([0-9a-f]{64})&did=did%3Aplc%3Aalice$/;
/** `{ base, token }` of a signed-in redirect: the address before `session`, and the token. */
function signedIn(res) {
  const m = SIGNED_IN.exec(location(res));
  return m ? { base: m[1], token: m[2] } : { base: location(res), token: null };
}

/* ==========================================================================
   1. The allowlist (03 §5.15, rows 1 and 2)
   ========================================================================== */

// Every spelling here must be refused as a native redirect with
// NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback. The strings are also
// sent to the login endpoint further down, which must answer 400 to each.
const LONG = `${NATIVE}/${'a'.repeat(10000)}`;
const HOSTILE = [
  // 03 §5.15's own rows
  ['a query', `${NATIVE}?x=1`],
  ['the web nonce as a query (no nonce can ride it)', `${NATIVE}?signin=n1`],
  ['a fragment', `${NATIVE}#f`],
  ['another host', 'to.atpota.tracker://evil/callback'],
  ['another path', 'to.atpota.tracker://oauth/other'],
  ['another scheme', 'other://oauth/callback'],
  // other custom schemes
  ['the scheme the specs used before C-15', 'tracker://oauth/callback'],
  ['a scheme one letter longer', 'to.atpota.trackerx://oauth/callback'],
  ['a scheme with a prefix', 'xto.atpota.tracker://oauth/callback'],
  ['a scheme that is a suffix of ours', 'atpota.tracker://oauth/callback'],
  ['dashes for dots', 'to-atpota-tracker://oauth/callback'],
  ['our scheme as a host under another', 'evil://to.atpota.tracker/oauth/callback'],
  ['a scheme that nests ours', 'evil+to.atpota.tracker://oauth/callback'],
  // the scheme in another case (the parser reads it as ours; the string is not exact)
  ['the scheme in capitals', 'TO.ATPOTA.TRACKER://oauth/callback'],
  ['the scheme in mixed case', 'To.Atpota.Tracker://oauth/callback'],
  // host variants
  ['the host in capitals', 'to.atpota.tracker://OAUTH/callback'],
  ['a trailing dot on the host', 'to.atpota.tracker://oauth./callback'],
  ['a longer host', 'to.atpota.tracker://oauth.evil.example/callback'],
  ['a host that ends in ours', 'to.atpota.tracker://eviloauth/callback'],
  ['a port', 'to.atpota.tracker://oauth:443/callback'],
  ['port zero', 'to.atpota.tracker://oauth:0/callback'],
  ['an empty port', 'to.atpota.tracker://oauth:/callback'],
  ['a lookalike host (Cyrillic о)', 'to.atpota.tracker://оauth/callback'],
  ['a percent-encoded host', 'to.atpota.tracker://%6Fauth/callback'],
  ['no host, the rest as the path', 'to.atpota.tracker:///oauth/callback'],
  ['one slash', 'to.atpota.tracker:/oauth/callback'],
  ['no slashes', 'to.atpota.tracker:oauth/callback'],
  ['the scheme alone', 'to.atpota.tracker:'],
  ['the scheme and slashes alone', 'to.atpota.tracker://'],
  ['the host alone', 'to.atpota.tracker://oauth'],
  // path variants
  ['the path in capitals', 'to.atpota.tracker://oauth/Callback'],
  ['a trailing slash', `${NATIVE}/`],
  ['a doubled slash', 'to.atpota.tracker://oauth//callback'],
  ['a longer path', `${NATIVE}/x`],
  ['a path parameter', `${NATIVE};x=1`],
  ['dot segments that resolve to the path', 'to.atpota.tracker://oauth/callback/../callback'],
  ['a dot segment', 'to.atpota.tracker://oauth/./callback'],
  ['dot segments past the root', 'to.atpota.tracker://oauth/../../oauth/callback'],
  ['a backslash', 'to.atpota.tracker://oauth\\callback'],
  ['a trailing backslash', `${NATIVE}\\`],
  // percent-encoded tricks
  ['a percent-encoded letter', 'to.atpota.tracker://oauth/%63allback'],
  ['a percent-encoded slash', 'to.atpota.tracker://oauth%2Fcallback'],
  ['a percent-encoded ? and query', `${NATIVE}%3Fx=1`],
  ['a percent-encoded #', `${NATIVE}%23f`],
  ['a percent-encoded NUL', `${NATIVE}%00`],
  ['encoded dot segments', 'to.atpota.tracker://oauth/callback/%2e%2e/callback'],
  ['a doubly encoded slash', 'to.atpota.tracker://oauth%252Fcallback'],
  // userinfo
  ['a username', 'to.atpota.tracker://user@oauth/callback'],
  ['a username and password', 'to.atpota.tracker://user:pw@oauth/callback'],
  ['our host as the username', 'to.atpota.tracker://oauth@evil/callback'],
  ['an empty username', 'to.atpota.tracker://@oauth/callback'],
  ['an empty username and password', 'to.atpota.tracker://:@oauth/callback'],
  // a query or a fragment
  ['a bare ?', `${NATIVE}?`],
  ['a bare #', `${NATIVE}#`],
  ['a bare ?#', `${NATIVE}?#`],
  ['a session of its own', `${NATIVE}?session=${'0'.repeat(64)}&did=did:plc:evil`],
  ['an error of its own', `${NATIVE}?error=x`],
  ['a session in the fragment', `${NATIVE}#session=x&did=y`],
  // whitespace and control characters (the URL parser drops them silently)
  ['a leading space', ` ${NATIVE}`],
  ['a trailing space', `${NATIVE} `],
  ['a trailing newline', `${NATIVE}\n`],
  ['a tab inside', 'to.atpota.tracker://oauth/call\tback'],
  ['a newline inside the host', 'to.atpota.tracker://oa\nuth/callback'],
  ['a trailing NUL', `${NATIVE}\u0000`],
  ['a header after a line break', `${NATIVE}\r\nSet-Cookie: x=1`],
  ['a zero-width space', `${NATIVE}​`],
  // schemes a browser runs or reads
  ['javascript:', 'javascript:alert(1)'],
  ['javascript: dressed as ours', 'javascript://oauth/callback'],
  ['data:', 'data:text/html,<script>alert(1)</script>'],
  ['data: dressed as ours', 'data://oauth/callback'],
  ['vbscript:', 'vbscript:msgbox(1)'],
  ['file:', 'file:///etc/passwd'],
  ['blob:', `blob:${NATIVE}`],
  // blob: takes the origin of the address inside it, so these three have the
  // frontend's origin and are still not the frontend
  ['blob: over a frontend address', `blob:${FRONTEND}/x`],
  ['blob: over the frontend origin', `blob:${FRONTEND}`],
  ['BLOB: over a frontend address', `BLOB:${FRONTEND}/x`],
  ['about:', 'about:blank'],
  ['an Android intent naming our scheme', 'intent://oauth/callback#Intent;scheme=to.atpota.tracker;end'],
  // web addresses are never native
  ['http with our host and path', 'http://oauth/callback'],
  ['https with our host and path', 'https://oauth/callback'],
  ['a web address with ours in its query', `https://evil.example/?next=${NATIVE}`],
  ['a web address with ours as its userinfo', 'https://to.atpota.tracker:%2F%2Foauth%2Fcallback@evil.example/'],
  // not URLs
  ['a scheme-relative address', '//oauth/callback'],
  ['a path', '/oauth/callback'],
  ['a bare word', 'oauth/callback'],
  ['a very long path (10 000 characters)', LONG],
  ['513 characters of anything', 'x'.repeat(513)],
  ['two addresses joined by a comma', `${NATIVE},${NATIVE}`],
];
const NOT_STRINGS = [
  ['undefined', undefined],
  ['null', null],
  ['an empty string', ''],
  ['a number', 0],
  ['true', true],
  ['an object', {}],
  ['an empty list', []],
  ['the address in a list (a repeated query key)', [NATIVE]],
  ['a String object', new String(NATIVE)], // eslint-disable-line no-new-wrappers
  ['an object that prints as the address', { toString: () => NATIVE }],
  ['a URL object', new URL(NATIVE)],
];

await group('the allowlist: only the exact native redirect (03 §5.15)', () => {
  ok(same(config.allowedNativeRedirects, [NATIVE]), 'NATIVE_REDIRECT_URIS reads as one address');
  ok(config.isAllowedNativeRedirect(NATIVE) === true, `${NATIVE} is allowed`);
  ok(config.isAllowedRedirect(NATIVE) === true, 'and passes isAllowedRedirect');
  ok(config.isAllowedNativeRedirect(`${FRONTEND}/`) === false, 'the frontend is not a native redirect');
  for (const [label, value] of HOSTILE) {
    ok(config.isAllowedNativeRedirect(value) === false, `refused as native: ${label}`);
    ok(config.isAllowedRedirect(value) === false, `refused as any redirect: ${label}`);
  }
  for (const [label, value] of NOT_STRINGS) {
    let answer;
    try {
      answer = config.isAllowedNativeRedirect(value);
    } catch (e) {
      answer = `threw ${e.message}`;
    }
    ok(answer === false, `not a string, refused without a throw: ${label} (${answer})`);
    ok(config.isAllowedRedirect(value) === false, `and by isAllowedRedirect: ${label}`);
  }
});

await group('the frontend check never matches by an opaque origin (03 §5.15)', async () => {
  ok(config.isAllowedFrontend(NATIVE) === false, 'the native redirect is not a frontend');
  ok(config.isAllowedFrontend('tracker://oauth/callback') === false, 'nor is any custom scheme');
  // FRONTEND_URL set to a custom scheme: before the guard, every custom scheme
  // matched it ("null" === "null").
  await withEnv({ FRONTEND_URL: 'to.atpota.tracker://x', NATIVE_REDIRECT_URIS: undefined }, () => {
    const odd = new config.constructor();
    is(odd.frontendUrl, 'to.atpota.tracker://x', 'a second config reads a custom-scheme FRONTEND_URL');
    ok(odd.isAllowedFrontend(NATIVE) === false, 'FRONTEND_URL on a custom scheme: the native redirect still does not match');
    ok(odd.isAllowedFrontend('evil://anything') === false, 'nor does another custom scheme');
    ok(odd.isAllowedFrontend('to.atpota.tracker://x') === false, 'nor FRONTEND_URL itself (an opaque origin matches nothing)');
    ok(odd.isAllowedFrontend('file:///etc/passwd') === false && odd.isAllowedFrontend('data:text/plain,x') === false, 'nor file: or data:');
    ok(odd.isAllowedRedirect(NATIVE) === false, 'and with no NATIVE_REDIRECT_URIS it is no redirect at all');
  });

  // The web's side, as before.
  ok(config.isAllowedRedirect(`${FRONTEND}/s?x`) === true, 'a frontend address with a query');
  ok(config.isAllowedRedirect(`${FRONTEND}/profile/x?tab=1&signin=0123`) === true, "the web's nonce on its redirect");
  ok(config.isAllowedFrontend(FRONTEND) && config.isAllowedFrontend(`${FRONTEND}/`) && config.isAllowedFrontend(`${FRONTEND}/a/b?c=d#e`), 'any address on the frontend origin');
  ok(config.isAllowedFrontend('HTTPS://APP.EXAMPLE/x') === true, 'the origin compares as the parser writes it (a web address, as before)');
  for (const [label, value] of [
    ['another origin', 'https://evil.example/'],
    ['http for https', 'http://app.example/'],
    ['another port', 'https://app.example:8443/'],
    ['a longer host', 'https://app.example.evil.example/'],
    ['the frontend as userinfo', 'https://app.example@evil.example/'],
    ['a backslash before the @', 'https://evil.example\\@app.example/'],
    ['the frontend in a query', `https://evil.example/?${FRONTEND}/`],
    ['a scheme-relative address', '//app.example/'],
    ['a path', '/profile/x'],
    ['javascript:', 'javascript:alert(1)'],
    ['data:', 'data:text/html,x'],
    // Only an http(s) address is a web page. blob: is the one other scheme
    // whose origin is the frontend's own (the address inside it).
    ['blob: over a frontend address', `blob:${FRONTEND}/x`],
    ['blob: over the frontend origin', `blob:${FRONTEND}`],
    ['BLOB: in capitals', `BLOB:${FRONTEND}/x`],
    ['blob: over another origin', 'blob:https://evil.example/x'],
    ['ws: on the frontend host', 'ws://app.example/'],
    ['wss: on the frontend host', 'wss://app.example/'],
    ['ftp: on the frontend host', 'ftp://app.example/'],
    ['view-source: over the frontend', `view-source:${FRONTEND}/`],
    ['filesystem: over the frontend', `filesystem:${FRONTEND}/temporary/x`],
    ['nothing', ''],
    ['null', null],
    ['undefined', undefined],
  ]) {
    ok(config.isAllowedFrontend(value) === false, `not the frontend: ${label}`);
    ok(config.isAllowedRedirect(value) === false, `not any redirect: ${label}`);
  }
  is(new URL(`blob:${FRONTEND}/x`).origin, FRONTEND, 'the parser still gives blob: the origin inside it (why the scheme is checked too)');

  // An http frontend (FRONTEND_URL's default in development) is still a web page.
  await withEnv({ FRONTEND_URL: 'http://localhost:5173' }, () => {
    const dev = new config.constructor();
    ok(dev.isAllowedFrontend('http://localhost:5173') && dev.isAllowedFrontend('http://localhost:5173/profile/x?signin=n1'), 'FRONTEND_URL on http: its own addresses are the frontend');
    ok(dev.isAllowedFrontend('blob:http://localhost:5173/x') === false && dev.isAllowedRedirect('blob:http://localhost:5173/x') === false, 'and blob: over it is not');
    ok(dev.isAllowedFrontend('https://localhost:5173/') === false, 'nor https for http');
  });
});

await group('NATIVE_REDIRECT_URIS as it may be typed', async () => {
  const under = (value, fn) => withEnv({ NATIVE_REDIRECT_URIS: value }, fn);

  for (const [label, value] of [
    ['unset', undefined],
    ['empty', ''],
    ['spaces', '   '],
    ['a comma', ','],
    ['commas and spaces', ' , ,, '],
  ]) {
    await under(value, () => {
      ok(same(config.allowedNativeRedirects, []), `${label}: no native redirect is listed`);
      ok(config.isAllowedNativeRedirect(NATIVE) === false && config.isAllowedRedirect(NATIVE) === false, `${label}: the native redirect is refused`);
    });
  }

  await under(` other.app://cb/done ,  ${NATIVE} ,`, () => {
    ok(same(config.allowedNativeRedirects, ['other.app://cb/done', NATIVE]), 'two addresses, trimmed, the empty one dropped');
    ok(config.isAllowedNativeRedirect(NATIVE) && config.isAllowedNativeRedirect('other.app://cb/done'), 'both are allowed');
    ok(!config.isAllowedNativeRedirect('other.app://oauth/callback') && !config.isAllowedNativeRedirect('to.atpota.tracker://cb/done'), 'but not one\'s scheme with the other\'s path');
  });

  await under(`not a url, ://x, to.atpota.tracker, %%%, ${NATIVE}`, () => {
    let answer;
    try {
      answer = [config.isAllowedNativeRedirect(NATIVE), config.isAllowedNativeRedirect('not a url'), config.isAllowedNativeRedirect('to.atpota.tracker')];
    } catch (e) {
      answer = `threw ${e.message}`;
    }
    ok(same(answer, [true, false, false]), `malformed entries are passed over without a throw, the good one still works (${JSON.stringify(answer)})`);
  });
  await under('not a url, ://x', () => {
    ok(config.isAllowedNativeRedirect(NATIVE) === false, 'only malformed entries: nothing is allowed');
  });

  // An http(s) address in the list is never treated as native.
  await under(`https://evil.example/cb,http://evil.example/cb,${FRONTEND}/x,${NATIVE}`, () => {
    for (const web of ['https://evil.example/cb', 'http://evil.example/cb', 'https://evil.example/', `${FRONTEND}/x`]) {
      ok(config.isAllowedNativeRedirect(web) === false, `an http(s) entry is never native: ${web}`);
    }
    ok(config.isAllowedRedirect('https://evil.example/cb') === false && config.isAllowedRedirect('http://evil.example/cb') === false, 'and opens no redirect to that host');
    ok(config.isAllowedRedirect(`${FRONTEND}/x`) === true, 'the frontend is still allowed, by FRONTEND_URL');
    ok(config.isAllowedNativeRedirect(NATIVE) === true, 'the native entry beside them still works');
  });

  // No wildcards, no prefixes.
  for (const entry of ['to.atpota.tracker://*/callback', 'to.atpota.tracker://oauth/*', '*://oauth/callback', 'to.atpota.tracker://', 'to.atpota.tracker:', 'to.atpota.tracker://oauth', 'to.atpota.tracker://oauth/', 'to.atpota.tracker://oauth/call']) {
    await under(entry, () => {
      ok(config.isAllowedNativeRedirect(NATIVE) === false, `the entry ${entry} is not a pattern: the native redirect is refused`);
      ok(config.isAllowedNativeRedirect('to.atpota.tracker://evil/callback') === false, `and so is another host under ${entry}`);
    });
  }

  // What an entry carries beyond scheme, host and path never widens the check.
  await under(`${NATIVE}?x=1`, () => {
    ok(config.isAllowedNativeRedirect(`${NATIVE}?x=1`) === false, 'a query on the entry does not let a query through');
  });
  await under(`${NATIVE}#f`, () => {
    ok(config.isAllowedNativeRedirect(`${NATIVE}#f`) === false, 'a fragment on the entry does not let a fragment through');
  });
  await under('to.atpota.tracker://user:pw@oauth/callback', () => {
    ok(config.isAllowedNativeRedirect('to.atpota.tracker://user:pw@oauth/callback') === false, 'credentials on the entry do not let credentials through');
  });
  await under('javascript:alert(1),data:text/html,x', () => {
    ok(config.isAllowedNativeRedirect(NATIVE) === false, 'javascript: and data: entries allow nothing of ours');
  });
  await under('TO.ATPOTA.TRACKER://oauth/callback', () => {
    ok(config.isAllowedNativeRedirect(NATIVE) === true, 'an entry typed in capitals allows the address as the parser writes it');
    ok(config.isAllowedNativeRedirect('TO.ATPOTA.TRACKER://oauth/callback') === false, 'and still not the capitals themselves');
  });

  // The 512-character limit.
  const at512 = `x.long://h/${'a'.repeat(512 - 'x.long://h/'.length)}`;
  await under(`${at512},${at512}a`, () => {
    is(at512.length, 512, 'a 512-character address');
    ok(config.isAllowedNativeRedirect(at512) === true, '512 characters, listed: allowed');
    ok(config.isAllowedNativeRedirect(`${at512}a`) === false, '513 characters, listed: refused all the same');
  });
});

/* ==========================================================================
   2. The library facts the native error redirect rests on (03 §2.5)
   ========================================================================== */

await group(`the OAuth library hands the app state back with its error (${libraryVersions()})`, async () => {
  const state = stateOf(NATIVE);
  let key = await plant(state);
  let err = await client.callback(new URLSearchParams(DENIED(key))).catch((e) => e);
  ok(err instanceof OAuthCallbackError, 'a refusal rejects with an OAuthCallbackError');
  is(err.state, state, 'carrying the sign-in\'s app state');
  is(err.message, 'Denied', 'its message is the error_description');
  ok(!stateRow(key), 'and the state row is spent');

  key = await plant(state);
  err = await client.callback(new URLSearchParams({ error: 'access_denied', state: key })).catch((e) => e);
  is(err.message, 'OAuth callback error', 'no description: the library\'s own words');
  is(err.state, state, 'the app state all the same');

  key = await plant(state);
  err = await client.callback(new URLSearchParams({ state: key })).catch((e) => e);
  ok(err instanceof OAuthCallbackError && err.state === state && /Missing "code"/.test(err.message), 'a known state with no code: the app state too');

  err = await client.callback(new URLSearchParams({ code: 'c', state: 'never-ours' })).catch((e) => e);
  ok(err instanceof OAuthCallbackError && err.state === undefined && /Unknown authorization session "never-ours"/.test(err.message), 'an unknown state: no app state, "Unknown authorization session"');
  err = await client.callback(new URLSearchParams({ error: 'access_denied', error_description: 'Denied' })).catch((e) => e);
  ok(err instanceof OAuthCallbackError && err.state === undefined && /Missing "state"/.test(err.message), 'no state at all: no app state');

  // lib/oauth-client.js keeps it across its own re-wrap.
  key = await plant(state);
  err = await oauthClient.handleCallback(new URLSearchParams(DENIED(key))).catch((e) => e);
  is(err.message, 'Authentication failed: Denied', 'handleCallback keeps its "Authentication failed: " words');
  is(err.appState, state, 'and now the app state, as appState');
  err = await oauthClient.handleCallback(new URLSearchParams({ code: 'c', state: 'never-ours' })).catch((e) => e);
  ok(err.appState === null && /^Authentication failed: Unknown authorization session/.test(err.message), 'an unknown state: appState null');
  err = await oauthClient.handleCallback(new URLSearchParams({ error: 'x' })).catch((e) => e);
  ok(err.appState === null, 'no state: appState null');

  // A state a caller smuggles in as a non-string is not taken for one.
  key = await plant({ redirect_uri: NATIVE });
  err = await oauthClient.handleCallback(new URLSearchParams(DENIED(key))).catch((e) => e);
  ok(err.appState === null, 'an app state that is not a string is dropped');
});

function libraryVersions() {
  const version = (name) => {
    try {
      let dir = dirname(require.resolve(name));
      for (let i = 0; i < 4; i++, dir = dirname(dir)) {
        try {
          const pkg = JSON.parse(readFileSync(join(dir, 'package.json'), 'utf8'));
          if (pkg.name === name) return pkg.version;
        } catch {
          // keep walking up
        }
      }
    } catch {
      // not resolvable from here
    }
    return '?';
  };
  return `@atproto/oauth-client-node ${version('@atproto/oauth-client-node')}, @atproto/oauth-client ${version('@atproto/oauth-client')}`;
}

/* ==========================================================================
   3. Login (03 §5.15, row 3)
   ========================================================================== */

await group('login: the native redirect is accepted, nothing else new is', async () => {
  let before = db.rows(STATE).length;
  const { res, key } = await start(NATIVE);
  is(res.statusCode, 200, 'redirect_uri = the native redirect, asking for JSON: 200');
  ok(res.body?.success === true && res.body.handle === 'alice.test' && res.body.message === 'Visit the authUrl to complete authentication', 'the same JSON body as a web sign-in');
  const authUrl = new URL(res.body.authUrl);
  is(authUrl.origin + authUrl.pathname, `${ISSUER}/oauth/authorize`, 'authUrl is the host\'s authorize page');
  is(authUrl.searchParams.get('redirect_uri'), `${BFF}/oauth/callback`, 'the host is still sent back to the backend\'s https callback');
  ok(!res.body.authUrl.includes('to.atpota.tracker'), 'the host never sees the native scheme');
  is(db.rows(STATE).length, before + 1, 'one state row written');
  const kept = JSON.parse(stateRow(key).state_data.appState);
  is(kept.redirect_uri, NATIVE, 'the app state names the native redirect');
  ok(Number.isFinite(kept.timestamp) && same(Object.keys(kept), ['redirect_uri', 'timestamp']), 'and is otherwise as before: redirect_uri and timestamp');

  const page = await call(login, `/oauth/login?${q({ handle: 'alice.test', redirect_uri: NATIVE })}`);
  ok(page.statusCode === 307 && page.headers.location.startsWith(`${ISSUER}/oauth/authorize?`), 'without the JSON header: a redirect to the host');
  const alias = await start(NATIVE, 'redirect_url');
  ok(alias.res.statusCode === 200 && JSON.parse(stateRow(alias.key).state_data.appState).redirect_uri === NATIVE, 'redirect_url is read the same way');

  // Anything can name the native redirect, and a custom scheme is not
  // delivered only to the app (03 §2.5). So a native sign-in asks the host
  // for its consent page every time, and passes on nothing else it was sent.
  is(authUrl.searchParams.get('prompt'), 'consent', 'a native sign-in asks the host for prompt=consent');
  ok(new URL(page.headers.location).searchParams.get('prompt') === 'consent', 'without the JSON header too');
  ok(new URL(alias.res.body.authUrl).searchParams.get('prompt') === 'consent', 'and through redirect_url');
  const EXTRAS = { prompt: 'none', login_hint: 'someone.else', display: 'popup', nonce: 'n', max_age: '0', ui_locales: 'xx', id_token_hint: 'hint', state: 'theirs', scope: 'atproto', foo: 'bar' };
  const ours = (url) => {
    const p = new URL(url).searchParams;
    return same([...p.keys()].sort(), ['client_id', 'code_challenge', 'code_challenge_method', 'login_hint', 'prompt', 'redirect_uri', 'response_mode', 'response_type', 'scope', 'state'])
      && p.get('prompt') === 'consent' && p.get('login_hint') === 'alice.test' && p.get('scope') === config.OAUTH_SCOPE
      && p.get('redirect_uri') === `${BFF}/oauth/callback` && p.get('state') !== 'theirs';
  };
  ok(ours(res.body.authUrl), `a plain native sign-in: the authorization request holds the library's params and prompt=consent, nothing else (${[...authUrl.searchParams.keys()]})`);
  for (const [label, param, opts] of [
    ['asking for JSON', 'redirect_uri', JSON_ACCEPT],
    ['without the JSON header', 'redirect_uri', undefined],
    ['through redirect_url', 'redirect_url', JSON_ACCEPT],
  ]) {
    const sent = await call(login, `/oauth/login?${q({ handle: 'alice.test', [param]: NATIVE, ...EXTRAS })}`, opts);
    const url = opts ? sent.body?.authUrl : sent.headers.location;
    ok(typeof url === 'string' && ours(url), `a native sign-in sent prompt=none and nine more params, ${label}: none reaches the host, prompt is consent (${url})`);
    const row = url && stateRow(new URL(url).searchParams.get('state'));
    ok(row && same(Object.keys(JSON.parse(row.state_data.appState)), ['redirect_uri', 'timestamp']) && JSON.parse(row.state_data.appState).redirect_uri === NATIVE, `${label}: the app state is still redirect_uri and timestamp`);
  }
  const promptTwice = await call(login, `/oauth/login?${q({ handle: 'alice.test', redirect_uri: NATIVE })}&prompt=none&prompt=login`, JSON_ACCEPT);
  ok(promptTwice.statusCode === 200 && ours(promptTwice.body.authUrl), 'prompt given twice (a list): consent all the same');

  // The web's sign-in passes its params on, as it always has (pinned from HEAD).
  const webPlain = await start(`${FRONTEND}/profile/x?signin=n1`);
  ok(webPlain.res.statusCode === 200 && !new URL(webPlain.res.body.authUrl).searchParams.has('prompt'), 'a web sign-in: no prompt is added');
  const noRedirect = await start(undefined);
  ok(noRedirect.res.statusCode === 200 && !new URL(noRedirect.res.body.authUrl).searchParams.has('prompt'), 'a sign-in with no redirect: no prompt is added');
  for (const [label, redirect] of [['a web sign-in', `${FRONTEND}/profile/x?signin=n1`], ['a sign-in with no redirect', undefined]]) {
    const params = { handle: 'alice.test', prompt: 'login', display: 'popup', foo: 'bar' };
    if (redirect) params.redirect_uri = redirect;
    const sent = await call(login, `/oauth/login?${q(params)}`, JSON_ACCEPT);
    const p = sent.statusCode === 200 ? new URL(sent.body.authUrl).searchParams : new URLSearchParams();
    ok(p.get('prompt') === 'login' && p.get('display') === 'popup' && p.get('foo') === 'bar', `${label} sent prompt=login, display and foo: passed on, as before (${[...p.keys()]})`);
  }
  // With no native redirect allowed, the address is refused before any of this.
  await withEnv({ NATIVE_REDIRECT_URIS: undefined }, async () => {
    const off = await call(login, `/oauth/login?${q({ handle: 'alice.test', redirect_uri: NATIVE, prompt: 'none' })}`, JSON_ACCEPT);
    ok(off.statusCode === 400 && same(off.body, BAD_REDIRECT), 'NATIVE_REDIRECT_URIS unset, prompt=none: 400');
  });

  // The client the host knows does not change with the env.
  const meta = config.clientMetadata;
  ok(same(meta.redirect_uris, [`${BFF}/oauth/callback`]) && meta.application_type === 'web' && meta.token_endpoint_auth_method === 'private_key_jwt', 'client metadata: one https redirect_uri, a web application, a confidential client');
  ok(!JSON.stringify(meta).includes('to.atpota.tracker'), 'the native redirect appears nowhere in it');

  // Refusals: the same 400 body, and nothing started.
  before = db.rows(STATE).length;
  const evil = await start('evil://x');
  ok(evil.res.statusCode === 400 && same(evil.res.body, BAD_REDIRECT), 'redirect_uri=evil://x: 400 with the body as before');
  for (const [label, value] of HOSTILE) {
    const { res: no } = await start(value);
    ok(no.statusCode === 400 && same(no.body, BAD_REDIRECT), `400 for ${label}`);
  }
  const twice = await call(login, `/oauth/login?handle=alice.test&redirect_uri=${encodeURIComponent(NATIVE)}&redirect_uri=${encodeURIComponent(NATIVE)}`, JSON_ACCEPT);
  ok(twice.statusCode === 400 && same(twice.body, BAD_REDIRECT), '400 for the native redirect given twice (a list, not a string)');
  is(db.rows(STATE).length, before, 'no refused request wrote a state row');

  await withEnv({ NATIVE_REDIRECT_URIS: undefined }, async () => {
    const off = await start(NATIVE);
    ok(off.res.statusCode === 400 && same(off.res.body, BAD_REDIRECT), 'NATIVE_REDIRECT_URIS unset: the native redirect is refused, as before this change');
  });
  await withEnv({ NATIVE_REDIRECT_URIS: `https://evil.example/cb,${NATIVE}` }, async () => {
    const web = await start('https://evil.example/cb');
    ok(web.res.statusCode === 400 && same(web.res.body, BAD_REDIRECT), 'an https address listed in NATIVE_REDIRECT_URIS is still refused');
  });

  // The web's sign-in, unchanged.
  const webBack = `${FRONTEND}/profile/x?tab=1&signin=0123456789abcdef0123456789abcdef`;
  const web = await start(webBack);
  ok(web.res.statusCode === 200 && JSON.parse(stateRow(web.key).state_data.appState).redirect_uri === webBack, 'a web redirect with its nonce: 200, kept whole in the app state');
  const bare = await start(undefined);
  ok(bare.res.statusCode === 200 && JSON.parse(stateRow(bare.key).state_data.appState).redirect_uri === FRONTEND, 'no redirect: the app state names FRONTEND_URL');
  const elsewhere = await start('https://evil.example/');
  ok(elsewhere.res.statusCode === 400 && same(elsewhere.res.body, BAD_REDIRECT), 'another web origin: 400');
  const noHandle = await call(login, `/oauth/login?${q({ redirect_uri: NATIVE })}`, JSON_ACCEPT);
  ok(noHandle.statusCode === 400 && same(noHandle.body, { success: false, error: 'Handle is required for OAuth flow' }), 'no handle: 400, as before');
  const preflight = await call(login, '/oauth/login', { method: 'OPTIONS' });
  ok(preflight.statusCode === 200 && preflight.ended && preflight.headers['access-control-allow-origin'] === '*', 'OPTIONS: 200');
});

/* ==========================================================================
   4. The callback, signed in (03 §5.15, rows 4 and 7)
   ========================================================================== */

await group('callback: a finished sign-in goes back where it started', async () => {
  logged.length = 0;
  const native = await start(NATIVE);
  let res = await finish(native.key);
  let got = signedIn(res);
  is(res.statusCode, 307, 'a native sign-in: a redirect');
  is(got.base, NATIVE, 'to the native redirect');
  ok(new RegExp(`^to\\.atpota\\.tracker://oauth/callback\\?session=[0-9a-f]{64}&did=did%3Aplc%3Aalice$`).test(location(res)), `exactly ${NATIVE}?session=<64 hex>&did=did%3Aplc%3Aalice (${location(res)})`);
  is(await storage.frontendSessionStore.validate(got.token), DID, 'the token is a live session for the account');
  ok(!stateRow(native.key), 'the state row is spent');
  is(net.exchanged.at(-1)?.redirectUri, `${BFF}/oauth/callback`, 'the code was exchanged against the backend\'s https callback');
  ok(got.token && !logged.some((line) => line.includes(got.token)), 'the token is in no log line');
  ok(logged.some((line) => line.endsWith(`Redirecting to: ${NATIVE}`)), 'the log names the native redirect, without its query');
  const read = readCallbackQuery(new URL(location(res)).search);
  ok(read.found && read.session === got.token && read.did === DID && read.signin === '' && read.error === '' && read.search === '', 'read as the app reads it (readCallbackQuery): session and did, nothing else');

  // The web's trip, with its nonce.
  logged.length = 0;
  const nonce = 'f00d'.repeat(8);
  const webBack = `${FRONTEND}/profile/did:plc:mira/check-ins?tab=1&signin=${nonce}`;
  const web = await start(webBack);
  res = await finish(web.key);
  got = signedIn(res);
  is(got.base, webBack, 'a web sign-in: back to its own address, query and nonce kept');
  is(location(res), `${webBack}&session=${got.token}&did=did%3Aplc%3Aalice`, 'with session and did added after them');
  const trip = readCallbackQuery(new URL(location(res)).search);
  ok(trip.signin === nonce && trip.session === got.token && trip.did === DID && trip.search === '?tab=1', "the web client reads its nonce, the token and the DID, and keeps the page's own query");
  ok(got.token && !logged.some((line) => line.includes(got.token)), 'the token is in no log line');
  ok(logged.some((line) => line.endsWith(`Redirecting to: ${FRONTEND}/profile/did:plc:mira/check-ins`)), 'the log names the web page as before, without its query');

  const spec = await start(`${FRONTEND}/profile/x?signin=n1`);
  res = await finish(spec.key);
  ok(/^https:\/\/app\.example\/profile\/x\?signin=n1&session=[0-9a-f]{64}&did=did%3Aplc%3Aalice$/.test(location(res)), `03 §5.15: ${FRONTEND}/profile/x?signin=n1&session=<64 hex>&did=did%3Aplc%3Aalice (${location(res)})`);

  const bare = await start(undefined);
  res = await finish(bare.key);
  ok(/^https:\/\/app\.example\/\?session=[0-9a-f]{64}&did=did%3Aplc%3Aalice$/.test(location(res)), `no redirect at login: the frontend root (${location(res)})`);

  // The env changed between login and callback: as before this change, a
  // redirect that is not allowed falls back to the frontend root.
  const stale = await start(NATIVE);
  await withEnv({ NATIVE_REDIRECT_URIS: undefined }, async () => {
    res = await finish(stale.key);
    ok(/^https:\/\/app\.example\/\?session=[0-9a-f]{64}&did=did%3Aplc%3Aalice$/.test(location(res)), `NATIVE_REDIRECT_URIS unset by the time of the callback: the frontend root, as HEAD answered a native app state (${location(res)})`);
  });

  // A state row nobody validated: the redirect is checked again, every time.
  for (const [label, redirect] of [
    ['another scheme', 'evil://x'],
    ['another web origin', 'https://evil.example/'],
    ['the native redirect with a query', `${NATIVE}?x=1`],
    ['the native redirect with a fragment', `${NATIVE}#f`],
    ['the native redirect in capitals', 'TO.ATPOTA.TRACKER://oauth/callback'],
    ['another host on our scheme', 'to.atpota.tracker://evil/callback'],
    ['javascript:', 'javascript:alert(1)'],
    ['data:', 'data:text/html,x'],
    ['blob: over a frontend address', `blob:${FRONTEND}/x`],
    ['a list holding the native redirect', [NATIVE]],
    ['a number', 7],
    ['nothing', ''],
  ]) {
    res = await finish(await plant(stateOf(redirect)));
    ok(/^https:\/\/app\.example\/\?session=[0-9a-f]{64}&did=did%3Aplc%3Aalice$/.test(location(res)), `a stored redirect that is ${label}: the frontend root, never there (${location(res)})`);
  }
  for (const [label, appState] of [
    ['not JSON', 'not json'],
    ['JSON null', 'null'],
    ['a JSON string', JSON.stringify(NATIVE)],
    ['a JSON list', JSON.stringify([NATIVE])],
    ['missing', undefined],
  ]) {
    res = await finish(await plant(appState));
    ok(/^https:\/\/app\.example\/\?session=[0-9a-f]{64}&did=did%3Aplc%3Aalice$/.test(location(res)), `an app state that is ${label}: the frontend root (${location(res)})`);
  }

  const preflight = await call(callback, '/oauth/callback', { method: 'OPTIONS' });
  ok(preflight.statusCode === 200 && preflight.ended && !preflight.headers.location, 'OPTIONS: 200, no redirect');
});

/* ==========================================================================
   5. The callback, refused or failed (03 §5.15, rows 5 and 7)
   ========================================================================== */

await group('callback: a refusal closes the app\'s sheet, and never waits for a replay', async () => {
  recalls.length = 0;
  let { key } = await start(NATIVE);
  let res = await refuse(DENIED(key));
  is(res.statusCode, 307, 'a refused native sign-in: a redirect');
  is(location(res), `${NATIVE}?error=Denied`, 'to the native redirect, with the host\'s words');
  ok(!stateRow(key), 'the state row is spent');
  is(recalls.length, 0, 'no look for a finished twin (the 8 s wait)');
  ok(same(readCallbackQuery(new URL(location(res)).search), { found: true, session: '', did: '', signin: '', error: 'Denied', search: '' }), 'read as the app reads it: an error, no session');

  ({ key } = await start(NATIVE));
  is(location(await refuse({ error: 'access_denied', state: key })), `${NATIVE}?error=access_denied`, 'no description: the error code');
  ({ key } = await start(NATIVE));
  is(location(await refuse({ error: 'access_denied', error_description: '', state: key })), `${NATIVE}?error=access_denied`, 'an empty description: the error code');
  ({ key } = await start(NATIVE));
  res = await refuse({ error: 'access_denied', error_description: 'User denied it', state: key });
  is(location(res), `${NATIVE}?error=User+denied+it`, 'spaces are form-encoded, as on the web');
  is(readCallbackQuery(new URL(location(res)).search).error, 'User denied it', 'and read back whole');

  // The words are one query value: they cannot add a session, a DID or a
  // second error, nor break the header.
  ({ key } = await start(NATIVE));
  const sneaky = 'x&session=stolen&did=did:plc:evil&error=y#frag?z=1 \r\nSet-Cookie: a=b';
  res = await refuse({ error: 'access_denied', error_description: sneaky, state: key });
  const back = new URL(location(res));
  ok(location(res).startsWith(`${NATIVE}?error=`) && same([...back.searchParams.keys()], ['error']) && back.searchParams.get('error') === sneaky && back.hash === '',
    `hostile words stay inside the one error value (${location(res)})`);
  is(recalls.length, 0, 'still no look for a twin');

  // A web sign-in refused: the frontend root, without the page or the nonce.
  ({ key } = await start(`${FRONTEND}/profile/x?tab=1&signin=n1`));
  res = await refuse(DENIED(key));
  is(location(res), `${FRONTEND}/?error=Denied`, 'a refused web sign-in: the frontend root, as before');
  ({ key } = await start(undefined));
  is(location(await refuse(DENIED(key))), `${FRONTEND}/?error=Denied`, 'a refused sign-in with no redirect: the frontend root');

  // HEAD's answers when the refusal can't be tied to a sign-in.
  is(location(await refuse({ error: 'access_denied', error_description: 'User denied it' })), `${FRONTEND}/?error=User+denied+it`, 'no state: the frontend root (pinned from HEAD)');
  is(location(await refuse({ error: 'access_denied', error_description: 'Denied', state: 'never-ours' })), `${FRONTEND}/?error=Denied`, 'an unknown state: the frontend root, the host\'s words');
  is(location(await refuse({ error: 'access_denied', state: 'never-ours' })), `${FRONTEND}/?error=access_denied`, 'an unknown state, no description: the error code');
  is(recalls.length, 0, 'none of them looked for a twin');

  // The `state` in the URL is the library's key. JSON typed there is not read.
  res = await refuse({ error: 'access_denied', error_description: 'Denied', state: stateOf(NATIVE) });
  is(location(res), `${FRONTEND}/?error=Denied`, 'JSON naming the native redirect as the state param: the frontend root');
  res = await refuse({ error: 'access_denied', error_description: 'Denied', state: stateOf('evil://x') });
  is(location(res), `${FRONTEND}/?error=Denied`, 'JSON naming another scheme: the frontend root');
  res = await refuse({ error: 'access_denied', error_description: 'Denied', state: stateOf(`${FRONTEND}/deep/page`) });
  is(location(res), `${FRONTEND}/?error=Denied`, 'JSON naming a frontend page: the root too (only the stored app state names a redirect)');

  // The env changed between login and the refusal.
  ({ key } = await start(NATIVE));
  await withEnv({ NATIVE_REDIRECT_URIS: undefined }, async () => {
    is(location(await refuse(DENIED(key))), `${FRONTEND}/?error=Denied`, 'NATIVE_REDIRECT_URIS unset by the time of the refusal: the frontend root');
  });
  ({ key } = await start(NATIVE));
  await withEnv({ NATIVE_REDIRECT_URIS: 'other.app://cb/done' }, async () => {
    is(location(await refuse(DENIED(key))), `${FRONTEND}/?error=Denied`, 'another address listed by then: the frontend root, not the stored one');
  });
});

await group('callback: an error never goes to an address that is not allowlisted', async () => {
  const ROOT = `${FRONTEND}/?error=Denied`;
  for (const [label, redirect] of [
    ['another scheme', 'evil://x'],
    ['another scheme with our host and path', 'evil://oauth/callback'],
    ['another web origin', 'https://evil.example/'],
    ['another host on our scheme', 'to.atpota.tracker://evil/callback'],
    ['another path on our scheme', 'to.atpota.tracker://oauth/other'],
    ['the native redirect with a query', `${NATIVE}?x=1`],
    ['the native redirect with a session', `${NATIVE}?session=x&did=y`],
    ['the native redirect with a fragment', `${NATIVE}#f`],
    ['the native redirect with a bare ?', `${NATIVE}?`],
    ['the native redirect with a bare #', `${NATIVE}#`],
    ['the native redirect with a trailing slash', `${NATIVE}/`],
    ['the native redirect in capitals', 'TO.ATPOTA.TRACKER://oauth/callback'],
    ['the native redirect with credentials', 'to.atpota.tracker://u:p@oauth/callback'],
    ['the native redirect after a space', ` ${NATIVE}`],
    ['the native redirect and a header', `${NATIVE}\r\nSet-Cookie: x=1`],
    ['javascript:', 'javascript:alert(1)'],
    ['data:', 'data:text/html,<script>alert(1)</script>'],
    ['file:', 'file:///etc/passwd'],
    ['blob: over a frontend address', `blob:${FRONTEND}/x`],
    ['a very long address', LONG],
    ['a list holding the native redirect', [NATIVE]],
    ['an object', { href: NATIVE }],
    ['a number', 7],
    ['true', true],
    ['null', null],
  ]) {
    const res = await refuse(DENIED(await plant(stateOf(redirect))));
    is(location(res), ROOT, `a refusal whose stored redirect is ${label}`);
  }
  // A frontend page in the app state is allowed as a redirect, and still an
  // error goes to the root (a web error has always landed there).
  is(location(await refuse(DENIED(await plant(stateOf(`${FRONTEND}/deep/page?tab=1`))))), ROOT, 'a refusal whose stored redirect is a frontend page: the root');
  for (const [label, appState] of [
    ['not JSON', 'not json'],
    ['JSON null', 'null'],
    ['a JSON string of the native redirect', JSON.stringify(NATIVE)],
    ['a JSON list', JSON.stringify([{ redirect_uri: NATIVE }])],
    ['the native redirect, bare', NATIVE],
    ['an object, not a string', { redirect_uri: NATIVE }],
    ['missing', undefined],
  ]) {
    is(location(await refuse(DENIED(await plant(appState)))), ROOT, `a refusal whose app state is ${label}`);
  }
  // The same holds on the other error path (a failure, not a refusal).
  for (const redirect of ['evil://x', 'https://evil.example/', `${NATIVE}?x=1`, 'javascript:alert(1)']) {
    const res = await call(callback, `/oauth/callback?${q({ state: await plant(stateOf(redirect)) })}`);
    is(location(res), `${FRONTEND}/?error=Authentication+failed%3A+Missing+%22code%22+query+param`, `a failed sign-in whose stored redirect is ${redirect}`);
  }
  // Under no native allowlist at all, nothing is native.
  await withEnv({ NATIVE_REDIRECT_URIS: '' }, async () => {
    is(location(await refuse(DENIED(await plant(stateOf(NATIVE))))), ROOT, 'an empty NATIVE_REDIRECT_URIS: even the native redirect is not an error target');
  });
});

await group('callback: a sign-in that fails goes back to the app with why', async () => {
  // Expired or unknown: no app state is left to say where it started.
  recalls.length = 0;
  let res = await call(callback, `/oauth/callback?${q({ code: 'c', state: 'never-ours', iss: ISSUER })}`);
  is(location(res), EXPIRED_AT_ROOT, 'an unknown state: the expired sentence at the frontend root, form-encoded (as HEAD)');
  is(new URL(location(res)).searchParams.get('error'), EXPIRED, 'the sentence reads back whole');
  is(recalls.length, 1, 'after one look for a finished twin');

  // The library fails after finding the sign-in: its app state says where.
  const failing = async (redirect, params) => {
    const { key } = await start(redirect);
    return call(callback, `/oauth/callback?${q({ state: key, ...params })}`);
  };
  recalls.length = 0;
  res = await failing(NATIVE, {});
  is(location(res), `${NATIVE}?error=Authentication+failed%3A+Missing+%22code%22+query+param`, 'native, no code: the native redirect, the message form-encoded');
  is(recalls.length, 1, 'a failure that is not a refusal still looks for a twin first');
  is(location(await failing(`${FRONTEND}/profile/x?signin=n1`, {})), `${FRONTEND}/?error=Authentication+failed%3A+Missing+%22code%22+query+param`, 'web, no code: the frontend root');
  is(location(await failing(NATIVE, { code: 'c', iss: 'https://evil.example' })), `${NATIVE}?error=Authentication+failed%3A+Issuer+mismatch`, 'native, the wrong issuer');
  is(location(await failing(NATIVE, { code: 'c' })), `${NATIVE}?error=Authentication+failed%3A+iss+missing+from+the+response`, 'native, no issuer');

  net.exchange = () => {
    throw new Error('invalid_grant');
  };
  try {
    is(location(await failing(NATIVE, { code: 'c', iss: ISSUER })), `${NATIVE}?error=Authentication+failed%3A+invalid_grant`, 'native, the host refuses the code');
    is(location(await failing(`${FRONTEND}/x?signin=n1`, { code: 'c', iss: ISSUER })), `${FRONTEND}/?error=Authentication+failed%3A+invalid_grant`, 'web, the host refuses the code: the frontend root');
  } finally {
    net.exchange = () => DID;
  }

  // The sign-in itself worked and the backend then failed to mint its token.
  db.down.add(`${SESSIONS}:insert`);
  try {
    res = await failing(NATIVE, { code: 'c', iss: ISSUER });
    ok(location(res).startsWith(`${NATIVE}?error=`) && same([...new URL(location(res)).searchParams.keys()], ['error']), `native, the session could not be written: the native redirect with an error, no session (${location(res)})`);
    res = await failing(`${FRONTEND}/x?signin=n1`, { code: 'c', iss: ISSUER });
    ok(location(res).startsWith(`${FRONTEND}/?error=`) && !location(res).includes('session='), `web, the same: the frontend root (${location(res)})`);
  } finally {
    db.down.delete(`${SESSIONS}:insert`);
  }

  // The library throws something of its own (03 §5.15's "boom").
  const realCallback = client.callback;
  client.callback = async () => {
    throw new Error('boom, a, b');
  };
  try {
    is(location(await call(callback, `/oauth/callback?${q({ code: 'c', state: 'k', iss: ISSUER })}`)), `${FRONTEND}/?error=Authentication+failed%3A+boom%2C+a%2C+b`, 'a thrown "boom, a, b" with nothing to replay (pinned from HEAD)');
  } finally {
    client.callback = realCallback;
  }

  // The OAuth client never started (bad metadata, bad keys): no state can be
  // read, so every answer is the frontend root, as before.
  const live = { client: oauthClient.client, initError: oauthClient.initError, initPromise: oauthClient.initPromise };
  Object.assign(oauthClient, { client: null, initError: new Error('Invalid client metadata'), initPromise: Promise.resolve(null) });
  try {
    recalls.length = 0;
    is(location(await refuse({ error: 'access_denied', error_description: 'Denied', state: 'k' })), `${FRONTEND}/?error=Denied`, 'the client failed to start, a refusal: the frontend root with the host\'s words');
    is(recalls.length, 0, 'without a look for a twin');
    is(location(await call(callback, `/oauth/callback?${q({ code: 'c', state: 'k' })}`)), `${FRONTEND}/?error=Invalid+client+metadata`, 'the client failed to start, a code: the frontend root with the reason');
  } finally {
    Object.assign(oauthClient, live);
  }
});

/* ==========================================================================
   6. A repeated callback (03 §5.15, row 6)
   ========================================================================== */

await group('callback: a repeat of a finished sign-in lands in the same place', async () => {
  const again = (key, opts) => finish(key, {}, opts);

  const native = await start(NATIVE);
  const first = await finish(native.key);
  const minted = db.rows(SESSIONS).length;
  let repeat = await again(native.key);
  ok(signedIn(first).token && location(repeat) === location(first), `a native repeat (same user agent): the same Location, token and all (${location(repeat)})`);
  is(db.rows(SESSIONS).length, minted, 'no second session is minted');
  repeat = await again(native.key);
  is(location(repeat), location(first), 'and a third time');

  repeat = await again(native.key, { headers: { 'user-agent': 'someone else' } });
  is(location(repeat), EXPIRED_AT_ROOT, 'another user agent: not replayed, the expired sentence');
  repeat = await call(callback, `/oauth/callback?${q({ code: 'code-1', state: native.key, iss: ISSUER })}`, { headers: { 'user-agent': undefined } });
  is(location(repeat), EXPIRED_AT_ROOT, 'no user agent: not replayed either');

  const webBack = `${FRONTEND}/profile/x?tab=1&signin=n1`;
  const web = await start(webBack);
  const webFirst = await finish(web.key);
  is(location(await again(web.key)), location(webFirst), 'a web repeat: the same Location, nonce kept');
  is(signedIn(webFirst).base, webBack, 'which is its own page');

  // The env changed before the repeat: a redirect no longer allowed falls back
  // to the frontend root, as the replay always has for one.
  const stale = await start(NATIVE);
  const staleFirst = await finish(stale.key);
  await withEnv({ NATIVE_REDIRECT_URIS: undefined }, async () => {
    is(location(await again(stale.key)), `${FRONTEND}/?session=${signedIn(staleFirst).token}&did=did%3Aplc%3Aalice`, 'NATIVE_REDIRECT_URIS unset before the repeat: the frontend root');
  });
  is(location(await again(stale.key)), location(staleFirst), 'set again: the native redirect again');

  // A replay note nobody validated: its redirect is checked again.
  for (const [label, redirect] of [
    ['another scheme', 'evil://x'],
    ['another web origin', 'https://evil.example/'],
    ['the native redirect with a query', `${NATIVE}?x=1`],
    ['javascript:', 'javascript:alert(1)'],
    ['blob: over a frontend address', `blob:${FRONTEND}/x`],
    ['a list holding the native redirect', [NATIVE]],
    ['missing', undefined],
  ]) {
    const key = `note-${label}`;
    await storage.callbackReplayStore.remember(key, { userAgent: UA, did: DID, token: 'ab'.repeat(32), redirect });
    is(location(await again(key)), `${FRONTEND}/?session=${'ab'.repeat(32)}&did=did%3Aplc%3Aalice`, `a replay note whose redirect is ${label}: the frontend root`);
  }

  // A refusal is never answered from a replay note, even one that exists.
  await storage.callbackReplayStore.remember('refused-later', { userAgent: UA, did: DID, token: 'cd'.repeat(32), redirect: NATIVE });
  recalls.length = 0;
  const res = await refuse({ error: 'access_denied', error_description: 'Denied', state: 'refused-later' });
  ok(location(res) === `${FRONTEND}/?error=Denied` && recalls.length === 0, `a refusal carrying a finished sign-in's state: the refusal, no session (${location(res)})`);
});

/* ==========================================================================
   Result
   ========================================================================== */

say('');
if (failures) {
  complain(`check-native-auth: ${failures} of ${checks} checks FAILED`);
  process.exit(1);
}
say(`check-native-auth: ${checks} checks passed`);
