// db.js
// Supabase client + a small batch writer.
//
// Matched records are buffered and flushed on a timer or when the buffer
// fills. Four kinds of work, applied in this order within a flush:
//   1. account purges (an account deleted, taken down, suspended or
//      deactivated: every row it wrote, through trackerapp_purge_accounts);
//   2. notification prunes (the notifications a deleted or edited record no
//      longer derives, by the record's uri: reason_uri);
//   3. deletes, by uri;
//   4. upserts, by conflict key.
// The buffer holds one entry per conflict key (last write wins), which both
// cuts writes and avoids "ON CONFLICT DO UPDATE cannot affect row a second
// time". Anything enqueued after a purge or a prune is newer than it, and
// running purges and prunes first keeps it.
//
// Failures:
//   * a row Postgres refuses (bad input, a constraint: SQLSTATE classes 21,
//     22, 23, 54) fails its whole batch, so the batch is split in halves and
//     retried down to the one row, which alone is dropped and logged;
//   * a passing failure (an outage, a timeout, a missing column a migration
//     will add) keeps everything not yet written buffered, and the next try
//     waits longer each time (up to retryMaxMs); past maxBufferedRows the
//     oldest waiting rows are dropped;
//   * a missing table drops its rows and is asked about again after
//     missingTableRecheckMs, so applying the migration needs no restart.
// Each entry holds its event's time_us against the saved cursor (cursor.js)
// until it is written or dropped, so a restart replays whatever was waiting.
// An entry that holds no event (a later read-back round, accounts.js) taking
// the place of a waiting one that does keeps holding that one's event.
// A caller that must know its rows are written (a read-back, accounts.js)
// passes a tally (newTally) with each write and waits on whenWritten.
//
// Purges. A purge also notes, per DID, the order it was enqueued in
// (purgeMark/purgedSince), so a read-back can tell the account was purged
// again while it read. The database remembers a purged account that can come
// back when the purge deleted rows of it, and also when the purge dropped
// rows of it that were only waiting here (`remember`): either way its repo
// has records this app indexes.

import { createClient } from '@supabase/supabase-js';
import WebSocket from 'ws';
import { config } from './config.js';
import { logger } from './logger.js';
import { holdCursor, releaseCursor } from './cursor.js';

// Node 18 has no global WebSocket; recent supabase-js refuses to init without it
// (it's only needed for Realtime, which we don't use). Polyfill from `ws`.
if (typeof globalThis.WebSocket === 'undefined') {
  globalThis.WebSocket = WebSocket;
}

// All AppView tables live in the dedicated `trackerapp` Postgres schema, so
// default every query there: the registry's table names (trackerapp_*) then
// resolve to trackerapp.trackerapp_*. The schema must be in the project's API
// "Exposed schemas" list for PostgREST to accept these writes.
let supabase = null;
function client() {
  if (!supabase) {
    supabase = createClient(config.supabaseUrl, config.supabaseKey, {
      auth: { persistSession: false },
      db: { schema: 'trackerapp' },
    });
  }
  return supabase;
}
/** For tests: answer every query with `fake` (a supabase-js lookalike). */
export function _setClient(fake) {
  supabase = fake;
}
/** For tests: forget everything waiting, the backoff and the tables seen missing. */
export function _resetWriter() {
  buffers.clear();
  prunes.clear();
  purges.clear();
  lastPurge.clear();
  missing.clear();
  retryAt = 0;
  retryDelay = 0;
}

const NOTIFICATIONS = 'trackerapp_notifications';
const PURGE_RPC = 'trackerapp_purge_accounts';
const INACTIVE = 'trackerapp_inactive_accounts';

