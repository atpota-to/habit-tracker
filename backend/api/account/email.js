/**
 * The signed-in account's email address and its two opt-in choices
 * (lib/account-email.js, sql/027_account_email.sql).
 *
 * With the frontend session token (Bearer):
 *
 *   GET  → { success, email, confirmed, news, notifications }
 *          email is null when no address is kept (the account's host gave
 *          none, or the account hasn't signed in since sign-in began asking).
 *
 *   POST { news?: boolean, notifications?: boolean }
 *        → the same shape, as it now stands. 409 NO_EMAIL when no address is
 *          kept, since there's nowhere to send to.
 *
 * An account only ever reads or changes its own row.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getEmailChoices, setEmailChoices } = require('../../lib/account-email');

function answer(res, choices) {
  return res.status(200).json({ success: true, ...choices });
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  if (req.method !== 'GET' && req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'Missing authorization' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7));
    if (!validation.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      return res.status(validation.error ? 503 : 401).json({ success: false, authenticated: false });
    }
    const did = validation.userDid;

    if (req.method === 'GET') {
      return answer(res, await getEmailChoices(did));
    }

    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const changes = {};
    for (const key of ['news', 'notifications']) {
      if (body[key] === undefined) continue;
      if (typeof body[key] !== 'boolean') {
        return res.status(400).json({ success: false, error: 'BAD_CHOICE', message: `${key} must be true or false` });
      }
      changes[key] = body[key];
    }
    const now = await setEmailChoices(did, changes);
    if (!now) {
      return res.status(409).json({ success: false, error: 'NO_EMAIL', message: 'No email address is kept for this account yet. Sign in again to share it.' });
    }
    return answer(res, now);
  } catch (err) {
    console.error('❌ [AccountEmail] Request failed:', err.message || err);
    return res.status(503).json({ success: false, error: 'UNAVAILABLE' });
  }
};
