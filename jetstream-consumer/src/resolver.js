// resolver.js
// DID -> handle resolution.
//
// Saved-record volume is low, so we resolve the handle BEFORE writing the row:
// rows land with the right handle instead of a placeholder, which is what the
// feeds and notifications display. A cache + in-flight de-dup keeps repeat
// DIDs instant, and firehose identity events keep handles fresh over time.
//
// A handle is stored only when it is verified both ways, as atproto requires:
// the DID document claims it (alsoKnownAs), and the handle resolves back to
// that DID (a DNS TXT record at _atproto.<handle>, else
// https://<handle>/.well-known/atproto-did, else the Bluesky AppView's
// resolveHandle). Anyone can write any alsoKnownAs into their own DID
// document, so an unverified claim would let an account appear as
// "@famous.example followed you". Anything that doesn't verify is stored as
// 'unknown', the placeholder every reader already treats as no handle.

import { promises as dns } from 'node:dns';
import { config } from './config.js';
import { logger } from './logger.js';
import { backfillHandle, backfillActorHandle } from './db.js';

const cache = new Map(); // did -> { handle, expires }
const seen = new Map(); // did -> Set(table) — tables this DID has rows in
const inFlight = new Map(); // did -> Promise<string> (handle)

const PLC = 'https://plc.directory';
const BSKY = 'https://public.api.bsky.app';

function rememberTable(did, table) {
  let set = seen.get(did);
  if (!set) {
    set = new Set();
    seen.set(did, set);
    if (seen.size > config.handleMaxCache) seen.delete(seen.keys().next().value);
  }
  if (table) set.add(table);
}

function cachePut(did, handle, ttl) {
  cache.delete(did);
  cache.set(did, { handle, expires: Date.now() + ttl });
  if (cache.size > config.handleMaxCache) cache.delete(cache.keys().next().value);
}

/** Whether we've ever written a record for this DID (so identity events matter). */
export function isTracked(did) {
  return seen.has(did);
}

/**
 * Resolve the handle to store for a record. Returns a verified handle, or
 * 'unknown' when there is none (negatively cached so we don't retry hard).
 */
export async function resolveHandle(did, table) {
  rememberTable(did, table);

  const cached = cache.get(did);
  if (cached && cached.expires > Date.now()) return cached.handle;

  if (inFlight.has(did)) return inFlight.get(did);

  const promise = (async () => {
    const claimed = await claimedHandle(did);
    const handle = claimed && (await verifyHandle(claimed, did)) ? claimed : null;
    if (handle) {
      cachePut(did, handle, config.handleCacheTtlMs);
      logger.debug('Resolved handle', { did, handle });
      return handle;
    }
    cachePut(did, 'unknown', config.handleNegativeTtlMs); // negative cache
    logger.debug('No verified handle', { did, claimed });
    return 'unknown';
  })();

  inFlight.set(did, promise);
  try {
    return await promise;
  } finally {
    inFlight.delete(did);
  }
}

/**
 * Apply a handle from a firehose identity event (a rename). The event's
 * handle is verified like any other; one that doesn't verify (or
 * 'handle.invalid') leaves the account with no handle rather than a stale or
 * claimed one.
 */
export async function onIdentity(did, eventHandle) {
  if (!did) return;
  const prev = cache.get(did)?.handle;
  let handle = 'unknown';
  if (eventHandle && eventHandle !== 'handle.invalid' && (await verifyHandle(eventHandle, did))) handle = eventHandle;
  else {
    cache.delete(did);
    handle = await resolveHandle(did, null);
  }
  cachePut(did, handle, handle === 'unknown' ? config.handleNegativeTtlMs : config.handleCacheTtlMs);
  if (prev === handle) return;
  logger.debug('Identity update', { did, handle });
  const tables = seen.get(did);
  if (!tables) return;
  for (const table of tables) await backfillHandle(table, did, handle);
  await backfillActorHandle(did, handle);
}

// ---- the DID document's claim ---------------------------------------------------

async function fetchJson(url) {
  const res = await fetchBounded(url, 64 * 1024, { Accept: 'application/json' });
  if (!res) return null;
  try {
    return JSON.parse(res);
  } catch {
    return null;
  }
}

