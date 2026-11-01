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
 *   STRIPE_WEBHOOK_SECRET           whsec_… (webhook signature verification;
 *                                   required: without it the webhook refuses
 *                                   every event with a 503)
 *   STRIPE_PRICE_MONTHLY            price_… for the monthly supporter plan
 *   STRIPE_PRICE_YEARLY            price_… for the yearly supporter plan
 *   STRIPE_PRICE_PREVIOUS           optional: prices a plan used before, as
 *                                   comma-separated `plan:price_…` pairs
 *                                   (`monthly:price_old`). Never offered at
 *                                   checkout; a subscription on one still
 *                                   counts as that plan (a Checkout opened
 *                                   before the price changed and paid after).
 * (Any additional plans can be added to PLAN_ENV below.)
 */

const Stripe = require('stripe');
const { getSupabaseClient } = require('./supabase');

// How long one Stripe request may go without a byte before it is given up
// on, and how many times one that fails to connect, times out or gets a 5xx
// or 409 is tried again (stripe-node waits 0.5 s to 1 s first, or what a
// Retry-After asks, up to 60 s). stripe-node's own defaults, 80 s and 2, are
// longer than a whole function (vercel.json gives these 30 s); with these one
// call takes about 17 s at most, unless Stripe asks for a longer wait.
// Checkout can make several in a row, so the form endpoints also answer by
// SUPPORT_ANSWER_BY_MS whatever is still going on (answerInTime).
const STRIPE_TIMEOUT_MS = 8_000;
const STRIPE_NETWORK_RETRIES = 1;

let stripeClient = null;

/** Lazily construct the Stripe client. Returns null if unconfigured. */
function getStripe() {
  if (stripeClient) return stripeClient;
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) {
    console.warn('⚠️ STRIPE_SECRET_KEY not set — Stripe support endpoints disabled.');
    return null;
  }
  stripeClient = Stripe(key, { timeout: STRIPE_TIMEOUT_MS, maxNetworkRetries: STRIPE_NETWORK_RETRIES });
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

// A subscription is "supporting" while Stripe still considers it paying: the
// webhook turns a badge on for these, and checkout refuses a second one.
const PAYING_STATUSES = new Set(['active', 'trialing', 'past_due']);

/**
 * Is the subscription a supporter row tracks still paying, by Stripe's own
 * view? true or false, or null when Stripe couldn't be asked. A row can say
 * active for a subscription Stripe has ended (an event that never landed, a
 * row written under test keys before the switch to live ones), and such a row
 * must not refuse checkout for good. One Stripe doesn't have is not paying.
 */
async function subscriptionStillPaying(stripe, subscriptionId) {
  try {
    const subscription = await stripe.subscriptions.retrieve(subscriptionId);
    return PAYING_STATUSES.has(subscription && subscription.status);
  } catch (error) {
    if (error && error.code === 'resource_missing') return false;
    console.warn(`⚠️ Could not ask Stripe about subscription ${subscriptionId}: ${error && error.message}`);
    return null;
  }
}

const idOf = (value) => (typeof value === 'string' ? value : value && value.id) || null;

/**
 * The last Checkout Session this backend opened for an account, settled
 * before it opens another. A checkout paid before its webhook has written
 * the row leaves the row nothing to refuse a second subscription with, so
 * each checkout records its session on the row (recordCheckoutSession) and
 * the next one asks Stripe about it by id, a read Stripe answers at once
 * (its search lags by up to a minute). Answers:
 *   'clear'    nothing in the way: none recorded, expired, one Stripe doesn't
 *              have (another mode's keys), or paid for a subscription that
 *              has since ended
 *   'paying'   paid, and its subscription still pays
 *   'unknown'  Stripe couldn't be asked, or an open one couldn't be closed
 * One still open (a tab left on Stripe's page) is expired first, so it can
 * never be paid beside the new one.
 */
async function settlePriorCheckout(stripe, sessionId) {
  if (!sessionId) return 'clear';
  const read = async () => {
    try {
      return await stripe.checkout.sessions.retrieve(sessionId);
    } catch (error) {
      if (error && error.code === 'resource_missing') return { status: 'expired' };
      console.warn(`⚠️ Could not ask Stripe about checkout ${sessionId}: ${error && error.message}`);
      return null;
    }
  };
  let session = await read();
  if (session && session.status === 'open') {
    try {
      session = await stripe.checkout.sessions.expire(sessionId);
    } catch (error) {
      // Paid or expired meanwhile (Stripe expires only an open one), or
      // Stripe failed: ask again.
      console.warn(`⚠️ Could not expire checkout ${sessionId}: ${error && error.message}`);
      session = await read();
      if (session && session.status === 'open') return 'unknown';
    }
  }
  if (!session) return 'unknown';
  if (session.status === 'expired') return 'clear';
  if (session.status !== 'complete') return 'unknown';
  const subscriptionId = idOf(session.subscription);
  if (!subscriptionId) return 'clear';
  const paying = await subscriptionStillPaying(stripe, subscriptionId);
  if (paying === null) return 'unknown';
  return paying ? 'paying' : 'clear';
}

