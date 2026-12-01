/**
 * Configuration management for the tracker BFF backend.
 *
 * This is a stripped-down adaptation of anisota-cocoon's config: only the
 * OAuth + Supabase essentials remain (no harvest / AI gateway / Stripe /
 * record-signing / scheduled-post config, and no granular-scope rollout).
 */

// ─── OAuth scope ────────────────────────────────────────────────────────────
// A single scope value is used for BOTH the client metadata declaration (the
// union the AS validates requests against) and the default scope requested at
// login. `atproto` is required; `transition:generic` grants legacy-style broad
// access that covers reads/writes to the user's own collections — broad enough
// to work everywhere while the lexicons are still being finalized. Tighten to
// granular `repo:<nsid> ... blob:*/*` scopes before launch.
const BASE_OAUTH_SCOPE = 'atproto transition:generic';

// ─── atproto Spaces scope (opt-in) ──────────────────────────────────────────
// Permissioned data lives outside `transition:generic`: reading or writing a
// space needs an explicit `space:` grant naming the space type. Two are needed:
// the user's own private space (`authority` defaults to `self`), and group
// spaces under ANY authority (a friends group is anchored on its creator's DID,
// an Atmosphere Group's on the group's). `manage=` is what lets the app create,
// update and delete them (com.atproto.space.createSpace and friends, and a
// memberspace's member list, which `manage=update` covers).
//
// This is NOT on by default, and that is deliberate. An authorization server
// that doesn't know the `space:` syntax can reject the whole authorize request,
// which would take sign-in down for every user, and many PDSes don't serve
// Spaces yet, so the grant would buy nothing. Turn it on (ENABLE_SPACES =
// 'true') only against a PDS running the Spaces beta. See docs/SPACES.md.
const SPACE_SCOPES = [
  'space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete',
  'space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete',
].join(' ');

const SPACES_ENABLED = process.env.ENABLE_SPACES === 'true';

// ─── Atmosphere Groups (opt-in, on top of Spaces) ───────────────────────────
// An Atmosphere Group (atmospheregroups.org, the org.atgrp.* lexicons) is an
// account of its own on a group host, with permissioned spaces under it. A
// person needs two kinds of grant to take part:
//
//  1. From their OWN PDS, what the spec's `org.atgrp.authParticipate`
//     permission set holds, spelled out scope by scope rather than as
//     `include:org.atgrp.authParticipate`, since a PDS that can't read that
//     set's lexicon would refuse the include (group-host's join example says
//     as much): read any group's meta space, write their own confirmation in
//     any group's members space (which also gives `read` there, so they can
//     see the roster), make and read their own inbox (where groups write
//     invites), and call the group methods a person calls about their own
//     place in a group. `transition:generic` already covers rpc in practice;
//     the rpc: scopes say so explicitly.
//
//  2. From the GROUP's host, a session for the group account, asked of the
//     person who manages it (per-person sessions: the host narrows it to their
//     roles). That's GROUP_SESSION_SCOPE below, requested only in the group
//     sign-in, but declared in the client metadata too, since a group host
//     takes only scopes the metadata declares.
//
// Off unless ENABLE_GROUPS = 'true' AND Spaces are on. The same reasoning as
// ENABLE_SPACES applies: an authorization server that can't parse a scope may
// refuse the whole sign-in. See docs/GROUPS.md.
const GROUPS_ENABLED = SPACES_ENABLED && process.env.ENABLE_GROUPS === 'true';

const PARTICIPATE_SCOPES = [
  'space:org.atgrp.meta?authority=*&skey=self&action=read',
  'space:org.atgrp.members?authority=*&skey=self&collection=org.atgrp.confirmation',
  'space:org.atgrp.inbox?skey=self&action=read&manage=create',
  'rpc:org.atgrp.requestJoin?aud=*',
  'rpc:org.atgrp.cancelJoinRequest?aud=*',
  'rpc:org.atgrp.leaveGroup?aud=*',
  'rpc:org.atgrp.internal.createGroup?aud=*',
  'rpc:org.atgrp.internal.getJoinRequest?aud=*',
].join(' ');

// As the group: the spec's admin set (about, config, roles, memberships,
// invites, join requests, the meta and members policies; the host keeps only
// what the approving person's roles allow), managing the app's tracker space
// under the group (read and manage only: members write there as themselves),
// and image uploads for the group's picture.
const GROUP_SESSION_SCOPE = [
  'atproto',
  'include:org.atgrp.authManageAdmin',
  'space:to.atpota.tracker.group?action=read&manage=create&manage=update&manage=delete',
  // The group's declaration in its public repo, so Find a group lists it (spec §8).
  'repo:org.atgrp.declaration',
  'blob:image/*',
].join(' ');

