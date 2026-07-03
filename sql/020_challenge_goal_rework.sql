-- ============================================================================
-- 020_challenge_goal_rework.sql — Goal-driven, all-substrate challenges
--   (trackerapp schema)
--
-- The tracker recut made trackers substrate × input × optional goal. Challenges
-- now follow: a challenge is built around one `substrate` and an embedded `goal`
-- (the same #goal shape trackers use) plus a cloneable `template`; the retired
-- `rule`/`targetValue`/`metric` model is gone. This migration:
--   1. adds substrate/goal/template columns to trackerapp_challenge_records,
--   2. rebuilds the leaderboard materialized view to be GOAL-DRIVEN for the
--      SQL-feasible cases (number/list), documenting the deferred cases.
--
-- Idempotent: safe to re-run. Run after 010/012. The whole leaderboard is dark
-- until the jetstream consumer is deployed; this is forward-prep that keeps the
-- SQL⇄JS ranking contract honest (mirrors src/utils/goals.js deriveGoalStatus).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- New goal-driven columns. Old rule/target_value/unit columns are left in place
-- (nullable, no longer populated by the consumer) so this is non-destructive.
ALTER TABLE trackerapp.trackerapp_challenge_records ADD COLUMN IF NOT EXISTS substrate TEXT;
ALTER TABLE trackerapp.trackerapp_challenge_records ADD COLUMN IF NOT EXISTS goal      JSONB;
ALTER TABLE trackerapp.trackerapp_challenge_records ADD COLUMN IF NOT EXISTS template  JSONB;

-- ── Goal-driven leaderboard ──────────────────────────────────────────────────
-- Ranking is derived from the challenge's goal type, mirroring deriveGoalStatus:
--   • reach  → rank by `total`       (SUM of per-day values; list value=1 ⇒ count)
--   • streak → rank by `days_logged` (DISTINCT active days ≈ consecutive-day proxy)
-- Both measures are computed for every row so the surface query can ORDER BY the
-- one named by `rank_by`.
--
-- SQL-feasible substrates ONLY: number (per-day scaled value) and list (value=1).
--   • dataset entries OMIT `value` (field/rollup/count scoring needs JSONB field
--     aggregation) — DEFERRED; ranked on-device via deriveGoalStatus for now.
--   • project has no entries (milestone completion) — DEFERRED; on-device only.
--   • range / limit ordering (adherence / lowest-under) — DEFERRED; on-device.
-- The client treats those substrates/goal-types as self-progress-only until a
-- later migration adds JSONB-field aggregation.
DROP MATERIALIZED VIEW IF EXISTS trackerapp.trackerapp_challenge_leaderboard;
CREATE MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard AS
SELECT
  p.challenge_uri,
  p.did                         AS participant_did,
  p.handle                      AS participant_handle,
  SUM(e.value)                  AS total,
  COUNT(DISTINCT e.entry_date)  AS days_logged,
  CASE WHEN (c.goal->>'type') = 'streak' THEN 'days_logged' ELSE 'total' END AS rank_by
FROM trackerapp.trackerapp_challenge_participant_records p
JOIN trackerapp.trackerapp_challenge_records c
  ON c.uri = p.challenge_uri
 -- Only number/list are SUM-scorable; dataset/project fall through to on-device.
 AND c.substrate IN ('number', 'list')
 -- allowlist is advisory: enforce it here so only invited DIDs are scored.
 AND (c.allowlist IS NULL OR jsonb_array_length(c.allowlist) = 0 OR c.allowlist ? p.did)
JOIN trackerapp.trackerapp_entry_records e
  ON e.tracker_uri = p.tracker_uri
 AND e.did = p.did
 -- enrollment is the grant: count entries regardless of the tracker's global
 -- visibility (an unlisted tracker enrolled in a challenge still counts).
 AND (c.start_date IS NULL OR e.entry_date >= c.start_date::date)
 AND (c.end_date   IS NULL OR e.entry_date <= c.end_date::date)
GROUP BY p.challenge_uri, p.did, p.handle, c.goal;

CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_unique
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_total
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, total DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_days
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, days_logged DESC);

GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;

-- Refresh manually while iterating, or via pg_cron once social lands:
--   REFRESH MATERIALIZED VIEW CONCURRENTLY trackerapp.trackerapp_challenge_leaderboard;
