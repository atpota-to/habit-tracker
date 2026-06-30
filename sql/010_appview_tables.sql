-- ============================================================================
-- 010_appview_tables.sql — Tracker AppView ingest tables
--
-- The data model the social layer reads from: an activity feed, public
-- accountability, challenges, and leaderboards over public to.atpota.tracker.*
-- records.
--
-- Written by the jetstream consumer (jetstream-consumer/src/collections.js)
-- using the service-role key (which bypasses RLS). The app reads with the anon
-- key, so every table gets a public SELECT policy.
--
-- IMPORTANT — JSON storage contract: NATIVE JSONB.
--   Unlike anisota's consumer (which JSON.stringify()'d every object/array,
--   storing jsonb columns as *string scalars* that need a decode helper before
--   `->>` works), THIS consumer's mapper.js passes objects/arrays through
--   untouched, so supabase-js writes real jsonb. Query directly, e.g.
--     select record->>'name' from tracker_records;
--   No anisota_jsonb()-style decode helper is needed anywhere.
--
-- Idempotent: safe to re-run (create table if not exists / drop policy if
-- exists before create / create index if not exists, etc.).
-- ============================================================================


-- ── 1. tracker_records ───────────────────────────────────────────────────────
-- All four tracker types in one table (filter by `collection`, or by the
-- denormalized `kind`). Only PUBLIC records are ingested (the consumer's filter
-- drops unlisted/private). Promoted scalar columns power feed cards; the full
-- record is kept verbatim in `record` (native jsonb); project milestones are
-- promoted to their own jsonb column for cheap checklist reads.
--   to.atpota.tracker.habit    -> kind='habit'
--   to.atpota.tracker.target   -> kind='target'
--   to.atpota.tracker.average  -> kind='average'
--   to.atpota.tracker.project  -> kind='project'
CREATE TABLE IF NOT EXISTS public.tracker_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  -- ATProto record identifiers (base columns the consumer writes on every row)
  did          TEXT NOT NULL,
  handle       TEXT,
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,

  -- Timestamps
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  -- Promoted, queryable columns
  kind         TEXT,        -- habit | target | average | project (denormalized)
  name         TEXT,
  description  TEXT,
  unit         TEXT,        -- target / average
  visibility   TEXT,        -- always 'public' here (only public is ingested)
  color        TEXT,
  icon         TEXT,
  target_value BIGINT,      -- target.targetValue / average.target (scaled int)
  direction    TEXT,        -- target: increase | decrease
  aggregation  TEXT,        -- target: latest | sum
  period       TEXT,        -- average: day | week | month | rolling
  scope        TEXT,        -- average: current | overall
  scale        INT,         -- decimal scale (value stored as round(real*10^scale))
  start_date   TIMESTAMPTZ,
  target_date  TIMESTAMPTZ,
  archived_at  TIMESTAMPTZ,
  milestones   JSONB,       -- project: embedded checklist [{ id, title, done, … }]

  -- Full raw ATProto record, verbatim (native jsonb)
  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_tracker_records_collection      ON public.tracker_records(collection);
