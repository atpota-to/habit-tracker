-- 017_logbook.sql
-- =============================================================================
-- Logbook tracker kind + entry `title` column.
-- =============================================================================
-- A logbook (to.atpota.tracker.logbook) is a linear, timestamped journal about
-- one subject. Its tracker records flow into trackerapp_tracker_records via the
-- consumer registry (jetstream-consumer/src/collections.js) with kind='logbook'
-- — no new table.
--
-- Logbook entries reuse to.atpota.tracker.entry, but with a TID rkey instead of
-- the deterministic per-day rkey: MANY entries per day are expected, each with
-- value=1 (so count/streak aggregation works uniformly), the text body in `note`
-- and an optional heading in `title`. Only `title` needs a new column; existing
-- feed queries and indexes (visibility/backfill, see sql/015) apply unchanged.

ALTER TABLE trackerapp.trackerapp_entry_records
  ADD COLUMN IF NOT EXISTS title TEXT;
