-- ============================================================================
-- 042_invite_rewards.sql: supporter status earned by inviting friends
-- (trackerapp schema)
-- docs/design/decisions.md D-78, docs/SUPPORTERS.md "Earned by inviting
-- friends". Run after 041 (and 037). Idempotent: safe to run again, and after
-- any re-run of 028, 031, 032, 034, 038, 040 or 041 it must be: it makes their
-- trackerapp_account_dids and trackerapp_forget_private again, each with the
-- table below in it. Before or after the backend that reads it: an older one
-- never asks, and a newer one without it offers nothing.
--
-- A friend counts once all of this is true, by this server's own records:
--
--   * their account says who invited them (the public app.ethogram.referral
--     record 018 indexes), and it isn't themselves;
--   * they are new: they accepted the terms for the first time after the
--     person who invited them did, and said who invited them within two weeks
--     of it. So two people already here can't invite each other;
--   * they have made a tracker; and
--   * they have logged by hand on p_days different days (3), a day being the
--     day the index first heard of the log (041's first_seen_at, which an
--     edit never moves), and the log being for that day or one
--     of the two before it. So a week typed in at once is one day.
--
-- What nobody can be counted for: a friend who tracks only in a private space,
-- whose logs never reach the index, or whose trackers only count themselves.
--
-- trackerapp_invited_friends keeps who has counted, so a friend who stops
-- later still does. What is earned is a row of 027's
-- trackerapp_supporter_entitlements (provider 'invites', one per step, with
-- its end date), so the badge, the free limits and every screen read it as
-- any other support. The steps themselves are the backend's
-- (backend/lib/invites.js), passed in, so they change with no migration.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. One more way to be a supporter ───────────────────────────────────────
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  DROP CONSTRAINT IF EXISTS trackerapp_supporter_entitlements_provider_check;
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  ADD CONSTRAINT trackerapp_supporter_entitlements_provider_check
  CHECK (provider IN ('stripe', 'apple', 'patreon', 'grant', 'invites'));
-- '<did>/<friends>', and always an end: nothing earned this way is for good.
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  DROP CONSTRAINT IF EXISTS trackerapp_supporter_entitlements_invites_check;
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  ADD CONSTRAINT trackerapp_supporter_entitlements_invites_check
  CHECK (provider <> 'invites' OR (external_id ~ '^did:[a-z0-9]+:[^/]+/[0-9]+$' AND expires_at IS NOT NULL));

