/**
 * Cross-member read of a shared space.
 *
 * POST with the frontend session token (Bearer) and { space, collections[],
 * dids? }. We get a space credential for this user (see lib/spaces.js), ask the
 * space host for its writer set (unless `dids` names the repos), and pull each
 * writer's space repo directly from its host. The result is the assembled view
 * the frontend uses in place of an AppView query.
 *
 * Why the backend and not the browser: a space credential is bound to a P-256
 * key the requester holds, and every request carries a signature made with it.
 * The confidential client already has the user's OAuth session and can reuse
 * one credential across the whole space for its life (10 minutes by default).
 *
 * Why not the Jetstream consumer / Supabase AppView: permissioned repos are
 * deliberately non-rebroadcastable — there is no relay and no firehose for
 * them. Private data can only be assembled by pulling from each member's host,
 * which is exactly what this does.
 *
 * Response: { success, data: { records, members, partial, failures } }
 *   partial=true means at least one member's host failed; the caller should say
 *   so rather than present an incomplete view as complete.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { readSpace, parseSpaceUri, evictCredentials } = require('../../lib/spaces');
const { hostErrorCode } = require('../../lib/host-answer');

const MAX_COLLECTIONS = 8;
// The function is stopped at 30 s (vercel.json). What hasn't come by this long
// after the request did, its session included, is unread.
const READ_MS = 25 * 1000;

module.exports = async (req, res) => {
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

  const until = Date.now() + READ_MS;
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, error: 'Missing authorization' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7), { cached: true });
    if (!validation.userDid) {
      return res.status(validation.error ? 503 : 401).json({ success: false, authenticated: false });
    }
    const userDid = validation.userDid;

    const body = req.body || {};
    const space = String(body.space || '').trim();
    const parsed = parseSpaceUri(space);
    if (!parsed) {
      return res.status(400).json({ success: false, error: 'A valid space URI is required' });
    }

    const collections = (Array.isArray(body.collections) ? body.collections : [body.collection])
      .filter((c) => typeof c === 'string' && c.includes('.'))
      .slice(0, MAX_COLLECTIONS);
    if (!collections.length) {
      return res.status(400).json({ success: false, error: 'At least one collection is required' });
    }
    const dids = Array.isArray(body.dids)
      ? body.dids.filter((d) => typeof d === 'string' && d.startsWith('did:')).slice(0, 500)
      : null;

    const session = await oauthClient.restoreSession(userDid);
    if (!session) {
      return res.status(401).json({
        success: false,
        error: 'OAuth session missing. Automatic re-authentication required.',
        code: 'OAUTH_SESSION_MISSING',
      });
    }

    // One credential and one writer list for every collection asked for.
    const { records, members, partial, failures } = await readSpace(session, userDid, parsed.spaceUri, collections, {
      dids,
      until,
    });

    return res.json({
      success: true,
      data: { space: parsed.spaceUri, records, members, partial, failures },
    });
  } catch (error) {
    // A rejected credential is the one failure worth clearing state for: the
    // next request re-mints instead of replaying a credential the authority has
    // stopped honouring (a member was removed, or the space was deleted).
    if (error.status === 401 || error.status === 403) {
      try {
        const v = await frontendSessionStore.validateWithDetails(
          (req.headers.authorization || '').substring(7),
          { cached: true },
        );
        if (v.userDid) evictCredentials(v.userDid);
      } catch {}
    }
    const status = error.status || 500;
    console.error(`❌ [Spaces] read failed (${status}):`, error.message);
    return res.status(status).json({ success: false, error: error.message, code: hostErrorCode(error.error) });
  }
};
