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
 *   STRIPE_WEBHOOK_SECRET           whsec_… (webhook signature verification;
 *                                   required: without it the webhook refuses
 *                                   every event and checkout is not offered)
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

/**
 * Can this backend sell through Stripe? It needs the secret key and the
 * webhook secret: without the second the webhook takes no event
 * (api/stripe/webhooks.js), so a payment would never become a badge.
 */
function isStripeConfigured() {
  return !!process.env.STRIPE_SECRET_KEY && !!process.env.STRIPE_WEBHOOK_SECRET;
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

// Stripe's `event.created` is in whole seconds, and Stripe doesn't deliver in
// order. Events about one subscription made in the same second are ordered by
// where they fall in its life, a millisecond apart: Checkout's `created`
// (incomplete) and `updated` (active) are routinely made together, and
// arriving the wrong way round the first must not undo the second. A retry of
// an event keeps its stamp. Two `updated` events of one second still apply in
// the order they arrive.
const EVENT_ORDER = {
  'customer.subscription.created': 0,
  'customer.subscription.updated': 1,
  'customer.subscription.deleted': 2,
};

/** When an event was made, in ms, for ordering (`signed_at`); null without a usable `created`. */
function eventSignedAt(eventType, eventCreated) {
  if (!Number.isFinite(eventCreated) || eventCreated <= 0) return null;
  return eventCreated * 1000 + (EVENT_ORDER[eventType] || 0);
}

/**
 * Is this subscription one of this app's supporter plans, or one already on
 * file? Only those are written: a subscription on any other price (another
 * product billed from the same Stripe account, a price nobody offered) lights
 * no badge, as a product the App Store path doesn't know is `not_ours`. One
 * already on file keeps being followed whatever its price says now, so the
 * end of a plan whose price the env no longer names still lands. Throws
 * SUPPORTER_READ_FAILED when it had to look and couldn't.
 */
async function isSupporterSubscription(subscription, store = liveStore()) {
  const externalId = stripeId(subscription);
  if (!externalId) return false;
  if (planForPriceId(stripeId(subscription.items?.data?.[0]?.price))) return true;
  return !!(await store.byExternalId('stripe', externalId));
}

/**
 * Write one Stripe subscription as an entitlement row (provider 'stripe', its
 * external id the subscription's sub_…). Only what the event says changes:
 * the DID, the tier and the customer id fill in or change, never clear (the
 * SQL function's rule), so a deletion keeps the tier and the customer the
 * billing portal opens with.
 *
 * `eventCreated` is the Stripe event's `created` (seconds) and `eventType` its
 * type: Stripe retries events and doesn't deliver them in order, and an event
 * older than the one stored is not applied (`eventSignedAt` above).
 *
 * Returns the stored row; null when the event was older than the stored one,
 * or when there is nothing to write (no DID, or no subscription id). Throws
 * (err.code === SUPPORTER_WRITE_FAILED, lib/supporters.js) when the row
 * couldn't be written: a caller must not swallow it, because the webhook
 * answers 500 on a throw and that is what makes Stripe send the event again.
 */
async function syncStripeEntitlement({ did, subscription, active, tier, eventCreated, eventType }, store = liveStore()) {
  const externalId = stripeId(subscription);
  if (!did || !externalId) return null;
  return store.apply({
    provider: 'stripe',
    externalId,
    did,
    state: active ? 'active' : 'inactive',
    tier: tier || null,
    customerRef: stripeId(subscription.customer),
    signedAt: eventSignedAt(eventType, eventCreated),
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

/** A Stripe lookup that answered "there is no such thing" (an id Stripe no longer has). */
const isMissing = (e) => !!e && (e.statusCode === 404 || e.code === 'resource_missing');

/**
 * Resolve the user DID for a Stripe subscription/customer. Prefers subscription
 * metadata (set at checkout), then customer metadata, then recent checkout
 * sessions — mirroring the fallbacks in Stripe's own samples.
 *
 * `{ did: null }` means every lookup answered and none named a DID (a
 * customer Stripe no longer has counts as answered). A lookup that failed
 * throws: "couldn't ask" is not "nobody", and the webhook answers 500 on a
 * throw so Stripe sends the event again.
 */
async function resolveUserDid(stripe, subscription) {
  const did = subscription.metadata?.user_did;
  if (did) return { did, handle: subscription.metadata?.user_handle };

  const customerId = stripeId(subscription.customer);
  if (customerId) {
    const ask = async (lookup) => {
      try {
        return await lookup();
      } catch (e) {
        if (isMissing(e)) return null;
        throw e;
      }
    };
    const customer = await ask(() => stripe.customers.retrieve(customerId));
    if (customer && !customer.deleted && customer.metadata?.user_did) {
      return { did: customer.metadata.user_did, handle: customer.metadata.user_handle };
    }
    const sessions = await ask(() => stripe.checkout.sessions.list({ customer: customerId, limit: 10 }));
    for (const s of (sessions && sessions.data) || []) {
      if (s.metadata?.user_did) return { did: s.metadata.user_did, handle: s.metadata.user_handle };
    }
  }
  return { did: null, handle: null };
}

module.exports = {
  getStripe,
  isStripeConfigured,
  priceIdForPlan,
  planForPriceId,
  eventSignedAt,
  isSupporterSubscription,
  syncStripeEntitlement,
  stripeCustomerOf,
  getSupporter,
  SUPPORTER_READ_FAILED,
  resolveUserDid,
  PLAN_ENV,
};
