-- ============================================================================
-- 018_referrals.sql — Referral program (trackerapp schema)
--
-- Attribution is record-based (no central account DB). A new user who arrives
-- through someone's invite link writes a to.atpota.tracker.referral record whose
-- author is the NEW user and whose `referrer` is the inviter's DID. The consumer
-- indexes it here; `trackerapp_referrals` counts referrals per referrer, and the
-- `trackerapp_levels` view (re-created below) folds a referral XP term in.
--
-- ⚠ WEIGHT PARITY: the referral XP weight (100) mirrors src/utils/leveling.js
-- `XP.referral` and referralService.REFERRAL_XP. Referrals are the one XP source
-- the client can't derive locally (they come from OTHER users' records), so the
-- AppView is authoritative for it and the client injects the count (see
-- hooks/useLeveling.js). Everything else in the levels view is unchanged from
-- 017_leveling.sql — keep the other weights in sync with that file.
--
-- Idempotent: safe to re-run. Run after 017.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── trackerapp_referral_records (singleton per user, conflict key = did) ──────
-- One row per referred user (rkey 'self'). `did` = the new user; `referrer_did`
-- = who invited them. `did`/`uri` UNIQUE so the consumer can upsert on `did` and
-- delete by `uri`.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_referral_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL UNIQUE,
  handle       TEXT,
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  referrer_did TEXT NOT NULL,
  via          TEXT,
  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_referral_records_referrer ON trackerapp.trackerapp_referral_records(referrer_did);

ALTER TABLE trackerapp.trackerapp_referral_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_referral_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_referral_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── trackerapp_referrals (view: per-referrer count + handle) ─────────────────
-- One row per referrer DID with how many people they've brought in. `handle` is
-- the referrer's own handle, resolved from any table where they appear (the
-- referral row only carries the referred user's handle).
CREATE OR REPLACE VIEW trackerapp.trackerapp_referrals AS
WITH counts AS (
  SELECT referrer_did, COUNT(*) AS referrals
  FROM trackerapp.trackerapp_referral_records
  GROUP BY referrer_did
),
ref_handles AS (
  SELECT did, MAX(handle) AS handle FROM (
    SELECT did, handle FROM trackerapp.trackerapp_tracker_records
    UNION ALL SELECT did, handle FROM trackerapp.trackerapp_entry_records
    UNION ALL SELECT did, handle FROM trackerapp.trackerapp_follow_records
  ) h
  WHERE handle IS NOT NULL AND handle <> 'unknown'
  GROUP BY did
)
SELECT c.referrer_did, rh.handle, c.referrals
FROM counts c
LEFT JOIN ref_handles rh ON rh.did = c.referrer_did;

GRANT SELECT ON trackerapp.trackerapp_referrals TO anon, authenticated;


-- ── trackerapp_levels (re-created to add a referral XP term) ─────────────────
-- Identical to 017_leveling.sql except for the `referrals` CTE, the extra
-- `+ referrals * 100` in the xp expression, and a trailing `referrals` column.
-- CREATE OR REPLACE keeps the leading columns in the same order (required); the
-- new column is appended at the end.
CREATE OR REPLACE VIEW trackerapp.trackerapp_levels AS
WITH entries AS (
  SELECT did,
    COUNT(*) FILTER (WHERE auto = FALSE) AS manual_entries,
    COUNT(*) FILTER (WHERE auto = TRUE)  AS auto_entries,
    COUNT(DISTINCT entry_date)           AS active_days
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE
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
      WHERE (m->>'done')::boolean IS TRUE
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
  -- ⚠ Weights mirror src/utils/leveling.js `XP` — keep in sync (referral = 100).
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
