-- 015_entry_auto_backfill.sql
-- =============================================================================
-- Auto-tracking flags on entry records.
-- =============================================================================
-- A tracker can be "connected" to another AT Protocol collection in the user's
-- PDS (see the tracker lexicons' #connection def): the app materializes one
-- to.atpota.tracker.entry per day derived from that source collection.
--
--   auto      true  → this datapoint was derived from a connected lexicon (not a
--                     manual log). Purely informational for the AppView.
--   backfill  true  → this auto datapoint is imported HISTORY (a day that predates
--                     when the tracker was connected). Surfaced separately so the
--                     feeds can exclude it — importing years of posts shouldn't
--                     flood everyone's timeline. Going-forward auto entries have
--                     backfill=false and appear in feeds like any other log.
--
-- Both default to false; existing rows (all manual) are unaffected.

ALTER TABLE trackerapp.trackerapp_entry_records
  ADD COLUMN IF NOT EXISTS auto     BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS backfill BOOLEAN NOT NULL DEFAULT FALSE;

-- The global feed reads public, newest-first, and now also excludes backfilled
-- history. A partial index over the rows the feed actually serves keeps it fast.
CREATE INDEX IF NOT EXISTS idx_trackerapp_entry_records_feed
  ON trackerapp.trackerapp_entry_records(indexed_at DESC)
  WHERE visibility = 'public' AND backfill = FALSE;