// table -> Map(key -> entry). entry = { op:'upsert'|'delete', conflictKey, row, uri, t, seq }
const buffers = new Map();
// reason_uri -> { keep: Set(key), t, seq }
const prunes = new Map();
// did -> { status, t, seq, remember }
const purges = new Map();
// did -> the seq of the last purge enqueued for it (bounded, oldest first)
const lastPurge = new Map();
// The order things were enqueued in. A failed flush puts its purges, prunes
// and rows back together, and only a purge or prune enqueued after a row may
// drop it (one enqueued before it already had its chance, and the row is newer).
let seq = 0;

let inFlight = null;
let retryAt = 0;
let retryDelay = 0;
let timer = null;

// Tables (and the purge function) seen missing: name -> when. Skipped until
// missingTableRecheckMs has passed, then tried again.
const missing = new Map();

const stats = { upserts: 0, deletes: 0, pruned: 0, purged: 0, errors: 0, skipped: 0, retries: 0, dropped: 0 };
export function getStats() {
  return { ...stats };
}
export function resetStats() {
  for (const k of Object.keys(stats)) stats[k] = 0;
}

function isMissing(name) {
  const since = missing.get(name);
  if (since == null) return false;
  if (Date.now() - since < config.missingTableRecheckMs) return true;
  missing.delete(name); // ask again
  return false;
}
function markMissing(name, what = 'Table') {
  if (!missing.has(name)) logger.warn(`${what} does not exist: skipping, asking again later`, { name, inMs: config.missingTableRecheckMs });
  missing.set(name, Date.now());
}

function bufferFor(table) {
  let b = buffers.get(table);
  if (!b) {
    b = new Map();
    buffers.set(table, b);
  }
  return b;
}

/** Everything waiting to be written. */
export function pendingCount() {
  let n = prunes.size + purges.size;
  for (const b of buffers.values()) n += b.size;
  return n;
}

/** Is a purge of `did` waiting (or being written)? */
export function hasPendingPurge(did) {
  return purges.has(did) || inFlightPurges.has(did);
}
const inFlightPurges = new Set();

/** Where the enqueue order stands now: pass it to purgedSince later. */
export function purgeMark() {
  return seq;
}

/** Has a purge of `did` been enqueued since `mark` (a purgeMark())? */
export function purgedSince(did, mark) {
  return (lastPurge.get(did) ?? -1) > mark;
}

/** A count of one caller's writes still waiting, and of any lost (not written, and not refused for its data). */
export function newTally() {
  return { waiting: 0, lost: 0 };
}

/**
 * `entry` takes the place of `had`, still waiting. If `entry` holds no event
 * (a later read-back round) and `had` does (a live write), `entry` holds
 * `had`'s until it is written: else a restart would not replay that event.
 */
function inherit(entry, had) {
  if (entry.t == null && had.t != null && !had.done && !entry.done) {
    entry.t = had.t;
    holdCursor(had.t);
  }
}

function put(table, key, entry) {
  const b = bufferFor(table);
  const had = b.get(key);
  if (had) {
    inherit(entry, had);
    finish([had]); // replaced by a newer write of the same row
  }
  b.set(key, entry);
}

function skip(tally) {
  stats.skipped++;
  if (tally) tally.lost++;
}

function counted(entry, tally) {
  if (tally) {
    entry.tally = tally;
    tally.waiting++;
  }
  return entry;
}

export function enqueueUpsert({ table, conflictKey, key, row, t = null, tally = null }) {
  if (isMissing(table)) return skip(tally);
  holdCursor(t);
  put(table, key, counted({ op: 'upsert', conflictKey, row, uri: row.uri, t, seq: ++seq }, tally));
  maybeFlush();
}

export function enqueueDelete({ table, uri, key = uri, t = null, tally = null }) {
  if (isMissing(table)) return skip(tally);
  holdCursor(t);
  // Keyed like the upsert of the same record, so the later of the two wins.
  put(table, key, counted({ op: 'delete', uri, t, seq: ++seq }, tally));
  maybeFlush();
}

/**
 * Remove the notifications derived from `reasonUri`, except `keep` (their
 * keys). Buffered notification upserts it would remove are dropped now.
 */
