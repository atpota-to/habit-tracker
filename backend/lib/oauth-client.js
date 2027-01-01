/**
 * OAuth Client for ATProto Authentication using official @atproto/oauth-client-node
 * Handles the confidential-client OAuth flow for the tracker BFF backend.
 */

const { NodeOAuthClient } = require('@atproto/oauth-client-node');
const { JoseKey } = require('@atproto/jwk-jose');
const { AtprotoDohHandleResolver } = require('@atproto-labs/handle-resolver');
const config = require('./config');
const { ownHostFetch, publicFetch } = require('./hosts');
// Supabase-based storage for OAuth sessions, state, and the cross-instance lock.
const { sessionStore, stateStore, requestLock } = require('./oauth-storage');
const { afterAnyRefresh, lockOnlyToRefresh } = require('./refresh-lock');
const { TtlCache } = require('./ttl-cache');

// Per-instance cache of DID -> restored OAuthSession, which saves a warm
// instance client.restore(): a read of oauth_sessions and of the metadata of
// the account's server. It holds the account's key and its server, never its
// tokens: those the library asks the store for at every call it makes to the
// host, with no lock unless they need refreshing (lib/refresh-lock.js).
// Self-healing: a session from before a new sign-in has the wrong key, which
// surfaces as "Invalid token" on the XRPC call, and callers re-restore with
// { fresh: true }. Short, env-tunable TTL.
const OAUTH_SESSION_CACHE_TTL_MS = parseInt(process.env.OAUTH_SESSION_CACHE_TTL_MS, 10) || 60000;
const oauthSessionCache = new TtlCache({ ttlMs: OAUTH_SESSION_CACHE_TTL_MS, max: 2000 });
// Per-instance cache of DID -> the scope its OAuth session was granted. A grant
// only changes at a sign-in (callback) or sign-out, which clear it here; other
// instances catch up within the TTL, and a stale "allowed" only lets a write
// reach the PDS, which checks the real token anyway.
const grantedScopeCache = new TtlCache({ ttlMs: OAUTH_SESSION_CACHE_TTL_MS, max: 2000 });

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

