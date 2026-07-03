-- ============================================================================
-- 019_substrate_recut.sql — Substrate × input × goal recut (trackerapp schema)
--
-- Runs AFTER 018_referrals.sql: both re-create the trackerapp_levels view, so
-- this one wins (last CREATE OR REPLACE) and therefore folds in BOTH the referral
-- XP term (from 018) AND the substrate per-active-day de-dupe. It also references
-- trackerapp_referral_records, which 018 creates — hence 019 must run after 018.
--
-- The tracker model was recut from five kinds (habit/target/average/logbook/
-- project) into FOUR substrates: number | list | dataset | project. Input method
-- (toggle/counter/value/rating/timer, note/composer/choice, form) and the goal
-- live on the record now, not in the kind. This migration widens the AppView
-- ingest tables for the promoted columns the consumer writes, rewrites the
-- leveling view for the new per-active-day XP rule, and clears the retired-NSID
-- rows so the redeployed consumer re-indexes clean.
--
-- The `tracker_kind` entry column and the `kind` tracker column now carry the
-- SUBSTRATE string (number|list|dataset|project) — the field names are kept to
-- avoid a firehose/column rename (R3).
--
-- ⚠ WEIGHT PARITY: the multipliers in the `trackerapp_levels` view below MUST
-- stay equal to src/utils/leveling.js `XP`. Only AppView-visible quantities are
-- scored (habit streaks and dashboards aren't indexed → BADGES only, never XP).
--
-- ⚠ PER-ACTIVE-DAY CONTRACT (R14): List and Dataset append many TID-keyed
-- entries per day, so entry XP is scored PER (tracker, active-day), NOT per-row,
-- for those substrates — otherwise appending rows would farm XP. Number already
-- caps at one row per (tracker, date) via its deterministic day rkey. This SQL
-- de-dupe MUST mirror the same (tracker, date) collapse in leveling.js
-- deriveStats so the AppView total and the local offline fallback stay identical.
--
-- ⚠ DEPLOY ORDER: apply THIS migration (columns must exist — db.js treats a
-- missing column as a real upsert error) BEFORE redeploying the consumer, then
-- cut over the frontend / MCP NSIDs in lockstep.
--
-- Idempotent: safe to re-run (ADD COLUMN IF NOT EXISTS / CREATE OR REPLACE). The
-- TRUNCATE is a one-time cutover of stale retired-NSID rows (no real data yet).
-- Run after 010, 014, 015, 017.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_tracker_records — promoted substrate/input/goal columns ─────
-- The consumer's per-substrate `derive` promotes these out of the record jsonb.
-- Left nullable; old kind-specific columns stay nullable too. `kind` now carries
-- the substrate.
ALTER TABLE trackerapp.trackerapp_tracker_records
  ADD COLUMN IF NOT EXISTS input_method TEXT,
  ADD COLUMN IF NOT EXISTS goal         JSONB,
  ADD COLUMN IF NOT EXISTS rating       JSONB,
  ADD COLUMN IF NOT EXISTS vocabulary   JSONB,
  ADD COLUMN IF NOT EXISTS fields       JSONB,
  ADD COLUMN IF NOT EXISTS rollups      JSONB;

COMMENT ON COLUMN trackerapp.trackerapp_tracker_records.kind
  IS 'substrate: number | list | dataset | project';


-- ── 2. trackerapp_entry_records — choice + structured field values ────────────
-- `choice` is the picked List-choice label; `fields` is the Dataset row's
-- #fieldValue array. `value` is now optional (List = 1, Dataset = null) — the
-- mapper writes null for dataset rows.
ALTER TABLE trackerapp.trackerapp_entry_records
  ADD COLUMN IF NOT EXISTS choice TEXT,
  ADD COLUMN IF NOT EXISTS fields JSONB;


-- ── 3. trackerapp_levels (rewrite: linked-milestone XP + per-active-day) ──────
-- Two changes vs 017, both for parity with src/utils/leveling.js:
--   (a) milestones CTE additionally requires (m->>'trackerUri') IS NULL, so
--       LINKED milestones (completion derived from another tracker's goal) earn
--       NO XP — only manually-completed milestones score, matching the client's
--       `m.done && !m.trackerUri` rule.
--   (b) entry XP de-dupes (tracker_uri, entry_date) for list/dataset (value=1/
--       null, many-per-day) so appending rows scores per active-day, not per
--       row (R14). Number rows are already unique per (tracker, date) and pass
--       through unchanged.
-- Weights are UNCHANGED from 017 and still mirror leveling.js `XP`.
CREATE OR REPLACE VIEW trackerapp.trackerapp_levels AS
WITH entry_rows AS (
  -- List/Dataset: collapse to one row per (tracker, active-day) so many-per-day
  -- TID entries can't farm XP (R14; mirrors leveling.js deriveStats de-dupe).
  SELECT DISTINCT did, tracker_uri, entry_date, auto
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE                 -- imported history never earns XP
    AND tracker_kind IN ('list', 'dataset')
  UNION ALL
  -- Number (and any legacy/unknown kind): already one row per (tracker, date)
  -- via the deterministic day rkey — count each row as-is.
  SELECT did, tracker_uri, entry_date, auto
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE
    AND (tracker_kind IS NULL OR tracker_kind NOT IN ('list', 'dataset'))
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


-- ── 4. Cutover: drop stale retired-NSID rows ──────────────────────────────────
-- The consumer previously indexed to.atpota.tracker.{habit,target,average,
-- logbook} records; those NSIDs are gone. Old rows won't self-clear, and there's
-- no real production data yet, so truncate and let the redeployed consumer
-- re-index the substrate records clean. (Run once at cutover.)
TRUNCATE trackerapp.trackerapp_tracker_records, trackerapp.trackerapp_entry_records;


-- ── 5. Structured (Dataset) GIN indexes — deferred ────────────────────────────
-- Dataset analytics (field series, rollups, choice distribution) run CLIENT-SIDE
-- today against the record jsonb, so the AppView doesn't query `fields` yet.
-- Enable these when server-side structured queries land.
-- CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_fields
--   ON trackerapp.trackerapp_tracker_records USING GIN (fields);
-- CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_fields
--   ON trackerapp.trackerapp_entry_records USING GIN (fields);


-- ── 6. Note: 010 challenge leaderboard SUM(e.value) is unaffected ─────────────
-- trackerapp_challenge_leaderboard (010) totals SUM(e.value). Challenges stay
-- Number-only (isChallengeEligible === 'number'), so List entries (value = 1)
-- and Dataset entries (value = null) never join a challenge and can't skew the
-- leaderboard sum. No change needed there.
