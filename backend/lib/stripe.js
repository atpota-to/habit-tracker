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
 *   STRIPE_PORTAL_CONFIGURATION     bpc_… the billing portal's settings for this
 *                                   app (optional; without it the account's
 *                                   default, which another app may have branded)
 * (Any additional plans can be added to PLAN_ENV below.)
 *
 * The Stripe account may sell another app's memberships too, and every webhook
 * on it hears every subscription. So the account a subscription is for is
 * stamped as DID_KEY, a name of our own: an app that looks for `user_did` never
 * takes ours for one of its members (and ends their membership with ours), nor
 * do we take its.
 */

const Stripe = require('stripe');
const { getSupabaseClient } = require('./supabase');
const {
  billingOf,
  isAdmin,
  liveStore,
  readSupport,
  stripeCustomerOf,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
} = require('./supporters');

let stripeClient = null;

/** The metadata field that says whose a subscription is. Ours alone: see above. */
const DID_KEY = 'ethogram_did';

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

/**
 * Can someone pay here and have it count? The key, a price to pay and the
 * webhook that hears about it: without the last a payment would light nothing.
 */
function isStripeReady() {
  return isStripeConfigured() && !!process.env.STRIPE_WEBHOOK_SECRET && Object.keys(PLAN_ENV).some((plan) => !!priceIdForPlan(plan));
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

/* ---- what each plan costs ---- */

const PRICE_CALL = { timeout: 2500, maxNetworkRetries: 0 };
// How long an answer from Stripe is kept, and how long before one that failed
// is asked for again. Per copy of the server, so a changed price shows within
// ten minutes everywhere.
const PRICE_KEPT_MS = 10 * 60 * 1000;
const PRICE_RETRY_MS = 30 * 1000;
const INTERVALS = ['day', 'week', 'month', 'year'];

/**
 * A Stripe price as the apps may word it: `{ amount, currency, interval,
 * count, taxIncluded }`, the amount in the currency's smallest unit as Stripe
 * holds it, `count` how many intervals a period is. null for a price the app
 * can't say in a few words (archived, one-off, tiered, metered, by the pack, or
 * free), which the sheet then leaves to Checkout.
 */
function priceOf(price) {
  if (!price || typeof price !== 'object' || price.active === false || price.deleted) return null;
  const every = price.recurring;
  if (price.type !== 'recurring' || !every || !INTERVALS.includes(every.interval)) return null;
  if (every.usage_type && every.usage_type !== 'licensed') return null;
  if ((price.billing_scheme && price.billing_scheme !== 'per_unit') || price.transform_quantity) return null;
  if (!Number.isInteger(price.unit_amount) || price.unit_amount <= 0) return null;
  if (typeof price.currency !== 'string' || !/^[a-z]{3}$/i.test(price.currency)) return null;
  const count = every.interval_count === undefined || every.interval_count === null ? 1 : every.interval_count;
  if (!Number.isInteger(count) || count < 1) return null;
  return {
    amount: price.unit_amount,
    currency: price.currency.toLowerCase(),
    interval: every.interval,
    count,
    // Checkout works tax out (automatic_tax): only a price that says it holds
    // the tax is known to be the whole amount.
    taxIncluded: price.tax_behavior === 'inclusive',
  };
}

let priced = { key: '', until: 0, value: null };
let pricing = null;

/**
 * What the plans cost now, read from Stripe: `{ monthly, yearly }`, with only
 * the plans that have a price id here, each priceOf's answer, or null for one
 * that couldn't be read or can't be said. null when Stripe can't take a payment
 * here. Kept for ten minutes (half a minute when a read failed), and never
 * thrown: the status it rides on is answered either way, and an app with no
 * price says that Checkout shows it.
 */
async function planPrices({ nowMs = Date.now() } = {}) {
  if (!isStripeReady()) return null;
  const ids = Object.keys(PLAN_ENV).map((plan) => [plan, priceIdForPlan(plan)]);
  const key = JSON.stringify(ids);
  if (priced.key === key && nowMs < priced.until) return priced.value;
  if (pricing && pricing.key === key) return pricing.read;
  const read = (async () => {
    const stripe = getStripe();
    let failed = false;
    const entries = await Promise.all(
      ids.map(async ([plan, id]) => {
        if (!id) return null;
        try {
          return [plan, priceOf(await stripe.prices.retrieve(id, {}, PRICE_CALL))];
        } catch (error) {
          failed = true;
          console.warn(`⚠️ [Stripe] couldn't read the ${plan} price (${(error && (error.code || error.type || error.message)) || 'error'})`);
          return [plan, null];
        }
      }),
    );
    const value = Object.fromEntries(entries.filter(Boolean));
    priced = { key, until: nowMs + (failed ? PRICE_RETRY_MS : PRICE_KEPT_MS), value };
    return value;
  })();
  pricing = { key, read };
  try {
    return await read;
  } finally {
    if (pricing && pricing.read === read) pricing = null;
  }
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
 * else `{ active, tier, source, sources, endedAt, status, admin, billing, stripe_customer }` (the union
 * rule, lib/supporters.js#supporterUnion; `stripe_customer` the customer of
 * the newest Stripe row that counts now, else of the newest Stripe row, kept
 * after the plan ends so the portal still opens; `admin` whether it may change
 * who has full access, lib/access.js). Throws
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
    admin: isAdmin(read.rows),
    billing: billingOf(read.rows, Date.now()),
    stripe_customer: stripeCustomerOf(read.rows, Date.now()),
  };
}

