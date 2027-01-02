-- ============================================================================
-- 040_usage.sql: how much the app is used, for its admins (trackerapp schema)
-- docs/design/decisions.md D-71, docs/SETUP.md, docs/design/account-deletion.md
-- §3.2. Run after 038. Idempotent: safe to run again. Before or after the
-- backend that knows it: until it is in, no open is counted and the Usage part
-- of Settings' Admin page says it isn't set up.
--
-- After any re-run of 028, 031, 032, 034 or 038, run this again: it makes
-- 038's trackerapp_forget_private and trackerapp_account_dids again, each with
-- the table of section 1 in it.
--
-- What is counted, and from what:
--
--   * Logs, new trackers, follows, likes, replies and challenges come from the
--     index, the copy of public records the app already keeps. Nothing new is
--     kept for them, and nothing in a private space is in them.
--   * Who opens the app is in no record: more than half of the people here on a
--     given day log nothing in public. So the server keeps, for each account,
--     the first and the last day it opened the app (two dates, never a time and
--     never a list of days), and beside it one number per day, week and month:
--     how many accounts opened it. The dates are what lets each account be
--     counted once; the numbers name nobody.
--
-- PRIVATE, like 021's reports: read and written only by the backend with the
-- service-role key. RLS on with no policy, privileges revoked from the app's
-- key, and the functions are the service role's alone. Only an admin is shown
-- any of it (backend/api/admin/usage.js, which asks D-55's list on every call).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. The first and the last day an account opened the app (PRIVATE) ───────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_account_seen (
  did        TEXT PRIMARY KEY,   -- from the session, never from the request
  first_day  DATE NOT NULL,
  last_day   DATE NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_account_seen_first
  ON trackerapp.trackerapp_account_seen(first_day);

ALTER TABLE trackerapp.trackerapp_account_seen ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_account_seen FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_account_seen TO service_role;

-- ── 2. How many opened it, by day, week and month (PRIVATE, names nobody) ───
-- A week starts on its Monday and a month on its first. Someone who opens the
-- app on three days of a week is one in that week's number, so the three can't
-- be worked out from each other and each is kept.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_usage_opened (
  unit    TEXT NOT NULL CHECK (unit IN ('day', 'week', 'month')),
  start   DATE NOT NULL,
  people  INTEGER NOT NULL CHECK (people >= 0),
  PRIMARY KEY (unit, start)
);

ALTER TABLE trackerapp.trackerapp_usage_opened ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_usage_opened FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_usage_opened TO service_role;

-- ── 3. An account opened the app ────────────────────────────────────────────
-- Called from /oauth/session, which every launch asks. The first call of a day
-- moves the account's last day on and counts it in the day's number, and in the
-- week's and the month's when it hadn't opened the app in them yet; any later
-- call of that day changes nothing and takes no lock. TRUE when it counted.
--
-- Only for an account with a session that stands, locked against Delete
-- account's function as it looks (it marks the sessions first): a call already
-- on its way when someone deletes their data can't put a row back
-- (docs/design/account-deletion.md §9.3).
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_seen(p_did TEXT, p_tz TEXT DEFAULT 'UTC')
RETURNS BOOLEAN
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '3s'
AS $$
DECLARE
  v_today DATE := (NOW() AT TIME ZONE p_tz)::DATE;
  v_last  DATE;
BEGIN
  IF p_did IS NULL OR NOT starts_with(p_did, 'did:') THEN
    RETURN FALSE;
  END IF;
  SELECT s.last_day INTO v_last FROM trackerapp.trackerapp_account_seen s WHERE s.did = p_did;
  IF v_last >= v_today THEN
    RETURN FALSE;
  END IF;

  PERFORM 1 FROM trackerapp.trackerapp_frontend_sessions f
    WHERE f.user_did = p_did AND f.expires_at > NOW()
    LIMIT 1 FOR SHARE;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  INSERT INTO trackerapp.trackerapp_account_seen (did, first_day, last_day)
    VALUES (p_did, v_today, v_today) ON CONFLICT (did) DO NOTHING;
  IF FOUND THEN
    v_last := NULL;
  ELSE
    -- Another call may have counted it since the look above.
    SELECT s.last_day INTO v_last FROM trackerapp.trackerapp_account_seen s WHERE s.did = p_did FOR UPDATE;
    IF NOT FOUND OR v_last >= v_today THEN
      RETURN FALSE;
    END IF;
    UPDATE trackerapp.trackerapp_account_seen SET last_day = v_today WHERE did = p_did;
  END IF;

  INSERT INTO trackerapp.trackerapp_usage_opened AS o (unit, start, people)
    SELECT u.unit, date_trunc(u.unit, v_today::TIMESTAMP)::DATE, 1
      FROM (VALUES ('day'), ('week'), ('month')) AS u(unit)
     WHERE v_last IS NULL OR v_last < date_trunc(u.unit, v_today::TIMESTAMP)::DATE
  ON CONFLICT (unit, start) DO UPDATE SET people = o.people + 1;
  RETURN TRUE;
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_seen(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_seen(TEXT, TEXT) TO service_role;

-- ── 4. Who was here before this was counted ─────────────────────────────────
-- Everyone who has signed in, from what signing in left: the day they accepted
-- the terms and the days of their sign-ins. Without it everyone already here
-- would be new on the day this is applied. The number of the day, week and
-- month it is applied in starts from the same days, in Eastern time as the
-- backend's are (lib/usage.js, ZONE); earlier ones were
-- never counted and stay unknown. A re-run adds nobody twice and never touches
-- a number.
WITH signs AS (
            SELECT did, accepted_at AS at FROM trackerapp.trackerapp_terms_acceptances
  UNION ALL SELECT user_did, created_at FROM trackerapp.trackerapp_frontend_sessions
  UNION ALL SELECT sub, created_at FROM trackerapp.trackerapp_oauth_sessions
  UNION ALL SELECT sub, updated_at FROM trackerapp.trackerapp_oauth_sessions
)
INSERT INTO trackerapp.trackerapp_account_seen (did, first_day, last_day)
SELECT did, MIN((at AT TIME ZONE 'America/New_York')::DATE), MAX((at AT TIME ZONE 'America/New_York')::DATE)
  FROM signs
 WHERE starts_with(did, 'did:') AND at IS NOT NULL AND at <= NOW()
 GROUP BY did
ON CONFLICT (did) DO NOTHING;

INSERT INTO trackerapp.trackerapp_usage_opened (unit, start, people)
SELECT u.unit, date_trunc(u.unit, NOW() AT TIME ZONE 'America/New_York')::DATE, COUNT(*)
  FROM trackerapp.trackerapp_account_seen s
 CROSS JOIN (VALUES ('day'), ('week'), ('month')) AS u(unit)
 WHERE s.last_day >= date_trunc(u.unit, NOW() AT TIME ZONE 'America/New_York')::DATE
   AND NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_usage_opened)
 GROUP BY u.unit;

-- ── 5. What the Usage page reads ────────────────────────────────────────────
-- One answer with everything on it:
--
--   { today, first, counted,
--     totals: { people, trackers, logs },
--     day: [row], week: [row], month: [row],
--     top: { day: [{ did, logs, trackers }], week: […], month: […] } }
--
--   row: { d, opened, people, logging, logs, auto, trackers, social, challenges }
--
-- `d` is the day, the week's Monday or the month's first. A period with nothing
-- in it has no row, and `opened` is null in one from before `counted`, the day
-- opens began to be counted. 56 days, 27 weeks and 24 months are read: what the
-- page's charts draw and the same again before it. Nothing older than p_from is
-- counted.
--
--   opened      accounts that opened the app (section 2)
--   people      accounts here for the first time
--   logging     accounts that logged something by hand
--   logs        entries logged by hand
--   auto        entries an app or a file logged by itself, imported history never
--   trackers    trackers made
--   social      follows, likes, replies and notes
--   challenges  challenges made or joined
--
-- A record's day is when it was made, or when the index first had it where the
-- record claims a later one. Days run in p_tz. `top` is who logged the most by
-- hand in the day, week and month today is in; those records are public.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_usage(p_tz TEXT DEFAULT 'UTC', p_from DATE DEFAULT '2000-01-01', p_top INTEGER DEFAULT 20)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SET search_path = ''
SET statement_timeout = '15s'
AS $$
DECLARE
  v_today   DATE := (NOW() AT TIME ZONE p_tz)::DATE;
  v_first   DATE := GREATEST(p_from, (date_trunc('month', v_today::TIMESTAMP) - INTERVAL '23 months')::DATE);
  v_counted DATE := (SELECT MIN(start) FROM trackerapp.trackerapp_usage_opened WHERE unit = 'day');
  v_answer  JSONB;
BEGIN
  WITH
  logs AS MATERIALIZED (
    SELECT e.did, e.tracker_uri, e.auto, (LEAST(e.created_at, e.indexed_at) AT TIME ZONE p_tz)::DATE AS day
      FROM trackerapp.trackerapp_entry_records e
     WHERE NOT e.backfill
  ),
  facts AS (
              SELECT CASE WHEN auto THEN 'auto' ELSE 'log' END AS kind, did, day FROM logs
    UNION ALL SELECT 'person', did, first_day FROM trackerapp.trackerapp_account_seen
    UNION ALL SELECT 'tracker', did, (LEAST(created_at, indexed_at) AT TIME ZONE p_tz)::DATE FROM trackerapp.trackerapp_tracker_records
    UNION ALL SELECT 'social', did, (LEAST(created_at, indexed_at) AT TIME ZONE p_tz)::DATE FROM trackerapp.trackerapp_follow_records
    UNION ALL SELECT 'social', did, (LEAST(created_at, indexed_at) AT TIME ZONE p_tz)::DATE FROM trackerapp.trackerapp_like_records
    UNION ALL SELECT 'social', did, (LEAST(created_at, indexed_at) AT TIME ZONE p_tz)::DATE FROM trackerapp.trackerapp_comment_records
    UNION ALL SELECT 'challenge', did, (LEAST(created_at, indexed_at) AT TIME ZONE p_tz)::DATE FROM trackerapp.trackerapp_challenge_records
    -- Whoever makes a challenge joins it too: that is one thing done, not two.
    UNION ALL SELECT 'challenge', p.did, (LEAST(p.created_at, p.indexed_at) AT TIME ZONE p_tz)::DATE
                FROM trackerapp.trackerapp_challenge_participant_records p
               WHERE NOT starts_with(p.challenge_uri, 'at://' || p.did || '/')
  ),
  units AS (
    SELECT * FROM (VALUES
      ('day',   v_today - 55),
      ('week',  (date_trunc('week', v_today::TIMESTAMP) - INTERVAL '26 weeks')::DATE),
      ('month', (date_trunc('month', v_today::TIMESTAMP) - INTERVAL '23 months')::DATE)
    ) AS u(unit, since)
  ),
  counted AS (
    SELECT u.unit, date_trunc(u.unit, f.day::TIMESTAMP)::DATE AS d,
           COUNT(*) FILTER (WHERE f.kind = 'person')           AS people,
           COUNT(DISTINCT f.did) FILTER (WHERE f.kind = 'log') AS logging,
           COUNT(*) FILTER (WHERE f.kind = 'log')              AS logs,
           COUNT(*) FILTER (WHERE f.kind = 'auto')             AS auto,
           COUNT(*) FILTER (WHERE f.kind = 'tracker')          AS trackers,
           COUNT(*) FILTER (WHERE f.kind = 'social')           AS social,
           COUNT(*) FILTER (WHERE f.kind = 'challenge')        AS challenges
      FROM facts f JOIN units u ON f.day >= GREATEST(u.since, p_from) AND f.day <= v_today
     GROUP BY 1, 2
  ),
  opens AS (
    SELECT o.unit, o.start AS d, o.people AS opened
      FROM trackerapp.trackerapp_usage_opened o JOIN units u ON u.unit = o.unit AND o.start >= u.since
  ),
  merged AS (
    SELECT COALESCE(c.unit, o.unit) AS unit, COALESCE(c.d, o.d) AS d, jsonb_build_object(
             'd', COALESCE(c.d, o.d),
             'opened', o.opened,
             'people', COALESCE(c.people, 0), 'logging', COALESCE(c.logging, 0),
             'logs', COALESCE(c.logs, 0), 'auto', COALESCE(c.auto, 0),
             'trackers', COALESCE(c.trackers, 0), 'social', COALESCE(c.social, 0),
             'challenges', COALESCE(c.challenges, 0)) AS r
      FROM counted c FULL JOIN opens o ON o.unit = c.unit AND o.d = c.d
  ),
  lists AS (
    SELECT u.unit, COALESCE(jsonb_agg(m.r ORDER BY m.d) FILTER (WHERE m.r IS NOT NULL), '[]'::JSONB) AS l
      FROM units u LEFT JOIN merged m ON m.unit = u.unit GROUP BY u.unit
  ),
  loggers AS (
    SELECT u.unit, l.did, COUNT(*) AS logs, COUNT(DISTINCT l.tracker_uri) AS trackers,
           ROW_NUMBER() OVER (PARTITION BY u.unit ORDER BY COUNT(*) DESC, COUNT(DISTINCT l.tracker_uri) DESC, l.did) AS place
      FROM logs l JOIN units u ON l.day >= GREATEST(date_trunc(u.unit, v_today::TIMESTAMP)::DATE, p_from) AND l.day <= v_today
     WHERE NOT l.auto
     GROUP BY u.unit, l.did
  ),
  tops AS (
    SELECT u.unit, COALESCE(jsonb_agg(jsonb_build_object('did', g.did, 'logs', g.logs, 'trackers', g.trackers) ORDER BY g.place)
                            FILTER (WHERE g.did IS NOT NULL), '[]'::JSONB) AS l
      FROM units u LEFT JOIN loggers g ON g.unit = u.unit AND g.place <= GREATEST(p_top, 0) GROUP BY u.unit
  )
  SELECT jsonb_build_object(
           'today', v_today, 'first', v_first, 'counted', v_counted,
           'totals', jsonb_build_object(
             'people',   (SELECT COUNT(*) FROM trackerapp.trackerapp_account_seen),
             'trackers', (SELECT COUNT(*) FROM trackerapp.trackerapp_tracker_records),
             'logs',     (SELECT COUNT(*) FROM logs WHERE NOT auto)),
           'top', (SELECT jsonb_object_agg(unit, l) FROM tops))
         || (SELECT jsonb_object_agg(unit, l) FROM lists)
    INTO v_answer;
  RETURN v_answer;
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_usage(TEXT, DATE, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_usage(TEXT, DATE, INTEGER) TO service_role;

-- ── 6. Every account we hold something of (PRIVATE) ─────────────────────────
-- 038's view with section 1's table in it: its row outlives the sessions, so
-- the account must still be found when its host says it is gone.
CREATE OR REPLACE VIEW trackerapp.trackerapp_account_dids
WITH (security_invoker = true) AS
            SELECT did FROM trackerapp.trackerapp_tracker_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_entry_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_challenge_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_challenge_participant_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_folder_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_comment_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_follow_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_like_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_block_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_progress_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_referral_records
  UNION ALL SELECT did FROM trackerapp.trackerapp_group_declarations
  UNION ALL SELECT did FROM trackerapp.trackerapp_graph_settings
  UNION ALL SELECT sub FROM trackerapp.trackerapp_oauth_sessions WHERE starts_with(sub, 'did:')
  UNION ALL SELECT user_did FROM trackerapp.trackerapp_frontend_sessions WHERE user_did <> ''
  UNION ALL SELECT did FROM trackerapp.trackerapp_oauth_wanted
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_subscriptions
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_schedules
  UNION ALL SELECT did FROM trackerapp.trackerapp_space_notify
  UNION ALL SELECT reporter_did FROM trackerapp.trackerapp_reports
  UNION ALL SELECT did FROM trackerapp.trackerapp_supporter_entitlements WHERE did IS NOT NULL
  UNION ALL SELECT did FROM trackerapp.trackerapp_appstore_accounts
  UNION ALL SELECT did FROM trackerapp.trackerapp_terms_acceptances
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_emails
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_seen
  UNION ALL SELECT actor_did FROM trackerapp.trackerapp_moderation_actions WHERE actor_did <> 'deleted'
  UNION ALL SELECT lifted_by FROM trackerapp.trackerapp_moderation_actions WHERE lifted_by IS NOT NULL AND lifted_by <> 'deleted';
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 7. What only the server holds of an account, but for its sign-in ────────
-- 038's function with section 1's table in it, and nothing else changed.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_forget_private(p_did TEXT, p_late BOOLEAN DEFAULT FALSE)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_support JSONB;
BEGIN
  IF p_late AND (
    EXISTS (SELECT 1 FROM trackerapp.trackerapp_oauth_sessions WHERE sub = p_did)
    OR EXISTS (SELECT 1 FROM trackerapp.trackerapp_frontend_sessions WHERE user_did = p_did)
  ) THEN
    RETURN NULL;
  END IF;

  DELETE FROM trackerapp.trackerapp_oauth_wanted WHERE did = p_did;
  UPDATE trackerapp.trackerapp_oauth_collections
     SET requested_by = 'deleted' WHERE requested_by = p_did;

  -- Reminders, and the reports they sent. One about them is someone else's.
  DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_reports WHERE reporter_did = p_did;

  -- What moderators did about them, but what still stands (a hide, a limit,
  -- a stop); and their name off what they did as a moderator.
  DELETE FROM trackerapp.trackerapp_moderation_actions
   WHERE subject_did = p_did
     AND NOT (action IN ('hide', 'limit', 'stop') AND lifted_at IS NULL);
  -- What is kept says only that it stands: no note, no count of reports.
  UPDATE trackerapp.trackerapp_moderation_actions
     SET note = NULL, reports = NULL WHERE subject_did = p_did;
  UPDATE trackerapp.trackerapp_moderation_actions
     SET actor_did = 'deleted' WHERE actor_did = p_did;
  UPDATE trackerapp.trackerapp_moderation_actions
     SET lifted_by = 'deleted' WHERE lifted_by = p_did;

  -- Their sessions as groups, and everyone's as this account when it is one;
  -- and that their host tells us of what a group leaves in their inbox.
  DELETE FROM trackerapp.trackerapp_oauth_sessions
   WHERE starts_with(sub, 'group:' || p_did || '::')
      OR (starts_with(sub, 'group:') AND right(sub, length(p_did) + 2) = '::' || p_did);
  DELETE FROM trackerapp.trackerapp_space_notify WHERE did = p_did;

  -- Their email address and email choices (the `withheld` mark with them),
  -- and that they accepted the terms. One who signs in again is asked again,
  -- and their host gives the address again.
  DELETE FROM trackerapp.trackerapp_account_emails WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_terms_acceptances WHERE did = p_did;

  -- The first and the last day they opened the app. The counts they are in
  -- name nobody and stay as they are.
  DELETE FROM trackerapp.trackerapp_account_seen WHERE did = p_did;

  -- Support: what is live is answered, then the account comes off it. A live
  -- Stripe row keeps its state: with no account on it, it is still to cancel
  -- (backend/lib/stripe.js). 016's 'legacy:<did>' rows name no subscription.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'provider', e.provider, 'id', e.external_id,
           'renews', e.will_renew, 'until', e.expires_at)), '[]'::JSONB)
    INTO v_support
    FROM trackerapp.trackerapp_supporter_entitlements e
   WHERE e.did = p_did AND e.state IN ('active', 'grace', 'billing_retry')
     AND (e.expires_at IS NULL OR e.expires_at > NOW() - INTERVAL '60 days');
  DELETE FROM trackerapp.trackerapp_supporter_entitlements
   WHERE did = p_did AND (provider = 'patreon' OR starts_with(external_id, 'legacy:'));
  UPDATE trackerapp.trackerapp_supporter_entitlements
     SET did = NULL, customer_ref = NULL, updated_at = NOW()
   WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_appstore_accounts WHERE did = p_did;
  IF to_regclass('trackerapp.trackerapp_supporters_016') IS NOT NULL THEN
    EXECUTE 'DELETE FROM trackerapp.trackerapp_supporters_016 WHERE did = $1' USING p_did;
  END IF;

  RETURN v_support;
END;
$$;

NOTIFY pgrst, 'reload schema';