export function enqueuePrune({ reasonUri, keep = [], t = null }) {
  if (isMissing(NOTIFICATIONS)) {
    stats.skipped++;
    return;
  }
  const keepSet = new Set(keep);
  holdCursor(t);
  const had = prunes.get(reasonUri);
  if (had) finish([had]);
  prunes.set(reasonUri, { keep: keepSet, t, seq: ++seq });
  const b = buffers.get(NOTIFICATIONS);
  if (b) {
    for (const [k, e] of b) {
      if (e.op === 'upsert' && e.row?.reason_uri === reasonUri && !keepSet.has(k)) {
        b.delete(k);
        finish([e]);
      }
    }
  }
  maybeFlush();
}

const byAccount = (did) => (table, e) =>
  table === NOTIFICATIONS ? e.row?.actor_did === did : e.row?.did === did || (e.op === 'delete' && String(e.uri).startsWith(`at://${did}/`));

/**
 * Purge every row `did` wrote (its account is gone or inactive). `remember`:
 * keep the account on the list to read back even if no row of it is in the
 * database (its records were seen but not written yet).
 */
export function enqueuePurge({ did, status, t = null, remember = false }) {
  if (!did) return;
  holdCursor(t);
  const had = purges.get(did);
  if (had) finish([had]);
  const purge = { status: status || null, t, seq: ++seq, remember: !!remember || !!had?.remember };
  purges.set(did, purge);
  lastPurge.delete(did);
  lastPurge.set(did, purge.seq);
  if (lastPurge.size > config.accountStateMax) lastPurge.delete(lastPurge.keys().next().value);
  // Its buffered writes are older than the purge: drop them, and remember the
  // account (its repo has records this app indexes).
  const theirs = byAccount(did);
  for (const [table, b] of buffers) {
    for (const [k, e] of b) {
      if (theirs(table, e)) {
        b.delete(k);
        finish([e], { lost: true });
        if (e.op === 'upsert') purge.remember = true;
      }
    }
  }
  for (const [r, p] of prunes) {
    if (r.startsWith(`at://${did}/`)) {
      prunes.delete(r);
      finish([p]);
    }
  }
  maybeFlush();
}

/**
 * Make sure a purged account is remembered (a create of it arrived, or was
 * waiting on its handle, when the purge came). Rides the waiting purge when
 * there is one; else a purge again, which finds no rows (the account is
 * inactive, so nothing of it was written since) and records it.
 */
export function rememberPurge(did, status) {
  const p = purges.get(did);
  if (p) p.remember = true;
  else enqueuePurge({ did, status, remember: true });
}

function maybeFlush() {
  if (pendingCount() >= config.batchMaxRows) flush();
}

// ---- errors -------------------------------------------------------------------

function isMissingTable(error) {
  // A missing column ("column x of relation y does not exist") is not a
  // missing table: those rows wait for the migration.
  if (error?.code === '42703' || error?.code === 'PGRST204') return false;
  return error?.code === '42P01' || error?.code === 'PGRST205' || /Could not find the table|^relation .* does not exist/i.test(error?.message || '');
}
function isMissingFunction(error) {
  return error?.code === '42883' || error?.code === 'PGRST202' || /Could not find the function/i.test(error?.message || '');
}
/** A row Postgres refuses: bad input, a constraint, too big. Retrying won't help. */
function isDataError(error) {
  return /^(21|22|23|54)/.test(String(error?.code || ''));
}

// ---- the flush ----------------------------------------------------------------

/**
 * Write everything buffered. Returns the flush in progress if one is (so a
 * caller can await it); waits out a retry backoff unless `force`.
 */
export function flush({ force = false } = {}) {
  if (inFlight) return inFlight;
  if (pendingCount() === 0) return Promise.resolve();
  if (!force && Date.now() < retryAt) return Promise.resolve();
  inFlight = run()
    .catch((err) => {
      logger.error('Flush threw', { err: String(err?.stack || err) });
    })
    .finally(() => {
      inFlight = null;
      // If events piled up during the await, flush again.
      if (pendingCount() >= config.batchMaxRows && Date.now() >= retryAt) flush();
    });
  return inFlight;
}

