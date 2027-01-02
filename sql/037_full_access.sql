-- ============================================================================
-- 037_full_access.sql: full access without paying (trackerapp schema)
-- docs/design/decisions.md D-55, docs/SUPPORTERS.md "Full access without
-- paying". Run after 034. Idempotent: safe to run again, and after any re-run
-- of 027_supporters_apple or 028_account_deletion it must be: it makes the
-- first's trackerapp_supporters and the second's trackerapp_delete_account again.
-- Apply it BEFORE the backend that reads it: an older backend never asks for
-- any of this, and a newer one without it only says nobody has been given
-- anything.
--
-- Two ways to have everything a supporter has, beside the ways to pay:
--
--   'grant'    given by hand, from Settings ("People with full access") or with
--              the one statement below. One row of 027's
--              trackerapp_supporter_entitlements per account: external_id is
--              the DID again, and tier is 'admin' (may change the list too) or
--              'member'. Written only by trackerapp_set_access.
--   'anisota'  an active paid membership of Anisota, the sibling app, whose
--              server keeps public.membership_tiers in this same Supabase
--              project from Stripe's webhooks. Nothing is copied: the view
--              trackerapp_anisota_members reads that table as it stands, so a
--              membership counts here the moment it does there and stops with
--              it. In a project without that table the view is there and empty.
--
-- THE FIRST ADMIN is made by hand, in the SQL editor:
--
--   SELECT trackerapp.trackerapp_set_access('did:plc:…', 'admin');
--
-- ANISOTA: a later migration of its own that drops public.membership_tiers, or
-- changes the type of user_did, tier, stripe_subscription_id, event_created or
-- updated_at, is refused while the view stands on it. Drop
-- trackerapp.trackerapp_supporters and trackerapp.trackerapp_anisota_members
-- first, and run this file again after.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. One more provider ────────────────────────────────────────────────────
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  DROP CONSTRAINT IF EXISTS trackerapp_supporter_entitlements_provider_check;
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  ADD CONSTRAINT trackerapp_supporter_entitlements_provider_check
  CHECK (provider IN ('stripe', 'apple', 'patreon', 'grant', 'invites')); -- 'invites' is 041's, named here so that running this again over its rows isn't refused
-- A row typed by hand names an account by its DID, and one of the two roles.
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  DROP CONSTRAINT IF EXISTS trackerapp_supporter_entitlements_grant_check;
ALTER TABLE trackerapp.trackerapp_supporter_entitlements
  ADD CONSTRAINT trackerapp_supporter_entitlements_grant_check
  CHECK (provider <> 'grant' OR (external_id ~ '^did:[a-z0-9]+:.' AND tier IS NOT NULL AND tier IN ('admin', 'member')));

-- ── 2. Anisota's members (PRIVATE) ──────────────────────────────────────────
-- did         the account
-- tier        as Anisota has it; the four that count are its server's
--             MEMBER_TIERS (anisota-cocoon, lib/membership.js), its team among
--             them. Any other reads as not a member, as it does there.
-- active      a member now. A payment Stripe is still retrying keeps the tier
--             there, and so the access here.
-- changed_at  when it last changed: Stripe's event, or the last write
-- Someone who isn't a member now is listed only when they once paid: theirs is
-- support that ended, which the free limits wait 30 days from (D-43).
DO $$
BEGIN
  IF to_regclass('public.membership_tiers') IS NOT NULL THEN
    EXECUTE $view$
      CREATE OR REPLACE VIEW trackerapp.trackerapp_anisota_members AS
      SELECT
        m.user_did AS did,
        m.tier AS tier,
        m.tier IN ('cocoon', 'moth', 'lepidopterist', 'team') AS active,
        COALESCE(to_timestamp(m.event_created), m.updated_at) AS changed_at
      FROM public.membership_tiers m
      WHERE m.tier IN ('cocoon', 'moth', 'lepidopterist', 'team') OR m.stripe_subscription_id IS NOT NULL
    $view$;
  ELSE
    EXECUTE $view$
      CREATE OR REPLACE VIEW trackerapp.trackerapp_anisota_members AS
      SELECT NULL::TEXT AS did, NULL::TEXT AS tier, FALSE AS active, NULL::TIMESTAMPTZ AS changed_at
      WHERE FALSE
    $view$;
  END IF;
END $$;
-- Not security_invoker: it reads Anisota's table as its owner. Who is a member
-- of another app is for the server alone.
REVOKE ALL ON trackerapp.trackerapp_anisota_members FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_anisota_members TO service_role;

-- ── 3. The public badge, with both in it ────────────────────────────────────
-- 027's view: whoever pays, by 027's rule, and now whoever has full access
-- without paying. Of those, only the accounts that are here (the rule of 032's
-- trackerapp_accounts_here, both records of it public): this view is open to
-- anyone, and it must not become a list of Anisota's members, nor say that
-- someone was given something they never came for. An account whose data was
-- deleted is no longer here, so it leaves with it. Still two columns, and
-- nothing that says which way.
CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS
SELECT
  s.did,
  'active'::text AS status
