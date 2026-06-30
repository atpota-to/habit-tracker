/**
 * Supabase-based OAuth Storage
 * Session/state/frontend-session stores + cross-instance lock.
 * Used by @atproto/oauth-client-node.
 */

const { getSupabaseClient, isSupabaseAvailable } = require('./supabase');
const crypto = require('crypto');
const { TtlCache } = require('./ttl-cache');

// Per-instance cache of frontend session token -> { userDid, expiresAt }.
// Tokens are opaque 30-day randoms, so the mapping is stable for the token's life.
// Removes the frontend_sessions read on warm instances for EVERY authed endpoint
// (proxy, session, …). Per-instance + short TTL, so a logout on another instance
// is honored within FRONTEND_SESSION_CACHE_TTL_MS.
const FRONTEND_SESSION_CACHE_TTL_MS = parseInt(process.env.FRONTEND_SESSION_CACHE_TTL_MS, 10) || 60000;
const tokenDidCache = new TtlCache({ ttlMs: FRONTEND_SESSION_CACHE_TTL_MS, max: 10000 });

/**
 * Supabase-based session store for OAuth
 * Stores OAuth session data (tokens, etc.) keyed by user DID
 */
class SupabaseSessionStore {
  constructor() {
    console.log('🔄 [SessionStore] Initializing Supabase session store');
  }

  async set(sub, session) {
    try {
      console.log(`📝 [SessionStore] Setting session for: ${sub}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        throw new Error('Supabase client not available');
      }

      const { error } = await supabase
        .from('trackerapp_oauth_sessions')
        .upsert({
          sub,
          session_data: session,
          updated_at: new Date().toISOString()
        }, {
          onConflict: 'sub'
        });

      if (error) {
        console.error('❌ [SessionStore] Error setting session:', error);
        throw error;
      }

      console.log(`✅ [SessionStore] Session saved for: ${sub}`);
    } catch (error) {
      console.error('❌ [SessionStore] Error setting session:', error);
      throw error;
    }
  }

  async get(sub) {
    try {
      console.log(`🔍 [SessionStore] Getting session for: ${sub}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        console.warn('⚠️ [SessionStore] Supabase client not available');
        return undefined;
      }

      const { data, error } = await supabase
        .from('trackerapp_oauth_sessions')
        .select('session_data')
        .eq('sub', sub)
        .single();

      if (error) {
        if (error.code === 'PGRST116') {
          // No rows returned - session doesn't exist
          console.log(`ℹ️ [SessionStore] No session found for: ${sub}`);
          return undefined;
        }
        console.error('❌ [SessionStore] Error getting session:', error);
        return undefined;
      }

      console.log(`✅ [SessionStore] Session retrieved for: ${sub}`);
      return data?.session_data;
    } catch (error) {
      console.error('❌ [SessionStore] Error getting session:', error);
      return undefined;
    }
  }

  async del(sub) {
    // INTENTIONALLY A NO-OP for library-initiated deletions.
    //
    // The @atproto/oauth-client-node library calls del() when a token refresh
    // fails, but on Vercel's serverless platform, refresh failures are often
    // transient (cold starts cause DPoP key mismatches, etc.). Deleting the
    // session here means the user loses their tokens permanently and has to
    // re-authenticate — even though another serverless instance might have
    // successfully refreshed the tokens moments earlier.
    //
    // By keeping the session in Supabase:
    // - Another instance with the right keys can still use the stored tokens
    // - If tokens are truly dead, the next restore attempt will also fail,
    //   and the frontend's auto-reauth recovery will kick in
    // - Sessions have updated_at columns and can be cleaned up by a cron if needed
    //
    // For actual user-initiated logouts, use forceDelete() instead.
    console.log(`⚠️ [SessionStore] Ignoring library delete request for: ${sub} (keeping session in Supabase for recovery)`);
  }

  /**
   * Actually delete a session from Supabase.
   * Only used for explicit user-initiated logouts, NOT for library-triggered deletions.
   */
  async forceDelete(sub) {
    try {
      console.log(`🗑️ [SessionStore] Force deleting session for: ${sub}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        console.warn('⚠️ [SessionStore] Supabase client not available');
        return;
      }

      const { error } = await supabase
        .from('trackerapp_oauth_sessions')
        .delete()
        .eq('sub', sub);

      if (error) {
        console.error('❌ [SessionStore] Error force deleting session:', error);
      } else {
        console.log(`✅ [SessionStore] Session force deleted for: ${sub}`);
      }
    } catch (error) {
      console.error('❌ [SessionStore] Error force deleting session:', error);
    }
  }
}

/**
 * Supabase-based state store for OAuth
 * Stores temporary OAuth flow state (for CSRF protection)
 */
class SupabaseStateStore {
  constructor() {
    console.log('🔄 [StateStore] Initializing Supabase state store');
  }

  async set(key, state) {
    try {
      console.log(`📝 [StateStore] Setting state for key: ${key}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        throw new Error('Supabase client not available');
      }

      // State expires in 1 hour
      const expiresAt = new Date(Date.now() + 60 * 60 * 1000).toISOString();

      const { error } = await supabase
        .from('trackerapp_oauth_state')
        .upsert({
          key,
          state_data: state,
          expires_at: expiresAt
        }, {
          onConflict: 'key'
        });

      if (error) {
        console.error('❌ [StateStore] Error setting state:', error);
        throw error;
      }

      console.log(`✅ [StateStore] State saved for key: ${key}`);
    } catch (error) {
      console.error('❌ [StateStore] Error setting state:', error);
      throw error;
    }
  }

