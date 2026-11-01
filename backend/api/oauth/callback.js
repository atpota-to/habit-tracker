/**
 * OAuth Callback Endpoint
 * Handles the OAuth callback and establishes a frontend session using
 * @atproto/oauth-client-node.
 *
 * The app's own state (login.js: the return address, the handle, whether the
 * sign-in asked for spaces) is kept server side by the library under its
 * random `state` nonce, so it is read back through the library, on success
 * and on failure alike (an OAuthCallbackError carries it), never parsed out of
 * the query. A sign-in that worked redirects to that return address with a
 * freshly minted frontend session token added: `?session=<token>&did=<did>`.
 *
 * A sign-in that failed redirects to the same return address (its `?signin=`
 * nonce kept), with `error` (a code: the authorization server's, or
 * `expired`, or `server_error`) and `error_description` as separate params.
 * One exception: when the authorization server refused the space grants
 * (invalid_scope at consent, or a space declaration it couldn't resolve when
 * issuing the token) and the sign-in had asked for them, it starts once more
 * without them (`/oauth/login?…&spaces=off`). A sign-in that didn't ask for
 * spaces is never retried, so this can't loop. Only a server that refused the
 * grants themselves is remembered as one that doesn't allow spaces
 * (`&fallback=scope`, which /oauth/session reports as spacesRefused). A space
 * declaration it couldn't look up is not that: the server takes space grants
 * and failed to resolve ours (a DNS blip, the publishing PDS down, a lexicon
 * not visible yet; the alpha caches a failed lookup for about 5 minutes), so
 * that retry leaves nothing behind and the session reads as not granted,
 * which says to sign in again.
 *
 * The browser can ask for this URL more than once (a reload, a back/forward, a
 * navigation the phone re-issues while a cold start is still working). The code
 * and its state are one-shot, so the repeat would otherwise fail with `Unknown
 * authorization session` and redirect to an error that undoes a sign-in that
 * actually succeeded. A completed callback is therefore recorded and replayed:
 * see CallbackReplayStore in lib/oauth-storage.js. The replay is waited for
 * only when a callback for this state was really in flight (a `pending:` note
 * written once the state is known to be ours), so a made-up state costs a few
 * reads and answers at once.
 *
 * That note is also a claim (stateStore.claim, insert-if-absent): of two
 * requests for one state that overlap, only the one that wrote it redeems the
 * code. The library reads its state row and deletes it in two steps, so both
 * could otherwise reach the token exchange, and the authorization server
 * answers a code redeemed twice by revoking the tokens the first redemption
 * got. The other request waits for the claimant's answer and replays it. If
 * none comes and the state row is still there, the claimant died before it
 * redeemed anything, and this request redeems the code itself.
 *
 * `callbackFailureRedirect` is pure and exported for
 * backend/scripts/check-spaces.mjs; the other requires are lazy.
 */

const config = require('../../lib/config');
const { spacesRefusedKey } = require('../../lib/spaces');

// How long the in-flight note lives: as long as a replay note does.
const PENDING_TTL_MS = 5 * 60 * 1000;
// How long a session from a refused-spaces sign-in (the server refused the
// space grants themselves) is remembered as one: until the next sign-in, which
// asks for spaces again and rewrites or clears it. A declaration lookup that
// failed is never remembered (callbackFailureRedirect).
const SPACES_REFUSED_TTL_MS = 400 * 24 * 60 * 60 * 1000;

const ERROR_CODE_RE = /^[a-z0-9_]{1,64}$/;
// A space type the authorization server couldn't resolve as a published
// lexicon, at consent ("Unable to retrieve space declarations") or when it
// issues the token (a lexicon resolver error, as invalid_request).
const SPACE_DECLARATION_RE = /space declaration|lexicon/i;

/** The app state login.js wrote, or null (pure). */
function parseAppState(raw) {
  if (typeof raw !== 'string' || !raw) return null;
  try {
    const v = JSON.parse(raw);
    return v && typeof v === 'object' && !Array.isArray(v) ? v : null;
  } catch {
    return null;
  }
}

const cleanCode = (v) => (typeof v === 'string' && ERROR_CODE_RE.test(v) ? v : null);
const cleanDescription = (v) =>
  typeof v === 'string' && v.trim() ? v.replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, 300) : null;

