/**
 * Restore a user's OAuth session for one request, retrying a miss, and tell a
 * session that isn't there from one that couldn't be read just now.
 *
 * One empty restore is not "the grant is gone": a session store read that
 * failed for a moment (oauth-storage.js#SupabaseSessionStore.get answers
 * undefined on any error, and the library then calls the session "deleted by
 * another process"), or a refresh another instance won (the PDS rotates the
 * refresh token, so the loser's attempt fails until it reads the winner's),
 * looks the same. So a restore is tried three times, 800 ms and then 1600 ms
 * apart, and only a session still missing after every try is answered as one.
 *
 * `restore(opts)` is the restore call (`opts` is `{ fresh: true }` when
 * `fresh`): it resolves a session, or null when there is none, and THROWS when
 * it couldn't tell (`restorerFor` builds it over lib/oauth-client.js in strict
 * mode, where the network, a timeout or an authorization server answering 5xx
 * during a refresh is thrown rather than answered null). Resolves:
 *   { session }          restored
 *   { missing: true }    every try found no session: sign in again
 *                        (401 OAUTH_SESSION_MISSING, or /oauth/session's
 *                        oauthSessionMissing)
 *   { transient: true }  a try threw, or the deadline left no time for the
 *                        next one: nothing says the session is over, so the
 *                        answer is a 503 VALIDATION_TRANSIENT_ERROR to try
 *                        again, never a sign-out (oauth-client-backend.js
 *                        reads only a 401 with OAUTH_SESSION_MISSING or
 *                        FRONTEND_SESSION_INVALID as one)
 *
 * The one helper for every endpoint that restores a session for a request:
 * api/oauth/proxy.js, session.js, upload-blob.js, api/spaces/read.js and
 * api/groups/host.js.
 */

const RESTORE_ATTEMPTS = 3;
// After try n, wait 800·n ms.
const RESTORE_WAIT_MS = 800;
// A wait that would leave less than this before the deadline isn't started.
const RESTORE_MIN_LEFT_MS = 2_000;

const SESSION_MISSING_CODE = 'OAUTH_SESSION_MISSING';
const TRANSIENT_CODE = 'VALIDATION_TRANSIENT_ERROR';
// The 503's words: the frontend keys on `code`; this only becomes an Error's message.
const TRANSIENT_MESSAGE = 'Your session could not be checked just now. Try again.';

const defaultSleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function restoreWithRetry(
  restore,
  {
    fresh = false,
    attempts = RESTORE_ATTEMPTS,
    deadline = null,
    now = Date.now,
    sleep = defaultSleep,
    label = 'OAuth',
  } = {}
) {
  let threw = false;
  for (let i = 0; i < attempts; i++) {
    try {
      const session = await restore(fresh ? { fresh: true } : undefined);
      if (session) return { session };
      console.log(`🔄 [${label}] restoreSession returned null (attempt ${i + 1})`);
    } catch (err) {
      threw = true;
      console.warn(`⚠️ [${label}] OAuth restore error (attempt ${i + 1}): ${err?.message || err}`);
    }
    if (i === attempts - 1) break;
    const wait = RESTORE_WAIT_MS * (i + 1);
    if (deadline != null && deadline - now() < wait + RESTORE_MIN_LEFT_MS) return { transient: true };
    await sleep(wait);
  }
  return threw ? { transient: true } : { missing: true };
}

/** `restore` for restoreWithRetry over lib/oauth-client.js: strict, so a failure that says nothing about the grant is thrown. */
function restorerFor(oauthClient, userDid) {
  return (opts) => oauthClient.restoreSession(userDid, { ...(opts || {}), strict: true });
}

/** The 503 body for { transient } (`extra` adds fields an endpoint always sends, such as authenticated: false). */
const transientBody = (extra = {}) => ({ success: false, ...extra, error: TRANSIENT_MESSAGE, code: TRANSIENT_CODE });

module.exports = {
  restoreWithRetry,
  restorerFor,
  transientBody,
  RESTORE_ATTEMPTS,
  RESTORE_WAIT_MS,
  RESTORE_MIN_LEFT_MS,
  SESSION_MISSING_CODE,
  TRANSIENT_CODE,
  TRANSIENT_MESSAGE,
};
