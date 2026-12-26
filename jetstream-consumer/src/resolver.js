// resolver.js
// DID -> handle resolution.
//
// Saved-record volume is low (the only high-volume collection is bsky *deletes*,
// which need no handle), so we resolve the handle BEFORE writing the row. That
// guarantees rows land with the correct handle instead of a placeholder, which
// is what the downstream feeds display. A cache + in-flight de-dup keeps repeat
// DIDs instant, and firehose identity events keep handles fresh over time.

import { config } from './config.js';
import { logger } from './logger.js';
import { backfillHandle, flush } from './db.js';
import { network } from './hosts.js';

const cache = new Map(); // did -> { handle, expires }
const seen = new Map(); // did -> Set(table) — tables this DID has rows in
const inFlight = new Map(); // did -> Promise<string> (handle)

function rememberTable(did, table) {
  let set = seen.get(did);
  if (!set) {
    set = new Set();
    seen.set(did, set);
    if (seen.size > config.handleMaxCache) seen.delete(seen.keys().next().value);
  }
  set.add(table);
}

function cachePut(did, handle, ttl) {
  cache.set(did, { handle, expires: Date.now() + ttl });
  if (cache.size > config.handleMaxCache) cache.delete(cache.keys().next().value);
}

/** Whether we've ever written a record for this DID (so identity events matter). */
export function isTracked(did) {
  return seen.has(did);
}

/** The handle when it is known already, so that nothing has to wait; else null. */
export function knownHandle(did, table) {
  const cached = cache.get(did);
  if (!cached || cached.expires <= Date.now()) return null;
  rememberTable(did, table);
  return cached.handle;
}

/**
 * Resolve the handle to store for a record. Returns a real handle, or 'unknown'
 * only if resolution genuinely fails (negatively cached so we don't retry hard).
 */
export async function resolveHandle(did, table) {
  rememberTable(did, table);

  const cached = cache.get(did);
  if (cached && cached.expires > Date.now()) return cached.handle;

  if (inFlight.has(did)) return inFlight.get(did);

  const promise = (async () => {
    const handle = did.startsWith('did:web:')
      ? (await resolveViaWeb(did)) || (await resolveViaBsky(did))
      : (await resolveViaBsky(did)) || (await resolveViaPlc(did));
    if (handle) {
      cachePut(did, handle, config.handleCacheTtlMs);
      logger.debug('Resolved handle', { did, handle });
      return handle;
    }
    cachePut(did, 'unknown', config.handleNegativeTtlMs); // negative cache
    logger.debug('Could not resolve handle', { did });
    return 'unknown';
  })();

  inFlight.set(did, promise);
  try {
    return await promise;
  } finally {
    inFlight.delete(did);
  }
}

/** Apply a handle learned from a firehose identity event (handles renames). */
export async function onIdentity(did, handle) {
  if (!did || !handle) return;
  const prev = cache.get(did)?.handle;
  cachePut(did, handle, config.handleCacheTtlMs);
  if (prev === handle) return;
  logger.debug('Identity update', { did, handle });
  const tables = seen.get(did);
  if (!tables) return;
  await flush(); // a row still waiting has the old one
  for (const table of tables) await backfillHandle(table, did, handle);
}

async function fetchJson(url) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), config.handleHttpTimeoutMs);
  try {
    const res = await fetch(url, {
      signal: controller.signal,
      headers: { 'User-Agent': 'TrackerJetstream/1.0', Accept: 'application/json' },
    });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function resolveViaBsky(did) {
  const data = await fetchJson(
    `https://public.api.bsky.app/xrpc/com.atproto.repo.describeRepo?repo=${encodeURIComponent(did)}`,
  );
  return data?.handle && data.handle !== 'handle.invalid' ? data.handle : null;
}

async function resolveViaPlc(did) {
  const data = await fetchJson(`https://plc.directory/${encodeURIComponent(did)}`);
  return handleFromDidDoc(data);
}

// did:web:example.com -> https://example.com/.well-known/did.json
// did:web:example.com:path -> https://example.com/path/did.json
async function resolveViaWeb(did) {
  const parts = did.slice('did:web:'.length).split(':').map(decodeURIComponent);
  const host = parts[0];
  const path = parts.length > 1 ? `/${parts.slice(1).join('/')}/did.json` : '/.well-known/did.json';
  const got = await network.get(`https://${host}${path}`, { ms: config.handleHttpTimeoutMs }); // a stranger's server
  return got?.status === 200 ? handleFromDidDoc(got.json) : null;
}

function handleFromDidDoc(doc) {
  const aka = Array.isArray(doc?.alsoKnownAs) ? doc.alsoKnownAs.find((v) => typeof v === 'string' && v.startsWith('at://')) : null;
  return aka ? aka.replace('at://', '') : null;
}
