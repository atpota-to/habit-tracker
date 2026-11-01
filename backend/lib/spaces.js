/**
 * atproto Spaces (permissioned data, proposal 0016) for the BFF, on the
 * October 29 2026 alpha (`0.0.0-spaces-alpha-20261029171913`).
 *
 * Three jobs live here:
 *
 *  1. `rawXrpc`: call a `com.atproto.space.*` / `com.atproto.memberspace.*`
 *     method as the signed-in user. The pinned @atproto/api predates Spaces, so
 *     there is no generated Agent method; the OAuth session's own fetch handler
 *     attaches the DPoP-bound access token and targets the user's PDS, which is
 *     all those calls need. `checkSpaceCall` is the proxy's rule for which of
 *     them the browser may make, and with what.
 *
 *  2. The read side of a shared space. Reading another person's repo in a
 *     space takes a space credential, which the space's authority mints in
 *     exchange for a delegation token from the reader's own PDS. The
 *     credential is bound to a P-256 key the caller holds, and every request
 *     that uses it is signed with that key (RFC 9421). The key and the
 *     credential stay here; the browser never sees either, or the token:
 *
 *       getDelegationToken     the user's PDS, through the OAuth session
 *         -> getSpaceCredential  the authority's #atproto_pds, no Authorization,
 *                                { space, credentialKid, delegationToken }
 *         -> listRepos           the authority's PDS, audience = the authority
 *         -> listRecords         each writer's own PDS, audience = that writer,
 *                                `collection=` each asked-for one in turn
 *            (or getRecord        that writer's PDS, for one record, with an
 *                                Atproto-Space-Want-Mac header)
 *
 *  3. The pure parts the check script asserts: did:key encoding, the signature
 *     base, the audience per method, the refusal codes, the scope grants a
 *     session holds, the outbound host rules, the request checks.
 *
 * Nothing here is a security boundary for the data itself: every host
 * re-verifies the credential and the signature. What this file guards is the
 * backend: which hosts it calls (https, no local or private addresses, no
 * redirects, a timeout, a byte cap, and per read a call budget and a deadline,
 * the budget shared fairly between the writers), and what of a host's answer
 * goes back (records of the space type's collections, and codes, never a
 * remote message).
 *
 * ALPHA. Spaces are unreviewed, unstable, and not for sensitive data. A space
 * is access control, not encryption. See docs/SPACES.md.
 */

const dns = require('dns');
const net = require('net');
const config = require('./config');

const { SPACE_TYPES, SPACE_COLLECTIONS, MEMBERSPACE_MEMBER, isAppSpaceType, outboundUrl } = config;

// ─── syntax ─────────────────────────────────────────────────────────────────

const DID_RE = /^did:[a-z]+:[a-zA-Z0-9._:%-]*[a-zA-Z0-9._-]$/;
const NSID_RE = /^[a-zA-Z](?:[a-zA-Z0-9-]{0,62})(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$/;
const RKEY_RE = /^[A-Za-z0-9._:~-]{1,512}$/;

const isDid = (v) => typeof v === 'string' && v.length <= 2048 && DID_RE.test(v);
const isNsid = (v) => typeof v === 'string' && v.length <= 317 && NSID_RE.test(v) && v.split('.').length >= 3;
const isRecordKey = (v) => typeof v === 'string' && RKEY_RE.test(v) && v !== '.' && v !== '..';

/**
 * at://{authority}/space/{type}/{skey}[/{did}/{collection}/{rkey}], strictly:
 * DIDs where DIDs go, NSIDs for the type and collection, record keys for the
 * skey and rkey, no query, fragment or trailing slash. Null for anything else
 * (a public at:// URI included); never throws.
 */
function parseSpaceUri(uri) {
  if (typeof uri !== 'string' || uri.length > 2048 || !uri.startsWith('at://')) return null;
  const parts = uri.slice(5).split('/');
  if (parts.length !== 4 && parts.length !== 7) return null;
  const [authority, marker, type, skey, did, collection, rkey] = parts;
  if (marker !== 'space' || !isDid(authority) || !isNsid(type) || !isRecordKey(skey)) return null;
  if (parts.length === 7 && (!isDid(did) || !isNsid(collection) || !isRecordKey(rkey))) return null;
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

/** A space (never a record in one) of one of the app's three types, or null. */
function parseAppSpace(uri) {
  const p = parseSpaceUri(uri);
  if (!p || p.did || !isAppSpaceType(p.type)) return null;
  // The personal space and a hosted group's space are singletons at `self`.
  if ((p.type === SPACE_TYPES.personal || p.type === SPACE_TYPES.hostedGroup) && p.skey !== 'self') return null;
  return p;
}

/** The collections /spaces/read may return for a space type. */
function readableCollections(type) {
  const base = SPACE_COLLECTIONS[type] || [];
  return type === SPACE_TYPES.group ? [...base, MEMBERSPACE_MEMBER] : [...base];
}

// ─── time ───────────────────────────────────────────────────────────────────

/** An abort reason that reads as a timeout (a TimeoutError), for a deadline. */
function timeoutReason(message = 'timed out') {
  if (typeof DOMException === 'function') return new DOMException(message, 'TimeoutError');
  return Object.assign(new Error(message), { name: 'TimeoutError' });
}

const isAbortError = (err) => err?.name === 'TimeoutError' || err?.name === 'AbortError';

/** One signal that aborts when any of `signals` does (missing ones skipped). */
function anySignal(signals) {
  const list = signals.filter(Boolean);
  if (list.length <= 1) return list[0] || null;
  if (typeof AbortSignal.any === 'function') return AbortSignal.any(list);
  const ctrl = new AbortController();
  for (const s of list) {
    if (s.aborted) {
      ctrl.abort(s.reason);
      break;
    }
    s.addEventListener('abort', () => ctrl.abort(s.reason), { once: true });
  }
  return ctrl.signal;
}

/**
 * `promise`, or a rejection with the signal's reason as soon as it aborts.
 * The work itself may go on; nothing here waits for it any longer.
 */
function untilAborted(promise, signal) {
  if (!signal) return promise;
  if (signal.aborted) return Promise.reject(signal.reason ?? timeoutReason());
  return new Promise((resolve, reject) => {
    const onAbort = () => reject(signal.reason ?? timeoutReason());
    signal.addEventListener('abort', onAbort, { once: true });
    promise.then(
      (v) => {
        signal.removeEventListener('abort', onAbort);
        resolve(v);
      },
      (e) => {
        signal.removeEventListener('abort', onAbort);
        reject(e);
      }
    );
  });
}

/**
 * A deadline as a signal: aborts at `deadline` (ms on `now`'s clock) or when
 * `external` does. `expired()`, `left()` (ms), and `dispose()` to clear the timer.
 */
function deadlineClock(deadline, { now = Date.now, external = null } = {}) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(timeoutReason('out of time')), Math.max(0, deadline - now()));
  timer.unref?.();
  const onExternal = () => ctrl.abort(external.reason ?? timeoutReason('out of time'));
  if (external) {
    if (external.aborted) onExternal();
    else external.addEventListener('abort', onExternal, { once: true });
  }
  return {
    signal: ctrl.signal,
    expired: () => ctrl.signal.aborted || now() >= deadline,
    left: () => (ctrl.signal.aborted ? 0 : Math.max(0, deadline - now())),
    dispose: () => {
      clearTimeout(timer);
      if (external) external.removeEventListener('abort', onExternal);
    },
  };
}

// ─── raw XRPC as the user ───────────────────────────────────────────────────

// How long a call to the user's own PDS may take, unless the caller says
// less: under a function's 30 s (vercel.json), so a PDS that never answers
// gets a 504 back instead of the function being killed. A token refresh the
// session makes first counts toward it.
const RAW_XRPC_TIMEOUT_MS = 20_000;

/**
 * Call an XRPC method through the user's OAuth session without the SDK.
 * Mirrors the Agent's `{ data }` result shape so proxy.js can treat it the same.
 * This goes to the user's own PDS only (the session's fetch handler picks it).
 * `signal` and `timeoutMs` bound it; running out of time throws an
 * OutboundError 'timeout' carrying status 504 and error 'UpstreamTimeout'.
 */
async function rawXrpc(session, nsid, { method = 'GET', params = {}, body = null, signal = null, timeoutMs = RAW_XRPC_TIMEOUT_MS } = {}) {
  let path = `/xrpc/${nsid}`;
  const bound = anySignal([signal, AbortSignal.timeout(timeoutMs)]);
  const init = { method, headers: {}, signal: bound };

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

  try {
    const res = await untilAborted(session.fetchHandler(path, init), bound);
    return { data: await untilAborted(readXrpcResponse(res, nsid), bound) };
  } catch (err) {
    if (isAbortError(err) || (bound.aborted && err === bound.reason)) {
      throw Object.assign(new OutboundError('timeout', `${nsid}: no answer in time`), { status: 504, error: 'UpstreamTimeout' });
    }
    throw err;
  }
}

/** Parse an XRPC response, throwing a proxy-shaped error on failure. */
async function readXrpcResponse(res, label) {
  const text = await res.text();
  let parsed = null;
  try {
    parsed = text ? JSON.parse(text) : {};
  } catch {
    parsed = null;
  }
  if (res.ok) return parsed ?? {};

  const err = new Error(parsed?.message || `${label} failed (HTTP ${res.status})`);
  err.status = res.status;
  err.error = parsed?.error;
  throw err;
}

// ─── did:key (P-256) ────────────────────────────────────────────────────────

const B58 = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