  async get(key) {
    try {
      console.log(`🔍 [StateStore] Getting state for key: ${key}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        console.warn('⚠️ [StateStore] Supabase client not available');
        return undefined;
      }

      const { data, error } = await supabase
        .from('trackerapp_oauth_state')
        .select('state_data, expires_at')
        .eq('key', key)
        .single();

      if (error) {
        if (error.code === 'PGRST116') {
          console.log(`ℹ️ [StateStore] No state found for key: ${key}`);
          return undefined;
        }
        console.error('❌ [StateStore] Error getting state:', error);
        return undefined;
      }

      // Check if expired
      if (data && new Date(data.expires_at) < new Date()) {
        console.log(`⚠️ [StateStore] State expired for key: ${key}`);
        // Clean up expired state
        await this.del(key);
        return undefined;
      }

      console.log(`✅ [StateStore] State retrieved for key: ${key}`);
      return data?.state_data;
    } catch (error) {
      console.error('❌ [StateStore] Error getting state:', error);
      return undefined;
    }
  }

  async del(key) {
    try {
      console.log(`🗑️ [StateStore] Deleting state for key: ${key}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        console.warn('⚠️ [StateStore] Supabase client not available');
        return;
      }

      const { error } = await supabase
        .from('trackerapp_oauth_state')
        .delete()
        .eq('key', key);

      if (error) {
        console.error('❌ [StateStore] Error deleting state:', error);
      } else {
        console.log(`✅ [StateStore] State deleted for key: ${key}`);
      }
    } catch (error) {
      console.error('❌ [StateStore] Error deleting state:', error);
    }
  }
}

/**
 * Frontend session store
 * Maps frontend session tokens to user DIDs
 * These are separate from OAuth tokens - they're what the frontend uses
 */
class FrontendSessionStore {
  constructor() {
    console.log('🔄 [FrontendSessionStore] Initializing');
  }

  /**
   * Generate a secure random token
   */
  generateToken() {
    return crypto.randomBytes(32).toString('hex');
  }

