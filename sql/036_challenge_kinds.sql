-- ============================================================================
-- 036_challenge_kinds.sql: the public board scores every kind of challenge the
-- app can start (D-57, docs/design/decisions.md)
--
-- Re-creates trackerapp_challenge_leaderboard (025's) so it also scores:
--   * a form or a workout: how many rows each person logged ("Most runs"), or
--     one of its columns added up ("Most km"), as the challenge's goal says;
--   * a project: how many steps each person has done;
--   * an average (a rating's "Highest average").
-- Everything 025 scored is scored as it was: a number, time or a list's entries
-- added up, and a streak read as the days logged.
--
-- Nothing else changes: no table, no column, nothing written, and the consumer
-- is unchanged (it already keeps each entry's `fields` and each record whole).
--
-- WHEN: any time, before or after the web app that reads it. The app asks for
-- the new `measure` column when a challenge needs one of these, and where the
-- view has none yet it says everyone's standings aren't online, as it did.
--
-- THE SAME RULES as the app's (src/utils/goals.js, src/utils/challenge.js
-- #challengeProgressFor): a column's stored integers are added up at the
-- column's own scale, so a total is in stored units and the app prints it;
-- rows with nothing in that column add nothing; a step ticked by another
-- tracker (`trackerUri`) is never counted, since nothing here can work it out;
-- a project's steps count whenever they were done, as the app counts them.
-- A total worked out from several columns (a goal on a `rollup`), a latest
-- reading, a range and a limit are still each person's own figure in the app.
--
-- A column its owner keeps private is never in the public entry, so it adds
-- nothing here; the app stops counting such a tracker and says so.
--
-- Safe to run again. The functions that refresh or read the view (028, 031,
-- 032) name it and go on working.
--
-- ONCE 038 IS IN (moderators' controls): its trackerapp_challenge_standings
-- reads this view, so the DROP below is refused while it stands, and the
-- grants at the foot would open the board to the app's key again, around 038's
-- rules. To run this again then: DROP VIEW
-- trackerapp.trackerapp_challenge_standings, run this file, and run 038 again.
--
-- ONCE 039 IS IN (challenges won on days): this file scores them the old way, so
-- run 039 again last. It needs nothing dropped first.
-- ============================================================================

BEGIN;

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
scored AS (
  -- What each challenge is scored by: 'days', 'total', 'average', 'rows',
  -- 'column' or 'steps'. NULL is one this view can't score.
  SELECT
    c.uri, c.dimension, c.allowlist, c.start_date, c.end_date,
    c.goal->>'key' AS key,
    CASE WHEN jsonb_typeof(c.template->'fields') = 'array' THEN c.template->'fields' ELSE '[]'::jsonb END AS columns,
    CASE
      WHEN c.substrate = 'project' THEN 'steps'
      WHEN c.substrate NOT IN ('number', 'time', 'list', 'dataset') THEN NULL
      WHEN c.goal->>'type' = 'streak' THEN 'days'
      WHEN c.substrate = 'dataset' THEN
        CASE
          WHEN c.goal->>'type' IS DISTINCT FROM 'reach' THEN NULL
          WHEN c.goal->>'basis' = 'count' THEN 'rows'
          WHEN c.goal->>'basis' = 'field' AND c.goal->>'aggregation' = 'sum' THEN 'column'
        END
      WHEN c.goal->>'type' = 'reach' AND c.goal->>'aggregation' = 'mean' AND c.substrate = 'number' THEN 'average'
      ELSE 'total'
    END AS measure
  FROM trackerapp.trackerapp_challenge_records c
),
joined AS (
  SELECT p.challenge_uri, p.did, p.handle, p.tracker_uri, s.measure, s.key, s.start_date, s.end_date
  FROM participants p
  JOIN scored s ON s.uri = p.challenge_uri AND s.measure IS NOT NULL
   -- allowlist is advisory: enforce it here so only invited DIDs are scored. A
   -- non-array allowlist reads as no list (as the app reads it), inside a CASE
   -- so jsonb_array_length never sees a scalar.
   AND CASE
         WHEN jsonb_typeof(s.allowlist) = 'array'
           THEN jsonb_array_length(s.allowlist) = 0 OR s.allowlist ? p.did
         ELSE TRUE
       END
   -- D-25: only a tracker measuring the challenge's dimension counts (NULL on
   -- both sides for free text, time, lists, forms and projects).
   AND (SELECT t.dimension FROM trackerapp.trackerapp_tracker_records t WHERE t.uri = p.tracker_uri) IS NOT DISTINCT FROM s.dimension
  -- One column added up: the tracker has to have that column, still public, and
  -- meaning what the challenge's does (the same kind, unit and scale, so the
  -- stored integers add up to the same thing).
  WHERE s.measure <> 'column' OR EXISTS (
    SELECT 1
    FROM trackerapp.trackerapp_tracker_records t
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(t.record->'fields') = 'array' THEN t.record->'fields' ELSE '[]'::jsonb END) AS mine
    LEFT JOIN LATERAL (SELECT x FROM jsonb_array_elements(s.columns) AS x WHERE x->>'key' = s.key LIMIT 1) theirs ON TRUE
    WHERE t.uri = p.tracker_uri
      AND mine->>'key' = s.key
      AND COALESCE(mine->>'visibility', 'public') <> 'private'
      AND (theirs.x IS NULL OR (
        COALESCE(mine->>'type', 'number') = COALESCE(theirs.x->>'type', 'number')
        AND COALESCE(mine->>'dimension', '') = COALESCE(theirs.x->>'dimension', '')
        AND LOWER(BTRIM(COALESCE(mine->>'unit', ''))) = LOWER(BTRIM(COALESCE(theirs.x->>'unit', '')))
        AND COALESCE(mine->>'scale', '0') = COALESCE(theirs.x->>'scale', '0')
      ))
  )
),
logged AS (
  SELECT
    j.challenge_uri,
    j.did,
    MAX(j.handle) AS handle,
    j.measure,
    CASE j.measure
      WHEN 'rows' THEN COUNT(*)::numeric
      WHEN 'column' THEN SUM(f.value)
      WHEN 'average' THEN AVG(e.value)
      ELSE SUM(e.value)
    END AS total,
    COUNT(DISTINCT e.entry_date) AS days_logged
  FROM joined j
  JOIN trackerapp.trackerapp_entry_records e
    ON e.tracker_uri = j.tracker_uri
   AND e.did = j.did
   -- enrollment is the grant: count entries regardless of the tracker's global
   -- visibility (an unlisted tracker enrolled in a challenge still counts).
   AND (j.start_date IS NULL OR e.entry_date >= j.start_date::date)
   AND (j.end_date   IS NULL OR e.entry_date <= j.end_date::date)
  -- The one column the goal reads, from a row's stored fields. The CASEs keep a
  -- record someone else's app wrote from stopping the whole refresh.
  LEFT JOIN LATERAL (
    SELECT (x->>'value')::numeric AS value
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(e.fields) = 'array' THEN e.fields ELSE '[]'::jsonb END) AS x
    WHERE j.measure = 'column'
      AND x->>'key' = j.key
      AND jsonb_typeof(x->'value') = 'number'
    LIMIT 1
  ) f ON TRUE
  WHERE j.measure <> 'steps'
  GROUP BY j.challenge_uri, j.did, j.measure
),
stepped AS (
  SELECT
    j.challenge_uri,
    j.did,
    j.handle,
    j.measure,
    (
      SELECT COUNT(*)
      FROM jsonb_array_elements(CASE WHEN jsonb_typeof(t.record->'milestones') = 'array' THEN t.record->'milestones' ELSE '[]'::jsonb END) AS m
      WHERE m->'done' = 'true'::jsonb AND COALESCE(m->>'trackerUri', '') = ''
    )::numeric AS total,
    0::bigint AS days_logged
  FROM joined j
  JOIN trackerapp.trackerapp_tracker_records t ON t.uri = j.tracker_uri AND t.did = j.did
  WHERE j.measure = 'steps'
),
board AS (
  SELECT * FROM logged
  UNION ALL
  SELECT * FROM stepped
)
SELECT
  challenge_uri,
  did    AS participant_did,
  handle AS participant_handle,
  total,
  days_logged,
  CASE WHEN measure = 'days' THEN 'days_logged' ELSE 'total' END AS rank_by,
  -- The board's own measure, so a read can ORDER BY it and get the leaders first.
  CASE WHEN measure = 'days' THEN days_logged::numeric ELSE total END AS score,
  -- What `total` is: 'total', 'average', 'rows', 'column', 'steps', or 'days'.
  measure
FROM board;

CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_unique
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_total
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, total DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_days
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, days_logged DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_score
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, score DESC NULLS LAST);

-- Dropping the view dropped its grants: 025's, and 028's for its refresh.
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role;

COMMIT;
