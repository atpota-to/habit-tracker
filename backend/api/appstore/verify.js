/**
 * The iOS app posts a subscription it bought (or found) so the badge shows at
 * once instead of waiting for Apple's notification (docs/SUPPORTERS.md "App
 * Store (iOS)").
 *
 * POST, Bearer session token, JSON { signedTransaction, signedRenewalInfo?, claim? }
 * (StoreKit's VerificationResult.jwsRepresentation). The DID is the
 * session's, never the body's. Answers:
 *   200 { success:true, supporter }             applied (or older than what is stored: then
 *                                               only an unclaimed purchase's did is filled);
 *                                               supporter is the union, as /api/stripe/status
 *   200 { success:true, supporter, unclaimed:true }  the purchase carries an ID of an account
 *                                               that isn't here any more (its data was
 *                                               deleted) and nobody holds it: nothing
 *                                               written, `supporter` is the caller's own.
 *                                               `claim: true`, which only Restore sends,
 *                                               claims it (account-deletion.md §9.6)
 *   400 { success:false, code:'invalid' }       didn't verify, or isn't a JWS
 *   401 { success:false, authenticated:false }  no or invalid session (503 when the
 *                                               session store failed: retry)
 *   409 { success:false, code:'other_account' } the subscription belongs to another DID (also
 *                                               one that claimed it after this read it)
 *   422 { success:false, code:'not_ours'|'family_shared'|'not_purchased'|'no_transaction' }
 *   503 { success:false, code:'not_configured'|'retry' }
 *   500 { success:false }                       a database error
 * Never logs a JWS or a token.
 */

const { entitlementFromApple, claimFor, isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');
const { readSupport } = require('../../lib/supporters');

const MAX_JWS = 16 * 1024;
const jws = (v) => (typeof v === 'string' && v.length <= MAX_JWS && v.split('.').length === 3 ? v : null);

async function handleVerify(req, res, deps) {
  if (req.method === 'OPTIONS') return res.status(200).end();
  if (req.method !== 'POST') return res.status(405).json({ success: false, error: 'Method not allowed' });
  if (!deps.configured) return res.status(503).json({ success: false, code: 'not_configured' });

  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Bearer ')) return res.status(401).json({ success: false, authenticated: false });
  const session = await deps.validateSession(auth.substring(7));
  if (!session.userDid) return res.status(session.error ? 503 : 401).json({ success: false, authenticated: false });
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
    console.warn('⚠️ [App Store verify] did not verify:', (e && e.statuses && e.statuses.join(', ')) || (e && e.message));
    return res.status(e && e.retryable ? 503 : 400).json({ success: false, code: e && e.retryable ? 'retry' : 'invalid' });
  }

  try {
    const nowMs = deps.now();
    const e = entitlementFromApple({ tx, renewal, signedAt: tx.signedDate, nowMs, sandboxBadges: deps.cfg.sandboxBadges });
    if (e.ignore) return res.status(422).json({ success: false, code: e.ignore });

    const tokenDid = e.token ? await deps.appleDb.didForToken(e.token) : null;
    const existing = await deps.entitlements.byExternalId('apple', e.externalId);
    const claim = claimFor({
      sessionDid: did, tokenDid, existingDid: existing && existing.did, token: e.token, claim: req.body.claim === true,
    });
    if (claim.conflict) return res.status(409).json({ success: false, code: claim.conflict });
    if (claim.unclaimed) {
      const { supporter } = await readSupport(did, { store: deps.entitlements, nowMs });
      return res.status(200).json({ success: true, supporter, unclaimed: true });
    }

    // A purchase nobody held when it was read is applied without a did, then
    // claimed on its own (the claim fills only an empty did, atomically): an
    // event older than the stored one (the device's JWS can be signed before
    // the notification that stored the row), which apply skips whole, still
    // claims it, and a claim another account won in between is a conflict,
    // never a move. An event whose token names this DID fills it through
    // apply, or through the claim when apply skipped it.
    const held = !!(existing && existing.did);
    let landed = await deps.entitlements.apply({ ...e, did: claim.claimed ? null : claim.did });
    if (claim.claimed || (!landed && !held)) {
      landed = await deps.entitlements.claim('apple', e.externalId, did);
      if (!landed && claim.claimed) {
        const stored = await deps.entitlements.byExternalId('apple', e.externalId);
        if (stored && stored.did && stored.did !== did) return res.status(409).json({ success: false, code: 'other_account' });
      }
    }
    // Bought outside the app (an offer code in the App Store), before tokens, or
    // by an account that was deleted: stamp this DID's token on it so later
    // notifications name the DID too, and the app's own comparison is right.
    if (claim.claimed && landed && deps.setAppAccountToken) {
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
