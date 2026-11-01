-- ============================================================================
-- 025_review_fixes.sql: AppView fixes from the code review (trackerapp schema)
--
-- One migration for every SQL change the review asked for; 001-024 stay as
-- they were applied. In order:
--
--   1. trackerapp_supporters: anon and authenticated read only `did` and
--      `status`, and only the active rows (the badge). The handle, the Stripe
--      customer and subscription ids and the lapsed history stay with the
--      service role (the backend's webhook and status endpoint).
--   2. trackerapp_levels, re-cut (same columns, same weights, still mirroring
--      src/utils/leveling.js `XP`):
--        * a milestone's `done` is compared as jsonb, never cast, so one
--          record with "done": "nope" can't make the view error for everyone;
--        * entries de-dupe on (tracker, day, auto) for every substrate, follows
--          count distinct subjects, likes distinct subjects, and a referral of
--          yourself scores nothing. The app writes one number entry per
--          tracker and day, one follow per subject and one like per subject
--          (deterministic rkeys), so its own data scores exactly as before;
--          only records another client wrote to farm XP score less;
--        * built from per-DID LATERAL reads, so `where did = …` and
--          `did in (…)` reach the base tables' did indexes instead of
--          aggregating every table on each call.
--      trackerapp_referrals leaves self-referrals out too.
--   3. trackerapp_challenge_leaderboard, rebuilt: one participant row per
--      (challenge, DID) (the newest), so extra participant records can't
--      multiply a total and differing handles can't break the unique index;
--      a non-array allowlist reads as no list instead of making REFRESH fail;
--      and a `score` column (the measure the board ranks by) so a read can
--      ORDER BY it and get the leaders first.
--   4. trackerapp_feed_entries: the entries the feeds may show, a public
--      entry of a tracker that is still public (or not indexed). Switching a
--      tracker to "Off your profile" takes its earlier entries out of every
--      feed and profile, which the entry rows (stamped at write time) can't.
--   5. trackerapp_notifications(reason_uri) index: the consumer now removes a
--      notification when the record behind it is deleted or edited away.
--   6. Account status: trackerapp_inactive_accounts and
--      trackerapp_purge_accounts(). The consumer purges an account's rows
--      when Jetstream says it was deleted, taken down, suspended or
--      deactivated, remembers the ones that can come back, and re-reads that
--      repo from its PDS when the account is active again. A deleted account
--      also loses its check-in reminders (024's push tables).
--   7. trackerapp_supporters.stripe_checkout_session: the Checkout Session
--      the backend opened last for the account, so a second checkout made
--      before the first one's webhook lands can find it in Stripe and be
--      refused (backend/api/stripe/create-checkout-session.js). Service role
--      only, like the other Stripe ids (section 1).
--
-- DEPLOY ORDER: apply this BEFORE deploying the backend's supporter checkout
-- (it records each Checkout Session in section 7's column and refuses to
-- open one it couldn't record), BEFORE shipping the frontend that reads
-- trackerapp_feed_entries and orders standings by `score`, and before
-- redeploying the consumer (it calls trackerapp_purge_accounts with three
-- arguments and reads and clears trackerapp_inactive_accounts by did and
-- purged_at). Refresh the leaderboard once after it:
--   REFRESH MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard;
--
-- Idempotent: safe to re-run. Run after 001-024.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_supporters: the badge only ────────────────────────────────
-- Column privileges: a client can name `did` and `status` and nothing else
-- (`select=*` is refused). The policy hides the lapsed rows. The service role
-- bypasses both and keeps full access.
REVOKE ALL ON trackerapp.trackerapp_supporters FROM anon, authenticated;
GRANT SELECT (did, status) ON trackerapp.trackerapp_supporters TO anon, authenticated;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_supporters;
DROP POLICY IF EXISTS "Active supporters are public" ON trackerapp.trackerapp_supporters;
CREATE POLICY "Active supporters are public" ON trackerapp.trackerapp_supporters
  FOR SELECT TO anon, authenticated USING (status = 'active');


-- ── 2. trackerapp_levels (re-cut) ────────────────────────────────────────────
-- Same columns, names, types and order as 023 (CREATE OR REPLACE needs that),
-- the same weights. `universe` reads the base tables (one reference each), and
-- every figure is a LATERAL read keyed on u.did, so a filter on did is pushed
-- down to each table's did index.
CREATE OR REPLACE VIEW trackerapp.trackerapp_levels AS
WITH universe AS (
  -- Each branch de-dupes on its own (a small hash per table) before the union.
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
  -- only when neither has one the entries (COALESCE stops at the first, so the
  -- big table is read only for an account with nothing else).
  COALESCE(
    pr.handle,
    (SELECT MAX(hh.handle) FROM (
       SELECT x.handle FROM trackerapp.trackerapp_tracker_records x WHERE x.did = u.did
       UNION ALL SELECT x.handle FROM trackerapp.trackerapp_follow_records x WHERE x.did = u.did
     ) hh WHERE hh.handle IS NOT NULL AND hh.handle <> 'unknown'),
    (SELECT MAX(x.handle) FROM trackerapp.trackerapp_entry_records x
      WHERE x.did = u.did AND x.handle IS NOT NULL AND x.handle <> 'unknown')
  )                                  AS handle,
  COALESCE(e.manual_entries, 0)      AS manual_entries,
  COALESCE(e.auto_entries, 0)        AS auto_entries,
  COALESCE(e.active_days, 0)         AS active_days,
  COALESCE(t.milestones, 0)          AS milestones,
  COALESCE(t.trackers, 0)            AS trackers,
  COALESCE(f.folders, 0)             AS folders,
  COALESCE(c.challenges_created, 0)  AS challenges_created,
  COALESCE(p.challenges_joined, 0)   AS challenges_joined,
  COALESCE(fo.follows, 0)            AS follows,
  COALESCE(li.likes, 0)              AS likes,
  pr.equipped_badge,
  -- Weights mirror src/utils/leveling.js `XP`: keep in sync.
  ( COALESCE(e.manual_entries, 0)     * 12
  + COALESCE(e.auto_entries, 0)       * 3
  + COALESCE(e.active_days, 0)        * 4
  + COALESCE(t.milestones, 0)         * 30
  + COALESCE(t.trackers, 0)           * 20
  + COALESCE(f.folders, 0)            * 8
  + COALESCE(c.challenges_created, 0) * 50
  + COALESCE(p.challenges_joined, 0)  * 30
  + COALESCE(fo.follows, 0)           * 6
  + COALESCE(li.likes, 0)             * 2
  + COALESCE(rf.referrals, 0)         * 100
  ) AS xp,
  COALESCE(rf.referrals, 0)           AS referrals
FROM universe u
-- Entries: one row per (tracker, day, auto) for every substrate (R14). Time,
-- list, dataset and game append many rows a day; number has one a day by its
-- deterministic rkey, so the de-dupe changes nothing for the app's own data.
-- Imported history (backfill) never earns XP.
LEFT JOIN LATERAL (
  SELECT
    COUNT(*) FILTER (WHERE d.auto = FALSE) AS manual_entries,
    COUNT(*) FILTER (WHERE d.auto = TRUE)  AS auto_entries,
    COUNT(DISTINCT d.entry_date)           AS active_days
  FROM (
    SELECT DISTINCT er.tracker_uri, er.entry_date, er.auto
    FROM trackerapp.trackerapp_entry_records er
    WHERE er.did = u.did AND er.backfill = FALSE
  ) d
) e ON TRUE
-- Trackers, and the manual milestones done. Linked rows (trackerUri set) store
-- no `done` and earn nothing (leveling.js `m.done && !m.trackerUri`). `done`
-- is compared as jsonb: a non-boolean value is simply not done.
LEFT JOIN LATERAL (
  SELECT
    COUNT(*) AS trackers,
    COALESCE(SUM((
      SELECT COUNT(*)
      FROM jsonb_array_elements(
        CASE WHEN jsonb_typeof(tr.milestones) = 'array' THEN tr.milestones ELSE '[]'::jsonb END
      ) m
      WHERE jsonb_typeof(m) = 'object'
        AND m->'done' = 'true'::jsonb
        AND (m->>'trackerUri') IS NULL
    )), 0) AS milestones
  FROM trackerapp.trackerapp_tracker_records tr
  WHERE tr.did = u.did
) t ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS folders FROM trackerapp.trackerapp_folder_records x WHERE x.did = u.did) f ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS challenges_created FROM trackerapp.trackerapp_challenge_records x WHERE x.did = u.did) c ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(*) AS challenges_joined FROM trackerapp.trackerapp_challenge_participant_records x WHERE x.did = u.did) p ON TRUE
-- One follow per account followed and one like per subject, however many
-- records name it.
LEFT JOIN LATERAL (SELECT COUNT(DISTINCT x.subject_did) AS follows FROM trackerapp.trackerapp_follow_records x WHERE x.did = u.did) fo ON TRUE
LEFT JOIN LATERAL (SELECT COUNT(DISTINCT x.subject) AS likes FROM trackerapp.trackerapp_like_records x WHERE x.did = u.did) li ON TRUE
-- Referrals credit the referrer (AppView-authoritative); naming yourself earns nothing.
LEFT JOIN LATERAL (
  SELECT COUNT(*) AS referrals FROM trackerapp.trackerapp_referral_records x
  WHERE x.referrer_did = u.did AND x.did <> u.did
) rf ON TRUE
LEFT JOIN trackerapp.trackerapp_progress_records pr ON pr.did = u.did;

GRANT SELECT ON trackerapp.trackerapp_levels TO anon, authenticated;

-- The entries read above, answered from the index alone (no heap visits).
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_levels
  ON trackerapp.trackerapp_entry_records(did, tracker_uri, entry_date, auto)
  WHERE backfill = FALSE;

-- trackerapp_referrals: the same rule as the levels view (no self-referrals).
CREATE OR REPLACE VIEW trackerapp.trackerapp_referrals AS
WITH counts AS (
  SELECT referrer_did, COUNT(*) AS referrals
  FROM trackerapp.trackerapp_referral_records
  WHERE referrer_did <> did
  GROUP BY referrer_did
),
ref_handles AS (
  SELECT did, MAX(handle) AS handle FROM (
    SELECT did, handle FROM trackerapp.trackerapp_tracker_records
    UNION ALL SELECT did, handle FROM trackerapp.trackerapp_entry_records
    UNION ALL SELECT did, handle FROM trackerapp.trackerapp_follow_records
  ) h
  WHERE handle IS NOT NULL AND handle <> 'unknown'
    AND did IN (SELECT referrer_did FROM counts)
  GROUP BY did
)
SELECT c.referrer_did, rh.handle, c.referrals
FROM counts c
LEFT JOIN ref_handles rh ON rh.did = c.referrer_did;

GRANT SELECT ON trackerapp.trackerapp_referrals TO anon, authenticated;


-- ── 3. trackerapp_challenge_leaderboard (rebuilt) ───────────────────────────
-- As 022 (number, time and list are summed; enrolment is the grant), with:
--   * one participant per (challenge, DID): the newest participant record, so
--     extra records for the same challenge neither multiply the total nor
--     split one person into two rows on the unique index;
--   * the allowlist read only when it is an array (anything else is no list,
--     as the app reads it), inside a CASE so jsonb_array_length never sees a
--     scalar;
--   * `score`: days_logged for a streak board, total otherwise, so a read
--     orders by the board's own measure.
DROP MATERIALIZED VIEW IF EXISTS trackerapp.trackerapp_challenge_leaderboard;
CREATE MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard AS
WITH participants AS (
  SELECT DISTINCT ON (challenge_uri, did) challenge_uri, did, handle, tracker_uri
  FROM trackerapp.trackerapp_challenge_participant_records
  WHERE challenge_uri IS NOT NULL AND tracker_uri IS NOT NULL
  ORDER BY challenge_uri, did, created_at DESC NULLS LAST, id DESC
),
board AS (
  SELECT
    p.challenge_uri,
    p.did                         AS participant_did,
    MAX(p.handle)                 AS participant_handle,
    SUM(e.value)                  AS total,
    COUNT(DISTINCT e.entry_date)  AS days_logged,
    CASE WHEN (c.goal->>'type') = 'streak' THEN 'days_logged' ELSE 'total' END AS rank_by
  FROM participants p
  JOIN trackerapp.trackerapp_challenge_records c
    ON c.uri = p.challenge_uri
   AND c.substrate IN ('number', 'time', 'list')
   AND CASE
         WHEN jsonb_typeof(c.allowlist) = 'array'
           THEN jsonb_array_length(c.allowlist) = 0 OR c.allowlist ? p.did
         ELSE TRUE
       END
  JOIN trackerapp.trackerapp_entry_records e
    ON e.tracker_uri = p.tracker_uri
   AND e.did = p.did
   AND (c.start_date IS NULL OR e.entry_date >= c.start_date::date)
   AND (c.end_date   IS NULL OR e.entry_date <= c.end_date::date)
  GROUP BY p.challenge_uri, p.did, c.goal
)
SELECT
  challenge_uri,
  participant_did,
  participant_handle,
  total,
  days_logged,
  rank_by,
  CASE WHEN rank_by = 'days_logged' THEN days_logged::numeric ELSE total END AS score
FROM board;

CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_unique
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_total
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, total DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_days
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, days_logged DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_score
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, score DESC NULLS LAST);

GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;

-- Refresh after applying, and on a schedule once social lands:
--   REFRESH MATERIALIZED VIEW CONCURRENTLY trackerapp.trackerapp_challenge_leaderboard;


-- ── 4. trackerapp_feed_entries ───────────────────────────────────────────────
-- The rows the global, following and profile feeds read: a public entry whose
-- tracker is public now, or isn't indexed (the entry's own flag is then all
-- there is). An entry is stamped with its tracker's visibility when written,
-- so without the join a tracker switched to unlisted would keep every earlier
-- entry on the feeds. A security_invoker view: it reads with the caller's
-- privileges and RLS, like the tables it joins. `e.*` is the entry table's
-- columns as of this migration; a later ADD COLUMN on it re-creates this view.
CREATE OR REPLACE VIEW trackerapp.trackerapp_feed_entries
WITH (security_invoker = true) AS
SELECT e.*
FROM trackerapp.trackerapp_entry_records e
LEFT JOIN trackerapp.trackerapp_tracker_records t ON t.uri = e.tracker_uri
WHERE e.visibility = 'public'
  AND (t.uri IS NULL OR t.visibility = 'public');

GRANT SELECT ON trackerapp.trackerapp_feed_entries TO anon, authenticated;

-- The feeds order by (indexed_at, uri) and page on that pair (a batch shares
-- one indexed_at, so the uri breaks the tie). These replace 015's feed index
-- and 014's (did, indexed_at), which they extend.
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_feed_page
  ON trackerapp.trackerapp_entry_records(indexed_at DESC, uri DESC)
  WHERE visibility = 'public' AND backfill = FALSE;
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_did_page
  ON trackerapp.trackerapp_entry_records(did, indexed_at DESC, uri DESC);
