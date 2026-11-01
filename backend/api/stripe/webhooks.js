/**
 * Stripe webhooks — keep supporter status in sync with the subscription.
 *
 * Verifies the Stripe signature over the RAW request body (and refuses every
 * request while STRIPE_WEBHOOK_SECRET is unset: an unsigned body is never read
 * as an event), then updates the supporter's row in trackerapp_supporters:
 *   - subscription paying on one of our plans → status 'active', tier from the price
 *     (a plan's price now, or one it used before: STRIPE_PRICE_PREVIOUS, so a
 *     Checkout opened before the price changed still counts once it pays)
 *   - paying on another price → the row that already tracks it stays active
 *     (lib/stripe#keepTrackedSubscription); no other row is touched
 *   - lapsed/cancelled/deleted → status 'inactive', but only on the row that
 *     tracks that subscription (lib/stripe#endSupporterSubscription)
 *
 * Each event is read against Stripe's CURRENT view of its subscription, fetched
 * by id, not the event's snapshot: Stripe neither orders nor de-duplicates
 * deliveries, so a payload can be older than what has happened since.
 *
 * The DID is carried through Stripe metadata from checkout (see
 * create-checkout-session.js, which takes it from the signed-in session) and
 * recovered via resolveUserDid() fallbacks.
 */

const {
  getStripe,
  planForSubscription,
  upsertSupporter,
  endSupporterSubscription,
  keepTrackedSubscription,
  resolveUserDid,
  PAYING_STATUSES,
} = require('../../lib/stripe');

// Vercel: hand us the raw body so signature verification sees exact bytes.
export const config = {
  api: {
    bodyParser: false,
  },
};

async function getRawBody(req) {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return Buffer.concat(chunks);
}

// A subscription is "supporting" while Stripe still considers it paying
// (lib/stripe#PAYING_STATUSES, which checkout's one-subscription check reads too).
const ACTIVE_STATUSES = PAYING_STATUSES;

const SUBSCRIPTION_EVENTS = new Set([
  'customer.subscription.created',
  'customer.subscription.updated',
  'customer.subscription.deleted',
]);

module.exports = async (req, res) => {
  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  const stripe = getStripe();
  if (!stripe) {
    return res.status(503).json({ success: false, error: 'Stripe is not configured.' });
  }

  // Fail closed: without the secret nothing can tell Stripe from anyone else.
  const endpointSecret = process.env.STRIPE_WEBHOOK_SECRET;
  if (!endpointSecret) {
    console.error('❌ STRIPE_WEBHOOK_SECRET not set: refusing the webhook (Stripe keeps retrying it).');
    return res.status(503).json({ success: false, error: 'Stripe webhooks are not configured.' });
  }

  let event;
  try {
    const rawBody = await getRawBody(req);
    const signature = req.headers['stripe-signature'];
    event = stripe.webhooks.constructEvent(rawBody, signature, endpointSecret);
  } catch (err) {
    console.error('❌ Webhook signature verification failed:', err.message);
    return res.status(400).json({ success: false, error: 'Signature verification failed' });
  }

  try {
    if (SUBSCRIPTION_EVENTS.has(event.type)) {
      await applySubscription(stripe, event.data.object);
    } else {
      // Other events (invoice.*, checkout.session.completed) aren't needed —
      // subscription.* events already carry everything we persist.
      console.log(`📋 Unhandled Stripe event: ${event.type}`);
    }

    res.json({ success: true, received: true, event_type: event.type });
  } catch (error) {
    console.error('❌ Webhook handling error:', error);
    // 200 anyway would drop the event; return 500 so Stripe retries.
    res.status(500).json({ success: false, error: error.message });
  }
};

/**
 * The subscription as Stripe has it now. One Stripe no longer has reads as
 * ended. Any other failure throws, so the event answers 500 and is retried.
 */
async function currentSubscription(stripe, payload) {
  if (!payload || !payload.id) throw new Error('Subscription event without a subscription id');
  try {
    return await stripe.subscriptions.retrieve(payload.id);
  } catch (error) {
    if (error && (error.code === 'resource_missing' || error.statusCode === 404)) {
      return { ...payload, status: 'canceled' };
    }
    throw error;
  }
}

const idOf = (value) => (typeof value === 'string' ? value : value?.id) || undefined;

async function applySubscription(stripe, payload) {
  const subscription = await currentSubscription(stripe, payload);
  const { did, handle } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for subscription', subscription.id, '- skipping.');
    return;
  }

  // Only our own plans (lib/stripe#planForPriceId, retired prices listed in
  // STRIPE_PRICE_PREVIOUS included) start a supporter row tracking a
  // subscription; any other price in the account never turns a badge on. A
  // row that already tracks one stays with it (its price may have left
  // PLAN_ENV since).
  const tier = planForSubscription(subscription);
  const customer = idOf(subscription.customer);

  if (ACTIVE_STATUSES.has(subscription.status)) {
    if (!tier) {
      const outcome = await keepTrackedSubscription(did, subscription.id);
      console.log(`ℹ️ Subscription ${subscription.id} pays on a price that is not one of our plans: ${outcome === 'active' ? `${did}'s row tracks it and stays active` : 'no row tracks it, nothing changed'}`);
      return;
    }
    const saved = await upsertSupporter(did, {
      handle: handle || undefined,
      status: 'active',
      tier,
      source: 'stripe',
      stripe_customer: customer,
      stripe_subscription: subscription.id,
    });
    if (!saved) throw new Error(`Couldn't save supporter status for ${did}`);
    console.log(`✅ Supporter ${did} → active (${tier})`);
    return;
  }

  const outcome = await endSupporterSubscription(
    did,
    subscription.id,
    tier ? { handle: handle || undefined, tier, source: 'stripe', stripe_customer: customer } : null
  );
  if (outcome === 'kept') {
    console.log(`ℹ️ Subscription ${subscription.id} (${subscription.status}) isn't the one ${did}'s row tracks: row left as is`);
  } else {
    console.log(`✅ Supporter ${did} → inactive (${subscription.status}, ${outcome})`);
  }
}
