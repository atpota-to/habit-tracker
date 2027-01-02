#!/usr/bin/env node
/**
 * check-appstore — the App Store supporter bench (docs/SUPPORTERS.md "App
 * Store (iOS)"; docs/ios/port/24-supporters-storekit.md §5.10).
 *
 * No network, no Supabase, no SQL run. Asserts the mapping from Apple's
 * signed data to an entitlement, the union rule and the merge on their JS
 * twins, sql/027's view and claim and sql/028's apply read as whole statements
 * against those twins (the slack, the bounds, the ordering guard, which columns fill
 * in, every grant), the claim rules (a stale verify still claims, a claim
 * lost to another account is a conflict), the Production-then-Sandbox
 * verification order, the embedded Apple root, the live store's error codes
 * over a fake Supabase client, and the three handlers over an in-memory
 * database: idempotent and order-proof notifications, a refund a stale verify
 * can't undo, Stripe and Apple together. Then Stripe's own path, the real
 * lib/stripe.js and api/stripe/* over a fake Stripe and a fake Supabase
 * client: the write's exact arguments (signed_at in ms, never after now), the
 * webhook (signed only, an unknown price never counts) and checkout (the
 * session's DID, a plan name, never the body's DID or a price id). The
 * future-dated signed_at bound is checked on the merge. The last group builds the real
 * verifiers from @apple/app-store-server-library when it is installed (npm
 * install) and shows they refuse a JWS Apple didn't sign; it is skipped, not
 * failed, without it.
 *
 *   node scripts/check-appstore.mjs     → exits 0 when all pass
 */

import Module, { createRequire } from 'node:module';
import { generateKeyPairSync, createSign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');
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
  console.log(name);
  await fn();
};
// The handlers log a line on each refusal and failure; keep the bench quiet.
const quiet = async (fn) => {
  const { warn, error } = console;
  console.warn = () => {};
  console.error = () => {};
  try {
    return await fn();
  } finally {
    console.warn = warn;
    console.error = error;
  }
};

const NOW = Date.parse('2026-10-20T12:00:00Z');
const DAY = 24 * 60 * 60 * 1000;
const MONTHLY = 'app.ethogram.supporter.monthly';
const YEARLY = 'app.ethogram.supporter.yearly';
const ALICE = 'did:plc:alice0000000000000000000';
const BOB = 'did:plc:bob00000000000000000000000';
const TOKEN_A = '8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77';
const TOKEN_B = '1b2c3d4e-0000-4000-8000-00000000000b';

const tx = (over = {}) => ({
  originalTransactionId: '2000000123456789', transactionId: '2000000123456790', productId: MONTHLY,
  bundleId: 'app.ethogram', environment: 'Production', inAppOwnershipType: 'PURCHASED',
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
  ok(m({ type: 'REFUND_REVERSED', status: 1, tx: tx({ revocationDate: NOW - DAY, revocationType: 'REFUND_FULL' }) }).state === 'active', 'REFUND_REVERSED reinstates even if the transaction still carries its revocationDate');
  ok(m({ type: 'REFUND_REVERSED', status: 2, tx: tx({ expiresDate: NOW - 2 * DAY }) }).state === 'expired', 'REFUND_REVERSED of a period that has ended reads as expired');
  ok(m({ type: 'REVOKE', tx: tx({ revocationDate: NOW, revocationType: 'FAMILY_REVOKE' }) }).state === 'revoked', 'a family revoke is revoked, not refunded');
  ok(m({ tx: tx({ revocationDate: NOW, revocationType: 'REFUND_PRORATED' }) }).state === 'refunded', 'a prorated refund turns the badge off');
  ok(m({ tx: tx({ productId: 'com.other.app.pro' }) }).ignore === 'not_ours', 'another product is ignored');
  ok(m({ tx: tx({ inAppOwnershipType: 'FAMILY_SHARED' }) }).ignore === 'family_shared', 'a family-shared copy earns no badge');
  ok(m({ tx: null }).ignore === 'no_transaction', 'no transaction');
  ok(m({ tx: tx({ inAppOwnershipType: 'ASSIGNED' }) }).ignore === 'not_purchased', 'an assigned seat earns no badge');
  const e = m({ tx: tx({ productId: YEARLY, appAccountToken: TOKEN_A.toUpperCase() }), renewal: { originalTransactionId: '2000000123456789', autoRenewStatus: 0 } });
  ok(e.tier === 'yearly' && e.token === TOKEN_A && e.willRenew === false, 'tier, lower-cased token, will-renew');
  ok(m({ tx: tx({ appAccountToken: 'not-a-uuid' }) }).token === null, 'a malformed token is no token');
  ok(m({ tx: tx(), renewal: { originalTransactionId: 'other', autoRenewStatus: 1 } }).willRenew === null, 'renewal info for another subscription is dropped');
  ok(m({ tx: tx({ environment: 'Sandbox' }) }).counts === false, 'Sandbox does not light the public badge');
  ok(m({ tx: tx({ environment: 'Sandbox' }), sandboxBadges: true }).counts === true, 'unless APPSTORE_SANDBOX_BADGES');
  ok(m({ tx: tx({ environment: 'Xcode' }), sandboxBadges: true }).counts === false, 'Xcode never counts');
  const retry = m({ tx: tx({ expiresDate: NOW - DAY }), renewal: { originalTransactionId: '2000000123456789', isInBillingRetryPeriod: true, gracePeriodExpiresDate: NOW + DAY } });
  ok(retry.state === 'grace' && retry.graceExpiresAt === NOW + DAY, 'verify path: billing retry inside the grace date is grace, until that date');
  ok(m({ tx: tx({ expiresDate: NOW - DAY }), renewal: { originalTransactionId: '2000000123456789', isInBillingRetryPeriod: true } }).state === 'billing_retry', 'verify path: billing retry with no grace date');
  ok(m({ tx: tx(), signedAt: undefined }).signedAt === tx().signedDate, 'signedAt falls back to the transaction\'s signedDate');
});

