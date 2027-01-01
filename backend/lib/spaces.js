/**
 * atproto Spaces (permissioned data, proposal 0016) support for the BFF.
 *
 * Two jobs live here:
 *
 *  1. `rawXrpc`: call a `com.atproto.space.*` / `com.atproto.memberspace.*`
 *     method as the signed-in user. The pinned @atproto/api predates Spaces, so
 *     there is no generated Agent method; the OAuth session's own fetch handler
 *     already attaches the DPoP-bound access token and resolves the user's PDS,
 *     which is everything those calls need. This keeps the production auth path
 *     off the spaces SDK snapshot.
 *
 *  2. The read side of a SHARED space. Reading another member's space repo
 *     needs a *space credential*: the space host (the authority's PDS) mints
 *     one in exchange for a delegation token from the reader's PDS, bound to a
 *     P-256 key the caller holds (`cnf.kid`, a did:key). Every request then
 *     carries an HTTP Message Signature (RFC 9421) made with that key over the
 *     credential and its audience. That key has to live somewhere
 *     confidential, which is the backend, not the browser. So the frontend asks
 *     us for an assembled view and we do the flow:
 *
 *       getDelegationToken (user's PDS, OAuth)
 *         -> authorizeSpaceSync (space host; token + did:key in the body)
 *         -> listWriters (space host; audience = the authority)
 *         -> listRecords per writer's PDS (audience = that writer)
 *
 * Nothing here is a security boundary of our own: every host re-verifies the
 * credential and the signature. We only hold the key we were issued against.
 *
 * Spaces launched on the live network in December 2026. See docs/SPACES.md.
 * The wire format here follows the proposal and the @atproto/space 0.1.3
 * reference (credential.js, http-signature.js);
 * backend/scripts/check-spaces.mjs checks our signatures against its verifier.
 */

const crypto = require('crypto');
const { didDocument, ownHostFetch, pdsIn, publicFetch } = require('./hosts');
const { retryAfterOf } = require('./host-answer');
const { TtlCache } = require('./ttl-cache');
const config = require('./config');

// jose is ESM-only from v5; the CJS bridge is a lazy dynamic import.
let _josePromise = null;
function jose() {
  if (!_josePromise) _josePromise = import('jose');
  return _josePromise;
}

// A credential lives 10 minutes by default (60 at most). The cache keeps each
// until a minute before its own `exp`, so one is never handed out to expire
// mid-request; a miss just re-mints.
const credentialCache = new TtlCache({ ttlMs: 60 * 60 * 1000, max: 500 });
// DID docs change rarely and a miss is one HTTP call.
const hostCache = new TtlCache({ ttlMs: 10 * 60 * 1000, max: 5000 });

// How long one host has for a request, or for all the pages of a list. A
// member's host that never answers, or always has another page, is a member who
// couldn't be read; without a limit it holds the whole group up until the
// function is stopped (30 s).
const HOST_READ_MS = 8000;

// How many requests one read of a space has out at once, and how many of them
// at one host: a space's writers may be hundreds of accounts, and one host
// keeps many of them and serves others besides.
const READERS = 28;
const PER_HOST = 6;
const QUIET_MS = 1000;

// A host that says it is asked too often (429) is left alone for as long as it
// says, then asked by fewer at once. It is given up on when that takes longer
// than one host has, from the first time it says so, or when it only says it
// again, RESTS times over.
const RESTS = 2;
const REST_MS = 1000; // where it doesn't say, or says less

// The rows of a list asked for at once, and what a host that won't give so many is asked for.
const PAGE = 1000;
const SMALL_PAGE = 100;

/** That long from now, or what is left before `until`. */
const timeFor = (until = Infinity) => AbortSignal.timeout(Math.max(0, Math.min(HOST_READ_MS, until - Date.now())));

/** What `work` answers; a 504, `late`, when it was `signal` that ended it. */
async function inTime(signal, label, work) {
  try {
    return await work();
  } catch (e) {
    throw signal.aborted ? Object.assign(httpError(504, `${label}: the host took too long`), { late: true }) : e;
  }
}

const SPACE_NSID_RE = /^com\.atproto\.(space|memberspace|personalspace|managedspace)\.[a-zA-Z][a-zA-Z0-9]*$/;

