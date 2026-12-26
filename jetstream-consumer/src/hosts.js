// hosts.js
// Asking an account's own host, and the directory that says which host that is.
// A host is a stranger's: only https, only to a public address, no redirects,
// and an answer that never ends is cut off.

import https from 'https';
import dns from 'dns';
import net from 'net';

const PLC = 'https://plc.directory';
const BSKY = 'https://public.api.bsky.app'; // resolves any handle, by DNS and by https
const MAX_BYTES = 256_000; // every answer but a page of records
const MAX_VALUES = 300_000;
export const ASK_MS = 10_000;

// --- a GET to a stranger's server ---------------------------------------------
const closed = new net.BlockList();
for (const range of [
  '0.0.0.0/8', '10.0.0.0/8', '100.64.0.0/10', '127.0.0.0/8', '169.254.0.0/16', '172.16.0.0/12', '192.0.0.0/24',
  '192.0.2.0/24', '192.88.99.0/24', '192.168.0.0/16', '198.18.0.0/15', '198.51.100.0/24', '203.0.113.0/24',
  '224.0.0.0/4', '240.0.0.0/4',
]) closed.addSubnet(range.split('/')[0], Number(range.split('/')[1]), 'ipv4');
const open6 = new net.BlockList(); // the only IPv6 there is on the internet, less what leads elsewhere
open6.addSubnet('2000::', 3, 'ipv6');
const closed6 = new net.BlockList();
for (const [at, bits] of [['2001::', 23], ['2001:db8::', 32], ['2002::', 16], ['3fff::', 20]]) closed6.addSubnet(at, bits, 'ipv6');

export function isPublicAddress(address) {
  const family = net.isIP(address);
  if (family === 4) return !closed.check(address, 'ipv4');
  return family === 6 && open6.check(address, 'ipv6') && !closed6.check(address, 'ipv6');
}

/** The addresses of a name, as net.connect asks for them, refused unless every one is public. */
export function publicLookup(name, options, done, resolve = dns.lookup) {
  resolve(name, { ...options, all: true }, (err, found) => {
    if (err) return done(err);
    const bad = !found.length || found.some((a) => !isPublicAddress(a.address));
    if (bad) return done(new Error(`${name} is not at a public address`));
    return options.all ? done(null, found) : done(null, found[0].address, found[0].family);
  });
}

/**
 * How many values there can be in some JSON. Little text can be a great many:
 * 10 MB of `{},{},…` take 225 MB once read, and this process has 256.
 */
export function valuesIn(text) {
  let marks = 0;
  for (let i = 0; i < text.length; i += 1) if (text[i] === 0x2c || text[i] === 0x5b || text[i] === 0x7b) marks += 1; // , [ {
  return marks;
}

/** `{ status, json, size }`, `json` undefined when it wasn't any; null when there was no answer. */
export function publicGet(address, { ms = ASK_MS, bytes = MAX_BYTES, request = https.get } = {}) {
  let url;
  try {
    url = new URL(address);
  } catch {
    return Promise.resolve(null);
  }
  // An address in place of a name never goes through the lookup.
  if (url.protocol !== 'https:' || net.isIP(url.hostname.replace(/^\[|\]$/g, ''))) return Promise.resolve(null);
  return new Promise((resolve) => {
    let req;
    const end = (answer) => {
      clearTimeout(timer);
      resolve(answer);
      req?.destroy();
    };
    const timer = setTimeout(() => end(null), Math.max(ms, 0));
    req = request(url, { lookup: publicLookup, headers: { 'User-Agent': 'TrackerJetstream/1.0', Accept: 'application/json' } }, (res) => {
      const parts = [];
      let size = 0;
      res.on('data', (part) => {
        size += part.length;
        if (size > bytes) end(null);
        else parts.push(part);
      });
      res.on('error', () => end(null));
      res.on('aborted', () => end(null));
      res.on('end', () => {
        const text = Buffer.concat(parts);
        let json;
        try {
          if (valuesIn(text) <= MAX_VALUES) json = JSON.parse(text.toString('utf8'));
        } catch {
          /* not JSON */
        }
        end({ status: res.statusCode, json, size });
      });
    });
    req.on('error', () => end(null));
  });
}

/** What the questions below are asked through; the check puts a made-up network here. */
export const network = { get: publicGet };

// --- the questions ------------------------------------------------------------
const isObject = (v) => typeof v === 'object' && v !== null && !Array.isArray(v);