/** Wait for the flush in progress, if any. */
export async function whenIdle() {
  if (inFlight) await inFlight;
}

class Passing extends Error {}

function chunk(arr, n) {
  const out = [];
  for (let i = 0; i < arr.length; i += n) out.push(arr.slice(i, i + n));
  return out;
}

// PostgREST puts `in` filter values in the URL, so deletes must be chunked
// small to stay under URI length limits (a big replay can buffer thousands).
// Upserts go in the POST body, so they can be larger.
const DELETE_CHUNK = 50;
const KEY_CHUNK = 25; // notification keys are longer than uris
const UPSERT_CHUNK = 500;
const PURGE_CHUNK = 100;

async function run() {
  // Snapshot and clear up front so new events accumulate cleanly.
  const snap = {
    purges: [...purges],
    prunes: [...prunes],
    tables: [...buffers].map(([table, b]) => [table, [...b]]),
  };
  purges.clear();
  prunes.clear();
  buffers.clear();
  for (const [did] of snap.purges) inFlightPurges.add(did);

  try {
    await writePurges(snap.purges);
    await writePrunes(snap.prunes);
    for (const [table, list] of snap.tables) await writeTable(table, list.map(([, e]) => e));
    retryDelay = 0;
    retryAt = 0;
  } catch (err) {
    if (!(err instanceof Passing)) logger.error('Flush threw', { err: String(err?.stack || err) });
    stats.retries++;
    retryDelay = Math.min(retryDelay ? retryDelay * 2 : config.batchFlushMs, config.retryMaxMs);
    retryAt = Date.now() + retryDelay;
    mergeBack(snap);
    logger.warn('Write failed; keeping the rows to try again', { err: err.message, inMs: retryDelay, waiting: pendingCount() });
  } finally {
    inFlightPurges.clear();
  }
}

/**
 * Written or dropped for good: let go of its cursor hold (once). `lost`: it
 * was dropped without being written (a purge after it, the buffer cap, a
 * missing table), as against written, replaced by a newer write of the same
 * row, or refused for its data.
 */
function finish(items, { lost = false } = {}) {
  for (const e of items) {
    if (!e || e.done) continue;
    e.done = true;
    releaseCursor(e.t);
    if (e.tally) {
      e.tally.waiting--;
      if (lost) e.tally.lost++;
    }
  }
}

/** Put what a failed flush didn't finish back, unless something newer replaced it. */
function mergeBack(snap) {
  for (const [did, p] of snap.purges) {
    if (p.done) continue;
    const newer = purges.get(did);
    if (newer) {
      if (p.remember) newer.remember = true;
      finish([p]);
    } else purges.set(did, p);
  }
  for (const [r, p] of snap.prunes) {
    if (p.done) continue;
    if (prunes.has(r)) finish([p]);
    else prunes.set(r, p);
  }
  for (const [table, entries] of snap.tables) {
    // The entries put back go first (they are older), then what came in
    // during the flush.
    const fresh = buffers.get(table) || new Map();
    const b = new Map();
    for (const [k, e] of entries) {
      if (e.done) continue;
      // Dropped only by a purge or prune enqueued after it: one put back from
      // the same flush came first, and this row (an account active again, a
      // like given again) is the newer word.
      const purge = e.op === 'upsert' ? purges.get(table === NOTIFICATIONS ? e.row?.actor_did : e.row?.did) : null;
      const prune = table === NOTIFICATIONS && e.op === 'upsert' ? prunes.get(e.row?.reason_uri) : null;
      const purged = !!purge && purge.seq > e.seq;
      const pruned = !!prune && prune.seq > e.seq && !prune.keep.has(k);
      if (purged) {
        purge.remember = true; // it never reached the database: remember the account
        finish([e], { lost: true });
      } else if (fresh.has(k)) {
        inherit(fresh.get(k), e);
        finish([e]);
      } else if (pruned) finish([e]);
      else b.set(k, e);
    }
    for (const [k, e] of fresh) b.set(k, e);
    buffers.set(table, b);
  }
  // Past the cap, drop the oldest waiting rows (the ones put back, first in
  // each table).
  let over = pendingCount() - config.maxBufferedRows;
  if (over > 0) {
    const n = over;
    for (const b of buffers.values()) {
      for (const [k, e] of b) {
        if (over <= 0) break;
        b.delete(k);
        finish([e], { lost: true });
        over--;
      }
    }
    stats.dropped += n - over;
    logger.error('Buffer full: dropped the oldest waiting rows', { dropped: n - over, max: config.maxBufferedRows });
  }
}