await group("the union rule on isActiveNow (the view's text is checked against it below)", () => {
  const row = (over) => ({ did: ALICE, provider: 'apple', counts: true, state: 'active', expires_at: new Date(NOW + DAY).toISOString(), updated_at: new Date(NOW).toISOString(), ...over });
  const vectors = [
    [row({}), true, 'active, expires tomorrow'],
    [row({ expires_at: new Date(NOW - DAY + 1).toISOString() }), true, 'expired 1 day minus 1 ms ago: inside the slack'],
    [row({ expires_at: new Date(NOW - DAY).toISOString() }), false, 'expired exactly 1 day ago: out (strict >)'],
    [row({ provider: 'stripe', expires_at: null }), true, 'Stripe active (no expiry kept)'],
    [row({ state: 'grace', grace_expires_at: new Date(NOW + 1).toISOString() }), true, 'grace until a moment from now'],
    [row({ state: 'grace', grace_expires_at: new Date(NOW).toISOString() }), false, 'grace ended now'],
    [row({ state: 'grace', grace_expires_at: null, expires_at: null }), false, 'grace with no dates'],
    [row({ state: 'grace', grace_expires_at: null, expires_at: new Date(NOW).toISOString() }), true, 'grace with no grace date: expiry + 1 day'],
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
  ok(S.stripeCustomerOf([
    { provider: 'stripe', customer_ref: 'cus_old', updated_at: '2026-01-01T00:00:00Z' },
    { provider: 'apple', customer_ref: null, updated_at: '2026-10-01T00:00:00Z' },
    { provider: 'stripe', customer_ref: 'cus_new', updated_at: '2026-06-01T00:00:00Z' },
  ]) === 'cus_new', "the portal opens the newest Stripe row's customer");
  ok(S.stripeCustomerOf([{ provider: 'apple', customer_ref: null }]) === null, 'an App Store-only supporter has no Stripe customer');
  // SEC-3: someone else's newer subscription on this DID never takes Manage over.
  const own = row({ provider: 'stripe', expires_at: null, customer_ref: 'cus_own', updated_at: '2026-06-01T00:00:00Z' });
  const other = row({ provider: 'stripe', state: 'inactive', expires_at: null, customer_ref: 'cus_other', updated_at: '2026-10-01T00:00:00Z' });
  ok(S.stripeCustomerOf([own, other], NOW) === 'cus_own', "the portal opens the newest active Stripe row's customer before a newer lapsed one");
  ok(S.stripeCustomerOf([{ ...own, state: 'inactive' }, other], NOW) === 'cus_other', 'with none active, the newest one (a lapsed supporter still reaches the portal)');
});

await group('mergeEntitlement is order-proof', () => {
  const a = { provider: 'apple', external_id: '1', did: ALICE, state: 'active', signed_at: '2026-10-01T00:00:00Z', tier: 'monthly' };
  const older = S.mergeEntitlement(a, { ...a, state: 'expired', did: null, signed_at: '2026-09-01T00:00:00Z' }, NOW);
  ok(!older.applied && older.row.state === 'active', 'an older event is not applied');
  const newer = S.mergeEntitlement(a, { ...a, state: 'refunded', did: null, tier: null, signed_at: '2026-10-02T00:00:00Z' }, NOW);
  ok(newer.applied && newer.row.state === 'refunded' && newer.row.did === ALICE && newer.row.tier === 'monthly', 'a newer event applies and never clears did or tier');
  const same = S.mergeEntitlement(a, { ...a, state: 'grace' }, NOW);
  ok(same.applied && same.row.state === 'grace', 'an equal signed_at applies (a retry of the same event is harmless)');
  const unsigned = S.mergeEntitlement(a, { ...a, state: 'inactive', signed_at: null }, NOW);
  ok(unsigned.applied && unsigned.row.state === 'inactive' && unsigned.row.signed_at === a.signed_at, 'an unsigned event applies and keeps the stored signed_at');
  // SEC-4: an event dated in the future counts as at most now + 5 minutes.
  const live = { ...a, signed_at: new Date(NOW - DAY).toISOString() };
  const forged = S.mergeEntitlement(live, { ...a, state: 'inactive', signed_at: '2100-01-01T00:00:00Z' }, NOW);
  ok(forged.applied && forged.row.signed_at === new Date(NOW + S.SIGNED_AT_SLACK_MS).toISOString(), 'a future-dated event is stored as now + 5 minutes, never its own date');
  // sql/028: a Stripe row whose account was deleted never gets one, nor a customer.
  const late = { ...a, provider: 'stripe', did: ALICE, customer_ref: 'cus_1', signed_at: null };
  const unowned = S.mergeEntitlement({ ...a, provider: 'stripe', did: null, customer_ref: null }, late, NOW);
  ok(unowned.applied && unowned.row.did === null && unowned.row.customer_ref === null, 'a Stripe row with no account stays with nobody, whatever a late event says');
  const owned = S.mergeEntitlement({ ...a, provider: 'stripe', did: ALICE, customer_ref: null }, late, NOW);
  ok(owned.row.did === ALICE && owned.row.customer_ref === 'cus_1', 'one with an account goes on filling in');
  const apple = S.mergeEntitlement({ ...a, did: null }, { ...a, did: BOB }, NOW);
  ok(apple.row.did === BOB, "and an App Store one with none can still be given its owner's");
  const later = S.mergeEntitlement(forged.row, { ...a, state: 'active', signed_at: new Date(NOW + 6 * 60 * 1000).toISOString() }, NOW + 6 * 60 * 1000);
  ok(later.applied && later.row.state === 'active', 'so a real event after that bound applies again (the row is never frozen)');
  const fresh = S.mergeEntitlement(null, { ...a, signed_at: '2100-01-01T00:00:00Z' }, NOW);
  ok(fresh.row.signed_at === new Date(NOW + S.SIGNED_AT_SLACK_MS).toISOString(), 'a new row is bounded too');
});

await group("sql/027's and 028's rules read as their JS twins (the text, not a database)", () => {
  // No SQL runs here: this reads the migration and compares whole statements
  // (comments dropped, whitespace folded) with the text the vectors above
  // stand for, so a clause added anywhere in a rule fails the bench, as does
  // editing a JS twin alone.
  const read = (file) => readFileSync(join(BACKEND, '..', 'sql', file), 'utf8').replace(/--.*$/gm, '').replace(/\s+/g, ' ');
  const sql = read('027_supporters_apple.sql');
  const sql028 = read('028_account_deletion.sql');
  const between = (from, to, text = sql) => { const i = text.indexOf(from); return i < 0 ? '' : text.slice(i, text.indexOf(to, i + from.length)); };
  const APPLY = 'trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ)';
  const CLAIM = 'trackerapp_claim_entitlement(TEXT, TEXT, TEXT)';
  const view = between('CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS', ';');
  const viewHead = "CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS SELECT e.did, 'active'::text AS status FROM trackerapp.trackerapp_supporter_entitlements e WHERE e.did IS NOT NULL GROUP BY e.did ";
  ok(view.startsWith(viewHead), 'the view: did and status only, claimed rows only, one per DID (isActiveNow: did null is false)');
  ok(view === `${viewHead}HAVING bool_or( e.counts AND ( (e.state = 'active' AND (e.expires_at IS NULL OR e.expires_at + INTERVAL '1 day' > NOW())) OR (e.state = 'grace' AND COALESCE(e.grace_expires_at, e.expires_at + INTERVAL '1 day') > NOW()) ) )`,
    "the view's HAVING is isActiveNow's rule and nothing else: counts, active within a day of expiry, grace until its date or expiry + a day");
  // 037 makes the view again with full access beside it: who pays is 027's rule still.
  const view037 = between('CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS', ';', read('037_full_access.sql'));
  ok(view037.includes(view.slice(viewHead.length)) && view037.includes("FROM trackerapp.trackerapp_supporter_entitlements e WHERE e.did IS NOT NULL AND e.provider <> 'grant' GROUP BY e.did"), "037's view keeps that rule word for word, for every row but a grant");
  ok(S.EXPIRY_SLACK_MS === 864e5 && (view.match(/INTERVAL '1 day'/g) || []).length === 2, "EXPIRY_SLACK_MS is the view's INTERVAL '1 day'");
  // 028 replaces 027's apply: the same but for the two columns that a Stripe
  // row whose account was deleted never gets back.
  const APPLY_HEAD = 'CREATE OR REPLACE FUNCTION trackerapp.trackerapp_apply_entitlement(';
  const apply = between(APPLY_HEAD, '$$;', sql028);
  const fills = (k) => `COALESCE(EXCLUDED.${k}, e.${k})`;
  const fillsUnlessUnowned = (k) => `CASE WHEN e.provider = 'stripe' AND e.did IS NULL THEN NULL ELSE ${fills(k)} END`;
  ok(apply.replace(fillsUnlessUnowned('did'), fills('did')).replace(fillsUnlessUnowned('customer_ref'), fills('customer_ref')) === between(APPLY_HEAD, '$$;') && apply.includes(fillsUnlessUnowned('did')) && apply.includes(fillsUnlessUnowned('customer_ref')),
    "028's apply is 027's, but for did and customer_ref on a Stripe row with no account");
  ok(apply.includes(" AS $$ INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e (provider, external_id, did, state, tier, product_id, environment, counts, expires_at, grace_expires_at, will_renew, customer_ref, signed_at) VALUES (p_provider, p_external_id, p_did, p_state, p_tier, p_product_id, p_environment, COALESCE(p_counts, TRUE), p_expires_at, p_grace_expires_at, p_will_renew, p_customer_ref, CASE WHEN p_signed_at IS NULL THEN NULL ELSE LEAST(p_signed_at, NOW() + INTERVAL '5 minutes') END) ON CONFLICT (provider, external_id) DO UPDATE SET "),
    "apply inserts the event as given and bounds signed_at at NOW() + 5 minutes, keeping a NULL (Postgres's LEAST skips NULLs)");
  ok(S.SIGNED_AT_SLACK_MS === 3e5, "SIGNED_AT_SLACK_MS is apply's INTERVAL '5 minutes'");
  ok(apply.endsWith(' WHERE e.signed_at IS NULL OR EXCLUDED.signed_at IS NULL OR EXCLUDED.signed_at >= e.signed_at RETURNING e.*; ')
    && apply.indexOf(' WHERE ') === apply.lastIndexOf(' WHERE '),
    "apply's ordering guard is mergeEntitlement's and nothing else: an equal or unsigned event applies");
  // Which columns fill in (COALESCE) and which are replaced: read from the
  // SQL's SET list, and from mergeEntitlement given an event of all nulls.
  const set = between('DO UPDATE SET', ' WHERE ', apply);
  const assigned = Object.fromEntries(set.replace('DO UPDATE SET', '').split(/,(?=\s*\w+\s*=)/).map((a) => a.trim().split(/\s*=\s*(.*)/)));
  const sqlFill = Object.keys(assigned).filter((k) => assigned[k] === fills(k) || (['did', 'customer_ref'].includes(k) && assigned[k] === fillsUnlessUnowned(k))).sort();
  const sqlReplace = Object.keys(assigned).filter((k) => assigned[k] === `EXCLUDED.${k}`).sort();
  const columns = Object.keys(S.toRow({ provider: 'apple', externalId: '1', state: 'active' })).filter((k) => k !== 'provider' && k !== 'external_id');
  const stored = Object.fromEntries(columns.map((k) => [k, k === 'signed_at' ? '2026-01-01T00:00:00.000Z' : `stored-${k}`]));
  const blank = Object.fromEntries(columns.map((k) => [k, null]));
  const merged = S.mergeEntitlement(stored, blank, NOW).row;
  const jsFill = columns.filter((k) => merged[k] === stored[k]).sort();
  const jsReplace = columns.filter((k) => merged[k] === null).sort();
  ok(sqlFill.join() === jsFill.join(), `the columns that only fill in agree (SQL ${sqlFill.join()} / JS ${jsFill.join()})`);
  ok(sqlReplace.join() === jsReplace.join(), `the columns an event replaces agree (SQL ${sqlReplace.join()} / JS ${jsReplace.join()})`);
  ok(assigned.updated_at === 'NOW()' && sqlFill.length + sqlReplace.length === columns.length, 'every column is assigned, and updated_at moves');
  const claim = between('CREATE OR REPLACE FUNCTION trackerapp.trackerapp_claim_entitlement(', '$$;');
  ok(claim.endsWith(' AS $$ UPDATE trackerapp.trackerapp_supporter_entitlements AS e SET did = p_did, updated_at = NOW() WHERE e.provider = p_provider AND e.external_id = p_external_id AND e.did IS NULL AND p_did IS NOT NULL RETURNING e.*; '),
    'the claim fills an empty did and nothing else, the whole body (claimEntitlement)');
  for (const [fn, text] of [[APPLY, sql], [APPLY, sql028], [CLAIM, sql]]) {
    const name = fn.split('(')[0];
    ok(between(`CREATE OR REPLACE FUNCTION trackerapp.${name}(`, ' AS $$', text).endsWith(') RETURNS SETOF trackerapp.trackerapp_supporter_entitlements LANGUAGE sql SET search_path = trackerapp, pg_temp'),
      `${name}: SQL, run as its caller, a fixed search_path`);
    ok(sql.includes(`REVOKE ALL ON FUNCTION trackerapp.${fn} FROM PUBLIC, anon, authenticated;`), `${name}: revoked from PUBLIC and the client roles`);
  }
  ok(!/SECURITY DEFINER|ALTER FUNCTION|ALTER DEFAULT PRIVILEGES/i.test(sql), 'no function runs as its owner, and none is altered after');
  // Every grant in the file, in order: the badge's SELECT to the client
  // roles, and the private tables and both functions to service_role only.
  ok((sql.match(/\bGRANT [^;]*;/g) || []).join('\n') === [
    'GRANT SELECT ON trackerapp.trackerapp_supporters TO anon, authenticated;',
    'GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_supporter_entitlements TO service_role;',
    'GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_appstore_accounts TO service_role;',
    'GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_appstore_notifications TO service_role;',
    `GRANT EXECUTE ON FUNCTION trackerapp.${APPLY} TO service_role;`,
    `GRANT EXECUTE ON FUNCTION trackerapp.${CLAIM} TO service_role;`,
  ].join('\n'), 'every grant 027 makes: the view to the client roles, the rest (both functions too) to service_role only');
});

await group('claimFor and ownerFor', () => {
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: ALICE }).did === ALICE, 'own token');
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: BOB }).conflict === 'other_account', "someone else's token");
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: null, existingDid: BOB }).conflict === 'other_account', 'a row someone else holds');
  const c = A.claimFor({ sessionDid: ALICE, tokenDid: null, existingDid: null });
  ok(c.did === ALICE && c.claimed === true, 'an unclaimed purchase is claimed by the session');
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: ALICE, existingDid: BOB }).did === ALICE, 'the token wins over a stale row');
  ok(A.ownerFor({ tokenDid: BOB, existingDid: ALICE }) === BOB, 'notification: token first');
  ok(A.ownerFor({ tokenDid: null, existingDid: ALICE }) === ALICE, 'notification: then the row');
  ok(A.ownerFor({ tokenDid: null, existingDid: null }) === null, 'notification: else unclaimed');
});