/** Is this NSID one of the Spaces methods we pass through raw? */
function isSpaceNsid(nsid) {
  return typeof nsid === 'string' && SPACE_NSID_RE.test(nsid);
}

const SPACE_PREFIX = 'at:space/';
const DID_RE = /^did:[a-z]+:[A-Za-z0-9._:%-]+$/;

/**
 * at:space/{authority}/{type}/{skey}[/{did}/{collection}/{rkey}]
 * Returns null for anything else (including a public at:// URI) and never throws.
 */
function parseSpaceUri(uri) {
  if (typeof uri !== 'string' || !uri.startsWith(SPACE_PREFIX)) return null;
  const parts = uri.slice(SPACE_PREFIX.length).split('/');
  if (parts.length !== 3 && parts.length !== 6) return null;
  const [authority, type, skey, did, collection, rkey] = parts;
  if (!DID_RE.test(authority) || !type || !skey) return null;
  if (parts.length === 6 && (!DID_RE.test(did) || !collection || !rkey)) return null;
  return {
    authority,
    type,
    skey,
    spaceUri: `${SPACE_PREFIX}${authority}/${type}/${skey}`,
    did: did || null,
    collection: collection || null,
    rkey: rkey || null,
  };
}

// ─── raw XRPC as the user ───────────────────────────────────────────────────

/**
 * Call an XRPC method through an OAuth session without the SDK. Mirrors the
 * Agent's `{ data, headers }` result shape so proxy.js can treat it the same;
 * a failure carries the answer's headers too (its rate limit). `headers` adds
 * request headers, e.g. `atproto-proxy` to have the user's PDS sign the
 * call as them (service auth) and send it on to another service.
 */
async function rawXrpc(session, nsid, { method = 'GET', params = {}, body = null, headers = {}, signal } = {}) {
  let path = `/xrpc/${nsid}`;
  const init = { method, headers: { ...headers }, ...(signal ? { signal } : {}) };

  if (method === 'POST') {
    init.headers['content-type'] = 'application/json';
    init.body = JSON.stringify(body || {});
  } else {
    const qs = new URLSearchParams();
    for (const [k, v] of Object.entries(params || {})) {
      if (v === undefined || v === null) continue;
      if (Array.isArray(v)) v.forEach((x) => qs.append(k, String(x)));
      else qs.append(k, String(v));
    }
    const s = qs.toString();
    if (s) path += `?${s}`;
  }

  const res = await session.fetchHandler(path, init);
  return { data: await readXrpcResponse(res, nsid), headers: headersOf(res) };
}

const headersOf = (res) => (res.headers && typeof res.headers.entries === 'function' ? Object.fromEntries(res.headers.entries()) : {});

/**
 * Parse an XRPC response, throwing a proxy-shaped error on failure.
 *
 * A 200 that isn't an XRPC answer (a page from a server in front of the host)
 * is a failure too, a 502: read as nothing, a space with records in it would
 * look empty and a write that never landed would look saved. A write may
 * answer with no body at all.
 */
async function readXrpcResponse(res, label) {
  const text = await res.text();
  let parsed = null;
  try {
    parsed = text ? JSON.parse(text) : {};
  } catch {
    parsed = null;
  }
  if (res.ok) {
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) return parsed;
    throw httpError(502, `${label}: the host's answer couldn't be read`);
  }

  const err = new Error(parsed?.message || `${label} failed (HTTP ${res.status})`);
  err.status = res.status;
  err.error = parsed?.error;
  err.headers = headersOf(res);
  throw err;
}

function httpError(status, message, code) {
  const e = new Error(message);
  e.status = status;
  if (code) e.error = code;
  return e;
}

// ─── resolution ─────────────────────────────────────────────────────────────

/**
 * The PDS an account names in its DID document (`#atproto_pds`). For a space
 * authority that's its space host, for a writer the host of its space repo:
 * there is no separate space-host service entry.
 */
async function resolvePds(did, signal) {
  const cached = hostCache.get(did);
  if (cached) return cached;
  const pds = pdsIn(await didDocument(did, signal ? { signal } : {}));
  if (!pds) throw httpError(404, `No PDS for ${did}`);
  hostCache.set(did, pds);
  return pds;
}

const resolveSpaceHost = resolvePds;
const resolveRepoHost = resolvePds;

