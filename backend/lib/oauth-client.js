/**
 * OAuth Client for ATProto Authentication using official @atproto/oauth-client-node
 * Handles the confidential-client OAuth flow for the tracker BFF backend.
 */

const { NodeOAuthClient, isExpectedSessionError } = require('@atproto/oauth-client-node');
const { JoseKey } = require('@atproto/jwk-jose');
const { AtprotoDohHandleResolver } = require('@atproto-labs/handle-resolver');
const config = require('./config');
// Supabase-based storage for OAuth sessions, state, and the cross-instance lock.
const { sessionStore, stateStore, requestLock } = require('./oauth-storage');
const { TtlCache } = require('./ttl-cache');

// Per-instance cache of DID -> restored OAuthSession. Reusing a still-valid
// session on a warm instance lets callers skip client.restore(), which reads
// oauth_sessions. A restore takes the cross-instance refresh lock only for a
// refresh, a read within 60 s of the token's expiry, or a read while another
// instance holds the lock (oauth-storage.js#requestLock).
// Self-healing: a stale cached token surfaces as "Invalid token" on the XRPC
// call, and callers re-restore with { fresh: true }. Short, env-tunable TTL.
const OAUTH_SESSION_CACHE_TTL_MS = parseInt(process.env.OAUTH_SESSION_CACHE_TTL_MS, 10) || 60000;
const oauthSessionCache = new TtlCache({ ttlMs: OAUTH_SESSION_CACHE_TTL_MS, max: 2000 });

// Private JWK parameters that must NEVER appear in a published (public) JWKS.
// Covers EC/RSA private components and the symmetric secret. See getJWKS().
const PRIVATE_JWK_PARAMS = ['d', 'p', 'q', 'dp', 'dq', 'qi', 'k', 'oth'];

/**
 * Return a deep copy of a JWKS with every private-key parameter stripped from
 * each key (and any key value left undefined removed), so it is safe to publish.
 */
function sanitizeJwks(jwks) {
  const keys = (jwks?.keys || []).map((key) => {
    const pub = {};
    for (const [param, value] of Object.entries(key)) {
      if (PRIVATE_JWK_PARAMS.includes(param)) continue; // drop private material
      if (value === undefined) continue;                 // drop empty placeholders
      pub[param] = value;
    }
    return pub;
  });
  return { keys };
}

// An HTTP status that says "not now" rather than "no".
const isTransientStatus = (status) => Number.isInteger(status) && (status >= 500 || status === 408 || status === 429);

/**
 * Pure: is a failed restore one that says nothing about the grant, so worth
 * trying again rather than asking the person to sign in? A timeout, or the
 * network or the authorization server failing with a 5xx, 408 or 429 while
 * the session was refreshed (FetchRequestError, FetchResponseError and
 * OAuthResponseError carry the status), looked for down the error's causes.
 * The library's own session errors (isExpectedSessionError: no stored
 * session, a refresh the server refused, a revoked or invalid token) and any
 * other definite answer are not: those still read as no session.
 */
function isTransientRestoreError(err) {
  if (!err || isExpectedSessionError(err)) return false;
  for (let e = err, depth = 0; e && typeof e === 'object' && depth < 5; e = e.cause, depth++) {
    if (e.name === 'AbortError' || e.name === 'TimeoutError') return true;
    if (isTransientStatus(e.statusCode)) return true; // @atproto-labs/fetch's FetchError
    if (e.response && isTransientStatus(e.status)) return true; // OAuthResponseError
  }
  return false;
}

class OAuthClientWrapper {
  constructor() {
    this.client = null;
    this.initError = null;
    // CRITICAL: never let initialize()'s rejection become an *unhandled* promise
    // rejection. On a serverless cold start an unhandled rejection crashes the
    // whole function process before any response is flushed — turning a simple
    // config error (e.g. invalid client metadata) into an opaque infinite hang
    // with no logs and no status code. Capture the failure here; the sync
    // getClientMetadata()/config path keeps working, and ensureInitialized()
    // re-throws it per request so callers return a clean, debuggable error.
    this.initPromise = this.initialize().catch((err) => {
      this.initError = err;
      this.client = null;
      return null;
    });
  }