await group('verification order, the embedded root and the config', async () => {
  const thrower = (status) => ({ verifyAndDecodeTransaction: async () => { const e = new Error('x'); e.status = status; throw e; } });
  const good = (env) => ({ verifyAndDecodeTransaction: async () => ({ environment: env }) });
  const v1 = A.makeVerify({ Production: thrower(A.V.INVALID_ENVIRONMENT), Sandbox: good('Sandbox') });
  ok((await v1('transaction', 'a.b.c')).environment === 'Sandbox', 'falls back to Sandbox on INVALID_ENVIRONMENT');
  const v2 = A.makeVerify({ Production: thrower(A.V.VERIFICATION_FAILURE), Sandbox: good('Sandbox') });
  let e2; try { await v2('transaction', 'a.b.c'); } catch (e) { e2 = e; }
  ok(e2 && !e2.retryable, 'a bad signature does not try Sandbox');
  ok(e2 && e2.statuses.join() === 'Production:VERIFICATION_FAILURE', 'the error names each verifier\'s status for the logs');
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
  const v7 = A.makeVerify({ Production: thrower(A.V.INVALID_ENVIRONMENT), Sandbox: thrower(A.V.INVALID_ENVIRONMENT) });
  let e7; try { await v7('transaction', 'a.b.c'); } catch (e) { e7 = e; }
  ok(e7 && e7.statuses.join() === 'Production:INVALID_ENVIRONMENT,Sandbox:INVALID_ENVIRONMENT' && !e7.retryable, 'an Xcode transaction verifies in neither (never an Xcode verifier)');
  ok(A.rootFingerprintOk(), 'the embedded root is Apple Root CA - G3');
  ok(A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'app.ethogram', APPSTORE_APP_APPLE_ID: '6700000000' })), 'configured with bundle id and Apple ID');
  ok(!A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'app.ethogram' })), 'not configured without the Apple ID');
  ok(!A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'app.ethogram', APPSTORE_APP_APPLE_ID: 'abc' })), 'not configured with an Apple ID that is not a number');
  const cfg = A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'b', APPSTORE_APP_APPLE_ID: '1', APPSTORE_ISSUER_ID: 'i', APPSTORE_KEY_ID: 'k', APPSTORE_PRIVATE_KEY: 'line1\\nline2' });
  ok(cfg.onlineChecks === true && cfg.sandboxBadges === false && cfg.api && cfg.api.privateKey === 'line1\nline2', 'defaults: OCSP on, Sandbox badges off; the key\'s \\n become newlines');
  ok(A.appStoreConfig({ APPSTORE_ONLINE_CHECKS: 'false', APPSTORE_SANDBOX_BADGES: 'true' }).onlineChecks === false, 'APPSTORE_ONLINE_CHECKS=false turns OCSP off');
  ok(A.apiClient('Production', A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'b', APPSTORE_APP_APPLE_ID: '1' })) === null, 'no In-App Purchase key: no API client');
});

await group('the live store over a fake Supabase client: errors are coded, never "not a supporter"', async () => {
  const fake = (answer) => () => ({
    rpc: async () => answer(),
    from: () => {
      const q = { select: () => q, eq: () => q, maybeSingle: async () => answer(), then: (res, rej) => Promise.resolve().then(answer).then(res, rej) };
      return q;
    },
  });
  const code = async (fn) => { try { await fn(); return 'none'; } catch (e) { return e.code; } };
  const ev = { provider: 'apple', externalId: '1', did: ALICE, state: 'active' };
  ok(await code(() => S.liveStore(fake(() => ({ data: null, error: { message: 'x' } }))).apply(ev)) === S.SUPPORTER_WRITE_FAILED, 'a write error is SUPPORTER_WRITE_FAILED');
  ok(await code(() => S.liveStore(() => null).apply(ev)) === S.SUPPORTER_WRITE_FAILED, 'no Supabase on a write is SUPPORTER_WRITE_FAILED');
  ok(await code(() => S.liveStore(fake(() => ({ data: null, error: { message: 'x' } }))).forDid(ALICE)) === S.SUPPORTER_READ_FAILED, 'a read error is SUPPORTER_READ_FAILED');
  ok(await code(() => S.liveStore(fake(() => { throw new Error('fetch failed'); })).forDid(ALICE)) === S.SUPPORTER_READ_FAILED, 'a thrown read is SUPPORTER_READ_FAILED');
  ok(await code(() => S.liveStore(() => null).byExternalId('apple', '1')) === S.SUPPORTER_READ_FAILED, 'no Supabase on a read is SUPPORTER_READ_FAILED');
  ok(await S.liveStore(fake(() => ({ data: [], error: null }))).apply(ev) === null, 'an older event (no row back) applies as null');
  ok(await code(() => S.liveStore(fake(() => ({ data: null, error: { message: 'x' } }))).claim('apple', '1', ALICE)) === S.SUPPORTER_WRITE_FAILED, 'a failed claim is SUPPORTER_WRITE_FAILED');
  ok(await S.liveStore(fake(() => ({ data: [], error: null }))).claim('apple', '1', ALICE) === null, 'a row already claimed (no row back) claims as null');
  const claimCalls = [];
  const claimed = await S.liveStore(() => ({ rpc: async (name, args) => { claimCalls.push({ name, args }); return { data: [{ did: ALICE }], error: null }; } })).claim('apple', 2000000123456789, ALICE);
  ok(claimed && claimed.did === ALICE && claimCalls[0].name === 'trackerapp_claim_entitlement'
    && JSON.stringify(claimCalls[0].args) === JSON.stringify({ p_provider: 'apple', p_external_id: '2000000123456789', p_did: ALICE }), "a claim calls trackerapp_claim_entitlement with the function's three parameters");
  const rows = await S.liveStore(fake(() => ({ data: [{ did: ALICE }], error: null }))).forDid(ALICE);
  ok(rows.length === 1, 'a read answers its rows');
  ok(await code(() => S.readSupport(ALICE, { store: S.liveStore(() => null) })) === S.SUPPORTER_READ_FAILED, 'readSupport passes the read error on');
  let threw = null;
  try { S.toRow({ provider: 'paypal', externalId: 1, state: 'active' }); } catch (e) { threw = e; }
  ok(threw && /provider/.test(threw.message), 'an unknown provider is refused before any write');
});

// ── An in-memory database and fake Apple for the handlers ─────────────────
function world() {
  const rows = new Map();
  const tokens = new Map([[ALICE, TOKEN_A], [BOB, TOKEN_B]]);
  const notes = new Map();
  const signed = new Map(); // jws → { kind, value, environment }
  const stamped = [];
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
      const { row, applied } = S.claimEntitlement(rows.get(key), did, NOW);
      if (applied) rows.set(key, row);
      return applied ? row : null;
    },
    async byExternalId(p, id) { return rows.get(`${p}:${id}`) || null; },
    async forDid(did) { return [...rows.values()].filter((r) => r.did === did); },
  };
  const appleDb = {
    async tokenFor(did) { if (!tokens.has(did)) tokens.set(did, `00000000-0000-4000-8000-${String(tokens.size).padStart(12, '0')}`); return tokens.get(did); },
    async didForToken(t) { for (const [d, tk] of tokens) if (tk === t) return d; return null; },
    async notificationState(u) { const x = notes.get(u); return !x ? 'new' : x.done ? 'done' : 'pending'; },
    async recordNotification(nn, environment) { if (!notes.has(nn.notificationUUID)) notes.set(nn.notificationUUID, { done: false, environment, type: nn.notificationType }); },
    async markProcessed(u, otid) { notes.get(u).done = true; notes.get(u).otid = otid; },
  };
  const verify = async (kind, j, { environment } = {}) => {
    const s = signed.get(j);
    if (!s || s.kind !== kind || (environment && environment !== s.environment)) { const e = new Error('bad'); e.status = 1; throw e; }
    return { value: s.value, environment: s.environment };
  };
  const deps = {
    configured: true, cfg: { sandboxBadges: false }, verify, entitlements, appleDb, now: () => NOW,
    validateSession: async (t) => ({ userDid: t === 'alice' ? ALICE : t === 'bob' ? BOB : null, error: t === 'down' ? 'SUPABASE_UNAVAILABLE' : null }),
    setAppAccountToken: async (env, otid, token) => { stamped.push({ env, otid, token }); },
  };
  return { rows, notes, tokens, sign, deps, stamped };
}
function res() {
  const r = { statusCode: 0, body: null };
  r.status = (c) => { r.statusCode = c; return r; };
  r.json = (b) => { r.body = b; return r; };
  r.end = () => r;
  return r;
}
const post = (body, token) => ({ method: 'POST', body, headers: token ? { authorization: `Bearer ${token}` } : {} });
const notification = (w, type, subtype, status, t, signedDate, uuid, environment = 'Production', renewal = null) =>
  post({ signedPayload: w.sign('notification', { notificationType: type, subtype, notificationUUID: uuid, signedDate,
    data: { environment, status, signedTransactionInfo: w.sign('transaction', t, environment), ...(renewal ? { signedRenewalInfo: w.sign('renewal', renewal, environment) } : {}) } }, environment) });
const call = async (handler, req, deps) => { const r = res(); await quiet(() => handler(req, r, deps)); return r; };

await group('notifications: applied once, in order, idempotent', async () => {
  const w = world();
  const r1 = await call(handleNotification, notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW - 5 * DAY, 'u1'), w.deps);
  ok(r1.statusCode === 200, 'SUBSCRIBED → 200');
  const row = w.rows.get('apple:2000000123456789');
  ok(row && row.did === ALICE && row.state === 'active' && row.counts, 'the token names Alice; active; counts');
  ok(w.notes.get('u1').done && w.notes.get('u1').otid === '2000000123456789', 'the log row is marked processed with its subscription');
  const r2 = await call(handleNotification, notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW - 5 * DAY, 'u1'), w.deps);
  ok(r2.statusCode === 200 && r2.body.duplicate === true, 'the same notificationUUID again is a duplicate');
  await call(handleNotification, notification(w, 'REFUND', null, 5, tx({ revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW - DAY, 'u2'), w.deps);
  ok(w.rows.get('apple:2000000123456789').state === 'refunded', 'REFUND turns it off');
  const r4 = await call(handleNotification, notification(w, 'DID_RENEW', null, 1, tx(), NOW - 2 * DAY, 'u3'), w.deps);
  ok(r4.statusCode === 200 && w.rows.get('apple:2000000123456789').state === 'refunded', 'an older DID_RENEW arriving late does not undo the refund');
  const r5 = await call(handleNotification, notification(w, 'TEST', null, null, tx(), NOW, 'u4'), w.deps);
  ok(r5.statusCode === 200 && w.notes.get('u4').done && w.notes.get('u4').otid == null && w.rows.size === 1, 'TEST → 200, logged, nothing written');
  const r6 = await call(handleNotification, notification(w, 'SUBSCRIBED', null, 1, tx({ productId: 'com.other' }), NOW, 'u5'), w.deps);
  ok(r6.statusCode === 200 && w.rows.size === 1, 'another product → 200, nothing written');
  const r7 = await call(handleNotification, post({ signedPayload: 'forged.jws.value' }), w.deps);
  ok(r7.statusCode === 400 && r7.body.code === 'invalid', 'a payload that does not verify → 400');
  const r8 = await call(handleNotification, post({}), w.deps);
  ok(r8.statusCode === 400, 'no signedPayload → 400');
  const r9 = await call(handleNotification, { method: 'GET', headers: {} }, w.deps);
  ok(r9.statusCode === 405, 'GET → 405');
  const r10 = await call(handleNotification, post({ signedPayload: 'x'.repeat(64 * 1024 + 1) }), w.deps);
  ok(r10.statusCode === 400, 'a payload over 64 KB → 400');
  const r11 = await call(handleNotification, notification(w, 'REFUND_REVERSED', null, 1, tx({ revocationDate: NOW - DAY }), NOW, 'u6'), w.deps);
  ok(r11.statusCode === 200 && w.rows.get('apple:2000000123456789').state === 'active', 'REFUND_REVERSED (newer) puts the badge back');
});

