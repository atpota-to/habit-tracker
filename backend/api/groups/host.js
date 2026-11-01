/**
 * Ask an Open Social group host about the user's groups (POST /groups/host).
 *
 * POST with the frontend session token (Bearer) and JSON { method, params },
 * these methods and these params only (lib/groupHost.js does the calling):
 *
 *   getActorGroups { cursor? }  the groups you are in, on every configured host
 *     -> { groups: [{ did, handle, displayName?, avatar?, url?, memberCount?, host }],
 *          truncated, cursor?, partial, failures: [{ host, code }] }
 *   getGroup { group }          one group as you may see it
 *     -> { host, group: { did, handle, displayName?, description?, url?, avatar?,
 *          deactivated?, viewer?: { member, roles, actions } },
 *          members?: [{ actor: { did, handle?, displayName?, avatar? }, roles }],
 *          spaces?: [{ uri, type, name?, readableBy?, writableBy?, credentialScopes? }] }
 *        (members and spaces only when the host shows them, to members; spaces
 *        only of the app's own type), or { refused: 'unknown-host' }
 *   createSpace { group }       add the app to the group
 *     -> { uri } | { refused: 'unknown-host' | 'deactivated' | 'forbidden' | 'stuck' }
 *
 * Responses: 200 { success: true, data }, or { success: false, code } with
 *   400 bad-request · 401 (no session; the OAuth session is tried three times,
 *   as /oauth/proxy does, before it is called missing) · 403 scope · 404
 *   not_configured (spaces off, or no GROUP_HOSTS) · 429 rate_limited (60 calls
 *   a minute) · 502 host-unreachable, host-error, host-auth, host-misconfigured,
 *   bad-response, service-auth · 503 VALIDATION_TRANSIENT_ERROR (the session
 *   couldn't be checked or restored just now: try again, never a sign-out).
 *   Never a host's text.
 */

const config = require('../../lib/config');
const { createRateLimiter } = require('../../lib/spaces');
const { restoreWithRetry, restorerFor, transientBody } = require('../../lib/restore');
const groupHost = require('../../lib/groupHost');

const CALLS_PER_MINUTE = 60;
const limiter = createRateLimiter({ max: CALLS_PER_MINUTE, windowMs: 60_000 });

// What the check script replaces: the waits between restore tries.
const deps = { sleep: (ms) => new Promise((r) => setTimeout(r, ms)) };

const TRANSIENT = Object.freeze(transientBody());

// The function runs 30 s (vercel.json); a restore's waits never start past this.
const ANSWER_WITHIN_MS = 25_000;

async function handler(req, res) {
  const answerBy = Date.now() + ANSWER_WITHIN_MS;
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  const oauthClient = require('../../lib/oauth-client');
  const { frontendSessionStore } = require('../../lib/oauth-storage');

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, error: 'Missing authorization' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7));
    if (!validation.userDid) {
      if (validation.error) {
        return res.status(503).json({ success: false, authenticated: false, code: 'VALIDATION_TRANSIENT_ERROR' });
      }
      return res.status(401).json({ success: false, authenticated: false });
    }
    const userDid = validation.userDid;

    if (!config.spacesEnabled || config.groupHosts.length === 0) {
      return res.status(404).json({ success: false, code: 'not_configured', error: 'Open Social groups are off on this server' });
    }
    if (!limiter.take(userDid)) {
      return res.status(429).json({ success: false, code: 'rate_limited', error: 'Too many calls. Try again in a minute.' });
    }

    const request = groupHost.validateGroupHostRequest(req.body);
    if (!request.ok) return res.status(400).json({ success: false, code: 'bad-request', error: request.error });

    // A concurrent refresh can leave one restore with nothing for a moment:
    // tried three times, 800 ms and 1600 ms apart (lib/restore.js).
    const restore = restorerFor(oauthClient, userDid);
    const restored = await restoreWithRetry(restore, { deadline: answerBy, sleep: deps.sleep, label: 'Groups' });
    if (restored.transient) return res.status(503).json(TRANSIENT);
    if (!restored.session) {
      return res.status(401).json({
        success: false,
        error: 'OAuth session missing. Automatic re-authentication required.',
        code: 'OAUTH_SESSION_MISSING',
      });
    }

    let data;
    try {
      data = await groupHost.dispatch(restored.session, userDid, request.method, request.params);
    } catch (err) {
      // A token rotated under us: read the winner's and try once more.
      if (!(err instanceof groupHost.GroupHostError) || err.code !== 'session') throw err;
      const again = await restoreWithRetry(restore, { fresh: true, deadline: answerBy, sleep: deps.sleep, label: 'Groups' });
      if (again.transient) return res.status(503).json(TRANSIENT);
      if (!again.session) throw err;
      data = await groupHost.dispatch(again.session, userDid, request.method, request.params);
    }
    return res.json({ success: true, data });
  } catch (error) {
    if (error instanceof groupHost.GroupHostError) {
      if (error.code === 'session') {
        return res.status(401).json({ success: false, code: 'OAUTH_SESSION_MISSING' });
      }
      return res.status(error.status || 502).json({ success: false, code: error.code });
    }
    console.error(`❌ [Groups] host call failed: ${error?.name || 'Error'}`);
    return res.status(500).json({ success: false, code: 'internal' });
  }
}

module.exports = handler;
module.exports.CALLS_PER_MINUTE = CALLS_PER_MINUTE;
module.exports.deps = deps;
