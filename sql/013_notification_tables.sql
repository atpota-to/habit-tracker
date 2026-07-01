-- ============================================================================
-- 013_notification_tables.sql — Comments + notifications (trackerapp schema)
--
-- Two AppView tables written by the jetstream consumer (service-role):
--   * trackerapp_comment_records  — to.atpota.tracker.comment records. Following
--     the 010 model, ingested at all visibilities; anon/authenticated SELECT is
--     gated to visibility='public' (unlisted retained, service-role only).
--   * trackerapp_notifications    — rows DERIVED by the consumer's notify() hooks
--     (challenge invites/joins, comment replies), keyed by a synthetic `key` for
--     idempotent upserts. This is a per-recipient inbox with no visibility
--     dimension; the frontend reads it with the anon key filtered by
--     recipient_did, so it gets a public SELECT policy (there is no authenticated
--     Supabase session to scope per-user RLS). The notify() hooks skip unlisted
--     comments, so unlisted content isn't surfaced this way. Read-state is tracked
--     client-side (localStorage).
--
-- Idempotent: safe to re-run. Run after 010.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── trackerapp_comment_records ───────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_comment_records (
  id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did                TEXT NOT NULL,
  handle             TEXT,
  collection         TEXT NOT NULL,
  type               TEXT,
  cid                TEXT,
  uri                TEXT NOT NULL UNIQUE,
  created_at         TIMESTAMPTZ,
  updated_at         TIMESTAMPTZ,
  indexed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  subject            TEXT,        -- at-uri of the commented-on record
  subject_did        TEXT,        -- author of the subject (for routing)
  subject_collection TEXT,
  text               TEXT,
  visibility         TEXT,
  record             JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_comment_records_subject ON trackerapp.trackerapp_comment_records(subject);
CREATE INDEX IF NOT EXISTS idx_trackerapp_comment_records_did     ON trackerapp.trackerapp_comment_records(did);

ALTER TABLE trackerapp.trackerapp_comment_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_comment_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_comment_records
  FOR SELECT TO anon, authenticated USING (visibility = 'public');


-- ── trackerapp_notifications ─────────────────────────────────────────────────
-- Derived rows (not a lexicon). `key` is a synthetic idempotency key so replays
-- upsert instead of duplicating. type ∈ challenge_invite | challenge_join | comment.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_notifications (
  id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  key                TEXT NOT NULL UNIQUE,
  recipient_did      TEXT NOT NULL,
  type               TEXT NOT NULL,
  actor_did          TEXT,
  actor_handle       TEXT,
  subject_uri        TEXT,
  subject_collection TEXT,
  reason_uri         TEXT,
  created_at         TIMESTAMPTZ,
  indexed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  record             JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_recipient
  ON trackerapp.trackerapp_notifications(recipient_did, indexed_at DESC);

ALTER TABLE trackerapp.trackerapp_notifications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_notifications;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_notifications
  FOR SELECT TO anon, authenticated USING (true);