/**
 * Whose a Stripe subscription is: its own metadata (set at checkout), then the
 * customer's, then their recent checkout sessions'. null for one that names
 * nobody under DID_KEY, such as another app's on the same Stripe account.
 */
async function resolveUserDid(stripe, subscription) {
  const did = subscription.metadata?.[DID_KEY];
  if (did) return { did };

  if (subscription.customer) {
    try {
      const customer = await stripe.customers.retrieve(subscription.customer);
      if (customer && !customer.deleted && customer.metadata?.[DID_KEY]) return { did: customer.metadata[DID_KEY] };
    } catch (e) {
      console.warn('⚠️ Could not retrieve customer for DID:', e.message);
    }
    try {
      const sessions = await stripe.checkout.sessions.list({ customer: subscription.customer, limit: 10 });
      for (const s of sessions.data) {
        if (s.metadata?.[DID_KEY]) return { did: s.metadata[DID_KEY] };
      }
    } catch (e) {
      console.warn('⚠️ Could not list checkout sessions for DID:', e.message);
    }
  }
  return { did: null };
}

/** The plan a subscription is on, or null: one of ours, or something else this Stripe account sells. */
const tierOf = (subscription) => planForPriceId(subscription?.items?.data?.[0]?.price?.id);

const CANCEL_CALL = { timeout: 6000, maxNetworkRetries: 0 };
const CANCEL_AT_ONCE = 5;

/**
 * True when Stripe has no such live subscription: cancelled before, or never
 * there. Not when it says the subscription is there for a live key and ours is
 * a test one: that one goes on being charged.
 */
async function isOver(stripe, id, error) {
  if (!error || error.type !== 'StripeInvalidRequestError') return false;
  try {
    const sub = await stripe.subscriptions.retrieve(id, {}, CANCEL_CALL);
    return ['canceled', 'incomplete_expired'].includes(sub.status);
  } catch (e) {
    return !!e && (e.code === 'resource_missing' || e.statusCode === 404) && !/exists in live mode/i.test(String(e.message));
  }
}

/**
 * Cancel the subscriptions of deleted accounts: every live Stripe row with no
 * account (sql/028 leaves them so, and nothing else makes one), or those of
 * `ids` that are one. At once, no refund, no last invoice. Each is then
 * `inactive`; one already over at Stripe is done; one that couldn't be
 * cancelled stays live, at the end of the line, for the next call
 * (api/push/send.js, every five minutes). Answers `{ cancelled, failed }`, ids.
 * Throws only when the rows couldn't be read.
 */
async function cancelUnowned({ ids = null, limit = 20 } = {}, { stripe = getStripe(), rows = store() } = {}) {
  const out = { cancelled: [], failed: [] };
  const waiting = await rows.unownedStripe({ ids, limit });
  if (!waiting.length) return out;
  if (!stripe) {
    out.failed = waiting.map((r) => r.external_id);
    console.error(`❌ [Stripe] not set up, so these subscriptions of deleted accounts can't be cancelled here: ${out.failed.join(', ')}`);
    return out;
  }
  let i = 0;
  async function worker() {
    while (i < waiting.length) {
      const { external_id: id, tier } = waiting[i++];
      let done = false;
      try {
        // A row that never said its plan (016's) may be another product's.
        const ours = tier || tierOf(await stripe.subscriptions.retrieve(id, {}, CANCEL_CALL));
        if (ours) await stripe.subscriptions.cancel(id, { invoice_now: false, prorate: false }, CANCEL_CALL);
        else console.warn(`⚠️ [Stripe] ${id} is on no supporter price: left as it is at Stripe`);
        done = true;
      } catch (error) {
        done = await isOver(stripe, id, error);
        if (!done) console.error(`❌ [Stripe] couldn't cancel ${id} (${(error && (error.code || error.type || error.message)) || 'error'}): tried again in five minutes`);
      }
      (done ? out.cancelled : out.failed).push(id);
      await rows.settleUnowned(id, done).catch((e) => console.error(`❌ [Stripe] ${id}: ${e && e.message}`));
    }
  }
  await Promise.all(Array.from({ length: Math.min(CANCEL_AT_ONCE, waiting.length) }, worker));
  return out;
}

module.exports = {
  DID_KEY,
  getStripe,
  isStripeConfigured,
  isStripeReady,
  priceIdForPlan,
  planForPriceId,
  priceOf,
  planPrices,
  tierOf,
  cancelUnowned,
  stripeRow: (id) => store().byExternalId('stripe', id),
  knowsAccount: (did) => store().knowsAccount(did),
  syncStripeEntitlement,
  stripeSignedAt,
  getSupporter,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  resolveUserDid,
  PLAN_ENV,
};
