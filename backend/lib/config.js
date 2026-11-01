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

// ─── atproto Spaces: the three space types (the October 29 2026 alpha) ───────
// A literal copy of lexicons/to.atpota.tracker.{personal,group,hostedGroup}.json
// (each declaration's `collections`), the way src/constants/spaces.js mirrors
// them for the frontend: this separate Vercel project can't import the app's
// files. backend/scripts/check-spaces.mjs asserts it against the lexicons, so a
// change to a declaration fails the check until this copy follows.
//
//   personal     skey `self`, a personalspace: only you read it.
//   group        skey a TID, a memberspace whose owner adds people (published
//                members). An invitee writes `membership/self` so their own PDS
//                lists the group (listSpaces lists the spaces you wrote into).
//   hostedGroup  skey `self`, made on an Open Social group host by a member
//                holding `space.create`; the host decides who reads it.
const NS = 'to.atpota.tracker';
const SPACE_TYPES = Object.freeze({
  personal: `${NS}.personal`,
  group: `${NS}.group`,
  hostedGroup: `${NS}.hostedGroup`,
});
const at = (name) => `${NS}.${name}`;
const TRACKER_SPACE_COLLECTIONS = ['number', 'time', 'list', 'dataset', 'game', 'project', 'entry', 'folder'].map(at);
const GROUP_SPACE_COLLECTIONS = [
  at('challenge'),
  at('challengeParticipant'),
  ...TRACKER_SPACE_COLLECTIONS,
  at('comment'),
];
const MEMBERSHIP_COLLECTION = at('membership');
const SPACE_COLLECTIONS = Object.freeze({
  [SPACE_TYPES.personal]: Object.freeze([...TRACKER_SPACE_COLLECTIONS]),
  [SPACE_TYPES.group]: Object.freeze([...GROUP_SPACE_COLLECTIONS, MEMBERSHIP_COLLECTION]),
  [SPACE_TYPES.hostedGroup]: Object.freeze([...GROUP_SPACE_COLLECTIONS]),
});
// The published member records of a memberspace (`publishMembers`), written by
// the PDS into the owner's repo in the space. Readable through /spaces/read in
// an app-made group only.
const MEMBERSPACE_MEMBER = 'com.atproto.memberspace.member';

/** Is this one of the app's three space types? */
function isAppSpaceType(type) {
  return type === SPACE_TYPES.personal || type === SPACE_TYPES.group || type === SPACE_TYPES.hostedGroup;
}

// ─── atproto Spaces scope (opt-in) ──────────────────────────────────────────
// Permissioned data lives outside `transition:generic` (which grants no space
// access, on purpose): every space call needs a `space:` grant. ENABLE_SPACES
// is the master switch; SPACE_SCOPES picks the form.
//
//   typed (default, the only production setting): one grant per space type,
//     with no `collection=`. The authorization server resolves each named type
//     as a published `"type": "space"` lexicon at consent, and fills in its
//     declared collections when it issues (and refreshes) the token. So the
//     declarations must be published at _lexicon.tracker.atpota.to BEFORE this
//     is turned on, or a Bluesky authorization server refuses consent with
//     invalid_scope (the callback then falls back to the base scope: see
//     api/oauth/callback.js). docs/SETUP.md orders the deploy.
//   wildcard (development, or a server that can't resolve lexicons): one
//     `space:*?authority=*` grant naming the collections itself. It lets the
//     app read every space you can read and create, re-policy or delete every
//     space you own, in any app. The proxy and /spaces/read refuse every space
//     type but the three, so the app itself never uses that breadth, but the
//     grant is that wide and docs/SPACES.md and the Private spaces setting say so.
//
// The hostedGroup grant is asked for only while GROUP_HOSTS names a host: the
// consent step resolves every typed space a request names.
const SPACE_MANAGE = 'manage=create&manage=update&manage=delete';
const SPACE_ACTIONS_ALL = 'action=read&action=create&action=update&action=delete';

function parseSpaceScopesMode(raw) {
  const v = String(raw || '').trim().toLowerCase();
  if (!v || v === 'typed') return 'typed';
  if (v === 'wildcard') return 'wildcard';
  console.warn(`⚠️ SPACE_SCOPES="${raw}" is not typed or wildcard; using typed`);
  return 'typed';
}