/** Resolve a plan name (e.g. "monthly") to its configured Stripe price id. */
function priceIdForPlan(plan) {
  const envVar = PLAN_ENV[plan];
  if (!envVar) return null;
  return process.env[envVar] || null;
}

/**
 * STRIPE_PRICE_PREVIOUS read as price id → plan (pure over `raw`). Each entry
 * is `plan:price_…` naming one of PLAN_ENV's plans; anything else is left out
 * (and logged), since a price the owner didn't say was a plan's must never
 * turn a badge on.
 */
function previousPrices(raw = process.env.STRIPE_PRICE_PREVIOUS) {
  const map = new Map();
  for (const entry of String(raw || '').split(',')) {
    const text = entry.trim();
    if (!text) continue;
    const at = text.indexOf(':');
    const plan = at > 0 ? text.slice(0, at).trim() : '';
    const priceId = at > 0 ? text.slice(at + 1).trim() : '';
    if (!Object.prototype.hasOwnProperty.call(PLAN_ENV, plan) || !priceId) {
      console.warn(`⚠️ STRIPE_PRICE_PREVIOUS: "${text}" is not plan:price_id for one of ${Object.keys(PLAN_ENV).join(', ')}; ignored.`);
      continue;
    }
    map.set(priceId, plan);
  }
  return map;
}

/**
 * Reverse map a Stripe price id back to the plan name (for webhook → tier):
 * the plan's current price first, then one it used before
 * (STRIPE_PRICE_PREVIOUS).
 */
function planForPriceId(priceId) {
  if (!priceId) return null;
  for (const [plan, envVar] of Object.entries(PLAN_ENV)) {
    if (process.env[envVar] && process.env[envVar] === priceId) return plan;
  }
  return previousPrices().get(priceId) || null;
}

/**
 * The plan a subscription pays for: the first of its items on one of our
 * configured prices, or null when none is (any other recurring price in the
 * Stripe account is not a supporter plan).
 */
function planForSubscription(subscription) {
  for (const item of subscription?.items?.data || []) {
    const plan = planForPriceId(item?.price?.id);
    if (plan) return plan;
  }
  return null;
}

const SUPPORTERS_TABLE = 'trackerapp_supporters';

/** The code on the error endSupporterSubscription throws when it couldn't write. */
const SUPPORTER_WRITE_FAILED = 'SUPPORTER_WRITE_FAILED';

function supporterWriteError(message) {
  const err = new Error(`Couldn't save supporter status: ${message}`);
  err.code = SUPPORTER_WRITE_FAILED;
  return err;
}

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

/**
 * A subscription stopped paying: turn the DID's row off, but only while the row
 * still tracks that subscription. That is one UPDATE ... WHERE did AND
 * stripe_subscription, a compare-and-set, so an older subscription ending (or
 * its event arriving late) never turns off the newer one that replaced it,
 * even when the two events are handled at once. A row no subscription tracks
 * (a supporter added by hand) is never touched.
 *
 * With no row for the DID at all, `recordIfMissing` (fields) inserts one as
 * inactive, never over a row that tracks a subscription or is on: a first
 * subscription that has not paid yet still leaves its ids for later. The row
 * its checkout made (inactive, no subscription yet) takes them the same way.
 * Pass null to record nothing.
 *
 * Returns 'ended', 'recorded' or 'kept' (nothing changed: the row tracks
 * another subscription, or there was nothing to record). Throws
 * (err.code === SUPPORTER_WRITE_FAILED) when it couldn't write,
 * so the webhook answers 500 and Stripe sends the event again.
 */
