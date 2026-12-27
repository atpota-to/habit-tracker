// db.js
// Supabase client + a small batch writer.
//
// Matched records are buffered per-table and flushed on a timer or when the
// buffer fills. Within a flush, entries are de-duplicated by their conflict key
// (last write wins) — this both reduces writes and avoids Postgres's
// "ON CONFLICT DO UPDATE cannot affect row a second time" error when the same
// uri shows up twice in one batch (e.g. rapid like/unlike). Deletes go before
// upserts, so a record deleted and made again in one batch is there after it.

import { createClient } from '@supabase/supabase-js';
import WebSocket from 'ws';
import { config } from './config.js';
import { logger } from './logger.js';

// Node 18 has no global WebSocket; recent supabase-js refuses to init without it
// (it's only needed for Realtime, which we don't use). Polyfill from `ws`.
if (typeof globalThis.WebSocket === 'undefined') {
  globalThis.WebSocket = WebSocket;
}

// All AppView tables live in the dedicated `trackerapp` Postgres schema, so
// default every query there — the registry's table names (trackerapp_*) then
// resolve to trackerapp.trackerapp_*. The schema must be in the project's API
// "Exposed schemas" list for PostgREST to accept these writes.
const supabase = createClient(config.supabaseUrl, config.supabaseKey, {
  auth: { persistSession: false },
  db: { schema: 'trackerapp' },
});

// What is waiting to be written, by table: deletes (uri -> the column that holds
// it) go first, then upserts (key -> { conflictKey, row, about }). `keys` finds a
// record's upserts by its uri where they are kept under another key.
const buffers = new Map();
let queued = 0; // everything ever queued, and how much of it is written
let written = 0;
let taken = 0;
let writing = null;
let timer = null;

// Accounts whose commits are not to be written, and since when: the ones away
// from their host, and the ones just deleted (accounts.js). Deletes still go.
const dropped = new Map();
export const drop = (did, at = Date.now()) => {
  if (!dropped.has(did)) dropped.set(did, at);
};
export const undrop = (did) => dropped.delete(did);
export const isDropped = (did) => dropped.has(did);
export const droppedSince = () => [...dropped];

const AWAY = 'trackerapp_away_accounts';
const ANSWER_MS = 40_000; // the functions stop themselves at 25 s

// Tables that don't exist yet: warn once, then silently skip.
const missingTables = new Set();

const stats = { upserts: 0, deletes: 0, errors: 0, skipped: 0 };
export function getStats() {
  return { ...stats };
}
export function resetStats() {
  stats.upserts = stats.deletes = stats.errors = stats.skipped = 0;
}

function bufferFor(table) {
  let b = buffers.get(table);
  if (!b) {
    b = { deletes: new Map(), upserts: new Map(), keys: new Map() };
    buffers.set(table, b);
  }
  return b;
}

export function enqueueUpsert({ table, conflictKey, key, row }) {
  if (dropped.size && dropped.has(row.did ?? row.actor_did)) return;
  if (missingTables.has(table)) {
    stats.skipped++;
    return;
  }
  const b = bufferFor(table);
  const about = row.uri ?? row.reason_uri;
  b.upserts.set(key, { conflictKey, row, about });
  if (key !== about) b.keys.set(about, [...(b.keys.get(about) ?? []), key]);
  queued++;
  maybeFlush();
}

/** `column` 'reason_uri' for the notifications a record caused. */
export function enqueueDelete({ table, uri, column = 'uri' }) {
  if (missingTables.has(table)) {
    stats.skipped++;
    return;
  }
  const b = bufferFor(table);
  // A delete supersedes the upserts waiting for the same record.
  for (const key of [uri, ...(b.keys.get(uri) ?? [])]) {
    if (b.upserts.get(key)?.about === uri) b.upserts.delete(key);
  }
  b.keys.delete(uri);
  b.deletes.set(uri, column);
  queued++;
  maybeFlush();
}

function maybeFlush() {
  if (queued - taken >= config.batchMaxRows && !writing) flush();
}

// By its code: a message can quote what a stranger wrote in a record.
function isMissingTable(error) {
  return error?.code === '42P01' || error?.code === 'PGRST205';
}

/** Resolves once everything queued before the call has been sent, whoever sends it. */
export async function flush() {
  const upTo = queued;
  while (written < upTo) {
    writing ??= writeAll().finally(() => {
      writing = null;
      maybeFlush(); // events piled up meanwhile
    });
    await writing;
  }
}

async function writeAll() {
  // Snapshot and clear buffers up front so new events accumulate cleanly.
  const snapshot = [...buffers.entries()];
  buffers.clear();
  taken = queued;
  const upTo = queued;
  for (const [table, waiting] of snapshot) {
    try {
      await flushTable(table, waiting);
    } catch (err) {
      stats.errors++;
      logger.error('Write threw', { table, err });
    }
  }
  written = upTo;
}

