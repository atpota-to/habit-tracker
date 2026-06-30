-- 001_oauth_tables.sql — Tracker BFF OAuth session storage
--
-- Tables for backend OAuth session management (managed by @atproto/oauth-client-node).
-- They live in a dedicated `trackerapp` Postgres schema so they sit alongside the
-- other apps sharing the atpota.to project (Anisota in `public`, the aturi app in
-- `aturi`). Object names keep the `trackerapp_` prefix too, mirroring the
-- `aturi.aturi_*` convention.
--
-- NOTE (not SQL): for the backend's supabase-js client to reach this schema, add
-- `trackerapp` to the project's API → "Exposed schemas". That dashboard step also
-- grants the anon/authenticated/service_role roles USAGE on the schema. Until then
-- the schema is invisible to PostgREST (fine while the app is dormant).
--
-- SECURITY: these hold OAuth tokens + session->DID mappings. Only the backend's
-- service-role key (which BYPASSES RLS) should ever read/write them. We enable
-- RLS with NO policies, which makes them inaccessible to the public anon /
-- authenticated roles. Never add a policy that exposes them.

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- trackerapp_oauth_sessions: OAuth tokens keyed by user DID
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_oauth_sessions (
  sub TEXT PRIMARY KEY,  -- User DID
  session_data JSONB NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- trackerapp_oauth_state: temporary state during the OAuth flow (CSRF)
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_oauth_state (
  key TEXT PRIMARY KEY,
  state_data JSONB NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  expires_at TIMESTAMPTZ DEFAULT NOW() + INTERVAL '1 hour'
);

-- trackerapp_frontend_sessions: maps opaque frontend tokens -> user DIDs
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_frontend_sessions (
  token TEXT PRIMARY KEY,
  user_did TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  expires_at TIMESTAMPTZ DEFAULT NOW() + INTERVAL '30 days'
);

-- Indexes for cleanup queries
CREATE INDEX IF NOT EXISTS idx_trackerapp_oauth_state_expires ON trackerapp.trackerapp_oauth_state(expires_at);
CREATE INDEX IF NOT EXISTS idx_trackerapp_frontend_sessions_expires ON trackerapp.trackerapp_frontend_sessions(expires_at);
CREATE INDEX IF NOT EXISTS idx_trackerapp_frontend_sessions_user_did ON trackerapp.trackerapp_frontend_sessions(user_did);

-- Lock down to service-role only: enable RLS, add NO policies.
ALTER TABLE trackerapp.trackerapp_oauth_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_oauth_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_frontend_sessions ENABLE ROW LEVEL SECURITY;

-- Auto-update updated_at on trackerapp_oauth_sessions (own function name to avoid
-- clobbering any shared update_updated_at_column() elsewhere in the project).
-- search_path is pinned to '' (object refs schema-qualified; built-ins resolve from
-- the always-present pg_catalog) to clear the function_search_path_mutable advisory.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_update_updated_at_column()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trackerapp_oauth_sessions_updated_at ON trackerapp.trackerapp_oauth_sessions;
CREATE TRIGGER trackerapp_oauth_sessions_updated_at
    BEFORE UPDATE ON trackerapp.trackerapp_oauth_sessions
    FOR EACH ROW
    EXECUTE FUNCTION trackerapp.trackerapp_update_updated_at_column();
