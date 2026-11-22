/**
 * OAuth Callback Endpoint
 * Handles the OAuth callback and establishes a frontend session using
 * @atproto/oauth-client-node.
 *
 * Reads the redirect target the sign-in started with from `state` and
 * redirects back to it with a freshly minted frontend session token:
 * `?session=<token>&did=<did>`. The target is the frontend, or a native app's
 * custom-scheme callback when the sign-in started there (NATIVE_REDIRECT_URIS,
 * lib/config.js#isAllowedNativeRedirect).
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

// An address (the frontend's, or a native app's callback) with `error` set as
// a query param (never joined as text, so an address that already carries a
// query keeps it whole).
function withError(base, message) {
  const url = new URL(base);
  url.searchParams.set('error', message);
  return url.toString();
}

// Where a failed sign-in's error goes. One that started in a native app (its
// app state names an allowed native redirect) is answered there, so the app's
// sign-in sheet closes on the error instead of being left on the web app. Every
// other failure goes to the frontend's root, as it always has. The address is
// checked again here, so an error never goes anywhere the allowlist does not
// name, whatever the stored state holds.
function errorTarget(appState) {
  if (typeof appState === 'string') {
    try {
      const redirect = JSON.parse(appState)?.redirect_uri;
      if (config.isAllowedNativeRedirect(redirect)) return redirect;
    } catch (e) {
      // Not our state: the frontend it is.
    }
  }
  return config.frontendUrl;
}

// An address without its query, for the logs (the query holds the token). A
// custom scheme has no origin to print, so this is spelled out.
function withoutQuery(url) {
  return `${url.protocol}//${url.host}${url.pathname}`;
}

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  const defaultFrontendUrl = config.frontendUrl;

  // The library's one-shot state key, and who is asking. Read out here so the
  // catch below can tell a repeat of a finished callback from a real failure.
  const params = new URLSearchParams(req.url.split('?')[1]);
  const stateKey = params.get('state');
  const userAgent = req.headers['user-agent'];

  // The authorization server's own refusal, when this is one (the person said
  // no at their host, or the host turned the request down).
  const oauthError = params.get('error');
  const oauthErrorDescription = params.get('error_description');

  // The sign-in's app state (login.js's JSON, with its redirect_uri), once the
  // library has handed it back: with the session on success, with its error on
  // a failure it could tie to a sign-in.
  let appState = null;

  try {
    if (oauthError) {
      console.error(`❌ [Callback] OAuth error: ${oauthError} - ${oauthErrorDescription}`);
    }

    // Process OAuth callback using the official client. A refusal goes through
    // it as well: the library finds the sign-in by its state key, spends it,
    // and throws with the app state, which is the only place the redirect the
    // sign-in started with can be read from (the `state` in this URL is the
    // library's opaque key, never our JSON).
    const { userDID, session, state } = await oauthClient.handleCallback(params);
    appState = state;

    console.log(`✅ [Callback] OAuth callback successful for: ${userDID}`);

    // Parse state to get redirect URI
    let frontendRedirectUrl = defaultFrontendUrl;
    try {
      if (state) {
        const stateData = JSON.parse(state);
        if (stateData.redirect_uri && config.isAllowedRedirect(stateData.redirect_uri)) {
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

    console.log(`🔄 [Callback] Redirecting to: ${withoutQuery(redirectUrl)}`);
    res.redirect(redirectUrl.toString());

  } catch (error) {
    console.error('❌ [Callback] OAuth callback error:', error);
    if (typeof error?.appState === 'string') appState = error.appState;

    // A second request for a callback that already completed is not a failure —
    // the first one signed the user in. Hand back what it handed back, to the
    // same place, instead of an error that would undo it. A refusal from the
    // authorization server has no completed twin to find, and looking for one
    // would hold its answer for the whole replay wait, so it is not looked for.
    const done = oauthError ? null : await callbackReplayStore.recall(stateKey, { userAgent });
    if (done) {
      const replayUrl = new URL(
        config.isAllowedRedirect(done.redirect) ? done.redirect : defaultFrontendUrl
      );
      replayUrl.searchParams.set('session', done.token);
      replayUrl.searchParams.set('did', done.did);
      console.log(`♻️ [Callback] Redirecting a duplicate callback to: ${withoutQuery(replayUrl)}`);
      return res.redirect(replayUrl.toString());
    }

    // The words. A refusal keeps the authorization server's own. Otherwise,
    // with nothing to replay, an unknown state really is unknown: expired (the
    // flow has a one-hour window), already spent longer ago than the replay
    // note lives, or never ours. Say that, rather than handing the user an
    // internal key. Anything else is the error's own message.
    let message;
    if (oauthError) {
      message = oauthErrorDescription || oauthError;
    } else if (/Unknown authorization session/.test(error.message)) {
      message = 'This sign-in link has expired or was already used. Please sign in again.';
    } else {
      message = error.message;
    }

    res.redirect(withError(errorTarget(appState), message));
  }
};