/** The DID document as it is now: `{ json }`, `{ gone: true }` when the directory says so, or null. */
async function document(did, ms) {
  let address = `${PLC}/${encodeURIComponent(did)}`;
  if (did.startsWith('did:web:')) {
    try {
      const [host, ...path] = did.slice('did:web:'.length).split(':').map(decodeURIComponent);
      address = `https://${host}${path.length ? `/${path.join('/')}` : '/.well-known'}/did.json`;
    } catch {
      return null;
    }
  }
  const got = await network.get(address, { ms });
  if (got?.status === 410 && address.startsWith(`${PLC}/`)) return { gone: true };
  return got?.status === 200 && isObject(got.json) && got.json.id === did ? { json: got.json } : null;
}

/** The host a DID document names, or null. */
function hostIn(doc) {
  const service = Array.isArray(doc.service)
    ? doc.service.find((s) => s?.id === '#atproto_pds' || s?.id === `${doc.id}#atproto_pds` || s?.type === 'AtprotoPersonalDataServer')
    : null;
  return typeof service?.serviceEndpoint === 'string' ? service.serviceEndpoint.replace(/\/+$/, '') : null;
}

/** An account's host now, or null when it can't be had. */
export async function resolvePds(did, ms = ASK_MS) {
  const doc = await document(did, ms);
  return doc?.json ? hostIn(doc.json) : null;
}

/**
 * What an account's present host says of it: `{ said: 'active' | 'paused' |
 * 'gone' }`; null for no answer, which proves nothing. Only an exact RepoNotFound,
 * in JSON, is gone, or a DID the directory has closed (which its owner can still
 * undo for three days).
 * A host that can't say how a repo is but shows it has the account there.
 */
export async function askHost(did, ms = ASK_MS) {
  const until = Date.now() + ms;
  const doc = await document(did, ms);
  if (doc?.gone) return { said: 'gone' };
  const pds = doc && hostIn(doc.json);
  if (!pds) return null;
  const got = await network.get(`${pds}/xrpc/com.atproto.sync.getRepoStatus?did=${encodeURIComponent(did)}`, { ms: until - Date.now() });
  if (!got) return null;
  if (got.status === 200 && got.json?.did === did) {
    if (got.json.active === true) return { said: 'active', pds };
    if (got.json.active === false) return { said: 'paused' };
  }
  if (got.status >= 400 && got.status < 500 && got.json?.error === 'RepoNotFound') return { said: 'gone' };
  return (await listCollections(pds, did, until - Date.now())) ? { said: 'active', pds } : null;
}

const HANDLE = /^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]([a-z0-9-]{0,61}[a-z0-9])?$/;

/** The DID a handle leads to; false when it leads to none; null for no answer, which proves nothing. */
export async function whoHas(handle, ms = ASK_MS) {
  const got = await network.get(`${BSKY}/xrpc/com.atproto.identity.resolveHandle?handle=${encodeURIComponent(handle)}`, { ms });
  if (got?.status === 200 && typeof got.json?.did === 'string') return got.json.did;
  return got?.status === 400 && got.json?.error === 'HandleNotFound' ? false : null;
}

/**
 * An account's handle now: `{ handle }`, null in it when its document names none,
 * or one that leads to somebody else: anyone can write any handle in their own.
 * Null for no answer, which proves nothing. https://atproto.com/specs/handle
 */
export async function askHandle(did, ms = ASK_MS) {
  const until = Date.now() + ms;
  const doc = await document(did, ms);
  if (!doc?.json) return null;
  // The first that is well formed counts, whether it leads back or not.
  const names = Array.isArray(doc.json.alsoKnownAs) ? doc.json.alsoKnownAs : [];
  const handles = names.map((name) => (typeof name === 'string' && name.startsWith('at://') ? name.slice(5).toLowerCase() : ''));
  const handle = handles.find((name) => name.length <= 253 && HANDLE.test(name));
  if (!handle) return { handle: null };
  const holder = await whoHas(handle, until - Date.now());
  return holder === null ? null : { handle: holder === did ? handle : null };
}

/** The kinds of record a repo holds, or null when the host didn't say. */
export async function listCollections(pds, did, ms = ASK_MS) {
  const got = await network.get(`${pds}/xrpc/com.atproto.repo.describeRepo?repo=${encodeURIComponent(did)}`, { ms });
  const ok = got?.status === 200 && isObject(got.json) && got.json.did === did && Array.isArray(got.json.collections);
  return ok ? got.json.collections : null;
}
