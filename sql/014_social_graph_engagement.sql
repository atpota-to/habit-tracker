-- ============================================================================
-- 014_social_graph_engagement.sql — Follows + likes (trackerapp schema)
--
-- The social graph and engagement layer behind the global/following Feed tab.
-- Two new AppView tables written by the jetstream consumer (service-role),
-- following the 010/013 model: ingested at all visibilities with PERMISSIVE
-- reads (USING true); `visibility` is a discoverability flag applied at the
-- surface, not an RLS wall.
--
--   * trackerapp_follow_records — to.atpota.tracker.follow records. The record
--     author (`did`) is the follower; `subject_did` is the followed account.
--     Powers the "Following" feed (entries whose author is followed) and the
--     follower/following counts on profiles.
--   * trackerapp_like_records   — to.atpota.tracker.like records. `subject` is
--     the durable at-uri of the liked record (a feed entry / tracker /
--     challenge); `subject_did` denormalizes its author for notification
--     routing. Powers like counts + "did I like this" on feed items.
--
-- Also adds two composite indexes on entry_records so the feed queries stay fast:
--   * (visibility, indexed_at DESC) — the global feed (public activity, newest).
--   * (did, indexed_at DESC)        — the following feed (authors I follow).
--
-- The consumer's notify() hooks derive two new trackerapp_notifications types
-- from these collections (no schema change — `type` is free-form TEXT):
--   * follow — someone followed you (recipient = subject_did, reason = follow uri)
--   * like   — someone liked your activity (recipient = subject author)
-- so the notification `type` set is now:
--   challenge_invite | challenge_join | comment | follow | like
--
-- Idempotent: safe to re-run. Run after 010 and 013.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── trackerapp_follow_records ────────────────────────────────────────────────
-- One row per follow. `did`/`handle` (base columns) are the FOLLOWER; the
-- followed account is `subject_did`. `uri` is unique so the consumer upserts a
-- re-follow (the record uses a deterministic rkey per (follower, subject)).
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_follow_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,       -- the follower (record author)
  handle       TEXT,                -- follower handle (resolved by the consumer)
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  subject_did  TEXT,                -- the followed account
  record       JSONB
);
-- "who does X follow?" (build a followee set for the following feed)
CREATE INDEX IF NOT EXISTS idx_trackerapp_follow_records_did
  ON trackerapp.trackerapp_follow_records(did);
-- "who follows X?" (follower counts / follower lists)
CREATE INDEX IF NOT EXISTS idx_trackerapp_follow_records_subject
  ON trackerapp.trackerapp_follow_records(subject_did);

ALTER TABLE trackerapp.trackerapp_follow_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_follow_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_follow_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── trackerapp_like_records ──────────────────────────────────────────────────
-- One row per like. `did`/`handle` are the LIKER; `subject` is the at-uri of the
-- liked record and `subject_did` its author (denormalized for routing). `uri` is
-- unique so a re-like upserts (deterministic rkey per (liker, subject)).
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_like_records (
  id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did                TEXT NOT NULL,   -- the liker (record author)
  handle             TEXT,
  collection         TEXT NOT NULL,
  type               TEXT,
  cid                TEXT,
  uri                TEXT NOT NULL UNIQUE,
  created_at         TIMESTAMPTZ,
  indexed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  subject            TEXT,            -- at-uri of the liked record
  subject_did        TEXT,            -- author of the subject (for routing)
  subject_collection TEXT,
  record             JSONB
);
-- "how many / who liked this subject?" (feed like counts, did-I-like checks)
CREATE INDEX IF NOT EXISTS idx_trackerapp_like_records_subject
  ON trackerapp.trackerapp_like_records(subject);
-- "what has X liked?"
CREATE INDEX IF NOT EXISTS idx_trackerapp_like_records_did
  ON trackerapp.trackerapp_like_records(did);

ALTER TABLE trackerapp.trackerapp_like_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_like_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_like_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── entry_records feed indexes ───────────────────────────────────────────────
-- The feed reads entries newest-first. The global feed filters visibility; the
-- following feed filters by author DID. These composite indexes serve both
-- ordered scans without touching the table for the sort.
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_visibility_indexed
  ON trackerapp.trackerapp_entry_records(visibility, indexed_at DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_did_indexed
  ON trackerapp.trackerapp_entry_records(did, indexed_at DESC);