/** The `space:` scope values to request, pure. `groupHosts` is the list of configured group host origins. */
function buildSpaceScopes({ mode = 'typed', groupHosts = [] } = {}) {
  const groups = Array.isArray(groupHosts) && groupHosts.length > 0;
  if (mode === 'wildcard') {
    const union = [...new Set(Object.values(SPACE_COLLECTIONS).flat())].sort();
    const collections = union.map((c) => `collection=${c}`).join('&');
    return [`space:*?authority=*&${collections}&${SPACE_ACTIONS_ALL}&${SPACE_MANAGE}`];
  }
  return [
    `space:${SPACE_TYPES.personal}?${SPACE_MANAGE}`,
    `space:${SPACE_TYPES.group}?authority=*&${SPACE_MANAGE}`,
    ...(groups ? [`space:${SPACE_TYPES.hostedGroup}?authority=*`] : []),
  ];
}

/** The whole scope string to request: the base scope, plus the space grants when `spaces` is 'on'. */
function buildOAuthScope({ spacesEnabled, mode, groupHosts, spaces = 'on' } = {}) {
  if (!spacesEnabled || spaces === 'off') return BASE_OAUTH_SCOPE;
  return [BASE_OAUTH_SCOPE, ...buildSpaceScopes({ mode, groupHosts })].join(' ');
}

// ─── outbound host rules (spaces, group hosts, reminders) ────────────────────
// Every host the backend calls on a user's behalf for spaces (an authority's
// PDS, a writer's PDS, a DID document's host, a group host) and for reminders
// (lib/push.js: the DID document's host, the PDS it names) has to pass these:
// https, the default port, a DNS name (no IP literal) that isn't local. The
// check against what the name resolves to lives in lib/spaces.js#safeFetch.
// SPACES_ALLOW_INSECURE_HOSTS=true lifts them for local development only, and
// is ignored in production.
const LOCAL_SUFFIXES = ['.localhost', '.local', '.internal', '.lan', '.home.arpa', '.localdomain', '.onion'];

function isIpLiteral(hostname) {
  const h = String(hostname || '').toLowerCase();
  if (h.startsWith('[') || h.includes(':')) return true; // IPv6
  // Dotted, short (127.1), hex (0x7f.1) and plain-integer IPv4 forms all parse
  // as an address in WHATWG URL, which rewrites them to dotted decimal; any
  // name that is all digits, dots and hex marks is treated as an address.
  if (/^[0-9.]+$/.test(h)) return true;
  if (/^(0x[0-9a-f]*\.?)+$/.test(h)) return true;
  return false;
}

/**
 * Pure: the URL if a request may go to it, else null. `allowInsecure` (local
 * development only) also lets http, a port, localhost and addresses through.
 */
function outboundUrl(raw, { allowInsecure = false } = {}) {
  let url;
  try {
    url = raw instanceof URL ? new URL(raw.href) : new URL(String(raw));
  } catch {
    return null;
  }
  if (url.username || url.password) return null;
  if (allowInsecure) return url.protocol === 'https:' || url.protocol === 'http:' ? url : null;
  if (url.protocol !== 'https:') return null;
  if (url.port !== '') return null;
  // A trailing dot names the same host ("localhost." is localhost), so the
  // name rules below read the name without it.
  const host = url.hostname.toLowerCase().replace(/\.+$/, '');
  if (!host || isIpLiteral(host)) return null;
  if (!host.includes('.')) return null; // single-label names are local
  if (host === 'localhost' || LOCAL_SUFFIXES.some((s) => host.endsWith(s))) return null;
  return url;
}

/**
 * Pure: GROUP_HOSTS as a list of origins. Unset means opensocial.fyi while
 * spaces are on; an empty value or "off" turns Open Social groups off. A value
 * that fails the outbound rules is dropped with a warning.
 */
