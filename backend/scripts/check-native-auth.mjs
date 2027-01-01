#!/usr/bin/env node
/**
 * check-native-auth — the native app's sign-in through the BFF
 * (docs/ios/port/03-services.md §2.5 and §5.15; README item S0.5).
 *
 * Asserts lib/config.js (NATIVE_HTTPS_REDIRECTS and NATIVE_REDIRECT_URIS, two
 * exact-string allowlists, and the opaque-origin guard on isAllowedFrontend),
 * then drives the real
 * api/oauth/login.js, callback.js and step-up.js handlers end to end with fake
 * requests: login stores the sign-in's state the way the library does, the
 * callback reads it back through the REAL @atproto/oauth-client callback()
 * for every path that never reaches the account's server (a denial, an
 * unknown state), and a successful code exchange is simulated. Supabase, the
 * account's server (its metadata's prompt_values_supported included) and
 * handle resolution are stubbed: no network. A custom-scheme sign-in forces
 * the consent page and is refused when the account's server can't show one;
 * a claimed https one needs neither. Last, the real library over lib/hosts.js:
 * no host inside is asked, and an account's own is, as it asks it.
 *
 * It pins the web's answers first (what the backend gave before native
 * sign-in), then the native ones, and checks that no session token ever
 * reaches anything but an exact allowed address, an error redirect, or a log.
 *
 *   node scripts/check-native-auth.mjs     (npm run check runs it too)
 *   → exits 0 when every check passes
 */

import http from 'node:http';
import { createRequire } from 'node:module';
import net from 'node:net';
import { createHash, randomBytes } from 'node:crypto';
import { inspect } from 'node:util';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');
const { NodeOAuthClient } = require('@atproto/oauth-client-node');
const { OAuthCallbackError, OAuthSession } = require('@atproto/oauth-client');
const { Agent } = require('@atproto/api');
const dns = require('dns');
const { JoseKey } = require('@atproto/jwk-jose');

// The modules log freely; keep every line (the token check reads them) and
// print only this script's own.
const say = console.log.bind(console);
const shout = console.error.bind(console);
const logs = [];
for (const level of ['log', 'info', 'warn', 'error', 'debug']) {
  console[level] = (...args) => logs.push(args.map((a) => (typeof a === 'string' ? a : inspect(a, { depth: 6 }))).join(' '));
}

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    shout(`  ✗ ${what}`);
  }
}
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
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// C-15: the app's callback. 03 writes it `tracker://oauth/callback`. The
// custom scheme is the fallback (any app can claim it); the claimed https
// address is the one to use, here on the frontend's own domain and on another.
const NATIVE = 'app.ethogram://oauth/callback';
const WEB = 'https://app.example';
const NATIVE_HTTPS = `${WEB}/oauth/native`;
const NATIVE_HTTPS_OTHER = 'https://login.example/oauth/native';
// What the reference authorization server lists (bsky.social, 2026-12).
const REFERENCE_PROMPTS = ['none', 'login', 'consent', 'select_account', 'create'];
const ISS = 'https://pds.example';
const ALICE = 'did:plc:alice';
const DID_Q = 'did%3Aplc%3Aalice'; // the DID as searchParams.set writes it
const EXPIRED_Q = 'This+sign-in+link+has+expired+or+was+already+used.+Please+sign+in+again.';
const INVALID_REDIRECT = 'Invalid redirect_uri. Must be an allowed frontend URL.';
const NO_CONSENT = { success: false, code: 'NATIVE_CONSENT_UNSUPPORTED', error: "This account's server can't be asked to show its consent page, so the app can't sign in to it this way." };

/* ==========================================================================
   The harness: load the backend fresh under an env, stub what reaches out
   ========================================================================== */

const ENV_KEYS = [
  'NODE_ENV', 'FRONTEND_URL', 'NATIVE_REDIRECT_URIS', 'NATIVE_HTTPS_REDIRECTS', 'OAUTH_CALLBACK_REPLAY_WAIT_MS',
  'OAUTH_CALLBACK_REPLAY_TTL_MS', 'SUPABASE_URL', 'SUPABASE_SERVICE_KEY', 'OAUTH_PRIVATE_KEY_1',
  'OAUTH_PRIVATE_KEY_2', 'OAUTH_PRIVATE_KEY_3', 'OAUTH_CLIENT_ID', 'OAUTH_REDIRECT_URI',
  'BASE_URL', 'ENABLE_SPACES', 'VERCEL_URL',
];
const BASE_ENV = {
  NODE_ENV: 'test',
  FRONTEND_URL: WEB,
  OAUTH_CLIENT_ID: 'https://backend.example/oauth-client-metadata.json',
  OAUTH_REDIRECT_URI: 'https://backend.example/oauth/callback',
  // A duplicate's wait for its original: polled once, so a test that finds
  // nothing to replay answers at once (the 8 s default is the production one).
  OAUTH_CALLBACK_REPLAY_WAIT_MS: '1',
};

// The state table the library and the replay notes share (trackerapp_oauth_state).
class MemStore {
  constructor() { this.rows = new Map(); }
  async set(key, value) { this.rows.set(key, structuredClone(value)); }
  async get(key) { const v = this.rows.get(key); return v === undefined ? undefined : structuredClone(v); }
  async del(key) { this.rows.delete(key); }
  async sweepExpired() {}
}

const DPOP = (await JoseKey.generate(['ES256'])).privateJwk;
const MINTED = []; // every session token any harness made

