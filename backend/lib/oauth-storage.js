/**
 * Supabase-based OAuth Storage
 * Session/state/frontend-session stores + cross-instance lock.
 * Used by @atproto/oauth-client-node.
 */

const { getSupabaseClient, isSupabaseAvailable } = require('./supabase');
const crypto = require('crypto');
const { AsyncLocalStorage } = require('node:async_hooks');
const { TtlCache } = require('./ttl-cache');

// Per-instance cache of frontend session token -> { userDid, expiresAt }.
// Tokens are opaque 30-day randoms, so the mapping is stable for the token's life.
// Removes the frontend_sessions read on warm instances for the calls that go to
// the account's host (proxy, upload-blob, spaces/read, spaces/blob), which ask for it with
// { cached: true }: they can do nothing without the OAuth row, which the library
// reads for every request. Everything else reads the table, so a session that
// ended a moment ago on another instance can't write a row of ours again
// (docs/design/account-deletion.md §9.3).
const FRONTEND_SESSION_CACHE_TTL_MS = parseInt(process.env.FRONTEND_SESSION_CACHE_TTL_MS, 10) || 60000;
const tokenDidCache = new TtlCache({ ttlMs: FRONTEND_SESSION_CACHE_TTL_MS, max: 10000 });

// True inside a sign-in's callback, the only place that may make an OAuth row.
const signingIn = new AsyncLocalStorage();

/**
 * Supabase-based session store for OAuth
 * Stores OAuth session data (tokens, etc.) keyed by user DID
 */
class SupabaseSessionStore {
  constructor() {
    console.log('🔄 [SessionStore] Initializing Supabase session store');
  }

  /**
   * Run a sign-in's callback: inside it `set` may make the account's row.
   * Anywhere else `set` only updates one that is there. A token refresh that
   * was under way when the row was deleted (a sign-out, an account's deletion)
   * would otherwise put the tokens back; it throws instead, and the library
   * then revokes what it couldn't store.
   */
  whileSigningIn(fn) {
    return signingIn.run(true, fn);
  }

