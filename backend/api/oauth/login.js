/**
 * OAuth Login Endpoint
 * Initiates the OAuth flow for user authentication using @atproto/oauth-client-node.
 *
 * Accepts the caller's redirect target (redirect_uri / redirect_url), validates
 * it against the allowed frontend or the allowed native redirects (a native
 * app's custom-scheme callback, NATIVE_REDIRECT_URIS), and round-trips it
 * through `state` so the callback can send the user back to the right place.
 */

const oauthClient = require('../../lib/oauth-client');
const config = require('../../lib/config');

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

    // Validate redirect URI if provided (the frontend by origin, a native
    // app's callback exactly)
    if (frontendRedirect && !config.isAllowedRedirect(frontendRedirect)) {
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

    // A sign-in that ends on a native app's callback hands its session to
    // whatever receives that address, and nothing here can tell the app from
    // another caller naming it (docs/ios/port/03-services.md §2.5). So none of
    // the caller's other params reach the authorization request (`prompt=none`
    // asks the host to answer without showing a page), and the host is asked
    // to show its consent page every time, even to someone who has approved
    // this client before. The app sends the handle and its callback, nothing
    // else. A web sign-in passes its params on, as it always has.
    const authorizeOptions = config.isAllowedNativeRedirect(frontendRedirect)
      ? { prompt: 'consent' }
      : otherOptions;

    // Generate OAuth login URL using the official client
    console.log(`🔐 [Login] Attempting OAuth login for handle: ${handle}`);
    console.log(`📋 [Login] Redirect URI: ${stateData.redirect_uri}`);

    const authUrl = await oauthClient.generateLoginUrl(handle, {
      ...authorizeOptions,
      scope: config.OAUTH_SCOPE,
      state: JSON.stringify(stateData),
    });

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