  async initialize() {
    try {
      console.log('🔄 [OAuth Client] Starting initialization...');

      // Prepare keyset from configuration
      console.log('🔑 [OAuth Client] Preparing keyset...');
      const keyset = await this.prepareKeyset();
      console.log(`🔑 [OAuth Client] Keyset prepared with ${keyset ? 'keys' : 'no keys'}`);

      // Create a custom handle resolver with HTTP fallback
      console.log('🔍 [OAuth Client] Setting up handle resolver with fallback...');
      const handleResolver = this.createHandleResolverWithFallback();

      // Log client metadata
      const metadata = config.clientMetadata;
      console.log('📋 [OAuth Client] Client metadata:', {
        client_id: metadata.client_id,
        client_uri: metadata.client_uri,
        redirect_uris: metadata.redirect_uris,
        token_endpoint_auth_method: metadata.token_endpoint_auth_method
      });

      // Initialize the NodeOAuthClient with custom handle resolver
      console.log('🏗️ [OAuth Client] Creating NodeOAuthClient...');
      this.client = new NodeOAuthClient({
        clientMetadata: metadata,
        keyset,
        stateStore,
        sessionStore,
        requestLock,
        handleResolver,
      });

      // Listen for session events
      this.setupEventListeners();

      console.log('✅ [OAuth Client] OAuth client initialized successfully');
      return this.client;
    } catch (error) {
      console.error('❌ [OAuth Client] Failed to initialize OAuth client:', error);
      console.error('❌ [OAuth Client] Error stack:', error.stack);
      throw error;
    }
  }

  async prepareKeyset() {
    const keyset = [];

    // Convert JWK objects to JoseKey instances
    for (const jwk of config.oauthPrivateKeys) {
      try {
        const key = await JoseKey.fromImportable(jwk, jwk.kid);
        keyset.push(key);
      } catch (error) {
        console.warn(`⚠️ Failed to load key ${jwk.kid}:`, error.message);
      }
    }

    return keyset;
  }

  createHandleResolverWithFallback() {
    // Create the primary DNS over HTTPS resolver
    const dohResolver = new AtprotoDohHandleResolver({
      dohEndpoint: 'https://dns.google/resolve'
    });

    // Wrap it with HTTP fallback logic
    return {
      resolve: async (handle) => {
        console.log(`🔍 [Handle Resolver] Resolving handle: ${handle}`);

        try {
          // Try DNS over HTTPS first
          const did = await dohResolver.resolve(handle);
          if (did) {
            console.log(`✅ [Handle Resolver] DNS resolved ${handle} → ${did}`);
            return did;
          }
        } catch (dnsError) {
          console.warn(`⚠️ [Handle Resolver] DNS resolution failed for ${handle}:`, dnsError.message);
        }

        // Fallback to HTTP-based resolution via Bluesky public API
        try {
          console.log(`🔄 [Handle Resolver] Trying HTTP fallback for ${handle}`);
          const response = await fetch(
            `https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=${handle}`
          );

          if (!response.ok) {
            throw new Error(`HTTP ${response.status}`);
          }

          const data = await response.json();
          console.log(`✅ [Handle Resolver] HTTP fallback resolved ${handle} → ${data.did}`);
          return data.did;
        } catch (fallbackError) {
          console.error(`❌ [Handle Resolver] All resolution methods failed for ${handle}:`, fallbackError);
          throw new Error(`Failed to resolve identity: ${handle}`);
        }
      }
    };
  }