FROM (
  SELECT e.did
  FROM trackerapp.trackerapp_supporter_entitlements e
  WHERE e.did IS NOT NULL AND e.provider <> 'grant'
  GROUP BY e.did
  HAVING bool_or(
    e.counts AND (
      (e.state = 'active' AND (e.expires_at IS NULL OR e.expires_at + INTERVAL '1 day' > NOW()))
      OR (e.state = 'grace' AND COALESCE(e.grace_expires_at, e.expires_at + INTERVAL '1 day') > NOW())
    )
  )
  UNION
  SELECT f.did
  FROM (
    SELECT g.did FROM trackerapp.trackerapp_supporter_entitlements g
     WHERE g.provider = 'grant' AND g.state = 'active' AND g.did IS NOT NULL
    UNION ALL
    SELECT a.did FROM trackerapp.trackerapp_anisota_members a WHERE a.active
  ) f
  WHERE EXISTS (SELECT 1 FROM trackerapp.trackerapp_graph_settings h WHERE h.did = f.did)
     OR EXISTS (SELECT 1 FROM trackerapp.trackerapp_tracker_records t WHERE t.did = f.did)
) s;
REVOKE ALL ON trackerapp.trackerapp_supporters FROM anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_supporters TO anon, authenticated;

-- ── 4. Giving and taking away ───────────────────────────────────────────────
-- p_role 'admin' or 'member' gives it, or changes which; NULL takes it away
-- (support that ended: 30 days' grace, then the free limits). p_by is the admin
-- asking, from their session; NULL is someone at the SQL editor. Answers 'ok',
-- 'not_admin' (p_by isn't one), or 'last_admin': the list always keeps somebody
-- who can change it, so nobody is locked out of it from the app. One at a time,
-- so two admins can't take each other off at once.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_set_access(p_did TEXT, p_role TEXT DEFAULT NULL, p_by TEXT DEFAULT NULL)
RETURNS TEXT
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF p_did IS NULL OR p_did !~ '^did:[a-z0-9]+:[A-Za-z0-9._:%-]+$' THEN
    RAISE EXCEPTION 'not a DID: %', COALESCE(p_did, 'NULL') USING ERRCODE = '22023';
  END IF;
  IF p_role IS NOT NULL AND p_role NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'not a role: % (admin, member, or NULL to take it away)', p_role USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtext('trackerapp_set_access'));

  IF p_by IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM trackerapp.trackerapp_supporter_entitlements e
     WHERE e.provider = 'grant' AND e.did = p_by AND e.state = 'active' AND e.tier = 'admin'
  ) THEN
    RETURN 'not_admin';
  END IF;
  IF p_role IS DISTINCT FROM 'admin' AND EXISTS (
    SELECT 1 FROM trackerapp.trackerapp_supporter_entitlements e
     WHERE e.provider = 'grant' AND e.did = p_did AND e.state = 'active' AND e.tier = 'admin'
  ) AND NOT EXISTS (
    SELECT 1 FROM trackerapp.trackerapp_supporter_entitlements e
     WHERE e.provider = 'grant' AND e.did <> p_did AND e.state = 'active' AND e.tier = 'admin'
  ) THEN
    RETURN 'last_admin';
  END IF;

  IF p_role IS NULL THEN
    UPDATE trackerapp.trackerapp_supporter_entitlements
       SET state = 'revoked', signed_at = NOW(), updated_at = NOW()
     WHERE provider = 'grant' AND external_id = p_did AND state = 'active';
  ELSE
    INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e (provider, external_id, did, state, tier, signed_at)
    VALUES ('grant', p_did, p_did, 'active', p_role, NOW())
    ON CONFLICT (provider, external_id) DO UPDATE SET
      did = EXCLUDED.did, state = 'active', tier = EXCLUDED.tier, signed_at = NOW(), updated_at = NOW()
    WHERE e.state <> 'active' OR e.tier IS DISTINCT FROM EXCLUDED.tier OR e.did IS NULL;
  END IF;
  RETURN 'ok';
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_set_access(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_set_access(TEXT, TEXT, TEXT) TO service_role;

-- ── 5. Delete account takes it too ──────────────────────────────────────────
-- 028's function, the same but for one DELETE: what was given goes whole,
-- before trackerapp_forget_private looks at what may still bill them (it
-- isn't that, and it leaves nothing to cancel). Here and not in that function,
-- which later migrations make again. An Anisota membership is Anisota's.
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
  -- Full access they were given (section 4).
  DELETE FROM trackerapp.trackerapp_supporter_entitlements
   WHERE provider = 'grant' AND (did = p_did OR external_id = p_did);
  v_support := trackerapp.trackerapp_forget_private(p_did);
  DELETE FROM trackerapp.trackerapp_away_accounts WHERE did = p_did;

  RETURN jsonb_build_object('board', v_index->'board', 'rows', v_index->'rows', 'support', v_support);
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_delete_account(TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