function base58btcEncode(bytes) {
  let n = 0n;
  for (const b of bytes) n = n * 256n + BigInt(b);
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

function base58btcDecode(str) {
  let n = 0n;
  for (const ch of str) {
    const i = B58.indexOf(ch);
    if (i < 0) throw new Error('not base58btc');
    n = n * 58n + BigInt(i);
  }
  const bytes = [];
  while (n > 0n) {
    bytes.unshift(Number(n % 256n));
    n /= 256n;
  }
  for (const ch of str) {
    if (ch !== '1') break;
    bytes.unshift(0);
  }
  return Uint8Array.from(bytes);
}

// The p256-pub multicodec, as an unsigned varint (0x1200).
const P256_MULTICODEC = Uint8Array.from([0x80, 0x24]);
// P-256: y² = x³ - 3x + b over p (p ≡ 3 mod 4, so a square root is a^((p+1)/4)).
const P256_P = 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffffn;
const P256_B = 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604bn;

function modPow(base, exp, mod) {
  let result = 1n;
  let b = ((base % mod) + mod) % mod;
  let e = exp;
  while (e > 0n) {
    if (e & 1n) result = (result * b) % mod;
    b = (b * b) % mod;
    e >>= 1n;
  }
  return result;
}

const bytesToBig = (bytes) => bytes.reduce((n, b) => n * 256n + BigInt(b), 0n);
function bigToBytes(n, length) {
  const out = new Uint8Array(length);
  for (let i = length - 1; i >= 0; i--) {
    out[i] = Number(n & 0xffn);
    n >>= 8n;
  }
  return out;
}

/** 0x04 || x || y (65 bytes) to 0x02/0x03 || x (33 bytes). */
function compressP256(raw) {
  if (!(raw instanceof Uint8Array) || raw.length !== 65 || raw[0] !== 0x04) {
    throw new Error('expected an uncompressed P-256 point');
  }
  const out = new Uint8Array(33);
  out[0] = raw[64] & 1 ? 0x03 : 0x02;
  out.set(raw.subarray(1, 33), 1);
  return out;
}

/** 0x02/0x03 || x (33 bytes) back to 0x04 || x || y, checking the point is on the curve. */
function decompressP256(comp) {
  if (!(comp instanceof Uint8Array) || comp.length !== 33 || (comp[0] !== 0x02 && comp[0] !== 0x03)) {
    throw new Error('expected a compressed P-256 point');
  }
  const x = bytesToBig(comp.subarray(1));
  if (x >= P256_P) throw new Error('x is not a field element');
  const rhs = (((x * x * x - 3n * x + P256_B) % P256_P) + P256_P) % P256_P;
  let y = modPow(rhs, (P256_P + 1n) / 4n, P256_P);
  if ((y * y) % P256_P !== rhs) throw new Error('not a point on P-256');
  if (Number(y & 1n) !== (comp[0] & 1)) y = P256_P - y;
  const out = new Uint8Array(65);
  out[0] = 0x04;
  out.set(bigToBytes(x, 32), 1);
  out.set(bigToBytes(y, 32), 33);
  return out;
}

/** The did:key of an uncompressed P-256 public key: z + base58btc(0x80 0x24 || compressed point). */
function didKeyFromPublicKey(raw) {
  const comp = compressP256(raw);
  const bytes = new Uint8Array(P256_MULTICODEC.length + comp.length);
  bytes.set(P256_MULTICODEC, 0);
  bytes.set(comp, P256_MULTICODEC.length);
  return `did:key:z${base58btcEncode(bytes)}`;
}

/** The uncompressed public key a P-256 did:key names (throws for any other key type). */
function publicKeyFromDidKey(did) {
  if (typeof did !== 'string' || !did.startsWith('did:key:z')) throw new Error('not a did:key');
  const bytes = base58btcDecode(did.slice('did:key:z'.length));
  if (bytes.length !== 35 || bytes[0] !== P256_MULTICODEC[0] || bytes[1] !== P256_MULTICODEC[1]) {
    throw new Error('not a P-256 did:key');
  }
  return decompressP256(bytes.subarray(2));
}

// ─── the credential's request signature (RFC 9421) ──────────────────────────

const CREDENTIAL_SCHEME = 'Atproto-Space-Credential';
const SIGNATURE_LABEL = 'atproto-space-credential';
// Exactly the canonical form the verifier rebuilds: the two covered fields, in
// order, and the tag. No created, expires, nonce, alg or keyid.
const SIGNATURE_PARAMS = '("authorization" "atproto-space-audience");tag="atproto-space-credential"';

/** The bytes signed, as a string: LF-joined, values trimmed, no trailing newline. */
function signatureBase(authorization, audience) {
  return [
    `"authorization": ${String(authorization).trim()}`,
    `"atproto-space-audience": ${String(audience).trim()}`,
    `"@signature-params": ${SIGNATURE_PARAMS}`,
  ].join('\n');
}

/**
 * A fresh P-256 key for one credential: its did:key, and a signer giving the
 * raw 64-byte r||s (IEEE P1363, which WebCrypto's ECDSA output already is)
 * over SHA-256 of the data. The private key is non-extractable.
 */
async function newCredentialKey(subtle = globalThis.crypto.subtle) {
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign', 'verify']);
  const raw = new Uint8Array(await subtle.exportKey('raw', pair.publicKey));
  return {
    did: didKeyFromPublicKey(raw),
    publicKey: pair.publicKey,
    sign: async (data) => new Uint8Array(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey, data)),
  };
}

/** The four headers a credentialed request carries, for one audience DID. */
async function credentialHeaders(entry, audience) {
  const authorization = `${CREDENTIAL_SCHEME} ${entry.credential}`;
  const sig = await entry.key.sign(new TextEncoder().encode(signatureBase(authorization, audience)));
  if (!(sig instanceof Uint8Array) || sig.length !== 64) throw new Error('a P-256 signature is 64 bytes');
  return {
    authorization,
    'atproto-space-audience': audience,
    'signature-input': `${SIGNATURE_LABEL}=${SIGNATURE_PARAMS}`,
    signature: `${SIGNATURE_LABEL}=:${Buffer.from(sig).toString('base64')}:`,
  };
}

// The MAC a credentialed getRecord, getRepo, listRepoOps or getLatestCommit
// must ask for (@atproto/space src/mac.ts; the alpha PDS answers 400
// BadSpaceMac without it): an RFC 8941 dictionary naming the MAC type, its
// version (1 for both types on this alpha) and a fresh P-256 did:key the host
// derives the MAC's secret from. The MAC that comes back
// (Atproto-Space-Mac) is not checked here: the backend only shows records,
// as listRecords gives them with no MAC at all.
const WANT_MAC_HEADER = 'atproto-space-want-mac';
const RECORD_MAC_TYPE = 'atproto-space-record';
const MAC_VERSION = 1;

/** The Atproto-Space-Want-Mac value for `type` and a P-256 did:key, as @atproto/space#formatWantMacHeader writes it. */
function wantMacHeader(type, keyShare) {
  if (!/^did:key:z[1-9A-HJ-NP-Za-km-z]+$/.test(keyShare)) throw new Error('key_share must be a did:key');
  return `type="${type}", ver=${MAC_VERSION}, key_share="${keyShare}"`;
}

/** A JWT's `exp` (seconds), or null. Read only to know when to re-mint; never trusted for access. */
function jwtExp(jwt) {
  try {
    const payload = JSON.parse(Buffer.from(String(jwt).split('.')[1], 'base64url').toString('utf8'));
    return Number.isFinite(payload?.exp) ? payload.exp : null;
  } catch {
    return null;
  }
}

// Which DID a credentialed request is addressed to: the repo it reads for the
// repo methods, the space's authority for the space host's own.
const REPO_METHODS = new Set(
  ['getRecord', 'listRecords', 'getRepo', 'listRepoOps', 'getLatestCommit', 'getBlob', 'listBlobs'].map(
    (m) => `com.atproto.space.${m}`
  )
);
const HOST_METHODS = new Set(['listRepos', 'registerNotify', 'unregisterNotify'].map((m) => `com.atproto.space.${m}`));

function audienceFor(nsid, { space, repo } = {}) {
  if (REPO_METHODS.has(nsid)) {
    if (!isDid(repo)) throw new Error(`${nsid} is addressed to its repo, and none was given`);
    return repo;
  }
  if (HOST_METHODS.has(nsid)) {
    const parsed = parseSpaceUri(space);
    if (!parsed) throw new Error(`${nsid} is addressed to the space's authority, and the space didn't parse`);
    return parsed.authority;
  }
  throw new Error(`${nsid} is not called with a space credential`);
}

// ─── refusals ───────────────────────────────────────────────────────────────

/** A definite answer that a space can't be read, as a code (never a host's text). */
class SpaceRefusal extends Error {
  constructor(code) {
    super(`space refused: ${code}`);
    this.name = 'SpaceRefusal';
    this.refused = code;
  }
}

const REFUSAL_CODES = Object.freeze([
  'unsupported', // the user's PDS (or the authority's) doesn't serve spaces
  'scope', // the session's grant doesn't cover the space: sign in again
  'not-member', // the authority won't issue a credential to this user
  'deleted', // the space was deleted
  'app-refused', // the space admits only certain apps
  'version', // the hosts disagree on the alpha's shape (a token or credential they can't use)
  'deactivated', // an Open Social group that is switched off
  'unknown-host', // a hosted group's authority isn't a group on a configured host
]);

const NOT_IMPLEMENTED = new Set(['MethodNotImplemented', 'XRPCNotSupported', 'NotImplemented']);
const SCOPE_ERRORS = new Set(['ScopeMissingError', 'InsufficientScope']);

/** getDelegationToken's error as a refusal code, or null for a plain failure. */
function delegationRefusal(err) {
  const status = err?.status;
  const code = err?.error;
  if (status === 501 || NOT_IMPLEMENTED.has(code)) return 'unsupported';
  if (status === 404 && (!code || code === 'NotFound' || NOT_IMPLEMENTED.has(code))) return 'unsupported';
  if (status === 403 && (SCOPE_ERRORS.has(code) || /missing required scope/i.test(err?.message || ''))) return 'scope';
  if (SCOPE_ERRORS.has(code)) return 'scope';
  return null;
}

/**
 * getSpaceCredential's (or listRepos') error as a refusal code: 'retry' for a
 * delegation token the authority couldn't use (mint a fresh one once), null
 * for a plain failure.
 */
