-- 002_oauth_locks.sql — cross-instance OAuth refresh lock (trackerapp_ prefixed)
--
-- Backs the `SupabaseLock` in backend/lib/oauth-storage.js: a distributed lock
-- that serializes the @atproto/oauth-client-node token-refresh critical section
-- across serverless instances (in-memory locks only serialize within one
-- instance; concurrent Vercel instances would otherwise race rotating refresh
-- tokens and fail with "Invalid token"). Prefixed to coexist with other apps'
-- lock tables/functions in a shared project.

CREATE TABLE IF NOT EXISTS trackerapp_oauth_locks (
  key TEXT PRIMARY KEY,          -- lock name, e.g. "@atproto-oauth-client-<did>"
  holder TEXT NOT NULL,          -- random per-acquisition id of the current holder
  acquired_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL  -- TTL so a crashed holder can't deadlock others
);

CREATE INDEX IF NOT EXISTS idx_trackerapp_oauth_locks_expires ON trackerapp_oauth_locks(expires_at);

-- Service-role only.
ALTER TABLE trackerapp_oauth_locks ENABLE ROW LEVEL SECURITY;

-- Atomically acquire the lock, or steal it if the current holder's TTL expired.
-- Returns TRUE only if the caller (p_holder) ends up owning the lock.
-- search_path is pinned to '' (object refs schema-qualified; built-ins resolve from
-- the always-present pg_catalog) to clear the function_search_path_mutable advisory.
CREATE OR REPLACE FUNCTION trackerapp_acquire_oauth_lock(
  p_key TEXT,
  p_holder TEXT,
  p_ttl_seconds INTEGER
) RETURNS BOOLEAN
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_holder TEXT;
BEGIN
  INSERT INTO public.trackerapp_oauth_locks (key, holder, acquired_at, expires_at)
  VALUES (p_key, p_holder, NOW(), NOW() + make_interval(secs => p_ttl_seconds))
  ON CONFLICT (key) DO UPDATE
    SET holder = EXCLUDED.holder,
        acquired_at = EXCLUDED.acquired_at,
        expires_at = EXCLUDED.expires_at
    WHERE public.trackerapp_oauth_locks.expires_at < NOW();

  SELECT holder INTO v_holder FROM public.trackerapp_oauth_locks WHERE key = p_key;
  RETURN v_holder = p_holder;
END;
$$;

-- Release the lock only if we still own it.
CREATE OR REPLACE FUNCTION trackerapp_release_oauth_lock(
  p_key TEXT,
  p_holder TEXT
) RETURNS VOID
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  DELETE FROM public.trackerapp_oauth_locks WHERE key = p_key AND holder = p_holder;
END;
$$;