/**
 * Pure: where a failed callback sends the browser.
 *   { kind: 'retry-without-spaces', location, remembered }
 *       the space grants were refused: sign in again without them.
 *       `remembered` (the retry carries fallback=scope) only when the server
 *       refused the grants themselves; false for a space declaration it
 *       couldn't look up, a passing condition, never recorded as a fact about
 *       the person's server
 *   { kind: 'error', location }  back to the page, with the error
 */
function callbackFailureRedirect({ errorCode, errorDescription, appState, frontendUrl, loginUrl, isAllowedFrontend }) {
  const back =
    appState && typeof appState.redirect_uri === 'string' && isAllowedFrontend(appState.redirect_uri)
      ? appState.redirect_uri
      : frontendUrl;
  const code = cleanCode(errorCode) || 'server_error';
  const description = cleanDescription(errorDescription);
  const lookupFailed =
    (code === 'invalid_scope' || code === 'invalid_request') && SPACE_DECLARATION_RE.test(description || '');
  const spacesRefused = code === 'invalid_scope' || lookupFailed;
  if (spacesRefused && appState?.spaces === 'on' && typeof appState.handle === 'string' && appState.handle) {
    const url = new URL(loginUrl);
    url.searchParams.set('handle', appState.handle);
    url.searchParams.set('redirect_uri', back);
    url.searchParams.set('spaces', 'off');
    if (!lookupFailed) url.searchParams.set('fallback', 'scope');
    return { kind: 'retry-without-spaces', location: url.toString(), remembered: !lookupFailed };
  }
  const url = new URL(back);
  url.searchParams.set('error', code);
  if (description) url.searchParams.set('error_description', description);
  else url.searchParams.delete('error_description');
  return { kind: 'error', location: url.toString() };
}

/**
 * Claim this state's callback (the `pending:` note, written only if absent):
 * true when this request may redeem the code, false when another request
 * already holds it. A store that couldn't be asked (or has no claim) is no
 * reason to refuse a sign-in: the note is written the plain way, as before
 * claims, and this request goes on.
 */
async function claimCallback(stateStore, stateKey) {
  const note = { at: Date.now() };
  try {
    return await stateStore.claim(`pending:${stateKey}`, note, PENDING_TTL_MS);
  } catch (e) {
    console.warn(`⚠️ [Callback] Could not claim the callback, going on without the claim: ${e.message}`);
    await stateStore.set(`pending:${stateKey}`, note, PENDING_TTL_MS);
    return true;
  }
}