  /**
   * Create a new frontend session for a user
   * @param {string} userDid - The user's DID
   * @param {number} expiresInDays - Days until expiry (default 30)
   * @returns {Promise<string>} The session token
   */
  async create(userDid, expiresInDays = 30) {
    try {
      console.log(`📝 [FrontendSessionStore] Creating session for: ${userDid}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        throw new Error('Supabase client not available');
      }

      const token = this.generateToken();
      const expiresAt = new Date(Date.now() + expiresInDays * 24 * 60 * 60 * 1000).toISOString();

      const { error } = await supabase
        .from('trackerapp_frontend_sessions')
        .insert({
          token,
          user_did: userDid,
          expires_at: expiresAt
        });

      if (error) {
        console.error('❌ [FrontendSessionStore] Error creating session:', error);
        throw error;
      }

      console.log(`✅ [FrontendSessionStore] Session created for: ${userDid}`);
      return token;
    } catch (error) {
      console.error('❌ [FrontendSessionStore] Error creating session:', error);
      throw error;
    }
  }

  /**
   * Validate a frontend session token and get the user DID.
   *
   * Returns an object instead of a bare string so callers can distinguish
   * between "token genuinely not found" and "transient Supabase error."
   *
   * @param {string} token - The session token
   * @returns {Promise<{ userDid: string|null, error: string|null }>}
   *   - userDid set  → token is valid
   *   - userDid null + error null → token not found / expired (definitive)
   *   - userDid null + error set  → transient failure, caller should retry
   */
  async validateWithDetails(token) {
    // Serve token -> DID from the per-instance cache when fresh, skipping the
    // frontend_sessions read on warm instances.
    const cached = tokenDidCache.get(token);
    if (cached) {
      if (cached.expiresAt > Date.now()) return { userDid: cached.userDid, error: null };
      tokenDidCache.delete(token); // expired — fall through to a definitive DB check
    }

    const MAX_RETRIES = 2;

    for (let attempt = 0; attempt <= MAX_RETRIES; attempt++) {
      try {
        if (attempt > 0) {
          console.log(`🔄 [FrontendSessionStore] Retry attempt ${attempt}/${MAX_RETRIES}`);
          await new Promise(r => setTimeout(r, 300 * attempt));
        }

        const supabase = getSupabaseClient();

        if (!supabase) {
          console.warn('⚠️ [FrontendSessionStore] Supabase client not available');
          if (attempt < MAX_RETRIES) continue;
          return { userDid: null, error: 'SUPABASE_UNAVAILABLE' };
        }

        const { data, error } = await supabase
          .from('trackerapp_frontend_sessions')
          .select('user_did, expires_at')
          .eq('token', token)
          .single();

        if (error) {
          if (error.code === 'PGRST116') {
            console.log(`ℹ️ [FrontendSessionStore] Token not found (definitive)`);
            return { userDid: null, error: null };
          }
          console.error(`❌ [FrontendSessionStore] Query error (attempt ${attempt}):`, error.message || error.code);
          if (attempt < MAX_RETRIES) continue;
          return { userDid: null, error: 'QUERY_ERROR' };
        }

        if (data && new Date(data.expires_at) < new Date()) {
          console.log(`⚠️ [FrontendSessionStore] Token expired`);
          await this.delete(token);
          return { userDid: null, error: null };
        }

        console.log(`✅ [FrontendSessionStore] Token valid for: ${data.user_did}`);
        tokenDidCache.set(token, { userDid: data.user_did, expiresAt: new Date(data.expires_at).getTime() });
        return { userDid: data.user_did, error: null };

      } catch (error) {
        console.error(`❌ [FrontendSessionStore] Exception (attempt ${attempt}):`, error.message);
        if (attempt < MAX_RETRIES) continue;
        return { userDid: null, error: 'EXCEPTION' };
      }
    }

    return { userDid: null, error: 'MAX_RETRIES_EXCEEDED' };
  }

  /**
   * Validate a frontend session token and get the user DID.
   * Legacy wrapper — returns just the userDid string (or null).
   * @param {string} token
   * @returns {Promise<string|null>}
   */
  async validate(token) {
    const result = await this.validateWithDetails(token);
    return result.userDid;
  }

  /**
   * Delete a frontend session
   * @param {string} token - The session token
   */
  async delete(token) {
    tokenDidCache.delete(token);
    try {
      console.log(`🗑️ [FrontendSessionStore] Deleting session`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        console.warn('⚠️ [FrontendSessionStore] Supabase client not available');
        return;
      }

      const { error } = await supabase
        .from('trackerapp_frontend_sessions')
        .delete()
        .eq('token', token);

      if (error) {
        console.error('❌ [FrontendSessionStore] Error deleting session:', error);
      } else {
        console.log(`✅ [FrontendSessionStore] Session deleted`);
      }
    } catch (error) {
      console.error('❌ [FrontendSessionStore] Error deleting session:', error);
    }
  }

  /**
   * Delete all frontend sessions for a user
   * @param {string} userDid - The user's DID
   */
  async deleteAllForUser(userDid) {
    tokenDidCache.deleteWhere((_token, v) => v.userDid === userDid);
    try {
      console.log(`🗑️ [FrontendSessionStore] Deleting all sessions for: ${userDid}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        console.warn('⚠️ [FrontendSessionStore] Supabase client not available');
        return;
      }

      // First, let's see how many sessions exist for this user
      const { data: existingSessions, error: selectError } = await supabase
        .from('trackerapp_frontend_sessions')
        .select('token')
        .eq('user_did', userDid);

      if (selectError) {
        console.error('❌ [FrontendSessionStore] Error checking existing sessions:', selectError);
      } else {
        console.log(`📊 [FrontendSessionStore] Found ${existingSessions?.length || 0} sessions to delete for: ${userDid}`);
      }

      const { error } = await supabase
        .from('trackerapp_frontend_sessions')
        .delete()
        .eq('user_did', userDid)
        .select();

      if (error) {
        console.error('❌ [FrontendSessionStore] Error deleting sessions:', error);
        console.error('❌ [FrontendSessionStore] Error details:', JSON.stringify(error));
      } else {
        console.log(`✅ [FrontendSessionStore] Deleted sessions for: ${userDid}`);
      }

      // Verify deletion
      const { data: remainingSessions } = await supabase
        .from('trackerapp_frontend_sessions')
        .select('token')
        .eq('user_did', userDid);

      if (remainingSessions && remainingSessions.length > 0) {
        console.error(`❌ [FrontendSessionStore] WARNING: ${remainingSessions.length} sessions still remain after delete!`);
      } else {
        console.log(`✅ [FrontendSessionStore] Verified: No sessions remain for: ${userDid}`);
      }
    } catch (error) {
      console.error('❌ [FrontendSessionStore] Error deleting sessions:', error);
    }
  }
}

