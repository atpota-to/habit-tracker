/**
 * The app account token for the signed-in DID (24 §4.2, §5.7): a random UUID the
 * backend issues once per DID and keeps in trackerapp_appstore_accounts. The
 * app passes it to Product.purchase as .appAccountToken, and Apple returns it
 * in every transaction and notification, which is how a notification names
 * its DID. Only this endpoint, behind the session, ever binds a token to a
 * DID, so a client can't claim someone else's.
 *
 * POST with the frontend session token (Bearer). Answers:
 *   200 { success:true, appAccountToken }          the DID's one token (lower-case UUID)
 *   401 { success:false, authenticated:false }     no or invalid session
 *   503 { success:false, code:'not_configured' }   no App Store config or no Supabase here
 *                                                  (checked first, before the session,
 *                                                  which needs Supabase too)
 *   503 { success:false, authenticated:false }     a transient session-store failure (retry)
 *   503 { success:false, code:'retry' }            the token couldn't be read or stored
 *
 * `handleAccountToken(req, res, deps)` takes its dependencies, and the live
 * ones are built on the first request, so scripts/check-appstore.mjs loads
 * this file without Supabase.
 */

const { isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');

async function handleAccountToken(req, res, deps) {
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    return res.status(200).end();
  }
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }
  if (!deps.configured) {
    return res.status(503).json({ success: false, code: 'not_configured', error: 'App Store support is not set up here' });
  }

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'Missing authorization' });
    }
    const session = await deps.validateSession(authHeader.substring(7));
    if (!session.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      return res.status(session.error ? 503 : 401).json({ success: false, authenticated: false });
    }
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
