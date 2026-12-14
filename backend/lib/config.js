/**
 * Configuration management for the tracker BFF backend.
 *
 * This is a stripped-down adaptation of anisota-cocoon's config: only the
 * OAuth + Supabase essentials remain (no harvest / AI gateway / Stripe /
 * record-signing / scheduled-post config). Scopes are granular: lib/scopes.js.
 */

// ─── OAuth scope ────────────────────────────────────────────────────────────
// Granular atproto permissions (lib/scopes.js): every sign-in asks for write
// access to the app's own `to.atpota.tracker.*` collections, image uploads and
// creating Bluesky posts, nothing more. Any other app's collection (a lexicon
// a tracker writes to) is asked for later, when it's needed, by a second
// sign-in (api/oauth/step-up.js). The client metadata declares the
// union (base + integrations + registered collections), since an
// authorization server only accepts a scope the metadata names word for word.
const scopes = require('./scopes');

// ─── atproto Spaces scope (opt-in) ──────────────────────────────────────────
// Permissioned data lives outside the base scope (lib/scopes.js): reading or writing a
// space needs an explicit `space:` grant naming the space type. Two are needed —
// the user's own private space, and group spaces under ANY authority (a group
// you were invited to is anchored on its creator's DID, not yours). `manage=*`
// is what lets the app create and administer them via com.atproto.simplespace.
//
// This is NOT on by default, and that is deliberate. An authorization server
// that doesn't know the `space:` syntax can reject the whole authorize request,
// which would take sign-in down for every user — and today most PDSes don't
// serve Spaces at all, so the grant would buy nothing. Turn it on (ENABLE_SPACES
// = 'true') only against a PDS running the Spaces alpha. See docs/SPACES.md.
const SPACE_SCOPES = [
  'space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete',
  'space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete',
].join(' ');

const SPACES_ENABLED = process.env.ENABLE_SPACES === 'true';

// The opt-in tokens every sign-in adds to the base: the `space:` grants.
const EXTRA_SCOPE_TOKENS = SPACES_ENABLED ? SPACE_SCOPES.split(' ') : [];

// The base scope: what an ordinary sign-in asks for.
const OAUTH_SCOPE = scopes.baseScopeTokens({ extraTokens: EXTRA_SCOPE_TOKENS }).join(' ');

// Env URLs are easy to paste without a scheme (e.g. "example.com/x"). OAuth
// requires ABSOLUTE https URLs for client_id / redirect_uri / client_uri /
// jwks_uri — a missing scheme makes @atproto/oauth-client reject the client
// metadata. Default a scheme-less value to https:// so the backend is forgiving.
function withHttps(u) {
  if (!u) return u;
  const s = String(u).trim();
  return /^https?:\/\//i.test(s) ? s : `https://${s}`;
}

class Config {
  constructor() {
    this.nodeEnv = process.env.NODE_ENV || 'development';
    this.vercelUrl = process.env.VERCEL_URL || 'localhost:3000';
    this.frontendUrl = process.env.FRONTEND_URL || 'http://localhost:5173';
    this.userAgent = process.env.USER_AGENT || 'tracker-backend/1.0.0';
    // atproto Spaces: alpha, opt-in. Gates the `space:` OAuth grant above and
    // is reported to the frontend by /oauth/session so the UI can show the
    // Spaces surfaces only where they can actually work.
    this.spacesEnabled = SPACES_ENABLED;

    // OAuth configuration (default a missing scheme to https://)
    this.oauthClientId = process.env.OAUTH_CLIENT_ID
      ? withHttps(process.env.OAUTH_CLIENT_ID)
      : `https://${this.vercelUrl}/oauth-client-metadata.json`;
    this.oauthRedirectUri = process.env.OAUTH_REDIRECT_URI
      ? withHttps(process.env.OAUTH_REDIRECT_URI)
      : `https://${this.vercelUrl}/oauth/callback`;

    // OAuth private keys for JWT signing (private_key_jwt client auth)
    this.oauthPrivateKeys = this.loadOAuthPrivateKeys();

    // Supabase configuration
    this.supabaseUrl = process.env.SUPABASE_URL;
    // The secret key (sb_secret_...) in SUPABASE_SECRET_KEY; the legacy
    // service_role JWT in SUPABASE_SERVICE_KEY still works until it is removed.
    this.supabaseServiceKey = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_KEY;

    // Validate configuration
    this.validate();
  }

  requireEnv(name) {
    const value = process.env[name];
    if (!value) {
      throw new Error(`Required environment variable ${name} is not set`);
    }
    return value;
  }

  validate() {
    console.log('✅ Configuration validated successfully');
    console.log(`🔗 Frontend URL: ${this.frontendUrl}`);
    console.log(`🌐 Vercel URL: ${this.vercelUrl}`);
    console.log(`🔧 Environment: ${this.nodeEnv}`);
    console.log(`🛰️  atproto Spaces: ${this.spacesEnabled ? 'enabled (alpha)' : 'disabled'}`);

    // Warn if Supabase is not configured
    if (!this.supabaseUrl || !this.supabaseServiceKey) {
      console.warn('⚠️ Supabase not configured. OAuth session storage will be unavailable.');
    } else {
      console.log('✅ Supabase configured');
    }
  }

