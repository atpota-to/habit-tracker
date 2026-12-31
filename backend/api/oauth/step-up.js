/**
 * OAuth Step-Up Endpoint (POST /oauth/step-up)
 *
 * Asks the signed-in account for write access to more collections, by sending
 * it back through OAuth with a wider scope. Used when a tracker writes into an
 * outside lexicon (another app's records) or when someone turns on an opt-in
 * integration such as posting to Bluesky.
 *
 * Body: { collections: [nsid, ...], redirect_uri }
 *   - collections: what to add. The app's own lexicons are already in every
 *     sign-in; com.atproto.*, chat.bsky.* and tools.ozone.* are refused.
 *   - redirect_uri: where to land afterwards (an allowed frontend address, or
 *     one of the native app's exact addresses (NATIVE_HTTPS_REDIRECTS or
 *     NATIVE_REDIRECT_URIS): lib/config.js,
 *     docs/ios/port/03-services.md §2.5; the callback hands the new session
 *     back there as it does after a sign-in).
 *
 * The new scope is the base scope, plus every outside collection the account
 * already granted or connected before, plus the new ones: a step-up never
 * takes access away. A collection nobody connected before is registered first
 * (lib/scope-registry.js) so the client metadata declares it, which the
 * account's server requires.
 *
 * Answers:
 *   200 { success, authUrl, collections }           send the browser to authUrl
 *   200 { success, already: true }                  nothing to add
 *   409 { code: 'SCOPE_PENDING', retryAfter }       the account's server still
 *                                                   holds older metadata; retry
 *   400/429/503 { code }                            refused, with the reason
 *
 * The callback (api/oauth/callback.js) checks that the account that comes back
 * is the one that asked (`expect_did` in state).
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const config = require('../../lib/config');
const scopes = require('../../lib/scopes');
const {
  MAX_PER_REQUEST,
  RegistryError,
  ensureRegistered,
  pendingFor,
  registeredNsids,
  wantedBy,
} = require('../../lib/scope-registry');

const REGISTRY_STATUS = { TOO_MANY_NEW: 429, REGISTRY_FULL: 503, REGISTRY_UNAVAILABLE: 503 };

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, error: 'Missing or invalid authorization header' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7));
    if (!validation.userDid) {
      if (validation.error) {
        return res.status(503).json({
          success: false,
          error: 'Session validation temporarily unavailable, please retry',
          code: 'VALIDATION_TRANSIENT_ERROR',
        });
      }
      return res.status(401).json({ success: false, error: 'Invalid or expired session', code: 'FRONTEND_SESSION_INVALID' });
    }
    const did = validation.userDid;

    const body = typeof req.body === 'string' ? safeJson(req.body) : req.body || {};
    const redirect = body.redirect_uri || body.redirect_url;
    if (!redirect || !config.isAllowedRedirect(redirect)) {
      return res.status(400).json({ success: false, error: 'Invalid redirect_uri. Must be an allowed frontend URL.', code: 'BAD_REDIRECT' });
    }

    const asked = Array.isArray(body.collections) ? [...new Set(body.collections.map(String))] : [];
    if (!asked.length) {
      return res.status(400).json({ success: false, error: 'Name at least one collection.', code: 'NO_COLLECTIONS' });
    }
    if (asked.length > MAX_PER_REQUEST) {
      return res.status(400).json({ success: false, error: `Ask for at most ${MAX_PER_REQUEST} collections at a time.`, code: 'TOO_MANY' });
    }
    // The app's own lexicons are in every sign-in already; drop them quietly.
    const outside = asked.filter((n) => !scopes.isAppCollection(n));
    for (const nsid of outside) {
      const refusal = scopes.connectRefusal(nsid);
      if (refusal) {
        return res.status(400).json({ success: false, error: `Can't connect ${nsid}.`, code: 'COLLECTION_REFUSED', collection: nsid, reason: refusal });
      }
    }

    // What the account has now, so the new sign-in keeps it.
    const grantedNow = await oauthClient.grantedScope(did);
    const grant = grantedNow ? scopes.describeGrant(grantedNow) : null;
    const missing = outside.filter((n) => !(grantedNow && scopes.allowsRepo(grantedNow, n)));
    const missingBase = grant ? grant.missingAppCollections : [];
    if (!missing.length && !missingBase.length && grantedNow) {
      return res.json({ success: true, already: true, collections: [] });
    }

    let registered;
    try {
      registered = await ensureRegistered(missing, did);
    } catch (error) {
      if (error instanceof RegistryError) {
        return res.status(REGISTRY_STATUS[error.code] || 503).json({ success: false, error: error.message, code: error.code });
      }
      throw error;
    }

    const keep = scopes.beyondBase(
      [...(grant ? grant.collections : []), ...(await wantedBy(did))],
      { extraTokens: config.EXTRA_SCOPE_TOKENS },
    );
    const declared = scopes.declaredScope({
      registered: await registeredNsids(),
      extraTokens: config.DECLARED_EXTRA_TOKENS,
    });
    const ask = { collections: [...keep, ...missing], declared, extraTokens: config.EXTRA_SCOPE_TOKENS };
    const { scope, undeclared } = scopes.requestScope(ask);
    // Registered but not readable back yet (a list cached on this instance).
    const notYet = undeclared.filter((n) => missing.includes(n));
    if (notYet.length) return pending(res, registered, notYet);

    const state = {
      redirect_uri: redirect,
      timestamp: Date.now(),
      expect_did: did,
      add: missing,
    };

    // Then without the email word (lib/config.js, ENABLE_EMAIL), for a server
    // that doesn't take it: connecting a collection never waits on an address.
    const noEmail = (tokens) => tokens.filter((t) => !config.EMAIL_SCOPE_TOKENS.includes(t));
    let authUrl;
    try {
      authUrl = await scopes.askInTurn([
        scope,
        scopes.requestScope({ ...ask, extraTokens: config.EXTRA_SCOPE_TOKENS_PLAIN, plain: true }).scope,
        scopes.requestScope({ ...ask, extraTokens: noEmail(config.EXTRA_SCOPE_TOKENS) }).scope,
        scopes.requestScope({ ...ask, extraTokens: noEmail(config.EXTRA_SCOPE_TOKENS_PLAIN), plain: true }).scope,
      ], (words) =>
        oauthClient.generateLoginUrl(did, { scope: words, state: JSON.stringify(state) }));
    } catch (error) {
      if (error.undeclaredScope) return pending(res, registered, missing);
      throw error;
    }

    console.log(`🔐 [StepUp] ${did} asks for ${missing.join(', ') || '(base scope again)'}`);
    return res.json({ success: true, authUrl, collections: missing });
  } catch (error) {
    console.error('❌ [StepUp] Error:', error);
    return res.status(500).json({ success: false, error: error.message });
  }
};

// The account's server still holds a copy of the client metadata from before
// these collections were registered. Say how long to wait.
function pending(res, registered, nsids) {
  const byNsid = new Map((registered || []).map((r) => [r.nsid, r]));
  const retryAfter = Math.max(
    30,
    ...nsids.map((n) => pendingFor(byNsid.get(n)?.created_at)),
  );
  res.setHeader('Retry-After', String(retryAfter));
  return res.status(409).json({
    success: false,
    code: 'SCOPE_PENDING',
    error: 'Your account’s server hasn’t picked up this connection yet. Try again in a few minutes.',
    collections: nsids,
    retryAfter,
  });
}

function safeJson(text) {
  try {
    return JSON.parse(text) || {};
  } catch {
    return {};
  }
}