function parseGroupHosts(raw, { spacesEnabled, allowInsecure = false } = {}) {
  if (!spacesEnabled) return [];
  const source = raw === undefined ? 'https://opensocial.fyi' : String(raw).trim();
  if (!source || /^(off|none|false)$/i.test(source)) return [];
  const out = [];
  for (const part of source.split(',')) {
    const value = part.trim();
    if (!value) continue;
    const url = outboundUrl(/^[a-z]+:\/\//i.test(value) ? value : `https://${value}`, { allowInsecure });
    if (!url || (url.pathname !== '/' && url.pathname !== '') || url.search || url.hash) {
      console.warn(`⚠️ GROUP_HOSTS entry "${value}" is not a plain https origin; skipped`);
      continue;
    }
    if (!out.includes(url.origin)) out.push(url.origin);
  }
  return out;
}

const SPACES_ENABLED = process.env.ENABLE_SPACES === 'true';
const SPACE_SCOPES_MODE = parseSpaceScopesMode(process.env.SPACE_SCOPES);
const IS_PRODUCTION = (process.env.NODE_ENV || 'development') === 'production';
const SPACES_ALLOW_INSECURE_HOSTS = process.env.SPACES_ALLOW_INSECURE_HOSTS === 'true' && !IS_PRODUCTION;
if (process.env.SPACES_ALLOW_INSECURE_HOSTS === 'true' && IS_PRODUCTION) {
  console.warn('⚠️ SPACES_ALLOW_INSECURE_HOSTS is ignored in production');
}
const GROUP_HOSTS = parseGroupHosts(process.env.GROUP_HOSTS, {
  spacesEnabled: SPACES_ENABLED,
  allowInsecure: SPACES_ALLOW_INSECURE_HOSTS,
});

// What sign-in asks for when spaces are on, and what the client metadata
// declares (the union of everything a sign-in may request; the base scope is
// part of it, so the invalid_scope fallback stays inside the declaration).
const OAUTH_SCOPE = buildOAuthScope({
  spacesEnabled: SPACES_ENABLED,
  mode: SPACE_SCOPES_MODE,
  groupHosts: GROUP_HOSTS,
});

// The app's name until decision D-14 picks one: src/constants/app.js#APP_NAME,
// which this project can't import. A group host shows it as the name of the
// space the app adds to a group.
const APP_NAME = process.env.APP_NAME || '[App name]';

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
    this.spaceScopesMode = SPACE_SCOPES_MODE;
    this.groupHosts = GROUP_HOSTS;
    this.spacesAllowInsecureHosts = SPACES_ALLOW_INSECURE_HOSTS;
    // The PLC directory that resolves a did:plc, for spaces and for reminders
    // (lib/push.js).
    this.plcUrl = (process.env.PLC_URL || 'https://plc.directory').replace(/\/+$/, '');
    if (!outboundUrl(this.plcUrl, { allowInsecure: this.spacesAllowInsecureHosts })) {
      // Every did:plc read (spaces, reminders) goes through the outbound host
      // rules, so a PLC_URL they refuse turns all of them off without a word.
      console.warn('⚠️ PLC_URL fails the outbound host rules (https, default port, a public name), so no did:plc can be resolved');
    }
    this.appName = APP_NAME;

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
    console.log(
      `🛰️  atproto Spaces: ${
        this.spacesEnabled
          ? `enabled (alpha, ${this.spaceScopesMode} scopes, group hosts: ${this.groupHosts.join(', ') || 'none'})`
          : 'disabled'
      }`
    );
    if (this.spacesAllowInsecureHosts) {
      console.warn('⚠️ SPACES_ALLOW_INSECURE_HOSTS is on: spaces may call http, ports and local hosts (development only)');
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
      redirect_uris: [this.oauthRedirectUri],
      grant_types: ['authorization_code', 'refresh_token'],
      scope: OAUTH_SCOPE,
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
module.exports.BASE_OAUTH_SCOPE = BASE_OAUTH_SCOPE;
module.exports.SPACES_ENABLED = SPACES_ENABLED;
module.exports.SPACE_TYPES = SPACE_TYPES;
module.exports.SPACE_COLLECTIONS = SPACE_COLLECTIONS;
module.exports.MEMBERSHIP_COLLECTION = MEMBERSHIP_COLLECTION;
module.exports.MEMBERSPACE_MEMBER = MEMBERSPACE_MEMBER;
module.exports.isAppSpaceType = isAppSpaceType;
module.exports.buildSpaceScopes = buildSpaceScopes;
module.exports.buildOAuthScope = buildOAuthScope;
module.exports.parseSpaceScopesMode = parseSpaceScopesMode;
module.exports.parseGroupHosts = parseGroupHosts;
module.exports.outboundUrl = outboundUrl;
module.exports.isIpLiteral = isIpLiteral;