async function load(env = {}) {
  for (const k of ENV_KEYS) delete process.env[k];
  for (const [k, v] of Object.entries({ ...BASE_ENV, ...env })) {
    if (v !== undefined) process.env[k] = v;
  }
  for (const id of Object.keys(require.cache)) {
    if (id.startsWith(join(BACKEND, 'lib')) || id.startsWith(join(BACKEND, 'api'))) delete require.cache[id];
  }
  const config = require(join(BACKEND, 'lib/config.js'));
  const oauthClient = require(join(BACKEND, 'lib/oauth-client.js'));
  await oauthClient.initPromise;
  const storage = require(join(BACKEND, 'lib/oauth-storage.js'));

  const mem = new MemStore();
  // The real library, over the in-memory state table: its callback() is what
  // reads (and spends) a state row and throws a denial back with our state.
  const library = new NodeOAuthClient({
    clientMetadata: {
      client_id: 'https://backend.example/oauth-client-metadata.json',
      client_name: 'Ethogram',
      client_uri: 'https://backend.example',
      redirect_uris: ['https://backend.example/oauth/callback'],
      grant_types: ['authorization_code', 'refresh_token'],
      scope: 'atproto',
      response_types: ['code'],
      application_type: 'web',
      token_endpoint_auth_method: 'none',
      dpop_bound_access_tokens: true,
    },
    stateStore: mem,
    sessionStore: new MemStore(),
    requestLock: (_key, fn) => fn(),
  });

  const h = {
    config, oauthClient, storage, mem, library,
    built: oauthClient.client, // what the wrapper made, before it is stood in for
    tokens: [], // every session token minted
    authorizeCalls: [], // every generateLoginUrl(handle, options)
    recalls: 0,
    returnAs: null, // the account a simulated exchange comes back as
    failSessionCreate: false,
    keys: 0,
    resolves: [], // every account whose server metadata was asked for
    promptValues: REFERENCE_PROMPTS, // its prompt_values_supported; null: absent
    resolveFails: false,
  };

  // What the wrapper wraps: the real library for every path that never
  // reaches the account's server; a code exchange is simulated.
  oauthClient.client = {
    async callback(params) {
      const key = params.get('state');
      const code = params.get('code');
      if (params.get('error') != null || !code || !key || !mem.rows.has(key)) return library.callback(params);
      const row = await mem.get(key);
      await mem.del(key);
      if (code === 'boom') throw new OAuthCallbackError(params, 'boom, a, b', row.appState);
      return { session: { did: h.returnAs || ALICE }, state: row.appState ?? null };
    },
    // The library's resolver (identity → PDS → its authorization server's
    // metadata), which the wrapper's promptValuesFor reads.
    oauthResolver: {
      async resolve(input) {
        h.resolves.push(input);
        if (h.resolveFails) throw new Error(`Failed to resolve identity: ${input}`);
        const metadata = { issuer: ISS, authorization_endpoint: `${ISS}/oauth/authorize` };
        if (h.promptValues) metadata.prompt_values_supported = h.promptValues;
        return { metadata };
      },
    },
  };
  // Authorize: store the state row as the library does (our JSON as appState)
  // and hand back an authorization URL; never resolve or call anything.
  oauthClient.resolveDid = async () => null;
  oauthClient.grantedScope = async () => null;
  oauthClient.generateLoginUrl = async (handle, options = {}) => {
    h.authorizeCalls.push({ handle, options });
    const key = `state-${++h.keys}`;
    await mem.set(key, { iss: ISS, dpopJwk: DPOP, authMethod: { method: 'none' }, verifier: 'v', appState: options.state });
    return `${ISS}/oauth/authorize?client_id=x&request_uri=urn%3A${key}`;
  };

  storage.frontendSessionStore.create = async () => {
    if (h.failSessionCreate) throw new Error('Supabase client not available');
    const token = randomBytes(32).toString('hex');
    h.tokens.push(token);
    MINTED.push(token);
    return token;
  };
  storage.frontendSessionStore.validateWithDetails = async (token) =>
    token === 'good-token' ? { userDid: ALICE, error: null } : { userDid: null, error: null };
  storage.callbackReplayStore.store = mem;
  const recall = storage.callbackReplayStore.recall.bind(storage.callbackReplayStore);
  storage.callbackReplayStore.recall = (...args) => {
    h.recalls++;
    return recall(...args);
  };

  h.login = require(join(BACKEND, 'api/oauth/login.js'));
  h.callback = require(join(BACKEND, 'api/oauth/callback.js'));
  h.stepUp = require(join(BACKEND, 'api/oauth/step-up.js'));
  return h;
}

// Vercel's response helpers, as @vercel/node defines them (redirect: 307
// unless a status is given).
function fakeRes() {
  const r = { statusCode: 200, headers: {}, body: undefined };
  r.setHeader = (k, v) => { r.headers[k.toLowerCase()] = v; return r; };
  r.status = (c) => { r.statusCode = c; return r; };
  r.json = (o) => { r.body = o; return r; };
  r.end = () => r;
  r.redirect = (statusOrUrl, url) => {
    if (typeof statusOrUrl === 'string') { url = statusOrUrl; statusOrUrl = 307; }
    r.statusCode = statusOrUrl;
    r.headers.location = url;
    return r;
  };
  return r;
}
// Vercel's req.query: a repeated key becomes an array.
function queryOf(search) {
  const q = {};
  for (const [k, v] of new URLSearchParams(search)) {
    q[k] = k in q ? [].concat(q[k], v) : v;
  }
  return q;
}
async function get(handler, path, headers = {}) {
  const res = fakeRes();
  const search = path.includes('?') ? path.slice(path.indexOf('?') + 1) : '';
  await handler({ method: 'GET', url: path, query: queryOf(search), headers }, res);
  return res;
}
async function post(handler, path, body, headers = {}) {
  const res = fakeRes();
  await handler({ method: 'POST', url: path, query: {}, headers, body }, res);
  return res;
}
const enc = encodeURIComponent;
const JSON_ACCEPT = { accept: 'application/json' };
const UA = { 'user-agent': 'Mozilla/5.0 (iPhone) AuthenticationServices' };

// Start a sign-in through the real login handler; the state key it stored.
async function startSignIn(h, redirect, extra = '') {
  const before = h.keys;
  const res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(redirect)}${extra}`, JSON_ACCEPT);
  if (res.statusCode !== 200 || h.keys !== before + 1) throw new Error(`login for ${redirect} answered ${res.statusCode}`);
  return `state-${h.keys}`;
}
const callbackPath = (key, rest = 'code=ok') => `/api/oauth/callback?${rest}&state=${enc(key)}&iss=${enc(ISS)}`;
const sessionIn = (location) => {
  try { return new URL(location).searchParams.get('session'); } catch { return null; }
};

const NATIVE_ENV = { NATIVE_REDIRECT_URIS: NATIVE, NATIVE_HTTPS_REDIRECTS: `${NATIVE_HTTPS},${NATIVE_HTTPS_OTHER}` };
const native = await load(NATIVE_ENV);

/* ==========================================================================
   1. NATIVE_REDIRECT_URIS: exact strings, nothing else
   ========================================================================== */

await group('isAllowedNativeRedirect: the one listed URI, character for character (§5.15)', () => {
  const { config } = native;
  ok(same(config.allowedNativeRedirects, [NATIVE_HTTPS, NATIVE_HTTPS_OTHER, NATIVE]), 'the allowlist reads both lists');
  ok(config.isAllowedNativeRedirect(NATIVE) === true, NATIVE);
  for (const bad of [
    `${NATIVE}?x=1`,
    `${NATIVE}?signin=n1`, // no nonce can ride it
    `${NATIVE}#f`,
    'app.ethogram://evil/callback',
    'app.ethogram://oauth/other',
    'other.app://oauth/callback',
    'tracker://oauth/callback', // 03's old scheme (C-15)
    `${WEB}/`,
    // forms a URL parser would read as the same address
    'APP.ETHOGRAM://oauth/callback',
    'app.ethogram://OAUTH/callback',
    'app.ethogram://oauth/./callback',
    'app.ethogram://oauth/x/../callback',
    'app.ethogram://oauth/call%62ack',
    `${NATIVE}/`,
    `${NATIVE}?`,
    `${NATIVE}#`,
    ` ${NATIVE}`,
    `${NATIVE} `,
    `${NATIVE}\n`,
    `${NATIVE}\t`,
    'app.ethogram://user@oauth/callback',
    'app.ethogram://oauth:443/callback',
    'app.ethogram://oauth/callback/../callback',
  ]) {
    ok(config.isAllowedNativeRedirect(bad) === false, `refuses ${JSON.stringify(bad)}`);
  }
  for (const odd of [[NATIVE], { toString: () => NATIVE }, null, undefined, '', 0]) {
    ok(config.isAllowedNativeRedirect(odd) === false, `refuses a non-string ${inspect(odd)}`);
  }
  ok(config.isAllowedRedirect(NATIVE) === true, 'isAllowedRedirect takes it');
  ok(config.isAllowedFrontend(NATIVE) === false, 'isAllowedFrontend never does');
});

