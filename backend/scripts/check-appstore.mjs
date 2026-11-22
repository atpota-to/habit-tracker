#!/usr/bin/env node
/**
 * check-appstore — the App Store supporter bench (docs/ios/port/24 §5.10).
 *
 * No network and no Supabase. Asserts the mapping from Apple's signed data to
 * an entitlement, the union rule (and its parity with the
 * trackerapp_supporters view's vectors), the claim rules, the
 * Production-then-Sandbox verification order, the embedded Apple root, and
 * the three handlers over an in-memory database: idempotent and
 * order-proof notifications, a refund a stale verify can't undo, Stripe and
 * Apple together, a purchase with no token claimed by a JWS older than the
 * notification about it, an earlier period or a superseded transaction that
 * never moves the row, and what each endpoint answers when something is
 * down. Then the live stores (lib/supporters.js#liveStore,
 * lib/appstore-db.js#liveAppleDb) over a fake Supabase client, and their
 * parameters against sql/025. Last, if @apple/app-store-server-library is
 * installed (npm install here), the real verifiers over a certificate chain
 * made in this script, with OCSP off: the fallback order as the library
 * really answers it, and the handlers on really signed payloads.
 *
 *   node scripts/check-appstore.mjs     (or: npm run check:appstore)
 *                                        → exits 0 when all pass
 */

import { createRequire } from 'node:module';
import { createSign, generateKeyPairSync } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const HERE = dirname(fileURLToPath(import.meta.url));
const A = require('../lib/appstore.js');
const S = require('../lib/supporters.js');
const { handleNotification } = require('../api/appstore/notifications.js');
const { handleVerify } = require('../api/appstore/verify.js');
const { handleAccountToken } = require('../api/appstore/account-token.js');

let failures = 0;
let checks = 0;
const ok = (cond, what) => {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
  }
};
const group = async (name, fn) => {
  const before = checks;
  try {
    await fn();
  } catch (e) {
    checks++;
    failures++;
    console.error(`  ✗ threw: ${e?.stack || e}`);
  }
  console.log(`${name} (${checks - before})`);
};
// The handlers log what they answer 500 and 503 for; the checks that cause
// those on purpose run quietly.
const quietly = async (fn) => {
  const { error, warn } = console;
  console.error = () => {};
  console.warn = () => {};
  try {
    return await fn();
  } finally {
    console.error = error;
    console.warn = warn;
  }
};

const NOW = Date.parse('2026-10-20T12:00:00Z');
const DAY = 24 * 60 * 60 * 1000;
const MONTHLY = 'to.atpota.tracker.supporter.monthly';
const YEARLY = 'to.atpota.tracker.supporter.yearly';
const ALICE = 'did:plc:alice0000000000000000000';
const BOB = 'did:plc:bob00000000000000000000000';
const TOKEN_A = '8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77';
const TOKEN_B = '1b2c3d4e-0000-4000-8000-00000000000b';

const tx = (over = {}) => ({
  originalTransactionId: '2000000123456789', transactionId: '2000000123456790', productId: MONTHLY,
  bundleId: 'to.atpota.tracker', environment: 'Production', inAppOwnershipType: 'PURCHASED',
  purchaseDate: NOW - 5 * DAY, expiresDate: NOW + 25 * DAY, signedDate: NOW - 5 * DAY,
  appAccountToken: TOKEN_A, ...over,
});

await group('entitlementFromApple maps Apple state to a supporter state', () => {
  const m = (args) => A.entitlementFromApple({ nowMs: NOW, signedAt: NOW, ...args });
  ok(m({ tx: tx() }).state === 'active', 'a live transaction with no notification is active');
  ok(m({ tx: tx({ expiresDate: NOW - 1 }) }).state === 'expired', 'past expiry without status is expired');
  ok(m({ type: 'SUBSCRIBED', subtype: 'INITIAL_BUY', status: 1, tx: tx() }).state === 'active', 'SUBSCRIBED status 1');
  ok(m({ type: 'DID_RENEW', status: 1, tx: tx() }).state === 'active', 'DID_RENEW');
  ok(m({ type: 'DID_FAIL_TO_RENEW', subtype: 'GRACE_PERIOD', status: 4, tx: tx(), renewal: { originalTransactionId: '2000000123456789', gracePeriodExpiresDate: NOW + 16 * DAY } }).state === 'grace', 'grace from status 4');
  ok(m({ type: 'DID_FAIL_TO_RENEW', tx: tx() }).state === 'billing_retry', 'DID_FAIL_TO_RENEW without a status or grace subtype');
  ok(m({ type: 'DID_FAIL_TO_RENEW', subtype: 'GRACE_PERIOD', tx: tx() }).state === 'grace', 'grace subtype without a status');
  ok(m({ type: 'GRACE_PERIOD_EXPIRED', status: 3, tx: tx() }).state === 'billing_retry', 'grace expired → billing retry');
  ok(m({ type: 'EXPIRED', subtype: 'VOLUNTARY', status: 2, tx: tx() }).state === 'expired', 'EXPIRED');
  ok(m({ type: 'REFUND', status: 5, tx: tx({ revocationDate: NOW, revocationReason: 0, revocationType: 'REFUND_FULL' }) }).state === 'refunded', 'REFUND');
  ok(m({ type: 'REFUND', status: 1, tx: tx() }).state === 'refunded', 'REFUND wins over a stale status');
  ok(m({ type: 'REFUND_REVERSED', status: 1, tx: tx() }).state === 'active', 'REFUND_REVERSED reinstates');
  ok(m({ type: 'REVOKE', tx: tx({ revocationDate: NOW, revocationType: 'FAMILY_REVOKE' }) }).state === 'revoked', 'a family revoke is revoked, not refunded');
  ok(m({ tx: tx({ revocationDate: NOW, revocationType: 'REFUND_PRORATED' }) }).state === 'refunded', 'a prorated refund turns the badge off');
  ok(m({ tx: tx({ productId: 'com.other.app.pro' }) }).ignore === 'not_ours', 'another product is ignored');
  ok(m({ tx: tx({ inAppOwnershipType: 'FAMILY_SHARED' }) }).ignore === 'family_shared', 'a family-shared copy earns no badge');
  ok(m({ tx: null }).ignore === 'no_transaction', 'no transaction');
  ok(m({ tx: tx({ inAppOwnershipType: 'ASSIGNED' }) }).ignore === 'not_purchased', 'an assigned seat earns no badge');
  ok(m({ tx: tx({ isUpgraded: true }) }).ignore === 'superseded' && m({ type: 'REFUND', status: 1, tx: tx({ isUpgraded: true, revocationDate: NOW }) }).ignore === 'superseded', 'a transaction an upgrade replaced is ignored, from the app and from Apple');
  ok(m({ tx: tx({ isUpgraded: false }) }).state === 'active', 'isUpgraded false is an ordinary transaction');
  const e = m({ tx: tx({ productId: YEARLY, appAccountToken: TOKEN_A.toUpperCase() }), renewal: { originalTransactionId: '2000000123456789', autoRenewStatus: 0 } });
  ok(e.tier === 'yearly' && e.token === TOKEN_A && e.willRenew === false, 'tier, lower-cased token, will-renew');
  ok(m({ tx: tx({ appAccountToken: 'not-a-uuid' }) }).token === null, 'a malformed token is no token');
  ok(m({ tx: tx(), renewal: { originalTransactionId: 'other', autoRenewStatus: 1 } }).willRenew === null, 'renewal info for another subscription is dropped');
  ok(m({ tx: tx({ environment: 'Sandbox' }) }).counts === false, 'Sandbox does not light the public badge');
  ok(m({ tx: tx({ environment: 'Sandbox' }), sandboxBadges: true }).counts === true, 'unless APPSTORE_SANDBOX_BADGES');
  ok(m({ tx: tx({ environment: 'Xcode' }), sandboxBadges: true }).counts === false, 'Xcode never counts');
});

