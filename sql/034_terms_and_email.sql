-- ============================================================================
-- 034_terms_and_email.sql: accepting the terms, and an address someone asked
-- us not to keep (trackerapp schema)
-- docs/design/decisions.md D-40 and D-41, docs/EMAIL.md,
-- docs/design/account-deletion.md §3.2. Run after 027_account_email,
-- 028_email_sending and 032. Idempotent: safe to run again. After any re-run
-- of 028_account_deletion, run 031 again, then 032, then this one: it makes
-- 031's trackerapp_forget_private and 032's trackerapp_account_dids again,
-- each with both tables below in it.
--
--   trackerapp_terms_acceptances: one row the first time an account accepts a
--   version of the terms and the privacy policy (the app's TERMS_VERSION), with
--   the date the pages carried. The first acceptance of a version stands:
--   accepting it again changes nothing, since the terms count 30 days from it.
--
--   trackerapp_account_emails (made by 027_account_email, the digest's mark
--   added by 028_email_sending): one column more, `withheld`, for someone who
--   asked us not to keep their address. Set it TRUE by hand (the Supabase
--   dashboard): the address is cleared, both email choices go off, and the
--   row stays as the mark, so no later sign-in keeps the address again (the
--   trigger in section 2). Only such a row may be without an address.
--
-- PRIVATE, like 021's reports and 024's push tables: written and read only by
-- the backend with the service-role key. RLS on with NO permissive policy, and
-- privileges REVOKEd from anon and authenticated. An email address is never in
-- a record, a view the app can read, or the index.
--
-- Both tables go when the account's data is deleted (section 4).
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

-- ── 2. An address someone asked us not to keep ──────────────────────────────
ALTER TABLE trackerapp.trackerapp_account_emails
  ADD COLUMN IF NOT EXISTS withheld BOOLEAN NOT NULL DEFAULT FALSE;  -- set by hand, never by the app
ALTER TABLE trackerapp.trackerapp_account_emails ALTER COLUMN email DROP NOT NULL;
ALTER TABLE trackerapp.trackerapp_account_emails
  DROP CONSTRAINT IF EXISTS trackerapp_account_emails_address_or_withheld;
ALTER TABLE trackerapp.trackerapp_account_emails
  ADD CONSTRAINT trackerapp_account_emails_address_or_withheld CHECK (withheld OR email IS NOT NULL);

-- Still private, as 027 left it; said again so a re-run never loosens it.
ALTER TABLE trackerapp.trackerapp_account_emails ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_account_emails FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_account_emails TO service_role;

-- A withheld row never holds an address or a yes to email. The backend's
-- upsert names the address and not `withheld`, so on a row already there
-- NEW.withheld is the row's own, and the address the sign-in read is dropped
-- here; the same for a choice turned on from Settings or an old link.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_account_email_withheld()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NEW.withheld THEN
    NEW.email := NULL;
    NEW.email_confirmed := FALSE;
    NEW.news_opt_in := FALSE;
    NEW.notify_opt_in := FALSE;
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
-- 032's view with the two tables above in it: an address and an acceptance
-- are kept after the sessions that brought them have run out, so the account
-- must still be found when its host says it is gone. (032 in the repository
-- names the email table too; the copy applied before it did does not.)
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
-- 031's function with both tables in it: the address, and that they
-- accepted. (031 in the repository deletes the address too; the copy applied
-- before it did does not.)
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

  -- Their email address and email choices (the `withheld` mark with them),
  -- and that they accepted the terms. One who signs in again is asked again,
  -- and their host gives the address again.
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
