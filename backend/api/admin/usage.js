/**
 * How much the app is used (lib/usage.js, sql/040, D-69), for an admin.
 *
 * With the frontend session token (Bearer) of an account that is one (D-55's
 * list, lib/access.js):
 *
 *   GET → { success, usage: { timeZone, today, first, counted, totals,
 *           day, week, month, top } }   (sql/040 §5 says what each holds)
 *
 * 403 NOT_ADMIN to anyone else, read afresh from the database at every call.
 * 401 for a session that has ended, 503 NOT_SET_UP before sql/040 is applied
 * and UNAVAILABLE when something didn't answer.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { isAdminNow } = require('../../lib/access');
const { readUsage } = require('../../lib/usage');

const LIVE = {
  validateSession: (token) => frontendSessionStore.validateWithDetails(token),
  isAdmin: (did) => isAdminNow(did),
  readUsage: () => readUsage(),
};

async function handleUsage(req, res, deps = LIVE) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Cache-Control', 'no-store');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return undefined;
  }
  if (req.method !== 'GET') return res.status(405).json({ success: false, error: 'METHOD_NOT_ALLOWED' });

  try {
    const auth = req.headers.authorization;
    if (!auth || !auth.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'FRONTEND_SESSION_INVALID' });
    }
    const session = await deps.validateSession(auth.substring(7));
    if (!session.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      return res.status(session.error ? 503 : 401).json({ success: false, authenticated: false, error: session.error ? 'UNAVAILABLE' : 'FRONTEND_SESSION_INVALID' });
    }
    if (!(await deps.isAdmin(session.userDid))) return res.status(403).json({ success: false, error: 'NOT_ADMIN' });
    return res.status(200).json({ success: true, usage: await deps.readUsage() });
  } catch (error) {
    console.error('❌ [Usage] Request failed:', (error && error.message) || error);
    return res.status(503).json({ success: false, error: error && error.code === 'NOT_SET_UP' ? 'NOT_SET_UP' : 'UNAVAILABLE' });
  }
}

module.exports = (req, res) => handleUsage(req, res);
module.exports.handleUsage = handleUsage;