function credentialRefusal(err) {
  const status = err?.status;
  const code = err?.error;
  // A refused user is told SpaceNotFound on this alpha, so a refusal doesn't
  // say whether the space exists. Older hosts named the perimeter.
  if (code === 'SpaceNotFound' || code === 'UserNotAuthorized' || code === 'NotAuthorized') return 'not-member';
  if (code === 'SpaceDeleted') return 'deleted';
  if (code === 'AppNotAuthorized' || code === 'InvalidClientAttestation') return 'app-refused';
  // Covers BadJwtAudience (an authority on another alpha expects another aud),
  // JwtReplayed and an expired token: the authority wraps them all.
  if (code === 'InvalidDelegationToken') return 'retry';
  if (status === 501 || NOT_IMPLEMENTED.has(code)) return 'unsupported';
  if (status === 404 && (!code || code === 'NotFound')) return 'unsupported';
  return null;
}

// ─── the OAuth grant a session holds ────────────────────────────────────────

const SPACE_ACTIONS = ['read_self', 'read', 'create', 'update', 'delete'];
const SPACE_DEFAULT_ACTIONS = ['read', 'create', 'update', 'delete'];
const SPACE_MANAGE_OPS = ['create', 'update', 'delete'];
const SPACE_PARAMS = new Set(['authority', 'skey', 'collection', 'action', 'manage']);

/**
 * One `space:` scope value as @atproto/oauth-scopes (the Oct 29 alpha) reads
 * it: `space:<type>[?authority=…][&skey=…][&collection=…][&action=…][&manage=…]`,
 * authority defaulting to `self`, skey to `*`, actions to read/create/update/
 * delete, collections and manage to none. Null for anything it would refuse
 * (an unknown param makes the whole value unparseable).
 */
function parseSpaceGrant(value) {
  if (typeof value !== 'string' || !value.startsWith('space:')) return null;
  const q = value.indexOf('?');
  let type;
  try {
    type = decodeURIComponent(value.slice('space:'.length, q === -1 ? undefined : q));
  } catch {
    return null;
  }
  if (type !== '*' && !isNsid(type)) return null;
  const params = new URLSearchParams(q === -1 ? '' : value.slice(q + 1));
  for (const key of params.keys()) if (!SPACE_PARAMS.has(key)) return null;
  const single = (key, fallback) => {
    const all = params.getAll(key);
    if (all.length > 1) return undefined;
    return all.length ? all[0] : fallback;
  };
  const authority = single('authority', 'self');
  const skey = single('skey', '*');
  if (authority === undefined || skey === undefined) return null;
  if (authority !== '*' && authority !== 'self' && !isDid(authority)) return null;
  if (skey !== '*' && !isRecordKey(skey)) return null;
  const collection = params.has('collection') ? params.getAll('collection') : null;
  if (collection && collection.some((c) => c !== '*' && !isNsid(c))) return null;
  const action = params.has('action') ? params.getAll('action') : SPACE_DEFAULT_ACTIONS;
  if (action.some((a) => !SPACE_ACTIONS.includes(a))) return null;
  const manage = params.has('manage') ? params.getAll('manage') : null;
  if (manage && manage.some((m) => !SPACE_MANAGE_OPS.includes(m))) return null;
  return { type, authority, skey, collection, action, manage };
}

/** The `space:` grants in a scope string (the granted one, from the token set). */
function parseSpaceGrants(scope) {
  if (typeof scope !== 'string') return [];
  return scope
    .split(/\s+/)
    .map(parseSpaceGrant)
    .filter(Boolean);
}

/**
 * Does a grant cover a target ({ type, authority, skey } and either
 * { action, collection } or { manage })? As the alpha's matcher, except that
 * an unresolved `self` reads as the user (the provider resolves it when it
 * issues the token, so a granted scope normally carries the DID already).
 */
function grantMatches(grant, target, userDid) {
  const authority = grant.authority === 'self' ? userDid : grant.authority;
  if (grant.type !== '*' && grant.type !== target.type) return false;
  if (authority !== '*' && authority !== target.authority) return false;
  if (grant.skey !== '*' && grant.skey !== target.skey) return false;
  if (target.action == null) return Array.isArray(grant.manage) && grant.manage.includes(target.manage);
  if (target.action === 'read') return grant.action.includes('read');
  if (target.action === 'read_self') return grant.action.includes('read') || grant.action.includes('read_self');
  if (!grant.action.includes(target.action)) return false;
  return Array.isArray(grant.collection) && (grant.collection.includes('*') || grant.collection.includes(target.collection));
}

// A stand-in for "someone else's DID": only a grant with authority=* (or that
// exact DID) covers it, which is what reading other people's groups needs.
const OTHER_AUTHORITY = 'did:web:other-authority.invalid';
const ANY_SKEY = '3zzzzzzzzzzzz';

function coverageTargets(type, userDid) {
  const writes = (authority, skey) =>
    (SPACE_COLLECTIONS[type] || []).flatMap((collection) =>
      ['create', 'update', 'delete'].map((action) => ({ type, authority, skey, action, collection }))
    );
  if (type === SPACE_TYPES.personal) {
    return [
      { type, authority: userDid, skey: 'self', manage: 'create' },
      { type, authority: userDid, skey: 'self', action: 'read_self' },
      ...writes(userDid, 'self'),
    ];
  }
  if (type === SPACE_TYPES.group) {
    return [
      ...SPACE_MANAGE_OPS.map((manage) => ({ type, authority: userDid, skey: ANY_SKEY, manage })),
      { type, authority: OTHER_AUTHORITY, skey: ANY_SKEY, action: 'read' },
      ...writes(OTHER_AUTHORITY, ANY_SKEY),
    ];
  }
  if (type === SPACE_TYPES.hostedGroup) {
    return [{ type, authority: OTHER_AUTHORITY, skey: 'self', action: 'read' }, ...writes(OTHER_AUTHORITY, 'self')];
  }
  return [];
}

/**
 * What a granted scope lets the app do with each space type, pure:
 *   personal     make your private space, read it and write every collection
 *   group        make and manage your own groups, read anyone's, write every
 *                collection (membership included) in anyone's
 *   hostedGroup  read any group's space of that type and write every collection
 * `any` is "the scope holds a space: grant at all"; `wildcard` a `space:*` one.
 */
function spaceCoverage(scope, userDid) {
  const grants = parseSpaceGrants(scope);
  const covers = (type) =>
    grants.length > 0 && coverageTargets(type, userDid).every((t) => grants.some((g) => grantMatches(g, t, userDid)));
  return {
    any: grants.length > 0,
    wildcard: grants.some((g) => g.type === '*'),
    personal: covers(SPACE_TYPES.personal),
    group: covers(SPACE_TYPES.group),
    hostedGroup: covers(SPACE_TYPES.hostedGroup),
  };
}

// ─── what the proxy lets the browser call ───────────────────────────────────

const PERSONAL_POLICY = 'com.atproto.personalspace.policy';
const MEMBER_POLICY = 'com.atproto.memberspace.policy';

// The space methods the frontend makes through /oauth/proxy, and the shape of
// each. Anything else in these namespaces is refused, among them the ones only
// the backend or a server makes: getDelegationToken, getSpaceCredential,
// importRepo, importSpaceMeta, exportSpaceMeta, removeWriter, registerNotify,
// unregisterNotify, applyWrites.
const SPACE_PROXY_METHODS = Object.freeze({
  'com.atproto.space.createRecord': { http: 'POST', kind: 'write' },
  'com.atproto.space.putRecord': { http: 'POST', kind: 'write' },
  'com.atproto.space.deleteRecord': { http: 'POST', kind: 'write' },
  'com.atproto.space.getRecord': { http: 'GET', kind: 'read' },
  'com.atproto.space.listRecords': { http: 'GET', kind: 'read' },
  'com.atproto.space.clearRecords': { http: 'POST', kind: 'clear' },
  'com.atproto.space.listSpaces': { http: 'GET', kind: 'list' },
  'com.atproto.space.createSpace': { http: 'POST', kind: 'create' },
  'com.atproto.space.updateSpace': { http: 'POST', kind: 'policy' },
  'com.atproto.space.deleteSpace': { http: 'POST', kind: 'manage' },
  'com.atproto.space.getSpace': { http: 'GET', kind: 'manage' },
  'com.atproto.memberspace.putMember': { http: 'POST', kind: 'member' },
  'com.atproto.memberspace.removeMember': { http: 'POST', kind: 'member' },
  'com.atproto.memberspace.listMembers': { http: 'GET', kind: 'member' },
});

const isSpaceNsid = (nsid) =>
  typeof nsid === 'string' && /^com\.atproto\.(space|memberspace|managedspace|personalspace|simplespace)\./.test(nsid);

/** A policy the app may set on a space it owns: never a public one. */
function policyRefusal(type, policy) {
  if (!policy || typeof policy !== 'object' || Array.isArray(policy)) return 'a policy object is required';
  if (type === SPACE_TYPES.personal) {
    return policy.$type === PERSONAL_POLICY ? null : `a personal space takes ${PERSONAL_POLICY}`;
  }
  if (type === SPACE_TYPES.group) {
    if (policy.$type !== MEMBER_POLICY) return `a group takes ${MEMBER_POLICY}`;
    if (policy.publicRead === true || policy.publicWrite === true) return 'a group is never open to everyone';
    return null;
  }
  return 'this space type is not made or changed by the app';
}

/**
 * Pure: may the browser make this space call? `{ ok: true }` or
 * `{ ok: false, status, code, error }` with a fixed message.
 * `args` is the query for a GET, the body for a POST.
 */