await group('the union rule (the view and isActiveNow agree on these vectors)', () => {
  const row = (over) => ({ did: ALICE, provider: 'apple', counts: true, state: 'active', expires_at: new Date(NOW + DAY).toISOString(), updated_at: new Date(NOW).toISOString(), ...over });
  const vectors = [
    [row({}), true, 'active, expires tomorrow'],
    [row({ expires_at: new Date(NOW - DAY + 1).toISOString() }), true, 'expired 1 day minus 1 ms ago: inside the slack'],
    [row({ expires_at: new Date(NOW - DAY).toISOString() }), false, 'expired exactly 1 day ago: out (strict >)'],
    [row({ provider: 'stripe', expires_at: null }), true, 'Stripe active (no expiry kept)'],
    [row({ state: 'grace', grace_expires_at: new Date(NOW + 1).toISOString() }), true, 'grace until a moment from now'],
    [row({ state: 'grace', grace_expires_at: new Date(NOW).toISOString() }), false, 'grace ended now'],
    [row({ state: 'grace', grace_expires_at: null, expires_at: null }), false, 'grace with no dates'],
    [row({ state: 'billing_retry' }), false, 'billing retry'],
    [row({ state: 'refunded' }), false, 'refunded'],
    [row({ counts: false }), false, 'Sandbox row'],
    [row({ did: null }), false, 'unclaimed row'],
  ];
  for (const [r, want, what] of vectors) ok(S.isActiveNow(r, NOW) === want, what);
  ok(S.supporterUnion([], NOW) === null, 'no rows: null');
  const both = S.supporterUnion([
    row({ provider: 'stripe', tier: 'yearly', expires_at: null, updated_at: '2026-01-01T00:00:00Z' }),
    row({ tier: 'monthly', updated_at: '2026-10-01T00:00:00Z' }),
  ], NOW);
  ok(both.active && both.source === 'apple' && both.tier === 'monthly' && both.sources.join() === 'apple,stripe', 'Stripe and Apple: newest active wins, both listed');
  const lapsed = S.supporterUnion([row({ state: 'expired', tier: 'yearly' })], NOW);
  ok(lapsed.active === false && lapsed.source === 'apple' && lapsed.sources.length === 0, 'none active: inactive with the latest provider');
  const stripeGone = S.supporterUnion([row({ provider: 'stripe', state: 'inactive', expires_at: null }), row({})], NOW);
  ok(stripeGone.active && stripeGone.sources.join() === 'apple', 'a cancelled Stripe plan leaves the Apple one standing');
});

await group('mergeEntitlement is order-proof', () => {
  const a = { provider: 'apple', external_id: '1', did: ALICE, state: 'active', signed_at: '2026-10-01T00:00:00Z', tier: 'monthly' };
  const older = S.mergeEntitlement(a, { ...a, state: 'expired', did: null, signed_at: '2026-09-01T00:00:00Z' }, NOW);
  ok(!older.applied && older.row.state === 'active', 'an older event is not applied');
  const newer = S.mergeEntitlement(a, { ...a, state: 'refunded', did: null, tier: null, signed_at: '2026-10-02T00:00:00Z' }, NOW);
  ok(newer.applied && newer.row.state === 'refunded' && newer.row.did === ALICE && newer.row.tier === 'monthly', 'a newer event applies and never clears did or tier');
  const same = S.mergeEntitlement(a, { ...a, state: 'grace' }, NOW);
  ok(same.applied && same.row.state === 'grace', 'an equal signed_at applies (a retry of the same event is harmless)');
});

await group('claimFor and ownerFor', () => {
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: ALICE }).did === ALICE, 'own token');
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: BOB }).conflict === 'other_account', "someone else's token");
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: null, existingDid: BOB }).conflict === 'other_account', "a row someone else holds");
  const c = A.claimFor({ sessionDid: ALICE, tokenDid: null, existingDid: null });
  ok(c.did === ALICE && c.claimed === true, 'an unclaimed purchase is claimed by the session');
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: ALICE, existingDid: BOB }).did === ALICE, 'the token wins over a stale row');
  ok(A.ownerFor({ tokenDid: BOB, existingDid: ALICE }) === BOB, 'notification: token first');
  ok(A.ownerFor({ tokenDid: null, existingDid: ALICE }) === ALICE, 'notification: then the row');
  ok(A.ownerFor({ tokenDid: null, existingDid: null }) === null, 'notification: else unclaimed');
});

await group('verification order and the embedded root', async () => {
  const thrower = (status) => ({ verifyAndDecodeTransaction: async () => { const e = new Error('x'); e.status = status; throw e; } });
  const good = (env) => ({ verifyAndDecodeTransaction: async () => ({ environment: env }) });
  const v1 = A.makeVerify({ Production: thrower(A.V.INVALID_ENVIRONMENT), Sandbox: good('Sandbox') });
  ok((await v1('transaction', 'a.b.c')).environment === 'Sandbox', 'falls back to Sandbox on INVALID_ENVIRONMENT');
  const v2 = A.makeVerify({ Production: thrower(A.V.VERIFICATION_FAILURE), Sandbox: good('Sandbox') });
  let e2; try { await v2('transaction', 'a.b.c'); } catch (e) { e2 = e; }
  ok(e2 && !e2.retryable, 'a bad signature does not try Sandbox');
  const v3 = A.makeVerify({ Production: thrower(A.V.RETRYABLE_VERIFICATION_FAILURE), Sandbox: good('Sandbox') });
  let e3; try { await v3('transaction', 'a.b.c'); } catch (e) { e3 = e; }
  ok(e3 && e3.retryable, 'OCSP trouble is retryable');
  const v4 = A.makeVerify({ Production: good('Production'), Sandbox: good('Sandbox') });
  ok((await v4('transaction', 'a.b.c', { environment: 'Sandbox' })).environment === 'Sandbox', 'a nested JWS uses its notification\'s environment');
  const noAppleId = { verifyAndDecodeNotification: async () => { const e = new Error('x'); e.status = A.V.INVALID_APP_IDENTIFIER; throw e; } };
  const v5 = A.makeVerify({ Production: noAppleId, Sandbox: { verifyAndDecodeNotification: async () => ({ notificationType: 'TEST' }) } });
  ok((await v5('notification', 'a.b.c')).environment === 'Sandbox', 'a Sandbox notification (no appAppleId) falls back to Sandbox');
  const v6 = A.makeVerify({ Production: thrower(A.V.INVALID_APP_IDENTIFIER), Sandbox: good('Sandbox') });
  let e6; try { await v6('transaction', 'a.b.c'); } catch (e) { e6 = e; }
  ok(e6 && e6.status === A.V.INVALID_APP_IDENTIFIER, 'a transaction for another app does not try Sandbox');
  ok(A.rootFingerprintOk(), 'the embedded root is Apple Root CA - G3');
  ok(A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker', APPSTORE_APP_APPLE_ID: '6700000000' })), 'configured with bundle id and Apple ID');
  ok(!A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker' })), 'not configured without the Apple ID');
});

await group('isEarlierPeriod: an earlier period leaves the stored row as it is', () => {
  const stored = (over = {}) => ({ provider: 'apple', external_id: '1', did: ALICE, state: 'active', expires_at: new Date(NOW + 25 * DAY).toISOString(), ...over });
  const E = (args = {}) => A.isEarlierPeriod({ expiresAt: NOW - 5 * DAY, existing: stored(), ...args });
  ok(E() === true, 'from the app: a transaction that ends before the stored period does');
  ok(E({ expiresAt: NOW + 25 * DAY }) === false && E({ expiresAt: NOW + 55 * DAY }) === false, 'the stored period itself, or a later one, is not earlier');
  ok(E({ existing: null }) === false && E({ existing: stored({ expires_at: null }) }) === false && E({ expiresAt: null }) === false, 'no row, or no expiry on either side: not earlier');
  ok(['grace', 'billing_retry', 'expired'].every((state) => E({ existing: stored({ state }) }) === true), 'whatever the stored state');
  ok(['refunded', 'revoked'].every((state) => E({ existing: stored({ state }) }) === false), 'except a refunded or revoked row: a new purchase can end sooner than the period taken back');
  ok(E({ type: 'REFUND', status: 1, revoked: true }) === true, 'from Apple: REFUND of an earlier charge while the subscription is active');
  ok(E({ type: 'REFUND', status: 4, revoked: true }) === true, 'or in its grace period');
  ok(E({ type: 'REFUND_REVERSED', status: 1 }) === true, 'REFUND_REVERSED of an earlier charge');
  ok(E({ type: 'DID_RENEW', status: 1, revoked: true }) === true, 'any notification whose transaction carries a revocationDate');
  ok([2, 3, 5, null, undefined].every((status) => E({ type: 'REFUND', status, revoked: true }) === false), 'a refund while Apple does not say the subscription stands is applied');
  ok(['SUBSCRIBED', 'DID_RENEW', 'DID_CHANGE_RENEWAL_PREF', 'DID_FAIL_TO_RENEW', 'EXPIRED'].every((type) => E({ type, status: 1 }) === false), 'every other notification carries the latest transaction and is applied');
});

// ── An in-memory database and fake Apple for the handlers ─────────────────
function world() {
  const rows = new Map();
  const tokens = new Map([[ALICE, TOKEN_A], [BOB, TOKEN_B]]);
  const notes = new Map();
  const signed = new Map(); // jws → { kind, value, environment }
  let n = 0;
  const sign = (kind, value, environment = 'Production') => { const j = `h.${++n}.s`; signed.set(j, { kind, value, environment }); return j; };
  const entitlements = {
    async apply(e) {
      const r = S.toRow(e);
      const key = `${r.provider}:${r.external_id}`;
      const { row, applied } = S.mergeEntitlement(rows.get(key), r, NOW);
      rows.set(key, row);
      return applied ? row : null;
    },
    async claim(p, id, did) {
      const key = `${p}:${id}`;
      const { row, claimed } = S.claimEntitlement(rows.get(key), did, NOW);
      if (claimed) rows.set(key, row);
      return claimed ? row : null;
    },
    async byExternalId(p, id) { return rows.get(`${p}:${id}`) || null; },
    async forDid(did) { return [...rows.values()].filter((r) => r.did === did); },
  };
  const appleDb = {
    async tokenFor(did) { if (!tokens.has(did)) tokens.set(did, `00000000-0000-4000-8000-${String(tokens.size).padStart(12, '0')}`); return tokens.get(did); },
    async didForToken(t) { for (const [d, tk] of tokens) if (tk === t) return d; return null; },
    async notificationState(u) { const x = notes.get(u); return !x ? 'new' : x.done ? 'done' : 'pending'; },
    async recordNotification(nn) { if (!notes.has(nn.notificationUUID)) notes.set(nn.notificationUUID, { done: false }); },
    async markProcessed(u) { notes.get(u).done = true; },
  };
  const verify = async (kind, j, { environment } = {}) => {
    const s = signed.get(j);
    if (!s || s.kind !== kind || (environment && environment !== s.environment)) { const e = new Error('bad'); e.status = 1; throw e; }
    return { value: s.value, environment: s.environment };
  };
  const deps = {
    configured: true, cfg: { sandboxBadges: false }, verify, entitlements, appleDb, now: () => NOW,
    validateSession: async (t) => ({ userDid: t === 'alice' ? ALICE : t === 'bob' ? BOB : null, error: null }),
    setAppAccountToken: null,
  };
  return { rows, notes, sign, deps };
}
function res() {
  const r = { statusCode: 0, body: null, headers: {} };
  r.status = (c) => { r.statusCode = c; return r; };
  r.json = (b) => { r.body = b; return r; };
  r.setHeader = (k, v) => { r.headers[k.toLowerCase()] = v; return r; };
  r.end = () => r;
  return r;
}
const post = (body, token) => ({ method: 'POST', body, headers: token ? { authorization: `Bearer ${token}` } : {} });
const notification = (w, type, subtype, status, t, signedDate, uuid, environment = 'Production') =>
  post({ signedPayload: w.sign('notification', { notificationType: type, subtype, notificationUUID: uuid, signedDate,
    data: { environment, status, signedTransactionInfo: w.sign('transaction', t, environment) } }, environment) });

await group('notifications: applied once, in order, idempotent', async () => {
  const w = world();
  const r1 = res(); await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW - 5 * DAY, 'u1'), r1, w.deps);
  ok(r1.statusCode === 200, 'SUBSCRIBED → 200');
  const row = w.rows.get('apple:2000000123456789');
  ok(row && row.did === ALICE && row.state === 'active' && row.counts, 'the token names Alice; active; counts');
  const r2 = res(); await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW - 5 * DAY, 'u1'), r2, w.deps);
  ok(r2.statusCode === 200 && r2.body.duplicate === true, 'the same notificationUUID again is a duplicate');
  const r3 = res(); await handleNotification(notification(w, 'REFUND', null, 5, tx({ revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW - DAY, 'u2'), r3, w.deps);
  ok(w.rows.get('apple:2000000123456789').state === 'refunded', 'REFUND turns it off');
  const r4 = res(); await handleNotification(notification(w, 'DID_RENEW', null, 1, tx(), NOW - 2 * DAY, 'u3'), r4, w.deps);
  ok(r4.statusCode === 200 && w.rows.get('apple:2000000123456789').state === 'refunded', 'an older DID_RENEW arriving late does not undo the refund');
  const r5 = res(); await handleNotification(notification(w, 'TEST', null, null, tx(), NOW, 'u4'), r5, w.deps);
  ok(r5.statusCode === 200, 'TEST → 200, nothing written');
  const r6 = res(); await handleNotification(notification(w, 'SUBSCRIBED', null, 1, tx({ productId: 'com.other' }), NOW, 'u5'), r6, w.deps);
  ok(r6.statusCode === 200 && w.rows.size === 1, 'another product → 200, nothing written');
  const r7 = res(); await handleNotification(post({ signedPayload: 'forged.jws.value' }), r7, w.deps);
  ok(r7.statusCode === 400, 'a payload that does not verify → 400');
  const r8 = res(); await handleNotification(post({}), r8, w.deps);
  ok(r8.statusCode === 400, 'no signedPayload → 400');
  const r9 = res(); await handleNotification({ method: 'GET', headers: {} }, r9, w.deps);
  ok(r9.statusCode === 405, 'GET → 405');
});

