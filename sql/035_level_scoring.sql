-- ============================================================================
-- 035_level_scoring.sql: new scoring for levels (D-45, docs/design/leveling.md)
--
-- Re-creates the trackerapp_levels view with new rules. No table changes,
-- nothing is written, and the consumer is unchanged.
--
-- 023 is the last file here to make this view, but the live project had a later
-- one (`trackerapp_025_review_fixes`, applied 2026-11-01 from a branch never
-- merged; its text is in supabase_migrations.schema_migrations). Three things of
-- its are kept: follows and likes count each subject once, however many records
-- name it; naming yourself as your referrer earns nothing; and everything is
-- read for one account at a time, so asking for one or a few of them uses the
-- tables' `did` indexes in place of adding up every table.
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
WITH universe AS (
  -- Everyone with a record. Each table is made distinct before the union.
  SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_entry_records WHERE backfill = FALSE) x
  UNION SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_tracker_records) x
  UNION SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_folder_records) x
  UNION SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_challenge_records) x
  UNION SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_challenge_participant_records) x
  UNION SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_follow_records WHERE subject_did IS NOT NULL) x
  UNION SELECT did FROM (SELECT DISTINCT did FROM trackerapp.trackerapp_like_records WHERE subject IS NOT NULL) x
  UNION SELECT did FROM (SELECT DISTINCT referrer_did AS did FROM trackerapp.trackerapp_referral_records WHERE referrer_did <> did) x
)
SELECT
  u.did,
  -- The progress record's handle, else one from the trackers and follows, and
  -- only with neither the entries', the biggest table.
  COALESCE(
    pr.handle,
    (SELECT MAX(h.handle) FROM (
       SELECT x.handle FROM trackerapp.trackerapp_tracker_records x WHERE x.did = u.did
       UNION ALL SELECT x.handle FROM trackerapp.trackerapp_follow_records x WHERE x.did = u.did
     ) h WHERE h.handle IS NOT NULL AND h.handle <> 'unknown'),
    (SELECT MAX(x.handle) FROM trackerapp.trackerapp_entry_records x
      WHERE x.did = u.did AND x.handle IS NOT NULL AND x.handle <> 'unknown')
  )                                  AS handle,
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
  + COALESCE(e.full_weeks, 0)                    * 30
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
  COALESCE(e.full_weeks, 0)           AS full_weeks,
  COALESCE(rc.reached, 0)             AS reached
FROM universe u
-- What was logged: each tracker once a day, then the days, then their weeks.
LEFT JOIN LATERAL (
  SELECT
    SUM(w.by_hand)::bigint             AS manual_entries,
    SUM(w.by_app)::bigint              AS auto_entries,
    SUM(w.days)::bigint                AS active_days,
    SUM(w.day_xp)                      AS day_xp,
    COUNT(*) FILTER (WHERE w.days >= 4) AS full_weeks
  FROM (
    SELECT
      SUM(d.by_hand) AS by_hand,
      SUM(d.by_app)  AS by_app,
      COUNT(*)       AS days,
      -- What a day's first 0 to 4 trackers come to, by hand and in all: what
      -- another app added counts for half.
      SUM(( (ARRAY[0, 20, 30, 36, 40])[LEAST(d.by_hand, 4) + 1]
          + (ARRAY[0, 20, 30, 36, 40])[LEAST(d.by_hand + d.by_app, 4) + 1] ) / 2) AS day_xp
    FROM (
      SELECT l.entry_date,
        COUNT(*) FILTER (WHERE l.by_hand)     AS by_hand,
        COUNT(*) FILTER (WHERE NOT l.by_hand) AS by_app
      FROM (
        SELECT x.entry_date, x.tracker_uri, bool_or(NOT x.auto) AS by_hand
        FROM trackerapp.trackerapp_entry_records x
        WHERE x.did = u.did
          AND x.backfill = FALSE
          AND x.entry_date IS NOT NULL
          AND (x.created_at IS NULL
               OR (x.created_at AT TIME ZONE 'UTC')::date - x.entry_date BETWEEN -1 AND 7)
        GROUP BY x.entry_date, x.tracker_uri
      ) l
      GROUP BY l.entry_date
    ) d
    GROUP BY date_trunc('week', d.entry_date)
  ) w
) e ON TRUE
-- Steps ticked by hand, by the day they were ticked. A linked one stores no
-- `done` and earns nothing. Compared as JSON, so a record holding something
-- else there is passed over; a cast would fail the view for everyone.
LEFT JOIN LATERAL (
  SELECT SUM(s.n) AS milestones, SUM(LEAST(s.n, 3)) AS scored
  FROM (
    SELECT COUNT(*) AS n
    FROM trackerapp.trackerapp_tracker_records x
    CROSS JOIN LATERAL jsonb_array_elements(
      CASE WHEN jsonb_typeof(x.milestones) = 'array' THEN x.milestones ELSE '[]'::jsonb END
    ) m
    WHERE x.did = u.did
      AND x.kind = 'project'
      AND m->'done' = 'true'::jsonb
      AND COALESCE(m->>'trackerUri', '') = ''
    GROUP BY LEFT(COALESCE(m->>'doneAt', ''), 10)
  ) s
) ms ON TRUE
-- What each tracker says it reached, by the month it was written down: the best
-- one a month on each, then the best three of the month. Read as JSON
-- throughout, as the steps are.
LEFT JOIN LATERAL (
  SELECT SUM(b.n) AS reached, COALESCE(SUM(b.best) FILTER (WHERE b.nth <= 3), 0) AS xp
  FROM (
    SELECT COUNT(*) AS n, MAX(k.xp) AS best,
      ROW_NUMBER() OVER (PARTITION BY k.on_month ORDER BY MAX(k.xp) DESC, k.uri) AS nth
    FROM (
      SELECT x.uri,
        CASE WHEN jsonb_typeof(r->'at') = 'string' THEN LEFT(r->>'at', 7) ELSE '' END AS on_month,
        CASE WHEN r->>'kind' = 'checkpoint' THEN 25 ELSE 100 END AS xp
      FROM trackerapp.trackerapp_tracker_records x
      CROSS JOIN LATERAL jsonb_array_elements(
        CASE WHEN jsonb_typeof(x.record->'reached') = 'array' THEN x.record->'reached' ELSE '[]'::jsonb END
      ) r
      WHERE x.did = u.did
        AND jsonb_typeof(r) = 'object'
        AND r->>'kind' IN ('goal', 'project', 'checkpoint')
    ) k
    GROUP BY k.on_month, k.uri
  ) b
) rc ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS trackers FROM trackerapp.trackerapp_tracker_records x WHERE x.did = u.did) t ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS folders FROM trackerapp.trackerapp_folder_records x WHERE x.did = u.did) f ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS challenges_created FROM trackerapp.trackerapp_challenge_records x WHERE x.did = u.did) c ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS challenges_joined FROM trackerapp.trackerapp_challenge_participant_records x WHERE x.did = u.did) p ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(DISTINCT x.subject_did) AS follows FROM trackerapp.trackerapp_follow_records x WHERE x.did = u.did) fo ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(DISTINCT x.subject) AS likes FROM trackerapp.trackerapp_like_records x WHERE x.did = u.did) li ON TRUE
LEFT JOIN LATERAL (
  SELECT COUNT(*) AS referrals FROM trackerapp.trackerapp_referral_records x
  WHERE x.referrer_did = u.did AND x.did <> u.did
) rf ON TRUE
LEFT JOIN trackerapp.trackerapp_progress_records pr ON pr.did = u.did;

GRANT SELECT ON trackerapp.trackerapp_levels TO anon, authenticated;