async function endSupporterSubscription(did, subscriptionId, recordIfMissing = null) {
  if (!did || !subscriptionId) return 'kept';
  const supabase = getSupabaseClient();
  if (!supabase) throw supporterWriteError('Supabase unavailable');
  const updatedAt = new Date().toISOString();

  const { data: ended, error } = await supabase
    .from(SUPPORTERS_TABLE)
    .update({ status: 'inactive', updated_at: updatedAt })
    .eq('did', did)
    .eq('stripe_subscription', subscriptionId)
    .select('did');
  if (error) throw supporterWriteError(error.message);
  if (ended && ended.length) return 'ended';
  if (!recordIfMissing) return 'kept';

  const { data: inserted, error: insertError } = await supabase
    .from(SUPPORTERS_TABLE)
    .upsert(
      { did, ...recordIfMissing, status: 'inactive', stripe_subscription: subscriptionId, updated_at: updatedAt },
      { onConflict: 'did', ignoreDuplicates: true }
    )
    .select('did');
  if (insertError) throw supporterWriteError(insertError.message);
  if (inserted && inserted.length) return 'recorded';

  // The row a checkout made (recordCheckoutSession: inactive, tracking no
  // subscription yet) takes the ids too; a row that tracks another
  // subscription, or one that is on (a comped supporter), is never touched.
  const { data: filled, error: fillError } = await supabase
    .from(SUPPORTERS_TABLE)
    .update({ ...recordIfMissing, status: 'inactive', stripe_subscription: subscriptionId, updated_at: updatedAt })
    .eq('did', did)
    .eq('status', 'inactive')
    .is('stripe_subscription', null)
    .select('did');
  if (fillError) throw supporterWriteError(fillError.message);
  return filled && filled.length ? 'recorded' : 'kept';
}

/**
 * Record the Checkout Session just opened for `did` on its row, the one
 * settlePriorCheckout reads next time. A compare-and-set on what the row
 * held when this checkout read it (`prior`, a session id or null, and
 * whether the row existed at all), so of two checkouts that read the same
 * row at once only one is recorded: 'recorded', or 'lost' when another got
 * there first (the caller then expires its own session, so the only one
 * that can be paid is the recorded one). A new row is inactive and tracks
 * no subscription until the webhook says one pays. Throws
 * (err.code === SUPPORTER_WRITE_FAILED) when it couldn't write.
 */
async function recordCheckoutSession(did, { exists, prior }, sessionId) {
  if (!did || !sessionId) throw supporterWriteError('no account or session to record');
  const supabase = getSupabaseClient();
  if (!supabase) throw supporterWriteError('Supabase unavailable');
  const updatedAt = new Date().toISOString();
  let write;
  if (!exists) {
    write = supabase
      .from(SUPPORTERS_TABLE)
      .upsert({ did, stripe_checkout_session: sessionId, updated_at: updatedAt }, { onConflict: 'did', ignoreDuplicates: true });
  } else {
    write = supabase.from(SUPPORTERS_TABLE).update({ stripe_checkout_session: sessionId, updated_at: updatedAt }).eq('did', did);
    write = prior ? write.eq('stripe_checkout_session', prior) : write.is('stripe_checkout_session', null);
  }
  const { data, error } = await write.select('did');
  if (error) throw supporterWriteError(error.message);
  return data && data.length ? 'recorded' : 'lost';
}

/**
 * A subscription still paying, on a price that is not one of our plans (not a
 * plan's price now, nor one STRIPE_PRICE_PREVIOUS lists): keep on only the
 * row that already tracks it, with the same compare-and-set as
 * endSupporterSubscription. A row tracks a subscription only once it paid on
 * one of our plans, so this is a plan whose price id has since left PLAN_ENV
 * unlisted, or was changed in the billing portal: that supporter keeps the
 * badge. A price that was never ours turns no row on.
 *
 * Returns 'active' (the tracking row is on) or 'kept' (no row tracks it).
 * Throws (err.code === SUPPORTER_WRITE_FAILED) when it couldn't write.
 */
