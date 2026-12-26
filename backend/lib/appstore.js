/**
 * App Store supporters: verifying Apple's signed data and turning it into a
 * supporter entitlement (docs/SUPPORTERS.md "App Store (iOS)";
 * docs/ios/port/24-supporters-storekit.md §4–§5).
 *
 * Config (env):
 *   APPSTORE_BUNDLE_ID        to.atpota.tracker (required)
 *   APPSTORE_APP_APPLE_ID     the app's numeric Apple ID from App Store Connect
 *                             (required: the Production verifier checks it)
 *   APPSTORE_ONLINE_CHECKS    'false' turns off OCSP revocation checks (default on)
 *   APPSTORE_SANDBOX_BADGES   'true' lets Sandbox purchases light the public badge
 *                             (TestFlight, App Review). Default off. Only on a backend
 *                             with its own Supabase project: the writer decides a
 *                             row's `counts`, and the public view reads it alone.
 *   APPSTORE_ISSUER_ID, APPSTORE_KEY_ID, APPSTORE_PRIVATE_KEY
 *                             optional In-App Purchase key (App Store Server API):
 *                             Set App Account Token, test notifications, recovery.
 *
 * The pure functions (entitlementFromApple, claimFor, ownerFor, isAccountToken)
 * do no I/O; @apple/app-store-server-library is required lazily, so
 * scripts/check-appstore.mjs and scripts/check-referrals.mjs load this file
 * without it.
 */

const { createHash } = require('node:crypto');
const { APPLE_ROOT_CA_G3_BASE64, APPLE_ROOT_CA_G3_SHA256 } = require('./apple-roots');

const PRODUCT_TIERS = {
  'to.atpota.tracker.supporter.monthly': 'monthly',
  'to.atpota.tracker.supporter.yearly': 'yearly',
};
// data.status in a V2 notification (Apple's `status`): 1 active, 2 expired,
// 3 billing retry, 4 billing grace period, 5 revoked.
const STATUS_STATE = { 1: 'active', 2: 'expired', 3: 'billing_retry', 4: 'grace', 5: 'revoked' };
// Notification types that never change a supporter's standing here.
const IGNORED_TYPES = new Set([
  'TEST', 'CONSUMPTION_REQUEST', 'PRICE_INCREASE', 'RENEWAL_EXTENSION', 'REFUND_DECLINED',
  'EXTERNAL_PURCHASE_TOKEN', 'METADATA_UPDATE', 'MIGRATION', 'PRICE_CHANGE', 'RESCIND_CONSENT',
  'ONE_TIME_CHARGE',
]);
const TOKEN_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
// The library's VerificationStatus values (dist/jws_verification.d.ts, 3.1.0).
const V = {
  OK: 0, VERIFICATION_FAILURE: 1, RETRYABLE_VERIFICATION_FAILURE: 2, INVALID_APP_IDENTIFIER: 3,
  INVALID_ENVIRONMENT: 4, INVALID_CHAIN_LENGTH: 5, INVALID_CERTIFICATE: 6, FAILURE: 7,
};
const V_NAME = Object.fromEntries(Object.entries(V).map(([k, v]) => [v, k]));

function appStoreConfig(env = process.env) {
  const appAppleId = env.APPSTORE_APP_APPLE_ID ? Number(env.APPSTORE_APP_APPLE_ID) : null;
  return {
    bundleId: env.APPSTORE_BUNDLE_ID || '',
    appAppleId: Number.isSafeInteger(appAppleId) && appAppleId > 0 ? appAppleId : null,
    onlineChecks: env.APPSTORE_ONLINE_CHECKS !== 'false',
    sandboxBadges: env.APPSTORE_SANDBOX_BADGES === 'true',
    api: env.APPSTORE_ISSUER_ID && env.APPSTORE_KEY_ID && env.APPSTORE_PRIVATE_KEY
      ? { issuerId: env.APPSTORE_ISSUER_ID, keyId: env.APPSTORE_KEY_ID, privateKey: env.APPSTORE_PRIVATE_KEY.replace(/\\n/g, '\n') }
      : null,
  };
}

const isAppStoreConfigured = (cfg = appStoreConfig()) => !!(cfg.bundleId && cfg.appAppleId);

