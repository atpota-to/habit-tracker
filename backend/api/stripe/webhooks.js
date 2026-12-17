/**
 * Stripe webhooks — keep supporter status in sync with the subscription.
 *
 * Verifies the Stripe signature over the RAW request body, then writes the
 * subscription as the DID's Stripe entitlement (lib/stripe#syncStripeEntitlement,
 * one private row per subscription in trackerapp_supporter_entitlements, sql/027):
 *   - subscription active (active, trialing, past_due) on one of the
 *     supporter prices (STRIPE_PRICE_MONTHLY / _YEARLY) → 'active', its tier
 *   - subscription lapsed/cancelled/deleted, or on any other price the Stripe
 *     account sells → 'inactive' (only the supporter plans light the badge)
 *
 * Without STRIPE_WEBHOOK_SECRET nothing is processed (503), so no one can post
 * an event Stripe didn't sign; only NODE_ENV=development (vercel dev, the
 * Stripe CLI) skips the check. An event's `created` orders the writes, never
 * later than now (lib/stripe.js), so an event dated in the future can't hold
 * a row against the real ones.
 * The public badge is the union of every provider's rows, so an inactive
 * Stripe row never takes the badge from someone who also supports through the
 * App Store. Each write carries the event's `created`, so a retried or late
 * event can't undo a newer one. A failed write throws: the handler answers
 * 500 and Stripe retries.
 *
 * The DID is carried through Stripe metadata from checkout (see
 * create-checkout-session.js) and recovered via resolveUserDid() fallbacks.
 * The handle is no longer stored (nothing read it).
 */

const {
  getStripe,
  planForPriceId,
  syncStripeEntitlement,
  resolveUserDid,
} = require('../../lib/stripe');

async function getRawBody(req) {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return Buffer.concat(chunks);
}

// A subscription is "supporting" while Stripe still considers it paying.
const ACTIVE_STATUSES = new Set(['active', 'trialing', 'past_due']);

module.exports = async (req, res) => {
  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  const stripe = getStripe();
  if (!stripe) {
    return res.status(503).json({ success: false, error: 'Stripe is not configured.' });
  }

  // Fail closed: an unsigned event is never applied in production.
  const endpointSecret = process.env.STRIPE_WEBHOOK_SECRET;
  const unsignedAllowed = !endpointSecret && process.env.NODE_ENV === 'development';
  if (!endpointSecret && !unsignedAllowed) {
    console.error('❌ STRIPE_WEBHOOK_SECRET not set: refusing the webhook (nothing applied).');
    return res.status(503).json({ success: false, error: 'Webhook signing is not configured.' });
  }

  let event;
  try {
    const rawBody = await getRawBody(req);
    const signature = req.headers['stripe-signature'];
    if (endpointSecret) {
      event = stripe.webhooks.constructEvent(rawBody, signature, endpointSecret);
    } else {
      console.warn('⚠️ STRIPE_WEBHOOK_SECRET not set (NODE_ENV=development): skipping signature verification.');
      event = JSON.parse(rawBody.toString());
    }
  } catch (err) {
    console.error('❌ Webhook signature verification failed:', err.message);
    return res.status(400).json({ success: false, error: 'Signature verification failed' });
  }

  try {
    switch (event.type) {
      case 'customer.subscription.created':
      case 'customer.subscription.updated':
        await syncSubscription(stripe, event.data.object, event.created);
        break;
      case 'customer.subscription.deleted':
        await deactivateSubscription(stripe, event.data.object, event.created);
        break;
      default:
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

async function syncSubscription(stripe, subscription, eventCreated) {
  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for subscription', subscription.id, '- skipping.');
    return;
  }

  const priceId = subscription.items?.data?.[0]?.price?.id;
  const tier = planForPriceId(priceId);
  // Only a supporter plan counts: a subscription to any other price the
  // Stripe account sells is written, but never lights the badge.
  const active = ACTIVE_STATUSES.has(subscription.status) && tier !== null;
  if (!tier) console.warn('⚠️ Subscription', subscription.id, 'is not on a supporter price: written as not counting.');

  const row = await syncStripeEntitlement({ did, subscription, active, tier, eventCreated });

  console.log(row
    ? `✅ Supporter ${did} → Stripe ${active ? 'active' : 'inactive'} (${tier || 'not a supporter price'})`
    : `ℹ️ Stripe event for ${did} older than the stored one: not applied`);
}

async function deactivateSubscription(stripe, subscription, eventCreated) {
  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for deleted subscription', subscription.id, '- skipping.');
    return;
  }
  const row = await syncStripeEntitlement({ did, subscription, active: false, tier: null, eventCreated });
  console.log(row
    ? `✅ Supporter ${did} → Stripe inactive (subscription deleted)`
    : `ℹ️ Stripe event for ${did} older than the stored one: not applied`);
}

// Vercel: hand us the raw body so signature verification sees exact bytes.
// (CommonJS like every other handler here, so it loads in node as it is.)
module.exports.config = {
  api: {
    bodyParser: false,
  },
};
