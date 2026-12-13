-- ============================================================================
-- 025_oauth_scopes.sql — Narrow sign-in scopes and step-up access (trackerapp)
--
-- Sign-in now asks only for the app's own lexicons (backend/lib/scopes.js).
-- When a tracker needs to WRITE another app's records, the frontend asks for
-- that one collection with POST /oauth/step-up and the account signs in again
-- with the wider scope. An account's server only accepts a scope word that the
-- published client metadata lists, so every outside collection anyone asked
-- for is recorded here and the metadata (backend/api/client-metadata.js) lists
-- it from then on.
--
--   1. trackerapp_oauth_collections — every outside collection anyone asked to
--      connect: one row per NSID, with who asked first and when (the "when"
--      is how long an account's server may still hold older metadata).
--   2. trackerapp_oauth_wanted — per account, the outside collections it has
--      connected, so an ordinary sign-in (a new device, a session that ran
--      out) asks for them again instead of quietly dropping them.
--
-- PRIVATE, like 021 and 024: written and read ONLY by the backend with the
-- service-role key. RLS is on with NO permissive policy, and privileges are
-- REVOKEd from anon and authenticated, so PostgREST never serves a row to a
-- client. Which collections a given account connected is nobody else's
-- business, even though the NSIDs themselves end up in public metadata.
--
-- Without this migration the backend still works: the registry reads as empty,
-- sign-in uses the base scope plus built-in integrations (Bluesky posting),
-- and only connecting a brand-new outside collection is refused.
--
-- Idempotent: safe to re-run.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;


-- ── 1. trackerapp_oauth_collections (PRIVATE) ──────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_oauth_collections (
  nsid          TEXT PRIMARY KEY,               -- e.g. fm.teal.alpha.feed.play
  requested_by  TEXT NOT NULL,                  -- DID that first asked (rate limiting)
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT trackerapp_oauth_collections_nsid_shape
    CHECK (char_length(nsid) <= 317 AND nsid ~ '^[a-zA-Z]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)+\.[a-zA-Z][a-zA-Z0-9]*$')
);
-- The per-account daily cap counts recent rows by requester.
CREATE INDEX IF NOT EXISTS idx_trackerapp_oauth_collections_requested
  ON trackerapp.trackerapp_oauth_collections(requested_by, created_at);


-- ── 2. trackerapp_oauth_wanted (PRIVATE) ───────────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_oauth_wanted (
  did          TEXT PRIMARY KEY,
  collections  TEXT[] NOT NULL DEFAULT '{}',    -- outside NSIDs this account connected
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ── Lock both down ─────────────────────────────────────────────────────────
ALTER TABLE trackerapp.trackerapp_oauth_collections ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_oauth_wanted ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_oauth_collections FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_oauth_wanted FROM anon, authenticated;
