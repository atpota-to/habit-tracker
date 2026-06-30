// db.js
// Supabase client + a small batch writer.
//
// Matched records are buffered per-table and flushed on a timer or when the
// buffer fills. Within a flush, entries are de-duplicated by their conflict key
// (last write wins) — this both reduces writes and avoids Postgres's
// "ON CONFLICT DO UPDATE cannot affect row a second time" error when the same
// uri shows up twice in one batch (e.g. rapid like/unlike).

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

// table -> Map(key -> entry). entry = { op:'upsert'|'delete', conflictKey, row, uri }
const buffers = new Map();
let buffered = 0;
let flushing = false;
let timer = null;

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
    b = new Map();
    buffers.set(table, b);
  }
  return b;
}

export function enqueueUpsert({ table, conflictKey, key, row }) {
  if (missingTables.has(table)) {
    stats.skipped++;
    return;
  }
  bufferFor(table).set(key, { op: 'upsert', conflictKey, row, uri: row.uri });
  buffered++;
  maybeFlush();
}

export function enqueueDelete({ table, uri }) {
  if (missingTables.has(table)) {
    stats.skipped++;
    return;
  }
  // Keyed by uri so a delete supersedes a buffered upsert of the same record.
  bufferFor(table).set(uri, { op: 'delete', uri });
  buffered++;
  maybeFlush();
}

function maybeFlush() {
  if (buffered >= config.batchMaxRows) flush();
}

function isMissingTable(error) {
  return error?.code === '42P01' || /Could not find the table|does not exist/i.test(error?.message || '');
}

export async function flush() {
  if (flushing || buffered === 0) return;
  flushing = true;

  // Snapshot and clear buffers up front so new events accumulate cleanly.
  const snapshot = [...buffers.entries()];
  buffers.clear();
  buffered = 0;

  try {
    for (const [table, entries] of snapshot) {
      await flushTable(table, [...entries.values()]);
    }
  } finally {
    flushing = false;
    // If events piled up during the await, flush again.
    if (buffered >= config.batchMaxRows) flush();
  }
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

async function flushTable(table, entries) {
  const deletes = entries.filter((e) => e.op === 'delete').map((e) => e.uri);
  const upserts = entries.filter((e) => e.op === 'upsert');

  // Group upserts by conflict key (normally just one group per table).
  const groups = new Map();
  for (const e of upserts) {
    if (!groups.has(e.conflictKey)) groups.set(e.conflictKey, []);
    groups.get(e.conflictKey).push(e.row);
  }

  if (config.dryRun) {
    logger.info('[dry-run] would write', { table, upserts: upserts.length, deletes: deletes.length });
    stats.upserts += upserts.length;
    stats.deletes += deletes.length;
    return;
  }

  for (const [conflictKey, rows] of groups) {
    for (const part of chunk(rows, UPSERT_CHUNK)) {
      const { error } = await supabase.from(table).upsert(part, { onConflict: conflictKey, ignoreDuplicates: false });
      if (error) {
        if (isMissingTable(error)) {
          if (!missingTables.has(table)) {
            missingTables.add(table);
            logger.warn('Table does not exist — skipping until it is created', { table });
          }
          stats.skipped += part.length;
        } else {
          stats.errors++;
          logger.error('Upsert failed', { table, count: part.length, err: error.message, code: error.code });
        }
      } else {
        stats.upserts += part.length;
        logger.debug('Upserted', { table, count: part.length });
      }
    }
  }

  for (const part of chunk(deletes, DELETE_CHUNK)) {
    const { error } = await supabase.from(table).delete().in('uri', part);
    if (error) {
      if (isMissingTable(error)) {
        missingTables.add(table);
      } else {
        stats.errors++;
        logger.error('Delete failed', { table, count: part.length, err: error.message, code: error.code });
      }
    } else {
      stats.deletes += part.length;
      logger.debug('Deleted', { table, count: part.length });
    }
  }
}

/** Update rows for a DID to a freshly-resolved handle (only where it differs). */
export async function backfillHandle(table, did, handle) {
  if (config.dryRun || missingTables.has(table)) return;
  try {
    const { error } = await supabase.from(table).update({ handle }).eq('did', did).neq('handle', handle);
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
