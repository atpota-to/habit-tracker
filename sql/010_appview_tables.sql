-- ============================================================================
-- 010_appview_tables.sql — Tracker AppView ingest tables (trackerapp schema)
--
-- The data model the social layer reads from: activity feed, public
-- accountability, challenges, and leaderboards over public to.atpota.tracker.*
-- records. Written by the jetstream consumer (jetstream-consumer/) with the
-- service-role key, which ingests ALL visibilities. `visibility` is a
-- DISCOVERABILITY setting, not an access wall (ATProto records are already public
-- on the firehose): AppView reads are PERMISSIVE (anon may read all rows), and the
-- GLOBAL FEED / PUBLIC PROFILE queries filter visibility='public' at the surface;
-- challenges, shared trackers, and self-views read regardless of that flag.
-- Lives in the dedicated `trackerapp` schema alongside the auth tables.
--
-- NOTE (not SQL): add `trackerapp` to the project's API → "Exposed schemas" so
-- PostgREST serves these (that dashboard step also grants the roles USAGE on the
-- schema). Until then the schema is invisible to the REST/JS API.
--
-- JSON storage contract: NATIVE JSONB. The consumer's mapper.js passes
-- objects/arrays through untouched, so query directly:
--   select record->>'name' from trackerapp.trackerapp_tracker_records;
--
-- Idempotent: safe to re-run.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_tracker_records ────────────────────────────────────────────
-- All four tracker types in one table (filter by `collection` / `kind`). Only
-- PUBLIC records are ingested. Full record kept verbatim in `record` (jsonb);
-- project milestones promoted to their own jsonb column.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_tracker_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,
  handle       TEXT,
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  kind         TEXT,        -- habit | target | average | project (denormalized)
  name         TEXT,
  description  TEXT,
  unit         TEXT,
  visibility   TEXT,
  color        TEXT,
  icon         TEXT,
  target_value BIGINT,
  direction    TEXT,
  aggregation  TEXT,
  period       TEXT,
  scope        TEXT,
  scale        INT,
  start_date   TIMESTAMPTZ,
  target_date  TIMESTAMPTZ,
  archived_at  TIMESTAMPTZ,
  milestones   JSONB,
  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_collection      ON trackerapp.trackerapp_tracker_records(collection);
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_did             ON trackerapp.trackerapp_tracker_records(did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_handle          ON trackerapp.trackerapp_tracker_records(handle);
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_created_at      ON trackerapp.trackerapp_tracker_records(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_kind_created_at ON trackerapp.trackerapp_tracker_records(kind, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_visibility      ON trackerapp.trackerapp_tracker_records(visibility);

-- Permissive reads: `visibility` is filtered at the SURFACE (feed/profile
-- queries), not here — so social features and self-views can read any row.
ALTER TABLE trackerapp.trackerapp_tracker_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_tracker_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_tracker_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── 2. trackerapp_entry_records ──────────────────────────────────────────────
-- to.atpota.tracker.entry — one datapoint on a date. tracker_uri is a durable
-- at-uri to the parent tracker. Only public entries are ingested.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_entry_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,
  handle       TEXT,
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  tracker_uri  TEXT,
  tracker_kind TEXT,
  entry_date   DATE,
  value        BIGINT,
  note         TEXT,
  visibility   TEXT,
  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_tracker_date ON trackerapp.trackerapp_entry_records(tracker_uri, entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_did          ON trackerapp.trackerapp_entry_records(did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_entry_date   ON trackerapp.trackerapp_entry_records(entry_date);
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_visibility   ON trackerapp.trackerapp_entry_records(visibility);

ALTER TABLE trackerapp.trackerapp_entry_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_entry_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_entry_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── 3. trackerapp_challenge_records (phase-2 social) ──────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_challenge_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,
  handle       TEXT,
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  name         TEXT,
  description  TEXT,
  rule         TEXT,
  unit         TEXT,
  target_value BIGINT,
  start_date   TIMESTAMPTZ,
  end_date     TIMESTAMPTZ,
  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_records_did      ON trackerapp.trackerapp_challenge_records(did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_records_end_date ON trackerapp.trackerapp_challenge_records(end_date);

ALTER TABLE trackerapp.trackerapp_challenge_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_challenge_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_challenge_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── 4. trackerapp_challenge_participant_records (phase-2 social) ───────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_challenge_participant_records (
  id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did           TEXT NOT NULL,
  handle        TEXT,
  collection    TEXT NOT NULL,
  type          TEXT,
  cid           TEXT,
  uri           TEXT NOT NULL UNIQUE,
  created_at    TIMESTAMPTZ,
  updated_at    TIMESTAMPTZ,
  indexed_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  challenge_uri TEXT,
  tracker_uri   TEXT,
  tracker_kind  TEXT,
  record        JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_participant_challenge ON trackerapp.trackerapp_challenge_participant_records(challenge_uri);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_participant_did       ON trackerapp.trackerapp_challenge_participant_records(did);

ALTER TABLE trackerapp.trackerapp_challenge_participant_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_challenge_participant_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_challenge_participant_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── 5. trackerapp_challenge_leaderboard (materialized view, rule=mostTotal) ───
DROP MATERIALIZED VIEW IF EXISTS trackerapp.trackerapp_challenge_leaderboard;
CREATE MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard AS
SELECT
  p.challenge_uri,
  p.did                         AS participant_did,
  p.handle                      AS participant_handle,
  SUM(e.value)                  AS total,
  COUNT(DISTINCT e.entry_date)  AS days_logged
FROM trackerapp.trackerapp_challenge_participant_records p
JOIN trackerapp.trackerapp_challenge_records c
  ON c.uri = p.challenge_uri
 AND c.rule = 'mostTotal'
JOIN trackerapp.trackerapp_entry_records e
  ON e.tracker_uri = p.tracker_uri
 AND e.did = p.did
 -- enrollment is the grant: count entries regardless of the tracker's global
 -- visibility (an unlisted tracker enrolled in a challenge still counts).
 AND (c.start_date IS NULL OR e.entry_date >= c.start_date::date)
 AND (c.end_date   IS NULL OR e.entry_date <= c.end_date::date)
GROUP BY p.challenge_uri, p.did, p.handle
ORDER BY total DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_unique
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_rank
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, total DESC);

GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;

-- Refresh manually while iterating, or via pg_cron once social lands:
--   REFRESH MATERIALIZED VIEW CONCURRENTLY trackerapp.trackerapp_challenge_leaderboard;