await group('notifications: Sandbox, renewal info, retries and config', async () => {
  const w = world();
  const r1 = await call(handleNotification, notification(w, 'DID_FAIL_TO_RENEW', 'GRACE_PERIOD', 4, tx({ environment: 'Sandbox' }), NOW, 's1', 'Sandbox',
    { originalTransactionId: '2000000123456789', gracePeriodExpiresDate: NOW + 16 * DAY, autoRenewStatus: 1, environment: 'Sandbox' }), w.deps);
  const row = w.rows.get('apple:2000000123456789');
  ok(r1.statusCode === 200 && row.state === 'grace' && row.environment === 'Sandbox' && row.counts === false && row.will_renew === true, 'a Sandbox grace notification: stored, not counted, renews');
  ok(row.grace_expires_at === new Date(NOW + 16 * DAY).toISOString(), 'its grace date is kept');
  ok(w.notes.get('s1').environment === 'Sandbox', 'the log row keeps the environment');
  // A notification seen but not finished (the write failed) is processed again.
  const w2 = world();
  const failing = { ...w2.deps, entitlements: { ...w2.deps.entitlements, apply: async () => { const e = new Error('db down'); e.code = S.SUPPORTER_WRITE_FAILED; throw e; } } };
  const req = notification(w2, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW, 'p1');
  const f1 = await call(handleNotification, req, failing);
  ok(f1.statusCode === 500 && w2.notes.get('p1').done === false, 'a database error → 500 (Apple retries), logged as pending');
  const f2 = await call(handleNotification, req, w2.deps);
  ok(f2.statusCode === 200 && !f2.body.duplicate && w2.rows.get('apple:2000000123456789').state === 'active', 'the retry is processed, not called a duplicate');
  const ocsp = { ...w2.deps, verify: async () => { const e = new Error('ocsp'); e.status = A.V.RETRYABLE_VERIFICATION_FAILURE; e.retryable = true; throw e; } };
  const f3 = await call(handleNotification, post({ signedPayload: 'a.b.c' }), ocsp);
  ok(f3.statusCode === 503 && f3.body.code === 'retry', 'OCSP unreachable → 503 retry');
  const f4 = await call(handleNotification, post({ signedPayload: 'a.b.c' }), { ...w2.deps, configured: false });
  ok(f4.statusCode === 503 && f4.body.code === 'not_configured', 'not configured → 503 not_configured');
});

await group('notifications: a purchase with no token waits to be claimed', async () => {
  const w = world();
  await call(handleNotification, notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ appAccountToken: undefined }), NOW, 'n1'), w.deps);
  ok(w.rows.get('apple:2000000123456789').did === null, 'stored unclaimed (no badge for anyone)');
  const r = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: undefined, signedDate: NOW })) }, 'bob'), w.deps);
  ok(r.statusCode === 200 && r.body.supporter.active && w.rows.get('apple:2000000123456789').did === BOB, 'the first verify claims it for its session');
  ok(w.stamped.length === 1 && w.stamped[0].token === TOKEN_B && w.stamped[0].otid === '2000000123456789' && w.stamped[0].env === 'Production', "with the In-App Purchase key, Bob's token is stamped on it (Set App Account Token)");
  const r2 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: undefined, signedDate: NOW })) }, 'alice'), w.deps);
  ok(r2.statusCode === 409 && r2.body.code === 'other_account', 'a second account cannot take it');
  ok(w.stamped.length === 1, 'and nothing is stamped for it');
});

await group('verify: a JWS signed before the notification still claims an unclaimed purchase (C1)', async () => {
  // Apple signs the transaction before the notification that embeds it, so
  // the device's copy is older than the stored row: apply skips it whole.
  const w = world();
  const untokened = { appAccountToken: undefined };
  await call(handleNotification, notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ ...untokened, signedDate: NOW - 2000 }), NOW, 'c1'), w.deps);
  ok(w.rows.get('apple:2000000123456789').did === null, 'stored unclaimed, signed at NOW');
  const r = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ ...untokened, signedDate: NOW - 1000 })) }, 'bob'), w.deps);
  const row = w.rows.get('apple:2000000123456789');
  ok(r.statusCode === 200 && row.did === BOB, `the verify signed 1 s earlier claims it for its session (did ${row.did})`);
  ok(r.body.supporter && r.body.supporter.active && r.body.supporter.sources.join() === 'apple', 'and answers Bob as a supporter');
  ok(row.signed_at === new Date(NOW).toISOString() && row.state === 'active', "the stored event's signed_at and state stay (only the did is filled)");
  ok(w.stamped.length === 1 && w.stamped[0].token === TOKEN_B, "Bob's token is stamped on it");
  const r2 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ ...untokened, signedDate: NOW - 1000 })) }, 'alice'), w.deps);
  ok(r2.statusCode === 409 && w.rows.get('apple:2000000123456789').did === BOB && w.stamped.length === 1, 'then a second account still cannot take it');
  // A refund stored unclaimed: a stale verify fills the did, never the state.
  const w2 = world();
  await call(handleNotification, notification(w2, 'REFUND', null, 5, tx({ ...untokened, revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW, 'c2'), w2.deps);
  const r3 = await call(handleVerify, post({ signedTransaction: w2.sign('transaction', tx({ ...untokened, signedDate: NOW - 5 * DAY })) }, 'bob'), w2.deps);
  const refunded = w2.rows.get('apple:2000000123456789');
  ok(r3.statusCode === 200 && refunded.did === BOB && refunded.state === 'refunded' && r3.body.supporter.active === false, 'a stale JWS for a refunded purchase claims it and leaves it refunded');
  // A stale JWS that carries this DID's token (stamped since) fills an empty did too.
  const w3 = world();
  await call(handleNotification, notification(w3, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ ...untokened, signedDate: NOW - 2000 }), NOW, 'c3'), w3.deps);
  const r4 = await call(handleVerify, post({ signedTransaction: w3.sign('transaction', tx({ appAccountToken: TOKEN_B, signedDate: NOW - 1000 })) }, 'bob'), w3.deps);
  ok(r4.statusCode === 200 && w3.rows.get('apple:2000000123456789').did === BOB && r4.body.supporter.active && w3.stamped.length === 0, "a stale JWS carrying Bob's token claims it too, and stamps nothing");
  // The twin: only an empty did is filled.
  const base = { provider: 'apple', external_id: '1', did: null, state: 'expired', signed_at: '2026-10-01T00:00:00Z' };
  const c = S.claimEntitlement(base, BOB, NOW);
  ok(c.applied && c.row.did === BOB && c.row.state === 'expired' && c.row.signed_at === base.signed_at, 'claimEntitlement fills the did and nothing else');
  ok(!S.claimEntitlement({ ...base, did: ALICE }, BOB, NOW).applied && S.claimEntitlement({ ...base, did: ALICE }, BOB, NOW).row.did === ALICE, 'never moves a claimed row');
  ok(!S.claimEntitlement(null, BOB, NOW).applied && !S.claimEntitlement(base, null, NOW).applied, 'no row, or no DID: nothing');
});

await group('verify: a purchase left by a deleted account is only given to someone who asks (Restore)', async () => {
  // Its token names nobody any more, and its row has no account (sql/028).
  const LOST = '99999999-0000-4000-8000-000000000099';
  const ID = 'apple:2000000123456789';
  const send = (w, body, who = 'bob', t = {}) => call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: LOST, signedDate: NOW, ...t })), ...body }, who), w.deps);
  const w = world();
  await call(handleNotification, notification(w, 'DID_RENEW', null, 1, tx({ appAccountToken: LOST }), NOW - DAY, 'l1'), w.deps);
  ok(w.rows.get(ID).did === null, '(stored with nobody on it)');
  const before = JSON.stringify([...w.rows]);
  for (const claim of [undefined, false, 'true', 1]) {
    const r = await send(w, claim === undefined ? {} : { claim });
    ok(r.statusCode === 200 && r.body.success === true && r.body.unclaimed === true && r.body.supporter === null, `claim ${JSON.stringify(claim)}: 200, unclaimed, and their own supporter (${JSON.stringify(r.body)})`);
  }
  ok(JSON.stringify([...w.rows]) === before && w.stamped.length === 0, 'nothing written, nothing stamped');
  const r = await send(w, { claim: true });
  ok(r.statusCode === 200 && !('unclaimed' in r.body) && r.body.supporter.active === true && w.rows.get(ID).did === BOB, `claim: true: theirs (${JSON.stringify(r.body)})`);
  ok(w.stamped.length === 1 && w.stamped[0].token === TOKEN_B, "and it carries Bob's own ID from now on (Set App Account Token)");
  ok((await send(w, {})).body.unclaimed === undefined, 'then every renewal handed over is theirs, claim or not');
  ok((await send(w, { claim: true }, 'alice')).statusCode === 409 && w.rows.get(ID).did === BOB, 'and nobody else\'s, claim or not');
  // Someone else's purchase, with an ID we do know: claim changes nothing.
  const w2 = world();
  ok((await send(w2, { claim: true }, 'bob', { appAccountToken: TOKEN_A })).statusCode === 409 && w2.rows.size === 0, "Alice's own ID on it: Bob can't claim it");
  // The caller's own support is what an unclaimed answer says.
  const w3 = world();
  w3.rows.set('stripe:sub_b', { provider: 'stripe', external_id: 'sub_b', did: BOB, state: 'active', tier: 'yearly', counts: true, expires_at: null, updated_at: '2026-01-01T00:00:00Z' });
  const u = await send(w3, {});
  ok(u.body.unclaimed === true && u.body.supporter.active && u.body.supporter.tier === 'yearly' && !w3.rows.has(ID), "never seen before: not written, and the answer is the caller's own support");
  // No ID on it at all: as today.
  const w4 = world();
  const p = await send(w4, {}, 'bob', { appAccountToken: undefined });
  ok(p.statusCode === 200 && !('unclaimed' in p.body) && w4.rows.get(ID).did === BOB, 'no ID on it at all: claimed by the first account, as today');
});