/** A lower-cased UUID, or null. Apple returns app account tokens lower-case. */
function isAccountToken(v) {
  return typeof v === 'string' && TOKEN_RE.test(v.toLowerCase()) ? v.toLowerCase() : null;
}

/**
 * The entitlement an App Store transaction describes, or `{ ignore }`.
 * `tx` / `renewal` are the library's decoded JWSTransactionDecodedPayload and
 * JWSRenewalInfoDecodedPayload; `type`/`subtype`/`status` come from a
 * notification (absent on the verify path); `signedAt` orders events.
 *
 * State, first match: a revocationDate (unless the notification is
 * REFUND_REVERSED, which reinstates whatever the transaction still says),
 * then REFUND / REVOKE, then data.status, then the type, then renewal info,
 * then the expiry.
 */
function entitlementFromApple({ type = null, subtype = null, status = null, tx, renewal = null, signedAt, nowMs, sandboxBadges = false }) {
  if (!tx || !tx.originalTransactionId) return { ignore: 'no_transaction' };
  const tier = PRODUCT_TIERS[tx.productId];
  if (!tier) return { ignore: 'not_ours' };
  // Only the purchaser's own copy: not a Family Sharing copy, nor a seat an
  // organization assigned (ASSIGNED, multiseat, API 1.22).
  if (tx.inAppOwnershipType && tx.inAppOwnershipType !== 'PURCHASED') {
    return { ignore: tx.inAppOwnershipType === 'FAMILY_SHARED' ? 'family_shared' : 'not_purchased' };
  }
  // Load-bearing: the library's verifyAndDecodeRenewalInfo checks Apple's
  // signature but not the bundle id, so renewal info is trusted only for the
  // transaction it names (whose bundle id the verifier did check).
  if (renewal && renewal.originalTransactionId !== tx.originalTransactionId) renewal = null;

  let state;
  if (tx.revocationDate != null && type !== 'REFUND_REVERSED') state = tx.revocationType === 'FAMILY_REVOKE' ? 'revoked' : 'refunded';
  else if (type === 'REFUND') state = 'refunded';
  else if (type === 'REVOKE') state = 'revoked';
  else if (STATUS_STATE[status]) state = STATUS_STATE[status];
  else if (type === 'EXPIRED') state = 'expired';
  else if (type === 'GRACE_PERIOD_EXPIRED') state = 'billing_retry';
  else if (type === 'DID_FAIL_TO_RENEW') state = subtype === 'GRACE_PERIOD' ? 'grace' : 'billing_retry';
  else if (renewal && renewal.isInBillingRetryPeriod) state = renewal.gracePeriodExpiresDate > nowMs ? 'grace' : 'billing_retry';
  else state = tx.expiresDate > nowMs ? 'active' : 'expired';

  const environment = tx.environment || null;
  return {
    provider: 'apple',
    externalId: String(tx.originalTransactionId),
    productId: tx.productId,
    tier,
    state,
    environment,
    counts: environment === 'Production' || (environment === 'Sandbox' && sandboxBadges),
    expiresAt: tx.expiresDate ?? null,
    graceExpiresAt: state === 'grace' ? renewal?.gracePeriodExpiresDate ?? null : null,
    willRenew: renewal ? renewal.autoRenewStatus === 1 : null,
    signedAt: signedAt ?? tx.signedDate ?? null,
    token: isAccountToken(tx.appAccountToken) || isAccountToken(renewal?.appAccountToken),
  };
}

/**
 * Who a verify call may attach the transaction to. The session's DID only:
 * a token the backend issued to another DID, or a row another DID already
 * holds, is a conflict (409 other_account), never a move. A purchase that
 * carries a `token` we don't know and that nobody holds was a deleted
 * account's: unclaimed, unless the person asked for it (`claim`, Restore).
 */
function claimFor({ sessionDid, tokenDid, existingDid, token = null, claim = false }) {
  if (tokenDid) return tokenDid === sessionDid ? { did: sessionDid, claimed: false } : { conflict: 'other_account' };
  if (existingDid && existingDid !== sessionDid) return { conflict: 'other_account' };
  if (token && !existingDid && claim !== true) return { unclaimed: true };
  return { did: sessionDid, claimed: !existingDid };
}