  setupEventListeners() {
    // The client only exposes addEventListener in some versions of
    // @atproto/oauth-client-node (it was dropped around 0.3.17). These listeners
    // are log-only and non-essential, so attach them defensively and skip
    // silently when the API isn't present — never let this break initialization.
    if (typeof this.client.addEventListener !== 'function') {
      console.log('ℹ️ [OAuth Client] Client has no addEventListener — skipping session event logging');
      return;
    }

    // Listen for session updates
    this.client.addEventListener('updated', (event) => {
      console.log(`🔄 Session updated for user: ${event.detail.did}`);
    });

    // Listen for session deletions
    this.client.addEventListener('deleted', (event) => {
      const { sub, cause } = event.detail;
      console.log(`🗑️ Session deleted for user ${sub}:`, cause?.message || 'Unknown reason');
    });
  }

  async ensureInitialized() {
    if (this.client) return this.client;
    await this.initPromise;
    if (this.client) return this.client;
    // Surface the real initialization failure (invalid client metadata, bad
    // keys, …) to the caller instead of returning null and hanging/NPE-ing
    // downstream. The api/oauth/* handlers catch this and return a 500 with the
    // message, so the actual misconfiguration is visible.
    throw this.initError || new Error('OAuth client failed to initialize');
  }

  /**
   * Generate OAuth login URL
   */
  async generateLoginUrl(handle, options = {}) {
    console.log(`🔐 [OAuth Client] Starting login URL generation for handle: ${handle}`);

    const client = await this.ensureInitialized();
    console.log(`✅ [OAuth Client] Client initialized successfully`);

    try {
      const authOptions = {
        ...options,
        // Add a random state if not provided
        state: options.state || Math.random().toString(36).substring(2),
        // Each request's scope must be a SUBSET of clientMetadata.scope (the
        // union) or the AS rejects it with invalid_scope. Default to the single
        // configured scope.
        scope: options.scope ?? config.OAUTH_SCOPE,
      };

      console.log(`📋 [OAuth Client] Auth options:`, authOptions);
      console.log(`🔍 [OAuth Client] Calling client.authorize...`);

      const authUrl = await client.authorize(handle, authOptions);

      console.log(`✅ [OAuth Client] Authorization URL generated`);
      console.log(`🔗 [OAuth Client] URL type: ${typeof authUrl}`);
      console.log(`🔗 [OAuth Client] URL value: ${authUrl}`);

      // Convert URL object to string if necessary
      const authUrlString = authUrl instanceof URL ? authUrl.toString() : authUrl;
      console.log(`🔗 [OAuth Client] Final URL string: ${authUrlString}`);

      return authUrlString;
    } catch (error) {
      console.error('❌ [OAuth Client] Failed to generate login URL:', error);
      console.error('❌ [OAuth Client] Error stack:', error.stack);
      // Keep the authorization server's own code (an OAuthResponseError's
      // `error`, e.g. invalid_scope from PAR): login.js falls back to the base
      // scope on it.
      const wrapped = new Error(`Failed to initiate OAuth flow: ${error.message}`, { cause: error });
      wrapped.oauthError = typeof error?.error === 'string' ? error.error : undefined;
      wrapped.oauthErrorDescription = typeof error?.errorDescription === 'string' ? error.errorDescription : undefined;
      throw wrapped;
    }
  }

  /**
   * Handle OAuth callback
   */
  async handleCallback(params) {
    const client = await this.ensureInitialized();

    try {
      const { session, state } = await client.callback(params);

      console.log(`✅ User authenticated: ${session.did}`);

      return {
        userDID: session.did,
        session,
        state
      };
    } catch (error) {
      console.error('❌ OAuth callback error:', error);
      // The library's OAuthCallbackError carries the app's own state (the
      // return address, the handle, whether spaces were asked for) whenever the
      // state was ours, an `?error=` from the authorization server included;
      // and a failed token exchange carries the server's code on its cause.
      // api/oauth/callback.js reads both.
      const wrapped = new Error(`Authentication failed: ${error.message}`, { cause: error });
      wrapped.state = typeof error?.state === 'string' ? error.state : null;
      const cause = error?.cause;
      wrapped.oauthError = typeof cause?.error === 'string' ? cause.error : undefined;
      wrapped.oauthErrorDescription = typeof cause?.errorDescription === 'string' ? cause.errorDescription : undefined;
      throw wrapped;
    }
  }

