-- ============================================================================
-- 035_level_scoring.sql: new scoring for levels (D-44, docs/design/leveling.md)
--
-- Re-creates the trackerapp_levels view (last made in 023) with new rules. No
-- table changes, nothing is written, and the consumer is unchanged.
--
-- PARITY: the numbers and rules here are src/utils/leveling.js's (`XP`,
-- `XP_CAPS`, `WEEK_DAYS`, `LATE_DAYS`) and the iOS app's Leveling.swift. Change
-- all three together: this view is what other people see of a level, and the app
-- works out your own. `node scripts/check-leveling.mjs` runs this file against
-- the JavaScript.
--
-- What earns XP:
--   * a day's first tracker 20, its second 10, third 6, fourth 4, then nothing,
--     however many rows each has; one only another app logged is worth half;
--   * a week, Monday to Sunday, with four days logged: 30;
--   * a project's step ticked by hand: 30, the first three of a day;
--   * a goal reached or a project finished 100, a goal's checkpoint 25: the best
--     one a month on each tracker, and the best three a month in all;
--   * trackers 20 and folders 8 (five of each), challenges started 50 (five) and
--     joined 30 (ten), follows 6 (twenty), likes 2 (a hundred), referrals 100.
-- Not counted: imported history (`backfill`), and a log written more than seven
-- days after its day or more than one before it.
--
-- WHEN: apply it as the web app with the same rules goes live. Between the two
-- your own level and the one others see can differ; nothing breaks either way
-- round.
--
-- The columns keep their names, order and types, so this is one
-- CREATE OR REPLACE. `manual_entries` and `auto_entries` are now trackers
-- logged a day (by hand; only by another app), and `active_days` the days that
-- count. `full_weeks` and `reached` (goals, projects and checkpoints, whether or
-- not they earned) are new, at the end.
--
-- What was reached is read out of the tracker's own record (`reached`, written
-- by the app: src/utils/reached.js). The consumer already keeps each record
-- whole, so it needs no column and no change there.
--
-- security_invoker is said here because replacing a view drops any option the
-- new statement leaves out: the live one has it (set after 023 made the view),
-- so the tables' own policies apply to whoever reads.
--
-- Safe to run again.
-- ============================================================================

