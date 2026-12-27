-- ============================================================================
-- 029_group_notify.sql: Group invites by web push (trackerapp schema)
--
-- docs/GROUPS.md "Notifications". A group invites someone by writing an
-- org.atgrp.invite into their inbox space (at:space/<them>/org.atgrp.inbox/self).
-- The group's host tells the person's PDS, and the PDS tells every app
-- registered for that space (com.atproto.space.notifySpaceUpdate). The backend
-- registers for a person's inbox when they sign in (authorizeSpaceSync with
-- `notify`: this deployment's BASE_URL and a token), and turns an update into a
-- push to the browsers that have one (024's subscriptions).
--
--   trackerapp_space_notify: one row per (account, space) registration: the
--   opaque token the PDS sends back with every update, so an update finds its
--   account and nobody without the token can trigger a push.
--
-- PRIVATE, like 021's reports and 024's push tables: written and read only by
-- the backend with the service-role key. RLS on with NO permissive policy, and
-- privileges REVOKEd from anon and authenticated.
--
-- Rows go away when the space is deleted (the PDS says so), and on sign-out
-- (the backend deletes every row of the DID). A deleted account's go with
-- 031's trackerapp_forget_private: run 031 after this one.
--
-- Idempotent: safe to re-run. Needs only the trackerapp schema; the push
-- itself needs 024 too.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_space_notify (
  id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did             TEXT NOT NULL,                -- the account the space belongs to (from the session)
  space           TEXT NOT NULL,                -- the space URI: at:space/<did>/org.atgrp.inbox/self
  token           TEXT NOT NULL UNIQUE,         -- the registration's secret (32 random bytes, base64url)
  registered_at   TIMESTAMPTZ,                  -- the last authorizeSpaceSync that registered it
  last_update_at  TIMESTAMPTZ,                  -- the last notifySpaceUpdate it answered
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (did, space)
);

ALTER TABLE trackerapp.trackerapp_space_notify ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_space_notify FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_space_notify TO service_role;
