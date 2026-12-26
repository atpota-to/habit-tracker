/**
 * atproto Spaces (permissioned data — proposal 0016) support for the BFF.
 *
 * Two jobs live here:
 *
 *  1. `rawXrpc` — call a `com.atproto.space.*` / `com.atproto.simplespace.*`
 *     method as the signed-in user. The pinned @atproto/api predates Spaces, so
 *     there is no generated Agent method; the OAuth session's own fetch handler
 *     already attaches the DPoP-bound access token and resolves the user's PDS,
 *     which is everything those calls need. This keeps the production auth path
 *     off the alpha SDK snapshot.
 *
 *  2. The read side of a SHARED space. Reading another member's permissioned
 *     repo needs a *space credential*: the authority mints one in exchange for
 *     a delegation token from the reader's PDS, and binds it (DPoP `cnf.jkt`)
 *     to a key the caller holds. That key has to live somewhere confidential
 *     and long-lived enough to reuse — which is the backend, not the browser.
 *     So the frontend asks us for an assembled view and we do the dance:
 *
 *       getDelegationToken (user's PDS, OAuth)
 *         -> getSpaceCredential (space host, Bearer + DPoP)
 *         -> listRepos (space host, DPoP-bound credential)
 *         -> listRecords per member repo host (same credential, fresh proof)
 *
 * Nothing here is a security boundary of our own: every host re-verifies the
 * credential and the proof. We only hold the key we were issued against.
 *
 * ALPHA. Spaces are unreviewed, unstable, and not for sensitive data. See
 * docs/SPACES.md.
 */

const crypto = require('crypto');
const { didDocument, ownHostFetch, pdsIn, publicFetch, serviceOrigin } = require('./hosts');
const { TtlCache } = require('./ttl-cache');
const config = require('./config');

// jose is ESM-only from v5; the CJS bridge is a lazy dynamic import.
let _josePromise = null;
function jose() {
  if (!_josePromise) _josePromise = import('jose');
  return _josePromise;
}

// A credential lives 2h by default. Cache a little under that so we never hand
// out one that expires mid-request; a miss just re-mints.
const credentialCache = new TtlCache({ ttlMs: 90 * 60 * 1000, max: 500 });
// DID docs change rarely and a miss is one HTTP call.
const spaceHostCache = new TtlCache({ ttlMs: 10 * 60 * 1000, max: 2000 });
const repoHostCache = new TtlCache({ ttlMs: 10 * 60 * 1000, max: 5000 });

// How long one host has for a request, or for all the pages of a list. A
// member's host that never answers, or always has another page, is a member who
// couldn't be read; without a limit it holds the whole group up until the
// function is stopped (30 s, for a challenge's three collections one after
// another).
const HOST_READ_MS = 8000;

/** That long from now, or what is left before `until`. */
const timeFor = (until = Infinity) => AbortSignal.timeout(Math.max(0, Math.min(HOST_READ_MS, until - Date.now())));

/** What `work` answers; a 504 when it was `signal` that ended it. */
async function inTime(signal, label, work) {
  try {
    return await work();
  } catch (e) {
    throw signal.aborted ? httpError(504, `${label}: the host took too long`) : e;
  }
}

const SPACE_NSID_RE = /^com\.atproto\.(space|simplespace)\.[a-zA-Z][a-zA-Z0-9]*$/;

/** Is this NSID one of the Spaces methods we pass through raw? */
function isSpaceNsid(nsid) {
  return typeof nsid === 'string' && SPACE_NSID_RE.test(nsid);
}

/**
 * at://{authority}/space/{type}/{skey}[/{did}/{collection}/{rkey}]
 * Returns null for anything else (including a public at:// URI) — never throws.
 */
function parseSpaceUri(uri) {
  if (typeof uri !== 'string' || !uri.startsWith('at://')) return null;
  const parts = uri.slice(5).split('/');
  if (parts[1] !== 'space') return null;
  const [authority, , type, skey, did, collection, rkey] = parts;
  if (!authority || !authority.startsWith('did:') || !type || !skey) return null;
  return {
    authority,
    type,
    skey,
    spaceUri: `at://${authority}/space/${type}/${skey}`,
    did: did || null,
    collection: collection || null,
    rkey: rkey || null,
  };
}

