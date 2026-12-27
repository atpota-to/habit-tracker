-- ============================================================================
-- 031_groups_account_deletion.sql: groups, in what a deletion takes and in the
-- daily sweep (trackerapp schema)
-- docs/design/account-deletion.md §3.2, docs/GROUPS.md. Run after 029 and 030,
-- which make the two tables it names. Idempotent: safe to run again. Run 028
-- again after it and 028's functions are back: run this one after 028, always.
--
-- Signing the app in as a group keeps a session of its own per person, in the
-- same table as everyone's: sub 'group:<person>::<group>'
-- (backend/lib/group-oauth.js). 028 knows a row there by the account's DID
-- alone, so it would leave these behind when the person deletes their account,
-- list one as an account, and sweep every one of them once a day.
-- ============================================================================

-- ── 1. Every account we hold something of (PRIVATE) ─────────────────────────
-- 028's view with three lines changed: the DIDs of the sign-ins only, and the
-- two tables of 029 and 030 (and 027_account_email's, as in 028).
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
  UNION ALL SELECT sub FROM trackerapp.trackerapp_oauth_sessions WHERE starts_with(sub, 'did:')
  UNION ALL SELECT user_did FROM trackerapp.trackerapp_frontend_sessions WHERE user_did <> ''
  UNION ALL SELECT did FROM trackerapp.trackerapp_oauth_wanted
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_subscriptions
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_schedules
  UNION ALL SELECT did FROM trackerapp.trackerapp_space_notify
  UNION ALL SELECT reporter_did FROM trackerapp.trackerapp_reports
  UNION ALL SELECT did FROM trackerapp.trackerapp_supporter_entitlements WHERE did IS NOT NULL
  UNION ALL SELECT did FROM trackerapp.trackerapp_appstore_accounts
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_emails;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 2. The index's copy of one account ──────────────────────────────────────
-- 028's function with one line more: a group's declaration.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_forget_index(p_did TEXT, p_received BOOLEAN DEFAULT TRUE)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_table TEXT;
  v_rows  BIGINT;
  v_total BIGINT := 0;
  v_board BOOLEAN;
BEGIN
  IF p_did IS NULL OR p_did !~ '^did:[a-z0-9]+:.+$' THEN
    RAISE EXCEPTION 'trackerapp_forget_index: not a DID' USING ERRCODE = '22023';
  END IF;

  -- Asked first: afterwards nothing says they were on it.
  SELECT EXISTS (
    SELECT 1 FROM trackerapp.trackerapp_challenge_leaderboard b
     WHERE b.participant_did = p_did
        OR starts_with(b.challenge_uri, 'at://' || p_did || '/')
  ) INTO v_board;

  FOREACH v_table IN ARRAY ARRAY[
    'trackerapp_entry_records',
    'trackerapp_tracker_records',
    'trackerapp_challenge_records',
    'trackerapp_challenge_participant_records',
    'trackerapp_folder_records',
    'trackerapp_comment_records',
    'trackerapp_follow_records',
    'trackerapp_like_records',
    'trackerapp_block_records',
    'trackerapp_progress_records',
    'trackerapp_referral_records',
    'trackerapp_group_declarations'
  ] LOOP
    EXECUTE format('DELETE FROM trackerapp.%I WHERE did = $1', v_table) USING p_did;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    v_total := v_total + v_rows;
  END LOOP;

  DELETE FROM trackerapp.trackerapp_notifications
   WHERE actor_did = p_did OR (p_received AND recipient_did = p_did);

  RETURN jsonb_build_object('rows', v_total, 'board', v_board);
END;
$$;

-- ── 3. What only the server holds of an account, but for its sign-in ────────
-- 028's function with two deletes more.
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

  -- The account's email address and its email choices (027_account_email).
  DELETE FROM trackerapp.trackerapp_account_emails WHERE did = p_did;

  -- Their sessions as groups, and everyone's as this account when it is one;
  -- and that their host tells us of what a group leaves in their inbox.
  DELETE FROM trackerapp.trackerapp_oauth_sessions
   WHERE starts_with(sub, 'group:' || p_did || '::')
      OR (starts_with(sub, 'group:') AND right(sub, length(p_did) + 2) = '::' || p_did);
  DELETE FROM trackerapp.trackerapp_space_notify WHERE did = p_did;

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

-- ── 4. Sessions that have run out ───────────────────────────────────────────
-- 028's function with one condition changed: a session as a group is kept for
-- as long as its person has one of ours.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_sweep_sessions()
RETURNS VOID
LANGUAGE sql
SET search_path = ''
AS $$
  DELETE FROM trackerapp.trackerapp_frontend_sessions WHERE expires_at < NOW();
  DELETE FROM trackerapp.trackerapp_oauth_state WHERE expires_at < NOW();
  DELETE FROM trackerapp.trackerapp_oauth_sessions o
   WHERE o.updated_at < NOW() - INTERVAL '1 hour'
     AND NOT EXISTS (
       SELECT 1 FROM trackerapp.trackerapp_frontend_sessions s
        WHERE s.user_did = CASE WHEN starts_with(o.sub, 'group:')
                                THEN split_part(substr(o.sub, 7), '::', 1) ELSE o.sub END
     );
$$;

NOTIFY pgrst, 'reload schema';
