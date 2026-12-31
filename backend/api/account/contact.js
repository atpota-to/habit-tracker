/**
 * /account/terms and /account/email (vercel.json rewrites both here, with
 * which one in `?what=`): what the signed-in account accepted, and how it can
 * be reached (D-39, D-40; lib/account-contact.js, sql/034, docs/EMAIL.md).
 *
 * Both take `Authorization: Bearer <session token>` (never a query, a form, a
 * body or a cookie), and act only on that session's account: no body names a
 * DID, and no body carries an address.
 *
 *   POST /account/terms  { version, policyDate, client?, news? }
 *     Keeps that the account accepted that version of the terms and privacy
 *     policy (the first acceptance of a version stands). `news: true` also
 *     keeps a yes to news by email. Then, where no address is kept yet and
 *     the sign-in may read one, reads it from the account's host.
 *       200 { success:true, accepted }   the newest version now kept
 *
 *   GET /account/email
 *       200 { success:true, address, confirmed, news, granted }
 *     `address` null when none is kept; `granted` whether this sign-in may
 *     read one (false: it comes with the next sign-in; null: couldn't tell).
 *     Reads it again from the host first, so an address changed there is the
 *     one shown.
 *
 *   POST /account/email  { news: boolean }
 *       200 { success:true, news }
 *
 *   400 BAD_REQUEST · 405 METHOD_NOT_ALLOWED · 415 UNSUPPORTED_MEDIA_TYPE
 *   401 FRONTEND_SESSION_INVALID | DATA_DELETED
 *   503 not_configured               nowhere to keep it (no Supabase, sql/034
 *                                    not applied), or for /account/email, the
 *                                    deployment doesn't ask for addresses
 *                                    (ENABLE_EMAIL)
 *   503 VALIDATION_TRANSIENT_ERROR | STORE_FAILED   try again
 * Logs the code, never the token, the account or an address.
 *
 * `handleContact(req, res, deps)` takes its dependencies, so
 * scripts/check-account-contact.mjs drives it without Supabase.
 */

const contact = require('../../lib/account-contact');
const { allowsEmail } = require('../../lib/scopes');

const isJson = (type) => /^application\/json\s*(;|$)/i.test(String(type || ''));

async function handleContact(req, res, deps) {
  const what = String((req.query && req.query.what) || '');
  const refuse = (status, code, more = {}) => {
    console.log(`✉️ [Account ${what || '?'}] ${status} ${code}`);
    return res.status(status).json({ success: false, code, ...(status === 401 ? { authenticated: false } : {}), ...more });
  };
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    return res.status(200).end();
  }
  res.setHeader('Cache-Control', 'no-store');
  if (what !== 'terms' && what !== 'email') return refuse(404, 'NOT_FOUND');
  const writes = req.method === 'POST';
  if (!(writes || (what === 'email' && req.method === 'GET'))) return refuse(405, 'METHOD_NOT_ALLOWED');
  if (writes && !isJson(req.headers['content-type'])) return refuse(415, 'UNSUPPORTED_MEDIA_TYPE');
  if (!deps.db || (what === 'email' && !deps.emailEnabled)) return refuse(503, 'not_configured');

  const auth = String(req.headers.authorization || '');
  const token = auth.startsWith('Bearer ') ? auth.substring(7) : '';
  if (!token) return refuse(401, 'FRONTEND_SESSION_INVALID');
  const session = await deps.validateSession(token);
  if (!session.userDid) {
    if (session.error) return refuse(503, 'VALIDATION_TRANSIENT_ERROR');
    return refuse(401, session.dataDeleted ? 'DATA_DELETED' : 'FRONTEND_SESSION_INVALID');
  }
  const did = session.userDid;

  let body = null;
  if (writes) {
    try {
      body = req.body; // Vercel parses it here, and throws when it isn't JSON
    } catch {
      body = null;
    }
    if (!body || typeof body !== 'object' || Array.isArray(body)) return refuse(400, 'BAD_REQUEST');
  }

  // The address from the account's host, kept. Bounded, and never an error.
  // Answers whether this sign-in may read one: null when its grant couldn't
  // be read (a blip is never said as "sign in again").
  const refresh = async () => {
    if (!deps.emailEnabled) return false;
    const grant = await deps.grantOf(did).catch(() => null);
    if (!grant || !grant.scope) return null;
    const granted = allowsEmail(grant.scope);
    if (granted) await contact.refreshEmail({ db: deps.db, did, session: grant.session, granted: grant.scope, enabled: true });
    return granted;
  };

  try {
    if (what === 'terms') {
      const asked = contact.validAcceptance(body);
      if (asked.error) return refuse(400, 'BAD_REQUEST', { error: asked.error });
      // The news choice first: both are safe to send again, and an acceptance
      // kept without the choice beside it would never be asked for it again.
      if (asked.news === true && deps.emailEnabled) await contact.setNews(deps.db, did, true);
      await contact.recordAcceptance(deps.db, did, asked);
      if (deps.emailEnabled) {
        const kept = await contact.contactOf(deps.db, did);
        if (kept.known && !kept.address) await refresh();
      }
      const now = await contact.acceptedVersion(deps.db, did);
      console.log(`✉️ [Account terms] 200 v${asked.version} ${asked.client}`);
      return res.status(200).json({ success: true, accepted: now.known ? Math.max(now.version, asked.version) : asked.version });
    }

    if (!writes) {
      const granted = await refresh();
      const kept = await contact.contactOf(deps.db, did);
      if (!kept.known) return refuse(503, kept.missing ? 'not_configured' : 'STORE_FAILED');
      console.log(`✉️ [Account email] 200 ${kept.address ? 'held' : 'none'}`);
      return res.status(200).json({ success: true, address: kept.address, confirmed: kept.confirmed, news: kept.news, granted });
    }

    if (typeof body.news !== 'boolean') return refuse(400, 'BAD_REQUEST');
    await contact.setNews(deps.db, did, body.news);
    console.log('✉️ [Account email] 200 news');
    return res.status(200).json({ success: true, news: body.news });
  } catch (error) {
    if (error instanceof contact.ContactError) {
      return refuse(503, error.code === 'not_configured' ? 'not_configured' : 'STORE_FAILED');
    }
    console.error(`❌ [Account ${what}]`, error && error.message);
    return refuse(503, 'STORE_FAILED');
  }
}

function liveDeps() {
  const { getSupabaseClient } = require('../../lib/supabase');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const oauthClient = require('../../lib/oauth-client');
  const config = require('../../lib/config');
  return {
    db: getSupabaseClient(),
    emailEnabled: config.emailEnabled === true,
    validateSession: (t) => frontendSessionStore.validateWithDetails(t), // the table, never the cache
    // This account's sign-in at its host and what it was granted, or null.
    grantOf: async (did) => {
      const session = await oauthClient.restoreSession(did);
      if (!session) return null;
      return { session, scope: await oauthClient.grantedScope(did, session) };
    },
  };
}

module.exports = (req, res) => handleContact(req, res, liveDeps());
module.exports.handleContact = handleContact;
