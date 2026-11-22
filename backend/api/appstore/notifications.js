/**
 * App Store Server Notifications V2 (24 §4.4, §5.7). App Store Connect sends the
 * Production and Sandbox notifications here (App Information → App Store
 * Server Notifications, Version 2).
 *
 * POST { signedPayload } from Apple. No session: the payload is signed by
 * Apple and verified against the embedded root. Answers:
 *   200 { success:true }                    applied, ignored (a type or product that
 *                                           doesn't change the badge, a refund of an
 *                                           earlier charge of a subscription that still
 *                                           stands), or a duplicate
 *   400 { success:false, code:'invalid' }   the payload didn't verify (Apple retries a
 *                                           genuine one 5 times over about 6.5 days: time to fix config)
 *   503 { success:false, code:'not_configured' | 'retry' }  no App Store or Supabase config,
 *                                           or OCSP couldn't be reached
 *   500 { success:false }                   a database error (Apple retries)
 * Never logs a JWS or a token.
 *
 * `handleNotification(req, res, deps)` takes its dependencies, and the live
 * ones are built on the first request, so scripts/check-appstore.mjs loads
 * this file without Supabase or the Apple library.
 */

const { entitlementFromApple, isEarlierPeriod, ownerFor, IGNORED_TYPES, isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');

const MAX_PAYLOAD = 64 * 1024;

async function handleNotification(req, res, deps) {
  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }
  if (!deps.configured) {
    return res.status(503).json({ success: false, code: 'not_configured', error: 'App Store support is not set up here' });
  }
  const signedPayload = req.body && req.body.signedPayload;
  if (typeof signedPayload !== 'string' || signedPayload.length > MAX_PAYLOAD) {
    return res.status(400).json({ success: false, code: 'invalid' });
  }

  let n;
  let environment;
  try {
    ({ value: n, environment } = await deps.verify('notification', signedPayload));
  } catch (e) {
    return res.status(e && e.retryable ? 503 : 400).json({ success: false, code: e && e.retryable ? 'retry' : 'invalid' });
  }

  try {
    const uuid = n.notificationUUID;
    if ((await deps.appleDb.notificationState(uuid)) === 'done') {
      return res.status(200).json({ success: true, duplicate: true });
    }
    await deps.appleDb.recordNotification(n, environment);

    let otid = null;
    const data = n.data || {};
    if (!IGNORED_TYPES.has(n.notificationType) && data.signedTransactionInfo) {
      const { value: tx } = await deps.verify('transaction', data.signedTransactionInfo, { environment });
      const renewal = data.signedRenewalInfo
        ? (await deps.verify('renewal', data.signedRenewalInfo, { environment })).value
        : null;
      const e = entitlementFromApple({
        type: n.notificationType, subtype: n.subtype, status: data.status, tx, renewal,
        signedAt: n.signedDate, nowMs: deps.now(), sandboxBadges: deps.cfg.sandboxBadges,
      });
      if (!e.ignore) {
        otid = e.externalId;
        const tokenDid = e.token ? await deps.appleDb.didForToken(e.token) : null;
        const existing = await deps.entitlements.byExternalId('apple', e.externalId);
        // Apple refunding (or giving back) an earlier charge of a subscription
        // that still stands leaves the row as it is (lib/appstore.js#isEarlierPeriod).
        const earlier = isEarlierPeriod({
          type: n.notificationType, status: data.status, revoked: tx.revocationDate != null, expiresAt: e.expiresAt, existing,
        });
        if (!earlier) {
          await deps.entitlements.apply({ ...e, did: ownerFor({ tokenDid, existingDid: existing && existing.did }) });
        }
      }
    }
    await deps.appleDb.markProcessed(uuid, otid);
    return res.status(200).json({ success: true });
  } catch (error) {
    if (error && error.retryable) return res.status(503).json({ success: false, code: 'retry' });
    console.error('❌ [App Store notification]', n && n.notificationType, error && error.message);
    return res.status(500).json({ success: false });
  }
}

function liveDeps() {
  const { makeVerify, liveVerifiers } = require('../../lib/appstore');
  const { liveStore } = require('../../lib/supporters');
  const { liveAppleDb } = require('../../lib/appstore-db');
  const cfg = appStoreConfig();
  const configured = isAppStoreConfigured(cfg) && !!require('../../lib/supabase').getSupabaseClient();
  return {
    configured,
    cfg,
    verify: configured ? makeVerify(liveVerifiers(cfg)) : null,
    entitlements: liveStore(),
    appleDb: liveAppleDb(),
    now: () => Date.now(),
  };
}

let deps = null;
module.exports = (req, res) => handleNotification(req, res, (deps = deps || liveDeps()));
module.exports.handleNotification = handleNotification;