async function writePurges(list) {
  const todo = list.map(([did, p]) => ({ did, p }));
  if (!todo.length) return;
  if (config.dryRun) {
    logger.info('[dry-run] would purge accounts', { count: todo.length });
    return finish(todo.map((x) => x.p));
  }
  if (isMissing(PURGE_RPC)) {
    stats.skipped += todo.length;
    return finish(todo.map((x) => x.p));
  }
  for (const part of chunk(todo, PURGE_CHUNK)) {
    const { data, error } = await client().rpc(PURGE_RPC, {
      p_dids: part.map((x) => x.did),
      p_statuses: part.map((x) => x.p.status),
      p_remember: part.map((x) => !!x.p.remember),
    });
    if (error && isMissingFunction(error)) {
      markMissing(PURGE_RPC, 'Function (apply sql/025)');
      stats.skipped += todo.filter((x) => !x.p.done).length;
      return finish(todo.map((x) => x.p));
    }
    if (error && !isDataError(error)) throw new Passing(`purge: ${error.message || error.code || 'failed'}`);
    if (error) {
      stats.errors++;
      logger.error('Purge refused', { count: part.length, err: error.message, code: error.code });
    } else {
      // Before finish: a passing failure tries the whole part again.
      await keepInactiveStatus(part);
      stats.purged += part.length;
      logger.info('Purged inactive accounts', { asked: part.length, hadRows: data });
    }
    finish(part.map((x) => x.p));
  }
}

/**
 * The remembered row says the account's latest purge status. sql/025's purge
 * sets it only when it deleted rows (or was told to remember the account), so
 * a deactivated account taken down or suspended later, with nothing left to
 * delete, would keep reading 'deactivated'; the sweep (accounts.js), which
 * asks only about deactivated accounts at their own PDS, would then read it
 * back once that PDS says active, undoing a takedown made elsewhere. So every
 * purge also sets the status on a row already there. purged_at stays as it
 * is: a read-back clears the row only as it read it.
 */
async function keepInactiveStatus(part) {
  if (isMissing(INACTIVE)) return;
  const byStatus = new Map();
  for (const { did, p } of part) {
    if (!p.status || p.status === 'deleted') continue; // a deleted account's row is gone
    if (!byStatus.has(p.status)) byStatus.set(p.status, []);
    byStatus.get(p.status).push(did);
  }
  for (const [status, dids] of byStatus) {
    for (const some of chunk(dids, DELETE_CHUNK)) {
      const { error } = await client().from(INACTIVE).update({ status }).in('did', some).neq('status', status);
      if (!error) continue;
      if (isMissingTable(error)) return markMissing(INACTIVE);
      if (!isDataError(error)) throw new Passing(`inactive status: ${error.message || error.code || 'failed'}`);
      stats.errors++;
      logger.error('Inactive status refused', { count: some.length, status, err: error.message, code: error.code });
    }
  }
}