CREATE OR REPLACE VIEW trackerapp.trackerapp_levels
WITH (security_invoker = true) AS
WITH logged AS (
  -- One row for each tracker on each day, however many it logged.
  SELECT did, entry_date, tracker_uri, bool_or(NOT auto) AS by_hand
  FROM trackerapp.trackerapp_entry_records
  WHERE backfill = FALSE
    AND entry_date IS NOT NULL
    AND (created_at IS NULL
         OR (created_at AT TIME ZONE 'UTC')::date - entry_date BETWEEN -1 AND 7)
  GROUP BY did, entry_date, tracker_uri
),
days AS (
  SELECT did, entry_date,
    COUNT(*) FILTER (WHERE by_hand)     AS by_hand,
    COUNT(*) FILTER (WHERE NOT by_hand) AS by_app
  FROM logged
  GROUP BY did, entry_date
),
entries AS (
  SELECT did,
    SUM(by_hand)::bigint AS manual_entries,
    SUM(by_app)::bigint  AS auto_entries,
    COUNT(*)             AS active_days,
    -- What a day's first 0 to 4 trackers come to, by hand and in all: what
    -- another app added counts for half.
    SUM(( (ARRAY[0, 20, 30, 36, 40])[LEAST(by_hand, 4) + 1]
        + (ARRAY[0, 20, 30, 36, 40])[LEAST(by_hand + by_app, 4) + 1] ) / 2) AS day_xp
  FROM days
  GROUP BY did
),
weeks AS (
  SELECT did, COUNT(*) AS full_weeks
  FROM (
    SELECT did
    FROM days
    GROUP BY did, date_trunc('week', entry_date)
    HAVING COUNT(*) >= 4
  ) w
  GROUP BY did
),
steps AS (
  -- Steps ticked by hand, by the day they were ticked. A linked one stores no
  -- `done` and earns nothing. Compared as JSON, so a record holding something
  -- else there is passed over; a cast would fail the view for everyone.
  SELECT t.did, LEFT(COALESCE(m->>'doneAt', ''), 10) AS on_day, COUNT(*) AS n
  FROM trackerapp.trackerapp_tracker_records t
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(t.milestones) = 'array' THEN t.milestones ELSE '[]'::jsonb END
  ) m
  WHERE t.kind = 'project'
    AND m->'done' = 'true'::jsonb
    AND COALESCE(m->>'trackerUri', '') = ''
  GROUP BY t.did, LEFT(COALESCE(m->>'doneAt', ''), 10)
),
milestones AS (
  SELECT did, SUM(n) AS milestones, SUM(LEAST(n, 3)) AS scored
  FROM steps
  GROUP BY did
),
marks AS (
  -- What each tracker says it reached, by the month it was written down. Read
  -- as JSON throughout, as the steps are.
  SELECT t.did, t.uri,
    CASE WHEN jsonb_typeof(r->'at') = 'string' THEN LEFT(r->>'at', 7) ELSE '' END AS on_month,
    CASE WHEN r->>'kind' = 'checkpoint' THEN 25 ELSE 100 END AS xp
  FROM trackerapp.trackerapp_tracker_records t
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(t.record->'reached') = 'array' THEN t.record->'reached' ELSE '[]'::jsonb END
  ) r
  WHERE jsonb_typeof(r) = 'object'
    AND r->>'kind' IN ('goal', 'project', 'checkpoint')
),
reached AS (
  SELECT did, SUM(n) AS reached, COALESCE(SUM(best) FILTER (WHERE nth <= 3), 0) AS xp
  FROM (
    SELECT did, COUNT(*) AS n, MAX(xp) AS best,
      ROW_NUMBER() OVER (PARTITION BY did, on_month ORDER BY MAX(xp) DESC, uri) AS nth
    FROM marks
    GROUP BY did, on_month, uri
  ) m
  GROUP BY did
),
trackers   AS (SELECT did, COUNT(*) AS trackers           FROM trackerapp.trackerapp_tracker_records GROUP BY did),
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
  COALESCE(ms.milestones, 0)         AS milestones,
  COALESCE(t.trackers, 0)            AS trackers,
  COALESCE(f.folders, 0)             AS folders,
  COALESCE(c.challenges_created, 0)  AS challenges_created,
  COALESCE(p.challenges_joined, 0)   AS challenges_joined,
  COALESCE(fo.follows, 0)            AS follows,
  COALESCE(li.likes, 0)              AS likes,
  pr.equipped_badge,
  -- The numbers of src/utils/leveling.js: keep them the same.
  ( COALESCE(e.day_xp, 0)
  + COALESCE(w.full_weeks, 0)                    * 30
  + COALESCE(ms.scored, 0)                       * 30
  + COALESCE(rc.xp, 0)
  + LEAST(COALESCE(t.trackers, 0), 5)            * 20
  + LEAST(COALESCE(f.folders, 0), 5)             * 8
  + LEAST(COALESCE(c.challenges_created, 0), 5)  * 50
  + LEAST(COALESCE(p.challenges_joined, 0), 10)  * 30
  + LEAST(COALESCE(fo.follows, 0), 20)           * 6
  + LEAST(COALESCE(li.likes, 0), 100)            * 2
  + COALESCE(rf.referrals, 0)                    * 100
  )::numeric                          AS xp,
  COALESCE(rf.referrals, 0)           AS referrals,
  COALESCE(w.full_weeks, 0)           AS full_weeks,
  COALESCE(rc.reached, 0)             AS reached
FROM universe u
LEFT JOIN entries    e  ON e.did  = u.did
LEFT JOIN weeks      w  ON w.did  = u.did
LEFT JOIN milestones ms ON ms.did = u.did
LEFT JOIN reached    rc ON rc.did = u.did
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
