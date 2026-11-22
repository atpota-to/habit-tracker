/**
 * Stripe helpers for the tracker BFF backend.
 *
 * The web app is supported financially through recurring Stripe subscriptions
 * (plus a Patreon link handled entirely on the frontend); the iOS app sells
 * the same support through the App Store (lib/appstore.js). This module
 * centralizes:
 *   - the Stripe client singleton,
 *   - the plan ⇄ Stripe price-id mapping (kept server-side so price ids never
 *     ship to the browser — the frontend posts a plan name like "monthly"),
 *   - writing a Stripe subscription as a supporter entitlement and reading a
 *     DID's supporter status, the union of its entitlements (lib/supporters.js,
 *     sql/025_supporters_apple.sql): one Stripe subscription is one private
 *     row, beside any App Store or Patreon row the same DID has, so cancelling
 *     one never clears the other.
 *
 * Config (env):
 *   STRIPE_SECRET_KEY               sk_… secret key
 *   STRIPE_WEBHOOK_SECRET           whsec_… (webhook signature verification)
 *   STRIPE_PRICE_MONTHLY            price_… for the monthly supporter plan
 *   STRIPE_PRICE_YEARLY            price_… for the yearly supporter plan
 * (Any additional plans can be added to PLAN_ENV below.)
 */

const Stripe = require('stripe');
const { liveStore, readSupport, isActiveNow, SUPPORTER_READ_FAILED } = require('./supporters');

let stripeClient = null;

/** Lazily construct the Stripe client. Returns null if unconfigured. */
function getStripe() {
  if (stripeClient) return stripeClient;
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) {
    console.warn('⚠️ STRIPE_SECRET_KEY not set — Stripe support endpoints disabled.');
    return null;
  }
  stripeClient = Stripe(key);
  return stripeClient;
}

function isStripeConfigured() {
  return !!process.env.STRIPE_SECRET_KEY;
}

// Plan name → env var holding its Stripe price id. Add plans here as needed.
const PLAN_ENV = {
  monthly: 'STRIPE_PRICE_MONTHLY',
  yearly: 'STRIPE_PRICE_YEARLY',
};

/** Resolve a plan name (e.g. "monthly") to its configured Stripe price id. */
function priceIdForPlan(plan) {
  const envVar = PLAN_ENV[plan];
  if (!envVar) return null;
  return process.env[envVar] || null;
}

/** Reverse map a Stripe price id back to the plan name (for webhook → tier). */
function planForPriceId(priceId) {
  if (!priceId) return null;
  for (const [plan, envVar] of Object.entries(PLAN_ENV)) {
    if (process.env[envVar] && process.env[envVar] === priceId) return plan;
  }
  return null;
}

/** A Stripe id from a field that holds the id or the expanded object. */
const stripeId = (v) => (typeof v === 'string' && v ? v : v && typeof v.id === 'string' && v.id ? v.id : null);

/**
 * Write one Stripe subscription as an entitlement row (provider 'stripe', its
 * external id the subscription's sub_…). Only what the event says changes:
 * the DID, the tier and the customer id fill in or change, never clear (the
 * SQL function's rule), so a deletion keeps the tier and the customer the
 * billing portal opens with.
 *
 * `eventCreated` is the Stripe event's `created` (seconds): Stripe retries
 * events and doesn't deliver them in order, and an event older than the one
 * stored is not applied.
 *
 * Returns the stored row; null when the event was older than the stored one,
 * or when there is nothing to write (no DID, or no subscription id). Throws
 * (err.code === SUPPORTER_WRITE_FAILED, lib/supporters.js) when the row
 * couldn't be written: a caller must not swallow it, because the webhook
 * answers 500 on a throw and that is what makes Stripe send the event again.
 */
async function syncStripeEntitlement({ did, subscription, active, tier, eventCreated }, store = liveStore()) {
  const externalId = stripeId(subscription);
  if (!did || !externalId) return null;
  return store.apply({
    provider: 'stripe',
    externalId,
    did,
    state: active ? 'active' : 'inactive',
    tier: tier || null,
    customerRef: stripeId(subscription.customer),
    signedAt: Number.isFinite(eventCreated) && eventCreated > 0 ? eventCreated * 1000 : null,
  });
}

/**
 * The Stripe customer the billing portal opens for these rows: the customer
 * of a Stripe subscription that is active now, else of the one changed last
 * (a lapsed supporter can still reach the portal). null with no Stripe row
 * that names a customer: an App Store or Patreon supporter has none.
 */
function stripeCustomerOf(rows, nowMs = Date.now()) {
  const changed = (r) => Date.parse(r.updated_at) || 0;
  const stripe = (rows || [])
    .filter((r) => r && r.provider === 'stripe' && r.customer_ref)
    .sort((a, b) => Number(isActiveNow(b, nowMs)) - Number(isActiveNow(a, nowMs)) || changed(b) - changed(a));
  return stripe.length ? stripe[0].customer_ref : null;
}

/**
 * A DID's supporter status: null when it has no entitlement row at all, else
 *   { active, tier, source, sources, status, stripe_customer }
 * `active`, `tier`, `source` and `sources` are the union of its rows through
 * any provider (lib/supporters.js#supporterUnion: the tier and provider of the
 * active row changed last, every active provider in `sources`); `status`
 * ('active' | 'inactive') and `stripe_customer` keep the names the endpoints
 * read before entitlements.
 *
 * Throws (err.code === SUPPORTER_READ_FAILED) when the rows couldn't be read,
 * because Supabase is unavailable, the query errored or the request threw:
 * "couldn't ask" is not "not a supporter", and a caller must never answer as
 * if it were (status.js answers 503 so the client keeps what it knew instead
 * of offering checkout again).
 */
async function getSupporter(did, { nowMs = Date.now() } = {}) {
  if (!did) return null;
  let read;
  try {
    read = await readSupport(did, { nowMs });
  } catch (error) {
    console.error('❌ Failed to read supporter status:', error && error.message);
    throw error;
  }
  const { rows, supporter } = read;
  if (!supporter) return null;
  return {
    ...supporter,
    status: supporter.active ? 'active' : 'inactive',
    stripe_customer: stripeCustomerOf(rows, nowMs),
  };
}

/**
 * Resolve the user DID for a Stripe subscription/customer. Prefers subscription
 * metadata (set at checkout), then customer metadata, then recent checkout
 * sessions — mirroring the fallbacks in Stripe's own samples.
 */
async function resolveUserDid(stripe, subscription) {
  let did = subscription.metadata?.user_did;
  if (did) return { did, handle: subscription.metadata?.user_handle };

  if (subscription.customer) {
    try {
      const customer = await stripe.customers.retrieve(subscription.customer);
      if (customer && !customer.deleted && customer.metadata?.user_did) {
        return { did: customer.metadata.user_did, handle: customer.metadata.user_handle };
      }
    } catch (e) {
      console.warn('⚠️ Could not retrieve customer for DID:', e.message);
    }
    try {
      const sessions = await stripe.checkout.sessions.list({ customer: subscription.customer, limit: 10 });
      for (const s of sessions.data) {
        if (s.metadata?.user_did) return { did: s.metadata.user_did, handle: s.metadata.user_handle };
      }
    } catch (e) {
      console.warn('⚠️ Could not list checkout sessions for DID:', e.message);
    }
  }
  return { did: null, handle: null };
}

module.exports = {
  getStripe,
  isStripeConfigured,
  priceIdForPlan,
  planForPriceId,
  syncStripeEntitlement,
  stripeCustomerOf,
  getSupporter,
  SUPPORTER_READ_FAILED,
  resolveUserDid,
  PLAN_ENV,
};