  async set(sub, session) {
    try {
      console.log(`📝 [SessionStore] Setting session for: ${sub}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        throw new Error('Supabase client not available');
      }

      const updated_at = new Date().toISOString();
      const { data, error } = signingIn.getStore()
        ? await supabase
          .from('trackerapp_oauth_sessions')
          .upsert({ sub, session_data: session, updated_at }, { onConflict: 'sub' })
        : await supabase
          .from('trackerapp_oauth_sessions')
          .update({ session_data: session, updated_at })
          .eq('sub', sub)
          .select('sub');

      if (error) throw error;
      if (!signingIn.getStore() && !(Array.isArray(data) && data.length)) {
        throw new Error('This account has signed out: the refreshed tokens are not kept');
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

  /**
   * The keys that begin with `prefix`: one person's sessions as groups
   * (lib/group-oauth.js). Throws when the table can't be read.
   */
  async keysUnder(prefix) {
    const supabase = getSupabaseClient();
    if (!supabase) return [];
    const { data, error } = await supabase
      .from('trackerapp_oauth_sessions')
      .select('sub')
      .like('sub', `${prefix.replace(/[\\%_]/g, '\\$&')}%`);
    if (error) throw error;
    return (data || []).map((r) => r.sub).filter((sub) => sub.startsWith(prefix));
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

  // `ttlMs` is ours, not the library's: @atproto/oauth-client-node only ever
  // calls set(key, state), so the default is the flow's own one-hour window.
  // CallbackReplayStore below passes a much shorter one.
  async set(key, state, ttlMs = 60 * 60 * 1000) {
    try {
      console.log(`📝 [StateStore] Setting state for key: ${key}`);
      const supabase = getSupabaseClient();

      if (!supabase) {
        throw new Error('Supabase client not available');
      }

      const expiresAt = new Date(Date.now() + ttlMs).toISOString();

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

  /**
   * Best-effort removal of every row whose TTL has passed.
   *
   * Nothing else prunes this table: there is no cron, and a flow that is
   * abandoned between login and callback leaves its row behind for good (the
   * oldest in production are months old). The replay notes written below would
   * add one per sign-in on top of that, so someone has to sweep. Called
   * occasionally rather than on every write, and never awaited for correctness.
   */
  async sweepExpired() {
    try {
      const supabase = getSupabaseClient();
      if (!supabase) return;

      const { error } = await supabase
        .from('trackerapp_oauth_state')
        .delete()
        .lt('expires_at', new Date().toISOString());

      if (error) console.warn(`⚠️ [StateStore] Sweep failed: ${error.message || error.code}`);
    } catch (error) {
      console.warn(`⚠️ [StateStore] Sweep failed: ${error.message}`);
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
 * Replay store for a callback that already completed.
 *
 * An authorization code and its state row are one-shot: client.callback() reads
 * the state and deletes it before exchanging the code. So a SECOND request for
 * the same callback URL — a reload, a back/forward, a stalled navigation the
 * phone re-issues — finds nothing and fails with `Unknown authorization
 * session`, and it is that request's error redirect the user ends up looking
 * at, even though the first one signed them in fine. A cold start invites
 * exactly this: the first callback can run the better part of ten seconds
 * (client init, the PDS token exchange, handle resolution, three Supabase round
 * trips), and anything that re-asks inside that window turns a good sign-in
 * into an error page.
 *
 * So remember what a successful callback handed back, keyed by its state, and
 * replay it for the duplicate. Rows go in the existing oauth_state table under
 * a `done:` prefix, which the OAuth library never looks for — it only ever
 * reads the bare state key.
 *
 * The trade-off, stated plainly: the callback URL carries the authorization
 * code, which is already a bearer credential for the account — whoever presents
 * it first gets the session, with or without this store. What this adds is that
 * the URL stays redeemable for REPLAY_TTL_MS after its first use, so that
 * window is kept short. The user-agent check is a cheap guard against a URL
 * that leaked somewhere passive (a log, a synced history, a screenshot) being
 * redeemed from another device. It is not a defence against someone who holds
 * the URL and can set a header, and is not meant to read as one.
 */
const REPLAY_TTL_MS = parseInt(process.env.OAUTH_CALLBACK_REPLAY_TTL_MS, 10) || 5 * 60 * 1000;

// How long a duplicate waits for the original before giving up. It has to wait
// at all because the duplicate is usually sent DURING the original — that slow
// first request is what provokes the re-ask — and the original deletes the
// state early (before the token exchange) but only writes its note at the very
// end. A duplicate that looked once would find nothing and error out in the
// same second the sign-in it duplicates succeeds.
//
// The cost is paid on the error path only, and only by a callback that has
// genuinely expired: it waits this long before saying so. That is the rarer
// case, and a clear answer a few seconds late beats a wrong one immediately.
const REPLAY_WAIT_MS = parseInt(process.env.OAUTH_CALLBACK_REPLAY_WAIT_MS, 10) || 8000;
const REPLAY_POLL_MS = 500;

// Roughly one sign-in in twenty also tidies the table it writes to, so the
// common path stays a single write.
const SWEEP_CHANCE = 0.05;

function uaFingerprint(userAgent) {
  return crypto.createHash('sha256').update(String(userAgent || '')).digest('hex').slice(0, 32);
}

class CallbackReplayStore {
  constructor(store) {
    this.store = store;
  }

  /** Note a completed callback. Best effort — a sign-in that worked must not fail here. */
  async remember(stateKey, { userAgent, did, token, redirect }) {
    if (!stateKey || !did || !token) return;
    try {
      await this.store.set(
        `done:${stateKey}`,
        { did, token, redirect, ua: uaFingerprint(userAgent) },
        REPLAY_TTL_MS
      );
      if (Math.random() < SWEEP_CHANCE) await this.store.sweepExpired?.();
    } catch (error) {
      console.warn(`⚠️ [CallbackReplay] Could not record ${stateKey}: ${error.message}`);
    }
  }

  /**
   * The completed callback for this state, or null if there is none to replay.
   * Polls until REPLAY_WAIT_MS is up, so a duplicate that overtook its own
   * original still finds the original's answer. The deadline is wall-clock, so
   * a slow or unreachable store bounds the wait rather than extending it.
   */
  async recall(stateKey, { userAgent, waitMs = REPLAY_WAIT_MS } = {}) {
    if (!stateKey) return null;

    const deadline = Date.now() + waitMs;
    const fingerprint = uaFingerprint(userAgent);

    for (;;) {
      let data;
      try {
        data = await this.store.get(`done:${stateKey}`);
      } catch (error) {
        console.warn(`⚠️ [CallbackReplay] Lookup failed for ${stateKey}: ${error.message}`);
        return null;
      }

      if (data && data.did && data.token) {
        if (data.ua && data.ua !== fingerprint) {
          console.warn(`⚠️ [CallbackReplay] ${stateKey} re-asked by a different user agent — not replaying`);
          return null;
        }
        console.log(`♻️ [CallbackReplay] Found the completed callback for: ${data.did}`);
        return data;
      }

      if (Date.now() + REPLAY_POLL_MS >= deadline) {
        console.log(`ℹ️ [CallbackReplay] Nothing to replay for ${stateKey}`);
        return null;
      }
      await new Promise((resolve) => setTimeout(resolve, REPLAY_POLL_MS));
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
   * @param {{ cached?: boolean }} [options] - `cached: true` accepts an answer
   *   up to a minute old: only for the calls that go to the account's host.
   * @returns {Promise<{ userDid: string|null, error: string|null, expiresAt?: number, dataDeleted?: true, canDelete?: boolean }>}
   *   - userDid set  → token is valid; from the table, `canDelete` says whether
   *     sql/028 has been run, so whether /account/delete can do its part
   *   - userDid null + error null → token not found / expired (definitive)
   *   - userDid null + dataDeleted → the person deleted this account's data
   *     (sql/028); only /oauth/session and /account/delete look at it
   *   - userDid null + error set  → transient failure, caller should retry
   */
  async validateWithDetails(token, { cached: fromCache = false } = {}) {
    // Serve token -> DID from the per-instance cache when fresh, skipping the
    // frontend_sessions read on warm instances.
    const cached = fromCache ? tokenDidCache.get(token) : null;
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
          .select('*') // data_deleted is sql/028's: named, a server without it would answer nobody
          .eq('token', token)
          .single();

        if (error) {
          if (error.code === 'PGRST116') {
            console.log(`ℹ️ [FrontendSessionStore] Token not found (definitive)`);
            tokenDidCache.delete(token);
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

        const expiresAt = new Date(data.expires_at).getTime();
        if (data.data_deleted || !data.user_did) {
          console.log(`ℹ️ [FrontendSessionStore] Token of an account whose data was deleted`);
          tokenDidCache.delete(token);
          return { userDid: null, error: null, dataDeleted: true, expiresAt };
        }

        console.log(`✅ [FrontendSessionStore] Token valid for: ${data.user_did}`);
        tokenDidCache.set(token, { userDid: data.user_did, expiresAt });
        return { userDid: data.user_did, error: null, expiresAt, canDelete: Object.hasOwn(data, 'data_deleted') };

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
   * @param {{ cached?: boolean }} [options]
   * @returns {Promise<string|null>}
   */
  async validate(token, options) {
    const result = await this.validateWithDetails(token, options);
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
 * Left to itself the library takes it for every read of the tokens too;
 * lib/refresh-lock.js keeps it to refreshes and sign-outs.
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
const callbackReplayStore = new CallbackReplayStore(stateStore);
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
  callbackReplayStore,
  REPLAY_TTL_MS,
  REPLAY_WAIT_MS,
  REPLAY_POLL_MS,
  frontendSessionStore,
  requestLock: (key, fn) => memoryLock.lock(key, () => distributedLock.lock(key, fn)),
  // Also export classes for testing
  SupabaseSessionStore,
  SupabaseStateStore,
  CallbackReplayStore,
  FrontendSessionStore,
  MemoryLock,
  SupabaseLock
};
