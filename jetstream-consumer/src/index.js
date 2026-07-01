// index.js
// Entrypoint: wires the firehose -> router -> batch writer, plus background
// handle resolution, cursor persistence, stats, and graceful shutdown.

import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { BY_NSID, WANTED_COLLECTIONS, ALL_TABLES } from './collections.js';
import { recordCursor, flushCursor } from './cursor.js';
import { buildRow, makeUri } from './mapper.js';
import { enqueueUpsert, enqueueDelete, startWriter, stopWriter, getStats, resetStats } from './db.js';
import { resolveHandle, onIdentity, isTracked } from './resolver.js';
import { connectJetstream } from './jetstream.js';

assertConfig();

// --- delete de-dup (the firehose replays deletes on reconnect) ---------------
const recentDeletes = new Map(); // uri -> ts
function isDuplicateDelete(uri) {
  const now = Date.now();
  const last = recentDeletes.get(uri);
  if (last && now - last < config.deleteDedupWindowMs) return true;
  recentDeletes.set(uri, now);
  if (recentDeletes.size > config.deleteCacheMax) {
    for (const [u, ts] of recentDeletes) {
      if (now - ts > config.deleteDedupWindowMs) recentDeletes.delete(u);
    }
  }
  return false;
}

// --- counters ----------------------------------------------------------------
let received = 0;
let matched = 0;

// --- event router ------------------------------------------------------------
async function onEvent(event) {
  received++;
  if (event.time_us) recordCursor(event.time_us);

  if (event.kind === 'identity') {
    const did = event.identity?.did;
    const handle = event.identity?.handle;
    if (did && handle && isTracked(did)) await onIdentity(did, handle);
    return;
  }

  if (event.kind !== 'commit') return;

  const def = BY_NSID.get(event.commit.collection);
  if (!def) return;

  const { operation, rkey, record } = event.commit;
  const { did } = event;

  if (operation === 'delete') {
    const uri = makeUri(did, def.nsid, rkey);
    if (isDuplicateDelete(uri)) return;
    matched++;
    enqueueDelete({ table: def.table, uri });
    logger.debug('Delete', { collection: def.nsid, uri });
    return;
  }

  // create / update — resolve the handle BEFORE saving so the row lands correct.
  if (def.filter && !def.filter(record)) return;
  matched++;
  const handle = await resolveHandle(did, def.table);
  enqueueUpsert(buildRow(def, event, handle));
  logger.debug('Upsert queued', { collection: def.nsid, op: operation, did, handle });

  // Derived notifications (challenge invites/joins, comment replies). Each
  // notify() returns ready-to-upsert rows for trackerapp_notifications, keyed by
  // a synthetic `key`. Self-notifications (recipient === author) are skipped.
  if (def.notify) {
    const uri = makeUri(did, def.nsid, rkey);
    for (const n of def.notify({ record, did, handle, uri })) {
      if (n && n.recipient_did && n.recipient_did !== did) {
        enqueueUpsert({ table: 'trackerapp_notifications', conflictKey: 'key', key: n.key, row: n });
      }
    }
  }
}

// --- stats -------------------------------------------------------------------
let statsTimer = null;
let lastStats = Date.now();
function logStats() {
  const elapsed = (Date.now() - lastStats) / 1000;
  const s = getStats();
  const mem = (process.memoryUsage().heapUsed / 1024 / 1024).toFixed(1);
  logger.info('stats', {
    window_s: elapsed.toFixed(0),
    received,
    matched,
    rps: (received / elapsed).toFixed(1),
    upserts: s.upserts,
    deletes: s.deletes,
    errors: s.errors,
    skipped: s.skipped,
    mem_mb: mem,
  });
  received = 0;
  matched = 0;
  resetStats();
  lastStats = Date.now();
}

// --- start -------------------------------------------------------------------
logger.info('Starting Tracker Jetstream consumer', {
  collections: WANTED_COLLECTIONS.length,
  tables: ALL_TABLES.length,
  dryRun: config.dryRun,
  logLevel: logger.level,
});

startWriter();
const stream = connectJetstream({ onEvent });

if (config.statsIntervalMs > 0) {
  statsTimer = setInterval(logStats, config.statsIntervalMs);
  if (statsTimer.unref) statsTimer.unref();
}

// --- graceful shutdown -------------------------------------------------------
let shuttingDown = false;
async function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info('Shutting down', { signal });
  if (statsTimer) clearInterval(statsTimer);
  stream.close();
  await stopWriter(); // flushes remaining rows
  flushCursor();
  logger.info('Shutdown complete');
  process.exit(0);
}
process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('uncaughtException', (err) => logger.error('uncaughtException', { err }));
process.on('unhandledRejection', (err) => logger.error('unhandledRejection', { err }));