/** How the host of `did` is asked, for `userDid`: only a public one, but their own. */
const askingHostOf = (did, userDid) => (did === userDid ? ownHostFetch : publicFetch);

// ─── the credential key and HTTP message signatures ─────────────────────────

const B58 = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
function base58btc(bytes) {
  let n = BigInt(`0x${Buffer.from(bytes).toString('hex') || '0'}`);
  let out = '';
  while (n > 0n) {
    out = B58[Number(n % 58n)] + out;
    n /= 58n;
  }
  for (const b of bytes) {
    if (b !== 0) break;
    out = `1${out}`;
  }
  return out;
}

/**
 * A fresh P-256 keypair for one credential's lifetime, with its did:key: the
 * multicodec p256-pub prefix (0x1200, varint 0x80 0x24) before the compressed
 * point, base58btc with a `z`. The proposal asks for a new key per credential.
 */
function newCredentialKey() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const jwk = publicKey.export({ format: 'jwk' });
  const x = Buffer.from(jwk.x, 'base64url');
  const y = Buffer.from(jwk.y, 'base64url');
  const compressed = Buffer.concat([Buffer.from([y[y.length - 1] & 1 ? 0x03 : 0x02]), x]);
  const did = `did:key:z${base58btc(Buffer.concat([Buffer.from([0x80, 0x24]), compressed]))}`;
  return { privateKey, did };
}

// The one signature a credential use carries: tag `atproto-space-credential`,
// covering exactly ("authorization" "atproto-space-audience"), in that order.
const SIG_COMPONENTS = '("authorization" "atproto-space-audience")';
const SIG_PARAMS = `${SIG_COMPONENTS};tag="atproto-space-credential"`;

/** The RFC 9421 signature base over the credential and its audience. */
function signatureBase(authorization, audience) {
  return [
    `"authorization": ${authorization.trim()}`,
    `"atproto-space-audience": ${audience.trim()}`,
    `"@signature-params": ${SIG_PARAMS}`,
  ].join('\n');
}

/**
 * The headers presenting a credential to `audience`: the repo owner's DID for
 * a repo method, the space authority's DID for a space host method. The
 * signature (ecdsa-p256-sha256, r || s) binds the credential to that audience
 * and to the key it was issued for; it doesn't cover the method or URI, so one
 * set of headers serves every request to the same audience.
 */
function credentialHeaders(entry, audience) {
  const memo = entry.headersByAudience.get(audience);
  if (memo) return memo;
  const authorization = `Atproto-Space-Credential ${entry.credential}`;
  const signature = crypto.sign('sha256', Buffer.from(signatureBase(authorization, audience)), {
    key: entry.key.privateKey,
    dsaEncoding: 'ieee-p1363',
  });
  const headers = {
    authorization,
    'atproto-space-audience': audience,
    'signature-input': `sig=${SIG_PARAMS}`,
    signature: `sig=:${signature.toString('base64')}:`,
  };
  entry.headersByAudience.set(audience, headers);
  return headers;
}

/**
 * A client attestation: the same private_key_jwt assertion this confidential
 * client already presents to an authorization server, addressed to the space
 * host (`<authority>#atproto_pds`) instead. Only a space that lists the apps
 * it lets in (a memberspace's `allowedApps`) asks for one. Null when no
 * signing key is configured.
 */
async function clientAttestation(authorityDid) {
  const jwk = config.oauthPrivateKeys?.[0];
  if (!jwk) return null;
  const { importJWK, SignJWT } = await jose();
  const key = await importJWK(jwk, 'ES256');
  return new SignJWT({ jti: crypto.randomUUID() })
    .setProtectedHeader({ typ: 'atproto-client-attestation+jwt', alg: 'ES256', kid: jwk.kid })
    .setIssuer(config.oauthClientId)
    .setSubject(config.oauthClientId)
    .setAudience(`${authorityDid}#atproto_pds`)
    .setIssuedAt()
    .setExpirationTime('60s')
    .sign(key);
}

// ─── credentials ────────────────────────────────────────────────────────────

const ATTESTATION_ERRORS = new Set(['AppNotAuthorized', 'InvalidClientAttestation']);

