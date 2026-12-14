/**
 * OAuth Callback Endpoint
 * Handles the OAuth callback and establishes a frontend session using
 * @atproto/oauth-client-node.
 *
 * Reads the frontend redirect target from `state` and redirects back to it with
 * a freshly minted frontend session token: `?session=<token>&did=<did>`.
 *
 * The browser can ask for this URL more than once (a reload, a back/forward, a
 * navigation the phone re-issues while a cold start is still working). The code
 * and its state are one-shot, so the repeat would otherwise fail with `Unknown
 * authorization session` and redirect to an error that undoes a sign-in that
 * actually succeeded. A completed callback is therefore recorded and replayed —
 * see CallbackReplayStore in lib/oauth-storage.js.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore, callbackReplayStore } = require('../../lib/oauth-storage');
const config = require('../../lib/config');
const scopes = require('../../lib/scopes');
const { rememberWanted } = require('../../lib/scope-registry');
const { recordAccountEmail } = require('../../lib/account-email');

// The frontend address with `error` set as a query param (never joined as
// text, so an address that already carries a query keeps it whole).
function withError(base, message) {
  const url = new URL(base);
  url.searchParams.set('error', message);
  return url.toString();
}

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  // Determine default frontend URL based on state or config
  let defaultFrontendUrl = config.frontendUrl;

  // The library's one-shot state key, and who is asking. Read out here so the
  // catch below can tell a repeat of a finished callback from a real failure.
  const params = new URLSearchParams(req.url.split('?')[1]);
  const stateKey = params.get('state');
  const userAgent = req.headers['user-agent'];

  try {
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

      return res.redirect(withError(defaultFrontendUrl, errorDescription || error));
    }

    // Process OAuth callback using the official client
    const { userDID, session, state } = await oauthClient.handleCallback(params);

    console.log(`✅ [Callback] OAuth callback successful for: ${userDID}`);

    // Parse state to get redirect URI
    let frontendRedirectUrl = defaultFrontendUrl;
    let stateData = {};
    try {
      if (state) {
        stateData = JSON.parse(state) || {};
        if (stateData.redirect_uri && config.isAllowedFrontend(stateData.redirect_uri)) {
          frontendRedirectUrl = stateData.redirect_uri;
          console.log(`📋 [Callback] Using redirect URI from state: ${frontendRedirectUrl}`);
        }
      }
    } catch (e) {
      console.warn(`⚠️ [Callback] State parsing failed, using default redirect`);
    }

    // A step-up (api/oauth/step-up.js) is for the account already signed in.
    // If the person picked another account at their server, hand back no
    // session for it: the signed-in account's own session is left as it was.
    if (stateData.expect_did && stateData.expect_did !== userDID) {
      console.warn(`⚠️ [Callback] Step-up for ${stateData.expect_did} came back as ${userDID}`);
      return res.redirect(withError(
        frontendRedirectUrl,
        'You signed in as a different account. Nothing changed; try again with the account you use here.'
      ));
    }

    // This sign-in replaced the account's grant. Remember which outside
    // collections it now covers, so the next ordinary sign-in asks for them too.
    oauthClient.forgetGrant(userDID);
    let granted = null;
    try {
      granted = await oauthClient.grantedScope(userDID, session);
      if (granted) {
        const outside = scopes.beyondBase(scopes.describeGrant(granted).collections, { extraTokens: config.EXTRA_SCOPE_TOKENS });
        await rememberWanted(userDID, outside);
      }
    } catch (e) {
      console.warn('⚠️ [Callback] Could not record the granted collections:', e.message);
    }

    // Keep the account's email address when the grant covers it
    // (lib/account-email.js). Never fails the sign-in.
    await recordAccountEmail(userDID, session, { allowed: scopes.allowsEmail(granted) });

    // Create a frontend session token
    const sessionToken = await frontendSessionStore.create(userDID);
    console.log(`✅ [Callback] Frontend session created for: ${userDID}`);

    // Note the outcome so a repeat of this same callback lands signed in rather
    // than on an error. Awaited: work after res.redirect() may never run.
    await callbackReplayStore.remember(stateKey, {
      userAgent,
      did: userDID,
      token: sessionToken,
      redirect: frontendRedirectUrl,
    });

    // Build the redirect URL with session token
    // The frontend will use this token for subsequent API calls
    const redirectUrl = new URL(frontendRedirectUrl);
    redirectUrl.searchParams.set('session', sessionToken);
    redirectUrl.searchParams.set('did', userDID);

    console.log(`🔄 [Callback] Redirecting to: ${redirectUrl.origin}${redirectUrl.pathname}`);
    res.redirect(redirectUrl.toString());

  } catch (error) {
    console.error('❌ [Callback] OAuth callback error:', error);

    // A second request for a callback that already completed is not a failure —
    // the first one signed the user in. Hand back what it handed back, to the
    // same place, instead of an error that would undo it.
    const done = await callbackReplayStore.recall(stateKey, { userAgent });
    if (done) {
      const replayUrl = new URL(
        config.isAllowedFrontend(done.redirect) ? done.redirect : defaultFrontendUrl
      );
      replayUrl.searchParams.set('session', done.token);
      replayUrl.searchParams.set('did', done.did);
      console.log(`♻️ [Callback] Redirecting a duplicate callback to: ${replayUrl.origin}${replayUrl.pathname}`);
      return res.redirect(replayUrl.toString());
    }

    // Nothing to replay: the state really is unknown — expired (the flow has a
    // one-hour window), already spent longer ago than the replay note lives, or
    // never ours. Say that, rather than handing the user an internal key.
    const message = /Unknown authorization session/.test(error.message)
      ? 'This sign-in link has expired or was already used. Please sign in again.'
      : error.message;

    res.redirect(withError(defaultFrontendUrl, message));
  }
};