/** Who a notification's transaction belongs to: its token's DID, else the row's, else nobody yet. */
const ownerFor = ({ tokenDid, existingDid }) => tokenDid || existingDid || null;

/** True when the embedded root is Apple Root CA - G3 (checked by the check script). */
function rootFingerprintOk() {
  const der = Buffer.from(APPLE_ROOT_CA_G3_BASE64, 'base64');
  return createHash('sha256').update(der).digest('hex') === APPLE_ROOT_CA_G3_SHA256;
}

/**
 * `verify(kind, jws)` → `{ value, environment }`. Tries Production first and
 * Sandbox when Production says INVALID_ENVIRONMENT (Apple's pattern), or, for
 * a notification, INVALID_APP_IDENTIFIER: a Sandbox notification carries no
 * appAppleId, and the library's Production verifier checks that before the
 * environment. The Sandbox verifier still checks the signature, the bundle id
 * and the environment. Never builds an Xcode or LocalTesting verifier, which
 * skip signature checks. A failure throws with `status` (the last verifier's),
 * `statuses` (each verifier's, by name, for the logs) and `retryable` (OCSP
 * network trouble: answer 503, not 400).
 */
function makeVerify(verifiers) {
  const call = (v, kind, jws) => {
    if (kind === 'notification') return v.verifyAndDecodeNotification(jws);
    if (kind === 'transaction') return v.verifyAndDecodeTransaction(jws);
    if (kind === 'renewal') return v.verifyAndDecodeRenewalInfo(jws);
    throw new Error(`Unknown kind ${kind}`);
  };
  return async function verify(kind, jws, { environment } = {}) {
    const order = environment === 'Sandbox' ? ['Sandbox'] : environment === 'Production' ? ['Production'] : ['Production', 'Sandbox'];
    let last;
    const statuses = [];
    for (const env of order) {
      const v = verifiers[env];
      if (!v) continue;
      try {
        return { value: await call(v, kind, jws), environment: env };
      } catch (e) {
        last = e;
        statuses.push(`${env}:${V_NAME[e && e.status] || 'ERROR'}`);
        const otherEnv = e && (e.status === V.INVALID_ENVIRONMENT || (kind === 'notification' && e.status === V.INVALID_APP_IDENTIFIER));
        if (otherEnv) continue;
        break;
      }
    }
    const err = new Error('Apple signed data did not verify');
    err.status = last?.status ?? V.VERIFICATION_FAILURE;
    err.statuses = statuses;
    err.retryable = last?.status === V.RETRYABLE_VERIFICATION_FAILURE;
    throw err;
  };
}

/** The live verifiers (Production needs the app's Apple ID). */
function liveVerifiers(cfg = appStoreConfig()) {
  const { SignedDataVerifier, Environment } = require('@apple/app-store-server-library');
  const roots = [Buffer.from(APPLE_ROOT_CA_G3_BASE64, 'base64')];
  return {
    Production: new SignedDataVerifier(roots, cfg.onlineChecks, Environment.PRODUCTION, cfg.bundleId, cfg.appAppleId),
    Sandbox: new SignedDataVerifier(roots, cfg.onlineChecks, Environment.SANDBOX, cfg.bundleId),
  };
}

/** An App Store Server API client for `environment`, or null without the In-App Purchase key. */
function apiClient(environment, cfg = appStoreConfig()) {
  if (!cfg.api) return null;
  const { AppStoreServerAPIClient, Environment } = require('@apple/app-store-server-library');
  const env = environment === 'Sandbox' ? Environment.SANDBOX : Environment.PRODUCTION;
  return new AppStoreServerAPIClient(cfg.api.privateKey, cfg.api.keyId, cfg.api.issuerId, cfg.bundleId, env);
}

module.exports = {
  PRODUCT_TIERS,
  STATUS_STATE,
  IGNORED_TYPES,
  V,
  appStoreConfig,
  isAppStoreConfigured,
  isAccountToken,
  entitlementFromApple,
  claimFor,
  ownerFor,
  rootFingerprintOk,
  makeVerify,
  liveVerifiers,
  apiClient,
};
