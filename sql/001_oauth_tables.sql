-- OAuth Tables Migration
-- Creates tables for backend OAuth session management using Supabase

-- oauth_sessions: Store OAuth tokens (managed by @atproto/oauth-client-node)
CREATE TABLE IF NOT EXISTS oauth_sessions (
  sub TEXT PRIMARY KEY,  -- User DID
  session_data JSONB NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- oauth_state: Temporary state during OAuth flow
CREATE TABLE IF NOT EXISTS oauth_state (
  key TEXT PRIMARY KEY,
  state_data JSONB NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  expires_at TIMESTAMPTZ DEFAULT NOW() + INTERVAL '1 hour'
);

-- frontend_sessions: Map frontend tokens to user DIDs
CREATE TABLE IF NOT EXISTS frontend_sessions (
  token TEXT PRIMARY KEY,
  user_did TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  expires_at TIMESTAMPTZ DEFAULT NOW() + INTERVAL '30 days'
);

-- Indexes for cleanup queries
CREATE INDEX IF NOT EXISTS idx_oauth_state_expires ON oauth_state(expires_at);
CREATE INDEX IF NOT EXISTS idx_frontend_sessions_expires ON frontend_sessions(expires_at);
CREATE INDEX IF NOT EXISTS idx_frontend_sessions_user_did ON frontend_sessions(user_did);

-- Function to auto-update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Trigger for oauth_sessions updated_at
DROP TRIGGER IF EXISTS update_oauth_sessions_updated_at ON oauth_sessions;
CREATE TRIGGER update_oauth_sessions_updated_at
    BEFORE UPDATE ON oauth_sessions
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();