/**
 * GET `url` and return its body as text (at most `max` bytes), or null.
 * Redirects are not followed: a handle's host answers for itself.
 */
async function fetchBounded(url, max, headers = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), config.handleHttpTimeoutMs);
  try {
    const res = await fetch(url, {
      signal: controller.signal,
      redirect: 'manual',
      headers: { 'User-Agent': 'TrackerJetstream/1.0', ...headers },
    });
    if (!res.ok || !res.body) return null;
    const reader = res.body.getReader();
    const chunks = [];
    let size = 0;
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > max) {
        controller.abort();
        return null;
      }
      chunks.push(value);
    }
    return Buffer.concat(chunks).toString('utf8');
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/** The handle the DID document claims (alsoKnownAs at://…), or null. */
async function claimedHandle(did) {
  let doc = null;
  if (did.startsWith('did:web:')) {
    // did:web:example.com -> https://example.com/.well-known/did.json
    // did:web:example.com:path -> https://example.com/path/did.json
    const parts = did.slice('did:web:'.length).split(':').map(decodeURIComponent);
    const host = parts[0];
    if (!isHandleSyntax(host.split(':')[0])) return null;
    const path = parts.length > 1 ? `/${parts.slice(1).join('/')}/did.json` : '/.well-known/did.json';
    doc = await fetchJson(`https://${host}${path}`);
  } else if (did.startsWith('did:plc:')) {
    doc = await fetchJson(`${PLC}/${encodeURIComponent(did)}`);
  }
  const aka = Array.isArray(doc?.alsoKnownAs) ? doc.alsoKnownAs.find((v) => typeof v === 'string' && v.startsWith('at://')) : null;
  const handle = aka ? aka.slice('at://'.length).toLowerCase() : null;
  return handle && isHandleSyntax(handle) ? handle : null;
}

// ---- the handle's answer ------------------------------------------------------

// atproto handle syntax (a domain name), and the TLDs it may not use.
const HANDLE_RE = /^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]([a-z0-9-]{0,61}[a-z0-9])?$/;
const DISALLOWED_TLDS = new Set(['alt', 'arpa', 'example', 'internal', 'invalid', 'local', 'localhost', 'onion']);
export function isHandleSyntax(h) {
  if (typeof h !== 'string' || h.length > 253) return false;
  const s = h.toLowerCase();
  if (!HANDLE_RE.test(s)) return false;
  return !DISALLOWED_TLDS.has(s.slice(s.lastIndexOf('.') + 1));
}

const resolver = new dns.Resolver({ timeout: config.handleHttpTimeoutMs, tries: 1 });
let resolveTxt = (name) => resolver.resolveTxt(name);
/** For tests: answer TXT lookups with `fn(name)`. */
export function _setTxtLookup(fn) {
  resolveTxt = fn;
}
/** For tests: forget every cached handle. */
export function _resetHandles() {
  cache.clear();
  seen.clear();
  inFlight.clear();
}

async function didFromDns(handle) {
  try {
    const records = await resolveTxt(`_atproto.${handle}`);
    const dids = records.map((parts) => parts.join('')).filter((r) => r.startsWith('did=')).map((r) => r.slice(4).trim());
    return dids.length === 1 ? dids[0] : null;
  } catch {
    return null;
  }
}

async function didFromWellKnown(handle) {
  const body = await fetchBounded(`https://${handle}/.well-known/atproto-did`, 2048, { Accept: 'text/plain' });
  const did = body ? body.trim() : '';
  return /^did:[a-z]+:[A-Za-z0-9._:%-]+$/.test(did) ? did : null;
}

async function didFromAppView(handle) {
  const data = await fetchJson(`${BSKY}/xrpc/com.atproto.identity.resolveHandle?handle=${encodeURIComponent(handle)}`);
  return typeof data?.did === 'string' ? data.did : null;
}

/** Does `handle` resolve back to `did`? */
export async function verifyHandle(handle, did) {
  const h = String(handle || '').toLowerCase();
  if (!isHandleSyntax(h)) return false;
  for (const lookup of [didFromDns, didFromWellKnown, didFromAppView]) {
    const found = await lookup(h);
    if (found) return found === did;
  }
  return false;
}
