-- ============================================================================
-- 017_leveling.sql — Account leveling / XP (trackerapp schema)
--
-- Makes the AppView the SOURCE OF TRUTH for a user's level/XP. The number is
-- DERIVED, not stored: `trackerapp_levels` is a view that sums each DID's
-- already-indexed activity records with a fixed weight table, exactly mirroring
-- the client's src/utils/leveling.js `XP` map. Because the consumer ingests
-- records of ALL visibilities (see 010/collections.js), this count matches what
-- the client would derive locally — the client uses its local derivation only as
-- an offline / pre-deploy fallback and reconciles to this once online.
--
-- Also adds `trackerapp_progress_records` — the singleton to.atpota.tracker.
-- progress record per user (rkey 'self'), holding the NON-derivable bits: the
-- equipped-badge flair id and a claimedLevel bookkeeping value. The consumer
-- upserts it on `did` (one row per user). We surface `equipped_badge` on the
-- levels view so a single read yields another user's level + flair together.
--
-- ⚠ WEIGHT PARITY: the multipliers in the `xp` expression below MUST stay equal
-- to src/utils/leveling.js `XP`. Only AppView-visible quantities are scored
-- (habit streaks and dashboards aren't indexed, so they drive BADGES client-side
-- only, never XP) — that's what keeps the two sides identical.
--
-- Idempotent: safe to re-run. Run after 010 and 014.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── trackerapp_progress_records (singleton per user, conflict key = did) ──────
-- One row per DID (rkey is the literal 'self'). `did` is UNIQUE so the consumer
-- can upsert on it (conflictKey:'did'); `uri` is unique too for delete-by-uri.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_progress_records (
  id             BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did            TEXT NOT NULL UNIQUE,
  handle         TEXT,
  collection     TEXT NOT NULL,
  type           TEXT,
  cid            TEXT,
  uri            TEXT NOT NULL UNIQUE,
  created_at     TIMESTAMPTZ,
  updated_at     TIMESTAMPTZ,
  indexed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  equipped_badge TEXT,
  claimed_level  INT,
  record         JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_progress_records_did ON trackerapp.trackerapp_progress_records(did);

ALTER TABLE trackerapp.trackerapp_progress_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_progress_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_progress_records
  FOR SELECT TO anon, authenticated USING (true);


-- ── trackerapp_levels (view: per-DID XP, handle, equipped flair) ─────────────
-- Aggregates every DID that appears in any scored table. Cheap for the current
-- data volume; if it grows, convert to a MATERIALIZED VIEW refreshed on a timer
-- (like trackerapp_challenge_leaderboard) — the shape stays the same.
CREATE OR REPLACE VIEW trackerapp.trackerapp_levels AS
WITH entries AS (
  SELECT did,
    COUNT(*) FILTER (WHERE auto = FALSE) AS manual_entries,
    COUNT(*) FILTER (WHERE auto = TRUE)  AS auto_entries,
    COUNT(DISTINCT entry_date)           AS active_days
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE                 -- imported history never earns XP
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
  ) AS xp
FROM universe u
LEFT JOIN entries    e  ON e.did  = u.did
LEFT JOIN trackers   t  ON t.did  = u.did
LEFT JOIN folders    f  ON f.did  = u.did
LEFT JOIN challenges c  ON c.did  = u.did
LEFT JOIN parts      p  ON p.did  = u.did
LEFT JOIN follows    fo ON fo.did = u.did
LEFT JOIN likes      li ON li.did = u.did
LEFT JOIN handles    h  ON h.did  = u.did
LEFT JOIN trackerapp.trackerapp_progress_records pr ON pr.did = u.did;

GRANT SELECT ON trackerapp.trackerapp_levels TO anon, authenticated;
