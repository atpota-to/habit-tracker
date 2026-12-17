/**
 * The app account token for the signed-in DID (docs/SUPPORTERS.md "App Store
 * (iOS)"): a random UUID the backend issues once per DID and keeps in
 * trackerapp_appstore_accounts (sql/027). The iOS app passes it to its
 * purchase as `.appAccountToken`, and Apple returns it in every transaction
 * and notification, which is how a notification names its DID. Only this
 * endpoint, behind the session, ever binds a token to a DID, so a client
 * can't claim someone else's.
 *
 * POST, Bearer session token. Answers:
 *   200 { success:true, appAccountToken }       the DID's token (lower-case UUID)
 *   401 { success:false, authenticated:false }  no or invalid session
 *   503 { success:false, authenticated:false }  the session store failed (retry)
 *   503 { success:false, code:'not_configured' } no App Store or Supabase config
 *   503 { success:false, code:'retry' }         the token couldn't be read or written
 *
 * `handleAccountToken(req, res, deps)` takes its dependencies, so
 * scripts/check-appstore.mjs drives it without Supabase; the live ones are
 * built on the first request.
 */

const { isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');

async function handleAccountToken(req, res, deps) {
  if (req.method === 'OPTIONS') return res.status(200).end();
  if (req.method !== 'POST') return res.status(405).json({ success: false, error: 'Method not allowed' });
  if (!deps.configured) return res.status(503).json({ success: false, code: 'not_configured' });
  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Bearer ')) return res.status(401).json({ success: false, authenticated: false });
  const session = await deps.validateSession(auth.substring(7));
  if (!session.userDid) return res.status(session.error ? 503 : 401).json({ success: false, authenticated: false });
  try {
    return res.status(200).json({ success: true, appAccountToken: await deps.appleDb.tokenFor(session.userDid) });
  } catch (error) {
    console.error('❌ [App Store account token]', error && error.message);
    return res.status(503).json({ success: false, code: 'retry' });
  }
}

function liveDeps() {
  const { liveAppleDb } = require('../../lib/appstore-db');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  return {
    configured: isAppStoreConfigured(appStoreConfig()) && !!require('../../lib/supabase').getSupabaseClient(),
    appleDb: liveAppleDb(),
    validateSession: (t) => frontendSessionStore.validateWithDetails(t),
  };
}

let deps = null;
module.exports = (req, res) => handleAccountToken(req, res, (deps = deps || liveDeps()));
module.exports.handleAccountToken = handleAccountToken;
