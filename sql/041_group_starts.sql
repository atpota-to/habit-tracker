-- ============================================================================
-- 041_group_starts.sql: who may start a group on our own group host, and how
-- many (trackerapp schema)
-- docs/design/decisions.md D-73, docs/GROUPS.md "Who may start a group",
-- docs/design/account-deletion.md §3.2. Run after 040. Idempotent: safe to
-- run again. Apply it BEFORE the backend that asks it is
-- deployed: without it that backend can't tell who may start a group, and so
-- starts none. It needs no change to the consumer, and nothing that runs now
-- reads what it makes.
--
-- The rule (backend/lib/group-room.js, which has the numbers): a group once
-- someone has logged on 7 different days, or up to 5, at once, for whoever
-- supports the app. This file is what the rule is worked out from:
--
--   trackerapp_entry_records.first_seen_at   when our index first heard of a
--       log. A record's own dates are whatever its writer says (createdAt, and
--       the day it is for), so a year of them can be written in a minute, and
--       indexed_at moves each time a record is edited or indexed again. This is
--       set by the database as the row is made and by nothing after it: the
--       consumer's upsert doesn't name it (jetstream-consumer/src/db.js).
--   trackerapp_group_starts                  which groups an account started on
--       our host, so they can be counted. Whether each is still there is asked
--       of the host when it matters, and a row whose group is gone is deleted
--       then.
--   trackerapp_group_room(did)               the two of them and whether a
--       moderator stopped the account (038), in one answer.
--
-- PRIVATE, like 021's reports: the list and the function are the backend's
-- alone (service-role key). first_seen_at is in the public index like the rest
-- of its row: it says no more than indexed_at did.
--
-- It makes 040's trackerapp_account_dids and trackerapp_forget_private again,
-- each with the list below in it: after any re-run of 028, 031, 032, 034, 038
-- or 040, run this again.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. When the index first heard of a log ──────────────────────────────────
-- The rows here already get the last time they were indexed, the earliest still
-- known. The default is set after, so that it stamps only what comes from now.
ALTER TABLE trackerapp.trackerapp_entry_records
  ADD COLUMN IF NOT EXISTS first_seen_at TIMESTAMPTZ;
UPDATE trackerapp.trackerapp_entry_records
   SET first_seen_at = indexed_at WHERE first_seen_at IS NULL;
ALTER TABLE trackerapp.trackerapp_entry_records
  ALTER COLUMN first_seen_at SET DEFAULT NOW();

-- ── 2. Which groups someone started on our host (PRIVATE) ───────────────────
-- A group is in it once, under whoever started it or moved it here. Who runs it
-- now is the group's own to say.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_group_starts (
  group_did  TEXT PRIMARY KEY,
  did        TEXT NOT NULL,                       -- as the group host verified it, never from a request's body alone
  started_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_group_starts_did
  ON trackerapp.trackerapp_group_starts(did);

ALTER TABLE trackerapp.trackerapp_group_starts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_group_starts FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_group_starts TO service_role;

-- ── 3. What the rule is worked out from, for one account ────────────────────
-- `days`: on how many different days (UTC) a log of theirs first reached us.
-- What a connection brought in as history isn't one, and neither is anything in
-- a private space, which the index never hears of.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_group_room(p_did TEXT)
RETURNS JSONB
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'days', (
      SELECT count(DISTINCT (e.first_seen_at AT TIME ZONE 'UTC')::DATE)
        FROM trackerapp.trackerapp_entry_records e
       WHERE e.did = p_did AND e.backfill IS NOT TRUE
    ),
    'groups', (
      SELECT COALESCE(jsonb_agg(g.group_did ORDER BY g.started_at), '[]'::JSONB)
        FROM trackerapp.trackerapp_group_starts g
       WHERE g.did = p_did
    ),
    'stopped', EXISTS (
      SELECT 1 FROM trackerapp.trackerapp_moderation_actions a
       WHERE a.subject_did = p_did AND a.action = 'stop' AND a.lifted_at IS NULL
    )
  );
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_group_room(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_group_room(TEXT) TO service_role;

-- ── 4. Every account anything here is about ─────────────────────────────────
-- 040's view with the list above in it.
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
  UNION ALL SELECT did FROM trackerapp.trackerapp_group_starts;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 5. What only the server holds of an account, but for its sign-in ────────
-- 040's function with the list above in it.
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