const OAUTH_SCOPE = [
  BASE_OAUTH_SCOPE,
  SPACES_ENABLED ? SPACE_SCOPES : '',
  GROUPS_ENABLED ? PARTICIPATE_SCOPES : '',
].filter(Boolean).join(' ');

// Every scope the app may ask any server for: the union the client metadata
// declares. A sign-in asks for OAUTH_SCOPE; a group sign-in for
// GROUP_SESSION_SCOPE.
const DECLARED_SCOPE = GROUPS_ENABLED
  ? [...new Set(`${OAUTH_SCOPE} ${GROUP_SESSION_SCOPE}`.split(' '))].join(' ')
  : OAUTH_SCOPE;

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
    // atproto Spaces: beta, opt-in. Gates the `space:` OAuth grant above and
    // is reported to the frontend by /oauth/session so the UI can show the
    // Spaces surfaces only where they can actually work.
    this.spacesEnabled = SPACES_ENABLED;
    // Atmosphere Groups: beta, opt-in, needs Spaces. GROUP_HOST_URL names the
    // group host New group starts groups on (e.g. your own deploy of
    // bluesky-social/group-host); without it, groups on any host can still be
    // joined and run, but the app starts none.
    this.groupsEnabled = GROUPS_ENABLED;
    this.groupHostUrl = GROUPS_ENABLED && process.env.GROUP_HOST_URL
      ? withHttps(process.env.GROUP_HOST_URL).replace(/\/+$/, '')
      : null;

    // OAuth configuration (default a missing scheme to https://)
    this.oauthClientId = process.env.OAUTH_CLIENT_ID
      ? withHttps(process.env.OAUTH_CLIENT_ID)
      : `https://${this.vercelUrl}/oauth-client-metadata.json`;
    this.oauthRedirectUri = process.env.OAUTH_REDIRECT_URI
      ? withHttps(process.env.OAUTH_REDIRECT_URI)
      : `https://${this.vercelUrl}/oauth/callback`;
    // Where a group host sends someone back after they sign the app in as a
    // group (api/groups/[action].js). Beside the main callback by default.
    this.groupRedirectUri = process.env.OAUTH_GROUP_REDIRECT_URI
      ? withHttps(process.env.OAUTH_GROUP_REDIRECT_URI)
      : new URL('/groups/callback', this.oauthRedirectUri).toString();

    // OAuth private keys for JWT signing (private_key_jwt client auth)
    this.oauthPrivateKeys = this.loadOAuthPrivateKeys();

    // Supabase configuration
    this.supabaseUrl = process.env.SUPABASE_URL;
    this.supabaseServiceKey = process.env.SUPABASE_SERVICE_KEY;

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
    console.log(`🛰️  atproto Spaces: ${this.spacesEnabled ? 'enabled (beta)' : 'disabled'}`);
    console.log(`👥 Atmosphere Groups: ${this.groupsEnabled ? `enabled (beta)${this.groupHostUrl ? `, new groups on ${this.groupHostUrl}` : ', joining only'}` : 'disabled'}`);
    if (process.env.ENABLE_GROUPS === 'true' && !this.spacesEnabled) {
      console.warn('⚠️ ENABLE_GROUPS needs ENABLE_SPACES: groups stay off.');
    }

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
    const hasPrivateKeys = this.oauthPrivateKeys.length > 0;
    const metadata = {
      client_id: this.oauthClientId,
      // The name an account's host may show at sign-in. It must follow
      // decision D-14 (the app's name, still deferred): the frontend's one
      // constant is src/constants/app.js#APP_NAME, which this separate Vercel
      // project can't import, so name the app here too (spec §10.7).
      client_name: 'tracker',
      client_uri: this.baseUrl,
      redirect_uris: this.groupsEnabled ? [this.oauthRedirectUri, this.groupRedirectUri] : [this.oauthRedirectUri],
      grant_types: ['authorization_code', 'refresh_token'],
      scope: DECLARED_SCOPE,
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
module.exports.GROUP_SESSION_SCOPE = GROUP_SESSION_SCOPE;
module.exports.DECLARED_SCOPE = DECLARED_SCOPE;
module.exports.SPACES_ENABLED = SPACES_ENABLED;
module.exports.GROUPS_ENABLED = GROUPS_ENABLED;