function jwtExp(token) {
  try {
    const payload = JSON.parse(Buffer.from(String(token).split('.')[1], 'base64url').toString('utf8'));
    return typeof payload.exp === 'number' ? payload.exp : null;
  } catch {
    return null;
  }
}

/** The user's PDS vouches that this app acts for them, for this space. Single use. */
async function delegationToken(session, spaceUri, until) {
  const signal = timeFor(until);
  const { data } = await inTime(signal, 'getDelegationToken', () =>
    rawXrpc(session, 'com.atproto.space.getDelegationToken', { method: 'GET', params: { space: spaceUri }, signal }));
  if (!data?.token) throw httpError(502, 'PDS returned no delegation token');
  return data.token;
}

/**
 * A space credential for (user, space), minted on miss and cached per
 * instance with the private key it is bound to: one is useless without the
 * other. With `session` null (a signed-out read) no delegation token is sent,
 * which a space open to all (`publicRead`) accepts.
 */
async function getSpaceCredential(session, userDid, spaceUri, { notify = null, until } = {}) {
  const parsed = parseSpaceUri(spaceUri);
  if (!parsed) throw httpError(400, `Not a space URI: ${spaceUri}`);

  // `notify` ({ endpoint, token }) also registers that endpoint for the
  // space's updates (lib/space-notify.js), so it always asks afresh.
  const cacheKey = `${userDid || 'anyone'}::${parsed.spaceUri}`;
  const cached = credentialCache.get(cacheKey);
  if (!notify && cached && cached.renewAt > Date.now()) return cached;

  const resolving = timeFor(until);
  const host = await inTime(resolving, 'authorizeSpaceSync', () => resolveSpaceHost(parsed.authority, resolving));
  const url = `${host}/xrpc/com.atproto.space.authorizeSpaceSync`;
  const key = newCredentialKey();

  const ask = async ({ attest }) => {
    // A space the user may read takes their delegation token; one open to all
    // takes none. A PDS that won't give a token (no read grant for this space
    // type) leaves the second door, which the host answers for itself.
    let token = null;
    if (session) {
      try {
        token = await delegationToken(session, parsed.spaceUri, until);
      } catch (e) {
        if (e.status && e.status >= 500) throw e;
      }
    }
    const attestation = attest ? await clientAttestation(parsed.authority) : null;
    if (attest && !attestation) return null;
    const signal = timeFor(until);
    return inTime(signal, 'authorizeSpaceSync', async () => {
      const res = await askingHostOf(parsed.authority, userDid)(url, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          space: parsed.spaceUri,
          credentialKey: key.did,
          ...(token ? { delegationToken: token } : {}),
          ...(attestation ? { clientAttestation: attestation } : {}),
          ...(notify ? { notify } : {}),
        }),
        signal,
      });
      return readXrpcResponse(res, 'authorizeSpaceSync');
    });
  };

  let out;
  try {
    out = await ask({ attest: false });
  } catch (e) {
    // The proposal's own discovery rule: ask without an attestation and read
    // the error to learn the space gates on app identity. A delegation token
    // is single-use, so the retry asks for a fresh one.
    if (!ATTESTATION_ERRORS.has(e.error)) throw e;
    out = await ask({ attest: true });
    if (!out) throw e;
  }

  if (!out?.credential) throw httpError(502, 'Space host returned no credential');
  const exp = jwtExp(out.credential);
  // Renew a minute early, or halfway for a credential shorter than two.
  const lifeMs = exp ? exp * 1000 - Date.now() : 10 * 60 * 1000;
  const entry = {
    credential: out.credential,
    key,
    space: parsed.spaceUri,
    userDid,
    spaceRev: out.spaceRev || null,
    renewAt: Date.now() + Math.max(0, lifeMs - Math.min(60 * 1000, lifeMs / 2)),
    headersByAudience: new Map(),
  };
  credentialCache.set(cacheKey, entry);
  return entry;
}

/** Drop a user's cached credentials (after a 401 from a host, or on sign-out). */
function evictCredentials(userDid) {
  credentialCache.deleteWhere((k) => k.startsWith(`${userDid || 'anyone'}::`));
}

// ─── reads with a credential ────────────────────────────────────────────────

