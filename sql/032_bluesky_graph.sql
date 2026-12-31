-- ============================================================================
-- 032_bluesky_graph.sql: Bluesky follows and blocks, counted here
-- (trackerapp schema). docs/design/decisions.md D-36.
--
-- An account can say, in its public preferences record (`bskyGraph`), that who
-- it follows and blocks on Bluesky counts here too, but for the ones it undid
-- here (`unfollowed`, `unblocked`). Nothing is copied into this app's records:
-- the consumer keeps an index of the Bluesky ones, for those accounts alone and
-- for as long as the setting is on, and the views below put both together.
--
-- Idempotent: safe to run again. Run after 031, and BEFORE the consumer that
-- writes these tables. It makes one view and one function of 031's again: run
-- 028 or 031 again and this one goes after them, always.
--
-- The app asks trackerapp_accounts_here before it offers any of this, and gets
-- NULL until the consumer has written its first settings row.
-- ============================================================================

-- ── 1. Who counts what ──────────────────────────────────────────────────────
-- One row per account with a preferences record, whatever it says: it is also
-- how an account is known to be here. Of the record only `bskyGraph` is kept.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_graph_settings (
  did              TEXT PRIMARY KEY,
  handle           TEXT,
  collection       TEXT NOT NULL,
  type             TEXT,
  cid              TEXT,
  uri              TEXT NOT NULL UNIQUE,
  created_at       TIMESTAMPTZ,
  indexed_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  follows          BOOLEAN NOT NULL DEFAULT FALSE,
  blocks           BOOLEAN NOT NULL DEFAULT FALSE,
  unfollowed       TEXT[] NOT NULL DEFAULT '{}',
  unblocked        TEXT[] NOT NULL DEFAULT '{}',
  -- When the consumer last began a reading of the whole list that it finished.
  follows_read_at  TIMESTAMPTZ,
  blocks_read_at   TIMESTAMPTZ
);