await group('notifications: a purchase with no token waits to be claimed', async () => {
  const w = world();
  await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ appAccountToken: undefined }), NOW, 'n1'), res(), w.deps);
  ok(w.rows.get('apple:2000000123456789').did === null, 'stored unclaimed (no badge for anyone)');
  const r = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: undefined, signedDate: NOW })) }, 'bob'), r, w.deps);
  ok(r.statusCode === 200 && r.body.supporter.active && w.rows.get('apple:2000000123456789').did === BOB, 'the first verify claims it for its session');
  const r2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: undefined, signedDate: NOW })) }, 'alice'), r2, w.deps);
  ok(r2.statusCode === 409 && r2.body.code === 'other_account', 'a second account cannot take it');
});

await group('verify: session-bound, never the body', async () => {
  const w = world();
  const r0 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }), r0, w.deps);
  ok(r0.statusCode === 401, 'no session → 401');
  const r1 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()), did: BOB }, 'alice'), r1, w.deps);
  ok(r1.statusCode === 200 && w.rows.get('apple:2000000123456789').did === ALICE, "a DID in the body is ignored: Alice's token, Alice's session");
  const r2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }, 'bob'), r2, w.deps);
  ok(r2.statusCode === 409, "Bob can't verify Alice's purchase");
  const r3 = res(); await handleVerify(post({ signedTransaction: 'nope' }, 'alice'), r3, w.deps);
  ok(r3.statusCode === 400, 'not a JWS → 400');
  const r4 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ inAppOwnershipType: 'FAMILY_SHARED' })) }, 'alice'), r4, w.deps);
  ok(r4.statusCode === 422 && r4.body.code === 'family_shared', 'family shared → 422');
  // A refund notification, then the device posts its older JWS: stays refunded.
  await handleNotification(notification(w, 'REFUND', null, 5, tx({ revocationDate: NOW }), NOW, 'v1'), res(), w.deps);
  const r5 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ signedDate: NOW - 5 * DAY })) }, 'alice'), r5, w.deps);
  ok(r5.statusCode === 200 && r5.body.supporter.active === false && w.rows.get('apple:2000000123456789').state === 'refunded', 'a stale JWS cannot undo a refund');
  const r6 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ environment: 'Sandbox' }), 'Sandbox') }, 'bob'), r6, w.deps);
  ok(r6.statusCode === 409, 'Sandbox purchases bind by token too');
});

await group('Stripe and Apple together', async () => {
  const w = world();
  await w.deps.entitlements.apply({ provider: 'stripe', externalId: 'sub_1', did: ALICE, state: 'active', tier: 'yearly', customerRef: 'cus_1', signedAt: NOW - 30 * DAY });
  await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ signedDate: NOW })) }, 'alice'), res(), w.deps);
  await w.deps.entitlements.apply({ provider: 'stripe', externalId: 'sub_1', did: ALICE, state: 'inactive', signedAt: NOW });
  const { supporter } = await S.readSupport(ALICE, { store: w.deps.entitlements, nowMs: NOW });
  ok(supporter.active && supporter.sources.join() === 'apple' && supporter.source === 'apple', 'cancelling Stripe keeps the Apple badge');
  ok(w.rows.get('stripe:sub_1').customer_ref === 'cus_1', 'the Stripe customer id survives a deactivation (portal still opens)');
});

await group('account token', async () => {
  const w = world();
  const r = res(); await handleAccountToken(post({}, 'alice'), r, w.deps);
  ok(r.statusCode === 200 && r.body.appAccountToken === TOKEN_A, "the DID's one token");
  const r2 = res(); await handleAccountToken(post({}), r2, w.deps);
  ok(r2.statusCode === 401, 'no session → 401');
  const r3 = res(); await handleAccountToken(post({}, 'carol'), r3, { ...w.deps, validateSession: async () => ({ userDid: 'did:plc:carol', error: null }) });
  ok(r3.statusCode === 200 && A.isAccountToken(r3.body.appAccountToken), 'a new DID gets a fresh UUID');
});

// ── Beyond 24 §5.10's 84: what the build found and what the endpoints answer ──
const KEY = 'apple:2000000123456789';
const bare = (over = {}) => tx({ appAccountToken: undefined, ...over });

