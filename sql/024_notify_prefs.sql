-- ============================================================================
-- 024_notify_prefs.sql — Bluesky notification bot: opt-in + delivery ledger
--
-- The companion Bluesky bot account delivers a user's tracker notifications
-- (the same rows the header bell reads from trackerapp_notifications) to their
-- OWN Bluesky identity — via a private DM (chat.bsky.convo) and/or a public
-- @-mention reply. Two tables:
--
--   1. trackerapp_notify_prefs — the per-user opt-in switchboard, indexed by the
--      consumer from the singleton `to.atpota.tracker.notify` PDS record (rkey
--      'self', conflictKey 'did'). PUBLIC/permissive like the rest of the AppView
--      (it IS a world-readable PDS record on the firehose; opting into the bot is
--      not a secret). The bot reads it with the service-role key to learn who
--      wants notifications and on which channels; `updated_at` doubles as the
--      opt-in floor so enabling the bot never back-delivers old notifications.
--
--   2. trackerapp_notification_deliveries — the bot's PRIVATE exactly-once ledger:
--      one row per (notification_key, channel) it has attempted, so a notification
--      is never delivered twice across restarts / overlapping poll windows. NOT a
--      PDS record and NOT world-readable — written and read only by the bot's
--      service-role key. RLS on, NO permissive policy, privileges revoked from the
--      client roles (same lockdown as trackerapp_reports).
--
-- No new notification `type` values — the bot delivers the EXISTING inbox rows
-- (challenge_invite | challenge_join | comment | follow | like | referral). This
-- migration adds the opt-in + delivery bookkeeping only.
--
-- DEPLOY ORDER: apply this migration (both tables present) BEFORE redeploying the
-- jetstream consumer — db.js treats a missing table/column as a real error (only
-- 42P01 "table does not exist" is skipped), so a `notify` record would otherwise
-- fail to upsert. The delivery bot is a separate long-running service (see bot/).
--
-- Idempotent: safe to re-run. Run after 010–023.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_notify_prefs ───────────────────────────────────────────────
-- SINGLETON per user (conflictKey 'did'): the record author (`did`) IS the person
-- who will receive the notifications, on their own Bluesky identity. `enabled` is
-- the master switch; `dm`/`mention` pick channels. `handle` (a base column) is the
-- recipient's handle, used to render the @-mention (resolved by the consumer; the
-- bot re-resolves from the DID if it's still null). `updated_at` is the opt-in
-- floor: the bot only delivers notifications indexed at/after this instant, so
-- turning the bot on doesn't dump a backlog.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_notify_prefs (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL UNIQUE,   -- the recipient (record author)
  handle       TEXT,                   -- recipient handle (resolved by the consumer)
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT,
  enabled      BOOLEAN,                -- master switch (false/absent ⇒ deliver nothing)
  dm           BOOLEAN,                -- deliver as a private DM
  mention      BOOLEAN,                -- deliver as a public @-mention reply
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,            -- opt-in floor (see above)
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  record       JSONB
);
-- The bot scans this for opted-in recipients.
CREATE INDEX IF NOT EXISTS idx_trackerapp_notify_prefs_enabled
  ON trackerapp.trackerapp_notify_prefs(enabled) WHERE enabled;

-- Public/permissive read (it's a world-readable PDS record; the client reads its
-- own copy from the PDS, but exposing it here is harmless and consistent).
ALTER TABLE trackerapp.trackerapp_notify_prefs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_notify_prefs;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_notify_prefs
  FOR SELECT TO anon, authenticated USING (true);


-- ── 2. trackerapp_notification_deliveries (PRIVATE) ──────────────────────────
-- The bot's exactly-once ledger. One row per (notification_key, channel) the bot
-- has attempted. `notification_key` is trackerapp_notifications.key (its synthetic
-- idempotency key). `channel` is 'dm' | 'mention'. `status` is 'sent' | 'failed'
-- | 'skipped' — a DM that can't be initiated (recipient's chat settings block the
-- bot) records 'failed' and is NOT retried, so a permission wall can't turn into
-- an API-spam loop. The composite PK makes the whole thing idempotent under
-- concurrent/overlapping poll windows. Private: bot-only, like trackerapp_reports.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_notification_deliveries (
  notification_key TEXT NOT NULL,         -- trackerapp_notifications.key
  channel          TEXT NOT NULL,         -- dm | mention
  recipient_did    TEXT,                  -- denormalized for auditing
  status           TEXT NOT NULL,         -- sent | failed | skipped
  error            TEXT,                  -- failure reason (truncated)
  delivered_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (notification_key, channel)
);
-- Recent deliveries per recipient (auditing / rate accounting).
CREATE INDEX IF NOT EXISTS idx_trackerapp_deliveries_recipient
  ON trackerapp.trackerapp_notification_deliveries(recipient_did, delivered_at DESC);

-- Lock it down like trackerapp_reports: RLS on, no permissive policy, privileges
-- revoked from the client roles. Only the service-role (the bot) can touch it.
ALTER TABLE trackerapp.trackerapp_notification_deliveries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_notification_deliveries FROM anon, authenticated;
