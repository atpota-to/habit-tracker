-- ============================================================================
-- 023_game_substrate.sql — Game / score substrate (scorecard matches) (trackerapp)
--
-- The substrate set grows from five to SIX: number | time | list | dataset |
-- game | project. A `to.atpota.tracker.game` tracker is a scorecard: a per-round
-- schema (`round_fields`), a `scoring` rule (which field totals the match + who
-- wins), and a `format` (solo|versus). Its matches reuse to.atpota.tracker.entry
-- with trackerKind='game', a fresh TID rkey (many matches per day), the rounds in
-- `rounds` (#round[]), an optional head-to-head `opponent`, a `result`
-- (win|loss|draw), startedAt/endedAt (endedAt absent = in progress), and an
-- OPTIONAL denormalized session total in `value`. This migration:
--   1. adds promoted `format`/`round_fields`/`scoring` columns to
--      trackerapp_tracker_records,
--   2. adds promoted `rounds`/`opponent`/`result` columns to
--      trackerapp_entry_records (started_at/ended_at already exist from 022),
--   3. re-creates the trackerapp_levels view so game matches score XP per
--      active-day like time/list/dataset (weights UNCHANGED from 022).
--
-- The challenge leaderboard is NOT touched: game stays OUT of the SUM-scorable
-- substrate set (number|time|list in 022), so game-challenge standings are
-- on-device self-progress, exactly like dataset/project.
--
-- ⚠ WEIGHT PARITY: the multipliers in the `trackerapp_levels` view below are
-- UNCHANGED from 022 and MUST stay equal to src/utils/leveling.js `XP`.
--
-- ⚠ PER-ACTIVE-DAY CONTRACT (R14, now including game): Time, List, Dataset & Game
-- append many TID-keyed entries per day, so entry XP is scored PER
-- (tracker, active-day), NOT per-row, for those substrates — otherwise playing
-- many matches a day (or appending rows) would farm XP. This SQL de-dupe MUST
-- mirror the same (tracker, date) collapse in leveling.js deriveStats.
--
-- ⚠ DEPLOY ORDER: apply THIS migration (columns must exist — db.js treats a
-- missing column as a real upsert error) BEFORE redeploying the consumer with
-- the to.atpota.tracker.game registry entry, or every game-tracker upsert (and
-- every entry upsert, which now writes rounds/opponent/result) fails.
--
-- Idempotent: safe to re-run (ADD COLUMN IF NOT EXISTS / CREATE OR REPLACE).
-- Run after 019/020/021/022 (022 is the levels view this one supersedes).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_tracker_records — promoted game columns ─────────────────────
-- `format` (solo|versus), `round_fields` (#field[] per-round schema), and
-- `scoring` ({key,aggregation,direction}) are promoted from the game record's
-- jsonb by the consumer's game `derive`. Left nullable, like the other
-- substrates' shape-specific columns. (`rollups`/`goal` columns already exist.)
-- `kind` now spans six substrates.
ALTER TABLE trackerapp.trackerapp_tracker_records
  ADD COLUMN IF NOT EXISTS format       TEXT,
  ADD COLUMN IF NOT EXISTS round_fields JSONB,
  ADD COLUMN IF NOT EXISTS scoring      JSONB;

COMMENT ON COLUMN trackerapp.trackerapp_tracker_records.kind
  IS 'substrate: number | time | list | dataset | game | project';


-- ── 2. trackerapp_entry_records — game session columns ────────────────────────
-- Promoted from game entries (null for every other substrate). `rounds` holds
-- the match rounds (#round[]); `opponent` the head-to-head label; `result` the
-- win|loss|draw outcome. started_at/ended_at (the match interval) already exist
-- from 022. `value` may carry the denormalized session total (out of the
-- SUM-scorable leaderboard set, so it never skews cross-user totals).
ALTER TABLE trackerapp.trackerapp_entry_records
  ADD COLUMN IF NOT EXISTS rounds   JSONB,
  ADD COLUMN IF NOT EXISTS opponent TEXT,
  ADD COLUMN IF NOT EXISTS result   TEXT;


-- ── 3. trackerapp_levels (re-created: game scores per active-day) ─────────────
-- ONE semantic change vs 022: 'game' joins the time/list/dataset many-per-day
-- de-dupe branch, so game matches score XP per (tracker, active-day), not per
-- match (R14 — playing many matches a day can't farm XP). Every weight is
-- IDENTICAL to 022 and still mirrors src/utils/leveling.js `XP`.
CREATE OR REPLACE VIEW trackerapp.trackerapp_levels AS
WITH entry_rows AS (
  -- Time/List/Dataset/Game: collapse to one row per (tracker, active-day) so
  -- many-per-day TID entries can't farm XP (R14; mirrors leveling.js
  -- deriveStats de-dupe).
  SELECT DISTINCT did, tracker_uri, entry_date, auto
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE                 -- imported history never earns XP
    AND tracker_kind IN ('time', 'list', 'dataset', 'game')
  UNION ALL
  -- Number (and any legacy/unknown kind): already one row per (tracker, date)
  -- via the deterministic day rkey — count each row as-is.
  SELECT did, tracker_uri, entry_date, auto
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE
    AND (tracker_kind IS NULL OR tracker_kind NOT IN ('time', 'list', 'dataset', 'game'))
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
  -- ⚠ Weights mirror src/utils/leveling.js `XP` — keep in sync.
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