async function handler(req, res) {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  const oauthClient = require('../../lib/oauth-client');
  const { frontendSessionStore, callbackReplayStore, stateStore } = require('../../lib/oauth-storage');

  const defaultFrontendUrl = config.frontendUrl;
  const loginUrl = new URL('/oauth/login', config.oauthRedirectUri).toString();
  const isAllowedFrontend = (u) => config.isAllowedFrontend(u);

  // The library's one-shot state key, and who is asking. Read out here so the
  // catch below can tell a repeat of a finished callback from a real failure.
  const params = new URLSearchParams(String(req.url || '').split('?')[1] || '');
  const stateKey = params.get('state');
  const userAgent = req.headers['user-agent'];
  const hasError = params.has('error');

  // A completed callback's answer, handed back to a repeat of it.
  const replay = (done) => {
    const replayUrl = new URL(isAllowedFrontend(done.redirect) ? done.redirect : defaultFrontendUrl);
    replayUrl.searchParams.set('session', done.token);
    replayUrl.searchParams.set('did', done.did);
    console.log(`♻️ [Callback] Redirecting a duplicate callback to: ${replayUrl.origin}${replayUrl.pathname}`);
    return res.redirect(replayUrl.toString());
  };

  // Note that this state's callback is in flight, once the state is known to
  // be ours: only then is a later "Unknown authorization session" a duplicate
  // worth waiting for. A state we never issued writes nothing. The note is a
  // claim: only the request that wrote it redeems the code.
  let inFlight = false;
  let claimLost = false;
  if (stateKey && !hasError) {
    try {
      if (await stateStore.get(stateKey)) {
        inFlight = true;
        claimLost = !(await claimCallback(stateStore, stateKey));
      }
    } catch (e) {
      console.warn(`⚠️ [Callback] Could not note the callback in flight: ${e.message}`);
    }
  }

  if (claimLost) {
    // Another request for this same callback holds the claim and is redeeming
    // the code: wait for its answer rather than redeem the code twice.
    console.log('ℹ️ [Callback] A request for this callback is already in flight; waiting for its answer');
    const done = await callbackReplayStore.recall(stateKey, { userAgent });
    if (done) return replay(done);
    // No answer came. With the library's state row still there, the claimant
    // never got as far as redeeming the code (it died first): redeem it here.
    let unredeemed = false;
    try {
      unredeemed = !!(await stateStore.get(stateKey));
    } catch {}
    if (!unredeemed) {
      const decision = callbackFailureRedirect({
        errorCode: 'expired',
        errorDescription: null,
        appState: null,
        frontendUrl: defaultFrontendUrl,
        loginUrl,
        isAllowedFrontend,
      });
      return res.redirect(decision.location);
    }
    console.warn('⚠️ [Callback] The request holding this callback never redeemed it; redeeming it here');
  }

  try {
    // Run even on ?error=: the library reads (and spends) the state row and
    // hands back the app's state on the error it throws.
    const { userDID, state } = await oauthClient.handleCallback(params);

    console.log(`✅ [Callback] OAuth callback successful for: ${userDID}`);

    const appState = parseAppState(state);
    const frontendRedirectUrl =
      appState && typeof appState.redirect_uri === 'string' && isAllowedFrontend(appState.redirect_uri)
        ? appState.redirect_uri
        : defaultFrontendUrl;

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

    // Whether this account's authorization server refused spaces, for
    // /oauth/session: set by a fallback sign-in, cleared by one that asked
    // for spaces and got through. Best effort.
    if (config.spacesEnabled) {
      try {
        if (appState?.fallback === true) {
          await stateStore.set(spacesRefusedKey(userDID), { at: Date.now() }, SPACES_REFUSED_TTL_MS);
        } else if (appState?.spaces === 'on') {
          await stateStore.del(spacesRefusedKey(userDID));
        }
      } catch (e) {
        console.warn(`⚠️ [Callback] Could not note the spaces outcome: ${e.message}`);
      }
    }

    // Build the redirect URL with session token
    // The frontend will use this token for subsequent API calls
    const redirectUrl = new URL(frontendRedirectUrl);
    redirectUrl.searchParams.set('session', sessionToken);
    redirectUrl.searchParams.set('did', userDID);

    console.log(`🔄 [Callback] Redirecting to: ${redirectUrl.origin}${redirectUrl.pathname}`);
    res.redirect(redirectUrl.toString());

  } catch (error) {
    console.error('❌ [Callback] OAuth callback error:', error.message);

    // A second request for a callback that already completed is not a failure:
    // the first one signed the user in. Hand back what it handed back, to the
    // same place, instead of an error that would undo it. Waited for only
    // while a callback for this state is (or was just) in flight.
    const unknownState = /Unknown authorization session/.test(error.message || '');
    const spent = unknownState || error.oauthError === 'invalid_grant';
    if (!hasError && stateKey && spent) {
      let marked = inFlight;
      if (!marked) {
        try {
          marked = !!(await stateStore.get(`pending:${stateKey}`));
        } catch {}
      }
      const done = await callbackReplayStore.recall(stateKey, marked ? { userAgent } : { userAgent, waitMs: 0 });
      if (done) return replay(done);
    }

    // Nothing to replay. The code: the authorization server's own (from the
    // query, or from a failed token exchange), `expired` for a state that is
    // spent, unknown or past its hour, else `server_error`.
    const errorCode = hasError
      ? params.get('error')
      : unknownState
        ? 'expired'
        : error.oauthError || 'server_error';
    const errorDescription = hasError ? params.get('error_description') : unknownState ? null : error.oauthErrorDescription;

    const decision = callbackFailureRedirect({
      errorCode,
      errorDescription,
      appState: parseAppState(error.state),
      frontendUrl: defaultFrontendUrl,
      loginUrl,
      isAllowedFrontend,
    });
    if (decision.kind === 'retry-without-spaces') {
      console.warn(
        decision.remembered
          ? '⚠️ [Callback] The authorization server refused the space scope; signing in again without spaces'
          : '⚠️ [Callback] The authorization server could not look up a space declaration; signing in again without spaces, nothing remembered'
      );
    }
    res.redirect(decision.location);
  }
}

module.exports = handler;
module.exports.callbackFailureRedirect = callbackFailureRedirect;
module.exports.parseAppState = parseAppState;
