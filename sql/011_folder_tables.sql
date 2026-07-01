-- ============================================================================
-- 011_folder_tables.sql — Folder (group) AppView ingest table (trackerapp schema)
--
-- to.atpota.tracker.folder — a user-defined group of their own trackers/challenges.
-- Written by the jetstream consumer with the service-role key. Following the 010
-- model, ALL visibilities are ingested and reads are PERMISSIVE (USING true):
-- `visibility` is a discoverability flag the app applies at surfaces (feed/public
-- profile), not an RLS access wall. Members are an embedded ordered at-uri array,
-- promoted to its own jsonb column; the full record is kept verbatim in `record`.
--
-- Idempotent: safe to re-run. Follows the same shape/conventions as 010.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_folder_records (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did          TEXT NOT NULL,
  handle       TEXT,
  collection   TEXT NOT NULL,
  type         TEXT,
  cid          TEXT,
  uri          TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ,
  updated_at   TIMESTAMPTZ,
  indexed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  name         TEXT,
  description  TEXT,
  color        TEXT,
  icon         TEXT,
  visibility   TEXT,
  archived_at  TIMESTAMPTZ,
  members      JSONB,       -- ordered at-uri array of grouped records
  record       JSONB
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_folder_records_did        ON trackerapp.trackerapp_folder_records(did);
CREATE INDEX IF NOT EXISTS idx_trackerapp_folder_records_handle     ON trackerapp.trackerapp_folder_records(handle);
CREATE INDEX IF NOT EXISTS idx_trackerapp_folder_records_created_at ON trackerapp.trackerapp_folder_records(created_at DESC);

ALTER TABLE trackerapp.trackerapp_folder_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_folder_records;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_folder_records
  FOR SELECT TO anon, authenticated USING (true);
