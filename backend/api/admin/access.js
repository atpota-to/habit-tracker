/**
 * The people with full access (lib/access.js, sql/037, D-55), for an admin.
 *
 * With the frontend session token (Bearer) of an account that is one:
 *
 *   GET  → { success, people: [{ did, role }], anisota }
 *          role is 'admin' or 'member'; anisota how many have it through an
 *          Anisota membership, or null when that can't be said.
 *
 *   POST { did, role: 'admin' | 'member' | null }
 *        → the same shape, as the list now stands. null takes it away.
 *          400 BAD_DID | BAD_ROLE, 409 LAST_ADMIN (the list always keeps one).
 *
 * 403 NOT_ADMIN to anyone else, read afresh from the database at every call.
 * 401 for a session that has ended, 503 when something didn't answer.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { ROLES, isDid, isAdminNow, listPeople, countAnisota, setAccess } = require('../../lib/access');

const LIVE = {
  validateSession: (token) => frontendSessionStore.validateWithDetails(token),
  isAdmin: (did) => isAdminNow(did),
  listPeople: () => listPeople(),
  countAnisota: () => countAnisota(),
  setAccess: (change) => setAccess(change),
};

async function handleAccess(req, res, deps = LIVE) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Cache-Control', 'no-store');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return undefined;
  }
  if (req.method !== 'GET' && req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'METHOD_NOT_ALLOWED' });
  }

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
    const by = session.userDid;
    if (!(await deps.isAdmin(by))) return res.status(403).json({ success: false, error: 'NOT_ADMIN' });

    if (req.method === 'POST') {
      const body = req.body && typeof req.body === 'object' ? req.body : {};
      if (!isDid(body.did)) return res.status(400).json({ success: false, error: 'BAD_DID' });
      // null and nothing else takes it away: a request that left the role out does neither.
      if (body.role !== null && !ROLES.includes(body.role)) return res.status(400).json({ success: false, error: 'BAD_ROLE' });
      const said = await deps.setAccess({ did: body.did, role: body.role, by });
      if (said === 'not_admin') return res.status(403).json({ success: false, error: 'NOT_ADMIN' });
      if (said === 'last_admin') return res.status(409).json({ success: false, error: 'LAST_ADMIN' });
      // Who did what, in the server's log: account IDs only, which are public.
      console.log(`[Access] ${by} set ${body.did} to ${body.role || 'none'}`);
    }

    const [people, anisota] = await Promise.all([deps.listPeople(), deps.countAnisota().catch(() => null)]);
    return res.status(200).json({ success: true, people, anisota });
  } catch (error) {
    console.error('❌ [Access] Request failed:', (error && error.message) || error);
    return res.status(503).json({ success: false, error: 'UNAVAILABLE' });
  }
}

module.exports = (req, res) => handleAccess(req, res);
module.exports.handleAccess = handleAccess;
