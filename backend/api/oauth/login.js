/**
 * OAuth Login Endpoint
 * Initiates the OAuth flow for user authentication using @atproto/oauth-client-node.
 *
 * Accepts the frontend's redirect target (redirect_uri / redirect_url), validates
 * it against the allowed frontend, and round-trips it through `state` so the
 * callback can send the user back to the right place.
 *
 * The native app (docs/ios/port/03-services.md §2.5) signs in the same way,
 * with redirect_uri set to one of its exact native addresses (lib/config.js:
 * NATIVE_HTTPS_REDIRECTS, a claimed https URL, or the fallback
 * NATIVE_REDIRECT_URIS, a private-use scheme) and `Accept: application/json`,
 * and opens the `authUrl` it gets back in an ASWebAuthenticationSession. No
 * other query param is passed on to the account's server for either kind
 * (the web's are, as before). The scheme kind differs once more:
 *   - the account's server is asked to show its consent page
 *     (`prompt=consent`). A session that ends at a custom scheme is handed to
 *     whichever app on the device claims that scheme, so a native sign-in
 *     nobody started on the device (a link to this endpoint) must never be
 *     approved without the person seeing it; without a prompt, the reference
 *     server approves a returning account silently.
 *   - so an account whose server doesn't list 'consent' in its
 *     `prompt_values_supported` is refused before anything is sent to it
 *     (400 NATIVE_CONSENT_UNSUPPORTED): one that ignored the prompt would
 *     bring the silent approval back.
 * A claimed https address can't be intercepted by another app (a session
 * sent there reaches the app's own sheet or the person's own browser), so
 * it needs neither.
 */

const oauthClient = require('../../lib/oauth-client');
const config = require('../../lib/config');
const scopes = require('../../lib/scopes');
const { registeredNsids, wantedBy } = require('../../lib/scope-registry');

/**
 * The scopes for an ordinary sign-in, the one to ask for first: the base scope
 * (the app's own lexicons), plus any outside collections this account
 * connected before, so signing in again doesn't quietly take back access a
 * tracker relies on. Only collections the published client metadata declares
 * are asked for. Any lookup that fails leaves the base scope: a sign-in never
 * waits on the registry. Then what to ask for if the account's server refuses
 * that: the same word by word (it couldn't look up a permission set), then
 * without the outside collections, the `space:` words and the groups' (it
 * doesn't know them, or holds our metadata from before them), with our set
 * and word by word. The email word (lib/config.js, ENABLE_EMAIL) is kept one
 * step longer than those, since a server may know it and not them, and
 * dropped last: an account always signs in, with or without its address.
 */
async function signInScopes(handle) {
  const lean = (extraTokens) => [
    scopes.baseScopeTokens({ extraTokens }).join(' '),
    scopes.baseScopeTokens({ extraTokens, plain: true }).join(' '),
  ];
  const own = [...lean(config.EMAIL_SCOPE_TOKENS), ...lean([])];
  const base = [
    config.OAUTH_SCOPE,
    scopes.baseScopeTokens({ extraTokens: config.EXTRA_SCOPE_TOKENS_PLAIN, plain: true }).join(' '),
    ...own,
  ];
  try {
    const did = await oauthClient.resolveDid(handle);
    if (!did) return base;
    const wanted = await wantedBy(did);
    if (!wanted.length) return base;
    const declared = scopes.declaredScope({
      registered: await registeredNsids(),
      extraTokens: config.DECLARED_EXTRA_TOKENS,
    });
    const ask = { collections: wanted, declared, extraTokens: config.EXTRA_SCOPE_TOKENS };
    return [
      scopes.requestScope(ask).scope,
      scopes.requestScope({ ...ask, extraTokens: config.EXTRA_SCOPE_TOKENS_PLAIN, plain: true }).scope,
      ...own,
    ];
  } catch (error) {
    console.warn('⚠️ [Login] Using the base scope:', error.message);
    return base;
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

    // Validate redirect URI if provided: the web frontend, or one of the
    // native app's exact addresses.
    if (frontendRedirect && !config.isAllowedRedirect(frontendRedirect)) {
      console.warn(`⚠️ [Login] Rejected redirect to non-allowed frontend: ${frontendRedirect}`);
      return res.status(400).json({
        success: false,
        error: 'Invalid redirect_uri. Must be an allowed frontend URL.'
      });
    }

    // The account's server must be able to show its consent page before a
    // session may end at a custom scheme (above). Asked before anything else:
    // a refused sign-in sends nothing to the server and stores no state.
    const nativeKind = config.nativeRedirectKind(frontendRedirect);
    if (nativeKind === 'scheme') {
      const prompts = await oauthClient.promptValuesFor(handle);
      if (!prompts.includes('consent')) {
        console.warn(`⚠️ [Login] Refused a native sign-in: the account's server lists no consent prompt (${prompts.join(', ') || 'none'})`);
        return res.status(400).json({
          success: false,
          code: 'NATIVE_CONSENT_UNSUPPORTED',
          error: "This account's server can't be asked to show its consent page, so the app can't sign in to it this way."
        });
      }
    }

    // Build state object with redirect info
    const stateData = {
      redirect_uri: frontendRedirect || config.frontendUrl,
      timestamp: Date.now()
    };

    // Generate OAuth login URL using the official client
    console.log(`🔐 [Login] Attempting OAuth login for handle: ${handle}`);
    console.log(`📋 [Login] Redirect URI: ${stateData.redirect_uri}`);

    // What else goes to the account's server: the web's other query params as
    // before; for the native app nothing, but the consent prompt for a scheme.
    const authOptions = nativeKind === 'scheme'
      ? { prompt: 'consent' }
      : nativeKind === 'https'
        ? {}
        : otherOptions;

    // The caller's own `scope` is ignored: the backend decides what to ask for.
    // A word the account's server doesn't take must never block signing in.
    const authUrl = await scopes.askInTurn(await signInScopes(handle), (scope) =>
      oauthClient.generateLoginUrl(handle, { ...authOptions, scope, state: JSON.stringify(stateData) }));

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

module.exports.signInScopes = signInScopes;
