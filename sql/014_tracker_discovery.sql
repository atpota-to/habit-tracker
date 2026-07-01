-- 014_tracker_discovery.sql
-- =============================================================================
-- Discovery: browse others' public trackers and "save" (copy) them.
-- =============================================================================
--
-- Saving a tracker writes a fresh tracker record in the saver's repo with a
-- `source` backlink to the original. The consumer promotes that backlink to
-- source_uri/source_did (see jetstream-consumer/src/collections.js). Save count
-- for a tracker = number of records whose source_uri points at it.
--
-- All objects live in the dedicated `trackerapp` schema, which must be added to
-- the project's API "Exposed schemas" for PostgREST to serve the view.
-- Dark until the consumer is deployed and this migration is applied.

-- ── 1. provenance columns on the shared tracker table ────────────────────────
ALTER TABLE trackerapp.trackerapp_tracker_records ADD COLUMN IF NOT EXISTS source_uri TEXT;
ALTER TABLE trackerapp.trackerapp_tracker_records ADD COLUMN IF NOT EXISTS source_did TEXT;

-- Fast save-count aggregation (how many records backlink to a given tracker).
CREATE INDEX IF NOT EXISTS idx_trackerapp_tracker_records_source_uri
  ON trackerapp.trackerapp_tracker_records(source_uri);

-- ── 2. discovery view ────────────────────────────────────────────────────────
-- Public, non-archived trackers with a live save_count. A regular view (not
-- materialized) so counts are always current; the correlated subquery is cheap
-- thanks to the source_uri index above. The full `record` jsonb is exposed so
-- the client can copy the tracker into the user's repo verbatim.
DROP VIEW IF EXISTS trackerapp.trackerapp_tracker_discovery;
CREATE VIEW trackerapp.trackerapp_tracker_discovery AS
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

GRANT SELECT ON trackerapp.trackerapp_tracker_discovery TO anon, authenticated;
