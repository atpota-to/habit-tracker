-- ============================================================================
-- 039_challenge_streaks.sql: the public board scores a challenge won on days by
-- its longest run, or by how many weeks or months count (D-67,
-- docs/design/decisions.md)
--
-- Re-creates trackerapp_challenge_leaderboard (036's). What changes is the
-- challenges whose goal is a streak. 036 ranked them by the days that held an
-- entry, so a No counted as a day, and the longest run, which the app has
-- always said wins, was never worked out. Now `total` and `score` are:
--   * measure 'run': the longest run of periods in a row that count, anywhere
--     inside the challenge's dates. The record's `winBy` says so, or says
--     nothing (every one from before the field);
--   * measure 'periods' (`winBy` 'periods'): how many periods count, in a row
--     or not.
-- A period is the goal's cadence: a day, a week from Monday, a calendar month
-- or a year. It counts once `timesPerPeriod` of its days are done, and a day is
-- done when it holds an entry that isn't a 0 (a No). `days_logged` is what it
-- was, for an app from before this, which still reads it. Someone who has
-- logged and made none yet is on the board with 0. Any tracker of theirs can say
-- which days were done: Run, measured in metres, counts for "Move every day",
-- where D-25's match of dimensions would have left it out.
--
-- Everything else is scored as 036 scores it. No table, no column, nothing
-- written, and the consumer is unchanged (it keeps each record whole, so
-- `winBy` is read from there).
--
-- WHEN: any time, before or after the web app that reads it. The app asks what
-- the board measures, and where the view still says 'days' it says everyone's
-- standings aren't online.
--
-- THE SAME RULES as the app's (src/utils/challengeStreaks.js), which
-- scripts/check-challenge-board.mjs holds to this file.
--
-- Safe to run again. After any re-run of 036, run this again. The functions
-- that refresh or read the view (028, 031, 032) name it and go on working.
--
-- BEFORE OR AFTER 038 (moderators' controls), whose
-- trackerapp_challenge_standings reads this view. Where that one is in, this
-- file takes it down, makes the board again and puts it back word for word, and
-- the board stays closed to the app's key, which reads it through that view
-- alone: 038 doesn't have to be run again. Where it isn't, the board is open as
-- 036 left it, and 038 closes it when its turn comes. All of it is one
-- transaction, so the app never sees a board without its rules.
-- ============================================================================

BEGIN;

-- 038's view over the board, kept for the foot of this file ('' without it).
-- The lock keeps it, and what it says, from changing in between.
DO $$
DECLARE
  over REGCLASS := to_regclass('trackerapp.trackerapp_challenge_standings');
BEGIN
  PERFORM set_config('trackerapp.standings', '', TRUE);
  IF over IS NOT NULL THEN
    LOCK TABLE trackerapp.trackerapp_challenge_standings IN ACCESS EXCLUSIVE MODE;
    PERFORM set_config('trackerapp.standings', pg_get_viewdef(over), TRUE);
    DROP VIEW trackerapp.trackerapp_challenge_standings;
  END IF;
END $$;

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
  -- What each challenge is scored by: 'run', 'periods', 'total', 'average',
  -- 'rows', 'column' or 'steps'. NULL is one this view can't score.
  SELECT
    c.uri, c.dimension, c.allowlist, c.start_date, c.end_date,
    c.goal->>'key' AS key,
    -- How long a period is, and how many of its days it takes: at least one, and
    -- never more than every one of them has. A record another app wrote may say
    -- anything here.
    CASE WHEN c.goal->'cadence'->>'frequency' IN ('weekly', 'monthly', 'yearly') THEN c.goal->'cadence'->>'frequency' ELSE 'daily' END AS every,
    CASE
      WHEN jsonb_typeof(c.goal->'cadence'->'timesPerPeriod') = 'number'
        THEN GREATEST(1, LEAST(
          TRUNC((c.goal->'cadence'->>'timesPerPeriod')::numeric),
          CASE c.goal->'cadence'->>'frequency' WHEN 'weekly' THEN 7 WHEN 'monthly' THEN 28 WHEN 'yearly' THEN 365 ELSE 1 END
        ))
      ELSE 1
    END AS need,
    CASE WHEN jsonb_typeof(c.template->'fields') = 'array' THEN c.template->'fields' ELSE '[]'::jsonb END AS columns,
    CASE
      WHEN c.substrate = 'project' THEN 'steps'
      WHEN c.substrate NOT IN ('number', 'time', 'list', 'dataset') THEN NULL
      WHEN c.goal->>'type' = 'streak' THEN CASE WHEN c.record->>'winBy' = 'periods' THEN 'periods' ELSE 'run' END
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
  SELECT p.challenge_uri, p.did, p.handle, p.tracker_uri, s.measure, s.key, s.every, s.need, s.start_date, s.end_date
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
   -- both sides for free text, time, lists, forms and projects). One won on days
   -- adds no figures up, so any tracker may say which days were done.
   AND (
     s.measure IN ('run', 'periods')
     OR (SELECT t.dimension FROM trackerapp.trackerapp_tracker_records t WHERE t.uri = p.tracker_uri) IS NOT DISTINCT FROM s.dimension
   )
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
-- The days each person did, once each: a 0 is a No, a form's row and another
-- app's entry may have no figure to be 0.
done AS (
  SELECT DISTINCT j.challenge_uri, j.did, j.every, j.need, e.entry_date
  FROM joined j
  JOIN trackerapp.trackerapp_entry_records e
    ON e.tracker_uri = j.tracker_uri
   AND e.did = j.did
   AND (j.start_date IS NULL OR e.entry_date >= j.start_date::date)
   AND (j.end_date   IS NULL OR e.entry_date <= j.end_date::date)
   AND (e.value IS NULL OR e.value > 0)
  WHERE j.measure IN ('run', 'periods') AND e.entry_date IS NOT NULL
),
-- The periods that count, numbered so that the next one is always one more
-- (1970-01-05 was a Monday).
met AS (
  SELECT challenge_uri, did, n
  FROM (
    SELECT
      challenge_uri, did, need,
      CASE every
        WHEN 'weekly' THEN (entry_date - (EXTRACT(ISODOW FROM entry_date)::int - 1) - DATE '1970-01-05') / 7
        WHEN 'monthly' THEN EXTRACT(YEAR FROM entry_date)::int * 12 + EXTRACT(MONTH FROM entry_date)::int
        WHEN 'yearly' THEN EXTRACT(YEAR FROM entry_date)::int
        ELSE entry_date - DATE '1970-01-01'
      END AS n
    FROM done
  ) d
  GROUP BY challenge_uri, did, need, n
  HAVING COUNT(*) >= need
),
-- Periods in a row keep the same distance from their place in the order.
runs AS (
  SELECT challenge_uri, did, COUNT(*) AS length
  FROM (
    SELECT challenge_uri, did, n - ROW_NUMBER() OVER (PARTITION BY challenge_uri, did ORDER BY n) AS run
    FROM met
  ) m
  GROUP BY challenge_uri, did, run
),
streaks AS (
  SELECT challenge_uri, did, MAX(length)::numeric AS longest, SUM(length)::numeric AS periods
  FROM runs
  GROUP BY challenge_uri, did
),
board AS (
  SELECT
    l.challenge_uri, l.did, l.handle, l.measure,
    CASE l.measure
      WHEN 'run' THEN COALESCE(s.longest, 0)
      WHEN 'periods' THEN COALESCE(s.periods, 0)
      ELSE l.total
    END AS total,
    l.days_logged
  FROM logged l
  LEFT JOIN streaks s ON s.challenge_uri = l.challenge_uri AND s.did = l.did
  UNION ALL
  SELECT challenge_uri, did, handle, measure, total, days_logged FROM stepped
)
SELECT
  challenge_uri,
  did    AS participant_did,
  handle AS participant_handle,
  total,
  days_logged,
  'total'::text AS rank_by,
  -- The board's own measure, so a read can ORDER BY it and get the leaders first.
  total AS score,
  -- What `total` is: 'total', 'average', 'rows', 'column', 'steps', 'run' or 'periods'.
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

-- Dropping the view dropped its grants: 025's, and 028's for its refresh. And
-- where 038's view stood, it goes back as it was, the board closed but for the
-- server as 038 leaves it.
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role;
DO $$
DECLARE
  standings TEXT := current_setting('trackerapp.standings', TRUE);
BEGIN
  IF COALESCE(standings, '') = '' THEN
    GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;
  ELSE
    REVOKE ALL ON trackerapp.trackerapp_challenge_leaderboard FROM PUBLIC, anon, authenticated;
    EXECUTE 'CREATE VIEW trackerapp.trackerapp_challenge_standings AS ' || standings;
    REVOKE ALL ON trackerapp.trackerapp_challenge_standings FROM PUBLIC, anon, authenticated;
    GRANT SELECT ON trackerapp.trackerapp_challenge_standings TO anon, authenticated, service_role;
  END IF;
END $$;

COMMIT;