async function keepTrackedSubscription(did, subscriptionId) {
  if (!did || !subscriptionId) return 'kept';
  const supabase = getSupabaseClient();
  if (!supabase) throw supporterWriteError('Supabase unavailable');
  const { data, error } = await supabase
    .from(SUPPORTERS_TABLE)
    .update({ status: 'active', updated_at: new Date().toISOString() })
    .eq('did', did)
    .eq('stripe_subscription', subscriptionId)
    .select('did');
  if (error) throw supporterWriteError(error.message);
  return data && data.length ? 'active' : 'kept';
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
 * Where a supporter form POST (checkout, the billing portal) sends the browser
 * when it can't go on to Stripe (pure): back to the app's Settings, with
 * `support=error`, a fixed `reason` code (unavailable, signed_out, not_found,
 * failed), `from` (checkout or manage) and, for checkout, the `plan`, so the
 * app can say what happened and offer to try again
 * (hooks/useSupportReturn). `support: 'already'` is checkout refused for an
 * account that already pays.
 */
const SUPPORT_REASONS = ['unavailable', 'signed_out', 'not_found', 'failed'];
function supportReturnUrl(frontendUrl, { support = 'error', reason, from, plan } = {}) {
  const url = new URL(`${String(frontendUrl || '').replace(/\/+$/, '')}/settings`);
  url.searchParams.set('support', support === 'already' ? 'already' : 'error');
  if (support !== 'already') url.searchParams.set('reason', SUPPORT_REASONS.includes(reason) ? reason : 'failed');
  if (from === 'checkout' || from === 'manage') url.searchParams.set('from', from);
  if (typeof plan === 'string' && Object.prototype.hasOwnProperty.call(PLAN_ENV, plan)) url.searchParams.set('plan', plan);
  return url.toString();
}

/**
 * How a supporter endpoint answers what isn't a redirect to Stripe. The app
 * reaches these endpoints by a top-level form POST, which can't read a JSON
 * answer: the browser would show it as a page. So a form caller (no Bearer
 * header) is sent back into the app with 303 and a reason code
 * (supportReturnUrl); a Bearer caller (a script) gets the status and JSON.
 */
function supportResponder(req, res, { frontendUrl, from }) {
  const authHeader = req.headers && req.headers.authorization;
  const bearer = typeof authHeader === 'string' && authHeader.startsWith('Bearer ');
  // One answer per request: whichever comes first (the work's, or
  // answerInTime's when the work is late) is sent, and any after it is dropped.
  let answered = false;
  const once = (send) => {
    if (answered) return undefined;
    answered = true;
    return send();
  };
  return {
    bearer,
    get answered() {
      return answered;
    },
    /** On to Stripe (a hosted checkout or the billing portal). */
    go(url) {
      return once(() => res.redirect(303, url));
    },
    fail(status, reason, error, { plan } = {}) {
      return once(() => {
        if (bearer) return res.status(status).json({ success: false, error, code: reason });
        return res.redirect(303, supportReturnUrl(frontendUrl, { reason, from, plan }));
      });
    },
    already(error) {
      return once(() => {
        if (bearer) return res.status(409).json({ success: false, error, code: 'already_supporter' });
        return res.redirect(303, supportReturnUrl(frontendUrl, { support: 'already', from }));
      });
    },
  };
}

// A supporter form endpoint answers within this long of the request coming
// in, under the function's 30 s (vercel.json): a Stripe or Supabase call
// still going then is left to finish on its own.
const SUPPORT_ANSWER_BY_MS = 25_000;
// What the check script shortens (backend/scripts/check-stripe.mjs).
const supportTiming = { answerByMs: SUPPORT_ANSWER_BY_MS };

/**
 * Run an endpoint's `work` (which answers through `answer`, a
 * supportResponder), and answer 503 `unavailable` for it if it hasn't by
 * supportTiming.answerByMs: a 303 back to Settings for a form POST, so the
 * browser is never left on an error page the platform drew. Nothing late can
 * hand anything out: an answer the work gives after that is dropped, and a
 * checkout it goes on to open is never sent to the browser (recorded or not,
 * the account's next checkout expires it, settlePriorCheckout).
 */
async function answerInTime(answer, work, { plan } = {}) {
  let timer;
  const late = new Promise((resolve) => {
    timer = setTimeout(resolve, supportTiming.answerByMs, 'late');
    timer.unref?.();
  });
  try {
    // `work` answers its own failures; one that throws anyway answers 500.
    const done = Promise.resolve()
      .then(work)
      .then(
        () => 'done',
        (error) => {
          console.error('❌ [Support] Error:', error);
          answer.fail(500, 'failed', error && error.message, { plan });
          return 'done';
        }
      );
    const first = await Promise.race([done, late]);
    if (first === 'late' && !answer.answered) {
      console.warn(`⚠️ [Support] no answer from Stripe or Supabase within ${supportTiming.answerByMs} ms; answering unavailable`);
      answer.fail(503, 'unavailable', 'Stripe did not answer in time. Try again.', { plan });
    }
  } finally {
    clearTimeout(timer);
  }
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
  planForSubscription,
  previousPrices,
  supportReturnUrl,
  supportResponder,
  answerInTime,
  supportTiming,
  STRIPE_TIMEOUT_MS,
  STRIPE_NETWORK_RETRIES,
  SUPPORT_ANSWER_BY_MS,
  subscriptionStillPaying,
  settlePriorCheckout,
  recordCheckoutSession,
  upsertSupporter,
  endSupporterSubscription,
  keepTrackedSubscription,
  getSupporter,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  resolveUserDid,
  PLAN_ENV,
  PAYING_STATUSES,
};
