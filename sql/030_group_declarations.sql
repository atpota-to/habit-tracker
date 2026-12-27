-- ============================================================================
-- 030_group_declarations.sql: Finding groups (trackerapp schema)
--
-- docs/GROUPS.md "Finding groups". An Atmosphere Group that wants to be found
-- publishes an empty org.atgrp.declaration record at rkey `self` in its PUBLIC
-- repo (spec §8): it says the account is a group, whose meta space is at
-- org.atgrp.meta/self. The consumer indexes every one it sees
-- (jetstream-consumer/src/collections.js), from any group host, and the app's
-- "Find a group" list reads this table newest first, then each group's name
-- and about from its meta space (a group whose meta space isn't public stays
-- out of the list).
--
-- PUBLIC, like the other record tables: the record is on the firehose anyway.
-- One row per account (`did` unique, the upsert target); a deleted declaration
-- is removed by `uri`.
--
-- Idempotent: safe to re-run. Apply BEFORE deploying the consumer that indexes
-- org.atgrp.declaration (a missing table is a real upsert error).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_group_declarations (
  id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  did         TEXT NOT NULL UNIQUE,   -- the group's account
  handle      TEXT,                   -- its handle (resolved by the consumer)
  collection  TEXT NOT NULL,
  type        TEXT,
  cid         TEXT,
  uri         TEXT NOT NULL UNIQUE,
  created_at  TIMESTAMPTZ,
  indexed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
-- The list reads newest first.
CREATE INDEX IF NOT EXISTS idx_trackerapp_group_declarations_indexed
  ON trackerapp.trackerapp_group_declarations(indexed_at DESC);

ALTER TABLE trackerapp.trackerapp_group_declarations ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_group_declarations;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_group_declarations
  FOR SELECT TO anon, authenticated USING (true);
GRANT SELECT ON trackerapp.trackerapp_group_declarations TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_group_declarations TO service_role;