function checkSpaceCall(nsid, { httpMethod, args, userDid } = {}) {
  const deny = (error, status = 400, code = 'InvalidRequest') => ({ ok: false, status, code, error });
  const rule = SPACE_PROXY_METHODS[nsid];
  if (!rule) return deny(`${nsid} is not offered through this proxy`, 400, 'MethodNotSupported');
  if (httpMethod !== rule.http) return deny(`${nsid} is a ${rule.http}`, 405, 'MethodNotAllowed');
  const a = args && typeof args === 'object' && !Array.isArray(args) ? args : null;
  if (!a) return deny('the call has no parameters');

  if (rule.kind === 'list' || rule.kind === 'create') {
    const type = a.spaceType;
    if (typeof type !== 'string' || !isAppSpaceType(type)) return deny('spaceType must be one of the app\'s space types');
    if (rule.kind === 'list') {
      if (a.did !== undefined && !isDid(a.did)) return deny('did must be a DID');
      return { ok: true, type };
    }
    if (type === SPACE_TYPES.hostedGroup) return deny('a group host makes that space');
    if (type === SPACE_TYPES.personal && a.skey !== 'self') return deny('the personal space is at skey self');
    if (a.skey !== undefined && !isRecordKey(a.skey)) return deny('skey must be a record key');
    const why = policyRefusal(type, a.policy);
    return why ? deny(why) : { ok: true, type };
  }

  const parsed = parseAppSpace(a.space);
  if (!parsed) return deny('space must be a space of one of the app\'s types');
  const { type } = parsed;

  switch (rule.kind) {
    case 'write': {
      if (a.repo !== userDid) return deny('repo must be your own');
      if (!(SPACE_COLLECTIONS[type] || []).includes(a.collection)) return deny('that collection is not declared by this space type');
      if (nsid !== 'com.atproto.space.deleteRecord' && (a.record == null || typeof a.record !== 'object')) {
        return deny('a record is required');
      }
      return { ok: true, type };
    }
    case 'read': {
      if (a.collection !== undefined && !readableCollections(type).includes(a.collection)) {
        return deny('that collection is not declared by this space type');
      }
      return { ok: true, type };
    }
    case 'clear':
      return a.repo === userDid ? { ok: true, type } : deny('repo must be your own');
    case 'policy': {
      const why = policyRefusal(type, a.policy);
      return why ? deny(why) : { ok: true, type };
    }
    case 'manage':
      return type === SPACE_TYPES.hostedGroup ? deny('a group host manages that space') : { ok: true, type };
    case 'member':
      if (type !== SPACE_TYPES.group) return deny('only a group has a member list');
      if ((nsid.endsWith('.putMember') || nsid.endsWith('.removeMember')) && !isDid(a.did)) return deny('did must be a DID');
      if (a.did === userDid && nsid.endsWith('.putMember')) return deny('the owner is always in their group');
      return { ok: true, type };
    default:
      return deny(`${nsid} is not offered through this proxy`, 400, 'MethodNotSupported');
  }
}

// ─── /spaces/read's request ─────────────────────────────────────────────────

const MAX_DIDS = 500;

/**
 * Pure: the read request, checked. `{ ok: true, space, type, authority,
 * collections, dids, record }` (record null unless one record is asked for)
 * or `{ ok: false, error }`.
 */
function validateReadRequest(body) {
  const b = body && typeof body === 'object' && !Array.isArray(body) ? body : null;
  if (!b) return { ok: false, error: 'A JSON body is required' };
  const parsed = parseAppSpace(typeof b.space === 'string' ? b.space.trim() : b.space);
  if (!parsed) return { ok: false, error: 'space must be a space of one of the app\'s types' };
  const allowed = readableCollections(parsed.type);
  let record = null;
  if (b.record !== undefined && b.record !== null) {
    const r = b.record && typeof b.record === 'object' && !Array.isArray(b.record) ? b.record : null;
    if (!r || !isDid(r.did) || !isRecordKey(r.rkey) || typeof r.collection !== 'string') {
      return { ok: false, error: 'record must be { did, collection, rkey }' };
    }
    if (!allowed.includes(r.collection)) return { ok: false, error: 'A collection is not one this space type declares' };
    record = { did: r.did, collection: r.collection, rkey: r.rkey };
  }
  const raw = Array.isArray(b.collections) ? b.collections : typeof b.collection === 'string' ? [b.collection] : record ? [record.collection] : null;
  if (!raw || raw.length === 0) return { ok: false, error: 'At least one collection is required' };
  const collections = [...new Set(raw)];
  if (collections.some((c) => typeof c !== 'string' || !allowed.includes(c))) {
    return { ok: false, error: 'A collection is not one this space type declares' };
  }
  if (record && (collections.length !== 1 || collections[0] !== record.collection)) {
    return { ok: false, error: 'With a record, collections names only its collection' };
  }
  let dids = null;
  if (b.dids !== undefined && b.dids !== null) {
    if (!Array.isArray(b.dids) || b.dids.length > MAX_DIDS || b.dids.some((d) => !isDid(d))) {
      return { ok: false, error: `dids must be at most ${MAX_DIDS} DIDs` };
    }
    dids = [...new Set(b.dids)];
    if (record && !dids.includes(record.did)) return { ok: false, error: 'The record\'s did must be one of dids' };
  }
  return { ok: true, space: parsed.spaceUri, type: parsed.type, authority: parsed.authority, collections, dids, record };
}

// ─── outbound requests ──────────────────────────────────────────────────────

/** A request the backend wouldn't make, or a host that didn't answer usefully, as a code. */
class OutboundError extends Error {
  constructor(code, message) {
    super(message || code);
    this.name = 'OutboundError';
    this.code = code;
  }
}

const OUTBOUND_TIMEOUT_MS = 10_000;
const OUTBOUND_MAX_BYTES = 5 * 1024 * 1024;
const OUTBOUND_BUDGET = 200;

/** An IPv6 address as its eight 16-bit groups (an embedded dotted IPv4 tail folded in), or null. */
function ipv6Groups(ip) {
  let h = String(ip).toLowerCase().split('%')[0];
  const tail = h.match(/^(.*:)(\d+\.\d+\.\d+\.\d+)$/);
  if (tail) {
    if (net.isIP(tail[2]) !== 4) return null;
    const [a, b, c, d] = tail[2].split('.').map(Number);
    h = `${tail[1]}${((a << 8) | b).toString(16)}:${((c << 8) | d).toString(16)}`;
  }
  const halves = h.split('::');
  if (halves.length > 2) return null;
  const part = (s) => (s ? s.split(':') : []);
  const head = part(halves[0]);
  const rest = halves.length === 2 ? part(halves[1]) : [];
  const fill = halves.length === 2 ? 8 - head.length - rest.length : 0;
  if (fill < 0 || (halves.length === 1 && head.length !== 8)) return null;
  const groups = [...head, ...Array(fill).fill('0'), ...rest].map((g) => (/^[0-9a-f]{1,4}$/.test(g) ? parseInt(g, 16) : NaN));
  return groups.length === 8 && groups.every(Number.isInteger) ? groups : null;
}

/** The IPv4 address in two 16-bit groups, dotted. */
const v4Of = (hi, lo) => `${hi >> 8}.${hi & 0xff}.${lo >> 8}.${lo & 0xff}`;

/** An address no request may reach: loopback, private, link-local, CGNAT, multicast, reserved. */
function isPrivateAddress(ip) {
  const v = net.isIP(ip);
  if (v === 4) {
    const [a, b, c] = ip.split('.').map(Number);
    if (a === 0 || a === 10 || a === 127) return true;
    if (a === 100 && b >= 64 && b <= 127) return true;
    if (a === 169 && b === 254) return true;
    if (a === 172 && b >= 16 && b <= 31) return true;
    if (a === 192 && b === 168) return true;
    if (a === 192 && b === 0 && (c === 0 || c === 2)) return true;
    if (a === 198 && (b === 18 || b === 19)) return true;
    if (a === 198 && b === 51 && c === 100) return true;
    if (a === 203 && b === 0 && c === 113) return true;
    if (a >= 224) return true;
    return false;
  }
  if (v === 6) {
    // Read as groups, so every way of writing an address (zeros spelled out,
    // an IPv4 tail) is judged the same.
    const g = ipv6Groups(ip);
    if (!g) return true;
    const zeros = (from, to) => g.slice(from, to).every((x) => x === 0);
    if (zeros(0, 5)) {
      // ::/96 (unspecified, loopback, IPv4-compatible) and ::ffff:0:0/96 (IPv4-mapped)
      if (g[5] === 0) return true;
      if (g[5] === 0xffff) return isPrivateAddress(v4Of(g[6], g[7]));
    }
    if (zeros(0, 4) && g[4] === 0xffff && g[5] === 0) return true; // ::ffff:0:a.b.c.d (SIIT)
    if (g[0] === 0x64 && g[1] === 0xff9b) {
      // NAT64: the well-known prefix carries a v4 address; the local-use one is local
      return zeros(2, 6) ? isPrivateAddress(v4Of(g[6], g[7])) : true;
    }
    if (g[0] === 0x2002) return isPrivateAddress(v4Of(g[1], g[2])); // 6to4
    if (g[0] === 0x2001 && g[1] === 0) return true; // Teredo
    if (g[0] === 0x2001 && g[1] === 0xdb8) return true; // documentation
    if (g[0] === 0x100 && zeros(1, 4)) return true; // discard
    if ((g[0] & 0xfe00) === 0xfc00) return true; // fc00::/7 unique local
    if ((g[0] & 0xffc0) === 0xfe80) return true; // fe80::/10 link-local
    if ((g[0] & 0xffc0) === 0xfec0) return true; // fec0::/10 site-local
    if ((g[0] & 0xff00) === 0xff00) return true; // multicast
    return false;
  }
  return true; // not an address at all: refuse
}

const lookupCache = new Map(); // hostname -> { addresses, at }
const LOOKUP_TTL_MS = 5 * 60 * 1000;

async function defaultLookup(hostname) {
  const out = await dns.promises.lookup(hostname, { all: true, verbatim: true });
  return out.map((r) => r.address);
}

/**
 * The host's addresses (cached a few minutes), refusing any name that reaches
 * a private one. A lookup is waited on only until `signal` aborts.
 */