-- ── 2. The friends who have counted (PRIVATE) ───────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_invited_friends (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  referrer_did TEXT NOT NULL,                       -- who invited them
  friend_did   TEXT UNIQUE,                         -- NULL once they delete their data: the count stays, who it was doesn't
  counted_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_invited_friends_referrer
  ON trackerapp.trackerapp_invited_friends(referrer_did);
ALTER TABLE trackerapp.trackerapp_invited_friends ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_invited_friends FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_invited_friends TO service_role;

-- ── 3. Counting, and giving what is earned ──────────────────────────────────
-- p_did is the account asking, from its session. p_steps is
-- [{ "friends": 3, "months": 3 }, …]. Asked each time the app reads whether
-- the account is a supporter, so the months begin when they next open it and
-- no clock has to run here.
--
-- Each step is given once. Reaching a higher one gives that one alone, from
-- that day: a year at ten, not a year and what was left of three months, and
-- a lower step is never given after a higher one. Nothing is given while the
-- account is a supporter some other way: it waits (`waiting`), and begins once
-- that has ended, so nobody's months run out beside a plan they pay for.
--
-- Answers { joined, counted, given, until, waiting, granted, friends: [{ did,
-- state }] }: `given` the highest step given, `until` when what was earned
-- ends while it counts, `waiting` a step reached and not begun, `granted` true
-- only on the call that gave it. A friend's state is 'counted', 'started'
-- (joined, not counted yet) or 'before' (was already here: never counts). An
-- account a moderator stopped (038) neither counts nor earns.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_invites(p_did TEXT, p_steps JSONB, p_days INTEGER DEFAULT 3)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_stopped TEXT[] := trackerapp_private.moderation_stopped();
  v_mine    TIMESTAMPTZ;
  v_counted INTEGER;
  v_joined  INTEGER;
  v_friends JSONB;
  v_given   INTEGER;
  v_step    RECORD;
  v_other   BOOLEAN;
  v_until   TIMESTAMPTZ;
  v_granted BOOLEAN := FALSE;
  v_waiting INTEGER;
BEGIN
  IF p_did IS NULL OR p_did !~ '^did:[a-z0-9]+:[A-Za-z0-9._:%-]+$' THEN
    RAISE EXCEPTION 'not a DID: %', COALESCE(p_did, 'NULL') USING ERRCODE = '22023';
  END IF;
  -- One call at a time for one account.
  PERFORM pg_advisory_xact_lock(hashtext('trackerapp_invites:' || p_did));

  SELECT MIN(t.accepted_at) INTO v_mine
    FROM trackerapp.trackerapp_terms_acceptances t WHERE t.did = p_did;

  IF NOT (p_did = ANY(v_stopped)) THEN
    INSERT INTO trackerapp.trackerapp_invited_friends (referrer_did, friend_did)
    SELECT p_did, r.did
      FROM trackerapp.trackerapp_referral_records r
      CROSS JOIN LATERAL (
        SELECT MIN(t.accepted_at) AS here_at
          FROM trackerapp.trackerapp_terms_acceptances t WHERE t.did = r.did
      ) f
     WHERE r.referrer_did = p_did AND r.did <> p_did
       AND NOT (r.did = ANY(v_stopped))
       AND f.here_at > v_mine
       AND r.indexed_at <= f.here_at + INTERVAL '14 days'
       AND NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_invited_friends k WHERE k.friend_did = r.did)
       AND EXISTS (SELECT 1 FROM trackerapp.trackerapp_tracker_records t WHERE t.did = r.did)
       AND (
         SELECT COUNT(DISTINCT (e.first_seen_at AT TIME ZONE 'UTC')::DATE)
           FROM trackerapp.trackerapp_entry_records e
          WHERE e.did = r.did AND e.auto IS NOT TRUE AND e.backfill IS NOT TRUE
            -- A day ahead of UTC is a day somewhere.
            AND e.entry_date BETWEEN (e.first_seen_at AT TIME ZONE 'UTC')::DATE - 2 AND (e.first_seen_at AT TIME ZONE 'UTC')::DATE + 1
       ) >= GREATEST(1, p_days)
    ON CONFLICT (friend_did) DO NOTHING;
  END IF;

  SELECT COUNT(*) INTO v_counted
    FROM trackerapp.trackerapp_invited_friends k WHERE k.referrer_did = p_did;

  WITH people AS (
    SELECT r.did, r.indexed_at AS said_at,
           CASE
             WHEN EXISTS (SELECT 1 FROM trackerapp.trackerapp_invited_friends k WHERE k.friend_did = r.did AND k.referrer_did = p_did) THEN 'counted'
             WHEN f.here_at <= v_mine OR r.indexed_at > f.here_at + INTERVAL '14 days' THEN 'before'
             ELSE 'started'
           END AS state
      FROM trackerapp.trackerapp_referral_records r
      CROSS JOIN LATERAL (
        SELECT MIN(t.accepted_at) AS here_at
          FROM trackerapp.trackerapp_terms_acceptances t WHERE t.did = r.did
      ) f
     WHERE r.referrer_did = p_did AND r.did <> p_did AND NOT (r.did = ANY(v_stopped))
  )
  SELECT COUNT(*),
         COALESCE((SELECT jsonb_agg(jsonb_build_object('did', n.did, 'state', n.state) ORDER BY n.said_at DESC, n.did)
                     FROM (SELECT * FROM people ORDER BY said_at DESC, did LIMIT 50) n), '[]'::JSONB)
    INTO v_joined, v_friends
    FROM people;

  SELECT MAX(split_part(e.external_id, '/', 2)::INTEGER) INTO v_given
    FROM trackerapp.trackerapp_supporter_entitlements e
   WHERE e.provider = 'invites' AND starts_with(e.external_id, p_did || '/');

  -- The highest step reached, if it is past the last one given.
  SELECT (s->>'friends')::INTEGER AS friends, (s->>'months')::INTEGER AS months INTO v_step
    FROM jsonb_array_elements(COALESCE(p_steps, '[]'::JSONB)) s
   WHERE (s->>'friends')::INTEGER BETWEEN 1 AND v_counted AND (s->>'months')::INTEGER > 0
   ORDER BY 1 DESC LIMIT 1;
  IF FOUND AND v_step.friends > COALESCE(v_given, 0) AND NOT (p_did = ANY(v_stopped)) THEN
    -- 037's rule for who counts now, whatever else makes them one.
    v_other := EXISTS (
      SELECT 1 FROM trackerapp.trackerapp_supporter_entitlements e
       WHERE e.did = p_did AND e.provider <> 'invites' AND e.counts AND (
         (e.state = 'active' AND (e.expires_at IS NULL OR e.expires_at + INTERVAL '1 day' > NOW()))
         OR (e.state = 'grace' AND COALESCE(e.grace_expires_at, e.expires_at + INTERVAL '1 day') > NOW()))
    ) OR EXISTS (SELECT 1 FROM trackerapp.trackerapp_anisota_members a WHERE a.did = p_did AND a.active);
    IF v_other THEN
      v_waiting := v_step.friends;
    ELSE
      INSERT INTO trackerapp.trackerapp_supporter_entitlements
        (provider, external_id, did, state, tier, counts, expires_at, will_renew, signed_at)
      VALUES ('invites', p_did || '/' || v_step.friends, p_did, 'active', 'invites', TRUE,
              NOW() + make_interval(months => v_step.months), FALSE, NOW())
      ON CONFLICT (provider, external_id) DO NOTHING;
      v_granted := FOUND;
      v_given := v_step.friends;
    END IF;
  END IF;

  SELECT MAX(e.expires_at) INTO v_until
    FROM trackerapp.trackerapp_supporter_entitlements e
   WHERE e.provider = 'invites' AND e.did = p_did AND e.state = 'active' AND e.counts AND e.expires_at > NOW();

  RETURN jsonb_build_object('joined', v_joined, 'counted', v_counted, 'given', v_given, 'until', v_until,
                            'waiting', v_waiting, 'granted', v_granted, 'friends', v_friends);
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_invites(TEXT, JSONB, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_invites(TEXT, JSONB, INTEGER) TO service_role;

-- ── 4. Every account we hold something of (PRIVATE) ─────────────────────────
-- 041's view with the table above in it.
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
  UNION ALL SELECT lifted_by FROM trackerapp.trackerapp_moderation_actions WHERE lifted_by IS NOT NULL AND lifted_by <> 'deleted'
  UNION ALL SELECT did FROM trackerapp.trackerapp_group_starts
  UNION ALL SELECT referrer_did FROM trackerapp.trackerapp_invited_friends
  UNION ALL SELECT friend_did FROM trackerapp.trackerapp_invited_friends WHERE friend_did IS NOT NULL;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 5. What only the server holds of an account, but for its sign-in ────────
-- 041's function with the friends they invited, and what that earned, in it.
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

  -- Which groups they started on our group host, and who started this account
  -- when it is a group. The group itself is its host's, and stays.
  DELETE FROM trackerapp.trackerapp_group_starts WHERE did = p_did OR group_did = p_did;

  -- Their email address and email choices (the `withheld` mark with them),
  -- and that they accepted the terms. One who signs in again is asked again,
  -- and their host gives the address again.
  DELETE FROM trackerapp.trackerapp_account_emails WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_terms_acceptances WHERE did = p_did;

  -- The first and the last day they opened the app. The counts they are in
  -- name nobody and stay as they are.
  DELETE FROM trackerapp.trackerapp_account_seen WHERE did = p_did;

  -- Invites: who they brought goes, and the months it earned, before anything
  -- below looks at what may still bill them. Where they are the friend, the
  -- person who invited them keeps the count and nothing that says who it was.
  DELETE FROM trackerapp.trackerapp_invited_friends WHERE referrer_did = p_did;
  UPDATE trackerapp.trackerapp_invited_friends SET friend_did = NULL WHERE friend_did = p_did;
  DELETE FROM trackerapp.trackerapp_supporter_entitlements
   WHERE provider = 'invites' AND (did = p_did OR starts_with(external_id, p_did || '/'));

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