async function writePrunes(list) {
  if (!list.length) return;
  if (config.dryRun || isMissing(NOTIFICATIONS)) {
    if (config.dryRun) logger.info('[dry-run] would prune notifications', { count: list.length });
    return finish(list.map(([, p]) => p));
  }
  for (const part of chunk(list, DELETE_CHUNK)) {
    const keepOf = new Map(part);
    const { data, error } = await client().from(NOTIFICATIONS).select('key,reason_uri').in('reason_uri', part.map(([r]) => r));
    if (error && isMissingTable(error)) {
      markMissing(NOTIFICATIONS);
      return finish(list.map(([, p]) => p));
    }
    if (error) throw new Passing(`prune read: ${error.message || error.code || 'failed'}`);
    const stale = (data || []).filter((n) => !keepOf.get(n.reason_uri)?.keep.has(n.key)).map((n) => n.key);
    for (const keys of chunk(stale, KEY_CHUNK)) {
      const res = await client().from(NOTIFICATIONS).delete().in('key', keys);
      if (res.error && !isDataError(res.error)) throw new Passing(`prune: ${res.error.message || res.error.code || 'failed'}`);
      if (res.error) stats.errors++;
      else stats.pruned += keys.length;
    }
    finish(part.map(([, p]) => p));
  }
}

/**
 * Send a queue of parts with `send(part)`; a part refused for its data is
 * split in halves until the bad row is alone, then dropped. Returns false
 * when the table turned out to be missing.
 */
async function sendSplitting(table, parts, send, what) {
  const queue = [...parts];
  while (queue.length) {
    const part = queue.shift();
    if (part.every((e) => e.done)) continue;
    const { error } = await send(part);
    if (!error) {
      stats[what === 'delete' ? 'deletes' : 'upserts'] += part.length;
      finish(part);
    } else if (isMissingTable(error)) {
      markMissing(table);
      return false;
    } else if (isDataError(error)) {
      if (part.length > 1) queue.unshift(part.slice(0, part.length >> 1), part.slice(part.length >> 1));
      else {
        stats.errors++;
        logger.error(`${what === 'delete' ? 'Delete' : 'Row'} refused; dropped`, { table, uri: part[0].uri, err: error.message, code: error.code });
        finish(part);
      }
    } else throw new Passing(`${table} ${what}: ${error.message || error.code || 'failed'}`);
  }
  return true;
}

/** Write one table's entries: deletes, then upserts by conflict key. */
async function writeTable(table, entries) {
  const deletes = entries.filter((e) => e.op === 'delete');
  const upserts = entries.filter((e) => e.op === 'upsert');

  if (config.dryRun) {
    logger.info('[dry-run] would write', { table, upserts: upserts.length, deletes: deletes.length });
    stats.upserts += upserts.length;
    stats.deletes += deletes.length;
    return finish(entries);
  }

  const gone = () => {
    stats.skipped += entries.filter((e) => !e.done).length;
    finish(entries, { lost: true });
  };
  // Deletes, chunked (the uris go in the URL).
  const del = (part) => client().from(table).delete().in('uri', part.map((e) => e.uri));
  if (!(await sendSplitting(table, chunk(deletes, DELETE_CHUNK), del, 'delete'))) return gone();

  // Upserts, grouped by conflict key and by the columns the rows name
  // (normally one group per table). supabase-js names the union of a batch's
  // columns, and PostgREST writes NULL for a column a row leaves out, so a row
  // that sets `indexed_at` (a read-back, ingest.js) in the batch of rows that
  // leave it to the DEFAULT would null theirs.
  const groups = new Map();
  for (const e of upserts) {
    const g = `${e.conflictKey}|${Object.keys(e.row).sort().join(',')}`;
    if (!groups.has(g)) groups.set(g, { conflictKey: e.conflictKey, rows: [] });
    groups.get(g).rows.push(e);
  }
  for (const { conflictKey, rows } of groups.values()) {
    const up = (part) => client().from(table).upsert(part.map((e) => e.row), { onConflict: conflictKey, ignoreDuplicates: false });
    if (!(await sendSplitting(table, chunk(rows, UPSERT_CHUNK), up, 'upsert'))) return gone();
  }
}

