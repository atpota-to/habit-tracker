/**
 * Stripe helpers for the tracker BFF backend.
 *
 * The app is supported financially through recurring Stripe subscriptions (plus
 * a Patreon link handled entirely on the frontend). This module centralizes:
 *   - the Stripe client singleton,
 *   - the plan ⇄ Stripe price-id mapping (kept server-side so price ids never
 *     ship to the browser — the frontend posts a plan name like "monthly";
 *     a subscription on any other price never counts as support),
 *   - writing a Stripe subscription as a supporter entitlement and reading a
 *     DID's support, through lib/supporters.js (sql/027: one private row per
 *     subscription in trackerapp_supporter_entitlements; the public badge,
 *     trackerapp_supporters, is a view over every provider's rows, so ending a
 *     Stripe plan never takes the badge from someone who supports through the
 *     App Store too).
 *
 * Config (env):
 *   STRIPE_SECRET_KEY               sk_… secret key
 *   STRIPE_WEBHOOK_SECRET           whsec_… (webhook signature verification)
 *   STRIPE_PRICE_MONTHLY            price_… for the monthly supporter plan
 *   STRIPE_PRICE_YEARLY            price_… for the yearly supporter plan
 * (Any additional plans can be added to PLAN_ENV below.)
 */

const Stripe = require('stripe');
const { getSupabaseClient } = require('./supabase');
const {
  liveStore,
  readSupport,
  stripeCustomerOf,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
} = require('./supporters');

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

/** The live entitlement store, over this module's Supabase client. */
const store = () => liveStore(getSupabaseClient);

/**
 * The ordering key for a Stripe event: its `created` (Unix SECONDS, as Stripe
 * sends it) in ms, never later than now, so an event dated in the future
 * can't outrank every real one that follows; null when it has none.
 */
function stripeSignedAt(eventCreated, nowMs = Date.now()) {
  if (!Number.isFinite(eventCreated)) return null;
  return Math.min(eventCreated * 1000, nowMs);
}

/**
 * Write one Stripe subscription as one entitlement row (replaces the 016
 * upsertSupporter): `active` from the subscription's status, the plan, and
 * the customer id for the billing portal. `eventCreated` is the Stripe
 * event's `created` (seconds): the row takes an event only when it is at
 * least as new as the last one applied, so a retried or late event can't
 * move it back. Throws (err.code === SUPPORTER_WRITE_FAILED) when it couldn't
 * write, so the webhook answers 500 and Stripe retries; returns the stored
 * row, or null when the event was older than the stored one.
 */
async function syncStripeEntitlement({ did, subscription, active, tier, eventCreated }, { nowMs = Date.now() } = {}) {
  return store().apply({
    provider: 'stripe',
    externalId: subscription.id,
    did,
    state: active ? 'active' : 'inactive',
    tier: tier || null,
    customerRef: subscription.customer || null,
    signedAt: stripeSignedAt(eventCreated, nowMs),
  });
}

/**
 * A DID's support across every provider: null when it has no entitlement row,
 * else `{ active, tier, source, sources, status, stripe_customer }` (the union
 * rule, lib/supporters.js#supporterUnion; `stripe_customer` the customer of
 * the newest Stripe row that counts now, else of the newest Stripe row, kept
 * after the plan ends so the portal still opens). Throws
 * (err.code === SUPPORTER_READ_FAILED) when the rows couldn't be read, because
 * Supabase is unavailable or the query errored: "couldn't ask" is not "not a
 * supporter", and a caller must never answer as if it were (status.js answers
 * 503 so the client keeps what it knew instead of offering checkout again).
 */
async function getSupporter(did) {
  if (!did) return null;
  let read;
  try {
    read = await readSupport(did, { store: store() });
  } catch (error) {
    console.error('❌ Failed to read supporter rows:', error && error.message);
    if (error && error.code === SUPPORTER_READ_FAILED) throw error;
    const err = new Error(`Couldn't read supporter status: ${(error && error.message) || 'read threw'}`);
    err.code = SUPPORTER_READ_FAILED;
    throw err;
  }
  if (!read.supporter) return null;
  return {
    ...read.supporter,
    status: read.supporter.active ? 'active' : 'inactive',
    stripe_customer: stripeCustomerOf(read.rows, Date.now()),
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
  stripeSignedAt,
  getSupporter,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  resolveUserDid,
  PLAN_ENV,
};