DROP INDEX IF EXISTS trackerapp.idx_trackerapp_entry_records_feed;
DROP INDEX IF EXISTS trackerapp.idx_trackerapp_entry_records_did_indexed;


-- ── 5. trackerapp_notifications(reason_uri) ─────────────────────────────────
-- A deleted like, follow, reply or referral (or an invite edited off a
-- challenge's list) takes its notification with it: the consumer deletes by
-- the source record's uri.
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_reason
  ON trackerapp.trackerapp_notifications(reason_uri);
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_actor
  ON trackerapp.trackerapp_notifications(actor_did);


-- ── 6. Account status (deleted, taken down, suspended, deactivated) ─────────
-- An account that stops being active emits no per-record deletes, so the
-- consumer purges its rows itself. trackerapp_inactive_accounts remembers the
-- purged accounts that can come back (every status but deleted); when one is
-- active again the consumer re-reads its repo and drops the row, only as it
-- read it (matching purged_at, so a purge written meanwhile keeps its own).
-- Service role only, like the reports table.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_inactive_accounts (
  did        TEXT PRIMARY KEY,
  status     TEXT,
  purged_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE trackerapp.trackerapp_inactive_accounts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_inactive_accounts FROM anon, authenticated;

-- Purge every row each account wrote, and the notifications it caused. A
-- deleted account also loses the notifications it received, its check-in
-- reminders (024's push subscriptions and schedules: an account that can't
-- sign in again has no device to remind, and its check-in times leave the
-- server) and its inactive row (it can't come back). Every other account is
-- remembered when the purge deleted rows of it, or when the consumer says so
-- (p_remember: its records were seen but were still waiting in the
-- consumer's buffer, so the purge found nothing to delete). Returns how many
-- of the accounts had rows. p_dids, p_statuses and p_remember are parallel
-- arrays (p_remember may be NULL or shorter: false).
--
-- The two-argument version an earlier draft of this file made goes first, so
-- PostgREST never has two functions of this name to choose between.
DROP FUNCTION IF EXISTS trackerapp.trackerapp_purge_accounts(TEXT[], TEXT[]);
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_purge_accounts(p_dids TEXT[], p_statuses TEXT[], p_remember BOOLEAN[] DEFAULT NULL)
RETURNS INTEGER
LANGUAGE plpgsql
SET search_path = trackerapp, pg_temp
AS $$
DECLARE
  hit TEXT[] := '{}';
  gone TEXT[];
  dids TEXT[];
  statuses TEXT[];
  remember BOOLEAN[];
  deleted TEXT[];
BEGIN
  -- One status per DID (the last one given wins); remembered if any copy asks.
  SELECT array_agg(x.did ORDER BY x.did), array_agg(x.status ORDER BY x.did), array_agg(x.remember ORDER BY x.did)
    INTO dids, statuses, remember
  FROM (
    SELECT DISTINCT ON (u.did) u.did, u.status,
           bool_or(COALESCE(u.remember, FALSE)) OVER (PARTITION BY u.did) AS remember
    FROM unnest(p_dids, p_statuses, COALESCE(p_remember, '{}'::BOOLEAN[])) WITH ORDINALITY AS u(did, status, remember, n)
    WHERE u.did IS NOT NULL
    ORDER BY u.did, u.n DESC
  ) x;
  IF dids IS NULL THEN RETURN 0; END IF;
  deleted := ARRAY(SELECT y.did FROM unnest(dids, statuses) AS y(did, status) WHERE y.status = 'deleted');

  WITH g AS (DELETE FROM trackerapp_tracker_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_entry_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_folder_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_challenge_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_challenge_participant_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_comment_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_follow_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_like_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_block_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_progress_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_referral_records WHERE did = ANY(dids) RETURNING did) SELECT array_agg(DISTINCT did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');
  WITH g AS (DELETE FROM trackerapp_notifications WHERE actor_did = ANY(dids) RETURNING actor_did) SELECT array_agg(DISTINCT actor_did) INTO gone FROM g; hit := hit || COALESCE(gone, '{}');

  IF cardinality(deleted) > 0 THEN
    DELETE FROM trackerapp_notifications WHERE recipient_did = ANY(deleted);
    -- 024's tables, when 024 is applied (a schedule also goes with its
    -- subscription, ON DELETE CASCADE; both are keyed by the owner's did).
    IF to_regclass('trackerapp.trackerapp_push_schedules') IS NOT NULL THEN
      EXECUTE 'DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = ANY($1)' USING deleted;
    END IF;
    IF to_regclass('trackerapp.trackerapp_push_subscriptions') IS NOT NULL THEN
      EXECUTE 'DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = ANY($1)' USING deleted;
    END IF;
    DELETE FROM trackerapp_inactive_accounts WHERE did = ANY(deleted);
  END IF;

  INSERT INTO trackerapp_inactive_accounts (did, status)
  SELECT y.did, y.status
  FROM unnest(dids, statuses, remember) AS y(did, status, remember)
  WHERE y.status IS DISTINCT FROM 'deleted' AND (y.did = ANY(hit) OR y.remember)
  ON CONFLICT (did) DO UPDATE SET status = EXCLUDED.status, purged_at = NOW();

  RETURN (SELECT COUNT(DISTINCT d) FROM unnest(hit) AS d);
END
$$;

-- Only the consumer (service role) may call it.
REVOKE ALL ON FUNCTION trackerapp.trackerapp_purge_accounts(TEXT[], TEXT[], BOOLEAN[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_purge_accounts(TEXT[], TEXT[], BOOLEAN[]) FROM anon, authenticated;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_purge_accounts(TEXT[], TEXT[], BOOLEAN[]) TO service_role;
    GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_inactive_accounts TO service_role;
  END IF;
END
$$;


-- ── 7. trackerapp_supporters.stripe_checkout_session ─────────────────────────
-- Written by checkout on the account's row (making an inactive row when there
-- is none yet), read back by the next checkout. Not granted to anon or
-- authenticated: section 1 grants them `did` and `status` only.
ALTER TABLE trackerapp.trackerapp_supporters
  ADD COLUMN IF NOT EXISTS stripe_checkout_session TEXT;
