-- ============================================================================
-- 012_challenge_allowlist.sql — Challenge allowlist + visibility (trackerapp schema)
--
-- Adds the allowlist/visibility columns the consumer now promotes for
-- to.atpota.tracker.challenge, and rebuilds the leaderboard materialized view so
-- it only scores participants who are on the challenge's allowlist (when one is
-- set). The allowlist is a jsonb array of DIDs; `c.allowlist ? p.did` tests array
-- membership. An absent/empty allowlist = open to anyone (original behaviour).
--
-- Idempotent: safe to re-run. Run after 010.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

ALTER TABLE trackerapp.trackerapp_challenge_records ADD COLUMN IF NOT EXISTS visibility TEXT;
ALTER TABLE trackerapp.trackerapp_challenge_records ADD COLUMN IF NOT EXISTS allowlist  JSONB;

-- Rebuild the leaderboard (rule=mostTotal) with allowlist enforcement.
DROP MATERIALIZED VIEW IF EXISTS trackerapp.trackerapp_challenge_leaderboard;
CREATE MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard AS
SELECT
  p.challenge_uri,
  p.did                         AS participant_did,
  p.handle                      AS participant_handle,
  SUM(e.value)                  AS total,
  COUNT(DISTINCT e.entry_date)  AS days_logged
FROM trackerapp.trackerapp_challenge_participant_records p
JOIN trackerapp.trackerapp_challenge_records c
  ON c.uri = p.challenge_uri
 AND c.rule = 'mostTotal'
 -- allowlist is advisory: enforce it here so only invited DIDs are scored.
 AND (c.allowlist IS NULL OR jsonb_array_length(c.allowlist) = 0 OR c.allowlist ? p.did)
JOIN trackerapp.trackerapp_entry_records e
  ON e.tracker_uri = p.tracker_uri
 AND e.did = p.did
 -- enrollment is the grant: count entries regardless of the tracker's global
 -- visibility (an unlisted tracker enrolled in a challenge still counts).
 AND (c.start_date IS NULL OR e.entry_date >= c.start_date::date)
 AND (c.end_date   IS NULL OR e.entry_date <= c.end_date::date)
GROUP BY p.challenge_uri, p.did, p.handle
ORDER BY total DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_unique
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, participant_did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_challenge_leaderboard_rank
  ON trackerapp.trackerapp_challenge_leaderboard(challenge_uri, total DESC);

GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated;
