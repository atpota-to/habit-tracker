-- ============================================================================
-- 026_routes.sql — Routes: a workout's public route on its entry row (trackerapp schema)
--
-- Decision D-28, plan item P8.6. A workout tracker (a dataset with entryMode
-- 'workout') keeps no route until its owner turns routes on (the tracker's
-- `routes.visibility`, public or private). A PUBLIC route rides the public
-- entry as `route: { polyline, trimmed }`: a simplified line (Google's
-- encoded polyline, precision 5, at most a few hundred points), never the
-- full track, with the first and last 500 m cut off before it was written.
-- A PRIVATE route is never in an entry: it lives only in the entry's part in
-- the owner's personal space, which no firehose carries, so no AppView row
-- ever holds one. This migration:
--   1. adds a promoted, nullable `route` column to trackerapp_entry_records
--      holding the public route's polyline only (nothing else of the route,
--      no point, no time),
--   2. backfills it from `record` for rows indexed before this migration (a
--      no-op today: no route has been indexed yet).
-- No index, no view, no RLS and no levels change: a route is no figure, so
-- XP, standings and the leaderboard are untouched.
--
-- ⚠ DEPLOY ORDER: apply THIS migration BEFORE redeploying the consumer with
-- the route mapping (jetstream-consumer/src/collections.js promotes `route`
-- on every entry). db.js skips only a missing TABLE; a missing column comes
-- back PGRST204 and fails EVERY entry upsert, workouts or not.
--
-- Idempotent: safe to re-run (ADD COLUMN IF NOT EXISTS, a guarded UPDATE).
-- Run after 025.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. The promoted column ───────────────────────────────────────────────────
-- Promoted by the consumer's entry `derive` (NULL for every entry without a
-- public route). One statement on one line: the preview harness's fake
-- AppView reads its column contract from these lines
-- (scripts/preview/appview.mjs#sqlColumns).
ALTER TABLE trackerapp.trackerapp_entry_records ADD COLUMN IF NOT EXISTS route TEXT;

COMMENT ON COLUMN trackerapp.trackerapp_entry_records.route
  IS 'a workout entry''s PUBLIC route as Google''s encoded polyline (precision 5), the first and last 500 m already cut off; the polyline only (record->''route''->>''polyline''), NULL when the entry has none. A private route is never in an entry, so never here (D-28).';


-- ── 2. Backfill rows indexed before this migration ───────────────────────────
-- Mirrors the consumer's mapping: the polyline when the record's route holds
-- one as a string. Guarded on `route IS NULL`, so a re-run touches nothing.
UPDATE trackerapp.trackerapp_entry_records
   SET route = record->'route'->>'polyline'
 WHERE route IS NULL
   AND jsonb_typeof(record->'route'->'polyline') = 'string';
