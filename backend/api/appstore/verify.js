/**
 * The app posts a subscription it bought (or found) so the badge shows at
 * once instead of waiting for Apple's notification (24 §4.2, §5.7).
 *
 * POST, Bearer session token, JSON { signedTransaction, signedRenewalInfo? }
 * (StoreKit's VerificationResult.jwsRepresentation). The DID is the
 * session's, never the body's. Answers:
 *   200 { success:true, supporter }            applied (or older than what is stored, or
 *                                              of an earlier period than the stored one)
 *   400 { success:false, code:'invalid' }      didn't verify, or isn't a JWS
 *   401 { success:false, authenticated:false } no or invalid session (503 when the
 *                                              session store failed: retry)
 *   409 { success:false, code:'other_account' } the subscription belongs to another DID
 *   422 { success:false, code:'not_ours'|'family_shared'|'not_purchased'|'superseded'|'no_transaction' }
 *   503 { success:false, code:'not_configured'|'retry' }  no App Store config or no
 *                                              Supabase here (checked first, before the
 *                                              session, which needs Supabase too), or
 *                                              OCSP couldn't be reached
 *   500 { success:false }                      a database error
 * Never logs a JWS or a token.
 *
 * `handleVerify(req, res, deps)` takes its dependencies, and the live ones are
 * built on the first request, so scripts/check-appstore.mjs loads this file
 * without Supabase or the Apple library.
 */

const { entitlementFromApple, isEarlierPeriod, claimFor, isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');
const { readSupport } = require('../../lib/supporters');

const MAX_JWS = 16 * 1024;
const jws = (v) => (typeof v === 'string' && v.length <= MAX_JWS && v.split('.').length === 3 ? v : null);

async function handleVerify(req, res, deps) {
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
    const did = session.userDid;

    const signedTransaction = jws(req.body && req.body.signedTransaction);
    if (!signedTransaction) return res.status(400).json({ success: false, code: 'invalid' });
    const signedRenewal = jws(req.body && req.body.signedRenewalInfo);

    let tx;
    let environment;
    let renewal = null;
    try {
      ({ value: tx, environment } = await deps.verify('transaction', signedTransaction));
      if (signedRenewal) renewal = (await deps.verify('renewal', signedRenewal, { environment })).value;
    } catch (e) {
      return res.status(e && e.retryable ? 503 : 400).json({ success: false, code: e && e.retryable ? 'retry' : 'invalid' });
    }

    const nowMs = deps.now();
    const e = entitlementFromApple({ tx, renewal, signedAt: tx.signedDate, nowMs, sandboxBadges: deps.cfg.sandboxBadges });
    if (e.ignore) return res.status(422).json({ success: false, code: e.ignore });

    const tokenDid = e.token ? await deps.appleDb.didForToken(e.token) : null;
    const existing = await deps.entitlements.byExternalId('apple', e.externalId);
    const claim = claimFor({ sessionDid: did, tokenDid, existingDid: existing && existing.did });
    if (claim.conflict) return res.status(409).json({ success: false, code: claim.conflict });

    // A transaction of an earlier period than the one stored says nothing new,
    // however lately Apple signed this copy of it: the row keeps its state and
    // expiry (lib/appstore.js#isEarlierPeriod).
    const earlier = isEarlierPeriod({ expiresAt: e.expiresAt, existing });
    let row = earlier ? null : await deps.entitlements.apply({ ...e, did: claim.did });
    // An event older than the stored one is not applied, and a device's JWS can
    // be older than the notification Apple sent about the same purchase (the
    // notification is signed after the purchase it reports). Who holds the
    // purchase is not an event, though: a row nobody holds still goes to this
    // session, with its newer state left as it is.
    if (!row && !(existing && existing.did)) {
      row = await deps.entitlements.claim('apple', e.externalId, claim.did);
    }
    // Bought outside the app (an offer code in the App Store) or before tokens:
    // stamp this DID's token on it so later notifications name the DID too.
    // Only when this call gave the purchase to this DID.
    if (!e.token && claim.claimed && row && row.did === did && deps.setAppAccountToken) {
      try {
        await deps.setAppAccountToken(environment, e.externalId, await deps.appleDb.tokenFor(did));
      } catch (err) {
        console.warn('⚠️ [App Store verify] Set App Account Token failed:', err && err.message);
      }
    }
    const { supporter } = await readSupport(did, { store: deps.entitlements, nowMs });
    return res.status(200).json({ success: true, supporter });
  } catch (error) {
    console.error('❌ [App Store verify]', error && error.message);
    return res.status(500).json({ success: false });
  }
}

function liveDeps() {
  const { makeVerify, liveVerifiers, apiClient } = require('../../lib/appstore');
  const { liveStore } = require('../../lib/supporters');
  const { liveAppleDb } = require('../../lib/appstore-db');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const cfg = appStoreConfig();
  const configured = isAppStoreConfigured(cfg) && !!require('../../lib/supabase').getSupabaseClient();
  return {
    configured,
    cfg,
    verify: configured ? makeVerify(liveVerifiers(cfg)) : null,
    entitlements: liveStore(),
    appleDb: liveAppleDb(),
    validateSession: (t) => frontendSessionStore.validateWithDetails(t),
    setAppAccountToken: cfg.api
      ? (env, otid, token) => apiClient(env, cfg).setAppAccountToken(otid, { appAccountToken: token })
      : null,
    now: () => Date.now(),
  };
}

let deps = null;
module.exports = (req, res) => handleVerify(req, res, (deps = deps || liveDeps()));
module.exports.handleVerify = handleVerify;
