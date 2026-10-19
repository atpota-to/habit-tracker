/**
 * Stripe helpers for the tracker BFF backend.
 *
 * The app is supported financially through recurring Stripe subscriptions (plus
 * a Patreon link handled entirely on the frontend). This module centralizes:
 *   - the Stripe client singleton,
 *   - the plan ⇄ Stripe price-id mapping (kept server-side so price ids never
 *     ship to the browser — the frontend posts a plan name like "monthly"),
 *   - reading/writing supporter status in trackerapp_supporters (Supabase).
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

const SUPPORTERS_TABLE = 'trackerapp_supporters';

/**
 * Upsert a supporter row keyed by DID. Only overwrites the fields provided
 * (plus updated_at). Returns true on success, false if Supabase is unavailable.
 */
async function upsertSupporter(did, fields) {
  if (!did) return false;
  const supabase = getSupabaseClient();
  if (!supabase) {
    console.warn('⚠️ Supabase unavailable — cannot persist supporter status.');
    return false;
  }
  const row = { did, ...fields, updated_at: new Date().toISOString() };
  const { error } = await supabase
    .from(SUPPORTERS_TABLE)
    .upsert(row, { onConflict: 'did' });
  if (error) {
    console.error('❌ Failed to upsert supporter row:', error.message);
    return false;
  }
  return true;
}

/** The code on the error getSupporter throws when it couldn't read the row. */
const SUPPORTER_READ_FAILED = 'SUPPORTER_READ_FAILED';

function supporterReadError(message) {
  const err = new Error(`Couldn't read supporter status: ${message}`);
  err.code = SUPPORTER_READ_FAILED;
  return err;
}

/**
 * Read a supporter row by DID: the row, or null when there is none. Throws
 * (err.code === SUPPORTER_READ_FAILED) when the row couldn't be read, because
 * Supabase is unavailable or the query errored: "couldn't ask" is not "not a
 * supporter", and a caller must never answer as if it were (status.js answers
 * 503 so the client keeps what it knew instead of offering checkout again).
 */
async function getSupporter(did) {
  if (!did) return null;
  const supabase = getSupabaseClient();
  if (!supabase) throw supporterReadError('Supabase unavailable');
  let data;
  let error;
  try {
    ({ data, error } = await supabase
      .from(SUPPORTERS_TABLE)
      .select('*')
      .eq('did', did)
      .maybeSingle());
  } catch (e) {
    error = e || { message: 'read threw' };
  }
  if (error) {
    console.error('❌ Failed to read supporter row:', error.message);
    throw supporterReadError(error.message);
  }
  return data || null;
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
  upsertSupporter,
  getSupporter,
  SUPPORTER_READ_FAILED,
  resolveUserDid,
  PLAN_ENV,
};
