-- ============================================================================
-- 022_time_substrate.sql — Time substrate (start/stop clock) (trackerapp schema)
--
-- The substrate set grows from four to FIVE: number | time | list | dataset |
-- project. A `to.atpota.tracker.time` tracker is a start/stop clock with
-- optional category buckets (`categories`, same role as the list `vocabulary`);
-- its sessions reuse to.atpota.tracker.entry with trackerKind='time', a fresh
-- TID rkey (many per day), the duration in WHOLE SECONDS as `value` (scale 0),
-- startedAt/endedAt timestamps, and an optional `choice` = category label. A
-- session crossing midnight belongs wholly to startedAt's local day. This
-- migration:
--   1. adds the promoted `categories` column to trackerapp_tracker_records,
--   2. adds promoted `started_at`/`ended_at` columns to trackerapp_entry_records,
--   3. re-creates the trackerapp_levels view so time sessions score XP
--      per active-day like list/dataset (weights UNCHANGED from 019),
--   4. rebuilds 020's challenge leaderboard with time in the SUM-scorable set
--      (time's `value` is a real duration, so SUM(value) ranks correctly).
--
-- ⚠ WEIGHT PARITY: the multipliers in the `trackerapp_levels` view below are
-- UNCHANGED from 019 and MUST stay equal to src/utils/leveling.js `XP`. Only
-- AppView-visible quantities are scored (habit streaks and dashboards aren't
-- indexed → BADGES only, never XP).
--
-- ⚠ PER-ACTIVE-DAY CONTRACT (R14, now including time): Time, List, and Dataset
-- append many TID-keyed entries per day, so entry XP is scored PER
-- (tracker, active-day), NOT per-row, for those substrates — otherwise starting
-- the clock repeatedly (or appending rows) would farm XP. Number already caps
-- at one row per (tracker, date) via its deterministic day rkey. This SQL
-- de-dupe MUST mirror the same (tracker, date) collapse in leveling.js
-- deriveStats so the AppView total and the local offline fallback stay identical.
--
-- ⚠ DEPLOY ORDER: apply THIS migration (columns must exist — db.js treats a
-- missing column as a real upsert error) BEFORE redeploying the consumer with
-- the to.atpota.tracker.time registry entry, or every time-tracker upsert (and
-- every entry upsert, which now writes started_at/ended_at) fails.
--
-- Idempotent: safe to re-run (ADD COLUMN IF NOT EXISTS / CREATE OR REPLACE).
-- Run after 019/020/021 (019 is the levels view this one supersedes).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_tracker_records — promoted time columns ─────────────────────
-- `categories` is the time tracker's category-bucket labels (the consumer's
-- time `derive` promotes it out of the record jsonb). Left nullable, like the
-- other substrates' shape-specific columns. `kind` now spans five substrates.
ALTER TABLE trackerapp.trackerapp_tracker_records
  ADD COLUMN IF NOT EXISTS categories JSONB;

COMMENT ON COLUMN trackerapp.trackerapp_tracker_records.kind
  IS 'substrate: number | time | list | dataset | project';


-- ── 2. trackerapp_entry_records — session start/stop instants ─────────────────
-- Promoted from time entries (null for every other substrate). `value` holds
-- the session duration in whole seconds (scale 0); `choice` doubles as the
-- session's category label (same column the list choice input uses).
ALTER TABLE trackerapp.trackerapp_entry_records
  ADD COLUMN IF NOT EXISTS started_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ended_at   TIMESTAMPTZ;


