/**
 * The groups on the group host we run (lib/group-census.js, D-70), for the
 * people who look after it: a moderator (lib/moderators.js, D-66) or an admin
 * (lib/access.js, D-55), asked afresh at every call.
 *
 * With the frontend session token (Bearer) of an account that is one:
 *
 *   GET → { success, host, counts: 'ready' | 'unset' | 'failed', at, people,
 *           groups: [{ did, address, since, members, state, public }] }
 *
 * Counts and no more: never who is in a group, who runs it or what is in it.
 * It changes nothing, here or on the host.
 *
 * 403 NOT_STAFF to anyone else, 404 NO_HOST where the groups started here are
 * on somebody else's host, 401 for a session that has ended, 503 when the host
 * or the database didn't answer.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { isModerator } = require('../../lib/moderators');
const { isAdminNow } = require('../../lib/access');
const { isOurHost, hostedGroups } = require('../../lib/group-census');

const LIVE = {
  validateSession: (token) => frontendSessionStore.validateWithDetails(token),
  isModerator: (did) => isModerator(did),
  isAdmin: (did) => isAdminNow(did),
  settings: () => {
    const config = require('../../lib/config');
    return { groupHostUrl: config.groupHostUrl, frontendUrl: config.frontendUrl, key: config.groupCensusKey };
  },
  hostedGroups: (settings) => hostedGroups(settings),
};

async function handleHostedGroups(req, res, deps = LIVE) {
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
    const by = session.userDid;
    if (!deps.isModerator(by) && !(await deps.isAdmin(by))) return res.status(403).json({ success: false, error: 'NOT_STAFF' });

    const settings = deps.settings();
    if (!isOurHost(settings)) return res.status(404).json({ success: false, error: 'NO_HOST' });
    return res.status(200).json({ success: true, ...(await deps.hostedGroups(settings)) });
  } catch (error) {
    console.error('❌ [Hosted groups] Request failed:', (error && error.message) || error);
    return res.status(503).json({ success: false, error: 'UNAVAILABLE' });
  }
}

module.exports = (req, res) => handleHostedGroups(req, res);
module.exports.handleHostedGroups = handleHostedGroups;
