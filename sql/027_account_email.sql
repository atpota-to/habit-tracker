-- ============================================================================
-- 027_account_email.sql — The signing-in account's email address (trackerapp)
--
-- Every sign-in now asks for `account:email` (read only; backend/lib/scopes.js).
-- When the account's server grants it, the OAuth callback reads the address
-- and whether it's confirmed from com.atproto.server.getSession and keeps it
-- here (backend/lib/account-email.js), one row per account, replaced at each
-- sign-in and removed when the account no longer has an address.
--
-- Two opt-in choices live beside it (Settings → Email, POST /account/email):
-- the newsletter and email notifications. Both start OFF and change only on
-- the person's own choice; the `_at` columns record when each was last set,
-- as a record of consent. A new address at sign-in keeps the choices.
--
-- PRIVATE, like 021, 024 and 025: written and read ONLY by the backend with the
-- service-role key. RLS is on with NO permissive policy, and privileges are
-- REVOKEd from anon and authenticated, so PostgREST never serves a row to a
-- client.
--
-- Without this migration the backend still works: sign-in succeeds and the
-- address simply isn't kept.
--
-- Idempotent: safe to re-run.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_account_emails (
  did              TEXT PRIMARY KEY,
  email            TEXT NOT NULL,
  email_confirmed  BOOLEAN NOT NULL DEFAULT FALSE,   -- as the account's server reports it
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  news_opt_in      BOOLEAN NOT NULL DEFAULT FALSE,   -- the newsletter
  news_opt_in_at   TIMESTAMPTZ,                      -- when it was last turned on or off
  notify_opt_in    BOOLEAN NOT NULL DEFAULT FALSE,   -- email notifications
  notify_opt_in_at TIMESTAMPTZ,
  CONSTRAINT trackerapp_account_emails_email_shape
    CHECK (char_length(email) <= 320 AND position('@' IN email) > 1)
);

ALTER TABLE trackerapp.trackerapp_account_emails ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_account_emails FROM anon, authenticated;
