// config.js
// Central place for environment + tunables. Every knob has a sane default so the
// only required env vars are SUPABASE_URL and SUPABASE_KEY (service-role key).

import dotenv from 'dotenv';
dotenv.config();

function int(name, def) {
  const v = parseInt(process.env[name], 10);
  return Number.isFinite(v) ? v : def;
}
function bool(name, def) {
  const v = process.env[name];
  if (v === undefined) return def;
  return ['1', 'true', 'yes', 'on'].includes(v.toLowerCase());
}

const DEFAULT_HOSTS = ['jetstream2.us-west.bsky.network', 'jetstream1.us-west.bsky.network'];
function parseHosts() {
  if (process.env.JETSTREAM_HOSTS) {
    const hosts = process.env.JETSTREAM_HOSTS.split(',').map((s) => s.trim()).filter(Boolean);
    if (hosts.length) return hosts;
  }
  // Backward compat: a single JETSTREAM_URL still works.
  if (process.env.JETSTREAM_URL) {
    try {
      return [new URL(process.env.JETSTREAM_URL).host];
    } catch {
      /* fall through to defaults */
    }
  }
  return DEFAULT_HOSTS;
}

export const config = {
  supabaseUrl: process.env.SUPABASE_URL,
  supabaseKey: process.env.SUPABASE_KEY,

  // We consume from MULTIPLE Jetstream instances at once and dedupe (upserts are
  // idempotent by uri). This guards against a single instance silently dropping
  // records — which jetstream2.us-east was observed doing on 2026-06-16.
  // Override with JETSTREAM_HOSTS (comma-separated hostnames).
  // Avoid jetstream2.us-east (drops records) and jetstream1.us-east (Cloudflare
  // 414s our long multi-collection subscribe URL).
  jetstreamHosts: parseHosts(),

  // If true, do everything except actually write to Supabase. Great for a safe
  // first run / verifying column mappings against live traffic.
  dryRun: bool('DRY_RUN', false),

  // Cursor persistence (records where we are in the firehose so restarts resume).
  cursorFile: process.env.CURSOR_FILE || 'tracker-cursor.txt',
  cursorSaveIntervalMs: int('CURSOR_SAVE_INTERVAL_MS', 5000),
  // On reconnect, rewind the cursor slightly so we don't miss events in the gap.
  cursorRewindUs: int('CURSOR_REWIND_US', 5_000_000), // 5s in microseconds

  // Batch writer: flush buffered rows when either limit is hit.
  batchMaxRows: int('BATCH_MAX_ROWS', 100),
  batchFlushMs: int('BATCH_FLUSH_MS', 1000),

  // Handles (DID -> handle, resolver.js).
  handleCacheTtlMs: int('HANDLE_CACHE_TTL_MS', 60 * 60 * 1000), // 1h for one that was confirmed
  handleNegativeTtlMs: int('HANDLE_NEGATIVE_TTL_MS', 10 * 60 * 1000), // 10m for the rest
  handleMaxCache: int('HANDLE_MAX_CACHE', 20000),
  handleHttpTimeoutMs: int('HANDLE_HTTP_TIMEOUT_MS', 10000), // one look, all its questions together
  handleGapMs: 60_000, // however often the network says an account changed

  // The newest revision of each record is remembered, so that a repeat or the
  // slower host's older event is ignored: half as many records at least.
  revCacheMax: int('REV_CACHE_MAX', 100000),

  // How long to wait before each new try of a write the database didn't take,
  // and, when it answers nothing at all, before it is asked again whether it does.
  writeRetryMs: [1000, 5000],
  writeAwayMs: 15_000,

  // How much of what came may be in memory at once, in bytes as pressure.js
  // weighs them, and how long the sockets wait for handles and hosts then.
  holdMax: int('HOLD_MAX_BYTES', 16_000_000),
  holdMs: 30_000,

  // Accounts that left their host or were deleted (accounts.js).
  accounts: {
    retryMs: [1, 5, 30, 120].map((minutes) => minutes * 60_000), // a host that doesn't answer
    askTogether: 50, // "is it ours?", in one read
    looksAtOnce: 4,
    readsAtOnce: 2,
    readAgainMs: 20 * 3_600_000, // once a day for one account; short of 24 h so the day's look isn't refused
    readMaxRecords: 50_000,
    readMaxMs: 600_000,
    signMs: 600_000, // what the network brings this long after an account was called away is newer than that
    boardMs: 600_000, // the standings, at most this often
    firstLookMs: 60_000, // after launch, then every dayMs
    dayMs: 24 * 3_600_000,
    walkMs: 1000, // the weekly look: one account a second
  },
  // Where the weekly look is, beside the cursor.
  looksFile: process.env.LOOKS_FILE || 'tracker-looks.json',

  // Bluesky follows and blocks of the accounts that count them here (graph.js).
  graph: {
    lookMs: 600_000, // the settings, read again
    settleMs: 5000, // after something changed, together with what else did
    readyMs: 2000, // the network's hosts begin to send an account's before its list is read
    againMs: 7 * 24 * 3_600_000, // a whole list, for what neither host sent
    downMs: 12 * 3_600_000, // not listening for longer than this: every list is read again
    overlapMs: 600_000, // a connection begins this long before the last sign of a host
    readMs: 600_000, // one account's lists
    retryMs: [10, 30, 120, 720].map((minutes) => minutes * 60_000), // a host that doesn't answer
    readsAtOnce: 2,
    maxRecords: 10_000, // of one list, the newest: what the app reads too
    maxDids: 10_000, // Jetstream's most in one subscription
  },
  // Where it was, beside the cursor.
  graphCursorFile: process.env.GRAPH_CURSOR_FILE || 'tracker-graph-cursor.json',

  // Reconnect backoff for the websocket.
  reconnectBaseMs: int('RECONNECT_BASE_MS', 1000),
  reconnectMaxMs: int('RECONNECT_MAX_MS', 30000),

  // Periodic stats line (set 0 to disable).
  statsIntervalMs: int('STATS_INTERVAL_MS', 300000), // every 5 min
};

export function assertConfig() {
  const missing = [];
  if (!config.supabaseUrl) missing.push('SUPABASE_URL');
  if (!config.supabaseKey) missing.push('SUPABASE_KEY');
  if (missing.length) {
    throw new Error(`Missing required env vars: ${missing.join(', ')}`);
  }
}