CREATE INDEX IF NOT EXISTS idx_tracker_records_did             ON public.tracker_records(did);
CREATE INDEX IF NOT EXISTS idx_tracker_records_handle          ON public.tracker_records(handle);
CREATE INDEX IF NOT EXISTS idx_tracker_records_created_at      ON public.tracker_records(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tracker_records_kind_created_at ON public.tracker_records(kind, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tracker_records_visibility      ON public.tracker_records(visibility);

ALTER TABLE public.tracker_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON public.tracker_records;
CREATE POLICY "Public read access" ON public.tracker_records
  FOR SELECT TO anon, authenticated USING (true);

COMMENT ON TABLE public.tracker_records IS 'Public to.atpota.tracker.{habit,target,average,project} records from the firehose. Filter by collection or kind. Full record in `record` (native jsonb).';


-- ── 2. entry_records ─────────────────────────────────────────────────────────
-- to.atpota.tracker.entry — one datapoint on a date for a habit/target/average.
-- `tracker_uri` is a durable at-uri pointing at the parent tracker (the entry
-- lexicon stores `tracker` as an at-uri STRING, not a strongRef). Only public
-- entries are ingested.
CREATE TABLE IF NOT EXISTS public.entry_records (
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

  -- Promoted, queryable columns
  tracker_uri  TEXT,        -- at-uri of the parent habit/target/average
  tracker_kind TEXT,        -- habit | target | average (denormalized routing)
  entry_date   DATE,        -- local civil date the datapoint is for
  value        BIGINT,      -- scaled int (habit 1/0)
  note         TEXT,
  visibility   TEXT,        -- always 'public' here

  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_entry_records_tracker_date ON public.entry_records(tracker_uri, entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_entry_records_did          ON public.entry_records(did);
CREATE INDEX IF NOT EXISTS idx_entry_records_entry_date   ON public.entry_records(entry_date);
CREATE INDEX IF NOT EXISTS idx_entry_records_visibility   ON public.entry_records(visibility);

ALTER TABLE public.entry_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON public.entry_records;
CREATE POLICY "Public read access" ON public.entry_records
  FOR SELECT TO anon, authenticated USING (true);

COMMENT ON TABLE public.entry_records IS 'Public to.atpota.tracker.entry datapoints from the firehose. tracker_uri points at the parent tracker (durable at-uri string). Full record in `record` (native jsonb).';


-- ── 3. challenge_records ─────────────────────────────────────────────────────
-- to.atpota.tracker.challenge — a time-boxed social challenge (phase-2 social;
-- table created now for completeness). The metric's unit is promoted from the
-- nested `metric` object.
CREATE TABLE IF NOT EXISTS public.challenge_records (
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

  -- Promoted, queryable columns
  name         TEXT,
  description  TEXT,
  rule         TEXT,        -- mostTotal | mostDaysLogged | longestStreak | firstToTarget
  unit         TEXT,        -- from metric.unit
  target_value BIGINT,      -- scaled int (firstToTarget rules)
  start_date   TIMESTAMPTZ,
  end_date     TIMESTAMPTZ,

  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_challenge_records_did      ON public.challenge_records(did);
CREATE INDEX IF NOT EXISTS idx_challenge_records_end_date ON public.challenge_records(end_date);

ALTER TABLE public.challenge_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON public.challenge_records;
CREATE POLICY "Public read access" ON public.challenge_records
  FOR SELECT TO anon, authenticated USING (true);

COMMENT ON TABLE public.challenge_records IS 'to.atpota.tracker.challenge records from the firehose (phase-2 social). unit promoted from metric.unit. Full record in `record` (native jsonb).';


-- ── 4. challenge_participant_records ──────────────────────────────────────────
-- to.atpota.tracker.challengeParticipant — written to the joiner's repo, linking
-- a participant's tracker to a challenge (phase-2 social). `challenge_uri` and
-- `tracker_uri` are durable at-uri strings.
CREATE TABLE IF NOT EXISTS public.challenge_participant_records (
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

  -- Promoted, queryable columns
  challenge_uri TEXT,       -- at-uri of the joined challenge
  tracker_uri   TEXT,       -- at-uri of the participant's tracker
  tracker_kind  TEXT,       -- habit | target | average

  record        JSONB
);
CREATE INDEX IF NOT EXISTS idx_challenge_participant_challenge ON public.challenge_participant_records(challenge_uri);
CREATE INDEX IF NOT EXISTS idx_challenge_participant_did       ON public.challenge_participant_records(did);

ALTER TABLE public.challenge_participant_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON public.challenge_participant_records;
CREATE POLICY "Public read access" ON public.challenge_participant_records
  FOR SELECT TO anon, authenticated USING (true);

COMMENT ON TABLE public.challenge_participant_records IS 'to.atpota.tracker.challengeParticipant records from the firehose (phase-2 social). challenge_uri/tracker_uri are durable at-uri strings. Full record in `record` (native jsonb).';


-- ── 5. challenge_leaderboard (materialized view) ─────────────────────────────
-- Ranks participants in each `rule='mostTotal'` challenge by the sum of their
-- own PUBLIC entries logged within the challenge window [start_date, end_date].
--
-- Join chain: participant -> challenge (the participant's challenge, rule must be
-- mostTotal) -> that participant's public entries for the participant's tracker,
-- dated within the window. Aggregated per (participant did, handle, challenge_uri).
--
-- Other rules (longestStreak / firstToTarget / mostDaysLogged) need different
-- aggregation (streak/recency math) and come in a later pass — this view covers
-- mostTotal only. `days_logged` is included as a useful tiebreaker/diagnostic.
--
-- NOTE: refreshed manually / via cron (see below); not refreshed automatically
-- until social lands. A fresh view starts empty (no participants/entries yet).
DROP MATERIALIZED VIEW IF EXISTS public.challenge_leaderboard;
CREATE MATERIALIZED VIEW public.challenge_leaderboard AS
SELECT
  p.challenge_uri,
  p.did                         AS participant_did,
  p.handle                      AS participant_handle,
  SUM(e.value)                  AS total,
  COUNT(DISTINCT e.entry_date)  AS days_logged
FROM public.challenge_participant_records p
JOIN public.challenge_records c
  ON c.uri = p.challenge_uri
 AND c.rule = 'mostTotal'
JOIN public.entry_records e
  ON e.tracker_uri = p.tracker_uri
 AND e.did = p.did                              -- the participant's own entries
 AND e.visibility = 'public'
 AND (c.start_date IS NULL OR e.entry_date >= c.start_date::date)
 AND (c.end_date   IS NULL OR e.entry_date <= c.end_date::date)
GROUP BY p.challenge_uri, p.did, p.handle
ORDER BY total DESC;

-- Unique index is REQUIRED for REFRESH MATERIALIZED VIEW CONCURRENTLY.
CREATE UNIQUE INDEX IF NOT EXISTS idx_challenge_leaderboard_unique
  ON public.challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_challenge_leaderboard_rank
  ON public.challenge_leaderboard(challenge_uri, total DESC);

-- Matviews don't honor RLS; expose it read-only to the anon/auth API roles.
GRANT SELECT ON public.challenge_leaderboard TO anon, authenticated;

COMMENT ON MATERIALIZED VIEW public.challenge_leaderboard IS 'Per-participant rollup for rule=mostTotal challenges: sum(value) as total + count(distinct entry_date) as days_logged over the participant''s public entries within the challenge window. Other rules (longestStreak/firstToTarget/mostDaysLogged) come later. Refresh CONCURRENTLY via pg_cron (commented out below).';


-- ── 6. Scheduled refresh (pg_cron) — commented out until social lands ─────────
-- When the consumer is deployed and social features go live, enable a periodic
-- refresh. Uncomment the block below (requires the pg_cron extension, available
-- on Supabase). Until then, refresh manually if you want to inspect the view:
--   REFRESH MATERIALIZED VIEW CONCURRENTLY public.challenge_leaderboard;
--
-- CREATE EXTENSION IF NOT EXISTS pg_cron;
--
-- -- Replace any existing schedule of the same name, then (re)create it.
-- SELECT cron.unschedule('refresh-challenge-leaderboard')
-- WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'refresh-challenge-leaderboard');
--
-- SELECT cron.schedule(
--   'refresh-challenge-leaderboard',
--   '*/5 * * * *',  -- every 5 minutes
--   $$ REFRESH MATERIALIZED VIEW CONCURRENTLY public.challenge_leaderboard $$
-- );