await group('verify: a claim another account wins between the read and the write is a conflict, never a move', async () => {
  // byExternalId, apply and claim are separate calls: another verify can
  // claim an unclaimed purchase after this one read it and before it writes.
  const untokened = { appAccountToken: undefined };
  const racing = (w, winner) => {
    let raced = false;
    return { ...w.deps, entitlements: { ...w.deps.entitlements, async byExternalId(p, id) {
      const row = await w.deps.entitlements.byExternalId(p, id);
      if (!raced) { raced = true; await w.deps.entitlements.claim(p, id, winner); }
      return row && { ...row };
    } } };
  };
  const stored = async (w) => call(handleNotification, notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ ...untokened, signedDate: NOW - 2000 }), NOW, 'r1'), w.deps);
  for (const [what, signedDate] of [['a stale JWS', NOW - 1000], ['a fresh JWS', NOW + 1000]]) {
    const w = world();
    await stored(w);
    const r = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ ...untokened, signedDate })) }, 'bob'), racing(w, ALICE));
    ok(r.statusCode === 409 && r.body.code === 'other_account', `${what}: Alice claimed it after Bob's read → 409 (got ${r.statusCode})`);
    ok(w.rows.get('apple:2000000123456789').did === ALICE && w.stamped.length === 0, `${what}: the row stays Alice's and nothing is stamped for Bob`);
  }
  // Bob's other device won the claim in between: still his, and only the
  // verify whose claim landed stamps his token.
  const w = world();
  await stored(w);
  const r = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ ...untokened, signedDate: NOW - 1000 })) }, 'bob'), racing(w, BOB));
  ok(r.statusCode === 200 && r.body.supporter.active && w.rows.get('apple:2000000123456789').did === BOB && w.stamped.length === 0,
    "the same account's other verify won the claim: 200, and this one stamps nothing");
});

await group('verify: session-bound, never the body', async () => {
  const w = world();
  const r0 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx()) }), w.deps);
  ok(r0.statusCode === 401, 'no session → 401');
  const r1 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx()), did: BOB }, 'alice'), w.deps);
  ok(r1.statusCode === 200 && w.rows.get('apple:2000000123456789').did === ALICE, "a DID in the body is ignored: Alice's token, Alice's session");
  ok(r1.body.supporter && r1.body.supporter.sources.join() === 'apple' && r1.body.supporter.tier === 'monthly', 'the answer is the union, as the status endpoint gives it');
  ok(w.stamped.length === 0, 'a purchase that carries a token is never re-stamped');
  const r2 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx()) }, 'bob'), w.deps);
  ok(r2.statusCode === 409, "Bob can't verify Alice's purchase");
  const r3 = await call(handleVerify, post({ signedTransaction: 'nope' }, 'alice'), w.deps);
  ok(r3.statusCode === 400, 'not a JWS → 400');
  const r4 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ inAppOwnershipType: 'FAMILY_SHARED' })) }, 'alice'), w.deps);
  ok(r4.statusCode === 422 && r4.body.code === 'family_shared', 'family shared → 422');
  // A refund notification, then the device posts its older JWS: stays refunded.
  await call(handleNotification, notification(w, 'REFUND', null, 5, tx({ revocationDate: NOW }), NOW, 'v1'), w.deps);
  const r5 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ signedDate: NOW - 5 * DAY })) }, 'alice'), w.deps);
  ok(r5.statusCode === 200 && r5.body.supporter.active === false && w.rows.get('apple:2000000123456789').state === 'refunded', 'a stale JWS cannot undo a refund');
  const r6 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ environment: 'Sandbox' }), 'Sandbox') }, 'bob'), w.deps);
  ok(r6.statusCode === 409, 'Sandbox purchases bind by token too');
  const r7 = await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx()) }, 'down'), w.deps);
  ok(r7.statusCode === 503 && r7.body.authenticated === false, 'the session store failing → 503, not 401');
  const r8 = await call(handleVerify, post({ signedTransaction: 'a.b.c' }, 'alice'), { ...w.deps, configured: false });
  ok(r8.statusCode === 503 && r8.body.code === 'not_configured', 'not configured → 503 not_configured');
  const r9 = await call(handleVerify, { method: 'GET', headers: {} }, w.deps);
  ok(r9.statusCode === 405, 'GET → 405');
  const w2 = world();
  const renewal = w2.sign('renewal', { originalTransactionId: '2000000123456789', autoRenewStatus: 0 });
  const r10 = await call(handleVerify, post({ signedTransaction: w2.sign('transaction', tx({ signedDate: NOW })), signedRenewalInfo: renewal }, 'alice'), w2.deps);
  ok(r10.statusCode === 200 && w2.rows.get('apple:2000000123456789').will_renew === false, 'renewal info, when posted, sets will_renew');
  const ocsp = { ...w2.deps, verify: async () => { const e = new Error('ocsp'); e.retryable = true; throw e; } };
  const r11 = await call(handleVerify, post({ signedTransaction: 'a.b.c' }, 'alice'), ocsp);
  ok(r11.statusCode === 503 && r11.body.code === 'retry', 'OCSP unreachable → 503 retry');
  const broken = { ...w2.deps, entitlements: { ...w2.deps.entitlements, byExternalId: async () => { throw new Error('db'); } } };
  const r12 = await call(handleVerify, post({ signedTransaction: w2.sign('transaction', tx()) }, 'alice'), broken);
  ok(r12.statusCode === 500, 'a database error → 500');
});

await group('Stripe and Apple together', async () => {
  const w = world();
  await w.deps.entitlements.apply({ provider: 'stripe', externalId: 'sub_1', did: ALICE, state: 'active', tier: 'yearly', customerRef: 'cus_1', signedAt: NOW - 30 * DAY });
  await call(handleVerify, post({ signedTransaction: w.sign('transaction', tx({ signedDate: NOW })) }, 'alice'), w.deps);
  await w.deps.entitlements.apply({ provider: 'stripe', externalId: 'sub_1', did: ALICE, state: 'inactive', signedAt: NOW });
  const { supporter, rows } = await S.readSupport(ALICE, { store: w.deps.entitlements, nowMs: NOW });
  ok(supporter.active && supporter.sources.join() === 'apple' && supporter.source === 'apple', 'cancelling Stripe keeps the Apple badge');
  ok(w.rows.get('stripe:sub_1').customer_ref === 'cus_1' && S.stripeCustomerOf(rows) === 'cus_1', 'the Stripe customer id survives a deactivation (portal still opens)');
});

await group('account token', async () => {
  const w = world();
  const r = await call(handleAccountToken, post({}, 'alice'), w.deps);
  ok(r.statusCode === 200 && r.body.appAccountToken === TOKEN_A, "the DID's one token");
  const r2 = await call(handleAccountToken, post({}), w.deps);
  ok(r2.statusCode === 401, 'no session → 401');
  const r3 = await call(handleAccountToken, post({}, 'carol'), { ...w.deps, validateSession: async () => ({ userDid: 'did:plc:carol', error: null }) });
  ok(r3.statusCode === 200 && A.isAccountToken(r3.body.appAccountToken), 'a new DID gets a fresh UUID');
  const r4 = await call(handleAccountToken, post({ did: BOB }, 'alice'), w.deps);
  ok(r4.body.appAccountToken === TOKEN_A, 'a DID in the body is ignored');
  const r5 = await call(handleAccountToken, post({}, 'alice'), { ...w.deps, configured: false });
  ok(r5.statusCode === 503 && r5.body.code === 'not_configured', 'not configured → 503 not_configured');
  const r6 = await call(handleAccountToken, post({}, 'alice'), { ...w.deps, appleDb: { tokenFor: async () => { throw new Error('db'); } } });
  ok(r6.statusCode === 503 && r6.body.code === 'retry', 'the token table failing → 503 retry');
  const r7 = await call(handleAccountToken, { method: 'GET', headers: {} }, w.deps);
  ok(r7.statusCode === 405, 'GET → 405');
});

// A Supabase client that answers one DID's rows, and its Anisota membership
// (sql/037's view) where there is one; `fail` for a database that doesn't.
const supportClient = ({ rows = [], member = null, fail = false } = {}) => ({
  from: (table) => {
    const answer = fail ? { data: null, error: { message: 'down' } } : { data: table === 'trackerapp_anisota_members' ? (member ? [member] : []) : rows, error: null };
    const q = { select: () => q, eq: () => q, limit: () => q, then: (yes, no) => Promise.resolve(answer).then(yes, no) };
    return q;
  },
});

// ── Stripe's write path: the real lib/stripe.js and api/stripe/* ───────────
// Fresh copies with `stubs` standing in for the modules named exactly
// ('stripe', './supabase', '../../lib/oauth-storage', '../../lib/config').
function loadWith(rel, stubs) {
  for (const id of Object.keys(require.cache)) {
    if (id.startsWith(join(BACKEND, 'lib')) || id.startsWith(join(BACKEND, 'api'))) delete require.cache[id];
  }
  const original = Module._load;
  Module._load = function (request, ...rest) {
    if (Object.prototype.hasOwnProperty.call(stubs, request)) return stubs[request];
    return original.call(this, request, ...rest);
  };
  try {
    return require(join(BACKEND, rel));
  } finally {
    Module._load = original;
  }
}
async function withEnv(env, fn) {
  const saved = {};
  for (const k of Object.keys(env)) { saved[k] = process.env[k]; if (env[k] === undefined) delete process.env[k]; else process.env[k] = env[k]; }
  try { return await fn(); } finally {
    for (const [k, v] of Object.entries(saved)) { if (v === undefined) delete process.env[k]; else process.env[k] = v; }
  }
}
// A Supabase client whose rpc records each call and answers `answer()`. Its
// tables hold one thing: that this is an account we know (the webhook asks).
function rpcClient(calls, answer = () => ({ data: [{ ok: true }], error: null })) {
  const query = (table) => {
    const q = { then: (yes) => yes({ data: table === 'trackerapp_account_dids' ? [{ did: ALICE }] : null, error: null }) };
    for (const step of ['select', 'eq', 'limit', 'maybeSingle']) q[step] = () => q;
    return q;
  };
  return { from: query, rpc: async (name, args) => { calls.push({ name, args }); return answer(); } };
}
// A fake `stripe` package: Stripe(key) → the client the handlers use.
function fakeStripe(created = []) {
  return () => ({
    webhooks: {
      constructEvent(raw, signature, secret) {
        if (signature !== `t=1,v1=${secret}`) throw new Error('No signatures found matching the expected signature for payload');
        return JSON.parse(raw.toString());
      },
    },
    customers: { retrieve: async () => ({ deleted: false, metadata: {} }) },
    checkout: { sessions: { list: async () => ({ data: [] }), create: async (args) => { created.push(args); return { url: 'https://checkout.stripe.test/c/1' }; } } },
  });
}
function httpRes() {
  const r = { statusCode: 200, body: null, location: null };
  r.status = (c) => { r.statusCode = c; return r; };
  r.json = (b) => { r.body = b; return r; };
  r.end = () => r;
  r.redirect = (c, url) => { r.statusCode = c; r.location = url; return r; };
  r.setHeader = () => r;
  return r;
}
const STRIPE_ENV = { STRIPE_SECRET_KEY: 'sk_test_check', STRIPE_WEBHOOK_SECRET: 'whsec_check', STRIPE_PRICE_MONTHLY: 'price_monthly', STRIPE_PRICE_YEARLY: 'price_yearly', NODE_ENV: 'production' };
const CREATED = 1765000000; // 2025-12-06, in seconds as Stripe sends it

