/**
 * OAuth Login Endpoint
 * Initiates the OAuth flow for user authentication using @atproto/oauth-client-node.
 *
 * Accepts the frontend's redirect target (redirect_uri / redirect_url), validates
 * it against the allowed frontend, and round-trips it through `state` so the
 * callback can send the user back to the right place.
 */

const oauthClient = require('../../lib/oauth-client');
const config = require('../../lib/config');
const scopes = require('../../lib/scopes');
const { registeredNsids, wantedBy } = require('../../lib/scope-registry');

/**
 * The scope for an ordinary sign-in: the base scope (the app's own lexicons),
 * plus any outside collections this account connected before, so signing in
 * again doesn't quietly take back access a tracker relies on. Only collections
 * the published client metadata declares are asked for. Any lookup that fails
 * falls back to the base scope: a sign-in never waits on the registry.
 */
async function signInScope(handle) {
  try {
    const did = await oauthClient.resolveDid(handle);
    if (!did) return config.OAUTH_SCOPE;
    const wanted = await wantedBy(did);
    if (!wanted.length) return config.OAUTH_SCOPE;
    const declared = scopes.declaredScope({
      registered: await registeredNsids(),
      extraTokens: config.EXTRA_SCOPE_TOKENS,
    });
    return scopes.requestScope({
      collections: wanted,
      declared,
      extraTokens: config.EXTRA_SCOPE_TOKENS,
    }).scope;
  } catch (error) {
    console.warn('⚠️ [Login] Using the base scope:', error.message);
    return config.OAUTH_SCOPE;
  }
}

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
    res.status(200).end();
    return;
  }

  // Set CORS headers
  res.setHeader('Access-Control-Allow-Origin', '*');

  try {
    const { handle, redirect_uri, redirect_url, scope: _callerScope, ...otherOptions } = req.query;

    // Support both redirect_uri and redirect_url for flexibility
    const frontendRedirect = redirect_uri || redirect_url;

    if (!handle) {
      return res.status(400).json({
        success: false,
        error: 'Handle is required for OAuth flow'
      });
    }

    // Validate redirect URI if provided
    if (frontendRedirect && !config.isAllowedFrontend(frontendRedirect)) {
      console.warn(`⚠️ [Login] Rejected redirect to non-allowed frontend: ${frontendRedirect}`);
      return res.status(400).json({
        success: false,
        error: 'Invalid redirect_uri. Must be an allowed frontend URL.'
      });
    }

    // Build state object with redirect info
    const stateData = {
      redirect_uri: frontendRedirect || config.frontendUrl,
      timestamp: Date.now()
    };

    // Generate OAuth login URL using the official client
    console.log(`🔐 [Login] Attempting OAuth login for handle: ${handle}`);
    console.log(`📋 [Login] Redirect URI: ${stateData.redirect_uri}`);

    // The caller's own `scope` is ignored: the backend decides what to ask for.
    const scope = await signInScope(handle);
    let authUrl;
    try {
      authUrl = await oauthClient.generateLoginUrl(handle, {
        ...otherOptions,
        scope,
        state: JSON.stringify(stateData),
      });
    } catch (error) {
      // An extra collection the account's server doesn't see declared yet must
      // never block signing in: retry with the base scope alone.
      if (!error.undeclaredScope || scope === config.OAUTH_SCOPE) throw error;
      authUrl = await oauthClient.generateLoginUrl(handle, {
        ...otherOptions,
        scope: config.OAUTH_SCOPE,
        state: JSON.stringify(stateData),
      });
    }

    console.log(`🔗 [Login] Generated auth URL type: ${typeof authUrl}`);
    console.log(`🔗 [Login] Auth URL length: ${authUrl ? authUrl.length : 'N/A'}`);

    // Validate the auth URL before redirecting
    if (!authUrl || typeof authUrl !== 'string') {
      console.error(`❌ [Login] Invalid auth URL - Type: ${typeof authUrl}, Value: ${authUrl}`);
      throw new Error(`Invalid auth URL generated: type=${typeof authUrl}, value=${authUrl}`);
    }

    // Return or redirect to auth URL
    if (req.headers.accept?.includes('application/json')) {
      res.json({
        success: true,
        authUrl,
        handle,
        message: 'Visit the authUrl to complete authentication'
      });
    } else {
      // Redirect to OAuth provider
      res.redirect(authUrl);
    }

  } catch (error) {
    console.error('❌ [Login] OAuth login error:', error);
    res.status(500).json({
      success: false,
      error: error.message
    });
  }
};
