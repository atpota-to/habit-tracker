/**
 * Configuration management for the tracker BFF backend.
 *
 * This is a stripped-down adaptation of anisota-cocoon's config: only the
 * OAuth + Supabase essentials remain (no harvest / AI gateway / Stripe /
 * record-signing / scheduled-post config). Scopes are granular: lib/scopes.js.
 */

// ─── OAuth scope ────────────────────────────────────────────────────────────
// Granular atproto permissions (lib/scopes.js): every sign-in asks for write
// access to the app's own `app.ethogram.*` collections, image uploads and
// creating Bluesky posts, nothing more. Any other app's collection (a lexicon
// a tracker writes to) is asked for later, when it's needed, by a second
// sign-in (api/oauth/step-up.js). The client metadata declares the
// union (base + integrations + registered collections), since an
// authorization server only accepts a scope the metadata names word for word.
const scopes = require('./scopes');

// ─── atproto Spaces scope (opt-in) ──────────────────────────────────────────
// Permissioned data lives outside the base scope (lib/scopes.js): reading or
// writing a space needs an explicit `space:` grant naming the space type. Two
// are needed: the user's own private space (`authority` defaults to `self`),
// and group spaces under ANY authority (a friends group is anchored on its
// creator's DID, an Atmosphere Group's on the group's). `manage=` is what lets
// the app create, update and delete them (com.atproto.space.createSpace and
// friends, and a memberspace's member list, which `manage=update` covers).
//
// On with ENABLE_SPACES = 'true'. An authorization server that doesn't know
// the `space:` syntax can reject the whole authorize request, so a refused
// sign-in is asked again without these words (api/oauth/login.js): the account
// signs in, and spaces stay off for it. See docs/SPACES.md.
const SPACE_SCOPES = [
  'space:app.ethogram.personal?manage=create&manage=update&manage=delete',
  'space:app.ethogram.group?authority=*&manage=create&manage=update&manage=delete',
].join(' ');

const SPACES_ENABLED = process.env.ENABLE_SPACES === 'true';

// ─── Atmosphere Groups (opt-in, on top of Spaces) ───────────────────────────
// An Atmosphere Group (atmospheregroups.org, the org.atgrp.* lexicons) is an
// account of its own on a group host, with permissioned spaces under it. A
// person needs two kinds of grant to take part:
//
//  1. From their OWN PDS: the spec's published set `org.atgrp.authParticipate`
//     (read any group's meta space, write their own confirmation in any
//     group's members space, make and read their own inbox, where groups write
//     invites, and call the group methods a person calls about their own place
//     in a group), and the group host's own methods the app calls for them
//     (org.atgrp.internal.*, outside the spec). `plain` spells the set out,
//     for a PDS that can't look it up (lib/scopes.js).
//
//  2. From the GROUP's host, a session for the group account, asked of the
//     person who manages it (per-person sessions: the host narrows it to their
//     roles). That's GROUP_SESSION_SCOPE below, requested only in the group
//     sign-in, but declared in the client metadata too, since a group host
//     takes only scopes the metadata declares.
//
// Off unless ENABLE_GROUPS = 'true' AND Spaces are on. See docs/GROUPS.md.
const GROUPS_ENABLED = SPACES_ENABLED && process.env.ENABLE_GROUPS === 'true';

// The group host's own methods backend/api/groups calls through the person's
// PDS, which signs each call only with a grant that names it.
const GROUP_HOST_METHODS = Object.freeze([
  'org.atgrp.internal.createGroup',
  'org.atgrp.internal.getJoinRequest',
  'org.atgrp.internal.getGroup',
  'org.atgrp.internal.listInvites',
  'org.atgrp.internal.declineInvite',
  'org.atgrp.internal.deleteGroup',
  'org.atgrp.internal.getActorInvites',
]);
const rpcScope = (methods) => `rpc?${methods.map((m) => `lxm=${m}`).join('&')}&aud=*`;

const PARTICIPATE_SET = 'include:org.atgrp.authParticipate';
// Which groups you're in is com.atproto.space.listSpaces of the members spaces,
// and a host answers it only to a grant that covers any key: the set's stops
// at `skey=self`. Reads your own repos there and nothing else.
const GROUP_LIST_SCOPE = 'space:org.atgrp.members?authority=*&action=read_self';
const PARTICIPATE_SCOPES = [
  'space:org.atgrp.meta?authority=*&skey=self&action=read',
  'space:org.atgrp.members?authority=*&skey=self&collection=org.atgrp.confirmation',
  'space:org.atgrp.inbox?skey=self&action=read&manage=create',
  rpcScope(['org.atgrp.requestJoin', 'org.atgrp.cancelJoinRequest', 'org.atgrp.leaveGroup']),
];

