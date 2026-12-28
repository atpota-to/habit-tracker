// index.js
// Entrypoint: wires the firehose -> router -> batch writer, plus the accounts
// that leave their host, the Bluesky follows and blocks of those that count them
// here, cursor persistence, stats, and graceful shutdown.

import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { WANTED_COLLECTIONS, ALL_TABLES } from './collections.js';
import { recordCursor, saveCursor } from './cursor.js';
import { flush, startWriter, stopWriter, getStats, resetStats } from './db.js';
import { connectJetstream } from './jetstream.js';
import { createAccounts } from './accounts.js';
import { createGraph } from './graph.js';
import { createRouter } from './router.js';
import { settled } from './order.js';
import { createPressure } from './pressure.js';

assertConfig();

// --- counters ----------------------------------------------------------------
let received = 0;
const counts = { matched: 0 };

const accounts = createAccounts();
const graph = createGraph();
const route = createRouter({ accounts, counts, graph });
function onEvent(event, data) {
  received++;
  const work = route(event);
  if (event.kind === 'commit') hold(data);
  if (event.time_us) recordCursor(event.time_us, work);
  return work;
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
    matched: counts.matched,
    rps: (received / elapsed).toFixed(1),
    upserts: s.upserts,
    deletes: s.deletes,
    errors: s.errors,
    skipped: s.skipped,
    away: accounts.away.size,
    bluesky: graph.size(),
    mem_mb: mem,
  });
  received = 0;
  counts.matched = 0;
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
// Which accounts are away, so that nothing of theirs is written. Without an
// answer the events go on: the look a minute from now asks again.
const late = new Promise((resolve) => setTimeout(resolve, 5000));
await Promise.race([late, accounts.load().catch((err) => logger.warn('Accounts that are away not read yet', { err }))]);
accounts.start();
graph.start();
const stream = connectJetstream({ onEvent });
const hold = createPressure({ stream, flush });
const cursorTimer = setInterval(() => {
  saveCursor(flush);
  graph.save(flush);
}, config.cursorSaveIntervalMs);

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
  clearInterval(cursorTimer);
  stream.close();
  accounts.close();
  graph.close();
  const left = await settled(5000); // records waiting for a handle
  if (left) logger.warn('Left unfinished', { accounts: left });
  // The rows that are left. A database that is away keeps the cursor where it is.
  const saved = await Promise.race([saveCursor(stopWriter).then(() => graph.save(flush)).then(() => true), new Promise((r) => setTimeout(r, 20_000))]);
  logger.info('Shutdown complete', { saved: Boolean(saved) });
  process.exit(0);
}
process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('uncaughtException', (err) => logger.error('uncaughtException', { err }));
process.on('unhandledRejection', (err) => logger.error('unhandledRejection', { err }));