async function assertPublicHost(hostname, lookup, signal = null) {
  const hit = lookupCache.get(hostname);
  let addresses = hit && Date.now() - hit.at < LOOKUP_TTL_MS ? hit.addresses : null;
  if (!addresses) {
    try {
      addresses = await untilAborted(Promise.resolve().then(() => lookup(hostname)), signal);
    } catch {
      if (signal?.aborted) throw new OutboundError('timeout', `no answer resolving ${hostname} in time`);
      throw new OutboundError('unreachable', `could not resolve ${hostname}`);
    }
    if (lookupCache.size > 2000) lookupCache.clear();
    lookupCache.set(hostname, { addresses, at: Date.now() });
  }
  if (!addresses.length || addresses.some(isPrivateAddress)) {
    throw new OutboundError('blocked-host', `${hostname} resolves to an address the backend won't call`);
  }
}

/** Read a body up to `max` bytes, as text. */
async function readCapped(res, max) {
  const declared = Number(res.headers?.get?.('content-length'));
  if (Number.isFinite(declared) && declared > max) throw new OutboundError('too-large');
  if (!res.body || typeof res.body.getReader !== 'function') {
    const text = await res.text();
    if (Buffer.byteLength(text) > max) throw new OutboundError('too-large');
    return text;
  }
  const reader = res.body.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > max) {
      try {
        await reader.cancel();
      } catch {}
      throw new OutboundError('too-large');
    }
    chunks.push(value);
  }
  return Buffer.concat(chunks.map((c) => Buffer.from(c))).toString('utf8');
}

/**
 * One request to a host the user didn't pick for us: the host rules, a
 * resolved-address check, no redirects, a timeout, a byte cap, and one unit
 * of the request's budget. Resolves `{ status, ok, json }` (json null when the
 * body isn't JSON); throws OutboundError when the request can't be made or
 * doesn't complete. The request resolves the name again itself; a name whose
 * answer changes in between (DNS rebinding) still has to pass TLS for that
 * name on port 443 to reach anything.
 *
 * `ctx.signal` (a whole read's deadline) bounds the lookup, the request and
 * its body together with the per-request timeout; once it has aborted, no
 * request starts and none spends the budget.
 */
async function safeFetch(rawUrl, init, ctx) {
  const url = outboundUrl(rawUrl, { allowInsecure: !!ctx.allowInsecure });
  if (!url) throw new OutboundError('blocked-host', `the backend won't call ${String(rawUrl).slice(0, 200)}`);
  if (ctx.signal?.aborted) throw new OutboundError('timeout', 'out of time');
  if (ctx.budget) {
    if (ctx.budget.left <= 0) throw new OutboundError('budget');
    ctx.budget.left -= 1;
  }
  const signal = anySignal([ctx.signal, AbortSignal.timeout(ctx.timeoutMs || OUTBOUND_TIMEOUT_MS)]);
  if (!ctx.allowInsecure && ctx.lookup) await assertPublicHost(url.hostname, ctx.lookup, signal);
  let res;
  try {
    res = await untilAborted(ctx.fetch(url.href, { ...init, redirect: 'error', signal }), signal);
  } catch (err) {
    throw new OutboundError(isAbortError(err) || signal.aborted ? 'timeout' : 'unreachable', err?.message);
  }
  let text;
  try {
    text = await untilAborted(readCapped(res, ctx.maxBytes || OUTBOUND_MAX_BYTES), signal);
  } catch (err) {
    if (err instanceof OutboundError) throw err;
    throw new OutboundError(isAbortError(err) || signal.aborted ? 'timeout' : 'unreachable', err?.message);
  }
  let json = null;
  if (text) {
    try {
      json = JSON.parse(text);
    } catch {
      json = null;
    }
  }
  return { status: res.status, ok: res.ok, json };
}

/** An XRPC error body as { status, error } (the message is dropped: it is a remote's text). */
const xrpcErrorOf = (res) => ({ status: res.status, error: typeof res.json?.error === 'string' ? res.json.error : undefined });

// ─── identity ───────────────────────────────────────────────────────────────

const PLC_RE = /^did:plc:[a-z2-7]{24}$/;
const WEB_RE = /^did:web:([a-zA-Z0-9.-]+)(%3[aA]\d{1,5})?$/;

/** Where a DID's document is, or null for a DID this backend won't resolve (pure). */
function didDocumentUrl(did, { plcUrl = 'https://plc.directory', allowInsecure = false } = {}) {
  if (PLC_RE.test(did)) return `${plcUrl.replace(/\/+$/, '')}/${did}`;
  const web = WEB_RE.exec(did);
  if (!web) return null;
  const host = web[1].toLowerCase();
  const port = web[2] ? web[2].slice(3) : '';
  if (port && !allowInsecure) return null;
  const local = host === 'localhost' || host.endsWith('.localhost');
  const scheme = allowInsecure && local ? 'http' : 'https';
  return `${scheme}://${host}${port ? `:${port}` : ''}/.well-known/did.json`;
}

/** The `#atproto_pds` origin a DID document names, if it passes the host rules (pure). */
function pdsFromDocument(doc, did, { allowInsecure = false } = {}) {
  if (!doc || typeof doc !== 'object' || doc.id !== did) return null;
  const services = Array.isArray(doc.service) ? doc.service : [];
  const hit = services.find((s) => s && (s.id === '#atproto_pds' || s.id === `${did}#atproto_pds`));
  if (!hit || typeof hit.serviceEndpoint !== 'string') return null;
  const url = outboundUrl(hit.serviceEndpoint, { allowInsecure });
  return url ? url.origin : null;
}

// ─── bounded concurrency ────────────────────────────────────────────────────

/** Run `fn` over `items`, at most `limit` at once; a rejection resolves to `{ error }`. */
async function pooled(items, limit, fn) {
  const results = new Array(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.min(limit, items.length) }, async () => {
    for (;;) {
      const i = next++;
      if (i >= items.length) return;
      try {
        results[i] = await fn(items[i]);
      } catch (error) {
        results[i] = { error };
      }
    }
  });
  await Promise.all(workers);
  return results;
}

// ─── the sign-in that refused spaces ────────────────────────────────────────

// The key under which the OAuth state table (lib/oauth-storage.js#stateStore,
// a key/value store with a TTL) remembers that an account's last sign-in fell
// back to the base scope because its authorization server refused the space
// grants. The library only ever reads its own random keys, so a prefixed key
// can't collide (the callback replay notes use `done:` the same way).
const spacesRefusedKey = (did) => `spaces-refused:${did}`;

// ─── a per-user limit ───────────────────────────────────────────────────────

/**
 * At most `max` calls per key in each `windowMs`. Per serverless instance, so
 * it bounds a burst from one account on one instance, not a global rate.
 */
function createRateLimiter({ max, windowMs, now = Date.now, maxKeys = 10_000 }) {
  const windows = new Map(); // key -> { start, count }
  return {
    take(key) {
      const t = now();
      let w = windows.get(key);
      if (!w || t - w.start >= windowMs) {
        if (windows.size >= maxKeys) windows.clear();
        w = { start: t, count: 0 };
        windows.set(key, w);
      }
      w.count += 1;
      return w.count <= max;
    },
  };
}

// ─── credentials and the assembled read ─────────────────────────────────────

// A credential lives 600 s by default (3600 s at most). Reuse it until a
// minute before it ends, so none expires mid-request.
const CREDENTIAL_MARGIN_MS = 60_000;
const DEFAULT_CREDENTIAL_LIFE_S = 600;
const MAX_CACHED_CREDENTIALS = 500;
const PDS_CACHE_TTL_MS = 10 * 60 * 1000;

const LIST_REPOS_LIMIT = 1000;
const MAX_WRITER_PAGES = 5;
const MAX_WRITERS = 1000;
// listRecords' largest page (the lexicon allows 1 to 1000). A page over the
// per-request byte cap is asked for again at half the size, down to one record.
const LIST_RECORDS_LIMIT = 1000;
const MIN_LIST_RECORDS_LIMIT = 1;
// Pages per writer and collection (per writer, when the read lists unfiltered).
const MAX_RECORD_PAGES = 10;
// A read of this many collections or fewer lists each one by itself
// (listRecords' `collection` takes one NSID), so a writer's entries never
// stand between the read and their challenges, notes or members.
const MAX_FILTERED_COLLECTIONS = 3;
const MAX_RECORDS = 20_000;
// The assembled answer stays well under a Vercel function's 4.5 MB response
// limit: past this many bytes of records the read stops and says truncated.
const MAX_RECORD_BYTES = 3_500_000;
const READ_CONCURRENCY = 8;
// One read, from the request's start: under a function's 30 s (vercel.json),
// with room for the session checks before it and the answer after.
const READ_DEADLINE_MS = 20_000;
// Rounds after the first, in which writers cut short by their share go on
// with what the others left. None begins with less than TOPUP_MIN_LEFT_MS to go.
const MAX_TOPUP_ROUNDS = 3;
const TOPUP_MIN_LEFT_MS = 1_000;
// Records a page brought past a writer's share are kept, to go on from in a
// later round, up to this many bytes across the read.
const MAX_HELD_BYTES = 16 * 1024 * 1024;
// A share with fewer bytes than this left asks for no more pages.
const MIN_SHARE_BYTES = 128;

/**
 * Why a writer's records are missing or incomplete, as /spaces/read's
 * `failures: [{ did, code, collections }]` say it. `collections` names the
 * asked-for collections not read to the end for that writer (all of them
 * when the read listed the writer's repo unfiltered).
 */
const READ_FAILURE_CODES = Object.freeze([
  'unresolved', // their DID didn't lead to a usable PDS
  'timeout', // their PDS didn't answer in time, or the read's deadline came first (begun or not)
  'unreachable', // a network failure, or a 5xx
  'refused', // their PDS answered 401 or 403 to the credential
  'error', // another 4xx, or something unexpected
  'bad-response', // an answer that isn't a list of records
  'too-large', // one record over the per-request byte cap
  'truncated', // read in part: their share of the calls, records or bytes, or the page cap, ran out
  'budget', // not read at all: the read's call budget had no room for them
]);