// As the group: the spec's admin set (about, config, roles, memberships,
// invites, join requests, the meta and members policies; the host keeps only
// what the approving person's roles allow), managing the app's tracker space
// under the group (read and manage only: members write there as themselves),
// and image uploads for the group's picture.
const GROUP_SESSION_SCOPE = [
  'atproto',
  'include:org.atgrp.authManageAdmin',
  'space:app.ethogram.group?action=read&manage=create&manage=update&manage=delete',
  // The group's declaration in its public repo, so Find a group lists it (spec §8).
  'repo:org.atgrp.declaration',
  'blob:image/*',
].join(' ');

// ─── The account's email address (opt-in) ───────────────────────────────────
// D-41, docs/EMAIL.md. With ENABLE_EMAIL = 'true' every sign-in also asks to
// read the account's email address (`account:email`, lib/scopes.js), a line of
// its own on the host's consent page, and the callback keeps what the host
// answers (lib/account-email.js, sql/027 and sql/034). Off by default: turn it on only
// once sql/034 is applied and the privacy policy says the address is kept.
// A host that refuses the word is asked again without it (api/oauth/login.js),
// so it never stands between a person and signing in.
const EMAIL_ENABLED = process.env.ENABLE_EMAIL === 'true';
const EMAIL_SCOPE_TOKENS = Object.freeze(EMAIL_ENABLED ? [scopes.EMAIL_SCOPE] : []);

// The opt-in words every sign-in adds to the base: the email word, the
// `space:` grants, and the groups' (as their set, or spelled out).
const extraTokens = (plain) => [
  ...EMAIL_SCOPE_TOKENS,
  ...(SPACES_ENABLED ? SPACE_SCOPES.split(' ') : []),
  ...(GROUPS_ENABLED ? [...(plain ? PARTICIPATE_SCOPES : [PARTICIPATE_SET]), GROUP_LIST_SCOPE, rpcScope(GROUP_HOST_METHODS)] : []),
];
const EXTRA_SCOPE_TOKENS = extraTokens(false);
const EXTRA_SCOPE_TOKENS_PLAIN = extraTokens(true);

// Every opt-in word the app may ask any server for, for the client metadata:
// the two forms above, and the group sign-in's.
const DECLARED_EXTRA_TOKENS = [
  ...new Set([...EXTRA_SCOPE_TOKENS, ...EXTRA_SCOPE_TOKENS_PLAIN, ...(GROUPS_ENABLED ? GROUP_SESSION_SCOPE.split(' ') : [])]),
];

// The base scope: what an ordinary sign-in asks for.
const OAUTH_SCOPE = scopes.baseScopeTokens({ extraTokens: EXTRA_SCOPE_TOKENS }).join(' ');

// ─── Native app redirects (the iOS app; docs/ios/port/03-services.md §2.5) ──
// The native app signs in through this same BFF: the account's server still
// redirects to the https /oauth/callback (the client's only registered
// redirect_uri), and the callback then hands the session to the app at one
// of two kinds of address, each listed exactly:
//
//   NATIVE_HTTPS_REDIRECTS (the one to use): an https URL on a domain the app
//     claims as an associated domain, e.g. https://app.example/oauth/native,
//     which the app's ASWebAuthenticationSession intercepts
//     (`.https(host:path:)`). No other app can claim that host, so a session
//     sent there reaches the app that started the sign-in, or the person's
//     own browser, never a third app.
//   NATIVE_REDIRECT_URIS (the fallback, off unless set): a private-use
//     scheme, e.g. app.ethogram://oauth/callback. ANY app on the device
//     can register a scheme, and the session goes to whichever one claims it,
//     so a sign-in someone else started (a link to /oauth/login) can end in
//     their app. login.js forces the account's consent page for it and
//     refuses an account whose server doesn't say it can show one; even so
//     the person may approve a consent page they didn't start. Don't set it
//     in production when the https kind is possible.
//
// Both are comma-separated, and a redirect is allowed only when it is one of
// the entries character for character: no prefix, host or path matching, no
// normalising of the caller's string. Every custom-scheme URL has the opaque
// origin "null", so an origin comparison (isAllowedFrontend) would admit
// every scheme at once; neither list ever goes through it.
//
// Every entry must be in its canonical form (what `new URL(entry).href`
// gives back, so the Location the callback builds from it starts with
// exactly that text), with no user, query or fragment (the callback adds its
// own query), at most 512 characters. A scheme entry must be a private-use
// scheme in reverse-DNS form (RFC 8252 §7.1: a dot in the scheme, which also
// rules out http, https, javascript, data, file, blob and every other web
// scheme). An https entry must name a public domain (no IP, port, localhost
// or .local) and a path (never the site's root, the web's own redirect).
// Anything else is ignored with a warning, never widened into a match.
// Unset or empty (the default): no native redirect, the web flow as before.
const NATIVE_REDIRECT_MAX = 512;

