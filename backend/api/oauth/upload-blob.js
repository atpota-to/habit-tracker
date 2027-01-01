/**
 * OAuth Blob Upload Endpoint
 * Handles binary blob uploads (images, etc.) through the backend proxy.
 *
 * The web app sends the picture itself as the request's body, its type the
 * Content-Type, and we forward it to the PDS. JSON with the picture in base64,
 * `{ blob, encoding }`, is taken too: a web page from before sends that, and
 * the iOS app does. An answer about a picture sent as itself says so
 * (`form: 'bytes'`), and one that doesn't has the app send the JSON
 * (oauth-client-backend.js#uploadBlob).
 */

const oauthClient = require('../../lib/oauth-client');
const scopes = require('../../lib/scopes');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { statusOf } = require('../../lib/xrpc-status');
const { Agent } = require('@atproto/api');

// As much of a picture as the JSON form can carry: Vercel takes 4.5 MB of a
// request, and base64 is a third longer than what it holds.
const MOST_BYTES = 3375000;

/**
 * The picture that is a request's body, or null for one over MOST_BYTES, read
 * no further than that. Empty when it can't be read: the app then sends the
 * JSON, where an error would have it believe the picture itself was refused.
 */
async function pictureIn(req) {
  if (Number(req.headers['content-length']) > MOST_BYTES) return null;
  const chunks = [];
  let size = 0;
  try {
    // @vercel/node's helpers read a request before we see it and put the body
    // back behind read(), so the stream itself is already at its end.
    const body = req.readableEnded
      ? [req.read() || Buffer.alloc(0)]
      // Stopped short, the request is left as it is: closed, it would take the
      // answer with it.
      : req.iterator({ destroyOnReturn: false });
    for await (const chunk of body) {
      size += chunk.length;
      if (size > MOST_BYTES) return null;
      chunks.push(chunk);
    }
  } catch (error) {
    console.warn('⚠️ [UploadBlob] The picture could not be read:', error.message);
    return Buffer.alloc(0);
  }
  return Buffer.concat(chunks);
}

module.exports = async (req, res) => {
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

  const type = String(req.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
  const asBytes = type.startsWith('image/');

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

    // Validate frontend session and get user DID
    const userDid = await frontendSessionStore.validate(sessionToken, { cached: true });
    if (!userDid) {
      return res.status(401).json({
        success: false,
        error: 'Invalid or expired session'
      });
    }

    // Get blob data from request body. An image type isn't one the runtime
    // parses (`req.body` is undefined), so that one is read off the request.
    const picture = asBytes ? await pictureIn(req) : undefined;
    const { blob, encoding } = asBytes ? { blob: picture?.length, encoding: type } : req.body;

    if (picture === null) {
      return res.status(413).json({
        success: false,
        error: 'The picture is too large',
        form: 'bytes'
      });
    }

    // Nothing came of a picture: no `form`, so the app sends it the other way.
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

    // Restore the OAuth session for this user
    const oauthSession = await oauthClient.restoreSession(userDid);
    if (!oauthSession) {
      return res.status(401).json({
        success: false,
        error: 'OAuth session not found or expired. Please re-authenticate.',
        code: 'OAUTH_SESSION_MISSING'
      });
    }

    // Sign-ins grant images only (lib/scopes.js BLOB_SCOPE); anything else
    // would bounce off the PDS.
    const granted = await oauthClient.grantedScope(userDid, oauthSession);
    if (granted && !scopes.allowsBlob(granted, encoding)) {
      return res.status(403).json({
        success: false,
        error: `This sign-in can't upload ${encoding} files.`,
        code: 'SCOPE_MISSING',
        blob: encoding,
      });
    }

    // Create an Agent with the OAuth session
    const agent = new Agent(oauthSession);

    // Convert base64 blob to Uint8Array
    const blobBuffer = picture || Buffer.from(blob, 'base64');
    const uint8Array = new Uint8Array(blobBuffer);

    // Upload the blob using the agent, retrying transient 5xx failures.
    // Blob uploads are content-addressed and idempotent (re-uploading the same
    // bytes returns the same CID), so they are safe to retry — unlike record
    // writes. Cold serverless instances / transient PDS hiccups make the first
    // upload occasionally fail with a 5xx; a couple of backed-off retries clear it.
    const MAX_ATTEMPTS = 3;
    let result;
    let lastError;
    for (let attempt = 0; attempt < MAX_ATTEMPTS; attempt++) {
      try {
        result = await agent.uploadBlob(uint8Array, { encoding });
        break;
      } catch (uploadError) {
        const status = statusOf(uploadError);
        const isTransient = !status || status >= 500 || status === 408 || status === 429;
        lastError = uploadError;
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

    if (/Missing required scope/.test(error.message || '')) {
      return res.status(403).json({ success: false, error: error.message, code: 'SCOPE_MISSING' });
    }

    // Check if it's an auth error; an answer that never came or can't be read
    // ("an invalid response") is not.
    const status = statusOf(error);
    const errorMessage = error.message?.toLowerCase() || '';
    if (!(status >= 500) &&
        (errorMessage.includes('expired') ||
        errorMessage.includes('invalid') ||
        errorMessage.includes('unauthorized'))) {
      return res.status(401).json({
        success: false,
        error: 'Session expired. Please re-authenticate.',
        code: 'SESSION_EXPIRED'
      });
    }

    res.status(status || 500).json({
      success: false,
      error: error.message,
      ...(asBytes ? { form: 'bytes' } : {})
    });
  }
};