/** A GET against the repo or space host of `did` (the audience), presenting the credential, until `signal` aborts. */
async function credentialedGet(entry, did, hostOrigin, nsid, params, signal) {
  const url = new URL(`/xrpc/${nsid}`, hostOrigin);
  for (const [k, v] of Object.entries(params || {})) {
    if (v === undefined || v === null) continue;
    url.searchParams.set(k, String(v));
  }
  return inTime(signal, nsid, async () => {
    const res = await askingHostOf(did, entry.userDid)(url, { headers: credentialHeaders(entry, did), signal });
    return readXrpcResponse(res, nsid);
  });
}

/**
 * A page's rows under `key`. `null` is some hosts' empty list; a page with no
 * list at all was never answered, and isn't somebody with nothing.
 */
function rowsOf(page, key) {
  if (Array.isArray(page?.[key])) return page[key];
  if (page?.[key] === null) return [];
  throw httpError(502, `The host's answer had no ${key} in it`);
}

/** The next cursor, none after the last page. One seen before would read the same pages for ever. */
function nextCursor(seen, page) {
  const cursor = page.cursor || undefined;
  // By its words: JSON makes an object cursor a new one in every answer.
  if (cursor && seen.has(String(cursor))) throw httpError(502, "The host's list goes in a circle");
  if (cursor) seen.add(String(cursor));
  return cursor;
}

const REPO_WRITE = 'com.atproto.space.defs#repoWrite';
const REPO_REMOVED = 'com.atproto.space.defs#repoRemoved';

/**
 * The space's writer set, as its host knows it: every repo whose latest entry
 * is a write. The authority is always in it (it is implicitly a writer under
 * every policy) and comes first, since it holds what describes the space.
 */
async function listWriters(entry, spaceUri, { until } = {}) {
  const parsed = parseSpaceUri(spaceUri);
  const signal = timeFor(until);
  const host = await inTime(signal, 'listWriters', () => resolveSpaceHost(parsed.authority, signal));
  const latest = new Map();
  const seen = new Set();
  let cursor;
  let pages = 0;
  do {
    const page = await credentialedGet(
      entry,
      parsed.authority,
      host,
      'com.atproto.space.listWriters',
      { space: parsed.spaceUri, limit: 1000, cursor },
      signal,
    );
    for (const r of rowsOf(page, 'repos')) {
      if (!r?.repo) continue;
      if (r.$type === REPO_REMOVED) latest.set(r.repo, false);
      else if (r.$type === REPO_WRITE || !r.$type) latest.set(r.repo, true);
    }
    cursor = nextCursor(seen, page);
  } while (cursor && ++pages < 20);
  const dids = [...latest].filter(([, on]) => on).map(([did]) => did);
  return [parsed.authority, ...dids.filter((d) => d !== parsed.authority)];
}

// An empty space repo and a missing one are the same thing (proposal: "Repo
// lifecycle"), so a writer with nothing in a collection isn't a failure.
const EMPTY_REPO_ERRORS = new Set(['RepoNotFound', 'RecordNotFound']);

/** Every record of one collection in one writer's space repo. */
async function listMemberRecords(entry, spaceUri, { did, collection }, host, until) {
  const signal = timeFor(until);
  const ask = (limit, cursor) =>
    credentialedGet(entry, did, host, 'com.atproto.space.listRecords', { space: spaceUri, repo: did, collection, limit, cursor }, signal);
  const out = [];
  const seen = new Set();
  let limit = PAGE;
  let cursor;
  try {
    do {
      const page = await ask(limit, cursor).catch((e) => {
        if (e.error !== 'InvalidRequest' || cursor || limit === SMALL_PAGE) throw e;
        limit = SMALL_PAGE;
        return ask(limit);
      });
      for (const r of rowsOf(page, 'records')) {
        const c = r.collection || collection;
        out.push({
          did,
          collection: c,
          rkey: r.rkey,
          cid: r.cid,
          uri: `${spaceUri}/${did}/${c}/${r.rkey}`,
          space: spaceUri,
          value: r.value ?? null,
        });
      }
      cursor = nextCursor(seen, page);
    } while (cursor && out.length < 5000);
  } catch (e) {
    if (EMPTY_REPO_ERRORS.has(e.error)) return out;
    throw e;
  }
  return out;
}

/**
 * How long a host that answered 429 is left alone: as long as it says, and
 * REST_MS where it says nothing or less. It counts in whole seconds, so the
 * one it is in reads as 0, and asking straight away uses the rests up.
 */