function exactUrlProblem(entry) {
  if (entry.length > NATIVE_REDIRECT_MAX) return { problem: `longer than ${NATIVE_REDIRECT_MAX} characters` };
  let u;
  try {
    u = new URL(entry);
  } catch {
    return { problem: 'not a URL' };
  }
  if (u.username || u.password) return { problem: 'carries a user or password' };
  if (u.search || u.hash || entry.includes('?') || entry.includes('#')) return { problem: 'carries a query or fragment' };
  return { u };
}

function nativeRedirectProblem(entry) {
  const { u, problem } = exactUrlProblem(entry);
  if (problem) return problem;
  const scheme = u.protocol.slice(0, -1);
  if (!scheme.includes('.')) return 'not a private-use scheme in reverse-DNS form (e.g. app.ethogram://oauth/callback; an https address goes in NATIVE_HTTPS_REDIRECTS)';
  if (u.href !== entry) return `not in canonical form (write it as ${u.href})`;
  return null;
}

function nativeHttpsProblem(entry) {
  const { u, problem } = exactUrlProblem(entry);
  if (problem) return problem;
  if (u.protocol !== 'https:') return 'not an https URL (e.g. https://app.example/oauth/native; a custom scheme goes in NATIVE_REDIRECT_URIS)';
  if (u.port) return 'names a port';
  const host = u.hostname;
  if (!host.includes('.') || host.startsWith('[') || /^[\d.]+$/.test(host) || /(^|\.)(localhost|local)$/.test(host)) {
    return 'not on a public domain the app can claim (an associated domain)';
  }
  if (u.pathname === '/') return 'names no path (e.g. https://app.example/oauth/native)';
  if (u.href !== entry) return `not in canonical form (write it as ${u.href})`;
  return null;
}

function parseExact(text, problemOf) {
  const uris = [];
  const refused = [];
  for (const raw of String(text || '').split(',')) {
    const entry = raw.trim();
    if (!entry) continue;
    const problem = problemOf(entry);
    if (problem) refused.push({ entry, problem });
    else if (!uris.includes(entry)) uris.push(entry);
  }
  return { uris: Object.freeze(uris), refused };
}