await group('NATIVE_REDIRECT_URIS entries: only a canonical reverse-DNS private-use URI is used', () => {
  const { parseNativeRedirects } = native.config;
  const parse = (text) => parseNativeRedirects(text).uris;
  ok(same(parse(undefined), []) && same(parse(''), []) && same(parse(' , ,'), []), 'unset or blank: none');
  ok(same(parse(` ${NATIVE} , ${NATIVE}`), [NATIVE]), 'trimmed, a repeat kept once');
  ok(same(parse(`${NATIVE},app.ethogram.dev://oauth/callback`), [NATIVE, 'app.ethogram.dev://oauth/callback']), 'two entries');
  ok(same(parse('app.ethogram:/callback'), ['app.ethogram:/callback']), 'RFC 8252\'s single-slash form is a URI too');
  for (const bad of [
    'https://app.example/cb', 'http://localhost:5173', 'tracker://oauth/callback', 'myapp://cb',
    'javascript://oauth/callback', 'data:text/html,x', 'file:///x', 'blob:https://app.example/x',
    `${NATIVE}?x=1`, `${NATIVE}?`, `${NATIVE}#f`, `${NATIVE}#`, 'app.ethogram://u:p@oauth/callback',
    'app.ethogram://u@oauth/callback', 'App.Ethogram://oauth/callback', 'app.ethogram://oauth/./callback',
    '*', 'not a url', `app.ethogram://oauth/${'x'.repeat(520)}`,
  ]) {
    ok(same(parse(bad), []), `ignores ${JSON.stringify(bad.length > 60 ? `${bad.slice(0, 60)}…` : bad)}`);
  }
  const refused = parseNativeRedirects('App.Ethogram://oauth/callback').refused;
  ok(refused.length === 1 && /canonical form \(write it as app\.ethogram:\/\/oauth\/callback\)/.test(refused[0].problem), 'a non-canonical entry says how to write it');
});

await group('NATIVE_HTTPS_REDIRECTS entries: only a canonical https address on a public domain, with a path', () => {
  const { parseNativeHttpsRedirects } = native.config;
  const parse = (text) => parseNativeHttpsRedirects(text).uris;
  ok(same(parse(undefined), []) && same(parse(''), []), 'unset or blank: none');
  ok(same(parse(` ${NATIVE_HTTPS} , ${NATIVE_HTTPS_OTHER}, ${NATIVE_HTTPS}`), [NATIVE_HTTPS, NATIVE_HTTPS_OTHER]), 'trimmed, two entries, a repeat kept once');
  ok(same(parse(`${NATIVE_HTTPS}/`), [`${NATIVE_HTTPS}/`]), 'a trailing slash is an address of its own');
  for (const bad of [
    NATIVE, 'http://app.example/oauth/native', `${WEB}`, `${WEB}/`, `${NATIVE_HTTPS}?x=1`, `${NATIVE_HTTPS}?`, `${NATIVE_HTTPS}#f`,
    'https://u@app.example/oauth/native', 'https://u:p@app.example/oauth/native', 'https://app.example:8443/oauth/native',
    'https://APP.example/oauth/native', 'https://app.example/oauth/./native', 'https://app.example/oauth/x/../native',
    'https://localhost/oauth/native', 'https://dev.localhost/oauth/native', 'https://app.local/oauth/native',
    'https://127.0.0.1/oauth/native', 'https://[::1]/oauth/native', 'https://intranet/oauth/native',
    'javascript://app.example/x', 'data:text/html,x', `blob:${NATIVE_HTTPS}`, '*', 'not a url', `${WEB}/${'x'.repeat(520)}`,
  ]) {
    ok(same(parse(bad), []), `ignores ${JSON.stringify(bad.length > 60 ? `${bad.slice(0, 60)}…` : bad)}`);
  }
  ok(same(native.config.parseNativeRedirects(NATIVE_HTTPS).uris, []), 'an https address listed as a scheme entry is ignored');
  const refused = parseNativeHttpsRedirects('https://APP.example/oauth/native').refused;
  ok(refused.length === 1 && /canonical form \(write it as https:\/\/app\.example\/oauth\/native\)/.test(refused[0].problem), 'a non-canonical entry says how to write it');
});

await group('nativeRedirectKind: each list\'s own addresses, exactly', async () => {
  const { config } = native;
  ok(config.nativeRedirectKind(NATIVE_HTTPS) === 'https' && config.nativeRedirectKind(NATIVE_HTTPS_OTHER) === 'https', 'the https entries: https');
  ok(config.nativeRedirectKind(NATIVE) === 'scheme', 'the scheme entry: scheme');
  for (const bad of [`${NATIVE_HTTPS}/`, `${NATIVE_HTTPS}?x=1`, `${NATIVE_HTTPS}?signin=n1`, `${NATIVE_HTTPS}#f`, 'https://APP.example/oauth/native', 'http://app.example/oauth/native', 'https://app.example/oauth/Native', `${WEB}/`, `${WEB}/oauth/native2`, null, [NATIVE_HTTPS]]) {
    ok(config.nativeRedirectKind(bad) === null && config.isAllowedNativeRedirect(bad) === false, `not native: ${inspect(bad)}`);
  }
  ok(config.isAllowedRedirect(NATIVE_HTTPS_OTHER) === true && config.isAllowedFrontend(NATIVE_HTTPS_OTHER) === false, 'an https entry on another host is a redirect, never a frontend');
  ok(config.isAllowedRedirect(`${NATIVE_HTTPS_OTHER}?x=1`) === false, 'and nothing else on that host is');
  const swapped = await load({ NATIVE_REDIRECT_URIS: NATIVE_HTTPS_OTHER, NATIVE_HTTPS_REDIRECTS: NATIVE });
  ok(same(swapped.config.allowedNativeRedirects, []), 'each kind listed in the other\'s env: neither is used');
  ok(logs.some((l) => l.includes('NATIVE_HTTPS_REDIRECTS: ignoring "app.ethogram://oauth/callback"')) && logs.some((l) => l.includes(`NATIVE_REDIRECT_URIS: ignoring "${NATIVE_HTTPS_OTHER}"`)), 'and both are warned about, by their env');
  const httpsOnly = await load({ NATIVE_HTTPS_REDIRECTS: NATIVE_HTTPS_OTHER });
  ok(same(httpsOnly.config.allowedNativeRedirects, [NATIVE_HTTPS_OTHER]) && httpsOnly.config.isAllowedNativeRedirect(NATIVE) === false, 'the https kind alone: no custom scheme at all');
  const before = logs.length;
  await load({ NATIVE_REDIRECT_URIS: NATIVE });
  ok(logs.slice(before).some((l) => l.includes('NATIVE_REDIRECT_URIS: any app on a device can claim a custom scheme')), 'a custom scheme set: warned at start');
});

await group('a misconfigured NATIVE_REDIRECT_URIS widens nothing', async () => {
  const h = await load({ NATIVE_REDIRECT_URIS: `${WEB}/,*,tracker://x,${NATIVE}?a=1,${NATIVE}` });
  ok(same(h.config.allowedNativeRedirects, [NATIVE]), 'only the well-formed entry is kept');
  ok(h.config.isAllowedNativeRedirect(`${WEB}/`) === false, 'a web URL listed there is not a native redirect');
  ok(h.config.isAllowedNativeRedirect(`${NATIVE}?a=1`) === false, 'nor one with a query');
  ok(h.config.isAllowedNativeRedirect('tracker://x') === false, 'nor a scheme without a dot');
  ok(logs.some((l) => l.includes('NATIVE_REDIRECT_URIS: ignoring "*"')), 'each ignored entry is warned about');
  const unset = await load({});
  ok(same(unset.config.allowedNativeRedirects, []) && unset.config.isAllowedNativeRedirect(NATIVE) === false, 'unset: no native redirect at all');
});