await group('verify: a JWS older than the stored event still claims a purchase nobody holds', async () => {
  const w = world();
  // Bought without a token. Apple's notification, signed two seconds after
  // the purchase, lands before the device posts the JWS it was handed.
  await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, bare(), NOW - 58_000, 'c1'), res(), w.deps);
  const before = w.rows.get(KEY);
  const r = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', bare({ signedDate: NOW - 60_000 })) }, 'bob'), r, w.deps);
  const after = w.rows.get(KEY);
  ok(r.statusCode === 200 && r.body.supporter?.active === true && after.did === BOB, 'the older JWS still gives the purchase to its session');
  ok(after.state === before.state && after.signed_at === before.signed_at && after.expires_at === before.expires_at, "and nothing else moves: the state and signed_at are still the notification's");
  const r2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', bare({ signedDate: NOW - 60_000 })) }, 'alice'), r2, w.deps);
  ok(r2.statusCode === 409 && w.rows.get(KEY).did === BOB, 'a second account still cannot take it');

  const w2 = world();
  await handleNotification(notification(w2, 'REFUND', null, 5, bare({ revocationDate: NOW }), NOW, 'c2'), res(), w2.deps);
  const r3 = res(); await handleVerify(post({ signedTransaction: w2.sign('transaction', bare()) }, 'bob'), r3, w2.deps);
  ok(r3.statusCode === 200 && r3.body.supporter?.active === false && w2.rows.get(KEY).did === BOB && w2.rows.get(KEY).state === 'refunded', 'claiming a refunded purchase does not revive it');

  const free = { provider: 'apple', external_id: '1', did: null, state: 'refunded', signed_at: '2026-10-01T00:00:00Z', updated_at: '2026-10-01T00:00:00Z' };
  const c1 = S.claimEntitlement(free, BOB, NOW);
  ok(c1.claimed && c1.row.did === BOB && c1.row.state === 'refunded' && c1.row.signed_at === free.signed_at && c1.row.updated_at === new Date(NOW).toISOString(), 'claimEntitlement fills in the DID and moves updated_at, nothing else');
  const c2 = S.claimEntitlement({ ...free, did: ALICE }, BOB, NOW);
  ok(!c2.claimed && c2.row.did === ALICE, 'a row someone holds is never taken');
  ok(!S.claimEntitlement(undefined, BOB, NOW).claimed && !S.claimEntitlement(free, null, NOW).claimed, 'no row, or no DID: nothing to claim');
});

await group('an earlier period, or a superseded transaction, never moves the row', async () => {
  // Last month's charge of a subscription that renewed 5 days ago (tx(): paid to NOW + 25 days).
  const P2 = { transactionId: '2000000123456788', purchaseDate: NOW - 35 * DAY, expiresDate: NOW - 5 * DAY };
  const kept = (row, before) => ['state', 'expires_at', 'signed_at', 'tier', 'did'].every((k) => row[k] === before[k]);
  const renewed = async (t = tx()) => {
    const w = world();
    await handleNotification(notification(w, 'DID_RENEW', null, 1, t, NOW - 5 * DAY, 'p0'), res(), w.deps);
    return { w, before: { ...w.rows.get(KEY) } };
  };

  // From the app: Apple signs a copy of any transaction when asked, so signedDate can't tell.
  const a = await renewed();
  const r1 = res(); await handleVerify(post({ signedTransaction: a.w.sign('transaction', tx({ ...P2, signedDate: NOW - 60_000 })) }, 'alice'), r1, a.w.deps);
  ok(r1.statusCode === 200 && r1.body.supporter.active === true && kept(a.w.rows.get(KEY), a.before), "verify: last month's transaction in a JWS signed a minute ago leaves the running subscription active");
  const r2 = res(); await handleVerify(post({ signedTransaction: a.w.sign('transaction', tx({ ...P2, revocationDate: NOW - DAY, revocationType: 'REFUND_FULL', signedDate: NOW - 60_000 })) }, 'alice'), r2, a.w.deps);
  ok(r2.statusCode === 200 && r2.body.supporter.active === true && kept(a.w.rows.get(KEY), a.before), 'nor does that transaction once refunded');
  const r3 = res(); await handleVerify(post({ signedTransaction: a.w.sign('transaction', tx({ signedDate: NOW - 60_000, revocationDate: NOW - 120_000, revocationType: 'REFUND_FULL' })) }, 'alice'), r3, a.w.deps);
  ok(r3.statusCode === 200 && r3.body.supporter.active === false && a.w.rows.get(KEY).state === 'refunded', 'the current period refunded still turns the badge off');

  // From Apple: a refund names the one charge it refunded.
  const b = await renewed();
  const n1 = res(); await handleNotification(notification(b.w, 'REFUND', null, 1, tx({ ...P2, revocationDate: NOW - DAY, revocationType: 'REFUND_FULL' }), NOW - DAY, 'p1'), n1, b.w.deps);
  ok(n1.statusCode === 200 && kept(b.w.rows.get(KEY), b.before) && b.w.notes.get('p1').done, "REFUND of last month's charge while data.status is 1: the running subscription keeps its badge, and the notification is done");
  const n2 = res(); await handleNotification(notification(b.w, 'REFUND_REVERSED', null, 1, tx(P2), NOW, 'p2'), n2, b.w.deps);
  ok(n2.statusCode === 200 && kept(b.w.rows.get(KEY), b.before), "REFUND_REVERSED of it does not put the old period's expiry on the row");
  const n3 = res(); await handleNotification(notification(b.w, 'REFUND', null, 5, tx({ ...P2, revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW + 1, 'p3'), n3, b.w.deps);
  ok(n3.statusCode === 200 && b.w.rows.get(KEY).state === 'refunded', 'the same refund while Apple says the subscription is revoked ends it');

  const c = await renewed();
  await handleNotification(notification(c.w, 'REFUND', null, 1, tx({ revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW, 'p4'), res(), c.w.deps);
  ok(c.w.rows.get(KEY).state === 'refunded', 'REFUND of the current period ends support whatever data.status says');
  // After a refund the stored expiry is of a period that was taken back.
  const r4 = res(); await handleVerify(post({ signedTransaction: c.w.sign('transaction', tx({ transactionId: '2000000123456799', purchaseDate: NOW + 1000, expiresDate: NOW + 10 * DAY, signedDate: NOW + 1000 })) }, 'alice'), r4, c.w.deps);
  ok(r4.statusCode === 200 && r4.body.supporter.active === true && c.w.rows.get(KEY).expires_at === new Date(NOW + 10 * DAY).toISOString(), 'a new purchase after a refund is applied though it ends sooner than the refunded period');

  // In the billing grace period (the badge is on), Apple refunds an earlier charge.
  const g = world();
  await handleNotification(notification(g, 'DID_FAIL_TO_RENEW', 'GRACE_PERIOD', 4, tx({ expiresDate: NOW - DAY / 2 }), NOW - DAY / 2, 'g0'), res(), g.deps);
  const grace = { ...g.rows.get(KEY) };
  await handleNotification(notification(g, 'REFUND', null, 4, tx({ ...P2, expiresDate: NOW - 31 * DAY, revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW, 'g1'), res(), g.deps);
  ok(grace.state === 'grace' && kept(g.rows.get(KEY), grace) && S.isActiveNow(g.rows.get(KEY), NOW), 'a refund of an earlier charge during the grace period leaves the grace standing');

  // A purchase nobody holds is still claimed by an earlier period's transaction, and nothing else moves.
  const u = world();
  await handleNotification(notification(u, 'DID_RENEW', null, 1, bare(), NOW - 5 * DAY, 'u0'), res(), u.deps);
  const unheld = { ...u.rows.get(KEY) };
  const r5 = res(); await handleVerify(post({ signedTransaction: u.sign('transaction', bare({ ...P2, signedDate: NOW - 60_000 })) }, 'bob'), r5, u.deps);
  ok(r5.statusCode === 200 && r5.body.supporter.active === true && u.rows.get(KEY).did === BOB && kept(u.rows.get(KEY), { ...unheld, did: BOB }), "an earlier period's transaction still claims a purchase nobody holds, and moves nothing else");

  // A transaction an upgrade replaced (isUpgraded): its expiry is still ahead.
  const s = world();
  const yearly = tx({ productId: YEARLY, transactionId: '2000000123456800', purchaseDate: NOW, expiresDate: NOW + 365 * DAY, signedDate: NOW });
  await handleVerify(post({ signedTransaction: s.sign('transaction', yearly) }, 'alice'), res(), s.deps);
  const r6 = res(); await handleVerify(post({ signedTransaction: s.sign('transaction', tx({ isUpgraded: true, signedDate: NOW + 1000 })) }, 'alice'), r6, s.deps);
  ok(r6.statusCode === 422 && r6.body.code === 'superseded' && s.rows.get(KEY).tier === 'yearly' && s.rows.get(KEY).expires_at === new Date(NOW + 365 * DAY).toISOString(), 'verify: the superseded monthly is refused (422 superseded) and the yearly stands');
  await handleNotification(notification(s, 'REFUND', null, 5, { ...yearly, revocationDate: NOW + 2000, revocationType: 'REFUND_FULL' }, NOW + 2000, 's1'), res(), s.deps);
  const r7 = res(); await handleVerify(post({ signedTransaction: s.sign('transaction', tx({ isUpgraded: true, signedDate: NOW + 3000 })) }, 'alice'), r7, s.deps);
  ok(r7.statusCode === 422 && s.rows.get(KEY).state === 'refunded', 'after the upgrade is refunded, the superseded transaction cannot light the badge again');
  const n4 = res(); await handleNotification(notification(s, 'DID_CHANGE_RENEWAL_PREF', 'UPGRADE', 1, tx({ isUpgraded: true }), NOW + 4000, 's2'), n4, s.deps);
  ok(n4.statusCode === 200 && s.rows.get(KEY).state === 'refunded' && s.notes.get('s2').done, 'nor can a notification that carries it');
});

await group('verify: Set App Account Token for a purchase made without one', async () => {
  const stamping = (w, calls, fail = false) => ({
    ...w.deps,
    setAppAccountToken: async (env, otid, token) => { calls.push(`${env} ${otid} ${token}`); if (fail) throw new Error('apple is away'); },
  });
  const w = world(); const calls = [];
  const first = () => post({ signedTransaction: w.sign('transaction', bare({ signedDate: NOW })) }, 'bob');
  await handleVerify(first(), res(), stamping(w, calls));
  ok(calls.join('|') === `Production 2000000123456789 ${TOKEN_B}`, "a claimed purchase with no token gets the DID's token, in its environment");
  await handleVerify(first(), res(), stamping(w, calls));
  ok(calls.length === 1, 'a purchase the DID already holds is not stamped again');

  const w2 = world(); const calls2 = [];
  await handleVerify(post({ signedTransaction: w2.sign('transaction', tx({ signedDate: NOW })) }, 'alice'), res(), stamping(w2, calls2));
  ok(calls2.length === 0, 'a purchase that carries a token is left alone');

  const w3 = world(); const calls3 = []; const r3 = res();
  await quietly(() => handleVerify(post({ signedTransaction: w3.sign('transaction', bare({ environment: 'Sandbox', signedDate: NOW }), 'Sandbox') }, 'bob'), r3, stamping(w3, calls3, true)));
  ok(r3.statusCode === 200 && calls3.length === 1 && calls3[0].startsWith('Sandbox ') && w3.rows.get(KEY).did === BOB, 'a stamp that fails still answers 200 (a Sandbox purchase goes to the Sandbox API)');

  const w4 = world(); const calls4 = [];
  await handleNotification(notification(w4, 'SUBSCRIBED', 'INITIAL_BUY', 1, bare(), NOW, 'k1'), res(), w4.deps);
  await handleVerify(post({ signedTransaction: w4.sign('transaction', bare({ signedDate: NOW - 60_000 })) }, 'bob'), res(), stamping(w4, calls4));
  ok(calls4.length === 1, 'a purchase claimed by an older JWS is stamped too');
  // Someone else's verify takes the row between this one's read and its write.
  const w6 = world(); const calls6 = []; const r6 = res();
  await handleNotification(notification(w6, 'SUBSCRIBED', 'INITIAL_BUY', 1, bare(), NOW, 'k2'), res(), w6.deps);
  const raced = { ...stamping(w6, calls6), entitlements: { ...w6.deps.entitlements, claim: async () => null } };
  await handleVerify(post({ signedTransaction: w6.sign('transaction', bare({ signedDate: NOW - 60_000 })) }, 'bob'), r6, raced);
  ok(r6.statusCode === 200 && r6.body.supporter === null && calls6.length === 0, 'a claim that lost the race stamps nothing, and the answer is what the DID really holds');

  const w5 = world(); const calls5 = []; const r5 = res();
  await handleVerify(post({ signedTransaction: w5.sign('transaction', tx({ appAccountToken: '99999999-9999-4999-8999-999999999999', signedDate: NOW })) }, 'bob'), r5, stamping(w5, calls5));
  ok(r5.statusCode === 200 && w5.rows.get(KEY).did === BOB && calls5.length === 0, 'a token this backend never issued names nobody: the session claims the purchase and the token stays');
});

await group('Sandbox purchases through the handlers', async () => {
  const w = world();
  const r = res(); await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ environment: 'Sandbox' }), NOW, 's1', 'Sandbox'), r, w.deps);
  const row = w.rows.get(KEY);
  ok(r.statusCode === 200 && row.environment === 'Sandbox' && row.counts === false && row.did === ALICE, 'a Sandbox notification is stored for its DID and does not count');
  const r2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ environment: 'Sandbox', signedDate: NOW }), 'Sandbox') }, 'alice'), r2, w.deps);
  ok(r2.statusCode === 200 && r2.body.supporter.active === false && r2.body.supporter.source === 'apple' && r2.body.supporter.sources.length === 0, 'verify answers the union: Sandbox lights no public badge');

  const w2 = world(); const on = { ...w2.deps, cfg: { sandboxBadges: true } };
  const r3 = res(); await handleVerify(post({ signedTransaction: w2.sign('transaction', tx({ environment: 'Sandbox', signedDate: NOW }), 'Sandbox') }, 'alice'), r3, on);
  ok(r3.statusCode === 200 && r3.body.supporter.active === true && r3.body.supporter.sources.join() === 'apple', 'with APPSTORE_SANDBOX_BADGES it does');
  const renewal = (environment) => w2.sign('renewal', { originalTransactionId: '2000000123456789', autoRenewStatus: 0 }, environment);
  const r4 = res(); await handleVerify(post({ signedTransaction: w2.sign('transaction', tx({ environment: 'Sandbox', signedDate: NOW + 1 }), 'Sandbox'), signedRenewalInfo: renewal('Production') }, 'alice'), r4, on);
  ok(r4.statusCode === 400 && r4.body.code === 'invalid', "renewal info is verified in its transaction's environment");
  const r5 = res(); await handleVerify(post({ signedTransaction: w2.sign('transaction', tx({ environment: 'Sandbox', signedDate: NOW + 1 }), 'Sandbox'), signedRenewalInfo: renewal('Sandbox') }, 'alice'), r5, on);
  ok(r5.statusCode === 200 && w2.rows.get(KEY).will_renew === false, 'and its auto-renew status is kept');
});

