-- ============================================================================
-- 024_push_reminders.sql — Check-in reminders by web push (trackerapp schema)
--
-- Plan P6.3, design in docs/design/reminders.md. A device that turns reminders
-- on for a `times` or `random` check-in sends the BFF backend its Web Push
-- subscription and that check-in's schedule; a cron (/api/push/send, every 5
-- minutes) sends the reminders that are due.
--
--   1. trackerapp_push_subscriptions — one row per browser push subscription
--      (endpoint + keys), owned by the DID that registered it.
--   2. trackerapp_push_schedules — one row per (subscription, check-in): the
--      schedule's shape and THIS DEVICE'S clock times or random window and
--      time zone, plus the next moment it is due.
--
-- PRIVATE, like trackerapp_reports (021). Decision D-1 keeps check-in times
-- off the PDS because every record there is world-readable and would publish a
-- routine. Reminders refine that (the note under D-1): the server has to know
-- when to remind, so the times of a check-in a device chose reminders for live
-- here, written and read ONLY by the backend with the service-role key. RLS is
-- on with NO permissive policy, and privileges are REVOKEd from anon and
-- authenticated as a second wall, so PostgREST never serves a row to a client
-- even with the schema exposed. A push endpoint is a capability URL (anyone
-- holding it and the keys can notify that browser), which is one more reason
-- nothing here is readable from outside.
--
-- Rows go away when the device turns the reminder off (the schedule; the
-- subscription with its last schedule), when the account signs out (the
-- backend's /oauth/logout deletes every subscription of the DID), when a push
-- service answers 404/410 (the subscription), when the public check-ins
-- record no longer lists the check-in (the schedule, at send time), and when
-- the account is deleted: the consumer's purge (sql/025,
-- trackerapp_purge_accounts) deletes every subscription and schedule of a DID
-- Jetstream says was deleted. A takedown, suspension or deactivation keeps
-- them (the send run skips such an account until it is active again).
--
-- Idempotent: safe to re-run. Run after 001 (it reuses nothing from later
-- migrations; the order only matters for the trackerapp schema itself).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_push_subscriptions (PRIVATE) ─────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_push_subscriptions (
  id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did           TEXT NOT NULL,                 -- the account that registered it (from the session)
  endpoint      TEXT NOT NULL UNIQUE,          -- the push service URL (a capability: keep it private)
  p256dh        TEXT NOT NULL,                 -- the browser's ECDH public key (base64url)
  auth          TEXT NOT NULL,                 -- the browser's auth secret (base64url)
  failures      INTEGER NOT NULL DEFAULT 0,    -- consecutive failed sends; reset on success
  last_sent_at  TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
-- Sign-out deletes by DID.
CREATE INDEX IF NOT EXISTS idx_trackerapp_push_subscriptions_did
  ON trackerapp.trackerapp_push_subscriptions(did);


-- ── 2. trackerapp_push_schedules (PRIVATE) ─────────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_push_schedules (
  id               BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  subscription_id  BIGINT NOT NULL
                   REFERENCES trackerapp.trackerapp_push_subscriptions(id) ON DELETE CASCADE,
  did              TEXT NOT NULL,              -- denormalized owner (the PDS read at send time)
  checkin_id       TEXT NOT NULL,              -- the check-in's id in to.atpota.tracker.checkins
  name             TEXT NOT NULL,              -- its name ("Evening"), public in that record anyway
  kind             TEXT NOT NULL CHECK (kind IN ('times', 'random')),
  count            INTEGER NOT NULL DEFAULT 1 CHECK (count BETWEEN 1 AND 24),
  days             SMALLINT[] NOT NULL DEFAULT '{}',  -- ISO weekdays 1..7; empty = every day
  times            TEXT[] NOT NULL DEFAULT '{}',      -- 'HH:MM', this device's (times kind)
  window_from      TEXT,                       -- 'HH:MM', this device's random window
  window_to        TEXT,
  timezone         TEXT NOT NULL,              -- the device's IANA zone, e.g. 'Europe/London'
  paused           BOOLEAN NOT NULL DEFAULT FALSE,
  paused_until     TIMESTAMPTZ,                -- the account-wide pause, when there is one
  next_due_at      TIMESTAMPTZ,                -- the next reminder moment; NULL = none
  next_due_date    TEXT,                       -- its occurrence's local day, 'YYYY-MM-DD'
  next_due_n       INTEGER,                    -- and its occurrence number (slot n)
  claim            INTEGER NOT NULL DEFAULT 0, -- bumped by each send run that claims the row
  last_sent_at     TIMESTAMPTZ,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (subscription_id, checkin_id)
);
-- The send run: the rows that are due, oldest first.
CREATE INDEX IF NOT EXISTS idx_trackerapp_push_schedules_due
  ON trackerapp.trackerapp_push_schedules(next_due_at)
  WHERE next_due_at IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_trackerapp_push_schedules_did
  ON trackerapp.trackerapp_push_schedules(did);


-- ── Lock both down: RLS on, NO permissive policy, client roles revoked ─────
-- The service-role key the backend uses has BYPASSRLS and keeps its access.
ALTER TABLE trackerapp.trackerapp_push_subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_push_schedules ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_push_subscriptions FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_push_schedules FROM anon, authenticated;
