/**
 * POST /account/terms: the signed-in account accepts the terms and the
 * privacy policy (D-40; lib/account-terms.js, sql/034, docs/EMAIL.md).
 *
 * Takes `Authorization: Bearer <session token>` (never a query, a form, a
 * body or a cookie), and acts only on that session's account: no body names
 * a DID, and no body carries an address.
 *
 *   POST { version, policyDate, client?, news? }
 *     Keeps that the account accepted that version (the first acceptance of
 *     a version stands). `news: true` is the newsletter's tick on the terms
 *     step: it turns the newsletter on where an address is kept for the
 *     account (lib/account-email.js#setEmailChoices), and is otherwise
 *     dropped, since there is nowhere to send to. Never `false`: accepting
 *     the terms turns nothing off.
 *       200 { success:true, accepted, news }
 *         accepted  the newest version now kept
 *         news      whether the newsletter was turned on by this call
 *
 *   400 BAD_REQUEST · 405 METHOD_NOT_ALLOWED · 415 UNSUPPORTED_MEDIA_TYPE
 *   401 FRONTEND_SESSION_INVALID | DATA_DELETED
 *   503 not_configured               nowhere to keep it (no Supabase, sql/034
 *                                    not applied)
 *   503 VALIDATION_TRANSIENT_ERROR | STORE_FAILED   try again
 * Logs the code, never the token or the account.
 *
 * `handleTerms(req, res, deps)` takes its dependencies, so
 * scripts/check-account-terms.mjs drives it without Supabase.
 */

const terms = require('../../lib/account-terms');

const isJson = (type) => /^application\/json\s*(;|$)/i.test(String(type || ''));

async function handleTerms(req, res, deps) {
  const refuse = (status, code, more = {}) => {
    console.log(`📜 [Account terms] ${status} ${code}`);
    return res.status(status).json({ success: false, code, ...(status === 401 ? { authenticated: false } : {}), ...more });
  };
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    return res.status(200).end();
  }
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') return refuse(405, 'METHOD_NOT_ALLOWED');
  if (!isJson(req.headers['content-type'])) return refuse(415, 'UNSUPPORTED_MEDIA_TYPE');
  if (!deps.db) return refuse(503, 'not_configured');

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
  try {
    body = req.body; // Vercel parses it here, and throws when it isn't JSON
  } catch {
    body = null;
  }
  if (!body || typeof body !== 'object' || Array.isArray(body)) return refuse(400, 'BAD_REQUEST');

  try {
    const asked = terms.validAcceptance(body);
    if (asked.error) return refuse(400, 'BAD_REQUEST', { error: asked.error });
    // The newsletter first: both are safe to send again, and an acceptance
    // kept without the choice beside it would never be asked for it again.
    // A failure to keep the choice fails the call, so the step asks again.
    let news = false;
    if (asked.news === true && deps.emailEnabled) {
      news = !!(await deps.setEmailChoices(did, { news: true }));
    }
    await terms.recordAcceptance(deps.db, did, asked);
    const now = await terms.acceptedVersion(deps.db, did);
    console.log(`📜 [Account terms] 200 v${asked.version} ${asked.client}`);
    return res.status(200).json({ success: true, accepted: now.known ? Math.max(now.version, asked.version) : asked.version, news });
  } catch (error) {
    if (error instanceof terms.TermsError) {
      return refuse(503, error.code === 'not_configured' ? 'not_configured' : 'STORE_FAILED');
    }
    console.error('❌ [Account terms]', error && error.message);
    return refuse(503, 'STORE_FAILED');
  }
}

function liveDeps() {
  const { getSupabaseClient } = require('../../lib/supabase');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const { setEmailChoices } = require('../../lib/account-email');
  const config = require('../../lib/config');
  return {
    db: getSupabaseClient(),
    emailEnabled: config.emailEnabled === true,
    validateSession: (t) => frontendSessionStore.validateWithDetails(t), // the table, never the cache
    setEmailChoices,
  };
}

module.exports = (req, res) => handleTerms(req, res, liveDeps());
module.exports.handleTerms = handleTerms;