await group('what each endpoint answers when it is not set up, or something is down', async () => {
  const w = world();
  const off = { ...w.deps, configured: false, verify: null };
  for (const [name, handler, req] of [
    ['account-token', handleAccountToken, post({}, 'alice')],
    ['verify', handleVerify, post({ signedTransaction: 'a.b.c' }, 'alice')],
    ['notifications', handleNotification, post({ signedPayload: 'a.b.c' })],
  ]) {
    const r = res(); await handler(req, r, off);
    ok(r.statusCode === 503 && r.body.success === false && r.body.code === 'not_configured', `${name}: 503 not_configured without App Store config or Supabase`);
  }
  const o1 = res(); await handleAccountToken({ method: 'OPTIONS', headers: {} }, o1, off);
  const o2 = res(); await handleVerify({ method: 'OPTIONS', headers: {} }, o2, off);
  ok([o1, o2].every((r) => r.statusCode === 200 && r.headers['access-control-allow-origin'] === '*' && /Authorization/.test(r.headers['access-control-allow-headers'])), 'OPTIONS answers the preflight on the two session endpoints');
  const g1 = res(); await handleAccountToken({ method: 'GET', headers: {} }, g1, w.deps);
  const g2 = res(); await handleVerify({ method: 'GET', headers: {} }, g2, w.deps);
  ok(g1.statusCode === 405 && g2.statusCode === 405, 'GET → 405 on both');

  const away = { ...w.deps, validateSession: async () => ({ userDid: null, error: 'QUERY_ERROR' }) };
  const d1 = res(); await handleAccountToken(post({}, 'alice'), d1, away);
  const d2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }, 'alice'), d2, away);
  ok([d1, d2].every((r) => r.statusCode === 503 && r.body.authenticated === false), 'a session store that failed is a 503 (retry), never a 401');
  const u1 = res(); await handleAccountToken(post({}, 'mallory'), u1, w.deps);
  const u2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }, 'mallory'), u2, w.deps);
  ok([u1, u2].every((r) => r.statusCode === 401 && r.body.authenticated === false) && w.rows.size === 0, 'a session token nobody holds → 401, nothing written');

  const ocsp = async () => { const e = new Error('ocsp'); e.status = A.V.RETRYABLE_VERIFICATION_FAILURE; e.retryable = true; throw e; };
  const v1 = res(); await handleVerify(post({ signedTransaction: 'a.b.c' }, 'alice'), v1, { ...w.deps, verify: ocsp });
  const v2 = res(); await handleNotification(post({ signedPayload: 'a.b.c' }), v2, { ...w.deps, verify: ocsp });
  ok([v1, v2].every((r) => r.statusCode === 503 && r.body.code === 'retry'), 'OCSP trouble → 503 retry, from verify and from notifications');
  const nested = (kind, j, o) => (kind === 'notification' ? w.deps.verify(kind, j, o) : ocsp());
  const first = notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW, 'd1');
  const v3 = res(); await handleNotification(first, v3, { ...w.deps, verify: nested });
  ok(v3.statusCode === 503 && w.notes.get('d1').done === false && w.rows.size === 0, 'OCSP trouble on the nested transaction → 503, and the notification stays unfinished');
  const v4 = res(); await handleNotification(first, v4, w.deps);
  ok(v4.statusCode === 200 && !v4.body.duplicate && w.rows.get(KEY)?.state === 'active' && w.notes.get('d1').done, 'delivered again, a notification seen but not finished is processed');

  const failing = { ...w.deps.entitlements, byExternalId: async () => { throw new Error('the database is away'); } };
  const e1 = res(); const e2 = res(); const e3 = res();
  await quietly(async () => {
    await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }, 'alice'), e1, { ...w.deps, entitlements: failing });
    await handleNotification(notification(w, 'DID_RENEW', null, 1, tx(), NOW + 1, 'd2'), e2, { ...w.deps, entitlements: failing });
    await handleAccountToken(post({}, 'alice'), e3, { ...w.deps, appleDb: { ...w.deps.appleDb, tokenFor: async () => { throw new Error('the database is away'); } } });
  });
  ok(e1.statusCode === 500 && e1.body.success === false, 'verify: a database error → 500');
  ok(e2.statusCode === 500 && w.notes.get('d2').done === false, 'notifications: a database error → 500 (Apple retries), left unfinished');
  ok(e3.statusCode === 503 && e3.body.code === 'retry', 'account-token: a database error → 503 retry');

  const big1 = res(); await handleVerify(post({ signedTransaction: `a.${'b'.repeat(16 * 1024)}.c` }, 'alice'), big1, w.deps);
  const big2 = res(); await handleNotification(post({ signedPayload: 'x'.repeat(64 * 1024 + 1) }), big2, w.deps);
  ok(big1.statusCode === 400 && big2.statusCode === 400, 'an oversized JWS is refused before it is verified');
});