/** NATIVE_REDIRECT_URIS: the private-use scheme entries (the fallback). */
const parseNativeRedirects = (text) => parseExact(text, nativeRedirectProblem);
/** NATIVE_HTTPS_REDIRECTS: the claimed https entries. */
const parseNativeHttpsRedirects = (text) => parseExact(text, nativeHttpsProblem);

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
    // The account's email address (above): asked for at sign-in and kept.
    this.emailEnabled = EMAIL_ENABLED;
    // The native app's exact redirect addresses (above), each kind apart;
    // refused entries are reported by validate().
    const scheme = parseNativeRedirects(process.env.NATIVE_REDIRECT_URIS);
    const https = parseNativeHttpsRedirects(process.env.NATIVE_HTTPS_REDIRECTS);
    this.nativeSchemeRedirectUris = scheme.uris;
    this.nativeHttpsRedirectUris = https.uris;
    this.nativeRedirectUris = Object.freeze([...https.uris, ...scheme.uris]);
    this.refusedNativeRedirects = [
      ...https.refused.map((r) => ({ ...r, env: 'NATIVE_HTTPS_REDIRECTS' })),
      ...scheme.refused.map((r) => ({ ...r, env: 'NATIVE_REDIRECT_URIS' })),
    ];
    // Atmosphere Groups: beta, opt-in, needs Spaces. GROUP_HOST_URL names the
    // group host New group starts groups on (e.g. your own deploy of
    // bluesky-social/group-host); without it, groups on any host can still be
    // joined and run, but the app starts none.
    this.groupsEnabled = GROUPS_ENABLED;
    this.groupHostUrl = GROUPS_ENABLED && process.env.GROUP_HOST_URL
      ? withHttps(process.env.GROUP_HOST_URL).replace(/\/+$/, '')
      : null;
    // What that host, where we run it, lets our server read its count of
    // groups with (lib/group-census.js, D-68). The same as in its own .env.
    this.groupCensusKey = (this.groupHostUrl && (process.env.GROUP_HOST_CENSUS_KEY || '').trim()) || null;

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
    console.log(`🛰️  atproto Spaces: ${this.spacesEnabled ? 'enabled' : 'disabled'}`);
    console.log(`👥 Atmosphere Groups: ${this.groupsEnabled ? `enabled${this.groupHostUrl ? `, new groups on ${this.groupHostUrl}` : ', joining only'}` : 'disabled'}`);
    console.log(`✉️  Account email: ${this.emailEnabled ? 'asked for at sign-in' : 'not asked for'}`);
    if (process.env.ENABLE_GROUPS === 'true' && !this.spacesEnabled) {
      console.warn('⚠️ ENABLE_GROUPS needs ENABLE_SPACES: groups stay off.');
    }
    if (this.nativeRedirectUris.length) {
      console.log(`📱 Native app redirects: ${this.nativeRedirectUris.join(', ')}`);
    }
    if (this.nativeSchemeRedirectUris.length) {
      console.warn('⚠️ NATIVE_REDIRECT_URIS: any app on a device can claim a custom scheme; use NATIVE_HTTPS_REDIRECTS where the app can (backend/README.md, "Native app sign-in").');
    }
    for (const { env, entry, problem } of this.refusedNativeRedirects) {
      console.warn(`⚠️ ${env}: ignoring ${JSON.stringify(entry)}: ${problem}.`);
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
   * Check if a URL is an allowed frontend: a web page (http or https) on
   * FRONTEND_URL's origin.
   *
   * The opaque-origin guard: every custom-scheme, data:, file: or
   * javascript: URL has the origin "null", so they would all match each
   * other (and a FRONTEND_URL that was ever one of them) by origin. An
   * opaque origin never matches here, on either side; a native app's
   * redirect goes through isAllowedNativeRedirect, exact strings only. A
   * blob: URL carries its creator's origin (blob:https://app/…), so the
   * scheme must be http or https as well.
   * @param {string} url - URL to check
   * @returns {boolean}
   */
  isAllowedFrontend(url) {
    if (!url) return false;
    try {
      const parsed = new URL(url);
      const origin = parsed.origin;
      if (origin === 'null') return false;
      if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return false;
      return this.allowedFrontendUrls.some(allowed => {
        const allowedOrigin = new URL(allowed).origin;
        return allowedOrigin !== 'null' && origin === allowedOrigin;
      });
    } catch {
      return false;
    }
  }

  /** The native app's exact redirect addresses, both kinds (checked above). */
  get allowedNativeRedirects() {
    return this.nativeRedirectUris;
  }

  /**
   * Which kind of native redirect a URL is, character for character: 'https'
   * (NATIVE_HTTPS_REDIRECTS, a claimed https address), 'scheme'
   * (NATIVE_REDIRECT_URIS, a private-use scheme) or null. Only a string is
   * ever compared: no parsing, so no form of the address that a parser
   * would normalise (a case, a dot segment, a space) can stand in for it,
   * and no query can ride it.
   * @param {string} url - URL to check
   * @returns {'https'|'scheme'|null}
   */
  nativeRedirectKind(url) {
    if (typeof url !== 'string') return null;
    if (this.nativeHttpsRedirectUris.includes(url)) return 'https';
    if (this.nativeSchemeRedirectUris.includes(url)) return 'scheme';
    return null;
  }

  /**
   * Check if a URL is one of the native app's redirect addresses (either
   * kind), character for character.
   * @param {string} url - URL to check
   * @returns {boolean}
   */
  isAllowedNativeRedirect(url) {
    return this.nativeRedirectKind(url) !== null;
  }

  /**
   * Where a sign-in may send its session: the web frontend, or the native app.
   * @param {string} url - URL to check
   * @returns {boolean}
   */
  isAllowedRedirect(url) {
    return this.isAllowedFrontend(url) || this.isAllowedNativeRedirect(url);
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
      // The name an account's host may show at sign-in (D-14): a copy of the
      // frontend's src/constants/app.js#APP_NAME, which this separate Vercel
      // project can't import (spec §10.7).
      client_name: 'Ethogram',
      client_uri: this.baseUrl,
      ...this.legalUris,
      redirect_uris: this.groupsEnabled ? [this.oauthRedirectUri, this.groupRedirectUri] : [this.oauthRedirectUri],
      grant_types: ['authorization_code', 'refresh_token'],
      scope: scopes.declaredScope({ registered, extraTokens: DECLARED_EXTRA_TOKENS }),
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
module.exports.EXTRA_SCOPE_TOKENS_PLAIN = EXTRA_SCOPE_TOKENS_PLAIN;
module.exports.DECLARED_EXTRA_TOKENS = DECLARED_EXTRA_TOKENS;
module.exports.GROUP_SESSION_SCOPE = GROUP_SESSION_SCOPE;
module.exports.GROUP_HOST_METHODS = GROUP_HOST_METHODS;
module.exports.SPACES_ENABLED = SPACES_ENABLED;
module.exports.parseNativeRedirects = parseNativeRedirects;
module.exports.parseNativeHttpsRedirects = parseNativeHttpsRedirects;
module.exports.GROUPS_ENABLED = GROUPS_ENABLED;
module.exports.EMAIL_ENABLED = EMAIL_ENABLED;
module.exports.EMAIL_SCOPE_TOKENS = EMAIL_SCOPE_TOKENS;