// PostgREST puts `in` filter values in the URL, so deletes must be chunked
// small to stay under URI length limits (a big replay can buffer thousands).
// Upserts go in the POST body, so they can be larger.
const DELETE_CHUNK = 50;
const UPSERT_CHUNK = 500;

function chunk(arr, n) {
  const out = [];
  for (let i = 0; i < arr.length; i += n) out.push(arr.slice(i, i + n));
  return out;
}

// What one record did: a date that is none, an address too long for its index or
// for the request's, a value nested too deep to be sent.
const isOnesFault = ({ error, status }) => Boolean(error) && (/^(2[23]|54)/.test(error.code || '') || /^RangeError/.test(error.message || '') || status === 413 || status === 414);

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
// No answer, one of what stands before the database, or a key it doesn't take (any more).
const isAway = (status) => !status || status === 401 || status === 429 || status > 500;
const isPassing = (result) => Boolean(result.error) && !isOnesFault(result) && (result.status === 500 || isAway(result.status));

async function send(ask) {
  try {
    return await ask();
  } catch (err) {
    return { error: { message: String(err) } }; // an older client throws it
  }
}

/** Whether the database answers at all: one small read, whatever it says. */
async function isThere() {
  const { status } = await send(() => supabase.from(AWAY).select('did').limit(1).abortSignal(AbortSignal.timeout(ANSWER_MS)));
  return !isAway(status);
}

// A write the database didn't take is sent again: the second host's copy of an
// event no longer writes it a second time (order.js). While it answers nothing
// else either, this waits, and the cursor and the sockets with it (cursor.js,
// pressure.js): nothing that came meanwhile is lost, a delete above all. What
// it goes on refusing while it answers other things is this write's own matter.
async function patiently(ask) {
  for (let answers = false; ; ) {
    let result = await send(ask);
    for (const ms of config.writeRetryMs) {
      if (!isPassing(result)) return result;
      logger.debug('Database away; trying again', { err: result.error.message, inMs: ms });
      await wait(ms);
      result = await send(ask);
    }
    if (answers || !isPassing(result) || !isAway(result.status)) return result;
    answers = await isThere();
    if (answers) continue; // it may have come back just now
    logger.warn('The database is away; writing waits for it', { err: result.error.message });
    do await wait(config.writeAwayMs);
    while (!(await isThere()));
    logger.info('The database is back');
  }
}

async function writeRows(table, conflictKey, rows) {
  const result = await patiently(() => supabase.from(table).upsert(rows, { onConflict: conflictKey, ignoreDuplicates: false }));
  const { error } = result;
  if (!error) {
    stats.upserts += rows.length;
    logger.debug('Upserted', { table, count: rows.length });
  } else if (isMissingTable(error)) {
    if (!missingTables.has(table)) {
      missingTables.add(table);
      logger.warn('Table does not exist — skipping until it is created', { table });
    }
    stats.skipped += rows.length;
  } else if (rows.length > 1 && isOnesFault(result)) {
    // One record is refused: the others, which may be other people's, are
    // written without it.
    const half = rows.length >> 1;
    await writeRows(table, conflictKey, rows.slice(0, half));
    await writeRows(table, conflictKey, rows.slice(half));
  } else {
    stats.errors++;
    logger.error('Upsert failed', { table, count: rows.length, err: error.message, code: error.code });
  }
}

async function deleteRows(table, column, uris) {
  const result = await patiently(() => supabase.from(table).delete().in(column, uris));
  const { error } = result;
  if (!error) {
    stats.deletes += uris.length;
    logger.debug('Deleted', { table, count: uris.length });
  } else if (isMissingTable(error)) {
    missingTables.add(table);
  } else if (uris.length > 1 && isOnesFault(result)) {
    const half = uris.length >> 1;
    await deleteRows(table, column, uris.slice(0, half));
    await deleteRows(table, column, uris.slice(half));
  } else {
    stats.errors++;
    logger.error('Delete failed', { table, count: uris.length, err: error.message, code: error.code });
  }
}

async function flushTable(table, waiting) {
  if (config.dryRun) {
    logger.info('[dry-run] would write', { table, upserts: waiting.upserts.size, deletes: waiting.deletes.size });
    stats.upserts += waiting.upserts.size;
    stats.deletes += waiting.deletes.size;
    return;
  }

  const columns = new Map();
  for (const [uri, column] of waiting.deletes) columns.set(column, [...(columns.get(column) ?? []), uri]);
  for (const [column, uris] of columns) {
    for (const part of chunk(uris, DELETE_CHUNK)) await deleteRows(table, column, part);
  }

  // Group upserts by conflict key (normally just one group per table).
  const groups = new Map();
  for (const { conflictKey, row } of waiting.upserts.values()) {
    if (!groups.has(conflictKey)) groups.set(conflictKey, []);
    groups.get(conflictKey).push(row);
  }
  for (const [conflictKey, rows] of groups) {
    for (const part of chunk(rows, UPSERT_CHUNK)) await writeRows(table, conflictKey, part);
  }
}