await group("Stripe's write path: syncStripeEntitlement's exact arguments (R1)", async () => {
  const calls = [];
  const L = loadWith('lib/stripe.js', { stripe: fakeStripe(), './supabase': { getSupabaseClient: () => rpcClient(calls) } });
  const sub = { id: 'sub_1', customer: 'cus_1' };
  const row = await L.syncStripeEntitlement({ did: ALICE, subscription: sub, active: true, tier: 'monthly', eventCreated: CREATED }, { nowMs: NOW });
  const a = calls[0] && calls[0].args;
  ok(calls.length === 1 && calls[0].name === 'trackerapp_apply_entitlement', 'one call to trackerapp_apply_entitlement');
  ok(row && row.ok === true, 'answers the stored row');
  ok(a && a.p_provider === 'stripe' && a.p_external_id === 'sub_1' && a.p_did === ALICE && a.p_tier === 'monthly' && a.p_customer_ref === 'cus_1', 'provider, subscription id, DID, tier, customer');
  ok(a && a.p_state === 'active' && a.p_counts === true && a.p_product_id === null && a.p_environment === null && a.p_expires_at === null, "state 'active', counts, no App Store fields");
  ok(a && a.p_signed_at === new Date(CREATED * 1000).toISOString(), `signed_at is the event's created in ms (${a && a.p_signed_at}), never read as ms`);
  ok(Object.keys(a || {}).length === 13, 'every one of the function\'s 13 parameters, named');
  await L.syncStripeEntitlement({ did: ALICE, subscription: sub, active: false, tier: null, eventCreated: CREATED }, { nowMs: NOW });
  ok(calls[1].args.p_state === 'inactive' && calls[1].args.p_tier === null, "inactive: state 'inactive', no tier");
  await L.syncStripeEntitlement({ did: ALICE, subscription: sub, active: true, tier: 'yearly', eventCreated: undefined }, { nowMs: NOW });
  ok(calls[2].args.p_signed_at === null, 'no created: signed_at null');
  await L.syncStripeEntitlement({ did: ALICE, subscription: sub, active: false, tier: null, eventCreated: 4102444800 }, { nowMs: NOW });
  ok(calls[3].args.p_signed_at === new Date(NOW).toISOString(), 'an event dated 2100 is ordered as now (SEC-4)');
  ok(L.stripeSignedAt(CREATED, NOW) === CREATED * 1000 && L.stripeSignedAt('x', NOW) === null && L.stripeSignedAt(null, NOW) === null, 'stripeSignedAt: seconds → ms, nothing for no number');
  let code = null;
  const failing = loadWith('lib/stripe.js', { stripe: fakeStripe(), './supabase': { getSupabaseClient: () => rpcClient([], () => ({ data: null, error: { message: 'relation does not exist' } })) } });
  try { await failing.syncStripeEntitlement({ did: ALICE, subscription: sub, active: true, tier: 'monthly', eventCreated: CREATED }); } catch (e) { code = e.code; }
  ok(code === S.SUPPORTER_WRITE_FAILED, 'a failed write throws SUPPORTER_WRITE_FAILED');
});

await group('Stripe webhook: only signed events, and only the supporter prices count (SEC-3, SEC-4)', async () => {
  const subscription = (over = {}) => ({
    id: 'sub_1', customer: 'cus_1', status: 'active', metadata: { ethogram_did: ALICE },
    items: { data: [{ price: { id: 'price_monthly' } }] }, ...over,
  });
  const event = (type, sub, created = CREATED) => ({ id: 'evt_1', type, created, data: { object: sub } });
  const request = (ev, signature = 't=1,v1=whsec_check') => ({
    method: 'POST',
    headers: { 'stripe-signature': signature },
    async *[Symbol.asyncIterator]() { yield Buffer.from(JSON.stringify(ev)); },
  });
  const run = async (env, req, answer) => withEnv({ ...STRIPE_ENV, ...env }, async () => {
    const calls = [];
    const handler = loadWith('api/stripe/webhooks.js', { stripe: fakeStripe(), './supabase': { getSupabaseClient: () => rpcClient(calls, answer) } });
    const r = httpRes();
    await quiet(async () => { const { log } = console; console.log = () => {}; try { await handler(req, r); } finally { console.log = log; } });
    return { r, calls, handler };
  });

  let { r, calls, handler } = await run({}, request(event('customer.subscription.updated', subscription())));
  ok(r.statusCode === 200 && calls.length === 1, 'a signed update → 200, one write');
  ok(calls[0].args.p_state === 'active' && calls[0].args.p_tier === 'monthly' && calls[0].args.p_signed_at === new Date(CREATED * 1000).toISOString() && calls[0].args.p_did === ALICE, "the write: 'active', 'monthly', the event's created in ms, the metadata's DID");
  ok(handler.config && handler.config.api && handler.config.api.bodyParser === false, 'the handler still asks Vercel for the raw body (CommonJS, loads in node)');

  ({ r, calls } = await run({}, request(event('customer.subscription.created', subscription({ items: { data: [{ price: { id: 'price_yearly' } }] } })))));
  ok(calls[0] && calls[0].args.p_state === 'active' && calls[0].args.p_tier === 'yearly', 'a created yearly one: active, yearly');

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription({ items: { data: [{ price: { id: 'price_other_product' } }] } })))));
  ok(r.statusCode === 200 && calls[0] && calls[0].args.p_state === 'inactive' && calls[0].args.p_tier === null, 'an active subscription on another price: written, never counting');

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription({ status: 'canceled' })))));
  ok(calls[0] && calls[0].args.p_state === 'inactive' && calls[0].args.p_tier === 'monthly', 'a cancelled one: inactive, its tier kept');

  ({ r, calls } = await run({}, request(event('customer.subscription.deleted', subscription()))));
  ok(calls[0] && calls[0].args.p_state === 'inactive', 'a deleted one: inactive');

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription({ metadata: {} })))));
  ok(r.statusCode === 200 && calls.length === 0, 'no DID anywhere: skipped, nothing written');

  // Another app's membership, sold on the same Stripe account to someone who is here too.
  for (const type of ['created', 'updated', 'deleted']) {
    ({ r, calls } = await run({}, request(event(`customer.subscription.${type}`, subscription({ metadata: { user_did: ALICE }, items: { data: [{ price: { id: 'price_other_app' } }] } })))));
    ok(r.statusCode === 200 && calls.length === 0, `another app's subscription, ${type}: skipped, nothing written of an account here`);
  }
  for (const status of ['incomplete', 'incomplete_expired']) {
    ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription({ status })))));
    ok(r.statusCode === 200 && calls.length === 0, `a first payment that never went through (${status}): no row, so no support that ended`);
  }

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription()), 't=1,v1=forged')));
  ok(r.statusCode === 400 && calls.length === 0, 'a bad signature → 400, nothing written');

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription(), 4102444800))));
  ok(calls[0] && Date.parse(calls[0].args.p_signed_at) <= Date.now(), 'an event dated 2100 is ordered as now at the latest');

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription())), () => ({ data: null, error: { message: 'boom' } })));
  ok(r.statusCode === 500 && calls.length === 1, 'a failed write → 500, so Stripe retries');

  ({ r, calls } = await run({}, request(event('customer.subscription.updated', subscription())), () => ({ data: [], error: null })));
  ok(r.statusCode === 200, 'an event older than the stored one → 200 (applied nothing, nothing to retry)');

  for (const nodeEnv of ['production', 'test', undefined]) {
    ({ r, calls } = await run({ STRIPE_WEBHOOK_SECRET: undefined, NODE_ENV: nodeEnv }, request(event('customer.subscription.updated', subscription()), 'none')));
    ok(r.statusCode === 503 && calls.length === 0, `no STRIPE_WEBHOOK_SECRET, NODE_ENV=${nodeEnv}: 503, nothing written (fails closed)`);
  }
  ({ r, calls } = await run({ STRIPE_WEBHOOK_SECRET: undefined, NODE_ENV: 'development' }, request(event('customer.subscription.updated', subscription()), 'none')));
  ok(r.statusCode === 200 && calls.length === 1, 'NODE_ENV=development alone takes an unsigned event (vercel dev, the Stripe CLI)');

  ({ r } = await run({ STRIPE_SECRET_KEY: undefined }, request(event('customer.subscription.updated', subscription()))));
  ok(r.statusCode === 503, 'Stripe not configured → 503');
});

await group("Stripe checkout: the session's DID and a plan name, never the body's (SEC-3)", async () => {
  const sessions = { good: { userDid: ALICE, error: null }, down: { userDid: null, error: 'SUPABASE_UNAVAILABLE' } };
  const run = async (req, env = {}) => withEnv({ ...STRIPE_ENV, ...env }, async () => {
    const created = [];
    const handler = loadWith('api/stripe/create-checkout-session.js', {
      stripe: fakeStripe(created),
      './supabase': { getSupabaseClient: () => null },
      '../../lib/config': { frontendUrl: 'https://app.example' },
      '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async (t) => sessions[t] || { userDid: null, error: null } } },
    });
    const r = httpRes();
    await quiet(() => handler(req, r));
    return { r, created };
  });
  const form = (body, headers = {}) => ({ method: 'POST', headers, body });

  let { r, created } = await run(form({ plan: 'monthly', session_token: 'good', user_did: BOB, user_handle: 'bob.test', price_id: 'price_attacker' }));
  const c = created[0];
  ok(r.statusCode === 303 && r.location === 'https://checkout.stripe.test/c/1', 'a live session → 303 to Checkout');
  ok(c && c.line_items[0].price === 'price_monthly', "the plan's price, never the body's price_id");
  ok(c && c.metadata.ethogram_did === ALICE && c.subscription_data.metadata.ethogram_did === ALICE, "the session's DID on the session and the subscription, never the body's");
  ok(c && !('user_did' in c.metadata) && !('user_did' in c.subscription_data.metadata), "never as `user_did`: another app on the same Stripe account would take the subscription for its own member's");
  ok(c && c.automatic_tax && c.automatic_tax.enabled === true, 'tax as the account is registered for it');
  ok(c && !('user_handle' in c.metadata) && !JSON.stringify(c).includes(BOB) && !JSON.stringify(c).includes('bob.test'), 'nothing of the body\'s account reaches Stripe');
  ok(c && c.metadata.plan === 'monthly' && c.success_url.startsWith('https://app.example/settings?support=success'), 'the plan and the return addresses');

  ({ r, created } = await run(form({ plan: 'yearly' }, { authorization: 'Bearer good' })));
  ok(r.statusCode === 303 && created[0].line_items[0].price === 'price_yearly', 'a Bearer header works too');

  for (const [body, headers, code, what] of [
    [{ plan: 'monthly', user_did: ALICE }, {}, 401, 'no token (a DID in the body is not a session)'],
    [{ plan: 'monthly', session_token: 'nope' }, {}, 401, 'a token that is no session'],
    [{ plan: 'monthly', session_token: ['good'] }, {}, 401, 'a token that is not a string'],
    [{ plan: 'monthly', session_token: 'down' }, {}, 503, "the session couldn't be checked"],
    [{ plan: 'lifetime', session_token: 'good' }, {}, 400, 'an unknown plan'],
    [{ price_id: 'price_monthly', session_token: 'good' }, {}, 400, 'a price id with no plan'],
  ]) {
    ({ r, created } = await run(form(body, headers)));
    ok(r.statusCode === code && created.length === 0, `${what} → ${code}, no checkout (got ${r.statusCode})`);
  }
  ({ r, created } = await run(form({ plan: 'monthly', session_token: 'good' }), { STRIPE_SECRET_KEY: undefined }));
  ok(r.statusCode === 503 && created.length === 0, 'Stripe not configured → 503');
});