  get baseUrl() {
    // One canonical origin for every published OAuth URL (client_uri, jwks_uri).
    // Priority: explicit BASE_URL -> origin of an explicit OAUTH_CLIENT_ID ->
    // the Vercel deployment URL. Deriving from OAUTH_CLIENT_ID makes "I set
    // OAUTH_CLIENT_ID but forgot BASE_URL" still consistent, instead of pinning
    // client_uri/jwks_uri to the per-deploy VERCEL_URL host (which changes every
    // deploy and won't match client_id).
    const customBaseUrl = process.env.BASE_URL;
    if (customBaseUrl) {
      return withHttps(customBaseUrl.trim().replace(/\/+$/, ''));
    }

    if (process.env.OAUTH_CLIENT_ID) {
      try {
        return new URL(withHttps(process.env.OAUTH_CLIENT_ID)).origin;
      } catch {
        // fall through to the VERCEL_URL default
      }
    }

    return this.nodeEnv === 'development'
      ? `http://${this.vercelUrl}`
      : `https://${this.vercelUrl}`;
  }

  /**
   * The frontend's legal pages (src/constants/legal.js), which an account's
   * host may link at sign-in: policy_uri and tos_uri. Only for an https
   * frontend on a public host, the one kind @atproto/oauth-types accepts
   * besides loopback; a local or malformed FRONTEND_URL leaves both out
   * rather than make the metadata invalid.
   */
  get legalUris() {
    try {
      const { origin, protocol, hostname } = new URL(withHttps(this.frontendUrl));
      if (protocol !== 'https:' || !hostname.includes('.') || hostname.endsWith('.local')) return {};
      return { policy_uri: `${origin}/privacy`, tos_uri: `${origin}/terms` };
    } catch {
      return {};
    }
  }

  get isDevelopment() {
    return this.nodeEnv === 'development';
  }

  get isProduction() {
    return this.nodeEnv === 'production';
  }

  loadOAuthPrivateKeys() {
    const keys = [];

    // Load up to 3 private keys from environment
    for (let i = 1; i <= 3; i++) {
      const keyEnvVar = `OAUTH_PRIVATE_KEY_${i}`;
      const keyValue = process.env[keyEnvVar];

      if (keyValue) {
        try {
          const jwk = JSON.parse(keyValue);
          keys.push({
            ...jwk,
            kid: jwk.kid || `key${i}`
          });
        } catch (error) {
          console.warn(`⚠️ Invalid JWK format in ${keyEnvVar}:`, error.message);
        }
      }
    }

    // If no keys provided, create a warning (development mode)
    if (keys.length === 0 && this.isDevelopment) {
      console.warn('⚠️ No OAuth private keys configured. Using development mode without JWT signing.');
      console.warn('   For production, set OAUTH_PRIVATE_KEY_1 environment variable.');
      console.warn('   Generate one with: npm run keys');
    } else if (keys.length === 0 && this.isProduction) {
      throw new Error('At least one OAuth private key (OAUTH_PRIVATE_KEY_1) is required for production');
    }

    return keys;
  }

  /**
   * Get list of allowed frontend URLs for OAuth redirects
   */
  get allowedFrontendUrls() {
    return [this.frontendUrl].filter(Boolean);
  }

  /**
   * Check if a URL is an allowed frontend
   * @param {string} url - URL to check
   * @returns {boolean}
   */
  isAllowedFrontend(url) {
    if (!url) return false;
    try {
      const parsed = new URL(url);
      const origin = parsed.origin;
      return this.allowedFrontendUrls.some(allowed => {
        const allowedOrigin = new URL(allowed).origin;
        return origin === allowedOrigin;
      });
    } catch {
      return false;
    }
  }

  get clientMetadata() {
    return this.clientMetadataWith([]);
  }

  /**
   * The client metadata, declaring `registered` outside collections (from
   * lib/scope-registry.js) on top of the base scope and the integrations.
   * The OAuth client itself is built with `clientMetadata` (no registered
   * ones): it never checks a request against its own copy, only the
   * authorization server checks against the published one.
   */
  clientMetadataWith(registered = []) {
    const hasPrivateKeys = this.oauthPrivateKeys.length > 0;
    const metadata = {
      client_id: this.oauthClientId,
      // The name an account's host may show at sign-in. It must follow
      // decision D-14 (the app's name, still deferred): the frontend's one
      // constant is src/constants/app.js#APP_NAME, which this separate Vercel
      // project can't import, so name the app here too (spec §10.7).
      client_name: 'tracker',
      client_uri: this.baseUrl,
      ...this.legalUris,
      redirect_uris: [this.oauthRedirectUri],
      grant_types: ['authorization_code', 'refresh_token'],
      scope: scopes.declaredScope({ registered, extraTokens: EXTRA_SCOPE_TOKENS }),
      response_types: ['code'],
      application_type: 'web',
      token_endpoint_auth_method: hasPrivateKeys ? 'private_key_jwt' : 'none',
      dpop_bound_access_tokens: true,
    };

    // Only include these fields when using private_key_jwt auth
    if (hasPrivateKeys) {
      // ES256 is required by @atproto/oauth-client-node v0.3+
      metadata.token_endpoint_auth_signing_alg = 'ES256';
      metadata.jwks_uri = `${this.baseUrl}/jwks.json`;
    }

    return metadata;
  }
}

// Export singleton instance
const config = new Config();
module.exports = config;
module.exports.OAUTH_SCOPE = OAUTH_SCOPE;
module.exports.EXTRA_SCOPE_TOKENS = EXTRA_SCOPE_TOKENS;
module.exports.SPACES_ENABLED = SPACES_ENABLED;
