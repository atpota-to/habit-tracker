-- ============================================================================
-- 021_moderation.sql — Moderation & safety (trackerapp schema)
--
-- Three additions for the first pass of moderation/safety:
--
--   1. trackerapp_block_records — to.atpota.tracker.block records (the account
--      block graph). A PUBLIC record like follow/like: the author (`did`) blocks
--      `subject_did`. Read PERMISSIVELY (USING true) like the rest of the AppView
--      — a block is a discoverability wall the SURFACE layer enforces, not RLS.
--      The feed/notification queries exclude the union of the viewer's outgoing
--      blocks (did = viewer) AND incoming blocks (subject_did = viewer), so a
--      blocked pair never sees each other on this app's social surfaces.
--
--   2. trackerapp_reports — PRIVATE community-guideline reports. This is the ONE
--      table in the app that is NOT world-readable: reports are written by the
--      BFF backend with the service-role key (never a PDS record — those are
--      public on the firehose) and are readable ONLY by the service role
--      (moderators, out-of-band via the Supabase dashboard). RLS is enabled with
--      NO permissive policy, and privileges are REVOKEd from anon/authenticated,
--      so PostgREST never serves a row to a client. Reporter identity comes from
--      the authenticated frontend session (see backend/api/moderation/report.js).
--
--   3. trackerapp_tracker_records.engagement — a per-tracker engagement gate
--      (everyone | followers | following | mutuals | nobody), promoted from the
--      tracker record by the consumer. Absent/NULL = everyone (the owner's
--      account-wide default only stamps new trackers; viewers never read it,
--      and the consumer ignores the preferences record). Enforced at
--      the surface layer like `visibility`, against the follow graph — NOT an RLS
--      wall and NOT encryption (all PDS records are world-readable).
--
-- Blocks/engagement notifications: none added. Blocks intentionally do NOT notify
-- the blocked account, and gate changes are silent. The notification `type` set
-- is unchanged (challenge_invite | challenge_join | comment | follow | like |
-- referral).
--
-- DEPLOY ORDER: apply this migration (all tables/columns present) BEFORE
-- redeploying the jetstream consumer — db.js treats a missing table/column as a
-- real error (only 42P01 "table does not exist" is skipped), so a block record or
-- an `engagement` promotion would otherwise fail to upsert.
--
-- Idempotent: safe to re-run. Run after 010–020.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_block_records ──────────────────────────────────────────────
-- One row per block. `did`/`handle` (base columns) are the BLOCKER; the blocked
-- account is `subject_did`. `uri` is unique so a re-block upserts (the record
-- uses a deterministic rkey per (blocker, subject); unblock deletes the record).
-- Mirrors trackerapp_follow_records exactly.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_block_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,       -- the blocker (record author)
  handle       TEXT,                -- blocker handle (resolved by the consumer)
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  subject_did  TEXT,                -- the blocked account
  record       JSONB
);
-- "who has X blocked?" (the viewer's outgoing block set)
CREATE INDEX IF NOT EXISTS idx_trackerapp_block_records_did
  ON trackerapp.trackerapp_block_records(did);
-- "who has blocked X?" (the viewer's incoming block set — the reverse direction
-- so a blocked user can't see the blocker's surfaces either)
CREATE INDEX IF NOT EXISTS idx_trackerapp_block_records_subject
  ON trackerapp.trackerapp_block_records(subject_did);

ALTER TABLE trackerapp.trackerapp_block_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_block_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_block_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── 2. trackerapp_reports (PRIVATE) ──────────────────────────────────────────
-- Community-guideline reports. NOT a PDS record and NOT world-readable — written
-- by the BFF backend (service-role) and read only by moderators via the service
-- role. RLS is enabled with NO permissive policy; privileges are revoked from the
-- client roles so PostgREST returns nothing even if the schema is exposed.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_reports (
  id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reporter_did       TEXT NOT NULL,                      -- who filed it (from the session)
  reporter_handle    TEXT,
  subject_type       TEXT NOT NULL,                      -- account | tracker | entry | challenge
  subject_uri        TEXT,                               -- at-uri of the reported record (null for account reports)
  subject_did        TEXT,                               -- the reported account (or the owner of reported content)
  subject_collection TEXT,                               -- NSID of the reported record
  reason             TEXT NOT NULL,                      -- spam | harassment | inappropriate | misleading | other
  details            TEXT,                               -- optional free-text note (<= 1000 chars)
  status             TEXT NOT NULL DEFAULT 'open',        -- open | reviewing | resolved | dismissed
  created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at         TIMESTAMPTZ
);
-- The moderator's review queue: open reports, newest first.
CREATE INDEX IF NOT EXISTS idx_trackerapp_reports_status_created
  ON trackerapp.trackerapp_reports(status, created_at DESC);
-- All reports about one account/subject.
CREATE INDEX IF NOT EXISTS idx_trackerapp_reports_subject_did
  ON trackerapp.trackerapp_reports(subject_did);

-- Lock it down: RLS on, NO permissive policy (so anon/authenticated match no
-- rows), and revoke table privileges from the client roles as a second wall
-- (covers any ALTER DEFAULT PRIVILEGES grant made when the schema was exposed).
-- The service-role key used by the backend has BYPASSRLS and keeps its access.
ALTER TABLE trackerapp.trackerapp_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_reports FROM anon, authenticated;


-- ── 3. trackerapp_tracker_records.engagement ─────────────────────────────────
-- Per-tracker engagement gate promoted from the tracker record by the consumer's
-- derive() (everyone | followers | following | mutuals | nobody). Absent/NULL =
-- everyone (the account default is stamped onto new trackers, never inherited).
-- Advisory, enforced at the surface.
ALTER TABLE trackerapp.trackerapp_tracker_records
  ADD COLUMN IF NOT EXISTS engagement TEXT;
