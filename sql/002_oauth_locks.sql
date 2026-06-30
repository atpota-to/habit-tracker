-- OAuth Locks Migration
-- Backs the `SupabaseLock` in backend/lib/oauth-storage.js: a cross-instance
-- (distributed) lock used to serialize the @atproto/oauth-client-node session
-- critical section (token refresh) across serverless instances.
--
-- Why: an in-memory lock only serializes within a single serverless instance.
-- On Vercel, concurrent /oauth/proxy and /oauth/session requests for the same
-- user land on DIFFERENT instances, each independently refreshing the OAuth
-- token. ATProto refresh tokens are single-use + rotating, and the PDS
-- invalidates the previous access token the instant one is rotated — so those
-- concurrent refreshes race: one wins, the rest fail with "Invalid token" and
-- surface to the client as OAUTH_SESSION_MISSING. This lock lets only one
-- instance refresh at a time; the losers then read the winner's fresh tokens.

CREATE TABLE IF NOT EXISTS oauth_locks (
  key TEXT PRIMARY KEY,          -- lock name, e.g. "@atproto-oauth-client-<did>"
  holder TEXT NOT NULL,          -- random per-acquisition id of the current holder
  acquired_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL  -- TTL so a crashed holder can't deadlock others
);

-- Sweep index for clearing stale (expired) locks if a cron is ever added.
CREATE INDEX IF NOT EXISTS idx_oauth_locks_expires ON oauth_locks(expires_at);

-- Only the backend service role (which bypasses RLS) should ever touch this
-- table. Enable RLS with no policies so it is inaccessible to anon/auth roles.
ALTER TABLE oauth_locks ENABLE ROW LEVEL SECURITY;

-- Atomically acquire the lock, or steal it if the current holder's TTL expired.
-- Returns TRUE only if the caller (p_holder) ends up owning the lock.
CREATE OR REPLACE FUNCTION acquire_oauth_lock(
  p_key TEXT,
  p_holder TEXT,
  p_ttl_seconds INTEGER
) RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
DECLARE
  v_holder TEXT;
BEGIN
  -- INSERT if free; on conflict, only take over when the existing lock expired.
  INSERT INTO oauth_locks (key, holder, acquired_at, expires_at)
  VALUES (p_key, p_holder, NOW(), NOW() + make_interval(secs => p_ttl_seconds))
  ON CONFLICT (key) DO UPDATE
    SET holder = EXCLUDED.holder,
        acquired_at = EXCLUDED.acquired_at,
        expires_at = EXCLUDED.expires_at
    WHERE oauth_locks.expires_at < NOW();

  SELECT holder INTO v_holder FROM oauth_locks WHERE key = p_key;
  RETURN v_holder = p_holder;
END;
$$;

-- Release the lock only if we still own it (avoids releasing a lock another
-- instance took over after our TTL expired).
CREATE OR REPLACE FUNCTION release_oauth_lock(
  p_key TEXT,
  p_holder TEXT
) RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
  DELETE FROM oauth_locks WHERE key = p_key AND holder = p_holder;
END;
$$;