// ---- handles ------------------------------------------------------------------

/** Update rows for a DID to a freshly-resolved handle (only where it differs). */
export async function backfillHandle(table, did, handle, column = 'handle', didColumn = 'did') {
  if (config.dryRun || isMissing(table)) return;
  try {
    const { error } = await client().from(table).update({ [column]: handle }).eq(didColumn, did).neq(column, handle);
    if (error && !isMissingTable(error)) {
      logger.debug('Handle backfill failed', { table, did, err: error.message });
    }
  } catch (err) {
    logger.debug('Handle backfill threw', { table, did, err });
  }
}

/** The notifications an account caused carry its handle too. */
export function backfillActorHandle(did, handle) {
  return backfillHandle(NOTIFICATIONS, did, handle, 'actor_handle', 'actor_did');
}

/** Read rows (accounts.js asks which DIDs were purged and can come back). */
export async function selectIn(table, column, values, columns = column) {
  if (!values.length) return { data: [], error: null };
  if (isMissing(table)) return { data: [], error: null };
  const res = await client().from(table).select(columns).in(column, values);
  if (res.error && isMissingTable(res.error)) {
    markMissing(table);
    return { data: [], error: null };
  }
  return res;
}

/**
 * One page of a table in `column` order (accounts.js sweeps the remembered
 * accounts): the rows equal to every column of `match`, after `after` (null:
 * from the start), at most `limit`.
 */
export async function selectPage(table, columns, { column, match = {}, after = null, limit }) {
  if (isMissing(table)) return { data: [], error: null };
  let q = client().from(table).select(columns);
  for (const [c, v] of Object.entries(match)) q = q.eq(c, v);
  if (after != null) q = q.gt(column, after);
  const res = await q.order(column, { ascending: true }).limit(limit);
  if (res.error && isMissingTable(res.error)) {
    markMissing(table);
    return { data: [], error: null };
  }
  return res;
}

/** Delete rows by one column. */
export async function deleteIn(table, column, values) {
  if (!values.length || config.dryRun) return { error: null };
  return client().from(table).delete().in(column, values);
}

/** Delete the rows equal to every column of `match` (accounts.js clears a re-read account's row only as it read it). */
export async function deleteMatch(table, match) {
  if (config.dryRun) return { error: null, dryRun: true };
  let q = client().from(table).delete();
  for (const [column, value] of Object.entries(match)) q = q.eq(column, value);
  return q;
}

/**
 * Wait until every write counted in `tally` is written, replaced or refused
 * (flushing as the backoff allows). True when all were, none lost; false when
 * one was lost or `timeoutMs` ran out first.
 */
export async function whenWritten(tally, { timeoutMs = config.readBackWriteWaitMs } = {}) {
  const until = Date.now() + timeoutMs;
  while (tally.waiting > 0 && Date.now() < until) {
    await flush();
    if (tally.waiting > 0) await new Promise((r) => setTimeout(r, Math.max(1, Math.min(config.batchFlushMs, until - Date.now()))));
  }
  return tally.waiting === 0 && tally.lost === 0;
}

// ---- lifecycle ----------------------------------------------------------------

export function startWriter() {
  if (timer) return;
  timer = setInterval(() => flush(), config.batchFlushMs);
  if (timer.unref) timer.unref();
}

/** Stop the timer and write what is left: waits for the flush in progress, then tries again. */
export async function stopWriter({ deadlineMs = 10000 } = {}) {
  if (timer) clearInterval(timer);
  timer = null;
  const until = Date.now() + deadlineMs;
  while (Date.now() < until) {
    await whenIdle();
    const before = pendingCount();
    if (before === 0) return;
    await flush({ force: true });
    if (pendingCount() >= before) break; // no progress (a passing failure): leave it for the replay
  }
  if (pendingCount()) logger.warn('Stopping with rows unwritten; the saved cursor replays them', { waiting: pendingCount() });
}
