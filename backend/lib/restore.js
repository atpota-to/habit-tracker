/**
 * Restore a user's OAuth session, retrying a miss.
 *
 * lib/oauth-client.js#restoreSession answers null both when there is no
 * session and when it couldn't read or refresh one: a session store read that
 * failed for a moment (oauth-storage.js#SupabaseSessionStore.get returns
 * undefined on any error, and the library then throws "The session was deleted
 * by another process"), or a refresh another instance won (the PDS rotates the
 * refresh token, so the loser's attempt fails until it reads the winner's).
 * One null is therefore not "the grant is gone": try again after a pause, and
 * only a session still missing after every attempt is answered as one
 * (401 OAUTH_SESSION_MISSING, which asks the person to sign in again).
 *
 * Used by every endpoint that restores a session for a request: api/oauth/
 * proxy.js, session.js and upload-blob.js. Waits 800 ms, then 1600 ms.
 */

const MAX_RESTORE_ATTEMPTS = 3;
const RESTORE_DELAY_MS = 800;

/** The restored session, or null once `attempts` tries all came back empty. */
async function restoreSessionWithRetry(oauthClient, userDid, { label = 'OAuth', attempts = MAX_RESTORE_ATTEMPTS, delayMs = RESTORE_DELAY_MS } = {}) {
  for (let attempt = 0; attempt < attempts; attempt++) {
    const last = attempt === attempts - 1;
    try {
      const session = await oauthClient.restoreSession(userDid);
      if (session) return session;
      if (!last) {
        const delay = delayMs * (attempt + 1);
        console.log(`🔄 [${label}] restoreSession returned null (attempt ${attempt + 1}) — retrying in ${delay}ms...`);
        await new Promise((r) => setTimeout(r, delay));
      }
    } catch (restoreError) {
      if (!last) {
        const delay = delayMs * (attempt + 1);
        console.warn(`⚠️ [${label}] OAuth restore error (attempt ${attempt + 1}): ${restoreError.message} — retrying in ${delay}ms...`);
        await new Promise((r) => setTimeout(r, delay));
      } else {
        console.warn(`⚠️ [${label}] OAuth restore error (final attempt): ${restoreError.message}`);
      }
    }
  }
  return null;
}

module.exports = { restoreSessionWithRetry, MAX_RESTORE_ATTEMPTS };