await group('the client metadata is unchanged: the account\'s server only ever redirects to the BFF', () => {
  const m = native.config.clientMetadataWith([]);
  ok(same(m.redirect_uris, ['https://backend.example/oauth/callback']), 'redirect_uris is the https callback alone');
  ok(m.application_type === 'web', 'still a web (confidential) client');
  ok(!JSON.stringify(m).includes('app.ethogram://') && !JSON.stringify(m).includes('/oauth/native'), 'no native address anywhere in it');
});

/* ==========================================================================
   2. isAllowedFrontend: the opaque-origin guard
   ========================================================================== */

await group('isAllowedFrontend: an opaque origin never matches (§5.15)', async () => {
  const { config } = native;
  for (const u of [NATIVE, 'tracker://oauth/callback', 'data:text/html,hi', 'file:///etc/passwd', 'javascript:alert(1)', 'about:blank', 'blob:null/1234']) {
    ok(config.isAllowedFrontend(u) === false, `refuses ${u}`);
  }
  ok(config.isAllowedFrontend(`blob:${WEB}/1234`) === false, 'a blob: URL carrying the frontend\'s origin is not the frontend');
  ok(config.isAllowedRedirect(`${WEB}/s?x`) === true, 'isAllowedRedirect("https://app.example/s?x")');
  ok(config.isAllowedRedirect(`${WEB}/profile/x?tab=1&signin=0123`) === true, 'the web\'s nonce on its redirect');
  ok(config.isAllowedFrontend('HTTPS://APP.EXAMPLE/x') === true, 'the same origin in capitals, as before');
  for (const u of ['https://app.example.evil.test/', 'https://app.example@evil.test/', 'http://app.example/', 'https://app.example:8443/', '//app.example/x', '/profile', '']) {
    ok(config.isAllowedFrontend(u) === false, `refuses ${JSON.stringify(u)}`);
  }

  const opaque = await load({ FRONTEND_URL: 'tracker://x' });
  for (const u of ['tracker://x', 'tracker://y', 'other://z', NATIVE, 'data:text/html,x']) {
    ok(opaque.config.isAllowedFrontend(u) === false, `FRONTEND_URL=tracker://x still refuses ${u}`);
  }
  const misset = await load({ FRONTEND_URL: NATIVE });
  ok(misset.config.isAllowedRedirect(NATIVE) === false, 'FRONTEND_URL set to the native URI does not make it a redirect');

  const web = await load({});
  const sample = [`${WEB}/`, `${WEB}/s?x`, `${WEB}/profile/x?tab=1&signin=0123`, NATIVE, NATIVE_HTTPS, NATIVE_HTTPS_OTHER, 'https://evil.test/', `blob:${WEB}/x`, 'nope'];
  ok(sample.every((u) => web.config.isAllowedRedirect(u) === web.config.isAllowedFrontend(u)), 'both lists unset: isAllowedRedirect is isAllowedFrontend');
});

/* ==========================================================================
   3. GET /oauth/login
   ========================================================================== */

await group('login: the native redirect is carried through state, the web\'s as before (§5.15)', async () => {
  const h = native;
  h.authorizeCalls.length = 0;
  let res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}`, JSON_ACCEPT);
  ok(res.statusCode === 200 && res.body?.success === true && res.body.handle === 'alice.test', `redirect_uri=${NATIVE} → 200 (got ${res.statusCode})`);
  ok(typeof res.body?.authUrl === 'string' && res.body.authUrl.startsWith(`${ISS}/oauth/authorize?`), '{ authUrl } for Accept: application/json');
  ok(same(Object.keys(res.body || {}), ['success', 'authUrl', 'handle', 'message']), 'the same body as the web\'s');
  let call = h.authorizeCalls.at(-1);
  const state = JSON.parse(call.options.state);
  ok(same(Object.keys(state), ['redirect_uri', 'timestamp']) && state.redirect_uri === NATIVE && typeof state.timestamp === 'number', 'state is { redirect_uri, timestamp }, as the web\'s');
  ok(call.options.prompt === 'consent', 'the account\'s server is asked for its consent page');
  ok(call.options.scope === h.config.OAUTH_SCOPE, 'the base scope');

  res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}&prompt=none&display=popup&login_hint=bob.test&redirect=https%3A%2F%2Fevil.test`, JSON_ACCEPT);
  call = h.authorizeCalls.at(-1);
  ok(res.statusCode === 200 && same(Object.keys(call.options).sort(), ['prompt', 'scope', 'state']) && call.options.prompt === 'consent', 'a native sign-in passes no other param on (no prompt=none)');

  res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_url=${enc(NATIVE)}`, JSON_ACCEPT);
  ok(res.statusCode === 200 && JSON.parse(h.authorizeCalls.at(-1).options.state).redirect_uri === NATIVE, 'redirect_url works the same');

  res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}`);
  ok(res.statusCode === 307 && res.headers.location?.startsWith(`${ISS}/oauth/authorize?`), 'without Accept: application/json, a redirect to the authorization URL');

  const web = `${WEB}/profile/x?tab=1&signin=n1`;
  res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(web)}&display=page`, JSON_ACCEPT);
  call = h.authorizeCalls.at(-1);
  ok(res.statusCode === 200 && JSON.parse(call.options.state).redirect_uri === web, 'the web\'s redirect, nonce and all, rides state');
  ok(same(Object.keys(call.options).sort(), ['display', 'scope', 'state']) && call.options.display === 'page' && !('prompt' in call.options), 'the web\'s other params still pass on, and no prompt is added');

  res = await get(h.login, '/api/oauth/login?handle=alice.test', JSON_ACCEPT);
  ok(res.statusCode === 200 && JSON.parse(h.authorizeCalls.at(-1).options.state).redirect_uri === WEB, 'no redirect: FRONTEND_URL');
});

await group('login, a claimed https address: nothing else passed on, no consent asked for (SEC-1)', async () => {
  const h = native;
  const resolves = h.resolves.length;
  for (const target of [NATIVE_HTTPS, NATIVE_HTTPS_OTHER]) {
    const res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(target)}&prompt=none&display=popup&login_hint=bob.test`, JSON_ACCEPT);
    const call = h.authorizeCalls.at(-1);
    ok(res.statusCode === 200 && res.body?.success === true, `redirect_uri=${target} → 200 (got ${res.statusCode})`);
    ok(JSON.parse(call.options.state).redirect_uri === target, 'state names the exact address');
    ok(same(Object.keys(call.options).sort(), ['scope', 'state']), `no param passed on, no prompt (${Object.keys(call.options)})`);
  }
  h.promptValues = ['none', 'login'];
  const res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE_HTTPS)}`, JSON_ACCEPT);
  h.promptValues = REFERENCE_PROMPTS;
  ok(res.statusCode === 200, 'an account whose server lists no consent prompt still signs in this way');
  ok(h.resolves.length === resolves, 'and its server\'s metadata is never asked for here');
  const variant = `${NATIVE_HTTPS}?x=1`;
  const web = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(variant)}&display=page`, JSON_ACCEPT);
  const call = h.authorizeCalls.at(-1);
  ok(web.statusCode === 200 && call.options.display === 'page' && !('prompt' in call.options), 'any other address on the frontend\'s origin is the web\'s, as before');
});

