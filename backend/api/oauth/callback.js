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
 *
 * The native app (docs/ios/port/03-services.md §2.5) comes back here too: its
 * sign-in's state names one of its native addresses exactly (lib/config.js:
 * NATIVE_HTTPS_REDIRECTS or NATIVE_REDIRECT_URIS), and the session goes there,
 * e.g. `https://app.example/oauth/native?session=…&did=…`, which the app's
 * ASWebAuthenticationSession intercepts (a custom scheme's, any app that
 * claims the scheme: why login.js forces consent for that kind). An error
 * goes there as well whenever the sign-in's own state
 * could still be read (a denial, a failed code exchange), so the app's sheet
 * closes on it; one whose state is gone (expired, already spent) can't say
 * where it came from and lands on the web as before. No error redirect ever
 * carries a session. With neither list set, every answer here is what it
 * was before native sign-in.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore, callbackReplayStore } = require('../../lib/oauth-storage');
const config = require('../../lib/config');
const scopes = require('../../lib/scopes');
const { rememberWanted, registeredNsids } = require('../../lib/scope-registry');
const { refreshEmail } = require('../../lib/account-contact');
const { getSupabaseClient } = require('../../lib/supabase');

// The frontend address with `error` set as a query param (never joined as
// text, so an address that already carries a query keeps it whole).
function withError(base, message) {
  const url = new URL(base);
  url.searchParams.set('error', message);
  return url.toString();
}

// The native app's redirect a sign-in's own state (our JSON, as the library
// hands it back) names, or null. Only an exact native entry (either kind) is
// ever returned, so with none set this is always null.
function nativeRedirectIn(appState) {
  if (typeof appState !== 'string') return null;
  try {
    const redirect = JSON.parse(appState)?.redirect_uri;
    return config.isAllowedNativeRedirect(redirect) ? redirect : null;
  } catch {
    return null;
  }
}

// A denial's own state: the library reads (and spends) the state row named by
// the `state` param, then throws with our state on it, before any code could
// be exchanged. Null when the row is gone, or anything else fails.
async function stateOfDenial(params) {
  try {
    await oauthClient.handleCallback(params);
  } catch (error) {
    return error.appState ?? null;
  }
  return null;
}

// The sign-in asked once more, our collections one by one, for a server that
// handed the permission set's word back unread (lib/scopes.js#setLeftUnread).
// `plain` in the state: once, never a loop. A scheme sign-in asks for the
// consent page again, as login.js did. The email word is asked for again only
// if this server just granted it: one that refused it at login would refuse
// the whole request here.
async function askPlainly(userDID, granted, stateData) {
  const { scope } = scopes.requestScope({
    collections: scopes.beyondBase(scopes.describeGrant(granted).collections, { extraTokens: config.EXTRA_SCOPE_TOKENS }),
    declared: scopes.declaredScope({ registered: await registeredNsids(), extraTokens: config.DECLARED_EXTRA_TOKENS }),
    extraTokens: scopes.allowsEmail(granted)
      ? config.EXTRA_SCOPE_TOKENS_PLAIN
      : config.EXTRA_SCOPE_TOKENS_PLAIN.filter((t) => !config.EMAIL_SCOPE_TOKENS.includes(t)),
    plain: true,
  });
  return oauthClient.generateLoginUrl(userDID, {
    ...(config.nativeRedirectKind(stateData.redirect_uri) === 'scheme' ? { prompt: 'consent' } : {}),
    scope,
    state: JSON.stringify({ ...stateData, plain: true }),
  });
}