await group('configuration', () => {
  const full = A.appStoreConfig({
    APPSTORE_BUNDLE_ID: ' to.atpota.tracker ', APPSTORE_APP_APPLE_ID: ' 6700000000 ', APPSTORE_ONLINE_CHECKS: 'false', APPSTORE_SANDBOX_BADGES: 'true',
    APPSTORE_ISSUER_ID: 'issuer', APPSTORE_KEY_ID: 'KEY', APPSTORE_PRIVATE_KEY: '-----BEGIN PRIVATE KEY-----\\nabc\\n-----END PRIVATE KEY-----',
  });
  ok(full.bundleId === 'to.atpota.tracker' && full.appAppleId === 6700000000 && full.onlineChecks === false && full.sandboxBadges === true, 'values are trimmed and typed');
  ok(full.api?.issuerId === 'issuer' && full.api.keyId === 'KEY' && full.api.privateKey.split('\n').length === 3, "the In-App Purchase key's \\n become newlines");
  const plain = A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker', APPSTORE_APP_APPLE_ID: '6700000000' });
  ok(plain.onlineChecks === true && plain.sandboxBadges === false && plain.api === null, 'defaults: OCSP on, Sandbox badges off, no API key');
  ok(['abc', '0', '12.5', '-5', '1e9', ' '].every((id) => !A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker', APPSTORE_APP_APPLE_ID: id }))), 'an Apple ID that is not a whole positive number is not configured');
  ok(A.apiClient('Production', plain) === null, 'no API client without the In-App Purchase key');
});

// ── The live stores over a fake Supabase client ────────────────────────────
// As much of supabase-js as lib/supporters.js#liveStore and
// lib/appstore-db.js#liveAppleDb ask for. The rpc is the JS twin of the SQL
// function, so what is checked here is the plumbing: the parameters sent,
// the answers read back, and every failure leaving coded.
function fakeSupabase() {
  const tables = { trackerapp_supporter_entitlements: [], trackerapp_appstore_accounts: [], trackerapp_appstore_notifications: [] };
  const state = { fail: null, rpc: [] }; // fail: an error object to answer, or 'throw'
  const answer = (make) => {
    if (state.fail === 'throw') return Promise.reject(new Error('fetch failed'));
    if (state.fail) return Promise.resolve({ data: null, error: state.fail });
    return Promise.resolve().then(make);
  };
  const from = (table) => {
    const q = { op: 'select', filters: [], one: null, returning: false };
    const hit = (r) => q.filters.every((f) => f(r));
    const run = () => {
      const all = tables[table];
      if (q.op === 'upsert') {
        const at = all.findIndex((r) => r[q.conflict] === q.row[q.conflict]);
        if (at < 0) all.push({ ...q.row });
        else if (!q.ignore) all[at] = { ...all[at], ...q.row };
        return { data: null, error: null };
      }
      if (q.op === 'update') {
        const rows = all.filter(hit);
        rows.forEach((r) => Object.assign(r, q.patch));
        return { data: q.returning ? rows.map((r) => ({ ...r })) : null, error: null };
      }
      const found = all.filter(hit).map((r) => ({ ...r }));
      if (q.one === 'single') return found.length === 1 ? { data: found[0], error: null } : { data: null, error: { code: 'PGRST116', message: 'no single row' } };
      if (q.one === 'maybe') return found.length > 1 ? { data: null, error: { code: 'PGRST116', message: 'more than one row' } } : { data: found[0] || null, error: null };
      return { data: found, error: null };
    };
    const api = {
      select: () => { if (q.op !== 'select') q.returning = true; return api; },
      eq: (col, value) => (q.filters.push((r) => r[col] === value), api),
      is: (col, value) => (q.filters.push((r) => (r[col] ?? null) === value), api),
      maybeSingle: () => ((q.one = 'maybe'), api),
      single: () => ((q.one = 'single'), api),
      upsert: (row, opts) => ((q.op = 'upsert'), (q.row = row), (q.conflict = opts?.onConflict), (q.ignore = !!opts?.ignoreDuplicates), api),
      update: (patch) => ((q.op = 'update'), (q.patch = patch), api),
      then: (resolve, reject) => answer(run).then(resolve, reject),
    };
    return api;
  };
  const rpc = (name, params) => answer(() => {
    state.rpc.push({ name, params });
    const row = Object.fromEntries(Object.entries(params).map(([k, v]) => [k.replace(/^p_/, ''), v]));
    const all = tables.trackerapp_supporter_entitlements;
    const at = all.findIndex((r) => r.provider === row.provider && r.external_id === row.external_id);
    const { row: next, applied } = S.mergeEntitlement(at < 0 ? undefined : all[at], row, NOW);
    if (at < 0) all.push(next);
    else all[at] = next;
    return { data: applied ? [{ ...next }] : [], error: null };
  });
  return { tables, state, client: { from, rpc } };
}

let supabase = null; // what lib/supabase.js#getSupabaseClient answers below
const supabasePath = require.resolve('../lib/supabase.js');
require.cache[supabasePath] = {
  id: supabasePath,
  filename: supabasePath,
  loaded: true,
  exports: { getSupabaseClient: () => supabase, isSupabaseAvailable: () => !!supabase },
};
const D = require('../lib/appstore-db.js');
const SQL = readFileSync(join(HERE, '../../sql/025_supporters_apple.sql'), 'utf8');
const coded = async (fn) => { try { await fn(); return null; } catch (e) { return e.code || 'uncoded'; } };

await group('the live stores over a fake Supabase client', async () => {
  const db = fakeSupabase();
  supabase = db.client;
  const store = S.liveStore();
  const event = { provider: 'apple', externalId: 77, did: null, state: 'active', tier: 'monthly', productId: MONTHLY, environment: 'Production', expiresAt: NOW + DAY, willRenew: true, signedAt: NOW };

  const stored = await store.apply(event);
  const sent = db.state.rpc[0];
  const declared = SQL.slice(SQL.indexOf('FUNCTION trackerapp.trackerapp_apply_entitlement('), SQL.indexOf(') RETURNS SETOF')).match(/\bp_[a-z_]+/g) || [];
  ok(sent.name === 'trackerapp_apply_entitlement' && declared.length === 13 && Object.keys(sent.params).sort().join() === [...declared].sort().join(), "apply sends exactly the SQL function's 13 parameters");
  ok(sent.params.p_external_id === '77' && sent.params.p_counts === true && sent.params.p_signed_at === new Date(NOW).toISOString() && sent.params.p_expires_at === new Date(NOW + DAY).toISOString() && sent.params.p_grace_expires_at === null && sent.params.p_customer_ref === null, 'as text, a boolean, ISO times and nulls');
  ok(stored && stored.external_id === '77' && stored.state === 'active', 'apply answers the stored row');
  ok((await store.apply({ ...event, state: 'expired', signedAt: NOW - 1 })) === null && db.tables.trackerapp_supporter_entitlements[0].state === 'active', 'an older event answers null and changes nothing');
  ok((await store.byExternalId('apple', 77))?.tier === 'monthly' && (await store.byExternalId('apple', 78)) === null, 'byExternalId: the row, or null');

  const claimed = await store.claim('apple', 77, BOB);
  ok(claimed?.did === BOB && claimed.state === 'active' && claimed.signed_at === new Date(NOW).toISOString(), 'claim gives a row nobody holds to the DID and leaves the event');
  ok((await store.claim('apple', 77, ALICE)) === null && db.tables.trackerapp_supporter_entitlements[0].did === BOB, 'claim never takes a row someone holds');
  ok((await store.claim('apple', 78, ALICE)) === null, 'nor makes one');
  await store.apply({ provider: 'stripe', externalId: 'sub_9', did: BOB, state: 'inactive', tier: 'yearly', customerRef: 'cus_9', signedAt: NOW });
  const read = await S.readSupport(BOB, { nowMs: NOW });
  ok(read.rows.length === 2 && read.supporter.active && read.supporter.sources.join() === 'apple' && (await S.readSupport(ALICE, { nowMs: NOW })).supporter === null, 'readSupport reads through the live store by default: the union, or null with no row');

  const calls = {
    forDid: () => store.forDid(BOB), byExternalId: () => store.byExternalId('apple', 77), readSupport: () => S.readSupport(BOB),
    apply: () => store.apply(event), claim: () => store.claim('apple', 77, BOB),
  };
  const want = { forDid: S.SUPPORTER_READ_FAILED, byExternalId: S.SUPPORTER_READ_FAILED, readSupport: S.SUPPORTER_READ_FAILED, apply: S.SUPPORTER_WRITE_FAILED, claim: S.SUPPORTER_WRITE_FAILED };
  const codes = async () => Object.fromEntries(await Promise.all(Object.entries(calls).map(async ([k, fn]) => [k, await coded(fn)])));
  const same = (got) => Object.keys(want).every((k) => got[k] === want[k]);
  db.state.fail = { code: '57P01', message: 'connection reset' };
  ok(same(await codes()), 'an error answer leaves coded: reads SUPPORTER_READ_FAILED, writes SUPPORTER_WRITE_FAILED');
  db.state.fail = 'throw';
  ok(same(await codes()), 'so does a request that throws');
  db.state.fail = null;
  supabase = null;
  ok(same(await codes()), 'and no Supabase at all: never "not a supporter"');
  supabase = db.client;

  const apple = D.liveAppleDb();
  const t1 = await apple.tokenFor(ALICE);
  const t2 = await apple.tokenFor(ALICE);
  ok(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(t1) && t1 === t2 && db.tables.trackerapp_appstore_accounts.length === 1, "tokenFor: a random v4 UUID, issued once and the same ever after");
  ok((await apple.tokenFor(BOB)) !== t1 && (await apple.didForToken(t1)) === ALICE && (await apple.didForToken(TOKEN_A)) === null, "each DID its own; didForToken finds the DID, or null");
  const note = { notificationUUID: '11111111-1111-4111-8111-111111111111', notificationType: 'DID_RENEW', subtype: undefined, signedDate: NOW };
  const s0 = await apple.notificationState(note.notificationUUID);
  await apple.recordNotification(note, 'Sandbox');
  const s1 = await apple.notificationState(note.notificationUUID);
  await apple.markProcessed(note.notificationUUID, '77');
  await apple.recordNotification(note, 'Sandbox');
  const s2 = await apple.notificationState(note.notificationUUID);
  ok(`${s0} ${s1} ${s2}` === 'new pending done', 'a notification is new, then pending, then done, and recording it again does not reopen it');
  const logged = db.tables.trackerapp_appstore_notifications[0];
  ok(db.tables.trackerapp_appstore_notifications.length === 1 && logged.notification_type === 'DID_RENEW' && logged.subtype === null && logged.environment === 'Sandbox' && logged.signed_at === new Date(NOW).toISOString() && logged.original_transaction_id === '77', 'the log keeps the type, environment, signed time and transaction, and no JWS');

  // The three handlers, end to end over both live stores (Apple still faked).
  const w = world();
  const deps = { ...w.deps, entitlements: store, appleDb: apple };
  const r1 = res(); await handleAccountToken(post({}, 'alice'), r1, deps);
  ok(r1.statusCode === 200 && r1.body.appAccountToken === t1, 'account-token answers the stored token');
  const mine = tx({ originalTransactionId: '2000000999', appAccountToken: t1.toUpperCase() });
  const r2 = res(); await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, mine, NOW, '22222222-2222-4222-8222-222222222222'), r2, deps);
  const r3 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', { ...mine, signedDate: NOW - 60_000 }) }, 'alice'), r3, deps);
  ok(r2.statusCode === 200 && r3.statusCode === 200 && r3.body.supporter.active && r3.body.supporter.tier === 'monthly' && (await store.byExternalId('apple', '2000000999')).did === ALICE, "a notification names the DID by its token, and that DID's verify answers the badge");
  supabase = null;
  const r4 = res(); const r5 = res(); const r6 = res();
  await quietly(async () => {
    await handleAccountToken(post({}, 'alice'), r4, deps);
    await handleVerify(post({ signedTransaction: w.sign('transaction', mine) }, 'alice'), r5, deps);
    await handleNotification(notification(w, 'DID_RENEW', null, 1, mine, NOW + 1, '33333333-3333-4333-8333-333333333333'), r6, deps);
  });
  ok(r4.statusCode === 503 && r5.statusCode === 500 && r6.statusCode === 500, 'with Supabase gone: account-token 503, verify and notifications 500');
});