await group('login, a custom scheme: refused unless the account\'s server can show its consent page (SEC-1)', async () => {
  const h = native;
  let resolves = h.resolves.length;
  let res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}`, JSON_ACCEPT);
  ok(res.statusCode === 200 && h.authorizeCalls.at(-1).options.prompt === 'consent', 'the reference server\'s list → 200, prompt=consent');
  ok(same(h.resolves.slice(resolves), ['alice.test']), 'its server\'s metadata was read for the handle');

  for (const [values, what] of [[['none', 'login', 'select_account'], 'a list without consent'], [[], 'an empty list'], [null, 'no prompt_values_supported at all']]) {
    const before = h.authorizeCalls.length;
    const rows = h.mem.rows.size;
    h.promptValues = values;
    res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}`, JSON_ACCEPT);
    h.promptValues = REFERENCE_PROMPTS;
    ok(res.statusCode === 400 && same(res.body, NO_CONSENT), `${what} → 400 NATIVE_CONSENT_UNSUPPORTED (got ${res.statusCode} ${JSON.stringify(res.body)})`);
    ok(h.authorizeCalls.length === before && h.mem.rows.size === rows, `${what}: no sign-in started, no state stored`);
  }

  h.promptValues = ['none', 'login'];
  res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}`);
  ok(res.statusCode === 400 && res.body?.code === 'NATIVE_CONSENT_UNSUPPORTED' && !res.headers.location, 'without Accept: application/json too: a 400, never a redirect');
  resolves = h.resolves.length;
  res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(`${WEB}/profile/x?signin=n1`)}`, JSON_ACCEPT);
  ok(res.statusCode === 200 && h.resolves.length === resolves, 'a web sign-in never asks, whatever the server lists');
  h.promptValues = REFERENCE_PROMPTS;

  const before = h.authorizeCalls.length;
  h.resolveFails = true;
  res = await get(h.login, `/api/oauth/login?handle=nobody.test&redirect_uri=${enc(NATIVE)}`, JSON_ACCEPT);
  h.resolveFails = false;
  ok(res.statusCode === 500 && res.body?.success === false && h.authorizeCalls.length === before, 'the server can\'t be resolved: a 500, no sign-in started (fails closed)');

  const realWrapper = native.oauthClient.promptValuesFor.toString();
  ok(/oauthResolver\.resolve\(handle\)/.test(realWrapper) && /prompt_values_supported/.test(realWrapper), 'the wrapper reads the library\'s resolved metadata (the authorize after it reuses its cache)');
});

await group('login: anything but an exact allowed address is a 400, before the account\'s server is asked', async () => {
  const h = native;
  const before = h.authorizeCalls.length;
  for (const bad of ['evil://x', `${NATIVE}?signin=n1`, `${NATIVE}#f`, 'tracker://oauth/callback', 'APP.ETHOGRAM://oauth/callback', 'data:text/html,x', `blob:${WEB}/x`, 'https://evil.test/']) {
    const res = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(bad)}`, JSON_ACCEPT);
    ok(res.statusCode === 400 && same(res.body, { success: false, error: INVALID_REDIRECT }), `redirect_uri=${bad} → 400`);
  }
  const twice = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}&redirect_uri=${enc(NATIVE)}`, JSON_ACCEPT);
  ok(twice.statusCode === 400, 'redirect_uri given twice (an array) is no native redirect');
  ok(h.authorizeCalls.length === before, 'none of them started a sign-in');

  const web = await load({});
  const res = await get(web.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(NATIVE)}`, JSON_ACCEPT);
  ok(res.statusCode === 400 && same(res.body, { success: false, error: INVALID_REDIRECT }), 'NATIVE_REDIRECT_URIS unset: the native redirect is a 400, as before');
});

/* ==========================================================================
   4. GET /oauth/callback: the web's answers, pinned
   ========================================================================== */

await group('callback, NATIVE_REDIRECT_URIS unset: an error goes back to the page the sign-in began on', async () => {
  const h = await load({});
  let res = await get(h.callback, '/api/oauth/callback?error=access_denied&error_description=User%20denied%20it&state=abc', UA);
  ok(res.statusCode === 307 && res.headers.location === `${WEB}/?error=User+denied+it`, `a denial → ${res.headers.location}`);
  ok(h.recalls === 0, 'a denial never waits on the replay notes');

  const key = await startSignIn(h, `${WEB}/profile/x?signin=n1`);
  res = await get(h.callback, callbackPath(key, 'error=access_denied&error_description=Denied'), UA);
  ok(res.headers.location === `${WEB}/profile/x?signin=n1&error=Denied`, `a denial of a sign-in from a shared page → that page (got ${res.headers.location})`);
  ok(!h.mem.rows.has(key), 'and its state row is spent');
  ok(h.recalls === 0, 'without the replay wait');

  const k2 = await startSignIn(h, `${WEB}/`);
  res = await get(h.callback, callbackPath(k2, 'code=boom'), UA);
  ok(res.headers.location === `${WEB}/?error=Authentication+failed%3A+boom%2C+a%2C+b`, `a failed exchange → ${res.headers.location}`);
  const group = await startSignIn(h, `${WEB}/friends/groups?group=walkers&signin=n2`);
  res = await get(h.callback, callbackPath(group, 'code=boom'), UA);
  ok(res.headers.location === `${WEB}/friends/groups?group=walkers&signin=n2&error=Authentication+failed%3A+boom%2C+a%2C+b`, `one from a deep link, its query kept → ${res.headers.location}`);

  res = await get(h.callback, callbackPath('never-issued'), UA);
  ok(res.headers.location === `${WEB}/?error=${EXPIRED_Q}`, `an unknown state → ${res.headers.location}`);
  // A state naming an address that isn't ours (the allowed list since changed).
  await h.mem.set('elsewhere', { iss: ISS, dpopJwk: DPOP, authMethod: { method: 'none' }, verifier: 'v', appState: JSON.stringify({ redirect_uri: 'https://evil.test/x', timestamp: 1 }) });
  res = await get(h.callback, callbackPath('elsewhere', 'error=access_denied'), UA);
  ok(res.headers.location === `${WEB}/?error=access_denied`, `an address that isn't ours → the root (got ${res.headers.location})`);

  // A state naming the native URI (signed in while it was allowed, the env
  // since cleared): refused, so the session goes to the web's root.
  const k3 = 'native-then-unset';
  await h.mem.set(k3, { iss: ISS, dpopJwk: DPOP, authMethod: { method: 'none' }, verifier: 'v', appState: JSON.stringify({ redirect_uri: NATIVE, timestamp: 1 }) });
  res = await get(h.callback, callbackPath(k3), UA);
  ok(new RegExp(`^${WEB}/\\?session=[0-9a-f]{64}&did=${DID_Q}$`).test(res.headers.location), `a native appState → ${res.headers.location?.replace(/session=[0-9a-f]+/, 'session=…')}`);
});

