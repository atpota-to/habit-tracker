/**
 * App Store supporters: verifying Apple's signed data and turning it into a
 * supporter entitlement (docs/ios/port/24-supporters-storekit.md §5).
 *
 * Config (env):
 *   APPSTORE_BUNDLE_ID        to.atpota.tracker (required)
 *   APPSTORE_APP_APPLE_ID     the app's numeric Apple ID from App Store Connect
 *                             (required: the Production verifier checks it)
 *   APPSTORE_ONLINE_CHECKS    'false' turns off OCSP revocation checks (default on)
 *   APPSTORE_SANDBOX_BADGES   'true' lets Sandbox purchases light the public badge
 *                             (TestFlight, App Review). Default off in production.
 *   APPSTORE_ISSUER_ID, APPSTORE_KEY_ID, APPSTORE_PRIVATE_KEY
 *                             optional In-App Purchase key (App Store Server API):
 *                             Set App Account Token, test notifications, recovery.
 *
 * The pure functions (entitlementFromApple, isEarlierPeriod, claimFor, ownerFor,
 * isAccountToken) take no I/O; the library is required lazily so scripts/check-appstore.mjs
 * loads this file without the backend's dependencies.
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
// Notification types whose transaction is the one charge Apple acted on (it
// refunded it, or gave it back), which need not be the subscription's latest.
const ONE_CHARGE_TYPES = new Set(['REFUND', 'REFUND_REVERSED']);
// data.status values that say the subscription itself still stands: active,
// or in its billing grace period.
const STANDING_STATUSES = new Set([1, 4]);
const TOKEN_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
// The library's VerificationStatus values (jws_verification.d.ts, 3.1.0). The
// check script compares them with the installed library's.
const V = {
  OK: 0, VERIFICATION_FAILURE: 1, RETRYABLE_VERIFICATION_FAILURE: 2, INVALID_APP_IDENTIFIER: 3,
  INVALID_ENVIRONMENT: 4, INVALID_CHAIN_LENGTH: 5, INVALID_CERTIFICATE: 6, FAILURE: 7,
};

const text = (v) => (typeof v === 'string' ? v.trim() : '');

function appStoreConfig(env = process.env) {
  const id = text(env.APPSTORE_APP_APPLE_ID);
  const appAppleId = /^[0-9]+$/.test(id) ? Number(id) : null;
  const issuerId = text(env.APPSTORE_ISSUER_ID);
  const keyId = text(env.APPSTORE_KEY_ID);
  const privateKey = text(env.APPSTORE_PRIVATE_KEY);
  return {
    bundleId: text(env.APPSTORE_BUNDLE_ID),
    appAppleId: Number.isSafeInteger(appAppleId) && appAppleId > 0 ? appAppleId : null,
    onlineChecks: text(env.APPSTORE_ONLINE_CHECKS) !== 'false',
    sandboxBadges: text(env.APPSTORE_SANDBOX_BADGES) === 'true',
    api: issuerId && keyId && privateKey
      ? { issuerId, keyId, privateKey: privateKey.replace(/\\n/g, '\n') }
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
  // A transaction an upgrade replaced: the subscription lives on in the one
  // that replaced it, so this one says nothing about the supporter's standing
  // (its expiry is still ahead, and posted after a refund of the upgrade it
  // would light the badge again).
  if (tx.isUpgraded === true) return { ignore: 'superseded' };
  if (renewal && renewal.originalTransactionId !== tx.originalTransactionId) renewal = null;

  let state;
  if (tx.revocationDate != null) state = tx.revocationType === 'FAMILY_REVOKE' ? 'revoked' : 'refunded';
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
 * Is this event about a paid period EARLIER than the one the stored row
 * holds, so that it must leave the row's state and expiry as they are?
 * `signed_at` can't tell: Apple signs a copy of any transaction when it is
 * asked for, so an old period's JWS can be newer than the stored event.
 *
 *   - From the app (verify; `type` null): whenever the posted transaction
 *     ends before the stored period does. The app is specified to post the
 *     subscription's latest transaction, but the server doesn't rest on it.
 *   - From Apple: only a refund or its reversal (REFUND, REFUND_REVERSED, or
 *     a transaction carrying a revocationDate), which name the one charge
 *     Apple acted on, and only while data.status says the subscription still
 *     stands (1 active, 4 grace). Apple refunding last month's charge doesn't
 *     end a subscription that renewed since. Every other notification
 *     carries the latest transaction and is applied as before.
 *
 * Never when the stored row was itself refunded or revoked: its expiry is of
 * a period that was taken back, and a new purchase can end sooner than it.
 *
 * "Earlier" is read from expiresDate. The two products sit at one level of
 * the subscription group (24 §3.1), so a change of plan takes effect at a
 * renewal and a later period always ends later. With levels, an upgrade from
 * the yearly to a shorter plan would start a period that ends sooner; revisit
 * this rule before giving the products different levels.
 */
function isEarlierPeriod({ type = null, status = null, revoked = false, expiresAt, existing }) {
  if (!existing || existing.expires_at == null || expiresAt == null) return false;
  if (existing.state === 'refunded' || existing.state === 'revoked') return false;
  if (!(expiresAt < new Date(existing.expires_at).getTime())) return false;
  if (type == null && status == null) return true;
  return (ONE_CHARGE_TYPES.has(type) || revoked) && STANDING_STATUSES.has(status);
}

/**
 * Who a verify call may attach the transaction to. The session's DID only:
 * a token the backend issued to another DID, or a row another DID already
 * holds, is a conflict (409 other_account), never a move.
 */
function claimFor({ sessionDid, tokenDid, existingDid }) {
  if (tokenDid) return tokenDid === sessionDid ? { did: sessionDid, claimed: false } : { conflict: 'other_account' };
  if (existingDid && existingDid !== sessionDid) return { conflict: 'other_account' };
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
 * skip signature checks. Errors carry `retryable` (OCSP network trouble) for a 503.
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
    for (const env of order) {
      const v = verifiers[env];
      if (!v) continue;
      try {
        return { value: await call(v, kind, jws), environment: env };
      } catch (e) {
        last = e;
        const otherEnv = e && (e.status === V.INVALID_ENVIRONMENT || (kind === 'notification' && e.status === V.INVALID_APP_IDENTIFIER));
        if (otherEnv) continue;
        break;
      }
    }
    const err = new Error('Apple signed data did not verify');
    err.status = last?.status ?? V.VERIFICATION_FAILURE;
    err.retryable = last?.status === V.RETRYABLE_VERIFICATION_FAILURE;
    throw err;
  };
}

/**
 * The live verifiers (Production needs the app's Apple ID). `roots` is the
 * embedded Apple root everywhere but the check script, which signs with a
 * chain of its own.
 */
function liveVerifiers(cfg = appStoreConfig(), roots = [Buffer.from(APPLE_ROOT_CA_G3_BASE64, 'base64')]) {
  const { SignedDataVerifier, Environment } = require('@apple/app-store-server-library');
  return {
    // undefined, not null, for a missing Apple ID: the library refuses to build
    // a Production verifier without one only when it is undefined.
    Production: new SignedDataVerifier(roots, cfg.onlineChecks, Environment.PRODUCTION, cfg.bundleId, cfg.appAppleId ?? undefined),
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
  isEarlierPeriod,
  claimFor,
  ownerFor,
  rootFingerprintOk,
  makeVerify,
  liveVerifiers,
  apiClient,
};