const restOf = ({ headers }) => Math.max(REST_MS, headers?.['retry-after'] || headers?.['ratelimit-reset'] ? retryAfterOf(headers) * 1000 : 0);

/**
 * `read(job, host)` for every job ({ did, … }), many at once and few at any one
 * host, answering in the jobs' order; one that failed is `{ error, code }`.
 *
 * Whose host a job is for is in its DID's document, so those are looked up
 * first, once for each DID; the directory is a host like any other, and so is
 * the domain of each did:web. Nothing more is sent to a host with requests it
 * has left waiting for QUIET_MS, and when all of them run out of time it isn't
 * answering: it is given up on, the second time where it had answered before,
 * and the rest of its jobs fail there and then, not after as long again.
 */
function atTheirHosts(jobs, read, until = Infinity) {
  const results = new Array(jobs.length);
  const failed = (of, e) => {
    for (const i of of) results[i] = { error: e.message, code: e.error };
  };
  const queues = new Map();
  const queueOf = (key, turn = 1) => {
    if (!queues.has(key)) queues.set(key, { turn, tasks: [], out: 0, atOnce: PER_HOST, heard: false, since: 0, resting: false, rests: 0, restBy: 0, givenUp: null });
    return queues.get(key);
  };
  const giveUp = (q, e) => {
    q.givenUp = e;
    for (const t of q.tasks.splice(0)) failed(t.of, e);
  };

  const byDid = new Map();
  jobs.forEach(({ did }, i) => byDid.set(did, [...(byDid.get(did) || []), i]));
  for (const [did, of] of byDid) {
    const run = async () => {
      const signal = timeFor(until);
      const host = await inTime(signal, 'DID document', () => resolveRepoHost(did, signal));
      const q = queueOf(host);
      if (q.givenUp) return failed(of, q.givenUp);
      for (const i of of) q.tasks.push({ of: [i], run: async () => (results[i] = await read(jobs[i], host)) });
    };
    const asksDomain = did.startsWith('did:web:') && !hostCache.get(did);
    (asksDomain ? queueOf(did, 2) : queueOf('directory', 0)).tasks.push({ of, run });
  }

  // The directory before reads, since it finds the rest of the work. Then the
  // hosts that have answered before those that may never, the one with the most
  // left first; of those not heard from yet, the one waiting on the least. The
  // domain of a did:web last: anybody can name ones that never answer, and each
  // finds the work of one writer. One already known isn't asked, as the
  // authority's is once its writers are listed: its labels still come first.
  const sooner = (a, b) => a.turn - b.turn || b.heard - a.heard || (a.heard ? 0 : a.out - b.out) || b.tasks.length - a.tasks.length;

  return new Promise((done) => {
    let out = 0;
    const next = () => {
      while (out < READERS) {
        let q = null;
        for (const c of queues.values()) {
          const open = !c.out || (c.out < c.atOnce && Date.now() - c.since < QUIET_MS);
          if (c.tasks.length && open && !c.resting && (!q || sooner(c, q) < 0)) q = c;
        }
        if (!q) break;
        run(q, q.tasks.shift());
      }
      if (!out && ![...queues.values()].some((c) => c.tasks.length)) done(results);
    };
    const run = async (q, task) => {
      if (!q.out) q.since = Date.now();
      out++;
      q.out++;
      const e = await task.run().then(() => null, (error) => error);
      out--;
      q.out--;
      if (!e?.late) Object.assign(q, { heard: true, since: Date.now() });
      if (!e) q.rests = 0;
      else if (e.status === 429 && !q.givenUp && mayRest(q, e)) q.tasks.unshift(task);
      else {
        failed(task.of, e);
        // It won't have us back in time, or nothing it was sent was answered.
        // One that has answered for others may be stuck on those alone: it is
        // asked once more.
        if (e.status === 429 || (e.late && !q.out && (!q.heard || q.again))) giveUp(q, e);
        else if (e.late && !q.out) Object.assign(q, { heard: false, again: true });
      }
      next();
    };
    const mayRest = (q, e) => {
      if (q.resting) return true;
      q.restBy ||= Math.min(Date.now() + HOST_READ_MS, until);
      const ms = restOf(e);
      if (q.rests === RESTS || Date.now() + ms > q.restBy) return false;
      q.rests++;
      q.atOnce = Math.ceil(q.atOnce / 2);
      q.resting = true;
      setTimeout(() => {
        q.resting = false;
        next();
      }, ms);
      return true;
    };
    next();
  });
}