/* ==========================================================================
   4b. The permission set (D-33): refused, or left unread, asked word by word
   ========================================================================== */

await group('the permission set: a server that refuses it, or hands it back unread, is asked word by word', async () => {
  const h = await load({ NATIVE_REDIRECT_URIS: NATIVE });
  const S = require(join(BACKEND, 'lib/scopes.js'));
  const plain = S.baseScopeTokens({ plain: true }).join(' ');
  const ask = h.oauthClient.generateLoginUrl;
  const last = () => h.authorizeCalls.at(-1);

  await startSignIn(h, `${WEB}/`);
  ok(last().options.scope === h.config.OAUTH_SCOPE && last().options.scope.includes(S.APP_SET_SCOPE), 'asked with the set first');

  const tried = [];
  h.oauthClient.generateLoginUrl = async (handle, options) => {
    tried.push(options.scope);
    if (options.scope.includes('include:')) throw Object.assign(new Error('Could not resolve Lexicon'), { refused: true });
    return ask(handle, options);
  };
  await startSignIn(h, `${WEB}/`);
  ok(same(tried, [h.config.OAUTH_SCOPE, plain]), 'refused: asked again, our collections one by one');
  h.oauthClient.generateLoginUrl = async () => { throw new Error('Failed to resolve identity'); };
  const down = await get(h.login, `/api/oauth/login?handle=alice.test&redirect_uri=${enc(`${WEB}/`)}`, JSON_ACCEPT);
  ok(down.statusCode >= 400, 'any other failure is still a failure');
  h.oauthClient.generateLoginUrl = ask;

  // Left unread: the token holds the word, and no collection of ours.
  h.oauthClient.grantedScope = async () => h.config.OAUTH_SCOPE;
  const web = `${WEB}/profile/x?signin=n1`;
  const minted = h.tokens.length;
  let res = await get(h.callback, callbackPath(await startSignIn(h, web)), UA);
  ok(res.headers.location.startsWith(`${ISS}/oauth/authorize?`) && h.tokens.length === minted, 'back to the server, with no session made');
  ok(last().handle === ALICE && last().options.scope === plain && !('prompt' in last().options), 'by its DID, in the plain form');
  ok(JSON.parse(last().options.state).redirect_uri === web && JSON.parse(last().options.state).plain === true, 'the way back kept');
  res = await get(h.callback, callbackPath(`state-${h.keys}`), UA);
  ok(res.headers.location === `${web}&session=${h.tokens.at(-1)}&did=${DID_Q}`, 'once: unread again, it signs in all the same');

  res = await get(h.callback, callbackPath(await startSignIn(h, NATIVE)), UA);
  ok(res.headers.location.startsWith(ISS) && last().options.prompt === 'consent', 'a scheme sign-in asks for the consent page again');

  h.oauthClient.grantedScope = async () => plain;
  const calls = h.authorizeCalls.length;
  res = await get(h.callback, callbackPath(await startSignIn(h, web)), UA);
  ok(h.authorizeCalls.length === calls + 1 && res.headers.location.startsWith(`${web}&session=`), 'spelled out in the token: signed in at once');
});

/* ==========================================================================
   5. GET /oauth/callback: the native app's answers
   ========================================================================== */

await group('callback success: the session goes to the exact native URI (§5.15)', async () => {
  const h = native;
  const key = await startSignIn(h, NATIVE);
  const res = await get(h.callback, callbackPath(key), UA);
  const token = h.tokens.at(-1);
  ok(res.statusCode === 307 && res.headers.location === `${NATIVE}?session=${token}&did=${DID_Q}`, `→ ${res.headers.location?.replace(token, '<token>')}`);
  ok(/^[0-9a-f]{64}$/.test(token), 'the token is 64 hex');
  ok(!h.mem.rows.has(key), 'the state row is spent');

  const web = `${WEB}/profile/x?signin=n1`;
  const wk = await startSignIn(h, web);
  const wres = await get(h.callback, callbackPath(wk), UA);
  ok(wres.headers.location === `${web}&session=${h.tokens.at(-1)}&did=${DID_Q}`, 'a web sign-in keeps its nonce and gains session and did, as before');
});

await group('callback replay: the same callback again lands the same, native included (§5.15)', async () => {
  const h = native;
  const key = await startSignIn(h, NATIVE);
  const first = await get(h.callback, callbackPath(key), UA);
  const minted = h.tokens.length;
  const recallsBefore = h.recalls;
  const again = await get(h.callback, callbackPath(key), UA);
  ok(again.headers.location === first.headers.location, 'the same user agent within 5 minutes → the same native Location');
  ok(h.tokens.length === minted && h.recalls === recallsBefore + 1, 'from the replay note, no second session');
  const other = await get(h.callback, callbackPath(key), { 'user-agent': 'curl/8' });
  ok(other.headers.location === `${WEB}/?error=${EXPIRED_Q}`, 'another user agent is not replayed: the expired-link error, at the web\'s root');
});

await group('callback denial: a native sign-in\'s error goes back to the app, at once (§5.15)', async () => {
  const h = native;
  let key = await startSignIn(h, NATIVE);
  const recalls = h.recalls;
  const minted = h.tokens.length;
  const started = Date.now();
  let res = await get(h.callback, callbackPath(key, 'error=access_denied&error_description=Denied'), UA);
  ok(res.statusCode === 307 && res.headers.location === `${NATIVE}?error=Denied`, `→ ${res.headers.location}`);
  ok(h.recalls === recalls && Date.now() - started < 1000, 'without the replay wait');
  ok(!h.mem.rows.has(key), 'the library spent the state row');
  ok(h.tokens.length === minted, 'no session was made');

  key = await startSignIn(h, NATIVE);
  res = await get(h.callback, callbackPath(key, 'error=access_denied'), UA);
  ok(res.headers.location === `${NATIVE}?error=access_denied`, 'no error_description → the error code');

  key = await startSignIn(h, `${WEB}/profile/x?signin=n1`);
  res = await get(h.callback, callbackPath(key, 'error=access_denied&error_description=Denied'), UA);
  ok(res.headers.location === `${WEB}/profile/x?signin=n1&error=Denied`, `a web sign-in's denial → the page it began on (got ${res.headers.location})`);

  res = await get(h.callback, callbackPath('expired-or-spent', 'error=access_denied&error_description=Denied'), UA);
  ok(res.headers.location === `${WEB}/?error=Denied`, 'a denial whose state is gone → the root: nothing says it was native');

  res = await get(h.callback, '/api/oauth/callback?error=access_denied&error_description=Denied&state=%7B%22redirect_uri%22%3A%22app.ethogram%3A%2F%2Foauth%2Fcallback%22%7D', UA);
  ok(res.headers.location === `${WEB}/?error=Denied`, 'a state param written as our JSON is not our state: the root');
  ok(h.recalls === recalls, 'no denial waited');
});

await group('callback failures after the state was read: back to the app, never with a session', async () => {
  const h = native;
  let key = await startSignIn(h, NATIVE);
  let res = await get(h.callback, callbackPath(key, 'code=boom'), UA);
  ok(res.headers.location === `${NATIVE}?error=Authentication+failed%3A+boom%2C+a%2C+b`, `a failed exchange → ${res.headers.location}`);

  key = await startSignIn(h, NATIVE);
  h.failSessionCreate = true;
  res = await get(h.callback, callbackPath(key), UA);
  h.failSessionCreate = false;
  ok(res.headers.location === `${NATIVE}?error=Supabase+client+not+available`, `the session couldn't be kept → ${res.headers.location}`);

  res = await get(h.callback, callbackPath('never-issued'), UA);
  ok(res.headers.location === `${WEB}/?error=${EXPIRED_Q}`, 'an unknown state → the expired-link error at the root (§5.15)');
});

