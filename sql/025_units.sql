-- ============================================================================
-- 025_units.sql — Units: what a tracker measures (trackerapp schema)
--
-- Decisions D-24 and D-25, plan item P8.1. A number tracker entered as an
-- amount (inputMethod 'value', not connected to another app) may name a
-- `dimension` (distance | elevation | length | mass | volume | temperature |
-- speed). Its entries are then stored in that dimension's BASE unit at a fixed
-- scale (distance and elevation: metres at scale 3; length: metres at scale 4;
-- mass: grams at scale 1; volume: millilitres at scale 1; temperature: °C at
-- scale 2; speed: metres a second at scale 3), and the record's own
-- `unit`/`scale` hold that base unit and scale. `unitOverride` is the owner's
-- display pin (a swimmer's yards); it never changes what is stored. A
-- challenge's `template.dimension` says the same of the challenge's figure
-- (a template never carries a pin). Each viewer reads every figure in their
-- own system (D-25); the conversion happens in the app, never here. This
-- migration:
--   1. adds promoted `dimension`/`unit_override` columns to
--      trackerapp_tracker_records and a promoted `dimension` column to
--      trackerapp_challenge_records,
--   2. backfills them from `record`/`template` for rows indexed before this
--      migration (a no-op today: nothing measured has been indexed yet),
--   3. rebuilds the challenge leaderboard so standings leave out a tracker
--      whose dimension doesn't match the challenge's (D-25), keeping the
--      board the AppView has (one row per participant, the newest record; a
--      non-array allowlist read as none; the `score` column).
--
-- The SQL converts NOTHING: every measured figure is already a base-unit
-- integer at the dimension's fixed scale, so SUM(e.value) totals a measured
-- challenge exactly as it totals a free-text one. Dataset columns and rollups
-- carry their `dimension`/`unitOverride` inside the `fields`/`rollups` jsonb;
-- entry rows and the discovery view (014) are unchanged.
--
-- ⚠ DEPLOY ORDER: apply THIS migration BEFORE redeploying the consumer with
-- the units mapping (jetstream-consumer/src/collections.js promotes
-- `dimension`/`unit_override` on every number tracker and `dimension` on every
-- challenge). db.js skips only a missing TABLE; a missing column comes back
-- PGRST204 and fails every number-tracker and challenge upsert.
--
-- Idempotent: safe to re-run (ADD COLUMN IF NOT EXISTS, guarded UPDATEs,
-- DROP … IF EXISTS / CREATE). Run after 022/023 (022 is the leaderboard this
-- one supersedes; 023 leaves it alone). Nothing depends on the leaderboard,
-- so the DROP needs no CASCADE.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. Promoted columns ───────────────────────────────────────────────────────
-- Promoted by the consumer's number and challenge `derive` (NULL for free text
-- and for every other substrate). Left nullable, like the other promoted
-- columns. One statement per column: the preview harness's fake AppView reads
-- its column contract from these lines (scripts/preview/appview.mjs#sqlColumns).
ALTER TABLE trackerapp.trackerapp_tracker_records ADD COLUMN IF NOT EXISTS dimension TEXT;
ALTER TABLE trackerapp.trackerapp_tracker_records ADD COLUMN IF NOT EXISTS unit_override TEXT;
ALTER TABLE trackerapp.trackerapp_challenge_records ADD COLUMN IF NOT EXISTS dimension TEXT;

COMMENT ON COLUMN trackerapp.trackerapp_tracker_records.dimension
  IS 'what a number tracker measures: distance | elevation | length | mass | volume | temperature | speed; only for an amount (inputMethod value) that is not connected, NULL for free text (D-24). Its entries are then stored in the dimension''s base unit at a fixed scale, and `unit`/`scale` in `record` are the base unit and scale.';
COMMENT ON COLUMN trackerapp.trackerapp_tracker_records.unit_override
  IS 'the owner''s display unit on a measured tracker (unitOverride, e.g. yd on a metric account); never changes stored values, NULL when absent or free text (D-24, D-25).';
COMMENT ON COLUMN trackerapp.trackerapp_challenge_records.dimension
  IS 'template.dimension: what the challenge''s figure measures (an amount only), NULL for free text; the leaderboard scores only trackers of the same dimension (D-25).';


-- ── 2. Backfill rows indexed before this migration ───────────────────────────
-- Mirrors the consumer's mapping (and src/utils/units.js#measureOf): a number
-- tracker measures only as an amount that isn't connected. Guarded on
-- `dimension IS NULL`, so a re-run touches nothing.
UPDATE trackerapp.trackerapp_tracker_records
   SET dimension     = record->>'dimension',
       unit_override = record->>'unitOverride'
 WHERE dimension IS NULL
   AND collection = 'to.atpota.tracker.number'
   AND record->>'dimension' IN ('distance', 'elevation', 'length', 'mass', 'volume', 'temperature', 'speed')
   AND COALESCE(record->>'inputMethod', 'value') = 'value'
   AND NOT (record ? 'connection');

UPDATE trackerapp.trackerapp_challenge_records
   SET dimension = template->>'dimension'
 WHERE dimension IS NULL
   AND template->>'dimension' IN ('distance', 'elevation', 'length', 'mass', 'volume', 'temperature', 'speed')
   AND COALESCE(template->>'inputMethod', 'value') = 'value';


-- ── 3. Challenge leaderboard — a tracker of another dimension is left out ─────
-- Re-creates the challenge leaderboard as the AppView already has it (022's
-- sums, one participant row per (challenge, DID), the newest; an allowlist
-- read only when it is an array; and a `score` column, the measure the board
-- ranks by) with ONE semantic change (D-25): the challenge join also requires
-- the participant's tracker to measure what the challenge measures. A scalar
-- subquery, so the GROUP BY and the row shape don't change:
--   • a measured challenge scores only trackers of its dimension (5 km and
--     5 kg never sum together; every figure is already in the base unit),
--   • a free-text challenge scores only free-text trackers, as today,
--   • time and list challenges are NULL on both sides and unchanged,
--   • an unindexed tracker passes a free-text challenge (NULL = NULL, as
--     before) and waits on a measured one until the consumer indexes it.
-- Nothing converts: totals are base-unit integers at the dimension's scale.
-- dataset/project and range/limit ordering stay DEFERRED (on-device
-- self-progress), as in 020/022.
DROP MATERIALIZED VIEW IF EXISTS trackerapp.trackerapp_challenge_leaderboard;
CREATE MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard AS
WITH participants AS (
  -- One per (challenge, DID): the newest participant record, so extra records
  -- for the same challenge neither multiply the total nor split one person
  -- into two rows on the unique index.
  SELECT DISTINCT ON (challenge_uri, did) challenge_uri, did, handle, tracker_uri
  FROM trackerapp.trackerapp_challenge_participant_records
  WHERE challenge_uri IS NOT NULL AND tracker_uri IS NOT NULL
  ORDER BY challenge_uri, did, created_at DESC NULLS LAST, id DESC
),
board AS (
  SELECT
    p.challenge_uri,
    p.did                         AS participant_did,
    MAX(p.handle)                 AS participant_handle,
    SUM(e.value)                  AS total,
    COUNT(DISTINCT e.entry_date)  AS days_logged,
    CASE WHEN (c.goal->>'type') = 'streak' THEN 'days_logged' ELSE 'total' END AS rank_by
  FROM participants p
  JOIN trackerapp.trackerapp_challenge_records c
    ON c.uri = p.challenge_uri
   -- Only number/time/list are SUM-scorable; dataset/project fall through to
   -- on-device self-progress (time's value = duration seconds sums like number).
   AND c.substrate IN ('number', 'time', 'list')
   -- allowlist is advisory: enforce it here so only invited DIDs are scored. A
   -- non-array allowlist reads as no list (as the app reads it), inside a CASE
   -- so jsonb_array_length never sees a scalar.
   AND CASE
         WHEN jsonb_typeof(c.allowlist) = 'array'
           THEN jsonb_array_length(c.allowlist) = 0 OR c.allowlist ? p.did
         ELSE TRUE
       END
   -- D-25: only a tracker measuring the challenge's dimension counts (NULL on
   -- both sides for free text, time and list).
   AND (SELECT t.dimension FROM trackerapp.trackerapp_tracker_records t WHERE t.uri = p.tracker_uri) IS NOT DISTINCT FROM c.dimension
  JOIN trackerapp.trackerapp_entry_records e
    ON e.tracker_uri = p.tracker_uri
   AND e.did = p.did
   -- enrollment is the grant: count entries regardless of the tracker's global
   -- visibility (an unlisted tracker enrolled in a challenge still counts).
   AND (c.start_date IS NULL OR e.entry_date >= c.start_date::date)
   AND (c.end_date   IS NULL OR e.entry_date <= c.end_date::date)
  GROUP BY p.challenge_uri, p.did, c.goal
)
SELECT
  challenge_uri,
  participant_did,
  participant_handle,
  total,
  days_logged,
  rank_by,
  -- The board's own measure, so a read can ORDER BY it and get the leaders first.
  CASE WHEN rank_by = 'days_logged' THEN days_logged::numeric ELSE total END AS score
FROM board;

CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_unique
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_total
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, total DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_days
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, days_logged DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_score
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, score DESC NULLS LAST);

GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;

-- Refresh manually while iterating, or via pg_cron once social lands:
--   REFRESH MATERIALIZED VIEW CONCURRENTLY trackerapp.trackerapp_challenge_leaderboard;