await group('when support ended, the free limits and the status that says both (D-43)', async () => {
  const day = 86400000;
  const at = (n) => new Date(NOW + n * day).toISOString();
  const row = (over) => ({ did: ALICE, provider: 'stripe', state: 'inactive', tier: 'monthly', counts: true, signed_at: at(-10), updated_at: at(-1), ...over });
  const ended = (...rows) => S.supportEndedAt(rows, NOW);
  ok(ended() === null && ended(row({ did: null })) === null, 'nobody, or a row with nobody on it: null');
  ok(ended(row({})) === at(-10), "a Stripe plan: when Stripe said so, not when the row was last written");
  ok(ended(row({ tier: null })) === null, 'one that was never on our prices: no support that ended');
  ok(ended(row({ state: 'active' })) === null, 'active: null');
  ok(ended(row({}), row({ provider: 'apple', state: 'active', expires_at: at(3) })) === null, 'any that counts now: null');
  ok(ended(row({}), row({ signed_at: at(-40) })) === at(-10), 'the latest of several');
  ok(ended(row({ signed_at: at(5) })) === new Date(NOW).toISOString(), 'never later than now');
  const apple = (over) => row({ provider: 'apple', state: 'expired', expires_at: at(-20), ...over });
  ok(ended(apple({})) === at(-20), "the App Store: the end of what was paid for");
  ok(ended(apple({ state: 'billing_retry', grace_expires_at: at(-4) })) === at(-4), 'or the end of its grace');
  ok(ended(apple({ state: 'refunded', expires_at: at(20) })) === at(-10), 'a refund: when it was taken back');
  ok(ended(apple({ counts: false })) === null, 'a Sandbox purchase: none');
  ok(S.supporterUnion([row({})], NOW).endedAt === at(-10) && S.supporterUnion([row({ state: 'active' })], NOW).endedAt === null, 'and the union says it');

  const { freeLimits } = loadWith('lib/limits.js', { stripe: fakeStripe(), './supabase': { getSupabaseClient: () => null } });
  const free = (env, payable = true) => JSON.stringify(freeLimits(env, { payable }));
  ok(free({}) === 'null', 'nothing set: no limits');
  ok(free({ FREE_TRACKERS: '10', FREE_BOARDS: '1' }) === '{"trackers":10,"boards":1}', '10 and 1');
  ok(free({ FREE_TRACKERS: '10', FREE_BOARDS: '1' }, false) === 'null', 'none while nobody could pay to lift them');
  ok(free({ FREE_TRACKERS: ' 12 ' }) === '{"trackers":12,"boards":null}' && free({ FREE_BOARDS: '0' }) === '{"trackers":null,"boards":0}', 'either alone; no custom boards at all is a limit');
  for (const bad of ['0', '-1', '1.5', 'ten', '', '1e3']) ok(free({ FREE_TRACKERS: bad }) === 'null', `FREE_TRACKERS=${JSON.stringify(bad)} is no limit, never none allowed`);

  const status = (env, rows, fail, member = null, groupHostUrl = null) => withEnv({ ...STRIPE_ENV, FREE_TRACKERS: '10', FREE_BOARDS: '1', ...env }, async () => {
    const handler = loadWith('api/stripe/status.js', {
      '../../lib/config': { groupHostUrl },
      stripe: fakeStripe(),
      './supabase': { getSupabaseClient: () => supportClient({ rows, member, fail }) },
      '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ALICE, error: null }) } },
    });
    const r = httpRes();
    await quiet(() => handler({ method: 'GET', headers: { authorization: 'Bearer good' } }, r));
    return r;
  });
  let r = await status({}, []);
  ok(r.statusCode === 200 && r.body.supporter === null && r.body.stripeConfigured === true && JSON.stringify(r.body.limits) === '{"trackers":10,"boards":1}', 'the status: not a supporter, and the limits');
  // How many groups support gives on the app's own host (D-73).
  const none = { GROUP_DAYS: undefined, FREE_GROUPS: undefined, SUPPORTER_GROUPS: undefined };
  ok(r.body.groups === null, 'no group host: nothing said of groups');
  r = await status(none, [], false, null, 'https://groups.example');
  ok(JSON.stringify(r.body.groups) === '{"free":1,"supporters":5}', 'with one: 1 group, and 5 for a supporter');
  r = await status({ ...none, FREE_GROUPS: '2', SUPPORTER_GROUPS: '8' }, [], false, null, 'https://groups.example');
  ok(JSON.stringify(r.body.groups) === '{"free":2,"supporters":8}', 'or as the backend is set');
  r = await status({}, [row({ state: 'active' })]);
  ok(r.body.supporter.active === true && r.body.supporter.endedAt === null && r.body.limits.trackers === 10, 'a supporter: the same limits, which the app lifts');
  r = await status({}, [row({ signed_at: new Date(Date.now() - 5 * day).toISOString() })]);
  ok(r.body.supporter.active === false && Math.abs(Date.parse(r.body.supporter.endedAt) - (Date.now() - 5 * day)) < 1000, 'support that ended, and when');
  // Full access without paying (sql/037): a supporter as any other, with nothing that bills.
  r = await status({}, [], false, { did: ALICE, tier: 'cocoon', active: true, changed_at: at(-90) });
  ok(r.body.supporter.active === true && r.body.supporter.source === 'anisota' && r.body.supporter.sources.join() === 'anisota' && r.body.billing.length === 0 && r.body.admin === false, 'an Anisota member');
  for (const [tier, admin] of [['admin', true], ['member', false]]) {
    r = await status({}, [row({ provider: 'grant', external_id: ALICE, state: 'active', tier })]);
    ok(r.body.supporter.active === true && r.body.supporter.source === 'grant' && r.body.billing.length === 0 && r.body.admin === admin, `given by hand, as ${tier}: admin ${admin}`);
  }
  r = await status({}, [row({ provider: 'grant', external_id: ALICE, state: 'revoked', tier: 'admin' })]);
  ok(r.body.supporter.active === false && r.body.supporter.endedAt === at(-10) && r.body.admin === false, 'taken away: support that ended, and no admin');
  r = await status({}, []);
  ok(r.body.admin === false, 'nobody: no admin');
  for (const gone of ['STRIPE_SECRET_KEY', 'STRIPE_WEBHOOK_SECRET']) {
    r = await status({ [gone]: undefined }, []);
    ok(r.body.stripeConfigured === false && r.body.limits === null, `no ${gone}: not offered, and no limits`);
  }
  r = await status({ STRIPE_PRICE_MONTHLY: undefined, STRIPE_PRICE_YEARLY: undefined }, []);
  ok(r.body.stripeConfigured === false && r.body.limits === null, 'no price: not offered, and no limits');
  r = await status({}, [], true);
  ok(r.statusCode === 503 && !('limits' in r.body), "couldn't ask: 503, so the app keeps what it knew");
});