await group('callback, a claimed https address: the session, a denial and a failure go there exactly', async () => {
  const h = native;
  let key = await startSignIn(h, NATIVE_HTTPS);
  let res = await get(h.callback, callbackPath(key), UA);
  const token = h.tokens.at(-1);
  ok(res.statusCode === 307 && res.headers.location === `${NATIVE_HTTPS}?session=${token}&did=${DID_Q}`, `→ ${res.headers.location?.replace(token, '<token>')}`);
  const again = await get(h.callback, callbackPath(key), UA);
  ok(again.headers.location === res.headers.location, 'a repeat is replayed to the same address');

  key = await startSignIn(h, NATIVE_HTTPS_OTHER);
  res = await get(h.callback, callbackPath(key), UA);
  ok(res.headers.location === `${NATIVE_HTTPS_OTHER}?session=${h.tokens.at(-1)}&did=${DID_Q}`, 'another host\'s entry: there');

  key = await startSignIn(h, NATIVE_HTTPS);
  res = await get(h.callback, callbackPath(key, 'error=access_denied&error_description=Denied'), UA);
  ok(res.headers.location === `${NATIVE_HTTPS}?error=Denied`, `a denial → ${res.headers.location}`);
  key = await startSignIn(h, NATIVE_HTTPS_OTHER);
  res = await get(h.callback, callbackPath(key, 'code=boom'), UA);
  ok(res.headers.location === `${NATIVE_HTTPS_OTHER}?error=Authentication+failed%3A+boom%2C+a%2C+b`, `a failed exchange → ${res.headers.location}`);

  const httpsOnly = await load({ NATIVE_HTTPS_REDIRECTS: NATIVE_HTTPS_OTHER });
  key = await startSignIn(httpsOnly, NATIVE_HTTPS_OTHER);
  res = await get(httpsOnly.callback, callbackPath(key, 'error=access_denied&error_description=Denied'), UA);
  ok(res.headers.location === `${NATIVE_HTTPS_OTHER}?error=Denied`, 'with the https kind alone, a denial still goes back to the app');
});

/* ==========================================================================
   6. POST /oauth/step-up
   ========================================================================== */

await group('step-up: the native app can ask for more, and the new session comes back to it', async () => {
  const h = native;
  const auth = { authorization: 'Bearer good-token' };
  let res = await post(h.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: NATIVE }, auth);
  ok(res.statusCode === 200 && res.body?.success === true && typeof res.body.authUrl === 'string', `redirect_uri=${NATIVE} → 200 (got ${res.statusCode} ${JSON.stringify(res.body)})`);
  const call = h.authorizeCalls.at(-1);
  const state = JSON.parse(call.options.state);
  ok(state.redirect_uri === NATIVE && state.expect_did === ALICE, 'state names the native URI and the account');
  ok(!('prompt' in call.options), 'a step-up adds no prompt (it needs the session already)');

  const key = `state-${h.keys}`;
  let back = await get(h.callback, callbackPath(key), UA);
  ok(back.headers.location === `${NATIVE}?session=${h.tokens.at(-1)}&did=${DID_Q}`, 'the callback hands the new session to the app');

  res = await post(h.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: NATIVE }, auth);
  h.returnAs = 'did:plc:bob';
  const minted = h.tokens.length;
  back = await get(h.callback, callbackPath(`state-${h.keys}`), UA);
  h.returnAs = null;
  ok(back.headers.location === `${NATIVE}?error=You+signed+in+as+a+different+account.+Nothing+changed%3B+try+again+with+the+account+you+use+here.`, 'another account coming back → the app, with the error');
  ok(h.tokens.length === minted, 'and no session for it');

  res = await post(h.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: NATIVE_HTTPS_OTHER }, auth);
  back = await get(h.callback, callbackPath(`state-${h.keys}`), UA);
  ok(res.statusCode === 200 && back.headers.location === `${NATIVE_HTTPS_OTHER}?session=${h.tokens.at(-1)}&did=${DID_Q}`, 'a step-up to the claimed https address comes back there');

  for (const bad of ['evil.app://oauth/callback', `${NATIVE}?x=1`, 'tracker://oauth/callback', `${NATIVE_HTTPS_OTHER}?x=1`]) {
    res = await post(h.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: bad }, auth);
    ok(res.statusCode === 400 && res.body?.code === 'BAD_REDIRECT', `redirect_uri=${bad} → 400 BAD_REDIRECT`);
  }
  res = await post(h.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: NATIVE }, { authorization: 'Bearer nope' });
  ok(res.statusCode === 401, 'no session, no step-up');

  const web = await load({});
  res = await post(web.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: NATIVE }, auth);
  ok(res.statusCode === 400 && res.body?.code === 'BAD_REDIRECT', 'NATIVE_REDIRECT_URIS unset: refused, as before');
  res = await post(web.stepUp, '/api/oauth/step-up', { collections: ['app.ethogram.number'], redirect_uri: `${WEB}/trackers?signin=n1` }, auth);
  ok(res.statusCode === 200, 'the web\'s step-up is unchanged');
});

/* ==========================================================================
   7. The library behaviour this relies on, and where tokens go
   ========================================================================== */

await group('@atproto/oauth-client: a denial throws our state back, an unknown state none', async () => {
  const h = native;
  const appState = JSON.stringify({ redirect_uri: NATIVE, timestamp: 1 });
  await h.mem.set('lib-1', { iss: ISS, dpopJwk: DPOP, authMethod: { method: 'none' }, verifier: 'v', appState });
  let err = null;
  try { await h.library.callback(new URLSearchParams(`error=access_denied&error_description=Denied&state=lib-1&iss=${enc(ISS)}`)); } catch (e) { err = e; }
  ok(err instanceof OAuthCallbackError && err.state === appState && err.message === 'Denied', 'OAuthCallbackError with state = appState, message = error_description');
  ok(!h.mem.rows.has('lib-1'), 'the row is deleted first');
  err = null;
  try { await h.library.callback(new URLSearchParams('error=access_denied&state=lib-1')); } catch (e) { err = e; }
  ok(err && err.state === undefined && /Unknown authorization session/.test(err.message), 'a spent or unknown state: no state');

  await h.mem.set('lib-2', { iss: ISS, dpopJwk: DPOP, authMethod: { method: 'none' }, verifier: 'v', appState });
  err = null;
  try { await h.oauthClient.handleCallback(new URLSearchParams('error=access_denied&error_description=Denied&state=lib-2')); } catch (e) { err = e; }
  ok(err && err.message === 'Authentication failed: Denied' && err.appState === appState, 'the wrapper keeps it as appState');
});

