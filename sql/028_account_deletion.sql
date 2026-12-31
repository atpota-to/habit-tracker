-- ============================================================================
-- 028_account_deletion.sql: deleting an account (trackerapp schema)
-- docs/design/account-deletion.md §10. Run after 027, BEFORE the backend and
-- the consumer that call it. Idempotent: safe to run again.
-- ============================================================================

-- ── 1. Sessions of an account whose data was deleted ────────────────────────
-- user_did is NOT NULL, so a marked row holds '' in its place: no account is
-- left on it, and its device is told why the session ended.
ALTER TABLE trackerapp.trackerapp_frontend_sessions
  ADD COLUMN IF NOT EXISTS data_deleted BOOLEAN NOT NULL DEFAULT FALSE;
COMMENT ON COLUMN trackerapp.trackerapp_frontend_sessions.data_deleted
  IS 'the person deleted this account''s data: user_did is empty, and expires_at is a year after it (trackerapp_delete_account)';

-- ── 2. Finding an account's notifications, and the reports it sent ──────────
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_actor
  ON trackerapp.trackerapp_notifications(actor_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_notifications_reason
  ON trackerapp.trackerapp_notifications(reason_uri);
CREATE INDEX IF NOT EXISTS idx_trackerapp_reports_reporter
  ON trackerapp.trackerapp_reports(reporter_did);

-- ── 3. Accounts that aren't at their host now (PRIVATE) ─────────────────────
-- said: 'paused' (the host shows it to nobody), 'gone' (it has no such
-- account) or 'silent' (it doesn't answer). since: when that was first said.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_away_accounts (
  did        TEXT PRIMARY KEY,
  said       TEXT NOT NULL CHECK (said IN ('paused', 'gone', 'silent')),
  since      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE trackerapp.trackerapp_away_accounts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_away_accounts FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_away_accounts TO service_role;

-- ── 4. Every account we hold something of (PRIVATE) ─────────────────────────
-- For the consumer (is an account in a notice ours, and the weekly look) and
-- the Stripe webhook (is this someone we still know).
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
  UNION ALL SELECT sub FROM trackerapp.trackerapp_oauth_sessions
  UNION ALL SELECT user_did FROM trackerapp.trackerapp_frontend_sessions WHERE user_did <> ''
  UNION ALL SELECT did FROM trackerapp.trackerapp_oauth_wanted
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_subscriptions
  UNION ALL SELECT did FROM trackerapp.trackerapp_push_schedules
  UNION ALL SELECT reporter_did FROM trackerapp.trackerapp_reports
  UNION ALL SELECT did FROM trackerapp.trackerapp_supporter_entitlements WHERE did IS NOT NULL
  UNION ALL SELECT did FROM trackerapp.trackerapp_appstore_accounts
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_emails;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- The accounts after p_after, in order, a page at a time.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_next_dids(p_after TEXT, p_limit INTEGER)
RETURNS SETOF TEXT
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT DISTINCT a.did FROM trackerapp.trackerapp_account_dids a
   WHERE a.did > COALESCE(p_after, '')
   ORDER BY a.did
   LIMIT LEAST(GREATEST(COALESCE(p_limit, 500), 1), 1000);
$$;

-- ── 5. The index's copy of one account ──────────────────────────────────────
-- What the account wrote, and the notifications to it and from it. What other
-- people wrote (their follows, replies, invitations naming it) is theirs.
-- p_received FALSE: the notifications to it stay, for an account that may come
-- back: they are of other people's records, and nothing reads them again.
-- Returns { rows, board }: board when it was on a challenge's standings.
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
    'trackerapp_referral_records'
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

-- ── 6. The standings, worked out again ──────────────────────────────────────
-- Only a materialized view's owner may refresh it, so this one runs as its
-- owner. It takes nothing and answers nothing. A call of its own: a slow one
-- must not undo a deletion.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_refresh_leaderboard()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET statement_timeout = '25s'
AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY trackerapp.trackerapp_challenge_leaderboard;
END;
$$;

-- ── 7. What only the server holds of an account, but for its sign-in ────────
-- Returns the support that was live: [{ provider, id, renews, until }].
-- p_late: once more, half a minute after a deletion, for what a request that
-- was under way then still wrote (a purchase being checked, a reminder being
-- set); not once they have signed in again (NULL): from then on it is theirs.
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

-- ── 8. Everything the server keeps about one account ────────────────────────
-- One transaction. With p_token: the person asked, from that session, which
-- must be live and theirs (else NULL, and nothing is changed); every session
-- of the account is marked. Without it: the consumer, for an account that is
-- gone from the network; its sessions are deleted.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_delete_account(p_did TEXT, p_token TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_index   JSONB;
  v_support JSONB;
BEGIN
  IF p_token IS NOT NULL THEN
    PERFORM 1 FROM trackerapp.trackerapp_frontend_sessions s
      WHERE s.token = p_token AND s.user_did = p_did AND s.expires_at > NOW()
      FOR UPDATE;
    IF NOT FOUND THEN
      RETURN NULL;
    END IF;
  END IF;

  -- The index's copy (and the check that p_did is a DID).
  v_index := trackerapp.trackerapp_forget_index(p_did);

  -- Signing in.
  IF p_token IS NULL THEN
    DELETE FROM trackerapp.trackerapp_frontend_sessions WHERE user_did = p_did;
  ELSE
    UPDATE trackerapp.trackerapp_frontend_sessions
       SET user_did = '', data_deleted = TRUE, expires_at = NOW() + INTERVAL '365 days'
     WHERE user_did = p_did;
  END IF;
  DELETE FROM trackerapp.trackerapp_oauth_sessions WHERE sub = p_did;
  -- A sign-in under way: the DID as a value of its own, not inside an address
  -- (someone else signing in from this account's page).
  DELETE FROM trackerapp.trackerapp_oauth_state
   WHERE position('"' || p_did || '"' IN replace(state_data::TEXT, '\"', '"')) > 0;
  DELETE FROM trackerapp.trackerapp_oauth_locks
   WHERE key = '@atproto-oauth-client-' || p_did;
  v_support := trackerapp.trackerapp_forget_private(p_did);
  DELETE FROM trackerapp.trackerapp_away_accounts WHERE did = p_did;

  RETURN jsonb_build_object('board', v_index->'board', 'rows', v_index->'rows', 'support', v_support);
END;
$$;

-- ── 9. An account that isn't at its host ────────────────────────────────────
-- 'silent' never takes the place of another word. For the other two the
-- index's copy goes, but for the notifications to it, and reminders stop, at once.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_set_away(p_did TEXT, p_said TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  v_said  TEXT;
  v_since TIMESTAMPTZ;
  v_index JSONB := '{}'::JSONB;
BEGIN
  INSERT INTO trackerapp.trackerapp_away_accounts AS a (did, said)
  VALUES (p_did, p_said)
  ON CONFLICT (did) DO UPDATE SET
    since      = CASE WHEN EXCLUDED.said IN (a.said, 'silent') THEN a.since ELSE NOW() END,
    said       = CASE WHEN EXCLUDED.said = 'silent' THEN a.said ELSE EXCLUDED.said END,
    checked_at = NOW()
  RETURNING a.said, a.since INTO v_said, v_since;

  IF v_said <> 'silent' OR v_since < NOW() - INTERVAL '30 days' THEN
    v_index := trackerapp.trackerapp_forget_index(p_did, FALSE);
  END IF;
  IF v_said <> 'silent' THEN
    DELETE FROM trackerapp.trackerapp_push_schedules WHERE did = p_did;
    DELETE FROM trackerapp.trackerapp_push_subscriptions WHERE did = p_did;
  END IF;
  RETURN v_index || jsonb_build_object('said', v_said, 'since', v_since);
END;
$$;

-- ── 10. Sessions that have run out ──────────────────────────────────────────
-- Once a day. An OAuth row that no session of ours can use any more goes too.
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
       SELECT 1 FROM trackerapp.trackerapp_frontend_sessions s WHERE s.user_did = o.sub
     );
$$;

-- ── 11. A Stripe row with no account never gets one ─────────────────────────
-- 027's function with two lines changed: did, and customer_ref, which goes with
-- it. JS twin: backend/lib/supporters.js#mergeEntitlement.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_apply_entitlement(
  p_provider TEXT, p_external_id TEXT, p_did TEXT, p_state TEXT, p_tier TEXT,
  p_product_id TEXT, p_environment TEXT, p_counts BOOLEAN, p_expires_at TIMESTAMPTZ,
  p_grace_expires_at TIMESTAMPTZ, p_will_renew BOOLEAN, p_customer_ref TEXT, p_signed_at TIMESTAMPTZ
) RETURNS SETOF trackerapp.trackerapp_supporter_entitlements
LANGUAGE sql
SET search_path = trackerapp, pg_temp
AS $$
  INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e
    (provider, external_id, did, state, tier, product_id, environment, counts,
     expires_at, grace_expires_at, will_renew, customer_ref, signed_at)
  VALUES
    (p_provider, p_external_id, p_did, p_state, p_tier, p_product_id, p_environment, COALESCE(p_counts, TRUE),
     p_expires_at, p_grace_expires_at, p_will_renew, p_customer_ref,
     CASE WHEN p_signed_at IS NULL THEN NULL ELSE LEAST(p_signed_at, NOW() + INTERVAL '5 minutes') END)
  ON CONFLICT (provider, external_id) DO UPDATE SET
    did              = CASE WHEN e.provider = 'stripe' AND e.did IS NULL THEN NULL ELSE COALESCE(EXCLUDED.did, e.did) END,
    state            = EXCLUDED.state,
    tier             = COALESCE(EXCLUDED.tier, e.tier),
    product_id       = COALESCE(EXCLUDED.product_id, e.product_id),
    environment      = COALESCE(EXCLUDED.environment, e.environment),
    counts           = EXCLUDED.counts,
    expires_at       = EXCLUDED.expires_at,
    grace_expires_at = EXCLUDED.grace_expires_at,
    will_renew       = EXCLUDED.will_renew,
    customer_ref     = CASE WHEN e.provider = 'stripe' AND e.did IS NULL THEN NULL ELSE COALESCE(EXCLUDED.customer_ref, e.customer_ref) END,
    signed_at        = COALESCE(EXCLUDED.signed_at, e.signed_at),
    updated_at       = NOW()
  WHERE e.signed_at IS NULL OR EXCLUDED.signed_at IS NULL OR EXCLUDED.signed_at >= e.signed_at
  RETURNING e.*;
$$;

-- ── 12. Grants ──────────────────────────────────────────────────────────────
-- The server's key only. Never a signed-in or signed-out browser. (11 keeps
-- the grants 027 gave it.)
REVOKE ALL ON FUNCTION trackerapp.trackerapp_next_dids(TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_forget_index(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_refresh_leaderboard() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_forget_private(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_set_away(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_sweep_sessions() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_next_dids(TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_forget_index(TEXT, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_refresh_leaderboard() TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_forget_private(TEXT, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_set_away(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_sweep_sessions() TO service_role;
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role;

NOTIFY pgrst, 'reload schema';
