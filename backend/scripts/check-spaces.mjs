#!/usr/bin/env node
/**
 * check-spaces: the backend's spaces and Open Social groups test bench
 * (design: the October 29 2026 spaces alpha, decision D-24).
 *
 * Asserts, with no network (every host is a fake driven through injected
 * fetch, DNS and clock):
 *   - the credential key's did:key (base58btc of 0x80 0x24 || compressed point),
 *     round-tripped through decompression and checked against @atproto/crypto
 *   - the RFC 9421 signature base, the four headers, and a signature verified
 *     with WebCrypto and with @atproto/crypto the way the PDS verifies it
 *   - the audience per method, the credential cache's 60 s margin, the single
 *     re-mint on the authority's 401 (never on a writer's), the
 *     InvalidDelegationToken retry, the refusal codes, RepoNotFound as empty,
 *     where paging stops, the call budget, `dids`, the roster filter
 *   - the read's deadline (hanging writers, a hanging token or lookup, rawXrpc's
 *     own timeout), collection= per collection on an alpha-like repo, a page
 *     too large asked again smaller, fair shares of the budget and the caps,
 *     and every writer cut short named (review B1-1, B1-2, B1-n1, B2-2..B2-4,
 *     B2-n1)
 *   - a group host whose did.json fails (B1-3), the session restore tried
 *     three times in /spaces/read and /groups/host, and the second run skipped
 *     near the deadline (critic-1)
 *   - one record through getRecord, with the credential and an
 *     Atproto-Space-Want-Mac header, after the writer-set checks (B11)
 *   - the proxy: clearRecords' 55 s inside the proxy's 60 s (vercel.json),
 *     and the one restore helper (lib/restore.js) telling a missing session
 *     from one that couldn't be read, in the proxy too (B12, B13); its
 *     answer-by time bounding both restores and every space call (B3)
 *   - lib/config.js's SPACE_COLLECTIONS copy against lexicons/*.json
 *   - the outbound host rules (URLs, addresses, DID documents, GROUP_HOSTS)
 *   - the proxy's allow-list and its refusals (review finding proxy-1)
 *   - the group host's method/param allow-list, its fixed createSpace input,
 *     `stuck`, unknown-host, the cache, and that no host text comes back
 *   - the scope strings, per-type coverage from a granted scope, capabilities
 *   - the sign-in fallback's decisions, and the callback itself with stubbed
 *     stores (review findings cb-1 and cb-2)
 *
 *   node scripts/check-spaces.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire, Module } from 'node:module';
import { readFileSync, existsSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const HERE = dirname(fileURLToPath(import.meta.url));
const BACKEND = join(HERE, '..');
const ROOT = join(BACKEND, '..');
const require = createRequire(import.meta.url);

// The environment the modules read when they load.
process.env.NODE_ENV = 'development';
process.env.ENABLE_SPACES = 'true';
process.env.FRONTEND_URL = 'https://app.example';
process.env.OAUTH_REDIRECT_URI = 'https://api.example/oauth/callback';
process.env.OAUTH_CLIENT_ID = 'https://api.example/oauth-client-metadata.json';
delete process.env.GROUP_HOSTS;
delete process.env.SPACE_SCOPES;
delete process.env.SPACES_ALLOW_INSECURE_HOSTS;

const quiet = (fn) => {
  const saved = [console.log, console.warn, console.error];
  console.log = console.warn = console.error = () => {};
  try {
    return fn();
  } finally {
    [console.log, console.warn, console.error] = saved;
  }
};
const quietAsync = async (fn) => {
  const saved = [console.log, console.warn, console.error];
  console.log = console.warn = console.error = () => {};
  try {
    return await fn();
  } finally {
    [console.log, console.warn, console.error] = saved;
  }
};

const config = quiet(() => require('../lib/config.js'));
const S = quiet(() => require('../lib/spaces.js'));
const G = quiet(() => require('../lib/groupHost.js'));
const proxy = quiet(() => require('../api/oauth/proxy.js'));
const login = quiet(() => require('../api/oauth/login.js'));
const callback = quiet(() => require('../api/oauth/callback.js'));
const sessionApi = quiet(() => require('../api/oauth/session.js'));
const readApi = quiet(() => require('../api/spaces/read.js'));
const RS = quiet(() => require('../lib/restore.js'));
let atCrypto = null;
try {
  atCrypto = require('@atproto/crypto');
} catch {}

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`);
async function group(name, fn) {
  console.log(name);
  await fn();
}

const subtle = globalThis.crypto.subtle;
const enc = (s) => new TextEncoder().encode(s);
const T = S.SPACE_TYPES || config.SPACE_TYPES;
const ME = 'did:plc:aaaaaaaaaaaaaaaaaaaaaaaa';
const AUTH = 'did:plc:bbbbbbbbbbbbbbbbbbbbbbbb';
const W2 = 'did:plc:cccccccccccccccccccccccc';
const W3 = 'did:plc:dddddddddddddddddddddddd';
const OUT = 'did:plc:eeeeeeeeeeeeeeeeeeeeeeee';
const GROUP_SPACE = `at://${AUTH}/space/${config.SPACE_TYPES.group}/3kgroupabc22`;
const HOSTED_SPACE = `at://${AUTH}/space/${config.SPACE_TYPES.hostedGroup}/self`;
const C = (n) => `to.atpota.tracker.${n}`;

async function verifyWith(did, data, sig) {
  const key = await subtle.importKey('raw', S.publicKeyFromDidKey(did), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']);
  return subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, key, sig, data);
}

// ─── did:key ────────────────────────────────────────────────────────────────

await group('did:key (P-256)', async () => {
  eq(S.base58btcEncode(Uint8Array.from([0, 0, 1])), '112', 'base58btc keeps leading zeros');
  eq(S.base58btcEncode(enc('hello world')), 'StV1DL6CwTryKyV', 'base58btc of "hello world"');
  eq([...S.base58btcDecode('StV1DL6CwTryKyV')], [...enc('hello world')], 'base58btc decodes');

  for (let i = 0; i < 8; i++) {
    const key = await S.newCredentialKey();
    ok(key.did.startsWith('did:key:zDn'), `a P-256 did:key starts did:key:zDn (${key.did})`);
    const bytes = S.base58btcDecode(key.did.slice('did:key:z'.length));
    ok(bytes.length === 35 && bytes[0] === 0x80 && bytes[1] === 0x24, 'multicodec 0x80 0x24 then 33 bytes');
    ok(bytes[2] === 0x02 || bytes[2] === 0x03, 'a compressed point');
    const raw = new Uint8Array(await subtle.exportKey('raw', key.publicKey));
    eq([...S.publicKeyFromDidKey(key.did)], [...raw], 'decompressing the did:key gives the exported public key back');
    eq(S.didKeyFromPublicKey(raw), key.did, 'and encodes back to the same did:key');
    if (atCrypto) {
      const parsed = atCrypto.parseDidKey(key.did);
      ok(parsed.jwtAlg === 'ES256', '@atproto/crypto reads it as an ES256 key');
      eq(atCrypto.formatDidKey('ES256', bytes.subarray(2)), key.did, '@atproto/crypto formats the same did:key');
    }
  }
  let threw = false;
  try {
    S.publicKeyFromDidKey('did:key:zQ3shokFTS3brHcDQrn82RUDfCZESWL1ZdCEJwekUDPQiYBme'); // a secp256k1 key
  } catch {
    threw = true;
  }
  ok(threw, 'a secp256k1 did:key is refused');
  if (!atCrypto) console.log('  (note: @atproto/crypto not installed here; the cross-checks were skipped)');
});

// ─── the signature ──────────────────────────────────────────────────────────

await group('RFC 9421 signature', async () => {
  const PARAMS = '("authorization" "atproto-space-audience");tag="atproto-space-credential"';
  eq(S.SIGNATURE_PARAMS, PARAMS, 'the signature params, exactly');
  eq(
    S.signatureBase('Atproto-Space-Credential abc.def.ghi', 'did:plc:writer'),
    `"authorization": Atproto-Space-Credential abc.def.ghi\n"atproto-space-audience": did:plc:writer\n"@signature-params": ${PARAMS}`,
    'the signature base, LF-joined, no trailing newline'
  );
  eq(S.signatureBase('  x  ', ' did:plc:y '), `"authorization": x\n"atproto-space-audience": did:plc:y\n"@signature-params": ${PARAMS}`, 'values are trimmed');

  const key = await S.newCredentialKey();
  const h = await S.credentialHeaders({ credential: 'aaa.bbb.ccc', key }, 'did:plc:writer');
  eq(h.authorization, 'Atproto-Space-Credential aaa.bbb.ccc', 'Authorization');
  eq(h['atproto-space-audience'], 'did:plc:writer', 'Atproto-Space-Audience');
  eq(h['signature-input'], `atproto-space-credential=${PARAMS}`, 'Signature-Input');
  const m = /^atproto-space-credential=:([A-Za-z0-9+/]+={0,2}):$/.exec(h.signature);
  ok(!!m, `Signature is the labelled byte sequence (${h.signature})`);
  const sig = new Uint8Array(Buffer.from(m ? m[1] : '', 'base64'));
  ok(m && m[1].length % 4 === 0, 'base64 is padded');
  ok(sig.length === 64, 'a raw 64-byte r||s');
  const base = enc(S.signatureBase(h.authorization, h['atproto-space-audience']));
  ok(await verifyWith(key.did, base, sig), 'WebCrypto verifies it with the did:key');
  if (atCrypto) {
    const valid = await atCrypto.verifySignature(key.did, base, sig, { format: 'compact', allowMalleableSig: true });
    ok(valid === true, '@atproto/crypto verifies it as the PDS does (compact, either S)');
  }
  ok(!(await verifyWith(key.did, enc(S.signatureBase(h.authorization, 'did:plc:other')), sig)), 'a different audience does not verify');
});

// ─── audience, exp, refusals ────────────────────────────────────────────────

await group('audience, exp and refusals', async () => {
  eq(S.audienceFor('com.atproto.space.listRecords', { space: GROUP_SPACE, repo: W2 }), W2, 'listRecords is addressed to its repo');
  eq(S.audienceFor('com.atproto.space.getRecord', { space: GROUP_SPACE, repo: W3 }), W3, 'getRecord too');
  eq(S.audienceFor('com.atproto.space.listRepos', { space: GROUP_SPACE }), AUTH, 'listRepos is addressed to the authority');
  let threw = false;
  try {
    S.audienceFor('com.atproto.space.putRecord', { space: GROUP_SPACE, repo: W2 });
  } catch {
    threw = true;
  }
  ok(threw, 'putRecord is never credentialed');

  const jwt = (p) => `${Buffer.from('{}').toString('base64url')}.${Buffer.from(JSON.stringify(p)).toString('base64url')}.sig`;
  eq(S.jwtExp(jwt({ exp: 1234 })), 1234, 'jwtExp reads exp');
  eq(S.jwtExp('nonsense'), null, 'jwtExp of a non-JWT is null');

  const D = S.delegationRefusal;
  eq(D({ status: 501, error: 'MethodNotImplemented' }), 'unsupported', 'delegation 501');
  eq(D({ status: 404 }), 'unsupported', 'delegation 404');
  eq(D({ status: 400, error: 'XRPCNotSupported' }), 'unsupported', 'delegation XRPCNotSupported');
  eq(D({ status: 403, error: 'ScopeMissingError' }), 'scope', 'delegation ScopeMissingError');
  eq(D({ status: 403, error: 'InsufficientScope' }), 'scope', 'delegation InsufficientScope');
  eq(D({ status: 500, error: 'InternalServerError' }), null, 'delegation 500 is a failure, not a refusal');
  eq(D({ status: 401, error: 'InvalidToken' }), null, 'delegation 401 is a session problem');

  const R = S.credentialRefusal;
  eq(R({ status: 400, error: 'SpaceNotFound' }), 'not-member', 'SpaceNotFound');
  eq(R({ status: 400, error: 'UserNotAuthorized' }), 'not-member', 'UserNotAuthorized (older hosts)');
  eq(R({ status: 400, error: 'NotAuthorized' }), 'not-member', 'NotAuthorized');
  eq(R({ status: 400, error: 'SpaceDeleted' }), 'deleted', 'SpaceDeleted');
  eq(R({ status: 400, error: 'AppNotAuthorized' }), 'app-refused', 'AppNotAuthorized');
  eq(R({ status: 400, error: 'InvalidClientAttestation' }), 'app-refused', 'InvalidClientAttestation');
  eq(R({ status: 400, error: 'InvalidDelegationToken' }), 'retry', 'InvalidDelegationToken is retried');
  eq(R({ status: 501 }), 'unsupported', 'an authority without spaces');
  eq(R({ status: 502 }), null, 'a 502 is a failure');
  eq(R({ status: 400, error: 'InvalidRequest' }), null, 'InvalidRequest is a failure');
  for (const code of ['unsupported', 'scope', 'not-member', 'deleted', 'app-refused', 'version', 'deactivated', 'unknown-host']) {
    ok(S.REFUSAL_CODES.includes(code), `refusal code ${code} is listed`);
  }
});

// ─── scopes, coverage, capabilities ─────────────────────────────────────────

await group('scopes and coverage', async () => {
  eq(
    config.buildSpaceScopes({ mode: 'typed', groupHosts: ['https://opensocial.fyi'] }),
    [
      'space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete',
      'space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete',
      'space:to.atpota.tracker.hostedGroup?authority=*',
    ],
    'typed scopes, with a group host'
  );
  eq(config.buildSpaceScopes({ mode: 'typed', groupHosts: [] }).length, 2, 'no hostedGroup grant without a group host');
  const wild = config.buildSpaceScopes({ mode: 'wildcard', groupHosts: [] });
  ok(wild.length === 1 && wild[0].startsWith('space:*?authority=*&collection='), 'wildcard: one space:* grant');
  for (const c of [...new Set(Object.values(config.SPACE_COLLECTIONS).flat())]) {
    ok(wild[0].includes(`collection=${c}&`) || wild[0].includes(`collection=${c}`), `wildcard names ${c}`);
  }
  ok(/action=read&action=create&action=update&action=delete&manage=create&manage=update&manage=delete$/.test(wild[0]), 'wildcard actions and manage');
  eq(config.buildOAuthScope({ spacesEnabled: false, mode: 'typed', groupHosts: [] }), 'atproto transition:generic', 'spaces off: the base scope');
  eq(config.buildOAuthScope({ spacesEnabled: true, mode: 'typed', groupHosts: [], spaces: 'off' }), 'atproto transition:generic', 'spaces=off: the base scope');
  ok(config.buildOAuthScope({ spacesEnabled: true, mode: 'typed', groupHosts: [] }).startsWith('atproto transition:generic space:'), 'spaces on: base plus grants');
  ok(quiet(() => config.clientMetadata).scope === config.OAUTH_SCOPE, 'the client metadata declares what sign-in asks for');
  ok(config.OAUTH_SCOPE.startsWith(config.BASE_OAUTH_SCOPE), 'the declaration includes the base scope (the fallback stays inside it)');
  eq(config.parseSpaceScopesMode('WILDCARD'), 'wildcard', 'SPACE_SCOPES=wildcard');
  eq(quiet(() => config.parseSpaceScopesMode('bogus')), 'typed', 'an unknown SPACE_SCOPES is typed');

  const g = S.parseSpaceGrant('space:to.atpota.tracker.group');
  eq(g, { type: C('group'), authority: 'self', skey: '*', collection: null, action: ['read', 'create', 'update', 'delete'], manage: null }, 'a bare grant\'s defaults');
  eq(S.parseSpaceGrant('space:to.atpota.tracker.group?authority=*&colour=red'), null, 'an unknown param makes it unparseable');
  eq(S.parseSpaceGrant('space:to.atpota.tracker.group?action=fly'), null, 'an unknown action too');
  eq(S.parseSpaceGrant('repo:to.atpota.tracker.group'), null, 'not a space grant');

  const cols = (type) => config.SPACE_COLLECTIONS[type].map((c) => `collection=${c}`).join('&');
  const granted = [
    'atproto transition:generic',
    `space:${T.personal}?authority=${encodeURIComponent(ME)}&${cols(T.personal)}&manage=create&manage=update&manage=delete`,
    `space:${T.group}?authority=*&${cols(T.group)}&manage=create&manage=update&manage=delete`,
    `space:${T.hostedGroup}?authority=*&${cols(T.hostedGroup)}`,
  ].join(' ');
  eq(S.spaceCoverage(granted, ME), { any: true, wildcard: false, personal: true, group: true, hostedGroup: true }, 'a granted typed scope covers all three');
  const noMembership = granted.replace(`&collection=${C('membership')}`, '');
  eq(S.spaceCoverage(noMembership, ME).group, false, 'a group grant from before membership was declared does not cover groups');
  eq(S.spaceCoverage(granted.replace(/&manage=create&manage=update&manage=delete/, ''), ME).personal, false, 'personal needs manage=create');
  eq(S.spaceCoverage(granted.replace(`space:${T.group}?authority=*`, `space:${T.group}?authority=self`), ME).group, false, 'groups need authority=* (others\' groups)');
  eq(S.spaceCoverage(`space:${T.group}?authority=*&manage=create&manage=update&manage=delete`, ME).group, false, 'a bare grant the server never expanded writes nothing');
  eq(S.spaceCoverage('atproto transition:generic', ME), { any: false, wildcard: false, personal: false, group: false, hostedGroup: false }, 'no space grant');
  eq(S.spaceCoverage(null, ME).any, false, 'no scope at all');
  const wildGranted = `atproto transition:generic ${wild[0]}`;
  eq(S.spaceCoverage(wildGranted, ME), { any: true, wildcard: true, personal: true, group: true, hostedGroup: true }, 'space:* covers all three');

  const B = sessionApi.buildCapabilities;
  eq(
    B({ spacesEnabled: true, grantedScope: granted, userDid: ME, groupHosts: ['https://opensocial.fyi'] }),
    {
      spaces: true,
      spaceTypes: { personal: true, group: true, hostedGroup: true },
      spacesEnv: true,
      spacesRefused: false,
      groups: true,
      spacesWildcard: false,
      groupHosts: ['opensocial.fyi'],
    },
    'capabilities, all granted'
  );
  const off = B({ spacesEnabled: false, grantedScope: granted, userDid: ME, groupHosts: [] });
  ok(off.spaces === false && off.spacesEnv === false && off.groups === false && off.spaceTypes.group === false, 'ENABLE_SPACES off: nothing, whatever was granted');
  const refused = B({ spacesEnabled: true, grantedScope: 'atproto transition:generic', userDid: ME, groupHosts: ['https://opensocial.fyi'], spacesRefused: true });
  ok(refused.spacesRefused === true && refused.spaces === false && refused.groups === false, 'a fallback session: spacesRefused');
  ok(B({ spacesEnabled: true, grantedScope: granted, userDid: ME, groupHosts: [], spacesRefused: true }).spacesRefused === false, 'spacesRefused only while nothing was granted');
  ok(B({ spacesEnabled: true, grantedScope: granted, userDid: ME, groupHosts: [] }).groups === false, 'groups need a group host');
});

// ─── the backend's copy of the declarations ─────────────────────────────────

await group('SPACE_COLLECTIONS against the lexicons', async () => {
  const expectKey = { [T.personal]: 'literal:self', [T.group]: 'tid', [T.hostedGroup]: 'literal:self' };
  for (const type of Object.values(T)) {
    const file = join(ROOT, 'lexicons', `${type}.json`);
    if (!existsSync(file)) {
      ok(false, `lexicons/${type}.json exists`);
      continue;
    }
    const lex = JSON.parse(readFileSync(file, 'utf8'));
    const main = lex?.defs?.main;
    ok(lex.id === type && main?.type === 'space', `${type} is a "type": "space" declaration`);
    eq(main?.key, expectKey[type], `${type}'s key`);
    eq([...(main?.collections || [])].sort(), [...config.SPACE_COLLECTIONS[type]].sort(), `${type}'s collections match backend/lib/config.js`);
  }
  ok(config.SPACE_COLLECTIONS[T.group].includes(C('membership')), 'the group type declares membership');
  ok(!config.SPACE_COLLECTIONS[T.hostedGroup].includes(C('membership')), 'the hosted type does not');
  ok(existsSync(join(ROOT, 'lexicons', `${C('membership')}.json`)), 'lexicons/to.atpota.tracker.membership.json exists');
});

// ─── outbound host rules ────────────────────────────────────────────────────

await group('outbound host rules', async () => {
  const U = (u, o) => !!config.outboundUrl(u, o);
  for (const u of ['https://pds.example.com', 'https://bsky.social/xrpc/x', 'https://opensocial.fyi']) ok(U(u), `allowed: ${u}`);
  for (const u of [
    'http://pds.example.com',
    'https://pds.example.com:8443',
    'https://127.0.0.1',
    'https://10.1.2.3',
    'https://[::1]',
    'https://0x7f000001',
    'https://2130706433',
    'https://localhost',
    'https://api.localhost',
    'https://printer.local',
    'https://svc.internal',
    'https://intranet',
    'https://user:pw@pds.example.com',
    'ftp://pds.example.com',
    'not a url',
    'https://localhost./',
    'https://printer.local./',
    'https://127.0.0.1./',
  ]) ok(!U(u), `refused: ${u}`);
  ok(U('https://pds.example.com./'), 'a trailing dot on a public name is still that name');
  ok(U('http://localhost:2583', { allowInsecure: true }), 'allowInsecure lets local development through');

  for (const ip of [
    '127.0.0.1', '10.0.0.1', '172.16.5.4', '192.168.1.1', '169.254.169.254', '100.64.0.1', '0.0.0.0', '224.0.0.1',
    '::1', '::', 'fe80::1', 'fd00::1', '::ffff:127.0.0.1', '::ffff:7f00:1', 'ff02::1',
    // the same addresses written other ways, and v4 carried inside v6
    '0:0:0:0:0:0:0:1', '0000::0001', '::127.0.0.1', '::7f00:1', '::ffff:0:7f00:1', '::FFFF:A9FE:A9FE',
    '64:ff9b::10.0.0.1', '64:ff9b::a00:1', '64:ff9b:1::1', '2002:7f00:1::', '2002:c0a8:101::1', '2001:0:4136:e378::1',
    'fec0::1', '2001:db8::1', 'FE80::1%eth0', 'not:an:address',
  ]) {
    ok(S.isPrivateAddress(ip), `private: ${ip}`);
  }
  for (const ip of ['8.8.8.8', '1.1.1.1', '2606:4700:4700::1111', '172.32.0.1', '::ffff:8.8.8.8', '64:ff9b::8.8.8.8', '2002:808:808::1', '2a00:1450:4001:82a::200e']) {
    ok(!S.isPrivateAddress(ip), `public: ${ip}`);
  }

  eq(S.didDocumentUrl(ME, { plcUrl: 'https://plc.directory/' }), `https://plc.directory/${ME}`, 'did:plc through the PLC directory');
  eq(S.didDocumentUrl('did:web:example.com'), 'https://example.com/.well-known/did.json', 'did:web');
  eq(S.didDocumentUrl('did:web:localhost%3A2583'), null, 'did:web with a port: refused');
  eq(S.didDocumentUrl('did:web:localhost%3A2583', { allowInsecure: true }), 'http://localhost:2583/.well-known/did.json', '... unless local development');
  eq(S.didDocumentUrl('did:web:example.com:user:alice'), null, 'did:web with a path: refused');
  eq(S.didDocumentUrl('did:plc:short'), null, 'a malformed did:plc');
  eq(S.didDocumentUrl('did:key:zDnaexample'), null, 'did:key has no document here');

  const doc = (endpoint, id = W2, sid = '#atproto_pds') => ({ id, service: [{ id: sid, type: 'AtprotoPersonalDataServer', serviceEndpoint: endpoint }] });
  eq(S.pdsFromDocument(doc('https://pds.example.com/'), W2), 'https://pds.example.com', '#atproto_pds origin');
  eq(S.pdsFromDocument(doc('https://pds.example.com', W2, `${W2}#atproto_pds`), W2), 'https://pds.example.com', 'the full-id form');
  eq(S.pdsFromDocument(doc('https://pds.example.com', W3), W2), null, 'a document for another DID');
  eq(S.pdsFromDocument(doc('http://pds.example.com'), W2), null, 'an http endpoint');
  eq(S.pdsFromDocument(doc('https://169.254.169.254'), W2), null, 'an address endpoint');
  eq(S.pdsFromDocument(doc('https://pds.example.com', W2, '#atproto_space_host'), W2), null, '#atproto_space_host is not honoured');

  const P = (raw, o) => quiet(() => config.parseGroupHosts(raw, o));
  eq(P(undefined, { spacesEnabled: true }), ['https://opensocial.fyi'], 'GROUP_HOSTS unset: opensocial.fyi');
  eq(P('', { spacesEnabled: true }), [], 'GROUP_HOSTS empty: off');
  eq(P('off', { spacesEnabled: true }), [], 'GROUP_HOSTS=off');
  eq(P(undefined, { spacesEnabled: false }), [], 'spaces off: no group hosts');
  eq(P('opensocial.fyi, https://groups.example.org', { spacesEnabled: true }), ['https://opensocial.fyi', 'https://groups.example.org'], 'a list');
  eq(P('http://groups.example.org,https://x.example/path', { spacesEnabled: true }), [], 'http and paths are dropped');

  // safeFetch: no redirects, the budget, the byte cap, the address check.
  const seen = [];
  const fakeFetch = async (url, init) => {
    seen.push(init);
    return new Response(url.includes('big') ? 'x'.repeat(2000) : '{"a":1}', { status: 200 });
  };
  const ctx = { fetch: fakeFetch, lookup: null, budget: { left: 2 } };
  const r = await S.safeFetch('https://pds.example.com/a', {}, ctx);
  ok(r.ok && r.json?.a === 1, 'safeFetch reads JSON');
  ok(seen[0].redirect === 'error' && !!seen[0].signal, 'redirect: error, with a timeout signal');
  let code = null;
  try {
    await S.safeFetch('https://pds.example.com/big', {}, { ...ctx, maxBytes: 100 });
  } catch (e) {
    code = e.code;
  }
  eq(code, 'too-large', 'a body over the cap');
  code = null;
  try {
    await S.safeFetch('https://pds.example.com/b', {}, ctx);
    await S.safeFetch('https://pds.example.com/c', {}, ctx);
  } catch (e) {
    code = e.code;
  }
  eq(code, 'budget', 'the call budget ends the requests');
  code = null;
  try {
    await S.safeFetch('https://rebind.example.com/', {}, { fetch: fakeFetch, lookup: async () => ['127.0.0.1'] });
  } catch (e) {
    code = e.code;
  }
  eq(code, 'blocked-host', 'a name that resolves to a private address');
  code = null;
  try {
    await S.safeFetch('https://127.0.0.1/', {}, { fetch: fakeFetch, lookup: null });
  } catch (e) {
    code = e.code;
  }
  eq(code, 'blocked-host', 'an address literal');
});

// ─── request checks ─────────────────────────────────────────────────────────

await group('/spaces/read request checks', async () => {
  const V = S.validateReadRequest;
  const good = V({ space: GROUP_SPACE, collections: [C('challenge'), C('entry')] });
  ok(good.ok && good.type === T.group && good.authority === AUTH, 'a group read');
  ok(V({ space: GROUP_SPACE, collections: ['com.atproto.memberspace.member'] }).ok, 'published members, in a group');
  ok(!V({ space: `at://${ME}/space/${T.personal}/self`, collections: ['com.atproto.memberspace.member'] }).ok, '... not in a personal space');
  ok(!V({ space: HOSTED_SPACE, collections: ['com.atproto.memberspace.member'] }).ok, '... not in a hosted group');
  ok(!V({ space: `at://${ME}/space/${T.personal}/self`, collections: [C('challenge')] }).ok, 'a collection the type does not declare');
  ok(!V({ space: `at://${ME}/space/${T.personal}/other`, collections: [C('entry')] }).ok, 'a personal space not at self');
  ok(!V({ space: `at://${AUTH}/space/fyi.opensocial.chat/chat`, collections: [C('entry')] }).ok, 'another app\'s space type');
  ok(!V({ space: `${GROUP_SPACE}/${W2}/${C('entry')}/3kabc`, collections: [C('entry')] }).ok, 'a record URI is not a space');
  ok(!V({ space: GROUP_SPACE, collections: [] }).ok, 'no collections');
  ok(!V({ space: GROUP_SPACE, collections: [C('entry')], dids: ['alice.bsky.social'] }).ok, 'dids must be DIDs');
  ok(!V({ space: GROUP_SPACE, collections: [C('entry')], dids: Array.from({ length: 501 }, () => W2) }).ok, 'at most 500 dids');
  ok(!V('{"space":1}').ok, 'a text body');
  eq(V({ space: GROUP_SPACE, collections: [C('entry'), C('entry')], dids: [W2, W2] }).collections, [C('entry')], 'duplicates folded');

  const F = readApi.failureOf;
  eq(F(new S.OutboundError('timeout', 'secret')), { status: 502, code: 'host-unreachable' }, 'a timeout');
  eq(F(new S.OutboundError('blocked-host', 'secret')), { status: 502, code: 'host-unresolved' }, 'a refused host');
  eq(F(Object.assign(new Error('Invalid token'), { status: 401 })), { status: 401, code: 'OAUTH_SESSION_MISSING' }, 'a dead session');
  eq(F(new Error('boom')), { status: 500, code: 'internal' }, 'anything else');
});

await group('proxy allow-list (proxy-1)', async () => {
  const P = (nsid, httpMethod = 'GET', args = {}, more = {}) =>
    proxy.checkProxyCall({ nsid, httpMethod, query: httpMethod === 'GET' ? args : {}, body: httpMethod === 'POST' ? args : null, userDid: ME, spacesEnabled: true, ...more });

  for (const nsid of [
    'sessionManager.fetchHandler',
    'sessionManager.sessionGetter.getSession',
    'constructor.constructor',
    'com.atproto.server.getServiceAuth',
    'com.atproto.space.getDelegationToken',
    'com.atproto.space.getSpaceCredential',
    'com.atproto.space.importRepo',
    'com.atproto.space.importSpaceMeta',
    'com.atproto.space.exportSpaceMeta',
    'com.atproto.space.removeWriter',
    'com.atproto.space.registerNotify',
    'com.atproto.space.unregisterNotify',
    'com.atproto.space.applyWrites',
    'com.atproto.simplespace.createSpace',
    'com.atproto.repo.applyWrites',
    'com.atproto.identity.updateHandle',
    'app.bsky.feed.getTimeline',
    'chat.bsky.convo.listConvos',
    '../../etc/passwd',
  ]) {
    const v = P(nsid, 'GET', { space: GROUP_SPACE });
    ok(!v.ok, `refused: ${nsid}`);
  }
  const src = readFileSync(join(BACKEND, 'api', 'oauth', 'proxy.js'), 'utf8');
  ok(!/xrpcMethod\.split\(/.test(src) && !/current\[part\]/.test(src), 'the proxy never walks the method name as properties');

  for (const [nsid, http] of [
    ['com.atproto.repo.createRecord', 'POST'],
    ['com.atproto.repo.putRecord', 'POST'],
    ['com.atproto.repo.deleteRecord', 'POST'],
    ['com.atproto.repo.getRecord', 'GET'],
    ['com.atproto.repo.listRecords', 'GET'],
    ['com.atproto.repo.describeRepo', 'GET'],
    ['app.bsky.actor.getProfile', 'GET'],
  ]) {
    ok(P(nsid, http, { repo: ME, collection: C('entry'), rkey: 'x', record: {} }).ok, `allowed: ${nsid}`);
    ok(!P(nsid, http === 'GET' ? 'POST' : 'GET', { repo: ME }).ok, `${nsid} with the wrong HTTP method`);
  }
  ok(!proxy.checkProxyCall({ nsid: 'com.atproto.repo.putRecord', httpMethod: 'POST', body: 'https://attacker.example/x', userDid: ME, spacesEnabled: true }).ok, 'a text body is refused (the SSRF shape)');

  const put = (space, collection, repo = ME) => P('com.atproto.space.putRecord', 'POST', { space, repo, collection, rkey: 'self', record: { $type: collection } });
  ok(put(GROUP_SPACE, C('membership')).ok, 'a membership write into a group');
  ok(put(GROUP_SPACE, C('entry')).ok, 'an entry into a group');
  ok(put(HOSTED_SPACE, C('challenge')).ok, 'a challenge into a hosted group');
  ok(!put(HOSTED_SPACE, C('membership')).ok, 'no membership in a hosted group');
  ok(!put(`at://${ME}/space/${T.personal}/self`, C('challenge')).ok, 'no challenge in a personal space');
  ok(!put(GROUP_SPACE, C('entry'), W2).ok, 'someone else\'s repo');
  ok(!put(`at://${AUTH}/space/fyi.opensocial.chat/chat`, 'fyi.opensocial.chat.message').ok, 'another app\'s space');
  ok(!put(GROUP_SPACE, 'com.atproto.memberspace.member').ok, 'a published member record is never written');
  ok(P('com.atproto.space.listRecords', 'GET', { space: GROUP_SPACE, repo: ME, collection: 'com.atproto.memberspace.member' }).ok, 'reading published members');

  ok(!P('com.atproto.space.listSpaces', 'GET', {}).ok, 'an unfiltered listSpaces');
  ok(!P('com.atproto.space.listSpaces', 'GET', { spaceType: 'fyi.opensocial.members' }).ok, 'listSpaces of another type');
  for (const type of Object.values(T)) ok(P('com.atproto.space.listSpaces', 'GET', { spaceType: type, did: ME }).ok, `listSpaces of ${type}`);

  const create = (spaceType, skey, policy) => P('com.atproto.space.createSpace', 'POST', { spaceType, skey, policy });
  ok(create(T.personal, 'self', { $type: 'com.atproto.personalspace.policy' }).ok, 'the personal space');
  ok(!create(T.personal, 'other', { $type: 'com.atproto.personalspace.policy' }).ok, 'a personal space not at self');
  ok(!create(T.personal, 'self', { $type: 'com.atproto.memberspace.policy' }).ok, 'a personal space with a member policy');
  ok(create(T.group, '3kgroupabc22', { $type: 'com.atproto.memberspace.policy', publishMembers: true }).ok, 'a group');
  ok(!create(T.group, '3kgroupabc22', { $type: 'com.atproto.memberspace.policy', publicRead: true }).ok, 'a group open to everyone');
  ok(!create(T.hostedGroup, 'self', { $type: 'com.atproto.memberspace.policy' }).ok, 'a hosted group space (the host makes it)');
  ok(!P('com.atproto.space.updateSpace', 'POST', { space: GROUP_SPACE, policy: { $type: 'com.atproto.memberspace.policy', publicWrite: true } }).ok, 'opening a group to every writer');
  ok(!P('com.atproto.space.deleteSpace', 'POST', { space: HOSTED_SPACE }).ok, 'deleting a hosted group\'s space');
  ok(P('com.atproto.space.deleteSpace', 'POST', { space: GROUP_SPACE }).ok, 'deleting your own group');
  ok(P('com.atproto.space.clearRecords', 'POST', { space: HOSTED_SPACE, repo: ME }).ok, 'clearing your own records');
  ok(!P('com.atproto.space.clearRecords', 'POST', { space: HOSTED_SPACE, repo: W2 }).ok, 'clearing someone else\'s');

  ok(P('com.atproto.memberspace.putMember', 'POST', { space: GROUP_SPACE, did: W2, read: true, write: true }).ok, 'adding a member');
  ok(!P('com.atproto.memberspace.putMember', 'POST', { space: GROUP_SPACE, did: ME, read: true, write: true }).ok, 'adding the owner');
  ok(!P('com.atproto.memberspace.putMember', 'POST', { space: `at://${ME}/space/${T.personal}/self`, did: W2, read: true, write: true }).ok, 'a member list on a personal space');
  ok(!P('com.atproto.memberspace.listMembers', 'GET', { space: HOSTED_SPACE }).ok, 'a member list on a hosted group');

  const offV = P('com.atproto.space.putRecord', 'POST', { space: GROUP_SPACE, repo: ME, collection: C('entry'), rkey: 'x', record: {} }, { spacesEnabled: false });
  eq([offV.status, offV.code], [501, 'MethodNotImplemented'], 'spaces off: answered as a PDS without them (the outbox holds the op)');

  eq(proxy.proxyTargetOf('did:web:api.bsky.app#bsky_appview'), ['did:web:api.bsky.app', 'bsky_appview'], 'a proxy target');
  eq(proxy.proxyTargetOf('https://evil.example'), null, 'not a did#service');
  eq(proxy.proxyTargetOf('did:web:api.bsky.app'), null, 'no service id');
});

// ─── the credential flow and the read, on a fake network ────────────────────

const PDS_OF = { [ME]: 'https://pds-me.test', [AUTH]: 'https://pds-auth.test', [W2]: 'https://pds-w2.test', [W3]: 'https://pds-w3.test', [OUT]: 'https://pds-out.test' };
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

function fakeWorld(opts = {}) {
  const clock = { now: 1_800_000_000_000 };
  const st = { tokens: 0, exchanges: [], listRepos: 0, listRecords: {}, asked: [], credentialed: [], badRequests: [], creds: new Map(), unauthorized: 0, getRecord: [] };
  const writers = opts.writers || [ME, W2, W3];
  const pdsOf = { ...PDS_OF, ...(opts.pds || {}) };
  const session = {
    did: ME,
    async fetchHandler(path, init = {}) {
      const url = new URL(path, 'https://pds-me.test');
      if (url.pathname === '/xrpc/com.atproto.space.getDelegationToken') {
        if (opts.delegationHang) return new Promise(() => {});
        if (opts.delegation) {
          const o = opts.delegation(st.tokens);
          if (o) return json({ error: o.error, message: 'the PDS says something private' }, o.status);
        }
        st.tokens += 1;
        return json({ token: `dt-${st.tokens}` });
      }
      return json({ error: 'MethodNotImplemented' }, 501);
    },
  };
  async function verify(init, audience) {
    const h = init.headers || {};
    const auth = h.authorization || '';
    if (!auth.startsWith('Atproto-Space-Credential ')) return 'scheme';
    const cred = auth.slice('Atproto-Space-Credential '.length);
    const bound = st.creds.get(cred);
    if (!bound) return 'unknown-credential';
    if (clock.now / 1000 > bound.exp) return 'expired';
    if (h['atproto-space-audience'] !== audience) return 'audience';
    if (h['signature-input'] !== `atproto-space-credential=${S.SIGNATURE_PARAMS}`) return 'signature-input';
    const m = /^atproto-space-credential=:(.+):$/.exec(h.signature || '');
    if (!m) return 'signature';
    const sig = new Uint8Array(Buffer.from(m[1], 'base64'));
    const valid = sig.length === 64 && (await verifyWith(bound.kid, enc(S.signatureBase(auth, h['atproto-space-audience'])), sig));
    return valid ? null : 'bad-signature';
  }
  async function fetch(href, init = {}) {
    const url = new URL(href);
    if (url.origin === 'https://plc.test') {
      const did = url.pathname.slice(1);
      if (!pdsOf[did]) return json({ message: 'not found' }, 404);
      return json({ id: did, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: pdsOf[did] }] });
    }
    const nsid = url.pathname.replace('/xrpc/', '');
    if (nsid === 'com.atproto.space.getSpaceCredential') {
      if (url.origin !== PDS_OF[AUTH]) return json({ error: 'SpaceNotFound' }, 400);
      const n = st.exchanges.length;
      const body = JSON.parse(init.body);
      st.exchanges.push({ body, authorization: (init.headers || {}).authorization, method: init.method });
      try {
        S.publicKeyFromDidKey(body.credentialKid);
      } catch {
        return json({ error: 'InvalidRequest', message: 'credentialKid must be a P-256 did:key' }, 400);
      }
      if (opts.exchange) {
        const o = opts.exchange(n, body);
        if (o) return json({ error: o.error, message: 'the authority says something private' }, o.status || 400);
      }
      const exp = Math.floor(clock.now / 1000) + (opts.life || 600);
      const credential = `${Buffer.from('{"typ":"atproto-space-credential+jwt"}').toString('base64url')}.${Buffer.from(
        JSON.stringify({ iss: AUTH, sub: body.space, cnf: { kid: body.credentialKid }, exp, jti: `j${n}` })
      ).toString('base64url')}.sig${n}`;
      st.creds.set(credential, { kid: body.credentialKid, exp });
      return json({ credential });
    }
    if (nsid === 'com.atproto.space.listRepos') {
      st.listRepos += 1;
      const why = await verify(init, AUTH);
      st.credentialed.push({ nsid, audience: (init.headers || {})['atproto-space-audience'], why });
      if (opts.unauthorized && st.unauthorized < opts.unauthorized) {
        st.unauthorized += 1;
        return json({ error: 'CredentialRevoked', message: 'revoked' }, 401);
      }
      if (why) return json({ error: 'AuthRequired', message: why }, 401);
      if (opts.listRepos) return json(...[].concat(opts.listRepos(st.listRepos, url.searchParams)));
      return json({ repos: writers.map((did, i) => ({ did, repoRev: 'r', data: { $bytes: '' }, spaceRev: String(i + 1) })), cursor: String(writers.length) });
    }
    if (nsid === 'com.atproto.space.listRecords') {
      const repo = url.searchParams.get('repo');
      st.listRecords[repo] = (st.listRecords[repo] || 0) + 1;
      if (url.origin !== pdsOf[repo]) return json({ error: 'RepoNotFound' }, 400);
      const why = await verify(init, repo);
      st.credentialed.push({ nsid, audience: (init.headers || {})['atproto-space-audience'], why, repo });
      if (why) return json({ error: 'AuthRequired', message: why }, 401);
      const collection = url.searchParams.get('collection');
      st.asked.push({ repo, collection, limit: url.searchParams.get('limit') });
      if (url.searchParams.get('limit') !== '1000') st.badRequests.push('listRecords limit is not 1000');
      const o = opts.records?.[repo];
      if (typeof o === 'function') {
        const v = await o(st.listRecords[repo], url.searchParams, init);
        return v instanceof Response ? v : json(...[].concat(v));
      }
      if (o && o.status) return json({ error: o.error, message: 'the writer\'s PDS says something private' }, o.status);
      const recs = o || [
        { collection: C('entry'), rkey: `e-${repo.slice(-4)}`, cid: 'bafy1', value: { $type: C('entry'), value: 1 } },
        { collection: C('challenge'), rkey: 'c1', cid: 'bafy2', value: { $type: C('challenge') } },
        { collection: 'fyi.opensocial.access', rkey: 'self', cid: 'bafy3', value: {} },
        { collection: C('entry'), rkey: '../bad', cid: 'bafy4', value: {} },
      ];
      // As the alpha PDS: `collection` filters (a host that ignores it is a fake option).
      return json({ records: collection && !opts.ignoreCollection ? recs.filter((r) => r.collection === collection) : recs });
    }
    if (nsid === 'com.atproto.space.getRecord') {
      const h = init.headers || {};
      const repo = url.searchParams.get('repo');
      const collection = url.searchParams.get('collection');
      const rkey = url.searchParams.get('rkey');
      st.getRecord.push({ repo, collection, rkey, space: url.searchParams.get('space'), wantMac: h['atproto-space-want-mac'] });
      if (url.origin !== pdsOf[repo]) return json({ error: 'RepoNotFound' }, 400);
      const why = await verify(init, repo);
      st.credentialed.push({ nsid, audience: h['atproto-space-audience'], why, repo });
      if (why) return json({ error: 'AuthRequired', message: why }, 401);
      // As the alpha PDS (api/com/atproto/space/util.js#getSpaceMacSecret, @atproto/space mac.ts):
      // a credential must ask for a record MAC, version 1, with a P-256 did:key.
      const m = /^type="([^"]*)", ver=(\d+), key_share="([^"]*)"$/.exec(h['atproto-space-want-mac'] || '');
      let shareOk = false;
      try {
        shareOk = !!m && S.publicKeyFromDidKey(m[3]).length === 65;
      } catch {}
      if (!m || m[1] !== 'atproto-space-record' || m[2] !== '1' || !shareOk) return json({ error: 'BadSpaceMac', message: 'missing or malformed MAC header' }, 400);
      const o = opts.getRecord?.[repo];
      if (o && o.status) return json({ error: o.error, message: 'the writer\'s PDS says something private' }, o.status);
      if (typeof o === 'function') {
        const v = await o(url.searchParams, init);
        return v instanceof Response ? v : json(...[].concat(v));
      }
      const recs = Array.isArray(opts.records?.[repo]) ? opts.records[repo] : [
        { collection: C('entry'), rkey: `e-${repo.slice(-4)}`, cid: 'bafy1', value: { $type: C('entry'), value: 1 } },
        { collection: C('challenge'), rkey: 'c1', cid: 'bafy2', value: { $type: C('challenge') } },
      ];
      const hit = recs.find((r) => r.collection === collection && r.rkey === rkey);
      if (!hit) return json({ error: 'RecordNotFound', message: 'Could not locate record' }, 400);
      return new Response(JSON.stringify({ uri: `at://${repo}/${collection}/${rkey}`, cid: hit.cid, value: hit.value }), {
        status: 200,
        headers: { 'content-type': 'application/json', 'atproto-space-mac': 'type="atproto-space-record", ver=1, mac=:AAAA:' },
      });
    }
    return json({ error: 'MethodNotImplemented' }, 501);
  }
  const client = S.createSpaceClient({ fetch, lookup: opts.lookup || null, now: () => clock.now, plcUrl: 'https://plc.test', allowInsecure: false, budget: opts.budget });
  return { clock, st, session, client };
}

// A request that never answers: it fails only when its signal aborts, as fetch does.
const hang = (init) =>
  new Promise((_, reject) => {
    if (init?.signal?.aborted) reject(init.signal.reason);
    init?.signal?.addEventListener('abort', () => reject(init.signal.reason), { once: true });
  });
const delay = (ms) => new Promise((r) => setTimeout(r, ms));
// A promise, or 'hung' when it takes longer than `ms` (so a check can fail without hanging the script).
const within = (ms, p) => Promise.race([p, delay(ms).then(() => 'hung')]);
// A repo as the alpha PDS lists it (actor-store/space/reader.js#listRecords):
// `collection` filters, uri descending, the cursor the last uri of a full page.
function alphaRepo(list, onPage = null) {
  const rows = list.map((r) => ({ cid: 'bafy', ...r, key: `${r.collection}/${r.rkey}` })).sort((a, b) => (a.key < b.key ? 1 : a.key > b.key ? -1 : 0));
  return (n, params) => {
    const collection = params.get('collection');
    const limit = Math.min(1000, Math.max(1, Number(params.get('limit') || 50)));
    const cursor = params.get('cursor');
    if (onPage) onPage({ n, collection, limit, cursor });
    const page = rows.filter((r) => (!collection || r.collection === collection) && (!cursor || r.key < cursor)).slice(0, limit);
    return { records: page.map(({ key, ...r }) => r), ...(page.length < limit ? {} : { cursor: page.at(-1).key }) };
  };
}
// DIDs that sort in order: did:plc:<prefix…><a…>.
const didsOf = (prefix, n) => Array.from({ length: n }, (_, i) => `did:plc:${prefix.padEnd(22, prefix.slice(-1))}${'abcdefghijklmnopqrstuvwxyz'[Math.floor(i / 26)]}${'abcdefghijklmnopqrstuvwxyz'[i % 26]}`);

await group('the credential flow and the read', async () => {
  const w = fakeWorld();
  const out = await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')], alsoRead: [AUTH] });
  ok(!out.refused, `the read is not refused (${out.refused})`);
  eq(out.writers, [ME, W2, W3], 'the writer set');
  eq(out.records.map((r) => r.uri).sort(), [ME, W2, W3].map((d) => `${GROUP_SPACE}/${d}/${C('entry')}/e-${d.slice(-4)}`).sort(), 'records of the asked-for collection only, URIs built');
  ok(out.partial === false && out.truncated === false && out.failures.length === 0, 'complete');
  const ex = w.st.exchanges[0];
  ok(ex && ex.method === 'POST' && !ex.authorization, 'getSpaceCredential: a POST with no Authorization header');
  eq(Object.keys(ex.body).sort(), ['credentialKid', 'delegationToken', 'space'], 'its body: space, credentialKid, delegationToken');
  ok(ex.body.space === GROUP_SPACE && ex.body.delegationToken === 'dt-1' && ex.body.credentialKid.startsWith('did:key:zDn'), 'the space, the token, a P-256 did:key');
  ok(w.st.credentialed.every((c) => c.why === null), `every credentialed request verified (${w.st.credentialed.map((c) => c.why).filter(Boolean)})`);
  ok(w.st.credentialed.filter((c) => c.nsid.endsWith('listRepos')).every((c) => c.audience === AUTH), 'listRepos addressed to the authority');
  ok(w.st.credentialed.filter((c) => c.nsid.endsWith('listRecords')).every((c) => c.audience === c.repo), 'listRecords addressed to each writer');
  eq(w.st.badRequests, [], 'listRecords: limit 1000');
  eq(w.st.asked.map((a) => a.collection), [C('entry'), C('entry'), C('entry')], 'listRecords: collection= the one asked for (B1-n1, B2-2)');
  eq(Object.entries(w.st.listRecords).sort(), [[ME, 1], [W2, 1], [W3, 1]].sort(), 'one listRecords per writer');

  // The cache: reused until a minute before exp.
  w.clock.now += 539_000;
  await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(w.st.tokens, 1, 'reused at 539 s of 600');
  w.clock.now += 2_000;
  await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(w.st.tokens, 2, 'minted again at 541 s (inside the 60 s margin)');
  w.client.evictCredentials(ME);
  await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(w.st.tokens, 3, 'evicted at sign-out: minted again');

  const before = { ...w.st.listRecords };
  const mixed = await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry'), C('challenge')] });
  eq(mixed.records.length, 6, 'two collections');
  eq([ME, W2, W3].map((d) => w.st.listRecords[d] - before[d]), [2, 2, 2], 'each listed by itself: two listRecords per writer');
  ok(!mixed.records.some((r) => r.collection === 'fyi.opensocial.access' || r.rkey === '../bad'), 'other collections and bad rkeys are dropped');
  const deaf = fakeWorld({ ignoreCollection: true });
  const dm = await deaf.client.readSpace(deaf.session, ME, GROUP_SPACE, { collections: [C('entry'), C('challenge')] });
  eq(dm.records.map((r) => r.uri).length, new Set(dm.records.map((r) => r.uri)).size, 'a host that ignores collection= gives no record twice');
  eq(dm.records.length, 6, 'and nothing else');
});

await group('a 401, once and for good', async () => {
  const once = fakeWorld({ unauthorized: 1 });
  const a = await once.client.readSpace(once.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(!a.refused && a.records.length === 3, 'one 401: re-minted and retried');
  eq(once.st.tokens, 2, 'a new delegation token for the re-mint');
  ok(once.st.exchanges[0].body.credentialKid !== once.st.exchanges[1].body.credentialKid, 'and a new key');

  const always = fakeWorld({ unauthorized: 99 });
  const b = await always.client.readSpace(always.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(b.refused, 'version', 'a 401 that survives the re-mint: the two ends disagree');
  eq(always.st.tokens, 2, 'exactly one re-mint, then it gives up');
  eq(always.st.listRepos, 2, 'listRepos tried twice');
});

await group('refusals end to end', async () => {
  const cases = [
    [{ exchange: () => ({ error: 'SpaceNotFound' }) }, 'not-member'],
    [{ exchange: () => ({ error: 'UserNotAuthorized' }) }, 'not-member'],
    [{ exchange: () => ({ error: 'SpaceDeleted' }) }, 'deleted'],
    [{ exchange: () => ({ error: 'AppNotAuthorized' }) }, 'app-refused'],
    [{ exchange: () => ({ error: 'InvalidDelegationToken' }) }, 'version'],
    [{ delegation: () => ({ status: 403, error: 'ScopeMissingError' }) }, 'scope'],
    [{ delegation: () => ({ status: 501, error: 'MethodNotImplemented' }) }, 'unsupported'],
    [{ exchange: () => ({ status: 501, error: 'MethodNotImplemented' }) }, 'unsupported'],
  ];
  for (const [opts, want] of cases) {
    const w = fakeWorld(opts);
    const out = await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')] });
    eq(out, { space: GROUP_SPACE, refused: want }, `refused: ${want}`);
    ok(!JSON.stringify(out).includes('private'), 'no host text in the answer');
  }
  const retry = fakeWorld({ exchange: (n) => (n === 0 ? { error: 'InvalidDelegationToken' } : null) });
  const out = await retry.client.readSpace(retry.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(!out.refused && out.records.length === 3, 'InvalidDelegationToken once: a fresh token, then it works');
  eq(retry.st.tokens, 2, 'two tokens');
  const twice = fakeWorld({ exchange: () => ({ error: 'InvalidDelegationToken' }) });
  await twice.client.readSpace(twice.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(twice.st.exchanges.length, 2, 'retried once only');

  let thrown = null;
  const down = fakeWorld({ exchange: () => ({ status: 503, error: 'InternalServerError' }) });
  try {
    await down.client.readSpace(down.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  } catch (e) {
    thrown = e;
  }
  ok(thrown instanceof S.OutboundError && thrown.code === 'unreachable', 'an authority that fails is an error, not a refusal');
});

await group('writers: missing, failing, narrowed, filtered', async () => {
  const w = fakeWorld({ records: { [W2]: { status: 400, error: 'RepoNotFound' }, [W3]: { status: 500, error: 'InternalServerError' } } });
  const out = await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(out.records.map((r) => r.did), [ME], 'RepoNotFound reads as no records');
  eq(out.failures, [{ did: W3, code: 'unreachable', collections: [C('entry')] }], 'a failing writer is a failure, by code, with the collections it misses');
  ok(out.partial === true && out.truncated === false, 'partial, not truncated');
  ok(!JSON.stringify(out).includes('private'), 'no writer text in the answer');

  const n = fakeWorld();
  const narrowed = await n.client.readSpace(n.session, ME, GROUP_SPACE, { collections: [C('entry')], dids: [W2, OUT] });
  eq(narrowed.records.map((r) => r.did), [W2], '`dids` is intersected with the writer set');
  ok(!n.st.listRecords[OUT], 'a DID outside the writer set is never read');

  const r = fakeWorld();
  const roster = new Set([ME, W3]);
  const filtered = await r.client.readSpace(r.session, ME, HOSTED_SPACE, { collections: [C('entry')], allowWriter: (d) => roster.has(d) });
  eq(filtered.writers, [ME, W3], 'writers off the roster are left out');
  ok(!r.st.listRecords[W2], 'and never read');

  const o = fakeWorld({ writers: [W2] });
  const owner = await o.client.readSpace(o.session, ME, GROUP_SPACE, {
    collections: ['com.atproto.memberspace.member'],
    dids: [AUTH],
    alsoRead: [AUTH],
  });
  ok(o.st.listRecords[AUTH] === 1 && owner.failures.length === 0, 'the owner\'s published members are read though the owner never wrote');
});

await group('where paging stops, and the caps', async () => {
  const many = Array.from({ length: 1000 }, (_, i) => `did:plc:${String(i).padStart(24, 'a').replace(/[0-9]/g, (d) => 'abcdefghij'[d])}`);
  // A full page (with one DID twice), then a short one.
  const page1 = [...many.slice(0, 999), many[0]].map((did) => ({ did }));
  const pages = fakeWorld({
    listRepos: (n) => (n === 1 ? { repos: page1, cursor: 'c1' } : { repos: [{ did: W2 }, { did: many[1] }], cursor: 'c2' }),
  });
  const out = await pages.client.readSpace(pages.session, ME, GROUP_SPACE, { collections: [C('entry')], dids: [W2] });
  eq(pages.st.listRepos, 2, 'a full page, then a short one: two pages');
  ok(out.writers.length === 1000 && out.truncated === false, `deduplicated across pages (${out.writers.length})`);
  ok(pages.st.listRecords[W2] === 1, 'the narrowed writer from the second page is read');

  const capped = fakeWorld({
    listRepos: (n) => (n === 1 ? { repos: many.map((did) => ({ did })), cursor: 'c1' } : { repos: [{ did: W2 }, { did: W3 }], cursor: 'c2' }),
  });
  const cap = await capped.client.readSpace(capped.session, ME, GROUP_SPACE, { collections: [C('entry')], dids: [many[5]] });
  ok(cap.writers.length === 1000 && cap.truncated === true && cap.partial === true, 'more than 1000 writers: capped, truncated');

  const empty = fakeWorld({ listRepos: () => ({ repos: [], cursor: 'still' }) });
  const e = await empty.client.readSpace(empty.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(empty.st.listRepos === 1 && e.writers.length === 0, 'an empty page ends it, cursor or not');

  const recPages = fakeWorld({
    writers: [W2],
    records: {
      [W2]: (n) => ({
        records: Array.from({ length: n === 1 ? 1000 : 5 }, (_, i) => ({ collection: C('entry'), rkey: `r${n}-${i}`, value: {} })),
        cursor: `p${n}`,
      }),
    },
  });
  const rp = await recPages.client.readSpace(recPages.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(recPages.st.listRecords[W2] === 2 && rp.records.length === 1005, 'listRecords pages by cursor until a short page');

  const budget = fakeWorld({ budget: 6, writers: [ME, W2, W3, OUT] });
  const b = await budget.client.readSpace(budget.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(b.truncated === true && b.partial === true, 'the call budget: truncated and partial');

  // The assembled answer stays under a function's 4.5 MB response limit.
  const big = (i) => ({ collection: C('entry'), rkey: `big${i}`, value: { note: 'x'.repeat(1_000_000) } });
  const heavy = fakeWorld({ writers: [W2, W3], records: { [W2]: [big(1), big(2)], [W3]: [big(3), big(4)] } });
  const hv = await heavy.client.readSpace(heavy.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(hv.records.length === 3 && hv.truncated === true && hv.partial === true, `records past 3.5 MB: cut, truncated (${hv.records.length})`);
  ok(Buffer.byteLength(JSON.stringify({ success: true, data: hv })) < 4_500_000, 'the whole answer is under 4.5 MB');
});

await group('the read\'s deadline (B1-1, B2-3)', async () => {
  // Ten writers whose PDS takes the connection and never answers, and one that answers.
  const stuck = didsOf('stuck', 10);
  const w = fakeWorld({
    writers: [...stuck, ME],
    pds: Object.fromEntries(stuck.map((d, i) => [d, `https://pds-stuck${i}.test`])),
    records: Object.fromEntries(stuck.map((d) => [d, (n, p, init) => hang(init)])),
  });
  let t = Date.now();
  const out = await within(4000, w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')], deadline: w.clock.now + 300 }));
  const ms = Date.now() - t;
  ok(out !== 'hung' && ms < 2000, `hanging writers: the read answers by its deadline (${ms} ms)`);
  if (out !== 'hung') {
    eq(out.records.map((r) => r.did), [ME], 'with the writer that answered');
    eq(out.failures.map((f) => [f.did, f.code]), stuck.map((d) => [d, 'timeout']), 'every unfinished writer named timeout, in DID order, in flight or never begun');
    ok(out.partial === true, 'partial');
  }

  // One writer answering full pages slowly, with a cursor every time.
  const slow = fakeWorld({
    writers: [W2, W3],
    records: {
      [W2]: async (n) => {
        await delay(120);
        return { records: Array.from({ length: 1000 }, (_, i) => ({ collection: C('entry'), rkey: `p${n}-${i}`, value: {} })), cursor: `c${n}` };
      },
    },
  });
  t = Date.now();
  const so = await within(4000, slow.client.readSpace(slow.session, ME, GROUP_SPACE, { collections: [C('entry')], deadline: slow.clock.now + 500 }));
  ok(so !== 'hung' && Date.now() - t < 2000, `a slow writer: stopped at the deadline (${Date.now() - t} ms)`);
  if (so !== 'hung') {
    eq(so.failures, [{ did: W2, code: 'timeout', collections: [C('entry')] }], 'named timeout');
    ok(so.records.filter((r) => r.did === W2).length >= 1000 && so.records.some((r) => r.did === W3), 'what was read before it comes back');
  }

  // The user's own PDS, and a DNS lookup, that never answer.
  const tok = fakeWorld({ delegationHang: true });
  t = Date.now();
  let err = await within(4000, tok.client.readSpace(tok.session, ME, GROUP_SPACE, { collections: [C('entry')], deadline: tok.clock.now + 300 }).catch((e) => e));
  ok(err instanceof S.OutboundError && err.code === 'timeout' && Date.now() - t < 2000, `a delegation token that never comes: a timeout by the deadline (${err?.code || err})`);
  const dnsHang = fakeWorld({ lookup: (h) => (h === 'pds-w2.test' ? new Promise(() => {}) : Promise.resolve(['93.184.216.34'])) });
  t = Date.now();
  const dn = await within(4000, dnsHang.client.readSpace(dnsHang.session, ME, GROUP_SPACE, { collections: [C('entry')], deadline: dnsHang.clock.now + 300 }));
  ok(dn !== 'hung' && Date.now() - t < 2000, `a lookup that never answers: bounded (${Date.now() - t} ms)`);
  if (dn !== 'hung') eq(dn.failures.map((f) => [f.did, f.code]), [[W2, 'timeout']], 'and that writer named timeout');

  // rawXrpc, to the user's own PDS: a timeout of its own.
  const never = { async fetchHandler() { return new Promise(() => {}); } };
  t = Date.now();
  err = await within(3000, S.rawXrpc(never, 'com.atproto.space.getDelegationToken', { params: { space: GROUP_SPACE }, timeoutMs: 100 }).catch((e) => e));
  ok(err instanceof S.OutboundError && err.code === 'timeout' && err.status === 504 && err.error === 'UpstreamTimeout', `rawXrpc gives up at its timeout, as a 504 (${err?.code || err}, ${Date.now() - t} ms)`);
  ok(S.RAW_XRPC_TIMEOUT_MS > 0 && S.RAW_XRPC_TIMEOUT_MS < 30_000, 'rawXrpc\'s default timeout is under a function\'s 30 s');
  ok(S.READ_DEADLINE_MS > 0 && S.READ_DEADLINE_MS <= 20_000, 'a read\'s deadline leaves room under 30 s');
});

await group('collection= per collection, and pages too large (B1-n1, B2-2, B2-n1)', async () => {
  // A writer with 3000 entries and one challenge, listed as the alpha does
  // (uri descending, so the challenge sorts after every entry).
  const entries = (n, extra = {}) => Array.from({ length: n }, (_, i) => ({ collection: C('entry'), rkey: `3k${String(i).padStart(6, '0')}`, value: { $type: C('entry'), value: 1, ...extra } }));
  const w = fakeWorld({ writers: [W2], records: { [W2]: alphaRepo([...entries(3000), { collection: C('challenge'), rkey: 'c1', value: { $type: C('challenge') } }]) } });
  const out = await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('challenge')] });
  eq(out.records.map((r) => r.rkey), ['c1'], 'the challenge, under 3000 entries');
  eq(w.st.listRecords[W2], 1, 'in one listRecords, not a page of entries at a time');
  ok(out.partial === false, 'complete');

  // The owner holds 10,500 records and the published members.
  const members = [ME, W2].map((d, i) => ({ collection: 'com.atproto.memberspace.member', rkey: `m${i}`, value: { did: d } }));
  const o = fakeWorld({ writers: [W2], records: { [AUTH]: alphaRepo([...entries(10_500), ...members]) } });
  const mo = await o.client.readSpace(o.session, ME, GROUP_SPACE, { collections: ['com.atproto.memberspace.member'], dids: [AUTH], alsoRead: [AUTH] });
  ok(mo.records.length === 2 && mo.partial === false, `the members past 10,500 entries: both, complete (${mo.records.length})`);

  // A page of long journal entries over the 5 MB request cap.
  const long = 'é'.repeat(3000); // 6 KB a record
  const asked = [];
  const big = fakeWorld({ writers: [W2], records: { [W2]: alphaRepo([...entries(1000, { note: long }), { collection: C('challenge'), rkey: 'c1', value: {} }], (p) => asked.push(p.limit)) } });
  const nb = await big.client.readSpace(big.session, ME, GROUP_SPACE, { collections: [C('challenge')] });
  ok(nb.records.length === 1 && nb.failures.length === 0, 'a narrow read beside long entries: complete');
  const eb = await big.client.readSpace(big.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  ok(eb.records.length > 0, `long entries still come back (${eb.records.length})`);
  ok(!eb.failures.some((f) => f.code === 'unreachable'), `a page too large is never "unreachable" (${JSON.stringify(eb.failures.map((f) => f.code))})`);
  eq(asked.slice(1, 3), [1000, 500], 'asked again at half the size');
  eq(eb.failures.map((f) => f.code), ['truncated'], 'past the byte cap: named truncated');

  // A board's read (participant, entries, tracker) over 20 members, six of
  // them with 2000 entries each: their entry pages fill their share, and
  // their tracker record (which sorts after entry) still comes back, or the
  // board would drop its most active members (verify:spaces-read).
  const crowd = didsOf('board', 20);
  const repoOf = (d, n) => {
    const tracker = `${GROUP_SPACE}/${d}/${C('number')}/3ktracker0001`;
    return alphaRepo([
      { collection: C('challengeParticipant'), rkey: '3kpart0000001', value: { $type: C('challengeParticipant'), tracker } },
      { collection: C('number'), rkey: '3ktracker0001', value: { $type: C('number'), name: 'Run' } },
      ...Array.from({ length: n }, (_, k) => ({ collection: C('entry'), rkey: `3k${String(k).padStart(11, '0')}`, value: { $type: C('entry'), tracker, trackerKind: 'number', date: '2026-01-01', value: 1, createdAt: '2026-01-01T00:00:00.000Z' } })),
    ]);
  };
  const bw = fakeWorld({
    writers: crowd,
    pds: Object.fromEntries(crowd.map((d, i) => [d, `https://pds-board${i}.test`])),
    records: Object.fromEntries(crowd.map((d, i) => [d, repoOf(d, i < 6 ? 2000 : 5)])),
  });
  const bo = await bw.client.readSpace(bw.session, ME, GROUP_SPACE, { collections: [C('challengeParticipant'), C('entry'), C('number')] });
  const has = (d, c) => bo.records.some((r) => r.did === d && r.collection === C(c));
  eq(crowd.filter((d) => !(has(d, 'challengeParticipant') && has(d, 'number'))), [], 'every member\'s participant and tracker records, the heavy ones\' too');
  eq(bo.failures.map((f) => [f.did, f.code, f.collections]), crowd.slice(0, 6).map((d) => [d, 'truncated', [C('entry')]]), 'the heavy ones named truncated, for their entries only');
  ok(Buffer.byteLength(JSON.stringify(bo.records)) <= S.MAX_RECORD_BYTES + 10_000, 'within the byte cap');
});

await group('fair shares, named (B1-2)', async () => {
  // A heavy writer that answers at once, and two light ones that answer late.
  const note = 'x'.repeat(1200);
  const heavyRecs = Array.from({ length: 4000 }, (_, i) => ({ collection: C('entry'), rkey: `h${String(i).padStart(5, '0')}`, value: { note } }));
  const light = (d) => async () => {
    await delay(150);
    return { records: [1, 2, 3].map((i) => ({ collection: C('entry'), rkey: `l${i}`, value: { $type: C('entry') } })) };
  };
  const world = () => fakeWorld({ writers: [W2, ME, W3], records: { [W2]: alphaRepo(heavyRecs), [ME]: light(ME), [W3]: light(W3) } });
  const a = world();
  const out = await a.client.readSpace(a.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  const count = (d) => out.records.filter((r) => r.did === d).length;
  eq([count(ME), count(W3)], [3, 3], 'the light writers come back whole though the heavy one answered first');
  ok(count(W2) > 1000, `the heavy writer gets what the others left (${count(W2)})`);
  eq(out.failures, [{ did: W2, code: 'truncated', collections: [C('entry')] }], 'and is named truncated');
  ok(Buffer.byteLength(JSON.stringify(out.records)) <= S.MAX_RECORD_BYTES + 10_000, 'within the byte cap');
  const b = world();
  const again = await b.client.readSpace(b.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(again.records.map((r) => r.uri), out.records.map((r) => r.uri), 'the same space reads the same way twice');

  // More writers than the call budget can reach.
  const many = didsOf('budget', 20);
  const shuffled = [...many].reverse();
  const bw = fakeWorld({ budget: 30, writers: shuffled, pds: Object.fromEntries(many.map((d, i) => [d, `https://pds-b${i}.test`])), records: Object.fromEntries(many.map((d) => [d, [{ collection: C('entry'), rkey: 'e1', value: {} }]])) });
  const bo = await bw.client.readSpace(bw.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  const got = new Set(bo.records.map((r) => r.did));
  const named = new Map(bo.failures.map((f) => [f.did, f.code]));
  ok(many.every((d) => got.has(d) || named.has(d)), `every writer is read or named (${got.size} read, ${named.size} named)`);
  ok(got.size > 0 && [...named.values()].every((c) => c === 'budget'), 'the ones the budget can\'t reach: budget');
  eq([...named.keys()], many.slice(many.length - named.size), 'and they are the last in DID order');
  ok(bo.truncated === true && bo.partial === true, 'truncated and partial');
  eq(bo.failures[0]?.collections, [C('entry')], 'with the collections they miss');

  // The old caps test: two writers of two 1 MB records each.
  const bigRec = (i) => ({ collection: C('entry'), rkey: `big${i}`, value: { note: 'x'.repeat(1_000_000) } });
  const heavy = fakeWorld({ writers: [W2, W3], records: { [W2]: [bigRec(1), bigRec(2)], [W3]: [bigRec(3), bigRec(4)] } });
  const hv = await heavy.client.readSpace(heavy.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(hv.records.map((r) => r.rkey), ['big1', 'big2', 'big3'], 'equal shares first, then what is left in DID order');
  eq(hv.failures.map((f) => [f.did, f.code]), [[W3, 'truncated']], 'the writer cut short is named');
});

await group('a writer\'s 401 is that writer\'s (B2-4)', async () => {
  const w = fakeWorld({ records: { [W3]: { status: 401, error: 'BadSpaceSignature' } } });
  for (let i = 0; i < 3; i++) {
    const out = await w.client.readSpace(w.session, ME, GROUP_SPACE, { collections: [C('entry')] });
    if (i === 0) eq(out.failures.map((f) => [f.did, f.code]), [[W3, 'refused']], 'named refused');
  }
  eq([w.st.tokens, w.st.exchanges.length], [1, 1], 'three reads, one credential: a writer\'s 401 neither re-mints nor evicts');
  const f = fakeWorld({ records: { [W2]: { status: 403, error: 'Forbidden' } } });
  await f.client.readSpace(f.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  await f.client.readSpace(f.session, ME, GROUP_SPACE, { collections: [C('entry')] });
  eq(f.st.tokens, 1, 'nor does a writer\'s 403');
});

await group('one record: getRecord with Want-Mac (B11)', async () => {
  const V = S.validateReadRequest;
  const rec = { did: W2, collection: C('entry'), rkey: 'e-cccc' };
  const v = V({ space: GROUP_SPACE, record: rec });
  ok(v.ok && v.record?.did === W2 && v.record?.rkey === 'e-cccc' && JSON.stringify(v.collections) === JSON.stringify([C('entry')]), `a record read, its collection the one read (got ${JSON.stringify(v)})`);
  ok(V({ space: GROUP_SPACE, record: rec, collections: [C('entry')] }).ok, '... or named as its one collection');
  ok(!V({ space: GROUP_SPACE, record: rec, collections: [C('entry'), C('challenge')] }).ok, 'collections naming more than the record\'s');
  ok(!V({ space: `at://${ME}/space/${T.personal}/self`, record: { did: ME, collection: C('challenge'), rkey: 'c1' } }).ok, 'a collection the type doesn\'t declare');
  ok(!V({ space: GROUP_SPACE, record: { ...rec, rkey: '../x' } }).ok, 'a bad record key');
  ok(!V({ space: GROUP_SPACE, record: { ...rec, did: 'alice.test' } }).ok, 'a did that isn\'t one');
  ok(!V({ space: GROUP_SPACE, record: `${GROUP_SPACE}/${W2}/${C('entry')}/e-cccc` }).ok, 'a record that isn\'t { did, collection, rkey }');
  ok(!V({ space: GROUP_SPACE, record: rec, dids: [W3] }).ok, 'a did outside dids');
  ok(V({ space: GROUP_SPACE, record: rec, dids: [W2, W3] }).ok, 'a did inside dids');
  eq(V({ space: GROUP_SPACE, collections: [C('entry')] }).record, null, 'a list read has no record');
  ok(V({ space: GROUP_SPACE, record: { did: AUTH, collection: 'com.atproto.memberspace.member', rkey: W2 } }).ok, 'a published member, in a group');
  let threw = false;
  try {
    S.wantMacHeader?.('atproto-space-record', 'did:web:not-a-key" , x="y');
  } catch {
    threw = true;
  }
  ok(threw, 'the header takes only a did:key');

  const w = fakeWorld();
  const one = (world, record, more = {}) => world.client.readSpace(world.session, ME, more.space || GROUP_SPACE, { collections: [record.collection], record, ...more });
  const out = await one(w, rec, { alsoRead: [AUTH] });
  eq(out.records?.map((r) => r.uri), [`${GROUP_SPACE}/${W2}/${C('entry')}/e-cccc`], 'that one record, its URI built as a list read builds it');
  eq(out.records?.[0] && { did: out.records[0].did, collection: out.records[0].collection, rkey: out.records[0].rkey, cid: out.records[0].cid, value: out.records[0].value }, { did: W2, collection: C('entry'), rkey: 'e-cccc', cid: 'bafy1', value: { $type: C('entry'), value: 1 } }, 'in the usual shape');
  ok(out.partial === false && out.truncated === false && out.failures?.length === 0 && out.writersTruncated === false, 'complete');
  eq(out.writers, [ME, W2, W3], 'the writer set, as ever');
  eq(Object.keys(w.st.listRecords).length, 0, 'no listRecords at all');
  eq(w.st.getRecord.map((g) => [g.repo, g.collection, g.rkey, g.space]), [[W2, C('entry'), 'e-cccc', GROUP_SPACE]], 'one getRecord, on that writer\'s PDS');
  ok(w.st.credentialed.filter((c) => c.nsid.endsWith('getRecord')).every((c) => c.why === null && c.audience === W2), 'credentialed and signed, addressed to the writer');
  ok(w.st.exchanges.length === 1 && w.st.listRepos === 1, 'after the credential and the writer set');
  const first = w.st.getRecord[0]?.wantMac || '';
  ok(/^type="atproto-space-record", ver=1, key_share="did:key:zDn[1-9A-HJ-NP-Za-km-z]+"$/.test(first), `Atproto-Space-Want-Mac: a record MAC, version 1, a P-256 key share (got ${first})`);
  await one(w, rec);
  ok(!!w.st.getRecord[1] && w.st.getRecord[1].wantMac !== first, 'a fresh key_share each request');

  const gone = await one(w, { ...rec, rkey: 'nope' });
  ok(gone.records?.length === 0 && gone.failures?.length === 0 && gone.partial === false, 'RecordNotFound: no record, and nothing missing');
  const asked = w.st.getRecord.length;
  const outsider = await one(w, { did: OUT, collection: C('entry'), rkey: 'e-eeee' });
  ok(outsider.records?.length === 0 && outsider.failures?.length === 0 && w.st.getRecord.length === asked, 'not in the writer set: nothing there, and never asked');

  const f = fakeWorld({ getRecord: { [W2]: { status: 502, error: 'UpstreamFailure' }, [W3]: { status: 401, error: 'AuthRequired' } } });
  const r5 = await one(f, rec);
  eq([r5.records?.length, r5.failures, r5.partial, r5.truncated], [0, [{ did: W2, code: 'unreachable', collections: [C('entry')] }], true, false], 'a host that fails: that writer named, partial');
  const r4 = await one(f, { did: W3, collection: C('entry'), rkey: 'e-dddd' });
  eq(r4.failures?.map((x) => x.code), ['refused'], 'a 401 from the writer: refused');
  ok(!JSON.stringify([r5, r4]).includes('private'), 'no host text in the answer');
  const bad = fakeWorld({ getRecord: { [W2]: () => ({ uri: 'x', cid: 'y' }) } });
  eq((await one(bad, rec)).failures?.map((x) => x.code), ['bad-response'], 'an answer with no value: bad-response');
  const deaf = fakeWorld({ getRecord: { [W2]: () => [{ error: 'BadSpaceMac', message: 'private' }, 400] } });
  eq((await one(deaf, rec)).failures?.map((x) => x.code), ['error'], 'a refusal of the MAC header: that writer\'s error');

  const r = fakeWorld();
  const roster = new Set([ME, W3]);
  const off = await one(r, rec, { space: HOSTED_SPACE, allowWriter: (d) => roster.has(d) });
  ok(off.records?.length === 0 && off.failures?.length === 0 && r.st.getRecord.length === 0, 'a hosted group\'s writer off the roster: nothing, never asked');
  const on = await one(r, { did: W3, collection: C('entry'), rkey: 'e-dddd' }, { space: HOSTED_SPACE, allowWriter: (d) => roster.has(d) });
  eq(on.records?.map((x) => x.did), [W3], 'one on it: read');

  const many = [ME, W3, ...Array.from({ length: 1000 }, (_, i) => `did:web:w${i}.test`)];
  const t = fakeWorld({ writers: many });
  const cut = await one(t, rec);
  eq([cut.records?.length, cut.failures, cut.truncated, cut.partial, cut.writersTruncated], [0, [{ did: W2, code: 'truncated', collections: [C('entry')] }], true, true, true], 'a writer list cut short before them: named truncated, not "not there"');
  eq(t.st.getRecord.length, 0, '... and not asked');

  const member = 'com.atproto.memberspace.member';
  const o = fakeWorld({ writers: [W2], records: { [AUTH]: [{ collection: member, rkey: W2, cid: 'bafym', value: { read: true, write: true } }] } });
  const pub = await one(o, { did: AUTH, collection: member, rkey: W2 }, { alsoRead: [AUTH] });
  eq(pub.records?.map((x) => x.uri), [`${GROUP_SPACE}/${AUTH}/${member}/${W2}`], 'the owner\'s published member record, though the owner never wrote');

  // The handler passes the record through, after its checks.
  const file = (rel) => join(BACKEND, rel);
  const saved = Object.fromEntries(['lib/oauth-client.js', 'lib/oauth-storage.js', 'lib/spaces.js', 'api/spaces/read.js'].map((rel) => [rel, require.cache[file(rel)]]));
  const put = (rel, exports) => {
    const m = new Module(file(rel));
    m.filename = file(rel);
    m.loaded = true;
    m.exports = exports;
    require.cache[file(rel)] = m;
  };
  const seen = [];
  put('lib/oauth-storage.js', { frontendSessionStore: { async validateWithDetails() { return { userDid: ME }; } } });
  put('lib/oauth-client.js', { async restoreSession() { return { did: ME }; } });
  put('lib/spaces.js', { ...S, readSpace: async (s0, u, space, opts) => (seen.push(opts), { space, records: [], writers: [], partial: false, truncated: false, failures: [], writersTruncated: false }) });
  delete require.cache[file('api/spaces/read.js')];
  const freshRead = quiet(() => require('../api/spaces/read.js'));
  const post = async (body) => {
    const res = { statusCode: 200, body: null, status(c) { this.statusCode = c; return this; }, json(b) { this.body = b; return this; }, setHeader() {}, end() { return this; } };
    await quietAsync(() => freshRead({ method: 'POST', headers: { authorization: 'Bearer t' }, body }, res));
    return { status: res.statusCode, body: res.body };
  };
  let hr = await post({ space: GROUP_SPACE, record: rec });
  eq([hr.status, seen[0]?.record, seen[0]?.collections], [200, rec, [C('entry')]], '/spaces/read: a record read reaches readSpace as one');
  hr = await post({ space: GROUP_SPACE, record: { ...rec, rkey: '' } });
  eq([hr.status, hr.body?.code, seen.length], [400, 'bad-request', 1], '/spaces/read: a bad record is a 400, and nothing is read');
  for (const [rel, m] of Object.entries(saved)) {
    if (m) require.cache[file(rel)] = m;
    else delete require.cache[file(rel)];
  }
});

await group('session restore, retried (critic-1, B13)', async () => {
  ok(!('restoreWithRetry' in S), 'lib/spaces.js has no restore helper of its own: lib/restore.js is the one (B13)');
  const R = typeof RS.restoreWithRetry === 'function' ? (...a) => quietAsync(() => RS.restoreWithRetry(...a)) : async () => ({ none: true });
  const sleeps = [];
  const sleep = async (ms) => sleeps.push(ms);
  const seq = (...xs) => async () => {
    const x = xs.shift();
    if (x instanceof Error) throw x;
    return x;
  };
  eq(await R(seq(null, { s: 1 }), { sleep }), { session: { s: 1 } }, 'null once, then the session');
  eq(sleeps, [800], 'after one pause of 800 ms');
  sleeps.length = 0;
  eq(await R(seq(null, null, null), { sleep }), { missing: true }, 'missing after three tries');
  eq(sleeps, [800, 1600], 'paused 800 ms, then 1600 ms');
  eq(await R(seq(new Error('db'), new Error('db'), null), { sleep }), { transient: true }, 'a try that threw: transient, not missing');
  sleeps.length = 0;
  eq(await R(seq(null, null), { sleep, deadline: 1_000, now: () => 0 }), { transient: true }, 'no time for the next try: transient');
  eq(sleeps, [], 'without waiting');
  const asked = [];
  await R(async (o) => (asked.push(o), { s: 1 }), { fresh: true, sleep });
  eq(asked, [{ fresh: true }], 'fresh passes through');
  // restorerFor: lib/oauth-client.js asked in strict mode, so a failed read throws (B13).
  const calls = [];
  const fakeClient = { async restoreSession(did, opts) { calls.push([did, opts]); return { s: 2 }; } };
  const restore = RS.restorerFor ? RS.restorerFor(fakeClient, W3) : null;
  if (restore) {
    await restore();
    await restore({ fresh: true });
  }
  eq(calls, [[W3, { strict: true }], [W3, { fresh: true, strict: true }]], 'restorerFor: strict, fresh passed through');
  eq(RS.transientBody ? RS.transientBody({ authenticated: false }) : null, { success: false, authenticated: false, error: 'Your session could not be checked just now. Try again.', code: 'VALIDATION_TRANSIENT_ERROR' }, 'the 503 body');
});

// ─── the group host ─────────────────────────────────────────────────────────

await group('group host requests', async () => {
  const V = G.validateGroupHostRequest;
  ok(V({ method: 'getActorGroups' }).ok, 'getActorGroups');
  ok(V({ method: 'getActorGroups', params: { cursor: 'abc' } }).ok, 'getActorGroups with a cursor');
  ok(!V({ method: 'getActorGroups', params: { actor: W2 } }).ok, 'getActorGroups for someone else');
  ok(V({ method: 'getGroup', params: { group: AUTH } }).ok, 'getGroup');
  ok(!V({ method: 'getGroup', params: {} }).ok, 'getGroup without a group');
  ok(!V({ method: 'getGroup', params: { group: 'rainshadow-riders.opensocial.fyi' } }).ok, 'getGroup with a handle');
  ok(V({ method: 'createSpace', params: { group: AUTH } }).ok, 'createSpace');
  for (const extra of ['type', 'skey', 'name', 'readableBy', 'writableBy', 'credentialScopes']) {
    ok(!V({ method: 'createSpace', params: { group: AUTH, [extra]: 'x' } }).ok, `createSpace refuses ${extra}`);
  }
  for (const method of ['leaveGroup', 'getGroupAuth', 'updateSpace', 'deleteSpace', 'listSpaceRecords', '__proto__', 'constructor', 'toString']) {
    ok(!V({ method, params: {} }).ok, `refused: ${method}`);
  }
  ok(!V('getGroup').ok, 'a text body');
  eq(G.hostedSpaceUri(AUTH), `at://${AUTH}/space/to.atpota.tracker.hostedGroup/self`, 'the app\'s space in a group');
  eq(G.didWebFor('https://opensocial.fyi'), 'did:web:opensocial.fyi', 'the host\'s did:web');
  eq(G.didWebFor('http://localhost:4000'), 'did:web:localhost%3A4000', 'with a port');
  eq(G.decodeCursor(G.encodeCursor({ 'https://a.example': 'x' }), ['https://a.example']), { 'https://a.example': 'x' }, 'the cursor round trip');
  eq(G.decodeCursor(G.encodeCursor({ 'https://evil.example': 'x' }), ['https://a.example']), null, 'a cursor naming another host');
});

function fakeHosts(opts = {}) {
  const st = { serviceAuth: [], calls: [], sleeps: [] };
  const clock = { now: 1_800_000_000_000 };
  const session = {
    did: ME,
    async fetchHandler(path) {
      const url = new URL(path, 'https://pds-me.test');
      if (url.pathname === '/xrpc/com.atproto.server.getServiceAuth') {
        st.serviceAuth.push({ aud: url.searchParams.get('aud'), lxm: url.searchParams.get('lxm') });
        return json({ token: `sa-${st.serviceAuth.length}` });
      }
      return json({ error: 'MethodNotImplemented' }, 501);
    },
  };
  async function fetch(href, init = {}) {
    const url = new URL(href);
    const host = url.origin;
    if (url.pathname === '/.well-known/did.json') {
      if (opts.didFail?.[host]) throw new TypeError('fetch failed');
      if (opts.didHang?.[host]) return hang(init);
      return json({ id: opts.didOf?.[host] || G.didWebFor(host) });
    }
    const method = url.pathname.replace('/xrpc/fyi.opensocial.', '');
    const call = { host, method, auth: (init.headers || {}).authorization, params: Object.fromEntries(url.searchParams), body: init.body ? JSON.parse(init.body) : null };
    st.calls.push(call);
    const handler = opts[host]?.[method];
    if (!handler) return json({ error: 'GroupNotFound', message: 'unknown group' }, 400);
    const r = handler(call, st.calls.filter((c) => c.host === host && c.method === method).length);
    return json(r.body || r, r.status || 200);
  }
  const client = G.createGroupHostClient({ fetch, lookup: null, now: () => clock.now, sleep: async (ms) => st.sleeps.push(ms), hosts: opts.hosts || ['https://h1.example', 'https://h2.example'], allowInsecure: false, appName: '[App name]' });
  return { st, clock, session, client };
}

const groupView = (did, extra = {}) => ({
  group: {
    did,
    handle: 'rainshadow-riders.h1.example',
    displayName: 'Rainshadow Riders',
    url: 'https://rainshadow-riders.h1.example',
    meta: 'at://x/space/fyi.opensocial.meta/self',
    rules: [{ text: 'be kind' }],
    viewer: { member: true, roles: ['member'], actions: ['space.create'], accepted: true },
    ...extra.group,
  },
  members: [
    { actor: { did: ME, handle: 'me.test', displayName: 'Me', pronouns: 'they', avatar: 'https://h1.example/img/actor/me/bafy' }, roles: ['member'] },
    { actor: { did: W3, handle: 'w3.test', avatar: 'javascript:alert(1)' }, roles: ['admin', 'member'] },
  ],
  roles: [{ key: 'admin', name: 'Admin' }],
  bindings: [{ role: 'admin' }],
  spaces: [
    { uri: `at://${did}/space/fyi.opensocial.chat/chat`, type: 'fyi.opensocial.chat', name: 'Chat', readableBy: ['member'] },
    ...(extra.spaces || []),
  ],
  joinRequests: [{ did: OUT }],
});

await group('group host calls', async () => {
  // getActorGroups: actor is always me, three pages at most, then a cursor.
  const pagesOf = (n) => ({ groups: Array.from({ length: 100 }, (_, i) => ({ did: `did:plc:${'abcdefghijklmnopqrstuvwx'.slice(0, 22)}${'abcdefghij'[n]}${'abcdefghij'[i % 10]}`, handle: `g${n}-${i}.h1.example`, sampleMembers: [{ did: W2 }], memberCount: 3, url: 'http://insecure.example' })), cursor: `c${n}` });
  const a = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getActorGroups: (c, n) => pagesOf(n) } });
  const listed = await a.client.getActorGroups(a.session, ME, {});
  eq(a.st.calls.length, 3, 'three pages at most');
  ok(a.st.calls.every((c) => c.params.actor === ME && c.params.limit === '100'), 'actor=<me>, limit=100');
  ok(listed.truncated === true && typeof listed.cursor === 'string', 'truncated, with a cursor to go on');
  ok(listed.groups[0].host === 'h1.example' && !('sampleMembers' in listed.groups[0]) && !('url' in listed.groups[0]), 'cut down: no sample members, no http url');
  eq(a.st.serviceAuth.length, 3, 'a fresh service-auth token for every call');
  ok(a.st.serviceAuth.every((s) => s.aud === 'did:web:h1.example#opensocial' && s.lxm === 'fyi.opensocial.getActorGroups'), 'aud = <host did>#opensocial, lxm = the method');
  ok(a.st.calls.every((c, i) => c.auth === `Bearer sa-${i + 1}`), 'sent as Bearer');
  await a.client.getActorGroups(a.session, ME, { cursor: listed.cursor });
  eq(a.st.calls[3].params.cursor, 'c3', 'the cursor goes on from the last page');

  // getGroup: host by host, GroupNotFound means "not here".
  const b = fakeHosts({ 'https://h2.example': { getGroup: () => groupView(AUTH) } });
  const g = await b.client.getGroup(b.session, ME, { group: AUTH });
  ok(g.host === 'h2.example' && g.group.did === AUTH, 'found on the second host');
  eq(b.st.calls.map((c) => c.host), ['https://h1.example', 'https://h2.example'], 'asked in turn, no DID resolution');
  ok(!('rules' in g.group) && !('meta' in g.group) && !('joinRequests' in g) && !('bindings' in g), 'cut down to what the app shows');
  ok(g.spaces.length === 0, 'other apps\' spaces are left out');
  const twin = fakeHosts({
    hosts: ['https://h1.example'],
    'https://h1.example': {
      getGroup: () =>
        groupView(AUTH, {
          spaces: [
            { uri: `at://${AUTH}/space/to.atpota.tracker.hostedGroup/other`, type: 'to.atpota.tracker.hostedGroup', readableBy: ['public'] },
            { uri: G.hostedSpaceUri(AUTH), type: 'to.atpota.tracker.hostedGroup', readableBy: ['member'], writableBy: ['member'], credentialScopes: [{ role: 'admin', scopes: ['*'] }] },
          ],
        }),
    },
  });
  const tw = await twin.client.getGroup(twin.session, ME, { group: AUTH });
  eq(tw.spaces, [{ uri: G.hostedSpaceUri(AUTH), type: 'to.atpota.tracker.hostedGroup', readableBy: ['member'], writableBy: ['member'], credentialScopes: [{ role: 'admin', scopes: ['*'] }] }], 'only the exact URI, with its access as the host reports it');
  ok(!('pronouns' in g.members[0].actor), 'members\' actors cut down');
  ok(g.members[0].actor.avatar === 'https://h1.example/img/actor/me/bafy' && !('avatar' in g.members[1].actor), 'a member\'s picture only as an https address');
  await b.client.getGroup(b.session, ME, { group: AUTH });
  eq(b.st.calls.length, 2, 'kept a minute');
  b.clock.now += 61_000;
  await b.client.getGroup(b.session, ME, { group: AUTH });
  eq(b.st.calls.length, 4, 'asked again after a minute');

  const c = fakeHosts({});
  eq(await c.client.getGroup(c.session, ME, { group: AUTH }), { refused: 'unknown-host' }, 'on no configured host: unknown-host');
  const d = fakeHosts({ 'https://h1.example': { getGroup: () => ({ status: 500, body: { error: 'InternalServerError', message: 'host secret' } }) } });
  let err = null;
  try {
    await d.client.getGroup(d.session, ME, { group: AUTH });
  } catch (e) {
    err = e;
  }
  ok(err instanceof G.GroupHostError && err.code === 'host-unreachable' && !String(err.message).includes('secret'), 'a failing host is an error, not unknown-host, and no host text');

  const bad = fakeHosts({ hosts: ['https://h1.example'], didOf: { 'https://h1.example': 'did:web:evil.example' }, 'https://h1.example': { getGroup: () => groupView(AUTH) } });
  err = null;
  try {
    await bad.client.getGroup(bad.session, ME, { group: AUTH });
  } catch (e) {
    err = e;
  }
  ok(err?.code === 'host-misconfigured' && bad.st.serviceAuth.length === 0, 'a host whose DID is not its own name gets no token');
});

await group('adding the app to a group', async () => {
  const uri = G.hostedSpaceUri(AUTH);
  const added = { spaces: [{ uri, type: 'to.atpota.tracker.hostedGroup', name: '[App name]', readableBy: ['member'] }] };

  const fresh = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: (c, n) => groupView(AUTH, n > 1 ? added : {}), createSpace: () => ({ uri }) } });
  eq(await fresh.client.createSpace(fresh.session, ME, { group: AUTH }), { uri }, 'added');
  const create = fresh.st.calls.find((c) => c.method === 'createSpace');
  eq(create.body, { group: AUTH, type: 'to.atpota.tracker.hostedGroup', skey: 'self', name: '[App name]', readableBy: ['member'] }, 'the fixed input: no writableBy, no credentialScopes');
  ok(fresh.st.serviceAuth.some((s) => s.lxm === 'fyi.opensocial.createSpace'), 'its own service-auth token');

  const already = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => groupView(AUTH, added), createSpace: () => ({ uri }) } });
  eq(await already.client.createSpace(already.session, ME, { group: AUTH }), { uri }, 'already there: success');
  ok(!already.st.calls.some((c) => c.method === 'createSpace'), 'without asking to create it again');

  const late = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: (c, n) => groupView(AUTH, n >= 3 ? added : {}), createSpace: () => ({ status: 400, body: { error: 'SpaceAlreadyExists', message: 'exists' } }) } });
  eq(await late.client.createSpace(late.session, ME, { group: AUTH }), { uri }, 'SpaceAlreadyExists, listed on the second look');
  eq(late.st.sleeps, [3000], 'after waiting a few seconds');

  const stuck = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => groupView(AUTH), createSpace: () => ({ status: 400, body: { error: 'SpaceAlreadyExists' } }) } });
  eq(await stuck.client.createSpace(stuck.session, ME, { group: AUTH }), { refused: 'stuck' }, 'SpaceAlreadyExists, never listed: stuck');
  eq(stuck.st.calls.filter((c) => c.method === 'getGroup').length, 3, 'read before, then twice after');

  const forbidden = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => groupView(AUTH), createSpace: () => ({ status: 400, body: { error: 'Forbidden', message: 'missing space.create' } }) } });
  eq(await forbidden.client.createSpace(forbidden.session, ME, { group: AUTH }), { refused: 'forbidden' }, 'without space.create: forbidden');

  const off = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => ({ group: { did: AUTH, handle: 'x.h1.example', deactivated: true } }) } });
  eq(await off.client.createSpace(off.session, ME, { group: AUTH }), { refused: 'deactivated' }, 'a switched-off group');

  const roster = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => groupView(AUTH, added) } });
  const r = await roster.client.rosterFor(roster.session, ME, AUTH);
  ok(r.roster instanceof Set && r.roster.has(ME) && r.roster.has(W3) && !r.roster.has(W2), 'the roster');
  const left = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => ({ group: { did: AUTH, handle: 'x.h1.example', viewer: { member: false, roles: [], actions: [] } } }) } });
  eq(await left.client.rosterFor(left.session, ME, AUTH), { refused: 'not-member' }, 'not a member any more');
  eq(await off.client.rosterFor(off.session, ME, AUTH), { refused: 'deactivated' }, 'switched off');
  const hidden = fakeHosts({ hosts: ['https://h1.example'], 'https://h1.example': { getGroup: () => ({ group: { did: AUTH, handle: 'x.h1.example', viewer: { member: true, roles: [], actions: [] } } }) } });
  let err = null;
  try {
    await hidden.client.rosterFor(hidden.session, ME, AUTH);
  } catch (e) {
    err = e;
  }
  ok(err?.code === 'roster-unavailable', 'a roster the host didn\'t give is an error, never "everyone"');
});

await group('a host whose did.json fails (B1-3)', async () => {
  const two = {
    hosts: ['https://h1.example', 'https://h2.example'],
    didFail: { 'https://h1.example': true },
    'https://h1.example': { getActorGroups: () => ({ groups: [] }), getGroup: () => groupView(AUTH) },
    'https://h2.example': { getActorGroups: () => ({ groups: [{ did: AUTH, handle: 'g.h2.example' }] }), getGroup: () => groupView(AUTH) },
  };
  const a = fakeHosts(two);
  const listed = await a.client.getActorGroups(a.session, ME, {}).catch((e) => e);
  eq(listed?.groups?.map((g) => g.did), [AUTH], 'getActorGroups: the other host still answers');
  eq(listed?.failures, [{ host: 'h1.example', code: 'host-unreachable' }], 'the one whose did.json failed is named host-unreachable');
  ok(listed?.partial === true, 'partial');
  const b = fakeHosts(two);
  const g = await b.client.getGroup(b.session, ME, { group: AUTH }).catch((e) => e);
  ok(g?.host === 'h2.example', `getGroup moves on to the next host (${g?.host || g?.name})`);
  const one = fakeHosts({ hosts: ['https://h1.example'], didFail: { 'https://h1.example': true } });
  const e1 = await one.client.getGroup(one.session, ME, { group: AUTH }).catch((e) => e);
  ok(e1 instanceof G.GroupHostError && e1.code === 'host-unreachable', `the only host: host-unreachable, not "internal" (${e1?.code || e1?.name})`);
  // A did.json that never answers, under the read's signal.
  const slow = fakeHosts({ hosts: ['https://h1.example'], didHang: { 'https://h1.example': true } });
  const t = Date.now();
  const e2 = await within(4000, slow.client.rosterFor(slow.session, ME, AUTH, { signal: AbortSignal.timeout(150) }).catch((e) => e));
  ok(e2 instanceof G.GroupHostError && e2.code === 'host-unreachable' && Date.now() - t < 2000, `rosterFor stops with the read's signal (${e2?.code || e2}, ${Date.now() - t} ms)`);
  eq(['timeout', 'unreachable', 'budget', 'blocked-host', 'too-large'].map((c) => G.hostDidCode(new S.OutboundError(c))), ['host-unreachable', 'host-unreachable', 'host-error', 'host-misconfigured', 'host-misconfigured'], 'did.json failures as codes');
});

// ─── sign-in: the fallback's decisions ──────────────────────────────────────

await group('sign-in fallback decisions', async () => {
  const allowed = (u) => {
    try {
      return new URL(u).origin === 'https://app.example';
    } catch {
      return false;
    }
  };
  const base = { frontendUrl: 'https://app.example', loginUrl: 'https://api.example/oauth/login', isAllowedFrontend: allowed };
  const back = 'https://app.example/challenge/did:plc:x/3k?signin=nonce1';
  const st = { handle: 'alice.test', redirect_uri: back, spaces: 'on' };
  const D = (o) => callback.callbackFailureRedirect({ ...base, ...o });

  const retry = D({ errorCode: 'invalid_scope', errorDescription: 'Unable to retrieve space declarations', appState: st });
  eq(retry.kind, 'retry-without-spaces', 'invalid_scope with spaces on: sign in again without them');
  const ru = new URL(retry.location);
  ok(ru.origin + ru.pathname === 'https://api.example/oauth/login', 'through /oauth/login');
  // A declaration lookup that failed is not a refusal of the grant, so it
  // isn't marked a fallback (check-session.mjs case 10, critic-2).
  eq([ru.searchParams.get('handle'), ru.searchParams.get('redirect_uri'), ru.searchParams.get('spaces'), ru.searchParams.get('fallback')], ['alice.test', back, 'off', null], 'same handle, same return address (nonce kept), spaces=off');
  const refused = D({ errorCode: 'invalid_scope', errorDescription: 'Scope not allowed', appState: st });
  const fu = new URL(refused.location);
  eq([refused.kind, fu.searchParams.get('spaces'), fu.searchParams.get('fallback'), refused.remembered], ['retry-without-spaces', 'off', 'scope', true], 'a grant refused (plain invalid_scope): spaces=off, marked a fallback, remembered');
  eq(D({ errorCode: 'invalid_request', errorDescription: 'Could not resolve Lexicon for NSID to.atpota.tracker.group', appState: st }).kind, 'retry-without-spaces', 'a declaration that failed at token issuance too');
  const noLoop = D({ errorCode: 'invalid_scope', appState: { ...st, spaces: 'off' } });
  eq(noLoop.kind, 'error', 'a spaces=off trip is never retried');
  eq(new URL(noLoop.location).searchParams.get('error'), 'invalid_scope', '... and says why');
  eq(D({ errorCode: 'invalid_scope', appState: { redirect_uri: back, spaces: 'on' } }).kind, 'error', 'no handle, no retry');

  const deny = D({ errorCode: 'access_denied', errorDescription: 'User\u0000 denied', appState: st });
  const du = new URL(deny.location);
  eq(du.origin + du.pathname, 'https://app.example/challenge/did:plc:x/3k', 'Deny goes back to the deep link (cb-2)');
  eq([du.searchParams.get('signin'), du.searchParams.get('error'), du.searchParams.get('error_description')], ['nonce1', 'access_denied', 'User  denied'], 'nonce kept, the code and the description apart');
  eq(D({ errorCode: 'access_denied', appState: null }).location, 'https://app.example/?error=access_denied', 'no state: the frontend');
  eq(new URL(D({ errorCode: 'access_denied', appState: { redirect_uri: 'https://evil.example/x' } }).location).origin, 'https://app.example', 'a return address on another origin is refused');
  eq(new URL(D({ errorCode: 'Weird Code!<script>', appState: st }).location).searchParams.get('error'), 'server_error', 'an odd code is server_error');
  ok(new URL(D({ errorCode: 'access_denied', errorDescription: 'x'.repeat(1000), appState: st }).location).searchParams.get('error_description').length === 300, 'descriptions are capped');
  eq(callback.parseAppState('{"a":1}'), { a: 1 }, 'app state parsed');
  eq(callback.parseAppState('nonce-not-json'), null, 'the library\'s nonce is not app state');

  const L = (q, spacesEnabled = true) => login.loginPlan(q, { spacesEnabled, frontendUrl: 'https://app.example', isAllowedFrontend: allowed, now: 5 });
  eq(L({ handle: ' alice.test ', redirect_uri: back }), { handle: 'alice.test', prompt: undefined, state: { handle: 'alice.test', redirect_uri: back, spaces: 'on', timestamp: 5 } }, 'the app state: handle, return address, spaces');
  eq(L({ handle: 'a.test', spaces: 'off' }).state.spaces, 'off', 'spaces=off narrows');
  eq(L({ handle: 'a.test' }, false).state.spaces, 'off', 'spaces off on the server: off');
  eq(L({ handle: 'a.test', spaces: 'off', fallback: 'scope' }).state.fallback, true, 'a fallback trip is marked');
  eq(L({ handle: 'a.test', fallback: 'scope' }).state.fallback, undefined, '... only with spaces=off');
  eq(L({ handle: 'a.test', redirect_uri: 'https://evil.example' }).status, 400, 'a return address on another origin');
  eq(L({}).status, 400, 'no handle');
  eq(L({ handle: 'a.test', prompt: 'create' }).prompt, 'create', 'prompt=create passes');
  eq(L({ handle: 'a.test', prompt: 'evil' }).prompt, undefined, 'an unknown prompt does not');
  eq(L({ handle: 'a.test', redirect_uri: back, scope: 'atproto', client_id: 'x' }).state.redirect_uri, back, 'other query params are not passed on');
  ok(login.isScopeRefusal({ oauthError: 'invalid_scope' }) && !login.isScopeRefusal({ oauthError: 'invalid_request' }), 'isScopeRefusal');
});

// ─── the callback itself, with stubbed stores (cb-1, cb-2) ──────────────────

await group('the callback (cb-1, cb-2)', async () => {
  const realStorage = quiet(() => require('../lib/oauth-storage.js'));
  const rows = new Map();
  let reads = 0;
  const store = {
    async get(key) {
      reads++;
      const r = rows.get(key);
      return r && r.until > Date.now() ? r.value : undefined;
    },
    async set(key, value, ttlMs = 3600_000) {
      rows.set(key, { value, until: Date.now() + ttlMs });
    },
    async del(key) {
      rows.delete(key);
    },
  };
  const replay = new realStorage.CallbackReplayStore(store);
  let callbackImpl = async () => {
    throw new Error('not set');
  };
  const fakeClient = { handleCallback: (p) => callbackImpl(p) };
  const fakeStorage = { stateStore: store, callbackReplayStore: replay, frontendSessionStore: { create: async () => 'fs-token' } };
  const put = (rel, exports) => {
    const file = join(BACKEND, rel);
    const m = new Module(file);
    m.filename = file;
    m.loaded = true;
    m.exports = exports;
    require.cache[file] = m;
  };
  put('lib/oauth-client.js', fakeClient);
  put('lib/oauth-storage.js', fakeStorage);
  const res = () => ({ redirected: null, statusCode: 200, status(c) { this.statusCode = c; return this; }, redirect(u) { this.redirected = u; return this; }, json() { return this; }, setHeader() {}, end() { return this; } });
  const call = async (query, ua = 'ua-1') => {
    const r = res();
    await quietAsync(() => callback({ method: 'GET', url: `/oauth/callback?${query}`, headers: { 'user-agent': ua } }, r));
    return r;
  };
  const unknown = () => {
    throw Object.assign(new Error('Authentication failed: Unknown authorization session "x"'), { state: null });
  };

  // cb-1: a made-up state answers at once, in a few reads, writing nothing.
  callbackImpl = async () => unknown();
  reads = 0;
  let t = Date.now();
  const junk = await call('state=junk&code=x');
  ok(Date.now() - t < 1000, `a made-up state answers at once (${Date.now() - t} ms)`);
  ok(reads <= 4, `in a few reads (${reads})`);
  ok(![...rows.keys()].some((k) => k.includes('junk')), 'and writes nothing');
  eq(new URL(junk.redirected).searchParams.get('error'), 'expired', 'the code: expired');

  // A duplicate of a callback in flight still waits for the original's answer.
  rows.set('pending:dup', { value: { at: 1 }, until: Date.now() + 60_000 });
  setTimeout(() => rows.set('done:dup', { value: { did: ME, token: 'tok-1', redirect: 'https://app.example/x?signin=n2', ua: require('crypto').createHash('sha256').update('ua-1').digest('hex').slice(0, 32) }, until: Date.now() + 60_000 }), 700);
  t = Date.now();
  const dup = await call('state=dup&code=x');
  const du = new URL(dup.redirected);
  ok(du.searchParams.get('session') === 'tok-1' && du.searchParams.get('signin') === 'n2', 'a duplicate in flight is replayed, signed in');
  ok(Date.now() - t >= 600, 'after waiting for the original');

  // The original marks itself in flight before the exchange.
  rows.set('orig', { value: { iss: 'x' }, until: Date.now() + 60_000 });
  callbackImpl = async () => ({ userDID: ME, state: JSON.stringify({ redirect_uri: 'https://app.example/g?group=1&signin=n3', spaces: 'on', handle: 'me.test' }) });
  const okRes = await call('state=orig&code=x');
  ok(rows.has('pending:orig'), 'the original notes itself in flight');
  const ou = new URL(okRes.redirected);
  ok(ou.pathname === '/g' && ou.searchParams.get('session') === 'fs-token' && ou.searchParams.get('did') === ME && ou.searchParams.get('signin') === 'n3', 'signed in, back to the deep link');

  // cb-2: Deny lands on the deep link, the nonce kept.
  callbackImpl = async () => {
    throw Object.assign(new Error('Authentication failed: OAuth callback error'), { state: JSON.stringify({ handle: 'me.test', redirect_uri: 'https://app.example/challenge/a/b?signin=n4', spaces: 'on' }) });
  };
  t = Date.now();
  const deny = await call('error=access_denied&error_description=The+user+said+no&state=libnonce');
  const dn = new URL(deny.redirected);
  eq(dn.origin + dn.pathname, 'https://app.example/challenge/a/b', 'Deny: back to the challenge it started from');
  eq([dn.searchParams.get('signin'), dn.searchParams.get('error'), dn.searchParams.get('error_description')], ['n4', 'access_denied', 'The user said no'], 'with the nonce, the code and the description');
  ok(Date.now() - t < 1000, 'without the replay wait');

  // The fallback, on the callback.
  const fb = await call('error=invalid_scope&error_description=Unable+to+retrieve+space+declarations&state=libnonce');
  const fu = new URL(fb.redirected);
  ok(fu.origin === 'https://api.example' && fu.pathname === '/oauth/login' && fu.searchParams.get('spaces') === 'off', 'invalid_scope: signs in again without spaces');
  eq(fu.searchParams.get('redirect_uri'), 'https://app.example/challenge/a/b?signin=n4', 'keeping the return address and its nonce');

  // A fallback sign-in is remembered for /oauth/session; a full one clears it.
  rows.set('fb', { value: { iss: 'x' }, until: Date.now() + 60_000 });
  callbackImpl = async () => ({ userDID: ME, state: JSON.stringify({ redirect_uri: 'https://app.example/', spaces: 'off', fallback: true, handle: 'me.test' }) });
  await call('state=fb&code=x');
  ok(rows.has(S.spacesRefusedKey(ME)), 'a fallback sign-in notes that spaces were refused');
  callbackImpl = async () => ({ userDID: ME, state: JSON.stringify({ redirect_uri: 'https://app.example/', spaces: 'on', handle: 'me.test' }) });
  await call('state=fb2&code=x');
  ok(!rows.has(S.spacesRefusedKey(ME)), 'a sign-in that got spaces clears it');

  // login: PAR refusing the space grants asks once more for the base scope.
  const asked = [];
  put('lib/oauth-client.js', {
    async generateLoginUrl(handle, options) {
      asked.push({ handle, ...options });
      if (asked.length === 1) throw Object.assign(new Error('Failed to initiate OAuth flow: OAuth "invalid_scope" error'), { oauthError: 'invalid_scope' });
      return 'https://pds.example/oauth/authorize?request_uri=x';
    },
  });
  const lr = res();
  await quietAsync(() => login({ method: 'GET', query: { handle: 'alice.test', redirect_uri: 'https://app.example/x?signin=n5' }, headers: {} }, lr));
  eq(asked.length, 2, 'login: one retry');
  ok(asked[0].scope !== config.BASE_OAUTH_SCOPE && asked[0].scope.includes('space:'), 'first with the space grants');
  eq(asked[1].scope, config.BASE_OAUTH_SCOPE, 'then the base scope');
  eq(JSON.parse(asked[1].state).spaces, 'off', 'marked spaces off');
  eq(JSON.parse(asked[1].state).fallback, true, 'and as a fallback');
  eq(JSON.parse(asked[1].state).redirect_uri, 'https://app.example/x?signin=n5', 'the return address kept');
  eq(lr.redirected, 'https://pds.example/oauth/authorize?request_uri=x', 'off to the authorization server');
  asked.length = 0;
  put('lib/oauth-client.js', {
    async generateLoginUrl(handle, options) {
      asked.push({ handle, ...options });
      throw Object.assign(new Error('Failed to initiate OAuth flow: could not resolve'), { oauthError: undefined });
    },
  });
  const lf = res();
  await quietAsync(() => login({ method: 'GET', query: { handle: 'nobody.test', redirect_uri: 'https://app.example/x?signin=n6' }, headers: {} }, lf));
  ok(asked.length === 1, 'any other failure is not retried');
  const lfu = new URL(lf.redirected);
  ok(lfu.pathname === '/x' && lfu.searchParams.get('signin') === 'n6' && lfu.searchParams.get('error') === 'server_error', 'and goes back to the page with a code');

  // /spaces/read and /groups/host: their early answers.
  put('lib/oauth-storage.js', { frontendSessionStore: { async validateWithDetails() { return { userDid: ME }; } } });
  let restores = 0;
  put('lib/oauth-client.js', { async restoreSession() { restores += 1; return null; } });
  const hostApi = quiet(() => require('../api/groups/host.js'));
  // The pauses between restore tries, recorded rather than waited.
  const slept = [];
  if (readApi.deps) readApi.deps.sleep = async (ms) => slept.push(ms);
  if (hostApi.deps) hostApi.deps.sleep = async (ms) => slept.push(ms);
  const post = async (h, body) => {
    const r = res();
    let sent = null;
    r.json = function (b) {
      sent = b;
      return this;
    };
    await quietAsync(() => h({ method: 'POST', headers: { authorization: 'Bearer t' }, body }, r));
    return { status: r.statusCode, body: sent };
  };
  let rr = await post(readApi, { space: GROUP_SPACE, collections: ['app.bsky.feed.post'] });
  eq([rr.status, rr.body.code], [400, 'bad-request'], '/spaces/read: a collection the type doesn\'t declare');
  rr = await post(readApi, { space: GROUP_SPACE, collections: [C('entry')] });
  eq([rr.status, rr.body.code], [401, 'OAUTH_SESSION_MISSING'], '/spaces/read: no OAuth session');
  eq([restores, slept], [3, [800, 1600]], '/spaces/read: missing only after three tries, 800 ms and 1600 ms apart (critic-1)');
  rr = await post(hostApi, { method: 'leaveGroup', params: { group: AUTH } });
  eq([rr.status, rr.body.code], [400, 'bad-request'], '/groups/host: a method it doesn\'t offer');
  let last = null;
  for (let i = 0; i < readApi.READS_PER_MINUTE + 1; i++) last = await post(readApi, { space: GROUP_SPACE, collections: [C('entry')] });
  eq([last.status, last.body.code], [429, 'rate_limited'], `/spaces/read: past ${readApi.READS_PER_MINUTE} a minute`);

  delete require.cache[join(BACKEND, 'lib/oauth-client.js')];
  delete require.cache[join(BACKEND, 'lib/oauth-storage.js')];
});

await group('/spaces/read and /groups/host: restore and deadline (critic-1, B1-1)', async () => {
  const file = (rel) => join(BACKEND, rel);
  const saved = Object.fromEntries(['lib/oauth-client.js', 'lib/oauth-storage.js', 'lib/groupHost.js', 'api/groups/host.js'].map((rel) => [rel, require.cache[file(rel)]]));
  const put = (rel, exports) => {
    const m = new Module(file(rel));
    m.filename = file(rel);
    m.loaded = true;
    m.exports = exports;
    require.cache[file(rel)] = m;
  };
  const post = async (h, body) => {
    const r = { statusCode: 200, body: null, status(c) { this.statusCode = c; return this; }, json(b) { this.body = b; return this; }, setHeader() {}, end() { return this; } };
    await quietAsync(() => h({ method: 'POST', headers: { authorization: 'Bearer t' }, body }, r));
    return { status: r.statusCode, body: r.body };
  };
  put('lib/oauth-storage.js', { frontendSessionStore: { async validateWithDetails() { return { userDid: W3 }; } } });
  let script = [];
  put('lib/oauth-client.js', {
    async restoreSession() {
      const x = script.shift();
      if (x instanceof Error) throw x;
      return x ?? null;
    },
  });
  const rosterCalls = [];
  let rosterImpl = async () => ({ refused: 'not-member' });
  put('lib/groupHost.js', { ...G, rosterFor: (...a) => (rosterCalls.push(a), rosterImpl(...a)), dispatch: async () => ({ ok: true }) });
  delete require.cache[file('api/groups/host.js')];
  const hostApi = quiet(() => require('../api/groups/host.js'));
  if (readApi.deps) readApi.deps.sleep = async () => {};
  if (hostApi.deps) hostApi.deps.sleep = async () => {};
  const session = { did: W3, async fetchHandler() { return json({ error: 'MethodNotImplemented' }, 501); } };
  const hosted = { space: HOSTED_SPACE, collections: [C('entry')] };
  const getGroup = { method: 'getGroup', params: { group: AUTH } };

  script = [null, session];
  let r = await post(readApi, hosted);
  eq([r.status, r.body?.data?.refused], [200, 'not-member'], '/spaces/read: one empty restore is tried again, not a sign-out');
  script = [null, session];
  r = await post(hostApi, getGroup);
  eq([r.status, r.body?.data?.ok], [200, true], '/groups/host: one empty restore is tried again, not a sign-out');
  script = [new Error('db'), new Error('db'), new Error('db')];
  r = await post(readApi, hosted);
  eq([r.status, r.body?.code], [503, 'VALIDATION_TRANSIENT_ERROR'], '/spaces/read: a restore that keeps failing: 503 to try again');
  script = [new Error('db'), new Error('db'), new Error('db')];
  r = await post(hostApi, getGroup);
  eq([r.status, r.body?.code], [503, 'VALIDATION_TRANSIENT_ERROR'], '/groups/host: a restore that keeps failing: 503 to try again');
  script = [null, null, null];
  r = await post(hostApi, getGroup);
  eq([r.status, r.body?.code], [401, 'OAUTH_SESSION_MISSING'], '/groups/host: missing after three tries: sign in again');

  // A token rotated under the read: read again with time left, not without.
  rosterImpl = async () => {
    if (rosterCalls.length === 1) throw new G.GroupHostError('session', 401);
    return { refused: 'not-member' };
  };
  rosterCalls.length = 0;
  script = [session, session];
  r = await post(readApi, hosted);
  eq([r.status, rosterCalls.length], [200, 2], '/spaces/read: a token problem with time left: read again');
  ok(rosterCalls[0]?.[3]?.signal instanceof AbortSignal, '/spaces/read: the roster call carries the read\'s deadline');
  rosterCalls.length = 0;
  script = [session, session];
  const keep = readApi.deps?.readDeadlineMs;
  if (readApi.deps) readApi.deps.readDeadlineMs = 5_000;
  r = await post(readApi, hosted);
  if (readApi.deps) readApi.deps.readDeadlineMs = keep;
  eq([r.status, r.body?.code, rosterCalls.length], [503, 'VALIDATION_TRANSIENT_ERROR', 1], '/spaces/read: too little time left: 503, no second run');

  for (const [rel, m] of Object.entries(saved)) {
    if (m) require.cache[file(rel)] = m;
    else delete require.cache[file(rel)];
  }
});

await group('the proxy: clearRecords\' time, and the restore (B12, B13)', async () => {
  // B12: the timeout each space call gets.
  const SC = typeof proxy.spaceCallTimeoutMs === 'function' ? proxy.spaceCallTimeoutMs : () => null;
  eq(SC('com.atproto.space.clearRecords'), 55_000, 'clearRecords: 55 s');
  eq(SC('com.atproto.space.putRecord'), S.RAW_XRPC_TIMEOUT_MS, 'any other space call: rawXrpc\'s 20 s');
  eq(SC('com.atproto.space.clearRecords', 12_000), 12_000, 'never past the answer-by time');
  eq(SC('com.atproto.space.clearRecords', -5), 1_000, 'at least a second');
  ok(proxy.ANSWER_BY_MS > 55_000 && proxy.ANSWER_BY_MS < 60_000, `answered by ${proxy.ANSWER_BY_MS} ms, after clearRecords' 55 s and before the function's 60 s`);
  const fe = readFileSync(join(ROOT, 'oauth-client-backend.js'), 'utf8');
  const browser = /CLEAR_RECORDS_TIMEOUT_MS\s*=\s*(\d+)\s*\*\s*1000\b/.exec(fe);
  ok(!!browser && Number(browser[1]) * 1000 > 60_000, `the browser waits longer than the function runs (CLEAR_RECORDS_TIMEOUT_MS ${browser?.[1]} s)`);

  // vercel.json: 60 s for the proxy only. The Vercel CLI gives a function the
  // config of the FIRST key that is its path or matches it (getFunction).
  const vercel = JSON.parse(readFileSync(join(BACKEND, 'vercel.json'), 'utf8'));
  const keys = Object.keys(vercel.functions || {});
  let mm = null;
  try {
    mm = require('minimatch');
  } catch {}
  const esc = (x) => x.replace(/[.+?^${}()|[\]\\]/g, '\\$&');
  const glob = (f, pattern) => (mm ? mm(f, pattern) : new RegExp(`^${pattern.split('**/').map((part) => part.split('*').map(esc).join('[^/]*')).join('(?:.*/)?')}$`).test(f));
  const fnFor = (f) => {
    const k = keys.find((key) => key === f || glob(f, key));
    return k ? vercel.functions[k] : null;
  };
  const apiFiles = [];
  const walk = (dir, rel) => {
    for (const d of readdirSync(dir, { withFileTypes: true })) {
      if (d.isDirectory()) walk(join(dir, d.name), `${rel}${d.name}/`);
      else if (d.name.endsWith('.js')) apiFiles.push(`${rel}${d.name}`);
    }
  };
  walk(join(BACKEND, 'api'), 'api/');
  eq(fnFor('api/oauth/proxy.js')?.maxDuration, 60, 'vercel.json: the proxy runs up to 60 s');
  const others = apiFiles.filter((f) => f !== 'api/oauth/proxy.js');
  ok(others.length > 10, `every other function (${others.length})`);
  eq(others.filter((f) => fnFor(f)?.maxDuration !== 30), [], '... keeps 30 s');

  // The proxy itself, with its session and its space call stubbed.
  const file = (rel) => join(BACKEND, rel);
  const saved = Object.fromEntries(['lib/oauth-client.js', 'lib/oauth-storage.js'].map((rel) => [rel, require.cache[file(rel)]]));
  const put = (rel, exports) => {
    const m = new Module(file(rel));
    m.filename = file(rel);
    m.loaded = true;
    m.exports = exports;
    require.cache[file(rel)] = m;
  };
  put('lib/oauth-storage.js', { frontendSessionStore: { async validateWithDetails() { return { userDid: W3 }; } } });
  let script = [];
  const restoreOpts = [];
  put('lib/oauth-client.js', {
    async restoreSession(did, opts) {
      restoreOpts.push(opts);
      let x = script.shift();
      if (typeof x === 'function') x = x(); // a restore that takes time on the clock below
      if (x instanceof Error) throw x;
      return x ?? null;
    },
    evictSession() {},
  });
  const calls = [];
  let rawImpl = async () => ({ data: {} });
  const keepDeps = proxy.deps ? { ...proxy.deps } : null;
  if (proxy.deps) {
    proxy.deps.rawXrpc = async (sess, nsid, o) => (calls.push({ nsid, timeoutMs: o?.timeoutMs }), rawImpl(sess, nsid, o));
    proxy.deps.sleep = async () => {};
  }
  const call = async (nsid, body) => {
    const r = { statusCode: 200, body: null, status(c) { this.statusCode = c; return this; }, json(b) { this.body = b; return this; }, setHeader() {}, end() { return this; } };
    await quietAsync(() => proxy({ method: 'POST', headers: { authorization: 'Bearer t', 'x-xrpc-method': nsid }, query: {}, body }, r));
    return { status: r.statusCode, body: r.body };
  };
  const session = { did: W3, async fetchHandler() { return json({}); } };
  const clear = { space: HOSTED_SPACE, repo: W3 };
  const write = { space: GROUP_SPACE, repo: W3, collection: C('entry'), rkey: 'x', record: { $type: C('entry') } };

  script = [session];
  let r = await call('com.atproto.space.clearRecords', clear);
  eq([r.status, calls[0]?.nsid, calls[0]?.timeoutMs], [200, 'com.atproto.space.clearRecords', 55_000], 'clearRecords goes out with 55 s (B12)');
  script = [session];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, calls[1]?.timeoutMs], [200, 20_000], 'a space write with rawXrpc\'s 20 s');

  // B13: the one helper, in the proxy.
  script = [new Error('db'), new Error('db'), new Error('db')];
  restoreOpts.length = 0;
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code], [503, 'VALIDATION_TRANSIENT_ERROR'], 'a restore that keeps failing to read: 503 to try again, never a sign-out (B13)');
  ok(restoreOpts.length === 3 && restoreOpts.every((o) => o?.strict === true), `three tries, in strict mode (${JSON.stringify(restoreOpts)})`);
  script = [null, null, null];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code], [401, 'OAUTH_SESSION_MISSING'], 'missing after every try: sign in again, as before');
  script = [null, session];
  r = await call('com.atproto.space.putRecord', write);
  eq(r.status, 200, 'one empty restore is tried again');
  rawImpl = async () => {
    throw Object.assign(new Error('Invalid token'), { status: 401, error: 'InvalidToken' });
  };
  script = [session, new Error('db'), new Error('db'), new Error('db')];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code], [503, 'VALIDATION_TRANSIENT_ERROR'], 'an Invalid token whose fresh restore can\'t be read: 503, not a dead grant');
  script = [session, null, null, null];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code], [401, 'OAUTH_SESSION_MISSING'], 'an Invalid token whose fresh restore finds nothing: the grant is dead, sign in again');

  // B3: the answer-by time bounds the restores and every space call, on a
  // clock the restores move (`took` ms each).
  const clock = { t: 0 };
  if (proxy.deps) proxy.deps.now = () => clock.t;
  const took = (ms, value) => () => ((clock.t += ms), value);
  const fresh = () => {
    clock.t = 0;
    calls.length = 0;
    restoreOpts.length = 0;
  };
  rawImpl = async () => ({ data: {} });
  fresh();
  script = [took(20_000, session)];
  r = await call('com.atproto.space.clearRecords', clear);
  eq([r.status, calls[0]?.timeoutMs], [200, 38_000], 'after a 20 s restore, clearRecords gets the 38 s left before the answer-by time');
  fresh();
  script = [took(57_500, session)];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code, calls.length], [503, 'VALIDATION_TRANSIENT_ERROR', 0], 'a restore that leaves under a second: no space call is made, 503 to try again (B3)');
  fresh();
  script = [took(56_500, null), session];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code, restoreOpts.length, calls.length], [503, 'VALIDATION_TRANSIENT_ERROR', 1, 0], 'an empty restore with no time for the wait and another try: 503 at once, not a call made at the edge (B3: the restore has the deadline)');
  rawImpl = async () => {
    throw Object.assign(new Error('Invalid token'), { status: 401, error: 'InvalidToken' });
  };
  fresh();
  script = [session, took(56_000, null), session];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code, restoreOpts.length], [503, 'VALIDATION_TRANSIENT_ERROR', 2], 'an Invalid token whose fresh restore runs late: 503 to try again, never a dead grant and a sign-out (B3: the fresh restore has the deadline too)');
  // verify:be6: the 1.2 s wait before the fresh restore takes time too. An
  // Invalid token with 1.5 s left (after a 56.5 s restore) must not start a
  // fresh restore 0.3 s before the answer-by time, whose one try (3 s here)
  // would end past the function's 60 s.
  const keepSleep = proxy.deps?.sleep;
  if (proxy.deps) proxy.deps.sleep = async (ms) => {
    clock.t += ms;
  };
  fresh();
  script = [took(56_500, session), took(3_000, session)];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code, restoreOpts.length, calls.length, clock.t <= (proxy.ANSWER_BY_MS || 58_000)], [503, 'VALIDATION_TRANSIENT_ERROR', 1, 1, true], `an Invalid token too near the answer-by time: no wait and fresh restore started, 503 by ${proxy.ANSWER_BY_MS} ms (answered at ${clock.t} ms)`);
  fresh();
  script = [took(50_000, session), took(1_000, session)];
  r = await call('com.atproto.space.putRecord', write);
  eq([r.status, r.body?.code, restoreOpts.length, calls.length], [401, 'OAUTH_SESSION_MISSING', 2, 2], 'with the time for it, the wait and the fresh restore still run, and a second Invalid token is a dead grant (a guard)');
  if (proxy.deps) proxy.deps.sleep = keepSleep;
  rawImpl = async () => ({ data: {} });
  ok(typeof proxy.MIN_CALL_MS === 'number' && proxy.MIN_CALL_MS >= 1_000 && proxy.ANSWER_BY_MS < 60_000, `a space call needs ${proxy.MIN_CALL_MS} ms left before ${proxy.ANSWER_BY_MS} ms`);
  const src = readFileSync(join(BACKEND, 'api', 'oauth', 'proxy.js'), 'utf8');
  ok(!/every call is given up/i.test(src) && /every space call is given up/i.test(src), 'proxy.js says what the answer-by time bounds: every space call, not every call');

  if (proxy.deps && keepDeps) Object.assign(proxy.deps, keepDeps);
  for (const [rel, m] of Object.entries(saved)) {
    if (m) require.cache[file(rel)] = m;
    else delete require.cache[file(rel)];
  }
});

console.log(`\n${checks - failures}/${checks} checks passed`);
if (failures) {
  console.error(`${failures} failed`);
  process.exit(1);
}
