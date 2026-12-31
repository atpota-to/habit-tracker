// resolver.js
// DID -> handle resolution.
//
// The app names people by these handles, so one is stored only once it leads
// back to the account (hosts.js#askHandle). Nobody promises that of the one in
// the network's identity events: it "might have been validated or passed-through
// from an upstream source" (com.atproto.sync.subscribeRepos#identity), and anyone
// can write any handle in their own DID document.
//
// A row waits for its handle, so that it lands with it instead of a placeholder;
// a cache + in-flight de-dup keeps repeat DIDs instant. A change is looked into
// beside everything else: rows go on with the last handle that was confirmed. No
// answer isn't a no: that handle stays, and it is asked again. So it is when an
// event names another than the one that was found: the document may be behind it.

import { config } from './config.js';
import { logger } from './logger.js';
import { backfillHandle, flush } from './db.js';
import { askHandle } from './hosts.js';
import { inOrder } from './order.js';

const NONE = 'unknown'; // an account with no handle that leads back to it, as far as we know

const cache = new Map(); // did -> { handle, at, expires }
const seen = new Map(); // did -> Set(table) — tables this DID has rows in
const inFlight = new Map(); // did -> Promise<string> (handle)
const due = new Map(); // did -> the timer of a look still to come
const doubted = new Map(); // did -> the tables whose rows are put right whatever they were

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
  cache.set(did, { handle, at: Date.now(), expires: Date.now() + ttl });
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

/** The handle to store for a record: one that leads back to the account, or 'unknown'. */
export async function resolveHandle(did, table) {
  rememberTable(did, table);
  return knownHandle(did, table) ?? look(did);
}

/** The network says something about an account's identity changed. `named` is the handle it gives, if any. */
export function onIdentity(did, named) {
  const held = cache.get(did);
  const said = typeof named === 'string' ? named.toLowerCase() : '';
  if (said && said === held?.handle) return;
  lookAgain(did, inFlight.has(did) ? config.handleGapMs : Math.max((held?.at ?? 0) + config.handleGapMs - Date.now(), 0), 0, said);
}

/** The weekly look: for a change nobody heard, and rows from before handles were confirmed. */
export function renewHandle(did, tables) {
  doubted.set(did, tables);
  return look(did);
}

function lookAgain(did, ms, step, said) {
  clearTimeout(due.get(did));
  due.delete(did);
  if (ms <= 0) look(did, step, said);
  else if (due.size < config.handleMaxCache) {
    const timer = setTimeout(() => {
      due.delete(did);
      look(did, step, said);
    }, ms);
    timer.unref?.();
    due.set(did, timer);
  }
}

function look(did, step = 0, said = '') {
  if (inFlight.has(did)) return inFlight.get(did);
  const promise = ask(did, step, said).finally(() => inFlight.delete(did));
  inFlight.set(did, promise);
  return promise;
}

async function ask(did, step, said) {
  const told = await askHandle(did, config.handleHttpTimeoutMs).catch(() => null);
  const last = cache.get(did)?.handle;
  const handle = (told ? told.handle : last) ?? NONE;
  cachePut(did, handle, told?.handle ? config.handleCacheTtlMs : config.handleNegativeTtlMs);
  logger.debug('Looked up a handle', { did, handle, answered: Boolean(told) });

  const tables = new Set(last && last !== handle ? seen.get(did) : []);
  if (told) for (const table of doubted.get(did) ?? []) tables.add(table);
  const again = config.accounts.retryMs[step];
  const settled = told?.handle && (!said || said === told.handle);
  if (!settled && again) lookAgain(did, again, step + 1, said);
  else doubted.delete(did);
  // Not waited for: a row that waits for this answer is before it.
  if (tables.size) inOrder(did, () => putRight(did, [...tables, 'trackerapp_notifications']));
  return handle;
}

async function putRight(did, tables) {
  await flush(); // a row still waiting has the old one
  const { handle } = cache.get(did) ?? {};
  if (handle) for (const table of tables) await backfillHandle(table, did, handle);
}