/**
 * The credential cache, the DID cache and the read, over injectable hosts:
 * `fetch` (outbound), `lookup` (DNS, or null to skip the address check),
 * `now`, `subtle` (WebCrypto), `plcUrl`, `allowInsecure`, `budget` (calls per
 * read). The module's default instance uses the real ones.
 */
function createSpaceClient(deps = {}) {
  const fetchImpl = deps.fetch || ((...args) => globalThis.fetch(...args));
  const lookup = deps.lookup === undefined ? defaultLookup : deps.lookup;
  const now = deps.now || Date.now;
  const subtle = deps.subtle || globalThis.crypto.subtle;
  const plcUrl = deps.plcUrl || config.plcUrl;
  const allowInsecure = deps.allowInsecure ?? config.spacesAllowInsecureHosts;
  const budgetSize = deps.budget || OUTBOUND_BUDGET;

  const credentials = new Map(); // `${userDid} ${space}` -> { entry } | { pending }
  const pdsCache = new Map(); // did -> { origin, at }

  const outbound = (signal = null) => ({ fetch: fetchImpl, lookup, allowInsecure, budget: { left: budgetSize }, signal });

  /** A DID's PDS from the cache (no call), or null. */
  function cachedPds(did) {
    const hit = pdsCache.get(did);
    return hit && now() - hit.at < PDS_CACHE_TTL_MS ? hit.origin : null;
  }

  async function resolvePds(did, out) {
    const hit = cachedPds(did);
    if (hit) return hit;
    const url = didDocumentUrl(did, { plcUrl, allowInsecure });
    if (!url) throw new OutboundError('unresolved', `won't resolve ${did}`);
    const res = await safeFetch(url, { headers: { accept: 'application/did+json, application/json' } }, out);
    if (!res.ok) throw new OutboundError('unresolved', `no DID document for ${did}`);
    const origin = pdsFromDocument(res.json, did, { allowInsecure });
    if (!origin) throw new OutboundError('unresolved', `no usable #atproto_pds for ${did}`);
    if (pdsCache.size > 5000) pdsCache.clear();
    pdsCache.set(did, { origin, at: now() });
    return origin;
  }

  async function delegationToken(session, space, out) {
    let data;
    try {
      ({ data } = await rawXrpc(session, 'com.atproto.space.getDelegationToken', {
        method: 'GET',
        params: { space },
        signal: out?.signal || null,
        timeoutMs: OUTBOUND_TIMEOUT_MS,
      }));
    } catch (err) {
      if (err instanceof OutboundError) throw err; // no answer in time
      const refusal = delegationRefusal(err);
      if (refusal) throw new SpaceRefusal(refusal);
      throw err; // the user's own PDS failed: the caller decides (a dead session, a 5xx)
    }
    if (typeof data?.token !== 'string' || !data.token) throw new OutboundError('bad-response', 'no delegation token');
    return data.token;
  }

  async function mint(session, space, out) {
    const { authority } = parseSpaceUri(space);
    const pds = await resolvePds(authority, out);
    const url = `${pds}/xrpc/com.atproto.space.getSpaceCredential`;
    // A delegation token is single use and lives 60 s, and the authority
    // spends it before it checks anything else: every exchange gets a new one,
    // and a new key with it.
    for (let attempt = 0; attempt < 2; attempt++) {
      const token = await delegationToken(session, space, out);
      const key = await newCredentialKey(subtle);
      const res = await safeFetch(
        url,
        {
          method: 'POST',
          headers: { 'content-type': 'application/json', accept: 'application/json' },
          body: JSON.stringify({ space, credentialKid: key.did, delegationToken: token }),
        },
        out
      );
      if (res.ok) {
        const credential = res.json?.credential;
        if (typeof credential !== 'string' || !credential) throw new OutboundError('bad-response', 'no credential');
        const exp = jwtExp(credential) ?? Math.floor(now() / 1000) + DEFAULT_CREDENTIAL_LIFE_S;
        return { credential, exp, key };
      }
      const refusal = credentialRefusal(xrpcErrorOf(res));
      if (refusal === 'retry') {
        if (attempt === 0) continue;
        throw new SpaceRefusal('version');
      }
      if (refusal) throw new SpaceRefusal(refusal);
      throw new OutboundError(res.status >= 500 ? 'unreachable' : 'host-error', `getSpaceCredential: HTTP ${res.status}`);
    }
    throw new SpaceRefusal('version');
  }

  const live = (entry) => entry && now() < entry.exp * 1000 - CREDENTIAL_MARGIN_MS;

  /** A credential for (user, space): the cached one while it has a minute left, else a new one. */
  function getCredential(session, userDid, space, out, { force = false } = {}) {
    const key = `${userDid} ${space}`;
    const hit = credentials.get(key);
    if (!force && hit) {
      if (hit.entry && live(hit.entry)) return Promise.resolve(hit.entry);
      if (hit.pending) return hit.pending;
    }
    const pending = mint(session, space, out).then(
      (entry) => {
        if (credentials.get(key)?.pending !== pending) return entry;
        if (live(entry)) {
          if (credentials.size >= MAX_CACHED_CREDENTIALS) credentials.delete(credentials.keys().next().value);
          credentials.set(key, { entry });
        } else {
          credentials.delete(key);
        }
        return entry;
      },
      (err) => {
        if (credentials.get(key)?.pending === pending) credentials.delete(key);
        throw err;
      }
    );
    credentials.set(key, { pending });
    return pending;
  }

  /** Drop a user's cached credentials: all of them (sign-out), or one space's. */
  function evictCredentials(userDid, space) {
    for (const key of [...credentials.keys()]) {
      if (space ? key === `${userDid} ${space}` : key.startsWith(`${userDid} `)) credentials.delete(key);
    }
  }

  /** A credentialed GET, signed for `audience` (`extra`: more headers): one try, and the cached credential is left as it is. */
  async function credentialedGet(rctx, url, audience, extra = null) {
    const entry = await rctx.current;
    const headers = await credentialHeaders(entry, audience);
    return safeFetch(url, { headers: { ...extra, ...headers, accept: 'application/json' } }, rctx.out);
  }

  /**
   * A credentialed GET to the space's authority, the one host whose answer
   * says whether the credential itself is good. On a 401: mint once more for
   * this read (a new token, a new key) and try again, at most once a read. A
   * 401 or 403 that stays evicts the credential. A writer's own PDS never gets
   * this: its 401 is that host refusing, not a stale credential (the authority
   * took the same credential moments before).
   */
  async function authorityGet(rctx, url, audience) {
    for (;;) {
      const res = await credentialedGet(rctx, url, audience);
      if (res.status === 401 && !rctx.reminted) {
        rctx.reminted = true;
        evictCredentials(rctx.userDid, rctx.space);
        rctx.current = getCredential(rctx.session, rctx.userDid, rctx.space, rctx.out, { force: true });
        await rctx.current; // a refusal on the re-mint ends the read
        continue;
      }
      if (res.status === 401 || res.status === 403) evictCredentials(rctx.userDid, rctx.space);
      return res;
    }
  }

  /** The writer set: DIDs the authority has accepted writes from, deduplicated. */
  async function listWriters(rctx) {
    const { authority } = parseSpaceUri(rctx.space);
    const pds = await resolvePds(authority, rctx.out);
    const dids = [];
    const seen = new Set();
    let cursor = null;
    let truncated = false;
    for (let page = 0; ; page++) {
      if (page >= MAX_WRITER_PAGES) {
        truncated = true;
        break;
      }
      const url = new URL(`${pds}/xrpc/com.atproto.space.listRepos`);
      url.searchParams.set('space', rctx.space);
      url.searchParams.set('limit', String(LIST_REPOS_LIMIT));
      if (cursor) url.searchParams.set('cursor', cursor);
      const res = await authorityGet(rctx, url.href, authority);
      if (!res.ok) {
        const refusal = credentialRefusal(xrpcErrorOf(res));
        if (refusal && refusal !== 'retry') throw new SpaceRefusal(refusal);
        // A credential its own issuer won't take: the two ends disagree on the format.
        if (res.status === 401) throw new SpaceRefusal('version');
        throw new OutboundError(res.status >= 500 ? 'unreachable' : 'host-error', `listRepos: HTTP ${res.status}`);
      }
      const repos = Array.isArray(res.json?.repos) ? res.json.repos : null;
      if (!repos) throw new OutboundError('bad-response', 'listRepos: no repos');
      for (const r of repos) {
        if (isDid(r?.did) && !seen.has(r.did)) {
          seen.add(r.did);
          dids.push(r.did);
        }
      }
      if (dids.length > MAX_WRITERS) {
        dids.length = MAX_WRITERS;
        truncated = true;
        break;
      }
      // The cursor is the last spaceRev, sent whenever a page isn't empty: a
      // page shorter than the limit is the last one.
      const next = typeof res.json.cursor === 'string' && res.json.cursor ? res.json.cursor : null;
      if (repos.length === 0 || repos.length < LIST_REPOS_LIMIT || !next || next === cursor) break;
      cursor = next;
    }
    return { dids, truncated };
  }

  // ─── one writer ───────────────────────────────────────────────────────────
  //
  // A writer reads one task per collection (listRecords with `collection=`),
  // or a single unfiltered task: a page of each open one, then their records
  // taken a record from each collection in turn while they fit the writer's
  // share of records and bytes, so a heavy writer's entries never use up the
  // share before their tracker or participant record is in. What doesn't fit
  // waits for a later round. Every call comes out of the writer's share of
  // the call budget.

  const newTask = (collection) => ({ collection, cursor: null, limit: LIST_RECORDS_LIMIT, pages: 0, held: [], at: 0, heldBytes: 0, ended: false, capped: false, lost: false });
  /** Every record of the task's collection is in the answer. */
  const complete = (t) => t.ended && !t.lost && t.at >= t.held.length;

  /**
   * Take a writer's held records into `share` (the writer's, or the read's
   * pool), a record from each of its collections in turn, each collection's
   * in order; one that doesn't fit stops that collection, not the others.
   * True when nothing is left held.
   */
  function takeTurns(rctx, w, share) {
    let turn = w.tasks.filter((t) => t.at < t.held.length);
    while (turn.length) {
      const next = [];
      for (const t of turn) {
        const { record, size } = t.held[t.at];
        if (share.recs < 1 || share.bytes < size) continue;
        share.recs -= 1;
        share.bytes -= size;
        t.at += 1;
        t.heldBytes -= size;
        rctx.held -= size;
        rctx.progress += 1;
        w.records.push(record);
        if (t.at < t.held.length) next.push(t);
        else {
          t.held = [];
          t.at = 0;
        }
      }
      turn = next;
    }
    return w.tasks.every((t) => t.at >= t.held.length);
  }

  /**
   * Too much held across the read: let this writer's held records go, the
   * largest collection first, until it is under MAX_HELD_BYTES. The cursor is
   * past them, so each of those collections ends here for this writer.
   */
  function letGo(rctx, w) {
    for (const t of [...w.tasks].sort((a, b) => b.heldBytes - a.heldBytes)) {
      if (rctx.held <= MAX_HELD_BYTES) return;
      if (t.at >= t.held.length) continue;
      rctx.held -= t.heldBytes;
      t.held = [];
      t.at = 0;
      t.heldBytes = 0;
      t.capped = true;
      t.lost = true;
    }
  }

  function fail(w, code) {
    if (!w.failure) w.failure = code;
    w.cut = false;
  }

  /**
   * One page of one of a writer's collections, held (drainWriter takes it).
   * True to go on with the writer; false once it stopped (cut short or failed).
   */
  async function readPage(rctx, w, t) {
    if (t.pages >= MAX_RECORD_PAGES) {
      t.capped = true;
      return true;
    }
    if (rctx.expired()) {
      fail(w, 'timeout');
      return false;
    }
    if (w.calls < 1 || w.recs < 1 || w.bytes < MIN_SHARE_BYTES) {
      w.cut = true;
      return false;
    }
    w.calls -= 1;
    const url = new URL(`${w.pds}/xrpc/com.atproto.space.listRecords`);
    url.searchParams.set('space', rctx.space);
    url.searchParams.set('repo', w.did);
    if (t.collection) url.searchParams.set('collection', t.collection);
    url.searchParams.set('limit', String(t.limit));
    if (t.cursor) url.searchParams.set('cursor', t.cursor);
    let res;
    try {
      res = await credentialedGet(rctx, url.href, w.did);
    } catch (err) {
      if (!(err instanceof OutboundError)) throw err;
      if (err.code === 'too-large') {
        // A page of long records over the byte cap: the same page, half the size.
        if (t.limit > MIN_LIST_RECORDS_LIMIT) {
          t.limit = Math.max(MIN_LIST_RECORDS_LIMIT, Math.floor(t.limit / 2));
          return true;
        }
        fail(w, 'too-large');
        return false;
      }
      if (err.code === 'budget') {
        w.cut = true;
        return false;
      }
      fail(w, err.code === 'timeout' ? 'timeout' : 'unreachable');
      return false;
    }
    t.pages += 1;
    rctx.progress += 1;
    if (!res.ok) {
      // No repo in the space: a member who never wrote, or a host that says so for a non-member.
      if (res.json?.error === 'RepoNotFound') {
        for (const x of w.tasks) x.ended = true;
        return false;
      }
      fail(w, res.status === 401 || res.status === 403 ? 'refused' : res.status >= 500 ? 'unreachable' : 'error');
      return false;
    }
    const list = Array.isArray(res.json?.records) ? res.json.records : null;
    if (!list) {
      fail(w, 'bad-response');
      return false;
    }
    // The cursor is the page's last record, sent with a full page: a short page is the last one.
    const next = typeof res.json.cursor === 'string' && res.json.cursor ? res.json.cursor : null;
    if (!next || list.length < t.limit || next === t.cursor) t.ended = true;
    else t.cursor = next;
    for (const r of list) {
      if (!r || !isRecordKey(r.rkey)) continue;
      // A host that ignores `collection` still gives this task only its own.
      if (t.collection ? r.collection !== t.collection : !rctx.wanted.has(r.collection)) continue;
      const record = {
        uri: `${rctx.space}/${w.did}/${r.collection}/${r.rkey}`,
        did: w.did,
        collection: r.collection,
        rkey: r.rkey,
        cid: typeof r.cid === 'string' ? r.cid : null,
        value: r.value && typeof r.value === 'object' && !Array.isArray(r.value) ? r.value : null,
      };
      const size = Buffer.byteLength(JSON.stringify(record));
      t.held.push({ record, size });
      t.heldBytes += size;
      rctx.held += size;
    }
    return true;
  }

  /**
   * Read a writer as far as its share goes: what is held first, then a page
   * of each open collection, their records taken in turn, and again.
   */
  async function drainWriter(rctx, w) {
    w.cut = false;
    if (!takeTurns(rctx, w, w)) {
      w.cut = true;
      return;
    }
    if (!w.pds) {
      if (rctx.expired()) {
        fail(w, 'timeout');
        return;
      }
      w.pds = cachedPds(w.did);
      if (!w.pds) {
        if (w.calls < 1) {
          w.cut = true;
          return;
        }
        w.calls -= 1;
        try {
          w.pds = await resolvePds(w.did, rctx.out);
        } catch (err) {
          if (err instanceof OutboundError && err.code === 'budget') w.cut = true;
          else fail(w, err instanceof OutboundError && err.code === 'timeout' ? 'timeout' : 'unresolved');
          return;
        }
      }
    }
    for (;;) {
      const open = w.tasks.filter((t) => !t.ended && !t.capped);
      if (!open.length) return;
      let going = true;
      for (const t of open) {
        if (!(await readPage(rctx, w, t))) {
          going = false;
          break;
        }
      }
      if (!takeTurns(rctx, w, w)) {
        if (!w.failure) w.cut = true;
        if (rctx.held > MAX_HELD_BYTES) letGo(rctx, w);
        return;
      }
      if (!going) return;
    }
  }

  // ─── one record ───────────────────────────────────────────────────────────

  /**
   * One record of one writer: com.atproto.space.getRecord on their PDS, with
   * the credential (audience = that writer, as listRecords) and the
   * Atproto-Space-Want-Mac header the alpha requires of it, a new key_share
   * each time. Resolves { record } (null when the host says the record or the
   * repo isn't there, a definite no) or { failure } with a READ_FAILURE_CODES
   * code, mapped as a listRecords page's would be.
   */
  async function readOneRecord(rctx, { did, collection, rkey }) {
    if (rctx.expired()) return { failure: 'timeout' };
    let pds = cachedPds(did);
    if (!pds) {
      try {
        pds = await resolvePds(did, rctx.out);
      } catch (err) {
        if (!(err instanceof OutboundError)) throw err;
        return { failure: err.code === 'timeout' ? 'timeout' : err.code === 'budget' ? 'budget' : 'unresolved' };
      }
    }
    const url = new URL(`${pds}/xrpc/com.atproto.space.getRecord`);
    url.searchParams.set('space', rctx.space);
    url.searchParams.set('repo', did);
    url.searchParams.set('collection', collection);
    url.searchParams.set('rkey', rkey);
    const keyShare = (await newCredentialKey(subtle)).did;
    let res;
    try {
      res = await credentialedGet(rctx, url.href, did, { [WANT_MAC_HEADER]: wantMacHeader(RECORD_MAC_TYPE, keyShare) });
    } catch (err) {
      if (!(err instanceof OutboundError)) throw err;
      const code = { timeout: 'timeout', 'too-large': 'too-large', budget: 'budget' }[err.code] || 'unreachable';
      return { failure: code };
    }
    rctx.progress += 1;
    if (!res.ok) {
      const error = res.json?.error;
      if (error === 'RecordNotFound' || error === 'RepoNotFound') return { record: null };
      return { failure: res.status === 401 || res.status === 403 ? 'refused' : res.status >= 500 ? 'unreachable' : 'error' };
    }
    const value = res.json?.value;
    if (!value || typeof value !== 'object' || Array.isArray(value)) return { failure: 'bad-response' };
    const record = {
      uri: `${rctx.space}/${did}/${collection}/${rkey}`,
      did,
      collection,
      rkey,
      cid: typeof res.json.cid === 'string' ? res.json.cid : null,
      value,
    };
    if (Buffer.byteLength(JSON.stringify(record)) > MAX_RECORD_BYTES) return { failure: 'too-large' };
    return { record };
  }

  /**
   * The answer for one record, in the read's usual shape. Read only from a
   * writer the authority lists (after the roster, for a hosted group) or the
   * app group's owner; anyone else holds nothing in the space. A writer list
   * cut short before them can't say, so they are named 'truncated'.
   */
  async function readRecordAnswer(rctx, { space, record, listed, writers, allowed, unknown }) {
    const { did, collection } = record;
    const records = [];
    const failures = [];
    if (allowed) {
      // Something unexpected is that writer's 'error', as in a list read (runRound).
      const got = await readOneRecord(rctx, record).catch((err) => {
        if (err instanceof SpaceRefusal) throw err;
        return { failure: 'error' };
      });
      if (got.failure) failures.push({ did, code: got.failure, collections: [collection] });
      else if (got.record) records.push(got.record);
    } else if (unknown) {
      failures.push({ did, code: 'truncated', collections: [collection] });
    }
    const truncated = failures.some((f) => f.code === 'truncated' || f.code === 'budget');
    return { space, records, writers, partial: failures.length > 0, truncated, failures, writersTruncated: listed.truncated };
  }

  // ─── the writers together ─────────────────────────────────────────────────

  /**
   * Equal shares of what the pool holds, for one round (the first reserves
   * each writer's minimum calls, a page of every collection, before the rest
   * is split). False when the shares are too small to take anything.
   */
  function share(rctx, writers, first) {
    const n = writers.length;
    const min = (w) => (first ? w.minCalls : 0);
    const minSum = writers.reduce((s, w) => s + min(w), 0);
    const extra = Math.max(0, Math.floor((rctx.pool.calls - minSum) / n));
    const recs = Math.floor(rctx.pool.recs / n);
    const bytes = Math.floor(rctx.pool.bytes / n);
    for (const w of writers) {
      w.calls = min(w) + extra;
      w.recs = recs;
      w.bytes = bytes;
      rctx.pool.calls -= w.calls;
      rctx.pool.recs -= recs;
      rctx.pool.bytes -= bytes;
    }
    return recs >= 1 && bytes >= MIN_SHARE_BYTES;
  }

  /** What a round's writers didn't use goes back to the pool. */
  function settle(rctx, writers) {
    for (const w of writers) {
      rctx.pool.calls += w.calls;
      rctx.pool.recs += w.recs;
      rctx.pool.bytes += w.bytes;
      w.calls = 0;
      w.recs = 0;
      w.bytes = 0;
    }
  }

  async function runRound(rctx, writers) {
    const results = await pooled(writers, READ_CONCURRENCY, (w) => drainWriter(rctx, w));
    for (let i = 0; i < results.length; i++) {
      const r = results[i];
      if (!r?.error) continue;
      if (r.error instanceof SpaceRefusal) throw r.error;
      fail(writers[i], 'error');
    }
    settle(rctx, writers);
  }

  /**
   * Read the writers in `read` (in DID order) fairly. The call budget left,
   * MAX_RECORDS and MAX_RECORD_BYTES are split into equal shares, so how fast
   * a host answers never decides whose records come back, and the same space
   * reads the same way each time. Writers the budget has no room for at all
   * (their DID document unless cached, and a page of each collection), taken
   * in DID order, are named 'budget': the last ones, though a later writer
   * whose PDS is cached can still fit after an earlier one didn't. Then up
   * to MAX_TOPUP_ROUNDS rounds hand what the others left to the writers cut
   * short, equally; at the end, records already fetched go in, in DID order,
   * while they fit. Whoever is still short is named 'truncated'.
   *
   * A read of up to MAX_FILTERED_COLLECTIONS collections lists each one by
   * itself, as long as the budget has a page of each for every writer (one
   * collection always does); otherwise each writer's repo is listed once and
   * filtered here.
   */
  async function readWriters(rctx, read) {
    const wanted = [...rctx.wanted].sort();
    const budget = rctx.out.budget.left;
    const resolveCost = (did) => (cachedPds(did) ? 0 : 1);
    const filteredCost = read.reduce((s, d) => s + resolveCost(d) + wanted.length, 0);
    const filtered = wanted.length === 1 || (wanted.length <= MAX_FILTERED_COLLECTIONS && filteredCost <= budget);

    const writers = [];
    const skipped = new Set();
    let planned = 0;
    for (const did of read) {
      const minCalls = resolveCost(did) + (filtered ? wanted.length : 1);
      if (planned + minCalls > budget) {
        skipped.add(did);
        continue;
      }
      planned += minCalls;
      writers.push({
        did,
        minCalls,
        pds: null,
        tasks: filtered ? wanted.map(newTask) : [newTask(null)],
        records: [],
        calls: 0,
        recs: 0,
        bytes: 0,
        cut: false,
        failure: null,
      });
    }

    rctx.pool = { calls: budget, recs: MAX_RECORDS, bytes: MAX_RECORD_BYTES };
    if (writers.length) {
      share(rctx, writers, true);
      await runRound(rctx, writers);
      for (let round = 0; round < MAX_TOPUP_ROUNDS; round++) {
        const cut = writers.filter((w) => w.cut && !w.failure);
        if (!cut.length || rctx.left() < TOPUP_MIN_LEFT_MS) break;
        const before = rctx.progress;
        if (!share(rctx, cut, false)) {
          settle(rctx, cut);
          break;
        }
        await runRound(rctx, cut);
        if (rctx.progress === before) break;
      }
      // What is already here and still fits goes in, writer by writer.
      for (const w of writers) takeTurns(rctx, w, rctx.pool);
    }

    const byDid = new Map(writers.map((w) => [w.did, w]));
    const records = [];
    const failures = [];
    for (const did of read) {
      if (skipped.has(did)) {
        failures.push({ did, code: 'budget', collections: wanted });
        continue;
      }
      const w = byDid.get(did);
      records.push(...w.records);
      const open = w.tasks.filter((t) => !complete(t));
      const collections = filtered ? open.map((t) => t.collection) : wanted;
      if (w.failure) failures.push({ did, code: w.failure, collections });
      else if (open.length) failures.push({ did, code: 'truncated', collections });
    }
    return { records, failures };
  }

  /**
   * Assemble a space: the writer set, then each writer's records of
   * `collections` (see readWriters).
   *   dids         narrows the writers read (never widens the set)
   *   allowWriter  a further filter (a hosted group's current roster)
   *   alsoRead     DIDs read even when not in the writer set (an app-made
   *                group's owner, whose repo holds the published members)
   *   deadline     when the read stops (ms on the client's clock; default
   *                READ_DEADLINE_MS from now). Writers not finished by then
   *                are named 'timeout' and the rest comes back.
   *   signal       stops it sooner, the same way
   *   record       { did, collection, rkey }: that one record only, through
   *                getRecord (readRecordAnswer), after the same checks
   * Resolves { space, records, writers, partial, truncated, failures,
   * writersTruncated }, or { space, refused } when the space can't be read.
   * `writersTruncated`: the authority listed more writers than are read.
   */
  async function readSpace(session, userDid, space, opts = {}) {
    const { collections, dids = null, allowWriter = null, alsoRead = [], record = null } = opts;
    const deadline = Number.isFinite(opts.deadline) ? opts.deadline : now() + READ_DEADLINE_MS;
    const clock = deadlineClock(deadline, { now, external: opts.signal || null });
    const rctx = {
      session,
      userDid,
      space,
      out: outbound(clock.signal),
      reminted: false,
      expired: clock.expired,
      left: clock.left,
      held: 0,
      progress: 0,
    };
    try {
      rctx.current = getCredential(session, userDid, space, rctx.out);
      await rctx.current;
      const listed = await listWriters(rctx);
      let writers = listed.dids;
      if (allowWriter) writers = writers.filter(allowWriter);
      const writerSet = new Set(writers);
      const extra = new Set((alsoRead || []).filter((d) => !allowWriter || allowWriter(d)));
      if (record) {
        // `dids` narrows here too (validateReadRequest already asks that it names the record's did).
        const asked = !dids || dids.includes(record.did);
        const allowed = asked && (writerSet.has(record.did) || extra.has(record.did));
        const unknown = asked && !allowed && listed.truncated && (!allowWriter || allowWriter(record.did));
        return await readRecordAnswer(rctx, { space, record, listed, writers, allowed, unknown });
      }
      const read = [...new Set(dids ? dids.filter((d) => writerSet.has(d) || extra.has(d)) : writers)].sort();
      rctx.wanted = new Set(collections);

      const { records, failures } = await readWriters(rctx, read);
      const truncated = listed.truncated || failures.some((f) => f.code === 'truncated' || f.code === 'budget');
      return {
        space,
        records,
        writers,
        partial: failures.length > 0 || truncated,
        truncated,
        failures,
        writersTruncated: listed.truncated,
      };
    } catch (err) {
      if (err instanceof SpaceRefusal) {
        if (err.refused !== 'scope' && err.refused !== 'unsupported') evictCredentials(userDid, space);
        return { space, refused: err.refused };
      }
      throw err;
    } finally {
      clock.dispose();
    }
  }

  return { readSpace, getCredential, evictCredentials, resolvePds, authorityGet, credentialedGet, listWriters };
}