// Where a redirect goes, for the logs (never its query, which holds the
// session). A custom scheme's origin is "null", so name its host and path.
function placeOf(url) {
  return url.origin !== 'null'
    ? `${url.origin}${url.pathname}`
    : `${url.protocol}//${url.host}${url.pathname}`;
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
  // This sign-in's own state (our JSON) once the library has read it, so a
  // native sign-in that fails after that goes back to the app.
  let appState = null;

  try {
    // Check for OAuth errors
    const error = params.get('error');
    if (error) {
      const errorDescription = params.get('error_description');
      console.error(`❌ [Callback] OAuth error: ${error} - ${errorDescription}`);

      // With native redirects set, the sign-in's state says where a denial
      // goes: a native sign-in's to the app (never with a session), anyone
      // else's to the web's root as before. Answered at once: a denial never
      // has a completed twin to wait for.
      if (config.allowedNativeRedirects.length) {
        const native = nativeRedirectIn(await stateOfDenial(params));
        return res.redirect(withError(native || defaultFrontendUrl, errorDescription || error));
      }

      // Try to get redirect URI from state even on error. (Kept as it was:
      // the state param is the library's key, never this JSON, so a real
      // sign-in's denial lands on the root.)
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
    appState = state;

    console.log(`✅ [Callback] OAuth callback successful for: ${userDID}`);

    // Parse state to get redirect URI
    let frontendRedirectUrl = defaultFrontendUrl;
    let stateData = {};
    try {
      if (state) {
        stateData = JSON.parse(state) || {};
        if (stateData.redirect_uri && config.isAllowedRedirect(stateData.redirect_uri)) {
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
      if (scopes.setLeftUnread(granted) && !stateData.plain) {
        console.warn(`⚠️ [Callback] ${userDID}'s server left the permission set unread; asking word by word`);
        return res.redirect(await askPlainly(userDID, granted, stateData));
      }
      if (granted) {
        const outside = scopes.beyondBase(scopes.describeGrant(granted).collections, { extraTokens: config.EXTRA_SCOPE_TOKENS });
        await rememberWanted(userDID, outside);
      }
    } catch (e) {
      console.warn('⚠️ [Callback] Could not record the granted collections:', e.message);
    }

    // The account's email address (D-40, ENABLE_EMAIL), where this sign-in
    // may read it: asked of the host and kept, a few seconds at most. Awaited
    // (work after res.redirect() may never run) and never a reason to fail:
    // the next sign-in, or the Email row, reads it again.
    if (config.emailEnabled && granted) {
      const kept = await refreshEmail({ db: getSupabaseClient(), did: userDID, session, granted, enabled: true });
      console.log(`✉️ [Callback] Email ${kept ? 'kept' : 'not read'}`);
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

    console.log(`🔄 [Callback] Redirecting to: ${placeOf(redirectUrl)}`);
    res.redirect(redirectUrl.toString());

  } catch (error) {
    console.error('❌ [Callback] OAuth callback error:', error);

    // A second request for a callback that already completed is not a failure —
    // the first one signed the user in. Hand back what it handed back, to the
    // same place, instead of an error that would undo it.
    const done = await callbackReplayStore.recall(stateKey, { userAgent });
    if (done) {
      const replayUrl = new URL(
        config.isAllowedRedirect(done.redirect) ? done.redirect : defaultFrontendUrl
      );
      replayUrl.searchParams.set('session', done.token);
      replayUrl.searchParams.set('did', done.did);
      console.log(`♻️ [Callback] Redirecting a duplicate callback to: ${placeOf(replayUrl)}`);
      return res.redirect(replayUrl.toString());
    }

    // Nothing to replay: the state really is unknown — expired (the flow has a
    // one-hour window), already spent longer ago than the replay note lives, or
    // never ours. Say that, rather than handing the user an internal key.
    const message = /Unknown authorization session/.test(error.message)
      ? 'This sign-in link has expired or was already used. Please sign in again.'
      : error.message;

    // A native sign-in whose state was read (the code exchange or the issuer
    // check failed, or the session couldn't be kept) goes back to the app.
    const native = nativeRedirectIn(error.appState ?? appState);
    res.redirect(withError(native || defaultFrontendUrl, message));
  }
};
