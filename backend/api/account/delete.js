/**
 * Delete what this server keeps about the signed-in account
 * (docs/design/account-deletion.md §9.1; the rules are lib/account-delete.js,
 * the SQL is sql/028). The app deletes the account's records at its host
 * first; this never does.
 *
 * POST, `Authorization: Bearer <session token>` (never a query, a form, a body
 * or a cookie), JSON { did, recordsKept?: true }. Answers after about 35
 * seconds, 80 at most:
 *   200 { success:true, again, recordsLeft, support }  nothing is left here
 *       support: { stripe: 'cancelled'|'pending'|null, billing: [{ provider, renews, until }] },
 *       null when `again` (this session's call had already worked)
 *   400 BAD_REQUEST, 405, 415
 *   401 FRONTEND_SESSION_INVALID
 *   409 WRONG_ACCOUNT | RECORDS_LEFT { collections } | HOST_REFUSES { reason }
 *   503 HOST_UNREACHABLE | VALIDATION_TRANSIENT_ERROR | not_configured
 *   500 SERVER_DELETE_FAILED
 * Logs the code and the counts, never the token or the account.
 *
 * `handleAccountDelete(req, res, deps)` takes its dependencies, so
 * scripts/check-account-delete.mjs drives it without Supabase.
 */

const { deleteAccount, lookAtHost, liveDatabase, DeleteRefused } = require('../../lib/account-delete');

const isJson = (type) => /^application\/json\s*(;|$)/i.test(String(type || ''));

async function handleAccountDelete(req, res, deps) {
  const refuse = (status, code, more = {}) => {
    console.log(`🗑️ [Account delete] ${status} ${code}`);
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
  if (!deps.configured) return refuse(503, 'not_configured');

  const auth = String(req.headers.authorization || '');
  const token = auth.startsWith('Bearer ') ? auth.substring(7) : '';
  if (!token) return refuse(401, 'FRONTEND_SESSION_INVALID');

  let body;
  try {
    body = req.body; // Vercel parses it here, and throws when it isn't JSON
  } catch {
    body = null;
  }
  const { did, recordsKept } = body && typeof body === 'object' ? body : {};
  if (typeof did !== 'string' || !/^did:[a-z0-9]+:.+/.test(did) || !(recordsKept === undefined || typeof recordsKept === 'boolean')) {
    return refuse(400, 'BAD_REQUEST');
  }

  try {
    const { counts, ...answer } = await deleteAccount({ token, did, recordsKept: recordsKept === true }, deps);
    console.log(`🗑️ [Account delete] 200${answer.again ? ' again' : ''}: ${counts.rows} rows of the index, Stripe ${counts.stripe} ${(answer.support && answer.support.stripe) || ''}, collections left ${answer.recordsLeft.length}`);
    return res.status(200).json({ success: true, ...answer });
  } catch (error) {
    if (error instanceof DeleteRefused) return refuse(error.status, error.code, error.more);
    console.error('❌ [Account delete]', error && error.message);
    return refuse(500, 'SERVER_DELETE_FAILED');
  }
}

function liveDeps() {
  const { getSupabaseClient } = require('../../lib/supabase');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const oauthClient = require('../../lib/oauth-client');
  const groupOAuth = require('../../lib/group-oauth');
  const { forgetAccount: forgetNotifyRegistrations } = require('../../lib/space-notify');
  const { pdsFor } = require('../../lib/push');
  const { cancelUnowned } = require('../../lib/stripe');
  return {
    configured: !!getSupabaseClient(),
    validateSession: (t) => frontendSessionStore.validateWithDetails(t), // the table, never the cache
    lookAtHost: (did) => lookAtHost(did, { pdsFor }),
    // Their own, and the groups' they signed this app in as. sql/031 takes the
    // rows of both; the groups' hosts are told here.
    endTokens: (did, options) => Promise.allSettled([
      oauthClient.endTokens(did, options),
      groupOAuth.forgetAllGroupSessions(did, options),
      forgetNotifyRegistrations(did),
    ]),
    ...liveDatabase(getSupabaseClient),
    cancelUnowned,
    now: () => Date.now(),
    sleep: (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
  };
}

let deps = null;
module.exports = (req, res) => handleAccountDelete(req, res, (deps = deps || liveDeps()));
module.exports.handleAccountDelete = handleAccountDelete;