await group("what the plans cost: Stripe's prices, read once and sent with the status (D-47)", async () => {
  const stripePrice = (over = {}) => ({
    id: 'price_x', object: 'price', active: true, type: 'recurring', billing_scheme: 'per_unit', currency: 'usd', unit_amount: 500,
    tax_behavior: 'unspecified', transform_quantity: null, recurring: { interval: 'month', interval_count: 1, usage_type: 'licensed' }, ...over,
  });
  const MONTH = { amount: 500, currency: 'usd', interval: 'month', count: 1, taxIncluded: false };
  const YEAR = { amount: 5000, currency: 'usd', interval: 'year', count: 1, taxIncluded: false };
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  // A fake Stripe that answers prices.retrieve from `book` (an Error there is thrown) and records each ask.
  const priced = (book, asked = []) => () => ({
    prices: { retrieve: async (id, params, options) => { asked.push({ id, params, options }); const a = book[id]; if (a instanceof Error || a === undefined) throw a || new Error(`No such price: '${id}'`); return a; } },
  });
  const BOOK = { price_monthly: stripePrice(), price_yearly: stripePrice({ unit_amount: 5000, recurring: { interval: 'year', interval_count: 1, usage_type: 'licensed' } }) };
  const lib = (stripe) => loadWith('lib/stripe.js', { stripe, './supabase': { getSupabaseClient: () => null } });

  const { priceOf } = lib(fakeStripe());
  ok(same(priceOf(stripePrice()), MONTH), 'a monthly price: its amount, currency and period');
  ok(same(priceOf(stripePrice({ currency: 'JPY', unit_amount: 600, tax_behavior: 'inclusive' })), { amount: 600, currency: 'jpy', interval: 'month', count: 1, taxIncluded: true }), 'lower case, and tax only where the price says it holds it');
  ok(priceOf(stripePrice({ tax_behavior: 'exclusive' })).taxIncluded === false, 'tax on top: not included');
  ok(priceOf(stripePrice({ recurring: { interval: 'month', interval_count: 3, usage_type: 'licensed' } })).count === 3, 'every three months');
  for (const [over, why] of [
    [{ active: false }, 'archived'], [{ type: 'one_time', recurring: null }, 'paid once'], [{ billing_scheme: 'tiered', unit_amount: null }, 'tiered'],
    [{ unit_amount: 0 }, 'free'], [{ unit_amount: 4.5 }, 'not a whole amount'], [{ currency: 'dollars' }, 'no currency code'],
    [{ transform_quantity: { divide_by: 10, round: 'up' } }, 'by the pack'], [{ recurring: { interval: 'month', interval_count: 1, usage_type: 'metered' } }, 'metered'],
    [{ recurring: { interval: 'fortnight', interval_count: 1 } }, 'an interval with no words'], [{ recurring: { interval: 'month', interval_count: 0 } }, 'no period'],
  ]) ok(priceOf(stripePrice(over)) === null, `a price ${why} is not said`);
  ok(priceOf(null) === null && priceOf({ id: 'price_x', deleted: true }) === null, 'nothing, or a deleted one: null');

  await withEnv(STRIPE_ENV, async () => {
    const asked = [];
    const { planPrices } = lib(priced(BOOK, asked));
    const T = 1_800_000_000_000;
    const first = await planPrices({ nowMs: T });
    ok(same(first, { monthly: MONTH, yearly: YEAR }), 'both plans, by their price ids');
    ok(same(asked.map((a) => a.id).sort(), ['price_monthly', 'price_yearly']) && asked.every((a) => a.options.timeout === 2500 && a.options.maxNetworkRetries === 0), 'each asked once, with a short timeout and no retries: the status never waits on Stripe for long');
    await planPrices({ nowMs: T + 9 * 60 * 1000 });
    ok(asked.length === 2, 'kept for ten minutes');
    await planPrices({ nowMs: T + 10 * 60 * 1000 });
    ok(asked.length === 4, 'then read again, so a changed price shows');
    const [a, b] = await Promise.all([planPrices({ nowMs: T + 30 * 60 * 1000 }), planPrices({ nowMs: T + 30 * 60 * 1000 })]);
    ok(asked.length === 6 && a === b, 'two statuses at once share one read');
  });

  await withEnv(STRIPE_ENV, async () => {
    const asked = [];
    const book = { ...BOOK, price_monthly: new Error('timeout') };
    const { planPrices } = lib(priced(book, asked));
    const T = 1_800_000_000_000;
    const got = await quiet(() => planPrices({ nowMs: T }));
    ok(same(got, { monthly: null, yearly: YEAR }), "a price that couldn't be read is null, and the other still said");
    await quiet(() => planPrices({ nowMs: T + 29 * 1000 }));
    ok(asked.length === 2, 'a failed read is not asked again at once');
    book.price_monthly = BOOK.price_monthly;
    ok(same(await planPrices({ nowMs: T + 30 * 1000 }), { monthly: MONTH, yearly: YEAR }) && asked.length === 4, 'but again after half a minute');
  });

  await withEnv({ ...STRIPE_ENV, STRIPE_PRICE_YEARLY: undefined }, async () => {
    const asked = [];
    const { planPrices } = lib(priced(BOOK, asked));
    ok(same(await planPrices({ nowMs: 1 }), { monthly: MONTH }) && asked.length === 1, 'one plan set up: only it is named, so the app offers only it');
  });
  await withEnv({ ...STRIPE_ENV, STRIPE_PRICE_MONTHLY: 'price_other' }, async () => {
    const { planPrices } = lib(priced({ ...BOOK, price_other: stripePrice({ unit_amount: 700 }) }));
    ok((await planPrices({ nowMs: 1 })).monthly.amount === 700, "the price id set here is the one read");
  });
  for (const gone of ['STRIPE_SECRET_KEY', 'STRIPE_WEBHOOK_SECRET']) {
    await withEnv({ ...STRIPE_ENV, [gone]: undefined }, async () => {
      const asked = [];
      const { planPrices } = lib(priced(BOOK, asked));
      ok((await quiet(() => planPrices({ nowMs: 1 }))) === null && asked.length === 0, `no ${gone}: no prices, and Stripe isn't asked`);
    });
  }
  await withEnv(STRIPE_ENV, async () => {
    const { planPrices } = lib(fakeStripe());
    ok(same(await quiet(() => planPrices({ nowMs: 1 })), { monthly: null, yearly: null }), 'a Stripe that answers nothing: both null, never thrown');
  });

  const status = (stripe, env = {}, fail = false) => withEnv({ ...STRIPE_ENV, FREE_TRACKERS: '10', FREE_BOARDS: '2', ...env }, async () => {
    const handler = loadWith('api/stripe/status.js', {
      '../../lib/config': { groupHostUrl: null },
      stripe,
      './supabase': { getSupabaseClient: () => supportClient({ fail }) },
      '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ALICE, error: null }) } },
    });
    const r = httpRes();
    await quiet(() => handler({ method: 'GET', headers: { authorization: 'Bearer good' } }, r));
    return r;
  });
  let r = await status(priced(BOOK));
  ok(r.statusCode === 200 && same(r.body.prices, { monthly: MONTH, yearly: YEAR }) && r.body.limits.trackers === 10, 'the status carries them beside the limits');
  ok(!JSON.stringify(r.body).includes('price_monthly') && !JSON.stringify(r.body).includes('price_yearly'), 'and never a price id');
  r = await status(priced({ price_monthly: new Error('down'), price_yearly: new Error('down') }));
  ok(r.statusCode === 200 && same(r.body.prices, { monthly: null, yearly: null }) && r.body.stripeConfigured === true, "Stripe not answering never fails the status: the plans are still offered, unpriced");
  r = await status(priced(BOOK), { STRIPE_WEBHOOK_SECRET: undefined });
  ok(r.statusCode === 200 && r.body.prices === null && r.body.stripeConfigured === false, 'nobody can pay here: no prices');
  r = await status(priced(BOOK), {}, true);
  ok(r.statusCode === 503 && !('prices' in r.body), "the supporter row couldn't be read: still a 503");
  const asked = [];
  const unsigned = await withEnv(STRIPE_ENV, async () => {
    const handler = loadWith('api/stripe/status.js', {
      '../../lib/config': { groupHostUrl: null },
      stripe: priced(BOOK, asked),
      './supabase': { getSupabaseClient: () => null },
      '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: null, error: 'expired' }) } },
    });
    const res = httpRes();
    await quiet(() => handler({ method: 'GET', headers: { authorization: 'Bearer stale' } }, res));
    return res;
  });
  ok(unsigned.statusCode !== 200 && asked.length === 0, 'no session: Stripe is never asked');
});

await group("the billing portal opens on this app's own settings", async () => {
  const open = (env) => withEnv({ ...STRIPE_ENV, ...env }, async () => {
    const asked = [];
    const stripe = () => ({ billingPortal: { sessions: { create: async (a) => { asked.push(a); return { url: 'https://billing.stripe.test/p/1' }; } } } });
    const rows = [{ did: ALICE, provider: 'stripe', state: 'active', tier: 'monthly', customer_ref: 'cus_1', updated_at: new Date().toISOString() }];
    const handler = loadWith('api/stripe/create-portal-session.js', {
      stripe,
      './supabase': { getSupabaseClient: () => supportClient({ rows }) },
      '../../lib/config': { frontendUrl: 'https://app.example' },
      '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ALICE, error: null }) } },
    });
    const r = httpRes();
    await quiet(() => handler({ method: 'POST', headers: {}, body: { session_token: 'good' } }, r));
    return { r, asked };
  });
  let { r, asked } = await open({ STRIPE_PORTAL_CONFIGURATION: 'bpc_ours' });
  ok(r.statusCode === 303 && asked[0].configuration === 'bpc_ours' && asked[0].customer === 'cus_1' && asked[0].return_url === 'https://app.example/settings', 'STRIPE_PORTAL_CONFIGURATION, their customer, back to Settings');
  ({ r, asked } = await open({ STRIPE_PORTAL_CONFIGURATION: undefined }));
  ok(r.statusCode === 303 && !('configuration' in asked[0]), "unset: the account's default");
});

// ── The real library, when installed ───────────────────────────────────────
let lib = null;
try {
  lib = require('@apple/app-store-server-library');
} catch {
  lib = null;
}
if (!lib) {
  console.log('the real verifiers: skipped (@apple/app-store-server-library is not installed; run npm install)');
} else {
  await group('the real verifiers refuse what Apple did not sign', async () => {
    const cfg = A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'app.ethogram', APPSTORE_APP_APPLE_ID: '6700000000', APPSTORE_ONLINE_CHECKS: 'false' });
    const verifiers = A.liveVerifiers(cfg);
    ok(verifiers.Production instanceof lib.SignedDataVerifier && verifiers.Sandbox instanceof lib.SignedDataVerifier, 'liveVerifiers builds a Production and a Sandbox SignedDataVerifier');
    let threw = null;
    try { A.liveVerifiers({ ...cfg, appAppleId: undefined }); } catch (e) { threw = e; }
    ok(threw && /appAppleId/.test(threw.message), 'the library refuses a Production verifier without the Apple ID (why isAppStoreConfigured needs it)');
    ok(A.V.INVALID_APP_IDENTIFIER === lib.VerificationStatus.INVALID_APP_IDENTIFIER && A.V.INVALID_ENVIRONMENT === lib.VerificationStatus.INVALID_ENVIRONMENT
      && A.V.RETRYABLE_VERIFICATION_FAILURE === lib.VerificationStatus.RETRYABLE_VERIFICATION_FAILURE, 'V matches the library\'s VerificationStatus');
    // A JWS signed by a key of our own, its header claiming a chain: refused, not retryable.
    const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
    const b64u = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
    const forge = (payload, x5c) => {
      const head = `${b64u({ alg: 'ES256', x5c })}.${b64u(payload)}`;
      const sig = createSign('SHA256').update(head).sign({ key: privateKey, dsaEncoding: 'ieee-p1363' }).toString('base64url');
      return `${head}.${sig}`;
    };
    const verify = A.makeVerify(verifiers);
    const payload = { ...tx(), environment: 'Production' };
    let e1; try { await verify('transaction', forge(payload, [])); } catch (e) { e1 = e; }
    // 3.1.0 wraps its own INVALID_CHAIN_LENGTH in INVALID_CERTIFICATE (one try block).
    ok(e1 && !e1.retryable && e1.status === lib.VerificationStatus.INVALID_CERTIFICATE, 'no certificate chain → refused (INVALID_CERTIFICATE), not retryable');
    const root = require('../lib/apple-roots.js').APPLE_ROOT_CA_G3_BASE64;
    let e2; try { await verify('transaction', forge(payload, [root, root, root])); } catch (e) { e2 = e; }
    ok(e2 && !e2.retryable && e2.status === lib.VerificationStatus.VERIFICATION_FAILURE, "Apple's own root as the chain, signed by someone else → refused (VERIFICATION_FAILURE)");
    const r = res();
    const w = world();
    await quiet(() => handleNotification(post({ signedPayload: forge({ notificationType: 'SUBSCRIBED', notificationUUID: 'f1', data: { bundleId: 'app.ethogram', environment: 'Production', appAppleId: 6700000000 } }, [root, root, root]) }), r, { ...w.deps, verify }));
    ok(r.statusCode === 400 && w.rows.size === 0 && w.notes.size === 0, 'a forged notification through the handler → 400, nothing written or logged');
  });
}

console.log(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
