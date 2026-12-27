// config.js
// Central place for environment + tunables. Every knob has a sane default so the
// only required env vars are SUPABASE_URL and a secret key: SUPABASE_SECRET_KEY
// (sb_secret_...), or the older SUPABASE_KEY (legacy service_role JWT).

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
  supabaseKey: process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_KEY,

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

  // Handle resolution (DID -> handle) runs in the background, off the write path.
  handleCacheTtlMs: int('HANDLE_CACHE_TTL_MS', 60 * 60 * 1000), // 1h for found
  handleNegativeTtlMs: int('HANDLE_NEGATIVE_TTL_MS', 10 * 60 * 1000), // 10m for failures
  handleMaxCache: int('HANDLE_MAX_CACHE', 20000),
  handleConcurrency: int('HANDLE_CONCURRENCY', 4),
  handleHttpTimeoutMs: int('HANDLE_HTTP_TIMEOUT_MS', 10000),

  // Delete de-duplication window (the firehose can replay deletes on reconnect).
  deleteDedupWindowMs: int('DELETE_DEDUP_WINDOW_MS', 60000),
  deleteCacheMax: int('DELETE_CACHE_MAX', 5000),

  // Reconnect backoff for the websocket.
  reconnectBaseMs: int('RECONNECT_BASE_MS', 1000),
  reconnectMaxMs: int('RECONNECT_MAX_MS', 30000),

  // Periodic stats line (set 0 to disable).
  statsIntervalMs: int('STATS_INTERVAL_MS', 300000), // every 5 min
};

export function assertConfig() {
  const missing = [];
  if (!config.supabaseUrl) missing.push('SUPABASE_URL');
  if (!config.supabaseKey) missing.push('SUPABASE_SECRET_KEY (or SUPABASE_KEY)');
  if (missing.length) {
    throw new Error(`Missing required env vars: ${missing.join(', ')}`);
  }
}
