/**
 * OAuth Callback Endpoint
 * Handles the OAuth callback and establishes a frontend session using
 * @atproto/oauth-client-node.
 *
 * Reads the frontend redirect target from `state` and redirects back to it with
 * a freshly minted frontend session token: `?session=<token>&did=<did>`.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const config = require('../../lib/config');

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  // Determine default frontend URL based on state or config
  let defaultFrontendUrl = config.frontendUrl;

  try {
    // Create URLSearchParams from the query string
    const params = new URLSearchParams(req.url.split('?')[1]);

    // Check for OAuth errors
    const error = params.get('error');
    if (error) {
      const errorDescription = params.get('error_description');
      console.error(`❌ [Callback] OAuth error: ${error} - ${errorDescription}`);

      // Try to get redirect URI from state even on error
      const stateParam = params.get('state');
      if (stateParam) {
        try {
          const stateData = JSON.parse(stateParam);
          if (stateData.redirect_uri && config.isAllowedFrontend(stateData.redirect_uri)) {
            defaultFrontendUrl = stateData.redirect_uri;
          }
        } catch (e) {
          // Ignore state parsing errors
        }
      }

      return res.redirect(`${defaultFrontendUrl}?error=${encodeURIComponent(errorDescription || error)}`);
    }

    // Process OAuth callback using the official client
    const { userDID, session, state } = await oauthClient.handleCallback(params);

    console.log(`✅ [Callback] OAuth callback successful for: ${userDID}`);

    // Parse state to get redirect URI
    let frontendRedirectUrl = defaultFrontendUrl;
    try {
      if (state) {
        const stateData = JSON.parse(state);
        if (stateData.redirect_uri && config.isAllowedFrontend(stateData.redirect_uri)) {
          frontendRedirectUrl = stateData.redirect_uri;
          console.log(`📋 [Callback] Using redirect URI from state: ${frontendRedirectUrl}`);
        }
      }
    } catch (e) {
      console.warn(`⚠️ [Callback] State parsing failed, using default redirect`);
    }

    // Create a frontend session token
    const sessionToken = await frontendSessionStore.create(userDID);
    console.log(`✅ [Callback] Frontend session created for: ${userDID}`);

    // Build the redirect URL with session token
    // The frontend will use this token for subsequent API calls
    const redirectUrl = new URL(frontendRedirectUrl);
    redirectUrl.searchParams.set('session', sessionToken);
    redirectUrl.searchParams.set('did', userDID);

    console.log(`🔄 [Callback] Redirecting to: ${redirectUrl.origin}${redirectUrl.pathname}`);
    res.redirect(redirectUrl.toString());

  } catch (error) {
    console.error('❌ [Callback] OAuth callback error:', error);

    const errorUrl = `${defaultFrontendUrl}?error=${encodeURIComponent(error.message)}`;
    res.redirect(errorUrl);
  }
};