const LABEL = 'com.atproto.label.record';

/**
 * What the authority took down in this space: record URIs and author DIDs
 * with a live `!takedown` label in the authority's own repo. Labels elsewhere,
 * or naming something in another space, don't count (proposal: "Label
 * Records").
 */
function takedownsOf(labels, spaceUri, authority, now = Date.now()) {
  const out = new Set();
  for (const l of labels) {
    if (l.did !== authority || l.value?.val !== '!takedown') continue;
    const exp = l.value?.exp ? Date.parse(l.value.exp) : NaN;
    if (Number.isFinite(exp) && exp <= now) continue;
    const uri = l.value?.uri;
    if (typeof uri !== 'string') continue;
    if (DID_RE.test(uri) || uri.startsWith(`${spaceUri}/`)) out.add(uri);
  }
  return out;
}

/**
 * Assemble collections across every writer's repo in a space, with one
 * credential and one writer list.
 *
 * Returns { records, members, partial, failures }. `partial` is true when at
 * least one writer's host failed, so the caller can say "some members couldn't
 * be read" instead of silently showing an incomplete view. Records the
 * authority took down (a `!takedown` label on the record or its author) are
 * left out.
 *
 * `dids` limits the read to those repos (e.g. just the authority's, for a
 * group's profile), skipping listWriters. What hasn't come by `until` counts
 * as failed.
 */
async function readSpace(session, userDid, spaceUri, collections, { dids, until } = {}) {
  const parsed = parseSpaceUri(spaceUri);
  if (!parsed) throw httpError(400, `Not a space URI: ${spaceUri}`);
  const entry = await getSpaceCredential(session, userDid, parsed.spaceUri, { until });
  const members = dids?.length ? [...new Set(dids)] : await listWriters(entry, parsed.spaceUri, { until });

  // The authority's labels first: what it took down is hidden by them.
  const jobs = [];
  const wantsLabels = collections.includes(LABEL);
  if (!wantsLabels) jobs.push({ did: parsed.authority, collection: LABEL, labels: true });
  for (const did of members) for (const collection of collections) jobs.push({ did, collection });

  const chunks = await atTheirHosts(jobs, (job, host) => listMemberRecords(entry, parsed.spaceUri, job, host, until), until);

  const records = [];
  const labels = [];
  let partial = false;
  const failures = [];
  for (let i = 0; i < chunks.length; i++) {
    const c = chunks[i];
    const job = jobs[i];
    if (!c || c.error) {
      // A label read that failed costs only the filter, not the view.
      if (job.labels) continue;
      partial = true;
      failures.push({ did: job.did, collection: job.collection, error: c?.error || 'failed' });
      continue;
    }
    if (job.labels) labels.push(...c);
    else records.push(...c);
  }

  const down = takedownsOf(wantsLabels ? records.filter((r) => r.collection === LABEL) : labels, parsed.spaceUri, parsed.authority);
  const visible = down.size ? records.filter((r) => !down.has(r.uri) && !down.has(r.did)) : records;
  return { records: visible, members: members.filter((d) => !down.has(d)), partial, failures };
}

/** One collection across a space (the older entry point; one credential either way). */
async function readSpaceCollection(session, userDid, spaceUri, collection, opts = {}) {
  return readSpace(session, userDid, spaceUri, [collection], opts);
}

// For backend/scripts/check-spaces.mjs: name a DID's host without a network
// resolution. Nothing in the app calls it.
function __seedHost(did, origin) {
  hostCache.set(did, origin);
}

module.exports = {
  __seedHost,
  isSpaceNsid,
  rawXrpc,
  readXrpcResponse,
  parseSpaceUri,
  resolvePds,
  resolveSpaceHost,
  resolveRepoHost,
  newCredentialKey,
  signatureBase,
  credentialHeaders,
  getSpaceCredential,
  evictCredentials,
  listWriters,
  readSpace,
  readSpaceCollection,
  takedownsOf,
  httpError,
  inTime,
};
