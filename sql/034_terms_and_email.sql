-- ============================================================================
-- 034_terms_and_email.sql: accepting the terms, and the account's email address
-- (trackerapp schema)
-- docs/design/decisions.md D-39 and D-40, docs/EMAIL.md,
-- docs/design/account-deletion.md §3.2. Run after 032. Idempotent: safe to run
-- again. After any re-run of 028, run 031 again, then 032, then this one: it
-- makes 031's trackerapp_forget_private and 032's trackerapp_account_dids
-- again, each with these two tables in it.
--
--   trackerapp_terms_acceptances: one row the first time an account accepts a
--   version of the terms and the privacy policy (the app's TERMS_VERSION), with
--   the date the pages carried. The first acceptance of a version stands:
--   accepting it again changes nothing, since the terms count 30 days from it.
--
--   trackerapp_account_emails: one row per account: the email address its host
--   gave at sign-in (the `account:email` permission), whether the host has
--   confirmed it, and whether the person chose product email (`news`). A row
--   may hold the choice alone, from someone whose address hasn't been read yet.
--   `withheld` is for someone who asked us not to keep their address: set it
--   TRUE by hand (the Supabase dashboard) and the address is cleared and never
--   kept again, whatever a later sign-in reads (the trigger in section 2).
--
-- PRIVATE, like 021's reports and 024's push tables: written and read only by
-- the backend with the service-role key. RLS on with NO permissive policy, and
-- privileges REVOKEd from anon and authenticated. An email address is never in
-- a record, a view the app can read, or the index.
--
-- Both go when the account's data is deleted (section 4).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. Who accepted which version, and when (PRIVATE) ───────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_terms_acceptances (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,                       -- from the session, never from the request
  version      INTEGER NOT NULL CHECK (version > 0), -- src/constants/legal.js#TERMS_VERSION
  policy_date  TEXT NOT NULL,                       -- the pages' date as printed: 'December 31, 2026'
  client       TEXT NOT NULL DEFAULT 'web',         -- 'web' | 'ios'
  accepted_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (did, version)
);

ALTER TABLE trackerapp.trackerapp_terms_acceptances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_terms_acceptances FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_terms_acceptances TO service_role;

-- ── 2. The account's email address, and the choice about product email ──────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_account_emails (
  did         TEXT PRIMARY KEY,                     -- from the session, never from the request
  email       TEXT,                                 -- as the host gave it; NULL until it has
  confirmed   BOOLEAN,                              -- the host's emailConfirmed; NULL when it didn't say
  read_at     TIMESTAMPTZ,                          -- when the host last gave the address
  news        BOOLEAN NOT NULL DEFAULT FALSE,       -- chose tips and news; notices need no choice
  news_at     TIMESTAMPTZ,                          -- when that choice was last made
  withheld    BOOLEAN NOT NULL DEFAULT FALSE,       -- asked us not to keep it: set by hand, never by the app
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE trackerapp.trackerapp_account_emails ADD COLUMN IF NOT EXISTS withheld BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE trackerapp.trackerapp_account_emails ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_account_emails FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_account_emails TO service_role;

-- A withheld row never holds an address. The backend's upsert names the
-- address and not `withheld`, so on a row already there NEW.withheld is the
-- row's own, and the address the sign-in read is dropped here.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_account_email_withheld()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NEW.withheld THEN
    NEW.email := NULL;
    NEW.confirmed := NULL;
    NEW.read_at := NULL;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_account_email_withheld() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trackerapp_account_email_withheld ON trackerapp.trackerapp_account_emails;
CREATE TRIGGER trackerapp_account_email_withheld
  BEFORE INSERT OR UPDATE ON trackerapp.trackerapp_account_emails
  FOR EACH ROW EXECUTE FUNCTION trackerapp.trackerapp_account_email_withheld();

-- ── 3. Every account we hold something of (PRIVATE) ─────────────────────────
-- 032's view with two lines more: an address is kept after the sessions that
-- brought it have run out, so the account must still be found when its host
-- says it is gone.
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
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_emails;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 4. What only the server holds of an account, but for its sign-in ────────
-- 031's function with two deletes more: the address, and that they accepted.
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

  -- Their sessions as groups, and everyone's as this account when it is one;
  -- and that their host tells us of what a group leaves in their inbox.
  DELETE FROM trackerapp.trackerapp_oauth_sessions
   WHERE starts_with(sub, 'group:' || p_did || '::')
      OR (starts_with(sub, 'group:') AND right(sub, length(p_did) + 2) = '::' || p_did);
  DELETE FROM trackerapp.trackerapp_space_notify WHERE did = p_did;

  -- Their email address and the choice about it, and that they accepted the
  -- terms. One who signs in again is asked again, and their host gives the
  -- address again.
  DELETE FROM trackerapp.trackerapp_account_emails WHERE did = p_did;
  DELETE FROM trackerapp.trackerapp_terms_acceptances WHERE did = p_did;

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
