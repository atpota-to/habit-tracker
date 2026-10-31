// index.js
// Entrypoint: wires the firehose -> router -> batch writer, plus handle
// resolution, account events, cursor persistence, stats, and graceful shutdown.

import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { BY_NSID, WANTED_COLLECTIONS, ALL_TABLES } from './collections.js';
import { recordCursor, flushCursor, holdCursor, releaseCursor } from './cursor.js';
import { startWriter, stopWriter, getStats, resetStats } from './db.js';
import { ingestCommit } from './ingest.js';
import { onIdentity, isTracked } from './resolver.js';
import { onAccount, startAccounts, stopAccounts } from './accounts.js';
import { connectJetstream } from './jetstream.js';

assertConfig();

// --- counters ----------------------------------------------------------------
let received = 0;
let matched = 0;

// --- event router ------------------------------------------------------------
// Each event holds its time_us against the saved cursor while it is handled
// (a create waits on its handle), and each row it enqueues holds it until
// written, so the cursor never passes an event whose rows aren't in the
// database yet. Deletes are never de-duplicated: ingest.js orders every
// commit by its repo revision instead.
async function onEvent(event) {
  received++;
  const t = event.time_us ?? null;
  holdCursor(t);
  if (t != null) recordCursor(t);
  try {
    if (event.kind === 'identity') {
      const did = event.identity?.did;
      const handle = event.identity?.handle;
      if (did && isTracked(did)) await onIdentity(did, handle);
      return;
    }

    if (event.kind === 'account') {
      onAccount(event.account, t);
      return;
    }

    if (event.kind !== 'commit') return;

    const def = BY_NSID.get(event.commit?.collection);
    if (!def) return;
    const result = await ingestCommit(def, event.did, event.commit, { t });
    if (result === 'upsert' || result === 'delete') matched++;
  } finally {
    releaseCursor(t);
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
    ...s,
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
startAccounts();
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
  stopAccounts();
  await stopWriter(); // waits for the flush in progress, then writes what is left
  flushCursor(); // at or before anything still unwritten
  logger.info('Shutdown complete');
  process.exit(0);
}
process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('uncaughtException', (err) => logger.error('uncaughtException', { err }));
process.on('unhandledRejection', (err) => logger.error('unhandledRejection', { err }));
