-- ============================================================================
-- 033_feed_view.sql: the feeds follow the tracker (trackerapp schema).
-- docs/design/decisions.md D-38.
--
-- A check-in is written with its tracker's visibility of that moment, and the
-- app asked for the public ones. So a tracker taken off its owner's profile
-- kept its old check-ins in the feeds and on the profile. The app reads this
-- view instead: a public entry of a tracker that is public now. One whose
-- tracker isn't indexed (yet) counts by itself.
--
-- The view is older than this file: `trackerapp_025_review_fixes` made it on
-- the shared project and 026 re-creates it where it exists. A project made
-- from these files alone never had it, and the feeds need it now.
--
-- `e.*` is expanded when the view is made. A migration that adds a column to
-- trackerapp_entry_records has to run this statement again for the feeds to
-- see it. security_invoker: the tables' own policies apply to whoever reads.
--
-- Idempotent: safe to run again. Run after 026, and BEFORE the app that reads
-- it: without the view the feeds say they couldn't load.
-- ============================================================================

CREATE OR REPLACE VIEW trackerapp.trackerapp_feed_entries
WITH (security_invoker = true) AS
SELECT e.*
  FROM trackerapp.trackerapp_entry_records e
  LEFT JOIN trackerapp.trackerapp_tracker_records t ON t.uri = e.tracker_uri
 WHERE e.visibility = 'public'
   AND (t.uri IS NULL OR t.visibility = 'public');

GRANT SELECT ON trackerapp.trackerapp_feed_entries TO anon, authenticated, service_role;

NOTIFY pgrst, 'reload schema';