-- ── 2. The index of their Bluesky records ───────────────────────────────────
-- Everyone they follow or block, here or not: someone can join tomorrow. With
-- the settings row they go too. seen_at: when the network or a reading last
-- had the record; a whole reading drops what it didn't see.
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_bsky_follow_records (
  uri          TEXT PRIMARY KEY,
  did          TEXT NOT NULL REFERENCES trackerapp.trackerapp_graph_settings(did) ON DELETE CASCADE,
  subject_did  TEXT NOT NULL,
  seen_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_bsky_follow_records_did
  ON trackerapp.trackerapp_bsky_follow_records(did, subject_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_bsky_follow_records_subject
  ON trackerapp.trackerapp_bsky_follow_records(subject_did);

CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_bsky_block_records (
  uri          TEXT PRIMARY KEY,
  did          TEXT NOT NULL REFERENCES trackerapp.trackerapp_graph_settings(did) ON DELETE CASCADE,
  subject_did  TEXT NOT NULL,
  seen_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_bsky_block_records_did
  ON trackerapp.trackerapp_bsky_block_records(did, subject_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_bsky_block_records_subject
  ON trackerapp.trackerapp_bsky_block_records(subject_did);

-- Public records, all of them, read as the other record tables are.
DO $$
DECLARE
  v_table TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['trackerapp_graph_settings', 'trackerapp_bsky_follow_records', 'trackerapp_bsky_block_records'] LOOP
    EXECUTE format('ALTER TABLE trackerapp.%I ENABLE ROW LEVEL SECURITY', v_table);
    EXECUTE format('DROP POLICY IF EXISTS "Public read access" ON trackerapp.%I', v_table);
    EXECUTE format('CREATE POLICY "Public read access" ON trackerapp.%I FOR SELECT TO anon, authenticated USING (true)', v_table);
    EXECUTE format('GRANT SELECT ON trackerapp.%I TO anon, authenticated', v_table);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.%I TO service_role', v_table);
  END LOOP;
END;
$$;

-- ── 3. Who blocks whom ──────────────────────────────────────────────────────
-- One row a pair from Bluesky, whoever is named: someone who has written
-- nothing here yet is hidden from the one who blocked them all the same.
CREATE OR REPLACE VIEW trackerapp.trackerapp_block_edges
WITH (security_invoker = true) AS
  SELECT r.did, r.subject_did, r.indexed_at
    FROM trackerapp.trackerapp_block_records r
  UNION ALL
  SELECT b.did, b.subject_did, b.indexed_at
    FROM (SELECT DISTINCT ON (x.did, x.subject_did) x.did, x.subject_did, x.indexed_at
            FROM trackerapp.trackerapp_bsky_block_records x
           ORDER BY x.did, x.subject_did, x.uri) b
    JOIN trackerapp.trackerapp_graph_settings s ON s.did = b.did
   WHERE s.blocks
     AND b.subject_did <> b.did
     AND b.subject_did <> ALL (s.unblocked)
     AND NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_block_records r
                      WHERE r.did = b.did AND r.subject_did = b.subject_did);

-- ── 4. Who follows whom ─────────────────────────────────────────────────────
-- From Bluesky: one row a pair, only of someone who is here (they have a
-- preferences record or a tracker), and never of someone they block. `uri` is
-- the oldest record of the pair, the one its notification is of.
CREATE OR REPLACE VIEW trackerapp.trackerapp_bsky_follow_edges
WITH (security_invoker = true) AS
  SELECT f.did, f.subject_did, f.indexed_at, f.uri, s.handle
    FROM (SELECT DISTINCT ON (x.did, x.subject_did) x.did, x.subject_did, x.indexed_at, x.uri
            FROM trackerapp.trackerapp_bsky_follow_records x
           ORDER BY x.did, x.subject_did, x.uri) f
    JOIN trackerapp.trackerapp_graph_settings s ON s.did = f.did
   WHERE s.follows
     AND f.subject_did <> f.did
     AND f.subject_did <> ALL (s.unfollowed)
     AND (EXISTS (SELECT 1 FROM trackerapp.trackerapp_graph_settings h WHERE h.did = f.subject_did)
       OR EXISTS (SELECT 1 FROM trackerapp.trackerapp_tracker_records t WHERE t.did = f.subject_did))
     AND NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_follow_records r
                      WHERE r.did = f.did AND r.subject_did = f.subject_did)
     AND NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_block_edges b
                      WHERE b.did = f.did AND b.subject_did = f.subject_did);

CREATE OR REPLACE VIEW trackerapp.trackerapp_follow_edges
WITH (security_invoker = true) AS
  SELECT r.did, r.subject_did, r.indexed_at
    FROM trackerapp.trackerapp_follow_records r
   WHERE NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_block_edges b
                      WHERE b.did = r.did AND b.subject_did = r.subject_did)
  UNION ALL
  SELECT e.did, e.subject_did, e.indexed_at
    FROM trackerapp.trackerapp_bsky_follow_edges e;

GRANT SELECT ON trackerapp.trackerapp_block_edges, trackerapp.trackerapp_bsky_follow_edges, trackerapp.trackerapp_follow_edges
  TO anon, authenticated, service_role;