await group('lib and sql/025 name the same things', () => {
  const list = (re) => (SQL.match(re)?.[1] || '').match(/'[a-z_]+'/g)?.map((v) => v.slice(1, -1)).sort().join();
  ok(list(/CHECK \(provider IN \(([^)]*)\)/) === [...S.PROVIDERS].sort().join(), 'the providers');
  ok(list(/CHECK \(state IN \(([^)]*)\)/) === [...S.STATES].sort().join(), 'the states');
  ok([S.ENTITLEMENTS_TABLE, D.ACCOUNTS_TABLE, D.NOTIFICATIONS_TABLE].every((t) => SQL.includes(`CREATE TABLE IF NOT EXISTS trackerapp.${t} (`)), 'the three private tables');
  ok((SQL.match(/INTERVAL '1 day'/g) || []).length === 2 && S.EXPIRY_SLACK_MS === DAY, "the view's one day of slack");
  // What only a database can show was run in PGlite for the build (24's Build
  // corrections); these hold the statements those runs rest on in place.
  const view = SQL.slice(SQL.indexOf('CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS'), SQL.indexOf('-- ── 4.'));
  ok(/SELECT e\.did, 'active'::text AS status\n/.test(view) && !/'inactive'/.test(view) && /\nGROUP BY e\.did;/.test(view), 'the public view lists only who supports now (nobody lapsed, refunded or Sandbox), one read-only row per DID');
  ok(/REVOKE ALL ON trackerapp\.trackerapp_supporters FROM anon, authenticated;\nGRANT SELECT ON trackerapp\.trackerapp_supporters TO anon, authenticated, service_role;/.test(view) && !/security_invoker\s*=/.test(SQL), "the client roles hold SELECT on it and nothing else, and it keeps its owner's rights (no security_invoker)");
  ok([S.ENTITLEMENTS_TABLE, D.ACCOUNTS_TABLE, D.NOTIFICATIONS_TABLE].every((t) => SQL.includes(`\nGRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.${t} TO service_role;`)), "the backend's role is granted the three private tables by name (no default privileges needed)");
  const carry = SQL.slice(SQL.indexOf('RENAME TO trackerapp_supporters_016;'), SQL.indexOf('-- The old table stays'));
  ok(carry.includes('INSERT INTO trackerapp.trackerapp_supporter_entitlements') && /\n {2}END IF;\nEND \$\$;/.test(carry) && (SQL.match(/FROM trackerapp\.trackerapp_supporters_016\b/g) || []).length === 1, "016's rows are carried over once, in the run that moves the table aside");
  ok(/SELECT DISTINCT ON \(1, 2\)/.test(carry) && /ORDER BY 1, 2, s\.updated_at DESC/.test(carry) && /NULLIF\(s\.stripe_subscription, ''\)/.test(carry) && /WHERE EXCLUDED\.signed_at > e\.signed_at;/.test(carry) && !/DO NOTHING/.test(SQL), 'two 016 rows naming one subscription: the row written last holds it, and a later-written row replaces an earlier attempt');
});

