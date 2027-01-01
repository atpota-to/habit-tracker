/**
 * GET /spaces/blob?space=&repo=&cid=: a photo on an entry in a space, as its
 * bytes (D-47; lib/space-blob.js). Nothing public serves one: the signed-in
 * person's own host does, or another member's for a space they share.
 *
 * `Authorization: Bearer <session token>`, and the space answers for whether
 * this person may read it.
 *   400 · 401 · 405 · 413 (over 5 MB) · 415 (not an image) · 503 try again,
 *   or the host's own refusal (BlobNotFound)
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { readSpaceImage, sendImage } = require('../../lib/space-blob');
const { hostErrorCode } = require('../../lib/host-answer');

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    return res.status(200).end();
  }
  if (req.method !== 'GET') return res.status(405).json({ success: false, error: 'Method not allowed' });
  try {
    const auth = String(req.headers.authorization || '');
    if (!auth.startsWith('Bearer ')) return res.status(401).json({ success: false, error: 'Missing authorization' });
    const v = await frontendSessionStore.validateWithDetails(auth.substring(7), { cached: true });
    if (!v.userDid) return res.status(v.error ? 503 : 401).json({ success: false, authenticated: false });
    const session = await oauthClient.restoreSession(v.userDid);
    if (!session) return res.status(401).json({ success: false, error: 'OAuth session missing. Automatic re-authentication required.', code: 'OAUTH_SESSION_MISSING' });
    return sendImage(res, await readSpaceImage(session, v.userDid, req.query || {}));
  } catch (e) {
    const status = e.status || 500;
    if (status >= 500) console.error(`❌ [Spaces] photo failed (${status}):`, e.message);
    return res.status(status).json({ success: false, error: e.message, code: hostErrorCode(e.error) });
  }
};