  /**
   * Restore user session by DID: the session, or null when there is none.
   * `strict` (lib/restore.js#restorerFor): a failure isTransientRestoreError
   * calls temporary is thrown instead of answered null, so the caller can say
   * "try again" rather than "sign in again". A client that failed to
   * initialize throws either way.
   */
  async restoreSession(userDID, { fresh = false, strict = false } = {}) {
    if (!fresh) {
      const cached = oauthSessionCache.get(userDID);
      if (cached) return cached;
    }

    const client = await this.ensureInitialized();

    try {
      const session = await client.restore(userDID);

      if (session) {
        oauthSessionCache.set(userDID, session);
        console.log(`🔄 Session restored for user: ${userDID}`);
        return session;
      } else {
        oauthSessionCache.delete(userDID);
        console.log(`⚠️ No session found for user: ${userDID}`);
        return null;
      }
    } catch (error) {
      oauthSessionCache.delete(userDID);
      console.error(`❌ Failed to restore session for ${userDID}:`, error);
      if (strict && isTransientRestoreError(error)) throw error;
      return null;
    }
  }

  /** Evict a DID's cached OAuth session (after a terminal "Invalid token" or logout). */
  evictSession(userDID) {
    oauthSessionCache.delete(userDID);
  }

  /**
   * Revoke user session
   * This properly revokes the OAuth tokens with the PDS so the user
   * will need to re-authorize on next login (important for scope changes)
   */
  async revokeSession(userDID) {
    const client = await this.ensureInitialized();
    oauthSessionCache.delete(userDID);

    try {
      // First, try to restore the session so we can call signOut on it
      // signOut() sends a token revocation request to the PDS
      const session = await client.restore(userDID);

      if (session) {
        try {
          // This sends the revocation request to the PDS
          await session.signOut();
          console.log(`✅ [OAuth] Session signed out (tokens revoked with PDS) for: ${userDID}`);
        } catch (signOutError) {
          console.warn(`⚠️ [OAuth] signOut failed, trying client.revoke:`, signOutError.message);
          // Fall back to client.revoke if signOut fails
          await client.revoke(userDID);
        }
      } else {
        // No session to restore, just try to revoke
        console.log(`⚠️ [OAuth] No session to restore for ${userDID}, calling client.revoke`);
        await client.revoke(userDID);
      }

      console.log(`🗑️ Session revoked for user: ${userDID}`);
      return true;
    } catch (error) {
      console.error(`❌ Failed to revoke session for ${userDID}:`, error);
      return false;
    }
  }

  /**
   * Get client metadata
   */
  getClientMetadata() {
    return config.clientMetadata;
  }

  /**
   * Get JWKS for the jwks.json endpoint.
   *
   * SECURITY: `client.jwks` is supposed to be the PUBLIC key set, but in the
   * installed @atproto/jwk version the public-JWK derivation can pass the private
   * `d` (and `k`) parameter through for keys imported via `JoseKey.fromImportable`
   * (it builds `{ ...jwk, d: undefined }`, which leaves `d` present rather than
   * removed). Publishing that would leak the signing private key. So we defensively
   * sanitize: drop every private-key parameter before serving. This is purely
   * additive safety over cocoon's `return client.jwks`.
   */
  async getJWKS() {
    const client = await this.ensureInitialized();
    return sanitizeJwks(client.jwks);
  }

  /**
   * Get session statistics
   */
  async getStats() {
    // Note: The official client doesn't expose internal statistics
    // We can only provide basic information
    return {
      clientInitialized: !!this.client,
      hasKeyset: config.oauthPrivateKeys.length > 0,
      keyCount: config.oauthPrivateKeys.length
    };
  }
}

// Export singleton instance
const oauthClient = new OAuthClientWrapper();

module.exports = oauthClient;
module.exports.isTransientRestoreError = isTransientRestoreError;