const defaultClient = createSpaceClient();

module.exports = {
  // the proxy
  isSpaceNsid,
  rawXrpc,
  readXrpcResponse,
  checkSpaceCall,
  SPACE_PROXY_METHODS,
  // addressing
  parseSpaceUri,
  parseAppSpace,
  readableCollections,
  isDid,
  isNsid,
  isRecordKey,
  // the credential
  base58btcEncode,
  base58btcDecode,
  compressP256,
  decompressP256,
  didKeyFromPublicKey,
  publicKeyFromDidKey,
  newCredentialKey,
  credentialHeaders,
  wantMacHeader,
  WANT_MAC_HEADER,
  RECORD_MAC_TYPE,
  signatureBase,
  jwtExp,
  audienceFor,
  CREDENTIAL_SCHEME,
  SIGNATURE_LABEL,
  SIGNATURE_PARAMS,
  CREDENTIAL_MARGIN_MS,
  // refusals
  SpaceRefusal,
  REFUSAL_CODES,
  delegationRefusal,
  credentialRefusal,
  // grants
  parseSpaceGrant,
  parseSpaceGrants,
  grantMatches,
  spaceCoverage,
  // requests and hosts
  validateReadRequest,
  OutboundError,
  safeFetch,
  isPrivateAddress,
  defaultLookup,
  didDocumentUrl,
  pdsFromDocument,
  createRateLimiter,
  pooled,
  spacesRefusedKey,
  // time
  timeoutReason,
  anySignal,
  untilAborted,
  deadlineClock,
  OUTBOUND_TIMEOUT_MS,
  RAW_XRPC_TIMEOUT_MS,
  READ_DEADLINE_MS,
  // the read's caps and its failure codes
  OUTBOUND_BUDGET,
  OUTBOUND_MAX_BYTES,
  LIST_RECORDS_LIMIT,
  MAX_RECORDS,
  MAX_RECORD_BYTES,
  READ_FAILURE_CODES,
  // the client
  createSpaceClient,
  readSpace: defaultClient.readSpace,
  evictCredentials: defaultClient.evictCredentials,
  getSpaceCredential: defaultClient.getCredential,
};