// ─── raw XRPC as the user ───────────────────────────────────────────────────

/**
 * Call an XRPC method through the user's OAuth session without the SDK.
 * Mirrors the Agent's `{ data, headers }` result shape so proxy.js can treat it
 * the same; a failure carries the answer's headers too (its rate limit).
 */
async function rawXrpc(session, nsid, { method = 'GET', params = {}, body = null, signal } = {}) {
  let path = `/xrpc/${nsid}`;
  const init = { method, headers: {}, ...(signal ? { signal } : {}) };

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

// ─── resolution ─────────────────────────────────────────────────────────────

/**
 * The space host for an authority DID: the `#atproto_space_host` service entry,
 * falling back to `#atproto_pds` when absent (the spec's documented fallback).
 * A malformed `#atproto_space_host` is an error rather than a silent fallback.
 */
async function resolveSpaceHost(authorityDid, signal) {
  const cached = spaceHostCache.get(authorityDid);
  if (cached) return cached;

  const doc = await didDocument(authorityDid, { signal });
  if (!doc) throw httpError(404, `Could not resolve space authority ${authorityDid}`);

  const services = Array.isArray(doc.service) ? doc.service : [];
  const declared = services.find(
    (s) => s?.id === '#atproto_space_host' || s?.id === `${authorityDid}#atproto_space_host`,
  );
  if (declared) {
    const origin = serviceOrigin(doc, '#atproto_space_host', 'AtprotoSpaceHost');
    if (!origin) throw httpError(502, `Malformed #atproto_space_host for ${authorityDid}`);
    spaceHostCache.set(authorityDid, origin);
    return origin;
  }

  const pds = pdsIn(doc);
  if (!pds) throw httpError(404, `No space host or PDS for ${authorityDid}`);
  spaceHostCache.set(authorityDid, pds);
  return pds;
}

/** The repo host (PDS) serving a member's permissioned repo. */
async function resolveRepoHost(did, signal) {
  const cached = repoHostCache.get(did);
  if (cached) return cached;
  const pds = pdsIn(await didDocument(did, { signal }));
  if (!pds) throw httpError(404, `No PDS for ${did}`);
  repoHostCache.set(did, pds);
  return pds;
}

/** How the host of `did` is asked, for `userDid`. */
const askingHostOf = (did, userDid) => (did === userDid ? ownHostFetch : publicFetch);

function httpError(status, message, code) {
  const e = new Error(message);
  e.status = status;
  if (code) e.error = code;
  return e;
}

// ─── DPoP ───────────────────────────────────────────────────────────────────

/** A fresh ES256 keypair for one space credential's lifetime. */
async function newDpopKey() {
  const { generateKeyPair, exportJWK } = await jose();
  const { publicKey, privateKey } = await generateKeyPair('ES256', { extractable: true });
  const full = await exportJWK(publicKey);
  // Only the public EC members belong in a DPoP header.
  return { privateKey, jwk: { kty: full.kty, crv: full.crv, x: full.x, y: full.y } };
}

/**
 * A DPoP proof per RFC 9449. `htu` must carry scheme + host + path and NO query
 * string or fragment. `accessToken` (the space credential) adds the `ath` claim;
 * omit it on the initial getSpaceCredential call, where the delegation token is
 * a one-shot grant rather than an access token.
 */
async function dpopProof(key, htm, htu, accessToken) {
  const { SignJWT } = await jose();
  const payload = {
    jti: crypto.randomUUID(),
    htm,
    htu,
  };
  if (accessToken) {
    payload.ath = crypto.createHash('sha256').update(accessToken).digest('base64url');
  }
  return new SignJWT(payload)
    .setProtectedHeader({ typ: 'dpop+jwt', alg: 'ES256', jwk: key.jwk })
    .setIssuedAt()
    .sign(key.privateKey);
}

/**
 * A client attestation: the same private_key_jwt assertion this confidential
 * client already presents to an authorization server, addressed to the space
 * host instead. Only needed by spaces whose appAccess is an allow-list.
 * Returns null when no signing key is configured.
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
    .setAudience(`${authorityDid}#atproto_space_host`)
    .setIssuedAt()
    .setExpirationTime('60s')
    .sign(key);
}

// ─── credentials ────────────────────────────────────────────────────────────

const ATTESTATION_ERRORS = new Set([
  'AppNotAuthorized',
  'InvalidClientAttestation',
  'ClientAttestationRequired',
]);

/**
 * A space credential for (user, space), minted on miss and cached per instance.
 * The DPoP private key is cached alongside it: the credential's `cnf.jkt` binds
 * the two, so one is useless without the other.
 */
async function getSpaceCredential(session, userDid, spaceUri, { until } = {}) {
  const parsed = parseSpaceUri(spaceUri);
  if (!parsed) throw httpError(400, `Not a space URI: ${spaceUri}`);

  const cacheKey = `${userDid}::${parsed.spaceUri}`;
  const cached = credentialCache.get(cacheKey);
  if (cached) return cached;

  // 1. The user's PDS attests that this app acts for this user, for this space.
  const delegate = async () => {
    const signal = timeFor(until);
    const { data } = await inTime(signal, 'getDelegationToken', () =>
      rawXrpc(session, 'com.atproto.space.getDelegationToken', { method: 'GET', params: { space: parsed.spaceUri }, signal }));
    return data?.token;
  };
  const delegationToken = await delegate();
  if (!delegationToken) throw httpError(502, 'PDS returned no delegation token');

  // 2. The authority exchanges it for a credential bound to a key we hold.
  const resolving = timeFor(until);
  const host = await inTime(resolving, 'getSpaceCredential', () => resolveSpaceHost(parsed.authority, resolving));
  const url = `${host}/xrpc/com.atproto.space.getSpaceCredential`;
  const key = await newDpopKey();

  const post = async (token, attestation) => {
    const proof = await dpopProof(key, 'POST', url);
    const signal = timeFor(until);
    return inTime(signal, 'getSpaceCredential', async () => {
      const res = await askingHostOf(parsed.authority, userDid)(url, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          authorization: `Bearer ${token}`,
          dpop: proof,
        },
        body: JSON.stringify({
          space: parsed.spaceUri,
          ...(attestation ? { clientAttestation: attestation } : {}),
        }),
        signal,
      });
      return readXrpcResponse(res, 'getSpaceCredential');
    });
  };

  let out;
  try {
    out = await post(delegationToken, null);
  } catch (e) {
    // The spec's own discovery rule: ask without an attestation and read the
    // error to learn the space gates on app identity. A delegation token is
    // single-use, so the retry needs a fresh one.
    if (!ATTESTATION_ERRORS.has(e.error)) throw e;
    const attestation = await clientAttestation(parsed.authority);
    if (!attestation) throw e;
    const fresh = await delegate();
    if (!fresh) throw e;
    out = await post(fresh, attestation);
  }

  if (!out?.credential) throw httpError(502, 'Space authority returned no credential');
  const entry = { credential: out.credential, key, space: parsed.spaceUri, userDid };
  credentialCache.set(cacheKey, entry);
  return entry;
}