/** A host's address as a browser can ask it, from a token's `aud`: an https origin, or null. */
function webOrigin(address) {
  try {
    const url = new URL(address);
    return url.protocol === 'https:' && !url.username && !url.password ? url.origin : null;
  } catch {
    return null;
  }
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
      this.handleResolver = handleResolver;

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
      this.client = lockOnlyToRefresh(new NodeOAuthClient({
        clientMetadata: metadata,
        keyset,
        stateStore,
        sessionStore,
        requestLock,
        handleResolver,
        // The account's host, and the server it names to sign in at.
        fetch: ownHostFetch,
      }));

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
      dohEndpoint: 'https://dns.google/resolve',
      // It asks the handle's own domain too.
      fetch: publicFetch,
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
        // Every word of a request's scope must appear in the PUBLISHED client
        // metadata's scope (api/client-metadata.js) or the AS rejects it with
        // invalid_scope. Default to the base scope (lib/scopes.js).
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
      const wrapped = new Error(`Failed to initiate OAuth flow: ${error.message}`);
      // The account's server refused a scope word: the published metadata it
      // holds doesn't name it yet (a collection registered moments ago).
      wrapped.undeclaredScope = /not declared in the client metadata/i.test(error.message || '');
      // It answered the request with an error of any kind: that, or a
      // permission set it couldn't look up. Asking again in fewer or plainer
      // words may pass (lib/scopes.js#askInTurn).
      wrapped.refused = wrapped.undeclaredScope || typeof error.error === 'string';
      wrapped.cause = error;
      throw wrapped;
    }
  }

  /**
   * The prompt values the account's authorization server says it supports
   * (`prompt_values_supported` in its metadata), [] when it names none.
   * Resolved the way authorize() resolves it, and the library caches the
   * metadata, so the authorize that follows fetches nothing again. Throws
   * when the account or its server can't be resolved (the sign-in would
   * fail there anyway).
   */
  async promptValuesFor(handle) {
    const client = await this.ensureInitialized();
    const { metadata } = await client.oauthResolver.resolve(handle);
    const values = metadata && metadata.prompt_values_supported;
    return Array.isArray(values) ? values.filter((v) => typeof v === 'string') : [];
  }

  /**
   * Handle OAuth callback
   */
  async handleCallback(params) {
    const client = await this.ensureInitialized();

    try {
      // The one place that may make an account's OAuth row (lib/oauth-storage.js).
      // The library gives back the sign-in before this one on its way: once any
      // refresh of it has ended, or that would be stored over this one.
      const { session, state } = await afterAnyRefresh(() => sessionStore.whileSigningIn(() => client.callback(params)));

      // The session held from the sign-in before has another key: the host
      // would refuse every call made with it.
      this.evictSession(session.did);
      console.log(`✅ User authenticated: ${session.did}`);

      return {
        userDID: session.did,
        session,
        state
      };
    } catch (error) {
      // The message only: the library's error also carries the callback's
      // params (the authorization code among them).
      console.error('❌ OAuth callback error:', error && error.message);
      const wrapped = new Error(`Authentication failed: ${error.message}`);
      // Keep the sign-in's own state (ours, as JSON) when the library could
      // read it: an OAuthCallbackError carries it as `state` once the state
      // row was found, so a denied or failed native sign-in can be sent
      // back to the app rather than to the web (api/oauth/callback.js).
      wrapped.appState = error && typeof error.state === 'string' ? error.state : null;
      throw wrapped;
    }
  }

  /**
   * Restore user session by DID
   */
  async restoreSession(userDID, { fresh = false } = {}) {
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
      return null;
    }
  }

  /** Evict a DID's cached OAuth session (after a terminal "Invalid token" or logout). */
  evictSession(userDID) {
    oauthSessionCache.delete(userDID);
    grantedScopeCache.delete(userDID);
  }

  /**
   * The scope string a DID's OAuth session was granted (from the stored token
   * set, no refresh), or null when it can't be read. Pass the session when the
   * caller already restored it.
   */
  async grantedScope(userDID, session = null) {
    return grantedScopeCache.get(userDID) || (await this.signInOf(userDID, session)).scope;
  }

  /**
   * What a DID's stored tokens say of its sign-in (no refresh), for
   * /oauth/session: `scope`, what was granted; `issuer`, the server that
   * issued them, whose page deletes the whole account
   * (docs/design/account-deletion.md §12); `pds`, the address every write goes
   * to (their `aud`). Each is null when it can't be read, or for `pds` when a
   * browser couldn't ask it. Never the tokens.
   *
   * Read from the store at every call, never kept: the app reads the account's
   * records at `pds`, and the address from before it moved would answer with
   * an old copy of them.
   */
  async signInOf(userDID, session = null) {
    let info = null;
    try {
      const s = session || (await this.restoreSession(userDID));
      if (s && typeof s.getTokenInfo === 'function') info = await s.getTokenInfo(false);
    } catch (error) {
      console.warn(`⚠️ [OAuth Client] Can't read the stored sign-in of ${userDID}:`, error.message);
    }
    if (typeof info?.scope === 'string' && info.scope) grantedScopeCache.set(userDID, info.scope);
    return {
      scope: grantedScopeCache.get(userDID) || null,
      issuer: typeof info?.iss === 'string' ? info.iss : null,
      pds: webOrigin(info?.aud),
    };
  }

  /** Forget a DID's cached grant (a new sign-in replaced it). */
  forgetGrant(userDID) {
    grantedScopeCache.delete(userDID);
  }

  /**
   * The DID a handle (or DID) names, or null. Used to look up the outside
   * collections an account connected before it signs in again.
   */
  async resolveDid(identity) {
    const id = String(identity || '').trim().replace(/^@/, '');
    if (!id) return null;
    if (id.startsWith('did:')) return id;
    try {
      await this.ensureInitialized();
      return (await this.handleResolver.resolve(id.toLowerCase())) || null;
    } catch {
      return null;
    }
  }

  /**
   * Revoke user session
   * This properly revokes the OAuth tokens with the PDS so the user
   * will need to re-authorize on next login (important for scope changes)
   */
  async revokeSession(userDID) {
    const client = await this.ensureInitialized();
    this.evictSession(userDID);

    try {
      // What is given back is what is there once any refresh has ended.
      await afterAnyRefresh(async () => {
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
      });

      console.log(`🗑️ Session revoked for user: ${userDID}`);
      return true;
    } catch (error) {
      console.error(`❌ Failed to revoke session for ${userDID}:`, error);
      return false;
    }
  }

  /**
   * Revoke an account's tokens at its host with what is stored, no refresh
   * (one could put a new token out just before the row goes), but after one
   * that is already under way (lib/refresh-lock.js). Best effort, and
   * nobody is told whether it worked: the library swallows the host's answer.
   * Never throws, and never takes longer than `timeoutMs`; the row itself is
   * the caller's to delete (sql/028).
   */
  async endTokens(userDID, { timeoutMs = 5000 } = {}) {
    this.evictSession(userDID);
    let timer;
    const late = new Promise((resolve) => { timer = setTimeout(resolve, timeoutMs); });
    const revoke = afterAnyRefresh(async () => {
      const client = await this.ensureInitialized();
      const session = await client.restore(userDID, false);
      await session.signOut();
    }).catch((error) => {
      console.warn('⚠️ [OAuth] Tokens not revoked at the host:', error && error.message);
    });
    await Promise.race([revoke, late]);
    clearTimeout(timer);
    this.evictSession(userDID);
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