// ── The real library, over a certificate chain made here ───────────────────
// Apple signs with a leaf under an intermediate under Apple Root CA - G3, and
// the library wants the leaf and the intermediate to carry Apple's two marker
// extensions. This makes such a chain under a root of its own, so the real
// SignedDataVerifier runs (OCSP off: no network) and answers what it answers.
await group('the real library, over a chain made here (OCSP off)', async () => {
  let lib;
  let KJUR;
  try {
    lib = require('@apple/app-store-server-library');
    ({ KJUR } = createRequire(require.resolve('@apple/app-store-server-library'))('jsrsasign'));
  } catch {
    console.log('  (@apple/app-store-server-library is not installed here: npm install, then run again for the real verifiers)');
    return;
  }
  ok(Object.entries(A.V).every(([name, n]) => lib.VerificationStatus[name] === n) && Object.keys(A.V).length * 2 === Object.keys(lib.VerificationStatus).length, "A.V is the installed library's VerificationStatus");
  ok(lib.Environment.PRODUCTION === 'Production' && lib.Environment.SANDBOX === 'Sandbox', "its environment names are the ones the rows keep");

  const pair = () => generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const pem = (key, type) => key.export({ type, format: 'pem' });
  const certificate = ({ subject, issuer, key, signer, ca, marker, serial }) => {
    const ext = [{ extname: 'basicConstraints', cA: ca, critical: true }];
    if (marker) ext.push({ extname: marker, extn: '0500' });
    const c = new KJUR.asn1.x509.Certificate({
      version: 3, serial: { int: serial }, issuer: { str: `/CN=${issuer}` }, subject: { str: `/CN=${subject}` },
      notbefore: '250101000000Z', notafter: '360101000000Z',
      sbjpubkey: pem(key.publicKey, 'spki'), ext, sigalg: 'SHA256withECDSA', cakey: pem(signer.privateKey, 'pkcs8'),
    });
    return Buffer.from(c.getEncodedHex(), 'hex');
  };
  const chain = () => {
    const rootKey = pair(); const midKey = pair(); const leafKey = pair();
    const root = certificate({ subject: 'Check Root', issuer: 'Check Root', key: rootKey, signer: rootKey, ca: true, serial: 1 });
    const mid = certificate({ subject: 'Check Intermediate', issuer: 'Check Root', key: midKey, signer: rootKey, ca: true, marker: '1.2.840.113635.100.6.2.1', serial: 2 });
    const leaf = certificate({ subject: 'Check Leaf', issuer: 'Check Intermediate', key: leafKey, signer: midKey, ca: false, marker: '1.2.840.113635.100.6.11.1', serial: 3 });
    const b64 = (v) => Buffer.from(v).toString('base64url');
    const sign = (payload) => {
      const head = { alg: 'ES256', x5c: [leaf, mid, root].map((der) => der.toString('base64')) };
      const input = `${b64(JSON.stringify(head))}.${b64(JSON.stringify(payload))}`;
      return `${input}.${b64(createSign('SHA256').update(input).sign({ key: leafKey.privateKey, dsaEncoding: 'ieee-p1363' }))}`;
    };
    return { root, sign };
  };
  const ours = chain();
  const theirs = chain(); // the same shape under another root: a forgery
  const APPLE_ID = 6700000000;
  const cfg = A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker', APPSTORE_APP_APPLE_ID: String(APPLE_ID), APPSTORE_ONLINE_CHECKS: 'false' });
  const verify = A.makeVerify(A.liveVerifiers(cfg, [ours.root]));
  const failed = async (fn) => { try { await fn(); return null; } catch (e) { return e; } };
  const signedNote = (sign, environment, t, over = {}) => sign({
    notificationType: 'SUBSCRIBED', subtype: 'INITIAL_BUY', notificationUUID: '44444444-4444-4444-8444-444444444444', version: '2.0', signedDate: NOW,
    data: {
      bundleId: 'to.atpota.tracker', environment, status: 1, ...(environment === 'Production' ? { appAppleId: APPLE_ID } : {}),
      signedTransactionInfo: sign(t),
      signedRenewalInfo: sign({ originalTransactionId: t.originalTransactionId, autoRenewStatus: 1, environment, signedDate: NOW }),
      ...over,
    },
  });

  const production = await verify('transaction', ours.sign(tx()));
  ok(production.environment === 'Production' && production.value.originalTransactionId === '2000000123456789' && production.value.appAccountToken === TOKEN_A, 'a Production transaction verifies and decodes');
  ok((await verify('transaction', ours.sign(tx({ environment: 'Sandbox' })))).environment === 'Sandbox', 'a Sandbox transaction: the Production verifier says INVALID_ENVIRONMENT and Sandbox takes it');
  ok((await verify('notification', signedNote(ours.sign, 'Production', tx()))).environment === 'Production', 'a Production notification verifies');
  ok((await verify('notification', signedNote(ours.sign, 'Sandbox', tx({ environment: 'Sandbox' })))).environment === 'Sandbox', 'a Sandbox notification (no appAppleId): INVALID_APP_IDENTIFIER, and Sandbox takes it');
  const other = await failed(() => verify('transaction', ours.sign(tx({ bundleId: 'com.other.app' }))));
  ok(other?.status === A.V.INVALID_APP_IDENTIFIER && other.retryable === false, "another app's transaction is refused");
  const otherNote = await failed(() => verify('notification', signedNote(ours.sign, 'Production', tx(), { bundleId: 'com.other.app' })));
  ok(otherNote?.status === A.V.INVALID_APP_IDENTIFIER && otherNote.retryable === false, "and another app's notification, by both verifiers");
  const wrongId = await failed(() => verify('notification', signedNote(ours.sign, 'Production', tx(), { appAppleId: 1 })));
  ok(wrongId?.status === A.V.INVALID_ENVIRONMENT || wrongId?.status === A.V.INVALID_APP_IDENTIFIER, 'a Production notification with another Apple ID is refused');
  const parts = ours.sign(tx()).split('.');
  parts[1] = Buffer.from(JSON.stringify(tx({ expiresDate: NOW + 3650 * DAY }))).toString('base64url');
  const tampered = await failed(() => verify('transaction', parts.join('.')));
  ok(tampered?.status === A.V.VERIFICATION_FAILURE && tampered.retryable === false, 'a payload changed after signing is refused');
  const forged = await failed(() => verify('transaction', theirs.sign(tx())));
  ok(forged?.status === A.V.VERIFICATION_FAILURE, 'a chain under another root is refused');
  const garbage = await failed(() => verify('transaction', 'a.b.c'));
  ok(garbage && garbage.retryable === false, 'something that is not a JWS is refused, not retried');
  const apple = A.makeVerify(A.liveVerifiers(cfg));
  const notApple = await failed(() => apple('transaction', ours.sign(tx())));
  ok(notApple?.status === A.V.VERIFICATION_FAILURE, 'by default only the embedded Apple root is trusted (it parses, and refuses this chain)');
  ok((await failed(async () => A.liveVerifiers({ ...cfg, appAppleId: null }))) !== null, 'the Production verifier cannot be built without the Apple ID');

  // The handlers on really signed payloads, over the in-memory database.
  const w = world();
  const deps = { ...w.deps, verify };
  const r1 = res(); await handleNotification(post({ signedPayload: signedNote(ours.sign, 'Production', tx()) }), r1, deps);
  const row = w.rows.get(KEY);
  ok(r1.statusCode === 200 && row?.did === ALICE && row.state === 'active' && row.counts === true && row.will_renew === true && row.signed_at === new Date(NOW).toISOString(), 'a signed notification, its transaction and its renewal info become an active row for the token\'s DID');
  const r2 = res(); await handleVerify(post({ signedTransaction: ours.sign(tx({ signedDate: NOW + 1 })), signedRenewalInfo: ours.sign({ originalTransactionId: '2000000123456789', autoRenewStatus: 0, environment: 'Production', signedDate: NOW + 1 }) }, 'alice'), r2, deps);
  ok(r2.statusCode === 200 && r2.body.supporter.active && w.rows.get(KEY).will_renew === false, 'a signed transaction and renewal info through verify');
  const r3 = res(); await handleVerify(post({ signedTransaction: ours.sign(tx({ originalTransactionId: '2000000555', environment: 'Sandbox', signedDate: NOW })) }, 'alice'), r3, deps);
  ok(r3.statusCode === 200 && w.rows.get('apple:2000000555').environment === 'Sandbox' && w.rows.get('apple:2000000555').counts === false, 'a signed Sandbox transaction is stored as Sandbox and does not count');
  const r4 = res(); await handleNotification(post({ signedPayload: signedNote(theirs.sign, 'Production', tx({ originalTransactionId: '2000000666' })) }), r4, deps);
  const r5 = res(); await handleVerify(post({ signedTransaction: theirs.sign(tx({ originalTransactionId: '2000000666' })) }, 'alice'), r5, deps);
  ok(r4.statusCode === 400 && r5.statusCode === 400 && r5.body.code === 'invalid' && !w.rows.has('apple:2000000666') && w.notes.size === 1, 'a forged notification and a forged transaction → 400, nothing written or logged');

  const withKey = A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker', APPSTORE_APP_APPLE_ID: String(APPLE_ID), APPSTORE_ISSUER_ID: 'issuer', APPSTORE_KEY_ID: 'KEY', APPSTORE_PRIVATE_KEY: pem(pair().privateKey, 'pkcs8').replace(/\n/g, '\\n') });
  ok(typeof A.apiClient('Sandbox', withKey)?.setAppAccountToken === 'function' && typeof A.apiClient('Production', withKey)?.requestTestNotification === 'function', 'with the In-App Purchase key there is an API client with Set App Account Token');
});

console.log(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