/** Drop a cached credential (after a 401 from a host, or on sign-out). */
function evictCredentials(userDid) {
  credentialCache.deleteWhere((k) => k.startsWith(`${userDid}::`));
}

// ─── reads with a credential ────────────────────────────────────────────────

/** A GET against the repo/space host of `did`, authorized by the space credential, until `signal` aborts. */
async function credentialedGet(entry, did, hostOrigin, nsid, params, signal) {
  const url = new URL(`/xrpc/${nsid}`, hostOrigin);
  for (const [k, v] of Object.entries(params || {})) {
    if (v === undefined || v === null) continue;
    url.searchParams.set(k, String(v));
  }
  // htu excludes the query string per RFC 9449.
  const proof = await dpopProof(entry.key, 'GET', `${url.origin}${url.pathname}`, entry.credential);
  return inTime(signal, nsid, async () => {
    const res = await askingHostOf(did, entry.userDid)(url, {
      headers: {
        authorization: `DPoP ${entry.credential}`,
        dpop: proof,
      },
      signal,
    });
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

/** The DIDs holding a repo in a space, as the authority knows them. */
async function listSpaceRepos(entry, spaceUri, { until } = {}) {
  const parsed = parseSpaceUri(spaceUri);
  const signal = timeFor(until);
  const host = await inTime(signal, 'listRepos', () => resolveSpaceHost(parsed.authority, signal));
  const dids = [];
  const seen = new Set();
  let cursor;
  do {
    const page = await credentialedGet(entry, parsed.authority, host, 'com.atproto.space.listRepos', {
      space: parsed.spaceUri,
      limit: 100,
      cursor,
    }, signal);
    for (const r of rowsOf(page, 'repos')) if (r?.did) dids.push(r.did);
    cursor = nextCursor(seen, page);
  } while (cursor && dids.length < 1000);
  return dids;
}

/** Every record of one collection in one member's permissioned repo. */
async function listMemberRecords(entry, spaceUri, did, collection, { until } = {}) {
  const signal = timeFor(until);
  const host = await inTime(signal, 'listRecords', () => resolveRepoHost(did, signal));
  const out = [];
  const seen = new Set();
  let cursor;
  do {
    const page = await credentialedGet(entry, did, host, 'com.atproto.space.listRecords', {
      space: spaceUri,
      repo: did,
      collection,
      limit: 100,
      cursor,
    }, signal);
    for (const r of rowsOf(page, 'records')) {
      out.push({
        did,
        collection: r.collection || collection,
        rkey: r.rkey,
        cid: r.cid,
        uri: `${spaceUri}/${did}/${r.collection || collection}/${r.rkey}`,
        value: r.value ?? null,
      });
    }
    cursor = nextCursor(seen, page);
  } while (cursor && out.length < 5000);
  return out;
}

/** Run `jobs` with bounded concurrency; a rejection resolves to `null`. */
async function pooled(items, limit, fn) {
  const results = new Array(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.min(limit, items.length) }, async () => {
    for (;;) {
      const i = next++;
      if (i >= items.length) return;
      try {
        results[i] = await fn(items[i]);
      } catch (e) {
        results[i] = { error: e.message, item: items[i] };
      }
    }
  });
  await Promise.all(workers);
  return results;
}

/**
 * Assemble one collection across every member repo in a space.
 * Returns { records, members, partial } — `partial` is true when at least one
 * member's host failed, so the caller can say "some members couldn't be read"
 * instead of silently showing an incomplete leaderboard. What hasn't come by
 * `until` counts as failed.
 */
async function readSpaceCollection(session, userDid, spaceUri, collection, { dids, until } = {}) {
  const entry = await getSpaceCredential(session, userDid, spaceUri, { until });
  const parsed = parseSpaceUri(spaceUri);
  const members = dids?.length ? dids : await listSpaceRepos(entry, parsed.spaceUri, { until });

  const chunks = await pooled(members, 8, (did) =>
    listMemberRecords(entry, parsed.spaceUri, did, collection, { until }),
  );

  const records = [];
  let partial = false;
  const failures = [];
  for (let i = 0; i < chunks.length; i++) {
    const c = chunks[i];
    if (!c || c.error) {
      partial = true;
      if (c?.error) failures.push({ did: members[i], error: c.error });
      continue;
    }
    records.push(...c);
  }
  return { records, members, partial, failures };
}

module.exports = {
  isSpaceNsid,
  rawXrpc,
  parseSpaceUri,
  resolveSpaceHost,
  resolveRepoHost,
  getSpaceCredential,
  evictCredentials,
  listSpaceRepos,
  readSpaceCollection,
};
