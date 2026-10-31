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
 *         -> listRecords         each writer's own PDS, audience = that writer
 *
 *  3. The pure parts the check script asserts: did:key encoding, the signature
 *     base, the audience per method, the refusal codes, the scope grants a
 *     session holds, the outbound host rules, the request checks.
 *
 * Nothing here is a security boundary for the data itself: every host
 * re-verifies the credential and the signature. What this file guards is the
 * backend: which hosts it calls (https, no local or private addresses, no
 * redirects, a timeout, a byte cap, a call budget per request), and what of a
 * host's answer goes back (records of the space type's collections, and codes,
 * never a remote message).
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

// ─── raw XRPC as the user ───────────────────────────────────────────────────

/**
 * Call an XRPC method through the user's OAuth session without the SDK.
 * Mirrors the Agent's `{ data }` result shape so proxy.js can treat it the same.
 * This goes to the user's own PDS only (the session's fetch handler picks it).
 */
async function rawXrpc(session, nsid, { method = 'GET', params = {}, body = null } = {}) {
  let path = `/xrpc/${nsid}`;
  const init = { method, headers: {} };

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
  return { data: await readXrpcResponse(res, nsid) };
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

/** Pure: the read request, checked. `{ ok: true, … }` or `{ ok: false, error }`. */
function validateReadRequest(body) {
  const b = body && typeof body === 'object' && !Array.isArray(body) ? body : null;
  if (!b) return { ok: false, error: 'A JSON body is required' };
  const parsed = parseAppSpace(typeof b.space === 'string' ? b.space.trim() : b.space);
  if (!parsed) return { ok: false, error: 'space must be a space of one of the app\'s types' };
  const raw = Array.isArray(b.collections) ? b.collections : typeof b.collection === 'string' ? [b.collection] : null;
  if (!raw || raw.length === 0) return { ok: false, error: 'At least one collection is required' };
  const allowed = readableCollections(parsed.type);
  const collections = [...new Set(raw)];
  if (collections.some((c) => typeof c !== 'string' || !allowed.includes(c))) {
    return { ok: false, error: 'A collection is not one this space type declares' };
  }
  let dids = null;
  if (b.dids !== undefined && b.dids !== null) {
    if (!Array.isArray(b.dids) || b.dids.length > MAX_DIDS || b.dids.some((d) => !isDid(d))) {
      return { ok: false, error: `dids must be at most ${MAX_DIDS} DIDs` };
    }
    dids = [...new Set(b.dids)];
  }
  return { ok: true, space: parsed.spaceUri, type: parsed.type, authority: parsed.authority, collections, dids };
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

/** The host's addresses (cached a few minutes), refusing any name that reaches a private one. */
async function assertPublicHost(hostname, lookup) {
  const hit = lookupCache.get(hostname);
  let addresses = hit && Date.now() - hit.at < LOOKUP_TTL_MS ? hit.addresses : null;
  if (!addresses) {
    try {
      addresses = await lookup(hostname);
    } catch {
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
 */
async function safeFetch(rawUrl, init, ctx) {
  const url = outboundUrl(rawUrl, { allowInsecure: !!ctx.allowInsecure });
  if (!url) throw new OutboundError('blocked-host', `the backend won't call ${String(rawUrl).slice(0, 200)}`);
  if (ctx.budget) {
    if (ctx.budget.left <= 0) throw new OutboundError('budget');
    ctx.budget.left -= 1;
  }
  if (!ctx.allowInsecure && ctx.lookup) await assertPublicHost(url.hostname, ctx.lookup);
  let res;
  try {
    res = await ctx.fetch(url.href, {
      ...init,
      redirect: 'error',
      signal: AbortSignal.timeout(ctx.timeoutMs || OUTBOUND_TIMEOUT_MS),
    });
  } catch (err) {
    const timedOut = err?.name === 'TimeoutError' || err?.name === 'AbortError';
    throw new OutboundError(timedOut ? 'timeout' : 'unreachable', err?.message);
  }
  let text;
  try {
    text = await readCapped(res, ctx.maxBytes || OUTBOUND_MAX_BYTES);
  } catch (err) {
    if (err instanceof OutboundError) throw err;
    const timedOut = err?.name === 'TimeoutError' || err?.name === 'AbortError';
    throw new OutboundError(timedOut ? 'timeout' : 'unreachable', err?.message);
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
const LIST_RECORDS_LIMIT = 1000;
const MAX_RECORD_PAGES_PER_WRITER = 10;
const MAX_RECORDS = 20_000;
// The assembled answer stays well under a Vercel function's 4.5 MB response
// limit: past this many bytes of records the read stops and says truncated.
const MAX_RECORD_BYTES = 3_500_000;
const READ_CONCURRENCY = 8;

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

  const outbound = () => ({ fetch: fetchImpl, lookup, allowInsecure, budget: { left: budgetSize } });

  async function resolvePds(did, out) {
    const hit = pdsCache.get(did);
    if (hit && now() - hit.at < PDS_CACHE_TTL_MS) return hit.origin;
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

  async function delegationToken(session, space) {
    let data;
    try {
      ({ data } = await rawXrpc(session, 'com.atproto.space.getDelegationToken', { method: 'GET', params: { space } }));
    } catch (err) {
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
      const token = await delegationToken(session, space);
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

  /**
   * A credentialed GET. On a 401: mint once more for the whole read (a new
   * token, a new key) and retry once; a sibling that already re-minted is
   * followed rather than repeated. A 401 or 403 that stays evicts the credential.
   */
  async function credentialed(rctx, url, audience) {
    for (let attempt = 0; attempt < 2; attempt++) {
      const gen = rctx.gen;
      const entry = await rctx.current;
      const headers = await credentialHeaders(entry, audience);
      const res = await safeFetch(url, { headers: { ...headers, accept: 'application/json' } }, rctx.out);
      if (res.status !== 401 || attempt === 1) {
        if (res.status === 401 || res.status === 403) evictCredentials(rctx.userDid, rctx.space);
        return res;
      }
      if (rctx.gen === gen) {
        if (rctx.reminted) {
          evictCredentials(rctx.userDid, rctx.space);
          return res;
        }
        rctx.reminted = true;
        rctx.gen += 1;
        evictCredentials(rctx.userDid, rctx.space);
        rctx.current = getCredential(rctx.session, rctx.userDid, rctx.space, rctx.out, { force: true });
      }
      await rctx.current; // a refusal on the re-mint ends the read
    }
    throw new Error('unreachable');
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
      const res = await credentialed(rctx, url.href, authority);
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

  /** One writer's records in the space, of the wanted collections. */
  async function writerRecords(rctx, did, wanted) {
    let pds;
    try {
      pds = await resolvePds(did, rctx.out);
    } catch (err) {
      if (err instanceof OutboundError && err.code === 'budget') return { records: [], truncated: true };
      return { records: [], failure: 'unresolved' };
    }
    const records = [];
    let cursor = null;
    for (let page = 0; ; page++) {
      if (page >= MAX_RECORD_PAGES_PER_WRITER) return { records, truncated: true };
      const url = new URL(`${pds}/xrpc/com.atproto.space.listRecords`);
      url.searchParams.set('space', rctx.space);
      url.searchParams.set('repo', did);
      url.searchParams.set('limit', String(LIST_RECORDS_LIMIT));
      if (cursor) url.searchParams.set('cursor', cursor);
      let res;
      try {
        res = await credentialed(rctx, url.href, did);
      } catch (err) {
        if (err instanceof SpaceRefusal) throw err;
        if (err instanceof OutboundError && err.code === 'budget') return { records, truncated: true };
        return { records, failure: err instanceof OutboundError && err.code === 'timeout' ? 'timeout' : 'unreachable' };
      }
      if (!res.ok) {
        // No repo in the space: a member who never wrote, or a host that says so for a non-member.
        if (res.json?.error === 'RepoNotFound') return { records };
        if (res.status === 401 || res.status === 403) return { records, failure: 'refused' };
        return { records, failure: res.status >= 500 ? 'unreachable' : 'error' };
      }
      const list = Array.isArray(res.json?.records) ? res.json.records : null;
      if (!list) return { records, failure: 'bad-response' };
      for (const r of list) {
        if (!r || !wanted.has(r.collection) || !isRecordKey(r.rkey)) continue;
        if (rctx.recordCount >= MAX_RECORDS) return { records, truncated: true };
        const record = {
          uri: `${rctx.space}/${did}/${r.collection}/${r.rkey}`,
          did,
          collection: r.collection,
          rkey: r.rkey,
          cid: typeof r.cid === 'string' ? r.cid : null,
          value: r.value && typeof r.value === 'object' && !Array.isArray(r.value) ? r.value : null,
        };
        const size = Buffer.byteLength(JSON.stringify(record));
        if (rctx.recordBytes + size > MAX_RECORD_BYTES) return { records, truncated: true };
        rctx.recordCount += 1;
        rctx.recordBytes += size;
        records.push(record);
      }
      const next = typeof res.json.cursor === 'string' && res.json.cursor ? res.json.cursor : null;
      if (!next || list.length < LIST_RECORDS_LIMIT || next === cursor) return { records };
      cursor = next;
    }
  }

  /**
   * Assemble a space: the writer set, then each writer's records of
   * `collections`, read once per writer and filtered here.
   *   dids         narrows the writers read (never widens the set)
   *   allowWriter  a further filter (a hosted group's current roster)
   *   alsoRead     DIDs read even when not in the writer set (an app-made
   *                group's owner, whose repo holds the published members)
   * Resolves { space, records, writers, partial, truncated, failures }, or
   * { space, refused } when the space can't be read.
   */
  async function readSpace(session, userDid, space, { collections, dids = null, allowWriter = null, alsoRead = [] } = {}) {
    const rctx = { session, userDid, space, out: outbound(), gen: 0, reminted: false, recordCount: 0, recordBytes: 0 };
    try {
      rctx.current = getCredential(session, userDid, space, rctx.out);
      await rctx.current;
      const listed = await listWriters(rctx);
      let writers = listed.dids;
      if (allowWriter) writers = writers.filter(allowWriter);
      const writerSet = new Set(writers);
      const extra = new Set((alsoRead || []).filter((d) => !allowWriter || allowWriter(d)));
      const read = dids ? dids.filter((d) => writerSet.has(d) || extra.has(d)) : writers;
      const wanted = new Set(collections);

      const results = await pooled(read, READ_CONCURRENCY, (did) => writerRecords(rctx, did, wanted));
      const records = [];
      const failures = [];
      let truncated = listed.truncated;
      for (let i = 0; i < results.length; i++) {
        const r = results[i];
        if (r?.error) {
          if (r.error instanceof SpaceRefusal) throw r.error;
          failures.push({ did: read[i], code: 'error' });
          continue;
        }
        records.push(...r.records);
        if (r.truncated) truncated = true;
        if (r.failure) failures.push({ did: read[i], code: r.failure });
      }
      return { space, records, writers, partial: failures.length > 0 || truncated, truncated, failures };
    } catch (err) {
      if (err instanceof SpaceRefusal) {
        if (err.refused !== 'scope' && err.refused !== 'unsupported') evictCredentials(userDid, space);
        return { space, refused: err.refused };
      }
      throw err;
    }
  }

  return { readSpace, getCredential, evictCredentials, resolvePds, credentialed, listWriters };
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
  // the client
  createSpaceClient,
  readSpace: defaultClient.readSpace,
  evictCredentials: defaultClient.evictCredentials,
  getSpaceCredential: defaultClient.getCredential,
};