-- ── 3. trackerapp_levels (re-created: time scores per active-day) ─────────────
-- ONE semantic change vs 019: 'time' joins the list/dataset many-per-day
-- de-dupe branch, so time sessions score XP per (tracker, active-day), not per
-- session (R14 — clocking many sessions a day can't farm XP). Every weight is
-- IDENTICAL to 019 and still mirrors src/utils/leveling.js `XP` (which applies
-- the same (tracker, date) collapse to time entries).
CREATE OR REPLACE VIEW trackerapp.trackerapp_levels AS
WITH entry_rows AS (
  -- Time/List/Dataset: collapse to one row per (tracker, active-day) so
  -- many-per-day TID entries can't farm XP (R14; mirrors leveling.js
  -- deriveStats de-dupe).
  SELECT DISTINCT did, tracker_uri, entry_date, auto
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE                 -- imported history never earns XP
    AND tracker_kind IN ('time', 'list', 'dataset')
  UNION ALL
  -- Number (and any legacy/unknown kind): already one row per (tracker, date)
  -- via the deterministic day rkey — count each row as-is.
  SELECT did, tracker_uri, entry_date, auto
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE
    AND (tracker_kind IS NULL OR tracker_kind NOT IN ('time', 'list', 'dataset'))
),
entries AS (
  SELECT did,
    COUNT(*) FILTER (WHERE auto = FALSE) AS manual_entries,
    COUNT(*) FILTER (WHERE auto = TRUE)  AS auto_entries,
    COUNT(DISTINCT entry_date)           AS active_days
  FROM entry_rows
  GROUP BY did
),
trackers AS (
  SELECT did,
    COUNT(*) AS trackers,
    COALESCE(SUM((
      SELECT COUNT(*)
      FROM jsonb_array_elements(
        CASE WHEN jsonb_typeof(milestones) = 'array' THEN milestones ELSE '[]'::jsonb END
      ) m
      -- Manual milestones only: linked rows (trackerUri set) store no `done`
      -- and earn no XP (parity with leveling.js `m.done && !m.trackerUri`).
      WHERE (m->>'done')::boolean IS TRUE
        AND (m->>'trackerUri') IS NULL
    )), 0) AS milestones
  FROM trackerapp.trackerapp_tracker_records
  GROUP BY did
),
folders    AS (SELECT did, COUNT(*) AS folders            FROM trackerapp.trackerapp_folder_records GROUP BY did),
challenges AS (SELECT did, COUNT(*) AS challenges_created FROM trackerapp.trackerapp_challenge_records GROUP BY did),
parts      AS (SELECT did, COUNT(*) AS challenges_joined  FROM trackerapp.trackerapp_challenge_participant_records GROUP BY did),
follows    AS (SELECT did, COUNT(*) AS follows            FROM trackerapp.trackerapp_follow_records GROUP BY did),
likes      AS (SELECT did, COUNT(*) AS likes              FROM trackerapp.trackerapp_like_records GROUP BY did),
referrals  AS (SELECT referrer_did AS did, COUNT(*) AS referrals FROM trackerapp.trackerapp_referral_records GROUP BY referrer_did),
handles AS (
  SELECT did, MAX(handle) AS handle FROM (
    SELECT did, handle FROM trackerapp.trackerapp_tracker_records
    UNION ALL SELECT did, handle FROM trackerapp.trackerapp_entry_records
    UNION ALL SELECT did, handle FROM trackerapp.trackerapp_follow_records
  ) h
  WHERE handle IS NOT NULL AND handle <> 'unknown'
  GROUP BY did
),
universe AS (
  SELECT did FROM entries
  UNION SELECT did FROM trackers
  UNION SELECT did FROM folders
  UNION SELECT did FROM challenges
  UNION SELECT did FROM parts
  UNION SELECT did FROM follows
  UNION SELECT did FROM likes
  UNION SELECT did FROM referrals
)
SELECT
  u.did,
  COALESCE(pr.handle, h.handle)      AS handle,
  COALESCE(e.manual_entries, 0)      AS manual_entries,
  COALESCE(e.auto_entries, 0)        AS auto_entries,
  COALESCE(e.active_days, 0)         AS active_days,
  COALESCE(t.milestones, 0)          AS milestones,
  COALESCE(t.trackers, 0)            AS trackers,
  COALESCE(f.folders, 0)             AS folders,
  COALESCE(c.challenges_created, 0)  AS challenges_created,
  COALESCE(p.challenges_joined, 0)   AS challenges_joined,
  COALESCE(fo.follows, 0)            AS follows,
  COALESCE(li.likes, 0)             AS likes,
  pr.equipped_badge,
  -- ⚠ Weights mirror src/utils/leveling.js `XP` — keep in sync. `referrals` is an
  -- AppView-only term (the client can't see its own referral count offline), like
  -- in 018_referrals; every other term also matches the leveling.js de-dupe rules.
  ( COALESCE(e.manual_entries, 0)     * 12
  + COALESCE(e.auto_entries, 0)       * 3
  + COALESCE(e.active_days, 0)        * 4
  + COALESCE(t.milestones, 0)         * 30
  + COALESCE(t.trackers, 0)           * 20
  + COALESCE(f.folders, 0)            * 8
  + COALESCE(c.challenges_created, 0) * 50
  + COALESCE(p.challenges_joined, 0)  * 30
  + COALESCE(fo.follows, 0)           * 6
  + COALESCE(li.likes, 0)            * 2
  + COALESCE(rf.referrals, 0)         * 100
  ) AS xp,
  COALESCE(rf.referrals, 0)           AS referrals
FROM universe u
LEFT JOIN entries    e  ON e.did  = u.did
LEFT JOIN trackers   t  ON t.did  = u.did
LEFT JOIN folders    f  ON f.did  = u.did
LEFT JOIN challenges c  ON c.did  = u.did
LEFT JOIN parts      p  ON p.did  = u.did
LEFT JOIN follows    fo ON fo.did = u.did
LEFT JOIN likes      li ON li.did = u.did
LEFT JOIN referrals  rf ON rf.did = u.did
LEFT JOIN handles    h  ON h.did  = u.did
LEFT JOIN trackerapp.trackerapp_progress_records pr ON pr.did = u.did;

GRANT SELECT ON trackerapp.trackerapp_levels TO anon, authenticated;


-- ── 4. Challenge leaderboard — time joins the SUM-scorable substrates ─────────
-- Unlike list entries (value = 1, a count) and dataset rows (value = null),
-- time sessions carry a REAL quantity in `value` — the duration in whole
-- seconds — so SUM(e.value) totals are meaningful and INTENTIONAL for time: a
-- "most time logged" reach challenge sums correctly, exactly like a number
-- tracker, and streak challenges rank on DISTINCT active days. This re-creates
-- 020's trackerapp_challenge_leaderboard verbatim with ONE semantic change:
-- 'time' added to the SUM-scorable substrate filter. dataset/project and
-- range/limit ordering stay DEFERRED (on-device self-progress), as in 020.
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
 -- Only number/time/list are SUM-scorable; dataset/project fall through to
 -- on-device self-progress (time's value = duration seconds sums like number).
 AND c.substrate IN ('number', 'time', 'list')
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