-- ── 5. Which of these accounts are here ─────────────────────────────────────
-- For the counts beside the switch, and the app's own lists. 1,000 at a time.
-- NULL while no consumer has written a settings row: other people's Bluesky
-- blocks aren't counted then, so the app doesn't offer to count yours.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_accounts_here(p_dids TEXT[])
RETURNS TEXT[]
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT CASE WHEN EXISTS (SELECT 1 FROM trackerapp.trackerapp_graph_settings) THEN
    ARRAY(
      SELECT DISTINCT d.did FROM unnest(p_dids[1:1000]) AS d(did)
       WHERE EXISTS (SELECT 1 FROM trackerapp.trackerapp_graph_settings h WHERE h.did = d.did)
          OR EXISTS (SELECT 1 FROM trackerapp.trackerapp_tracker_records t WHERE t.did = d.did)
       ORDER BY 1
    )
  END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_accounts_here(TEXT[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_accounts_here(TEXT[]) TO anon, authenticated, service_role;

-- ── 6. After the consumer read or heard something of one account (PRIVATE) ──
-- A list no longer counted goes. After a whole reading (`p_…_since`, when it
-- began) so does what it didn't see, and that is when the list was read. Then
-- the notifications: "Mira follows you" for each follow that counts and has
-- none yet, and none left for one that doesn't count any more. Answers how
-- many are new; NULL when the account has no settings here.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_settle_graph(p_did TEXT, p_follows_since TIMESTAMPTZ DEFAULT NULL, p_blocks_since TIMESTAMPTZ DEFAULT NULL)
RETURNS INTEGER
LANGUAGE plpgsql
SET search_path = ''
SET statement_timeout = '25s'
AS $$
DECLARE
  s     trackerapp.trackerapp_graph_settings%ROWTYPE;
  v_new INTEGER;
BEGIN
  SELECT * INTO s FROM trackerapp.trackerapp_graph_settings WHERE did = p_did FOR UPDATE;
  IF NOT FOUND THEN
    DELETE FROM trackerapp.trackerapp_notifications
     WHERE actor_did = p_did AND subject_collection = 'app.bsky.graph.follow';
    RETURN NULL;
  END IF;

  DELETE FROM trackerapp.trackerapp_bsky_follow_records
   WHERE did = p_did AND (NOT s.follows OR seen_at < p_follows_since);
  DELETE FROM trackerapp.trackerapp_bsky_block_records
   WHERE did = p_did AND (NOT s.blocks OR seen_at < p_blocks_since);
  UPDATE trackerapp.trackerapp_graph_settings
     SET follows_read_at = CASE WHEN s.follows THEN COALESCE(p_follows_since, s.follows_read_at) END,
         blocks_read_at  = CASE WHEN s.blocks  THEN COALESCE(p_blocks_since,  s.blocks_read_at)  END
   WHERE did = p_did;

  DELETE FROM trackerapp.trackerapp_notifications n
   WHERE n.actor_did = p_did AND n.subject_collection = 'app.bsky.graph.follow'
     AND NOT EXISTS (SELECT 1 FROM trackerapp.trackerapp_bsky_follow_edges e
                      WHERE e.did = p_did AND e.uri = n.reason_uri);
  INSERT INTO trackerapp.trackerapp_notifications
         (key, recipient_did, type, actor_did, actor_handle, subject_uri, subject_collection, reason_uri, created_at, record)
  SELECT e.uri, e.subject_did, 'follow', e.did, e.handle, e.uri, 'app.bsky.graph.follow', e.uri, NOW(), '{}'::JSONB
    FROM trackerapp.trackerapp_bsky_follow_edges e
   WHERE e.did = p_did
  ON CONFLICT (key) DO NOTHING;
  GET DIAGNOSTICS v_new = ROW_COUNT;
  RETURN v_new;
END;
$$;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_settle_graph(TEXT, TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_settle_graph(TEXT, TIMESTAMPTZ, TIMESTAMPTZ) TO service_role;

-- ── 7. Every account we hold something of (PRIVATE) ─────────────────────────
-- 031's view with one line more. The two tables of section 2 have a row only
-- where the settings have one.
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
  UNION ALL SELECT did FROM trackerapp.trackerapp_account_emails;
REVOKE ALL ON trackerapp.trackerapp_account_dids FROM PUBLIC, anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_account_dids TO service_role;

-- ── 8. The index's copy of one account ──────────────────────────────────────
-- 031's function with three tables more.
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
    'trackerapp_group_declarations',
    'trackerapp_bsky_follow_records',
    'trackerapp_bsky_block_records',
    'trackerapp_graph_settings'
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

NOTIFY pgrst, 'reload schema';