// --- accounts (sql/028_account_deletion.sql) ---------------------------------

/** The answer, or a throw: a question the database didn't answer isn't a no. */
async function asked(request) {
  const { data, error } = await request.abortSignal(AbortSignal.timeout(ANSWER_MS));
  if (error) throw Object.assign(new Error(error.message || error.code || 'the database did not answer'), { missing: isMissingTable(error) });
  return data;
}

let told = false;
/** Before sql/028 there is nothing to ask: said once, and nobody is away. */
const orNone = (none) => (err) => {
  if (!err.missing) throw err;
  if (!told) logger.warn('sql/028_account_deletion.sql is not applied: accounts that leave their host go unheard');
  told = true;
  return none;
};

/** Which of these accounts we hold anything of. Nearly always none: one read. */
export async function whichWeHold(dids) {
  const rows = await asked(supabase.from('trackerapp_account_dids').select('did').in('did', dids).limit(1)).catch(orNone([]));
  if (!rows.length || dids.length === 1) return rows.length ? dids : [];
  const half = dids.length >> 1;
  return [...(await whichWeHold(dids.slice(0, half))), ...(await whichWeHold(dids.slice(half)))];
}

/** The accounts away from their host, every one: `[{ did, said, since }]`. */
export async function readAway() {
  const all = [];
  for (;;) {
    const after = all.at(-1)?.did ?? '';
    const page = await asked(supabase.from(AWAY).select('did, said, since').gt('did', after).order('did').limit(1000)).catch(orNone([]));
    if (!page.length) return all;
    all.push(...page);
  }
}

/** The accounts we hold something of, after one, in order. */
export const nextDids = (after) => asked(supabase.rpc('trackerapp_next_dids', { p_after: after, p_limit: 500 }));

/** The account is back, and its records read. */
export async function forgetAway(did) {
  if (config.dryRun) logger.info('[dry-run] would forget that an account was away', { did });
  else await asked(supabase.from(AWAY).delete().eq('did', did));
}

/** The account is active, whatever becomes of its reading: the days it was away begin again. */
export async function sawActive(did, at) {
  if (config.dryRun) logger.info('[dry-run] would begin the days again', { did });
  else await asked(supabase.from(AWAY).update({ since: new Date(at).toISOString() }).eq('did', did));
}

/** Runs one of 028's functions that write; null in a dry run. */
export async function run(name, args = {}) {
  if (!config.dryRun) return asked(supabase.rpc(name, args));
  logger.info('[dry-run] would run', { name, ...args });
  return null;
}

// --- Bluesky follows and blocks (sql/032_bluesky_graph.sql) -------------------

const GRAPH = 'trackerapp_graph_settings';
const GRAPH_COLUMNS = 'did, follows, blocks, follows_read_at, blocks_read_at';

/** What an account says of them, or null. */
export const readGraph = async (did) => (await asked(supabase.from(GRAPH).select(GRAPH_COLUMNS).eq('did', did).limit(1)))[0] ?? null;

/** Every account that counts either, or did until just now. */
export async function readGraphs() {
  const all = [];
  for (;;) {
    const after = all.at(-1)?.did ?? '';
    const page = await asked(
      supabase.from(GRAPH).select(GRAPH_COLUMNS).gt('did', after)
        .or('follows.is.true,blocks.is.true,follows_read_at.not.is.null,blocks_read_at.not.is.null')
        .order('did').limit(1000),
    );
    if (!page.length) return all;
    all.push(...page);
  }
}

/** Whether the index has a record. */
export const isIndexed = async (table, uri) => (await asked(supabase.from(table).select('uri').eq('uri', uri).limit(1))).length > 0;

/** Update rows for a DID to a freshly-resolved handle (only where it differs). */
export async function backfillHandle(table, did, handle) {
  if (config.dryRun || missingTables.has(table)) return;
  const [who, name] = table === 'trackerapp_notifications' ? ['actor_did', 'actor_handle'] : ['did', 'handle'];
  try {
    const { error } = await supabase.from(table).update({ [name]: handle }).eq(who, did).neq(name, handle);
    if (error && !isMissingTable(error)) {
      logger.debug('Handle backfill failed', { table, did, err: error.message });
    }
  } catch (err) {
    logger.debug('Handle backfill threw', { table, did, err });
  }
}

export function startWriter() {
  if (timer) return;
  timer = setInterval(flush, config.batchFlushMs);
  if (timer.unref) timer.unref();
}

export async function stopWriter() {
  if (timer) clearInterval(timer);
  timer = null;
  await flush();
}
