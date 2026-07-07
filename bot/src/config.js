// config.js
// Environment + tunables for the notification bot. Sensible defaults everywhere;
// the only REQUIRED vars are the Supabase service creds and the bot account's
// login (identifier + an app password with DM access enabled).

import dotenv from 'dotenv';
dotenv.config();

function int(name, def) {
  const v = parseInt(process.env[name], 10);
  return Number.isFinite(v) ? v : def;
}
function bool(name, def) {
  const v = process.env[name];
  if (v === undefined) return def;
  return ['1', 'true', 'yes', 'on'].includes(String(v).toLowerCase());
}

export const config = {
  // Supabase (service-role key — same project/schema the consumer writes to).
  supabaseUrl: process.env.SUPABASE_URL,
  supabaseKey: process.env.SUPABASE_KEY,

  // The bot account. `appPassword` MUST be an app password created with "Allow
  // access to your direct messages" checked, or DMs fail with "Bad token scope".
  bot: {
    service: process.env.BOT_SERVICE || 'https://bsky.social',
    identifier: process.env.BOT_IDENTIFIER, // handle or DID
    appPassword: process.env.BOT_APP_PASSWORD,
  },

  // The Bluesky chat service to proxy DM calls to. Standard value; override only
  // if Bluesky changes it.
  chatServiceDid: process.env.CHAT_SERVICE_DID || 'did:web:api.bsky.chat',

  // Deep-link base for the app (used in message bodies so a tap opens the app).
  // Empty ⇒ messages omit the link.
  appBaseUrl: (process.env.APP_BASE_URL || '').replace(/\/+$/, ''),

  // Global channel kill-switches (in addition to each user's per-account opt-in).
  // Turn a whole channel off fleet-wide without touching anyone's record.
  channels: {
    dm: bool('CHANNEL_DM', true),
    mention: bool('CHANNEL_MENTION', true),
  },

  // Poll cadence and per-poll bounds.
  pollIntervalMs: int('POLL_INTERVAL_MS', 60_000),
  // Only consider notifications indexed within this window (bounds the scan; the
  // exactly-once ledger + each user's opt-in floor do the real de-duping). A
  // notification older than this that was never delivered (e.g. the bot was down)
  // is skipped — stale notifications aren't worth delivering.
  lookbackMs: int('LOOKBACK_MS', 2 * 24 * 60 * 60 * 1000), // 2 days
  // Cap deliveries per poll so a burst can't blow through Bluesky rate limits.
  maxSendsPerPoll: int('MAX_SENDS_PER_POLL', 60),
  // Small delay between individual sends (rate-limit friendliness).
  sendDelayMs: int('SEND_DELAY_MS', 400),

  // Do everything except actually send / record (safe first run against live data).
  dryRun: bool('DRY_RUN', false),
  // Run one poll cycle and exit (useful for cron-style scheduling instead of a
  // long-running loop).
  runOnce: bool('RUN_ONCE', false),

  logLevel: process.env.LOG_LEVEL || 'info',
};

// Fail fast on missing required config (unless dry-running, which can run without
// bot creds to preview what WOULD be sent).
export function assertConfig() {
  const missing = [];
  if (!config.supabaseUrl) missing.push('SUPABASE_URL');
  if (!config.supabaseKey) missing.push('SUPABASE_KEY');
  if (!config.dryRun) {
    if (!config.bot.identifier) missing.push('BOT_IDENTIFIER');
    if (!config.bot.appPassword) missing.push('BOT_APP_PASSWORD');
  }
  if (missing.length) {
    throw new Error(`Missing required env: ${missing.join(', ')}`);
  }
}
