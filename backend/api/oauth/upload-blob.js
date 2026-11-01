/**
 * OAuth Blob Upload Endpoint
 * Handles binary blob uploads (images, etc.) through the backend proxy.
 *
 * The frontend sends the blob as base64 in JSON, and we forward it to the PDS.
 * Session failures answer in proxy.js's shape and codes, which the frontend's
 * oauth-client-backend.js#_failure reads: 503 VALIDATION_TRANSIENT_ERROR when
 * the session store couldn't be asked or the OAuth session couldn't be
 * restored just now, 401 FRONTEND_SESSION_INVALID for an unknown token, 401
 * OAUTH_SESSION_MISSING when the PDS grant is dead (the session restored as
 * proxy.js does, retrying a miss: lib/restore.js). Any other PDS refusal keeps
 * its own status and XRPC error code.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { restoreWithRetry, restorerFor, transientBody } = require('../../lib/restore');
const { Agent } = require('@atproto/api');

// How long to wait before re-restoring after an "Invalid token", as proxy.js
// does: time for a concurrent refresh to write its rotated tokens.
const TOKEN_RETRY_DELAY_MS = 1200;

// The HTTP status the PDS answered with, or null when there was none. An
// XRPCError's `status` is a ResponseType, and the ones below 100 (1 Unknown for
// a network failure, 2 InvalidResponse) are not HTTP statuses.
function httpStatusOf(error) {
  const status = error && (error.status || error.statusCode);
  return Number.isInteger(status) && status >= 100 && status <= 599 ? status : null;
}

// The PDS rejected the access token itself. OAuthSession.fetchHandler has
// already forced one refresh by then, so this is a token-rotation race (another
// request rotated it) or a dead grant. Classified by status and code; the
// message is only read on a 401, where the PDS may put "Invalid token" there.
function isInvalidToken(error) {
  if (httpStatusOf(error) !== 401) return false;
  return (
    error.error === 'InvalidToken' ||
    error.error === 'ExpiredToken' ||
    error.error === 'invalid_token' ||
    /\binvalid token\b/i.test(error.message || '')
  );
}

// The function runs 30 s (vercel.json); a restore's waits never start past this.
const ANSWER_WITHIN_MS = 25_000;

module.exports = async (req, res) => {
  const answerBy = Date.now() + ANSWER_WITHIN_MS;
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }

  // Only allow POST
  if (req.method !== 'POST') {
    return res.status(405).json({
      success: false,
      error: 'Method not allowed'
    });
  }

  // Set CORS headers for actual request
  res.setHeader('Access-Control-Allow-Origin', '*');

  try {
    // Get session token from Authorization header
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        success: false,
        error: 'Missing or invalid authorization header'
      });
    }

    const sessionToken = authHeader.substring(7);

    // Validate frontend session and get user DID. A store that couldn't be
    // asked is not an invalid session.
    const validation = await frontendSessionStore.validateWithDetails(sessionToken);
    if (!validation.userDid) {
      if (validation.error) {
        console.warn(`⚠️ [UploadBlob] Transient validation failure: ${validation.error}`);
        return res.status(503).json({
          success: false,
          error: 'Session validation temporarily unavailable, please retry',
          code: 'VALIDATION_TRANSIENT_ERROR'
        });
      }
      return res.status(401).json({
        success: false,
        error: 'Invalid or expired session',
        code: 'FRONTEND_SESSION_INVALID'
      });
    }
    const userDid = validation.userDid;

    // Get blob data from request body
    const { blob, encoding } = req.body || {};

    if (!blob) {
      return res.status(400).json({
        success: false,
        error: 'Missing blob data'
      });
    }

    if (!encoding) {
      return res.status(400).json({
        success: false,
        error: 'Missing encoding/content-type'
      });
    }

    // Restore the OAuth session for this user. One miss is a store blip or a
    // refresh race as often as a dead grant, so retry it before asking the
    // person to sign in again; one that couldn't be read is a 503.
    const restore = restorerFor(oauthClient, userDid);
    const restored = await restoreWithRetry(restore, { deadline: answerBy, label: 'UploadBlob' });
    if (restored.transient) {
      console.warn(`⚠️ [UploadBlob] OAuth session for ${userDid} couldn't be restored just now`);
      return res.status(503).json(transientBody());
    }
    if (!restored.session) {
      console.warn(`⚠️ [UploadBlob] OAuth session missing for ${userDid} after every attempt`);
      return res.status(401).json({
        success: false,
        error: 'OAuth session not found or expired. Please re-authenticate.',
        code: 'OAUTH_SESSION_MISSING'
      });
    }
    let oauthSession = restored.session;

    // Convert base64 blob to Uint8Array
    const blobBuffer = Buffer.from(blob, 'base64');
    const uint8Array = new Uint8Array(blobBuffer);

    // Upload the blob, retrying transient 5xx failures and, once, an "Invalid
    // token" on a freshly restored session (proxy.js#callWithTokenRetry).
    // Blob uploads are content-addressed and idempotent (re-uploading the same
    // bytes returns the same CID), so they are safe to retry — unlike record
    // writes. Cold serverless instances / transient PDS hiccups make the first
    // upload occasionally fail with a 5xx; a couple of backed-off retries clear it.
    const MAX_ATTEMPTS = 3;
    let result;
    let lastError;
    let tokenRetried = false;
    for (let attempt = 0; attempt < MAX_ATTEMPTS; attempt++) {
      try {
        result = await new Agent(oauthSession).uploadBlob(uint8Array, { encoding });
        break;
      } catch (uploadError) {
        lastError = uploadError;

        if (isInvalidToken(uploadError)) {
          if (!tokenRetried) {
            tokenRetried = true;
            console.warn('⚠️ [UploadBlob] "Invalid token": likely a token rotation race, re-restoring the session');
            await new Promise(r => setTimeout(r, TOKEN_RETRY_DELAY_MS));
            const again = await restoreWithRetry(restore, { fresh: true, deadline: answerBy, label: 'UploadBlob' });
            if (again.session) {
              oauthSession = again.session;
              attempt--; // the token retry doesn't spend a transient retry
              continue;
            }
            // Couldn't be read just now: try again later, not a dead grant.
            if (again.transient) return res.status(503).json(transientBody());
          }
          // Rejected again on a fresh session: the grant behind it is dead.
          console.warn(`⚠️ [UploadBlob] OAuth session dead for ${userDid}: needs re-authentication`);
          oauthClient.evictSession(userDid);
          return res.status(401).json({
            success: false,
            error: 'OAuth session expired. Automatic re-authentication required.',
            code: 'OAUTH_SESSION_MISSING'
          });
        }

        const status = httpStatusOf(uploadError);
        const isTransient = !status || status >= 500 || status === 408 || status === 429;
        if (isTransient && attempt < MAX_ATTEMPTS - 1) {
          console.warn(`⚠️ [UploadBlob] Upload attempt ${attempt + 1}/${MAX_ATTEMPTS} failed (${status || 'network error'}) — retrying`);
          await new Promise(r => setTimeout(r, 1000 * Math.pow(2, attempt)));
          continue;
        }
        throw uploadError;
      }
    }

    if (!result) {
      throw lastError || new Error('Blob upload failed');
    }

    // Return the result
    res.json({
      success: true,
      data: {
        blob: result.data.blob
      }
    });

  } catch (error) {
    console.error('❌ [UploadBlob] Error:', error.message);

    // The PDS's own status and XRPC code (BlobTooLarge, InvalidMimeType, ...),
    // never a guess from the message's words.
    res.status(httpStatusOf(error) || 500).json({
      success: false,
      error: error.message,
      code: error.error
    });
  }
};