/**
 * Simple in-memory lock for preventing concurrent operations
 * Note: This only works within a single serverless function instance
 * For true distributed locking, you'd need Redis or similar
 */
class MemoryLock {
  constructor() {
    this.locks = new Map();
  }

  async lock(key, fn) {
    // Wait for any existing lock on this key
    while (this.locks.has(key)) {
      await new Promise(resolve => setTimeout(resolve, 10));
    }

    // Acquire lock
    this.locks.set(key, true);

    try {
      return await fn();
    } finally {
      // Release lock
      this.locks.delete(key);
    }
  }
}

/**
 * Cross-instance (distributed) lock backed by the Supabase `oauth_locks` table.
 *
 * The in-memory MemoryLock above only serializes within a single serverless
 * instance. On Vercel, concurrent /oauth/proxy and /oauth/session requests for
 * the same user land on DIFFERENT instances, each independently refreshing the
 * OAuth token. ATProto refresh tokens are single-use + rotating, and the PDS
 * invalidates the previous access token the instant one is rotated — so those
 * concurrent refreshes race: one wins, the rest fail with "Invalid token" and
 * surface to the client as OAUTH_SESSION_MISSING.
 *
 * @atproto/oauth-client-node calls the configured `requestLock` around its
 * session critical section (keyed `@atproto-oauth-client-<did>`), so wrapping
 * that with this lock means only one instance refreshes a given user's tokens
 * at a time; the rest wait and then read the winner's freshly-rotated tokens.
 *
 * Fail-open by design: if Supabase is unavailable, the RPC errors, or we can't
 * acquire within maxWaitMs, we still run fn(). A transient false positive is far
 * better than blocking auth — and the wait itself usually lets a loser read the
 * winner's fresh tokens even when it never acquires.
 */
class SupabaseLock {
  constructor({ ttlSeconds = 20, maxWaitMs = 6000, pollMinMs = 75, pollMaxMs = 250 } = {}) {
    this.ttlSeconds = ttlSeconds;   // lock auto-expires if a holder crashes
    this.maxWaitMs = maxWaitMs;     // stay well under the 30s function maxDuration
    this.pollMinMs = pollMinMs;
    this.pollMaxMs = pollMaxMs;
  }

  async lock(key, fn) {
    const supabase = getSupabaseClient();
    // No DB available — degrade to running without a cross-instance lock.
    if (!supabase) return await fn();

    const holder = crypto.randomUUID();
    const deadline = Date.now() + this.maxWaitMs;
    let acquired = false;

    while (Date.now() < deadline) {
      try {
        const { data, error } = await supabase.rpc('trackerapp_acquire_oauth_lock', {
          p_key: key,
          p_holder: holder,
          p_ttl_seconds: this.ttlSeconds
        });
        if (error) {
          // Lock infra error — don't block the request, just proceed.
          console.warn(`⚠️ [OAuthLock] acquire error for ${key}: ${error.message || error.code} — proceeding without lock`);
          break;
        }
        if (data === true) { acquired = true; break; }
      } catch (e) {
        console.warn(`⚠️ [OAuthLock] acquire threw for ${key}: ${e.message} — proceeding without lock`);
        break;
      }
      // Held by another instance — wait and retry. By the time we acquire (or
      // time out), the holder has usually finished its refresh and written the
      // rotated tokens, so our subsequent read is fresh.
      const jitter = this.pollMinMs + Math.floor(Math.random() * (this.pollMaxMs - this.pollMinMs));
      await new Promise(r => setTimeout(r, jitter));
    }

    try {
      return await fn();
    } finally {
      if (acquired) {
        try {
          await supabase.rpc('trackerapp_release_oauth_lock', { p_key: key, p_holder: holder });
        } catch (e) {
          // TTL will expire the lock anyway; don't surface release failures.
          console.warn(`⚠️ [OAuthLock] release failed for ${key}: ${e.message} (will expire via TTL)`);
        }
      }
    }
  }
}

// Export singleton instances
const sessionStore = new SupabaseSessionStore();
const stateStore = new SupabaseStateStore();
const frontendSessionStore = new FrontendSessionStore();
// Two-tier lock for the OAuth session critical section:
//   L1 (in-process)  collapses same-instance concurrency so we make at most one
//                    distributed-lock acquisition per instance per key at a time.
//   L2 (distributed) serializes the refresh across serverless instances.
const memoryLock = new MemoryLock();
const distributedLock = new SupabaseLock();

module.exports = {
  sessionStore,
  stateStore,
  frontendSessionStore,
  requestLock: (key, fn) => memoryLock.lock(key, () => distributedLock.lock(key, fn)),
  // Also export classes for testing
  SupabaseSessionStore,
  SupabaseStateStore,
  FrontendSessionStore,
  MemoryLock,
  SupabaseLock
};