// Every kind of answer once more, under one rule: a session only at an
// allowed address and never beside an error; an error never with a session.
await group('every Location: a session only at an allowed address, never beside an error', async () => {
  const h = await load(NATIVE_ENV);
  const answers = [];
  const k1 = await startSignIn(h, NATIVE);
  answers.push(await get(h.callback, callbackPath(k1), UA));
  answers.push(await get(h.callback, callbackPath(k1), UA));
  const k2 = await startSignIn(h, NATIVE);
  answers.push(await get(h.callback, callbackPath(k2, 'error=access_denied'), UA));
  const k3 = await startSignIn(h, NATIVE);
  answers.push(await get(h.callback, callbackPath(k3, 'code=boom'), UA));
  answers.push(await get(h.callback, callbackPath('nope'), UA));
  const k4 = await startSignIn(h, `${WEB}/x?signin=n1`);
  answers.push(await get(h.callback, callbackPath(k4), UA));
  for (const target of [NATIVE_HTTPS, NATIVE_HTTPS_OTHER]) {
    const k = await startSignIn(h, target);
    answers.push(await get(h.callback, callbackPath(k), UA));
    answers.push(await get(h.callback, callbackPath(k), UA));
    const d = await startSignIn(h, target);
    answers.push(await get(h.callback, callbackPath(d, 'error=access_denied'), UA));
  }
  for (const res of answers) {
    const loc = res.headers.location;
    const u = new URL(loc);
    const session = sessionIn(loc);
    const bare = `${u.protocol}//${u.host}${u.pathname}`;
    if (session) {
      ok(!u.searchParams.has('error'), `${bare}: a session never rides with an error`);
      ok(bare === NATIVE || bare === NATIVE_HTTPS_OTHER || u.origin === WEB, `${bare}: a session only at a native address or the frontend`);
      ok(u.origin !== 'https://login.example' || loc.startsWith(`${NATIVE_HTTPS_OTHER}?`), `${bare}: on the https entry's host, only that address`);
    } else {
      ok(u.searchParams.has('error'), `${bare}: no session means an error`);
    }
  }
});

// The library reaches the hosts an account names through lib/hosts.js.
await group('@atproto/oauth-client: an account\'s host and its server, by lib/hosts.js alone', async () => {
  const key = { ...(await JoseKey.generate(['ES256'], 'k1')).privateJwk, kid: 'k1' };
  const h = await load({ OAUTH_PRIVATE_KEY_1: JSON.stringify(key) });
  ok(h.built instanceof NodeOAuthClient, 'the wrapper builds the real client');

  let met = 0;
  const inside = net.createServer((s) => { met++; s.destroy(); });
  await new Promise((done) => { inside.listen(0, '127.0.0.1', done); });
  const { port } = inside.address();
  const real = { lookup: dns.lookup, fetch: globalThis.fetch };
  const names = [];
  // No name is found, but one that leads here.
  dns.lookup = (name, options, done) => { names.push(name); setImmediate(() => (name === 'inside.example' ? done(null, [{ address: '127.0.0.1', family: 4 }]) : done(new Error('ENOTFOUND')))); };
  globalThis.fetch = async () => { throw new TypeError('fetch failed'); };
  try {
    for (const input of [`https://127.0.0.1:${port}`, `https://localhost:${port}`, `https://inside.example:${port}`, `did:web:127.0.0.1%3A${port}`, `did:web:localhost%3A${port}`, 'did:web:inside.example', 'inside.example']) {
      let err = null;
      try { await h.built.authorize(input, { scope: 'atproto', signal: AbortSignal.timeout(5000) }); } catch (e) { err = e; }
      ok(err && err.name !== 'TimeoutError', `${input}: no sign-in`);
    }
    ok(met === 0, `none of them was asked (${met})`);
    ok(names.includes('dns.google') && names.includes('inside.example'), `a handle's domain is looked up (${[...new Set(names)]})`);
  } finally {
    dns.lookup = real.lookup;
    globalThis.fetch = real.fetch;
    inside.close();
  }

  // Signed in: the library's own requests, over it.
  const seen = [];
  const pds = http.createServer(async (req, res) => {
    const parts = [];
    for await (const p of req) parts.push(p);
    const proof = JSON.parse(Buffer.from(String(req.headers.dpop).split('.')[1] || '', 'base64url').toString() || '{}');
    seen.push({ method: req.method, url: req.url, auth: req.headers.authorization, nonce: proof.nonce, htm: proof.htm, bytes: Buffer.concat(parts).length, type: req.headers['content-type'] });
    res.setHeader('content-type', 'application/json');
    res.setHeader('dpop-nonce', 'n1');
    if (!proof.nonce) return res.writeHead(401, { 'www-authenticate': 'DPoP error="use_dpop_nonce"' }).end('{"error":"use_dpop_nonce"}');
    if (req.url.endsWith('uploadBlob')) return res.end(JSON.stringify({ blob: { $type: 'blob', ref: { $link: 'bafyreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5kpqcsgz7soitae' }, mimeType: 'image/jpeg', size: 3 } }));
    return res.end(req.method === 'GET' ? '{"records":[]}' : JSON.stringify({ uri: `at://${ALICE}/a.b.c/x`, cid: 'bafyreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5kpqcsgz7soitae' }));
  });
  await new Promise((done) => { pds.listen(0, '127.0.0.1', done); });
  const origin = `http://127.0.0.1:${pds.address().port}`;
  process.env.PRIVATE_HOST_ORIGINS = origin;
  try {
    const nonces = new Map();
    const server = {
      dpopKey: await JoseKey.generate(['ES256']),
      serverMetadata: { dpop_signing_alg_values_supported: ['ES256'] },
      dpopNonces: { get: async (k) => nonces.get(k), set: async (k, v) => { nonces.set(k, v); } },
      runtime: { sha256: async (v) => createHash('sha256').update(v).digest('base64url') },
    };
    const session = new OAuthSession(server, ALICE, { getSession: async () => ({ tokenSet: { aud: origin, token_type: 'DPoP', access_token: 'at' } }) }, h.built.fetch);
    const agent = new Agent(session);
    ok(same((await agent.com.atproto.repo.listRecords({ repo: ALICE, collection: 'a.b.c' })).data, { records: [] }), 'a read');
    ok((await agent.com.atproto.repo.putRecord({ repo: ALICE, collection: 'a.b.c', rkey: 'x', record: { text: 'día' } })).data.uri === `at://${ALICE}/a.b.c/x`, 'a write');
    ok((await agent.uploadBlob(new Uint8Array(900_000), { encoding: 'image/jpeg' })).data.blob.size === 3, 'a picture');
    ok(seen.length === 4 && !seen[0].nonce && seen.slice(1).every((r) => r.nonce === 'n1' && r.auth === 'DPoP at' && r.htm === r.method), `its proof, asked again with the host's nonce (${seen.length})`);
    ok(seen[3].bytes === 900_000 && seen[3].type === 'image/jpeg', 'the picture whole');
  } finally {
    delete process.env.PRIVATE_HOST_ORIGINS;
    pds.closeAllConnections();
    pds.close();
  }
});

await group('no session token reaches a log', () => {
  ok(MINTED.length >= 6, `sessions were made (${MINTED.length})`);
  const leaked = MINTED.filter((t) => logs.some((l) => l.includes(t)));
  ok(leaked.length === 0, `none of them in ${logs.length} log lines (${leaked.length} leaked)`);
});

say(`\n${checks - failures}/${checks} checks passed${failures ? `, ${failures} failed` : ''}`);
process.exit(failures ? 1 : 0);
