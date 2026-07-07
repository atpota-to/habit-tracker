// db.js
// Supabase reads/writes for the notification bot. Same project + `trackerapp`
// schema the consumer writes to, using the service-role key (bypasses RLS, so it
// can read the private deliveries ledger). Read-mostly: it reads opted-in users
// and their recent notifications, and writes only the exactly-once delivery
// ledger.

import { createClient } from '@supabase/supabase-js';
import WebSocket from 'ws';
import { config } from './config.js';
import { logger } from './logger.js';

// Node 18 has no global WebSocket; supabase-js refuses to init without it
// (only needed for Realtime, which we don't use). Polyfill from `ws`.
if (typeof globalThis.WebSocket === 'undefined') {
  globalThis.WebSocket = WebSocket;
}

const supabase = createClient(config.supabaseUrl, config.supabaseKey, {
  auth: { persistSession: false },
  db: { schema: 'trackerapp' },
});

// Chunk a list so `.in(...)` filters (and upserts) stay under URL/row limits.
function chunk(arr, n) {
  const out = [];
  for (let i = 0; i < arr.length; i += n) out.push(arr.slice(i, i + n));
  return out;
}

// All users who have opted into the bot (enabled = true). Returns a Map
// did -> { dm, mention, handle, since }. `since` is the opt-in floor (the record's
// updated_at, or created_at as a fallback): the bot only delivers notifications
// indexed at/after this instant, so enabling the bot never dumps a backlog.
export async function loadOptedIn() {
  const { data, error } = await supabase
    .from('trackerapp_notify_prefs')
    .select('did, handle, dm, mention, updated_at, created_at')
    .eq('enabled', true);
  if (error) throw new Error(`loadOptedIn: ${error.message}`);
  const map = new Map();
  for (const r of data || []) {
    if (!r.did) continue;
    map.set(r.did, {
      dm: r.dm === true,
      mention: r.mention === true,
      handle: r.handle || null,
      since: r.updated_at || r.created_at || null,
    });
  }
  return map;
}

// Recent notifications addressed to any of `recipientDids`, indexed at/after
// `sinceIso`, oldest first. Bounded by `limit`. Chunks the recipient filter so a
// large opted-in set stays under the URL limit.
export async function loadRecentNotifications(recipientDids, sinceIso, limit) {
  if (!recipientDids.length) return [];
  const rows = [];
  for (const group of chunk(recipientDids, 100)) {
    const { data, error } = await supabase
      .from('trackerapp_notifications')
      .select('key, recipient_did, type, actor_did, actor_handle, subject_uri, subject_collection, reason_uri, created_at, indexed_at, record')
      .in('recipient_did', group)
      .gte('indexed_at', sinceIso)
      .order('indexed_at', { ascending: true })
      .limit(limit);
    if (error) throw new Error(`loadRecentNotifications: ${error.message}`);
    rows.push(...(data || []));
  }
  // Merge across chunks and re-sort oldest-first, then trim to the global limit.
  rows.sort((a, b) => new Date(a.indexed_at) - new Date(b.indexed_at));
  return rows.slice(0, limit);
}

// Which (notification_key, channel) pairs have already been attempted. Returns a
// Set of `${key}::${channel}` so the caller can skip them (exactly-once).
export async function loadDeliveries(keys) {
  if (!keys.length) return new Set();
  const done = new Set();
  for (const group of chunk(keys, 100)) {
    const { data, error } = await supabase
      .from('trackerapp_notification_deliveries')
      .select('notification_key, channel')
      .in('notification_key', group);
    if (error) throw new Error(`loadDeliveries: ${error.message}`);
    for (const r of data || []) done.add(`${r.notification_key}::${r.channel}`);
  }
  return done;
}

// Record a delivery attempt (idempotent on the composite PK). `status` is
// 'sent' | 'failed' | 'skipped'. Never throws — a ledger write failure is logged
// but must not crash the poll loop.
export async function recordDelivery({ key, channel, recipientDid, status, error }) {
  if (config.dryRun) {
    logger.debug(`[dry-run] would record ${status} ${channel} for ${key}`);
    return;
  }
  const { error: dbErr } = await supabase
    .from('trackerapp_notification_deliveries')
    .upsert(
      {
        notification_key: key,
        channel,
        recipient_did: recipientDid || null,
        status,
        error: error ? String(error).slice(0, 500) : null,
        delivered_at: new Date().toISOString(),
      },
      { onConflict: 'notification_key,channel' },
    );
  if (dbErr) logger.error(`recordDelivery failed for ${key}/${channel}:`, dbErr.message);
}
