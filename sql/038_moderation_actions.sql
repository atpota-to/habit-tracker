-- ============================================================================
-- 038_moderation_actions.sql: what a moderator hid, who is kept off feeds and
-- who isn't shown at all (trackerapp schema, and trackerapp_private)
-- docs/design/decisions.md D-66, docs/MODERATION.md §4,
-- docs/design/account-deletion.md §3.2. Run after 036, and before or after
-- 037 (neither touches what the other makes). Idempotent: safe to run again. Deploy the backend and the web app that know this file FIRST, then
-- apply it: until it is in they read what they read before, and once it is in
-- a build from before it can no longer read a challenge's board (section 5).
--
-- Three things a moderator can do, each lifted again the same way:
--
--   hide   one record (a check-in, a reply or a note, a tracker, a challenge)
--          isn't shown to anyone else on Ethogram, and nor is what points at
--          it: a hidden tracker takes its check-ins with it, a hidden
--          check-in its replies and likes, a hidden challenge its board.
--   limit  an account is kept off the feeds: All, Following, Discover,
--          Starting soon and the leaderboard. Its profile, its trackers and a
--          link to any of them still open, and its likes and replies show.
--   stop   nothing of an account is shown to anyone else, nor what points at
--          a record of theirs (a reply under their check-in, a place on
--          their challenge's board), and its pages say they aren't available.
--
-- Where it is enforced: in the index's own read rules (section 4), so every
-- client that reads the index honours it with no change: the web app, the iOS
-- app, link previews, a build from before this file. "limit" can't be a read
-- rule (the rows must still open by link), so it is in the views the feeds
-- read (section 5). A page read straight from an account's host asks section
-- 6's function first.
--
-- The list is PRIVATE. trackerapp_moderation_actions is written and read only
-- by the backend with the service-role key (RLS on, no policy, privileges
-- revoked), as 021's reports are. The read rules see it through three
-- functions in trackerapp_private, a schema the API does not expose, so nobody
-- can ask for the whole list: only whether the subjects they name are on it.
-- Do NOT add trackerapp_private to the project's "Exposed schemas".
--
-- The person isn't told (D-66): nothing here writes a notification, and their
-- own app reads their own records from their own host, so it looks the same
-- to them.
--
-- Re-running an older file undoes part of this. After any re-run of 010, 011,
-- 013, 014, 017, 018, 021, 030 or 032 (each makes a "Public read access"
-- policy again, open; 018 its referrals view too), or of 014_tracker_discovery
-- or 033 (each makes a feed view again, without "limit"), run this again.
-- 020, 022, 025 and 036 drop the challenge leaderboard, which section 5's
-- trackerapp_challenge_standings reads, and make it again readable by
-- everyone: once this file is in, their DROP is refused while that view
-- stands, so drop the view first (DROP VIEW
-- trackerapp.trackerapp_challenge_standings), run the older file, then run
-- this again. The view shows the leaderboard's columns as they were when it
-- was made (036's `measure` among them), so a file that adds one needs this
-- run again too. 039 makes the leaderboard again as well, with the same
-- columns, and puts that view back itself: nothing to do after it. After any re-run of 028, 031, 032 or 034, run this again:
-- it makes trackerapp_forget_private and trackerapp_account_dids again, each
-- with the table below in it. 037 touches neither, and nothing here touches
-- what 037 makes.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. What moderators did, and what stands (PRIVATE) ───────────────────────
-- One row per action. What stands now is a hide, limit or stop whose
-- lifted_at is NULL; everything else is the log. A dismiss closes reports and
-- hides nothing.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_moderation_actions (
  id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  action             TEXT NOT NULL CHECK (action IN ('hide', 'limit', 'stop', 'dismiss')),
  subject_type       TEXT NOT NULL,                      -- account | tracker | entry | comment | challenge
  subject_did        TEXT NOT NULL,                      -- the account, or the owner of the record
  subject_uri        TEXT,                               -- the record; NULL for an account
  subject_collection TEXT,                               -- NSID of the record
  actor_did          TEXT NOT NULL,                      -- the moderator, from the session; 'deleted' once they delete their data
  note               TEXT,                               -- the moderator's own note (<= 500 chars)
  reports            JSONB,                              -- how many open reports it answered, by reason: no reporter, none of their words
  created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  lifted_at          TIMESTAMPTZ,                        -- when it was undone
  lifted_by          TEXT,                               -- who undid it; 'deleted' as above
  CHECK (action <> 'hide' OR subject_uri IS NOT NULL)
);
-- One standing hide per record, one standing level per account.
CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_moderation_hidden
  ON trackerapp.trackerapp_moderation_actions(subject_uri)
  WHERE action = 'hide' AND lifted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_moderation_account
  ON trackerapp.trackerapp_moderation_actions(subject_did)
  WHERE action IN ('limit', 'stop') AND lifted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_trackerapp_moderation_created
  ON trackerapp.trackerapp_moderation_actions(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_trackerapp_moderation_subject
  ON trackerapp.trackerapp_moderation_actions(subject_did);

ALTER TABLE trackerapp.trackerapp_moderation_actions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_moderation_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_moderation_actions TO service_role;

-- ── 2. Which action answered a report ───────────────────────────────────────
-- So undoing an action at once (the toast's Undo) opens its reports again.
ALTER TABLE trackerapp.trackerapp_reports
  ADD COLUMN IF NOT EXISTS action_id BIGINT;
CREATE INDEX IF NOT EXISTS idx_trackerapp_reports_action
  ON trackerapp.trackerapp_reports(action_id) WHERE action_id IS NOT NULL;

-- ── 3. What the read rules ask (trackerapp_private: not exposed) ────────────
-- Each answers a whole list, which is why they live where the API can't call
-- them. SECURITY DEFINER: they read the private table for a caller who can't.
-- Used as `(SELECT f())`, so a query works each out once, not once a row.
CREATE SCHEMA IF NOT EXISTS trackerapp_private;
REVOKE ALL ON SCHEMA trackerapp_private FROM PUBLIC;
GRANT USAGE ON SCHEMA trackerapp_private TO anon, authenticated, service_role;

-- Accounts nobody else is shown.
CREATE OR REPLACE FUNCTION trackerapp_private.moderation_stopped()
RETURNS TEXT[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(array_agg(a.subject_did), '{}'::TEXT[])
    FROM trackerapp.trackerapp_moderation_actions a
   WHERE a.action = 'stop' AND a.lifted_at IS NULL;
$$;

-- Accounts kept off the feeds: the limited ones, and the stopped ones too.
CREATE OR REPLACE FUNCTION trackerapp_private.moderation_limited()
RETURNS TEXT[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(array_agg(a.subject_did), '{}'::TEXT[])
    FROM trackerapp.trackerapp_moderation_actions a
   WHERE a.action IN ('limit', 'stop') AND a.lifted_at IS NULL;
$$;

-- Records nobody else is shown: the hidden ones, and the check-ins of a
-- hidden tracker, so that a reply or a like under one of those goes with it.
-- The second half starts from the few hidden trackers and reads their
-- check-ins by tracker (010's index), so it costs nothing while none is hidden.
CREATE OR REPLACE FUNCTION trackerapp_private.moderation_hidden()
RETURNS TEXT[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(array_agg(u.uri), '{}'::TEXT[])
    FROM (
      SELECT a.subject_uri AS uri
        FROM trackerapp.trackerapp_moderation_actions a
       WHERE a.action = 'hide' AND a.lifted_at IS NULL AND a.subject_uri IS NOT NULL
      UNION
      SELECT e.uri
        FROM trackerapp.trackerapp_moderation_actions a
        JOIN trackerapp.trackerapp_entry_records e ON e.tracker_uri = a.subject_uri
       WHERE a.action = 'hide' AND a.lifted_at IS NULL AND a.subject_type = 'tracker'
    ) u;
$$;

REVOKE ALL ON FUNCTION trackerapp_private.moderation_stopped() FROM PUBLIC;
REVOKE ALL ON FUNCTION trackerapp_private.moderation_limited() FROM PUBLIC;
REVOKE ALL ON FUNCTION trackerapp_private.moderation_hidden() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION trackerapp_private.moderation_stopped() TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION trackerapp_private.moderation_limited() TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION trackerapp_private.moderation_hidden() TO anon, authenticated, service_role;

-- ── 4. The index's read rules: hidden records and stopped accounts ──────────
-- Each table's "Public read access" policy, which read USING (true), now
-- leaves out three kinds of row: a stopped account's, a hidden record, and
-- one that points at a hidden record or at any record of a stopped account
-- (a reply under their check-in, a like on it, a place in their challenge).
-- The policy is altered in place, so there is no moment with none. The
-- service role (the backend, the consumer) passes row security and still
-- reads everything, and so does the leaderboard's refresh.
--
--   table                          an account in        a record in
--   tracker_records                did                  uri
--   entry_records                  did                  uri, tracker_uri
--   challenge_records              did                  uri
--   challenge_participant_records  did                  challenge_uri, tracker_uri
--   folder_records                 did
--   comment_records                did                  uri, subject
--   like_records                   did                  subject
--   follow_records                 did, subject_did
--   bsky_follow_records            did, subject_did
--   block_records                  did
--   bsky_block_records             did
--   graph_settings                 did
--   referral_records               did, referrer_did
--   progress_records               did
--   group_declarations             did
--   notifications                  actor_did            subject_uri, reason_uri
--
-- "A record in" is read two ways: the address is on the hidden list, or the
-- account in it (at://<did>/…, its third part) is stopped. A row's own `uri`
-- needs only the first: its account is its `did`.
--
-- A block OF a stopped account is someone else's record and stays. Who
-- supports the app (trackerapp_supporters: an account's ID and no more) is
-- not a read of anyone's records and is left as it was.
--
-- What this costs other people, knowingly: the levels view counts what its
-- caller may read, so someone who follows a stopped account, joined its
-- challenge or liked a hidden check-in reads to others as a few XP lower
-- while it stands. Their own app counts their own records and doesn't change.
DO $$
DECLARE
  v_stopped CONSTANT TEXT := '(SELECT trackerapp_private.moderation_stopped())::TEXT[]';
  v_hidden  CONSTANT TEXT := '(SELECT trackerapp_private.moderation_hidden())::TEXT[]';
  v_rule    RECORD;
  v_using   TEXT;
BEGIN
  FOR v_rule IN
    SELECT * FROM (VALUES
      ('trackerapp_tracker_records',               ARRAY['did'],                 ARRAY['uri']),
      ('trackerapp_entry_records',                 ARRAY['did'],                 ARRAY['uri', 'tracker_uri']),
      ('trackerapp_challenge_records',             ARRAY['did'],                 ARRAY['uri']),
      ('trackerapp_challenge_participant_records', ARRAY['did'],                 ARRAY['challenge_uri', 'tracker_uri']),
      ('trackerapp_folder_records',                ARRAY['did'],                 ARRAY[]::TEXT[]),
      ('trackerapp_comment_records',               ARRAY['did'],                 ARRAY['uri', 'subject']),
      ('trackerapp_like_records',                  ARRAY['did'],                 ARRAY['subject']),
      ('trackerapp_follow_records',                ARRAY['did', 'subject_did'],  ARRAY[]::TEXT[]),
      ('trackerapp_bsky_follow_records',           ARRAY['did', 'subject_did'],  ARRAY[]::TEXT[]),
      ('trackerapp_block_records',                 ARRAY['did'],                 ARRAY[]::TEXT[]),
      ('trackerapp_bsky_block_records',            ARRAY['did'],                 ARRAY[]::TEXT[]),
      ('trackerapp_graph_settings',                ARRAY['did'],                 ARRAY[]::TEXT[]),
      ('trackerapp_referral_records',              ARRAY['did', 'referrer_did'], ARRAY[]::TEXT[]),
      ('trackerapp_progress_records',              ARRAY['did'],                 ARRAY[]::TEXT[]),
      ('trackerapp_group_declarations',            ARRAY['did'],                 ARRAY[]::TEXT[]),
      ('trackerapp_notifications',                 ARRAY['actor_did'],           ARRAY['subject_uri', 'reason_uri'])
    ) AS r(tbl, accounts, records)
  LOOP
    IF to_regclass('trackerapp.' || v_rule.tbl) IS NULL THEN
      CONTINUE;
    END IF;
    -- NOT COALESCE(x = ANY (list), FALSE): a NULL column is never on a list.
    SELECT string_agg(p.part, ' AND ' ORDER BY p.n) INTO v_using
      FROM (
        SELECT 1 AS n, format('NOT COALESCE(%I = ANY (%s), FALSE)', c, v_stopped) AS part FROM unnest(v_rule.accounts) AS c
        UNION ALL
        SELECT 2, format('NOT COALESCE(%I = ANY (%s), FALSE)', c, v_hidden) FROM unnest(v_rule.records) AS c
        UNION ALL
        SELECT 3, format('NOT COALESCE(split_part(%I, ''/'', 3) = ANY (%s), FALSE)', c, v_stopped)
          FROM unnest(v_rule.records) AS c WHERE c <> 'uri'
      ) p;
    IF EXISTS (
      SELECT 1 FROM pg_catalog.pg_policies
       WHERE schemaname = 'trackerapp' AND tablename = v_rule.tbl AND policyname = 'Public read access'
    ) THEN
      EXECUTE format('ALTER POLICY "Public read access" ON trackerapp.%I USING (%s)', v_rule.tbl, v_using);
    ELSE
      EXECUTE format('ALTER TABLE trackerapp.%I ENABLE ROW LEVEL SECURITY', v_rule.tbl);
      EXECUTE format('CREATE POLICY "Public read access" ON trackerapp.%I FOR SELECT TO anon, authenticated USING (%s)', v_rule.tbl, v_using);
    END IF;
  END LOOP;
END;
$$;

-- 018's count of who invited how many read its table as its owner, past the
-- rule above. It reads as its caller now, as every other view here does.
DO $$
BEGIN
  IF to_regclass('trackerapp.trackerapp_referrals') IS NOT NULL THEN
    ALTER VIEW trackerapp.trackerapp_referrals SET (security_invoker = true);
  END IF;
END;
$$;

-- ── 5. The feeds: accounts kept off them ────────────────────────────────────
-- The two views the feeds and Discover already read are made again, strict:
-- without the accounts kept off feeds. A build from before this file reads
-- them too, so it hides more than it should on such an account's own profile,
-- never less in a feed. A profile's own tabs and a link's preview read the
-- two beside them, which leave those accounts in. All run as their caller, so
-- section 4 applies under each.

-- All, Following: 033's view, less the accounts kept off feeds.
CREATE OR REPLACE VIEW trackerapp.trackerapp_feed_entries
WITH (security_invoker = true) AS
SELECT e.*
  FROM trackerapp.trackerapp_entry_records e
  LEFT JOIN trackerapp.trackerapp_tracker_records t ON t.uri = e.tracker_uri
 WHERE e.visibility = 'public'
   AND (t.uri IS NULL OR t.visibility = 'public')
   AND NOT COALESCE(e.did = ANY ((SELECT trackerapp_private.moderation_limited())::TEXT[]), FALSE);
GRANT SELECT ON trackerapp.trackerapp_feed_entries TO anon, authenticated, service_role;

-- A profile's check-ins, and one check-in by its link: 033's view as it was.
CREATE OR REPLACE VIEW trackerapp.trackerapp_profile_entries
WITH (security_invoker = true) AS
SELECT e.*
  FROM trackerapp.trackerapp_entry_records e
  LEFT JOIN trackerapp.trackerapp_tracker_records t ON t.uri = e.tracker_uri
 WHERE e.visibility = 'public'
   AND (t.uri IS NULL OR t.visibility = 'public');
GRANT SELECT ON trackerapp.trackerapp_profile_entries TO anon, authenticated, service_role;

-- Discover: 014's view, less the accounts kept off feeds.
CREATE OR REPLACE VIEW trackerapp.trackerapp_tracker_discovery
WITH (security_invoker = true) AS
SELECT
  t.uri,
  t.did,
  t.handle,
  t.kind,
  t.name,
  t.description,
  t.icon,
  t.unit,
  t.visibility,
  t.created_at,
  t.record,
  (
    SELECT COUNT(*)
    FROM trackerapp.trackerapp_tracker_records s
    WHERE s.source_uri = t.uri
  ) AS save_count
FROM trackerapp.trackerapp_tracker_records t
WHERE t.visibility = 'public'
  AND t.archived_at IS NULL
  AND NOT COALESCE(t.did = ANY ((SELECT trackerapp_private.moderation_limited())::TEXT[]), FALSE);
GRANT SELECT ON trackerapp.trackerapp_tracker_discovery TO anon, authenticated, service_role;

-- A profile's trackers: 014's view as it was.
CREATE OR REPLACE VIEW trackerapp.trackerapp_profile_trackers
WITH (security_invoker = true) AS
SELECT
  t.uri,
  t.did,
  t.handle,
  t.kind,
  t.name,
  t.description,
  t.icon,
  t.unit,
  t.visibility,
  t.created_at,
  t.record,
  (
    SELECT COUNT(*)
    FROM trackerapp.trackerapp_tracker_records s
    WHERE s.source_uri = t.uri
  ) AS save_count
FROM trackerapp.trackerapp_tracker_records t
WHERE t.visibility = 'public'
  AND t.archived_at IS NULL;
GRANT SELECT ON trackerapp.trackerapp_profile_trackers TO anon, authenticated, service_role;

-- The leaderboard: the levels view, less the accounts kept off feeds. One
-- account's level is still read from trackerapp_levels, which is unchanged
-- (its scoring is src/utils/leveling.js's, a parity contract). Made again by
-- any file that adds a column to trackerapp_levels.
DROP VIEW IF EXISTS trackerapp.trackerapp_xp_leaderboard;
CREATE VIEW trackerapp.trackerapp_xp_leaderboard
WITH (security_invoker = true) AS
SELECT l.*
  FROM trackerapp.trackerapp_levels l
 WHERE NOT COALESCE(l.did = ANY ((SELECT trackerapp_private.moderation_limited())::TEXT[]), FALSE);
GRANT SELECT ON trackerapp.trackerapp_xp_leaderboard TO anon, authenticated, service_role;

-- Starting soon: public challenges, less the ones made by accounts kept off
-- feeds. A challenge opened by its link is read from the table.
DROP VIEW IF EXISTS trackerapp.trackerapp_challenge_discovery;
CREATE VIEW trackerapp.trackerapp_challenge_discovery
WITH (security_invoker = true) AS
SELECT c.*
  FROM trackerapp.trackerapp_challenge_records c
 WHERE c.visibility = 'public'
   AND NOT COALESCE(c.did = ANY ((SELECT trackerapp_private.moderation_limited())::TEXT[]), FALSE);
GRANT SELECT ON trackerapp.trackerapp_challenge_discovery TO anon, authenticated, service_role;

-- A public challenge's board. The leaderboard is a materialized view, which
-- no read rule reaches, so the app's key may no longer read it at all, and
-- reads this instead: the board without a stopped account's place, a hidden
-- challenge's or a stopped account's challenge's rows, and the place of
-- anyone counting it with a hidden tracker.
--
-- The one view here that runs as its OWNER, not its caller (so Supabase's
-- advisor flags it, rightly, and it is meant): its caller can't read the
-- leaderboard. It filters every row by the rules above and adds none.
--
-- A build from before this file reads the leaderboard by name and is refused
-- once this is in: its challenge boards say they didn't load until it updates.
DROP VIEW IF EXISTS trackerapp.trackerapp_challenge_standings;
CREATE VIEW trackerapp.trackerapp_challenge_standings AS
SELECT b.*
  FROM trackerapp.trackerapp_challenge_leaderboard b
 WHERE NOT COALESCE(b.participant_did = ANY ((SELECT trackerapp_private.moderation_stopped())::TEXT[]), FALSE)
   AND NOT COALESCE(b.challenge_uri = ANY ((SELECT trackerapp_private.moderation_hidden())::TEXT[]), FALSE)
   AND NOT COALESCE(split_part(b.challenge_uri, '/', 3) = ANY ((SELECT trackerapp_private.moderation_stopped())::TEXT[]), FALSE)
   AND NOT EXISTS (
     SELECT 1 FROM trackerapp.trackerapp_challenge_participant_records p
      WHERE p.challenge_uri = b.challenge_uri
        AND p.did = b.participant_did
        AND p.tracker_uri = ANY ((SELECT trackerapp_private.moderation_hidden())::TEXT[])
   );
REVOKE ALL ON trackerapp.trackerapp_challenge_standings FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_challenge_standings TO anon, authenticated, service_role;
REVOKE ALL ON trackerapp.trackerapp_challenge_leaderboard FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role;

-- ── 6. Is this hidden? (for a page read from an account's own host) ─────────
-- A profile, a tracker, a check-in and a challenge are read from their
-- owner's host, which no read rule reaches, and so is a link's preview. They
-- ask here first, naming what they are about to show. It answers only for
-- what it was asked about, 200 of each at most, and only what can't be opened
-- by its link: stopped accounts and hidden records (a hidden tracker's
-- check-ins among them), never "limit". It runs as its caller and reads the
-- list through section 3's functions.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_moderated(p_dids TEXT[] DEFAULT '{}', p_uris TEXT[] DEFAULT '{}')
RETURNS JSONB
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'dids', COALESCE((
      SELECT jsonb_agg(DISTINCT d.did)
        FROM unnest((COALESCE(p_dids, '{}'::TEXT[]))[1:200]) AS d(did)
       WHERE d.did = ANY ((SELECT trackerapp_private.moderation_stopped())::TEXT[])
    ), '[]'::JSONB),
    'uris', COALESCE((
      SELECT jsonb_agg(DISTINCT u.uri)
        FROM unnest((COALESCE(p_uris, '{}'::TEXT[]))[1:200]) AS u(uri)
       WHERE u.uri = ANY ((SELECT trackerapp_private.moderation_hidden())::TEXT[])
    ), '[]'::JSONB)
  );
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_moderated(TEXT[], TEXT[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_moderated(TEXT[], TEXT[]) TO anon, authenticated, service_role;

-- ── 7. Acting, and undoing it (PRIVATE: the backend only) ───────────────────
-- The backend has already checked that the caller is a moderator and that the
-- subject isn't one (backend/api/moderation/review.js). Each is one
-- transaction: the action, what it replaces, and the reports it answers.
--
--   hide     closes the open reports about that record
--   limit    closes the open reports about the account. Over a standing
--            stop it does nothing and answers with the stop (`already`): a
--            menu drawn before another moderator's stop never lowers it
--   stop     replaces a standing limit; closes every open report about the
--            account or anything of theirs
--   dismiss  closes the open reports about that record, or about the account,
--            and hides nothing
--
-- Acting twice is acting once: a standing hide, limit or stop is answered
-- again with `already`.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_moderate(
  p_actor TEXT,
  p_action TEXT,
  p_subject_type TEXT,
  p_subject_did TEXT,
  p_subject_uri TEXT DEFAULT NULL,
  p_subject_collection TEXT DEFAULT NULL,
  p_note TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_account BOOLEAN := p_action IN ('limit', 'stop') OR p_subject_uri IS NULL;
  v_uri     TEXT := CASE WHEN p_action IN ('limit', 'stop') THEN NULL ELSE p_subject_uri END;
  v_row     trackerapp.trackerapp_moderation_actions%ROWTYPE;
  v_reports JSONB;
BEGIN
  IF p_action IS NULL OR p_action NOT IN ('hide', 'limit', 'stop', 'dismiss') THEN
    RAISE EXCEPTION 'trackerapp_moderate: unknown action';
  END IF;
  IF COALESCE(p_actor, '') = '' OR COALESCE(p_subject_did, '') = '' THEN
    RAISE EXCEPTION 'trackerapp_moderate: an actor and a subject are required';
  END IF;
  IF p_action = 'hide' AND v_uri IS NULL THEN
    RAISE EXCEPTION 'trackerapp_moderate: hide needs a record';
  END IF;

  -- One moderator at a time per account, so two never both replace a level.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('trackerapp_moderation:' || p_subject_did));

  IF p_action = 'hide' THEN
    SELECT * INTO v_row FROM trackerapp.trackerapp_moderation_actions a
     WHERE a.action = 'hide' AND a.lifted_at IS NULL AND a.subject_uri = v_uri;
    IF FOUND THEN
      RETURN to_jsonb(v_row) || jsonb_build_object('already', TRUE);
    END IF;
  ELSIF p_action IN ('limit', 'stop') THEN
    -- The same level again, or a limit asked for where a stop stands.
    SELECT * INTO v_row FROM trackerapp.trackerapp_moderation_actions a
     WHERE a.action IN (p_action, 'stop') AND a.lifted_at IS NULL AND a.subject_did = p_subject_did;
    IF FOUND THEN
      RETURN to_jsonb(v_row) || jsonb_build_object('already', TRUE);
    END IF;
    UPDATE trackerapp.trackerapp_moderation_actions a
       SET lifted_at = NOW(), lifted_by = p_actor
     WHERE a.action IN ('limit', 'stop') AND a.lifted_at IS NULL AND a.subject_did = p_subject_did;
  END IF;

  INSERT INTO trackerapp.trackerapp_moderation_actions
    (action, subject_type, subject_did, subject_uri, subject_collection, actor_did, note)
  VALUES
    (p_action, CASE WHEN v_account THEN 'account' ELSE p_subject_type END, p_subject_did, v_uri,
     CASE WHEN v_account THEN NULL ELSE p_subject_collection END, p_actor, NULLIF(left(p_note, 500), ''))
  RETURNING * INTO v_row;

  WITH closed AS (
    UPDATE trackerapp.trackerapp_reports r
       SET status = CASE WHEN p_action = 'dismiss' THEN 'dismissed' ELSE 'resolved' END,
           updated_at = NOW(),
           action_id = v_row.id
     WHERE r.status = 'open'
       AND CASE
             WHEN p_action = 'stop' THEN r.subject_did = p_subject_did
             WHEN v_account THEN r.subject_type = 'account' AND r.subject_did = p_subject_did
             ELSE r.subject_uri = v_uri
           END
    RETURNING r.reason
  )
  SELECT COALESCE(jsonb_object_agg(c.reason, c.n), '{}'::JSONB) INTO v_reports
    FROM (SELECT reason, COUNT(*) AS n FROM closed GROUP BY reason) c;

  UPDATE trackerapp.trackerapp_moderation_actions a
     SET reports = v_reports
   WHERE a.id = v_row.id
  RETURNING * INTO v_row;

  RETURN to_jsonb(v_row);
END;
$$;

-- Undo one action. `p_reopen` (the toast's Undo, moments after) opens the
-- reports it closed again; "Show again" days later leaves them closed. An
-- action already lifted is answered with `already`; an id that names none,
-- with NULL. Lifting a stop that replaced a limit does not bring the limit back.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_moderation_lift(p_actor TEXT, p_id BIGINT, p_reopen BOOLEAN DEFAULT FALSE)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_row trackerapp.trackerapp_moderation_actions%ROWTYPE;
BEGIN
  IF COALESCE(p_actor, '') = '' OR p_id IS NULL THEN
    RAISE EXCEPTION 'trackerapp_moderation_lift: an actor and an action are required';
  END IF;
  UPDATE trackerapp.trackerapp_moderation_actions a
     SET lifted_at = NOW(), lifted_by = p_actor
   WHERE a.id = p_id AND a.lifted_at IS NULL
  RETURNING * INTO v_row;
  IF NOT FOUND THEN
    SELECT * INTO v_row FROM trackerapp.trackerapp_moderation_actions a WHERE a.id = p_id;
    IF NOT FOUND THEN
      RETURN NULL;
    END IF;
    RETURN to_jsonb(v_row) || jsonb_build_object('already', TRUE);
  END IF;
  IF p_reopen THEN
    UPDATE trackerapp.trackerapp_reports r
       SET status = 'open', updated_at = NOW(), action_id = NULL
     WHERE r.action_id = p_id AND r.status IN ('resolved', 'dismissed');
  END IF;
  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION trackerapp.trackerapp_moderate(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_moderation_lift(TEXT, BIGINT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_moderate(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_moderation_lift(TEXT, BIGINT, BOOLEAN) TO service_role;

-- ── 8. Every account we hold something of (PRIVATE) ─────────────────────────
-- 034's view with the moderators in it: who acted, and who undid it. The
-- account an action is ABOUT is left out on purpose: a mark that is kept when
-- they delete their data (section 9) is ours, not something of theirs.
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
  UNION ALL SELECT actor_did FROM trackerapp.trackerapp_moderation_actions WHERE actor_did <> 'deleted'
  UNION ALL SELECT lifted_by FROM trackerapp.trackerapp_moderation_actions WHERE lifted_by IS NOT NULL AND lifted_by <> 'deleted';
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 9. What only the server holds of an account, but for its sign-in ────────
-- 034's function with the table above in it.
--
-- When the account a moderator acted ABOUT deletes its data: the log about it
-- goes (what was undone, what was dismissed). What still STANDS is kept, a
-- hide, a limit or a stop, as one mark each with no note and no count of
-- reports, so that deleting and coming back doesn't undo it: the account's
-- own call can leave its records at its host (`recordsKept`), and a hide is
-- the only thing that keeps such a record's page and preview down. The
-- privacy policy says so.
--
-- When a MODERATOR deletes their data: what they did stays, with no name.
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
