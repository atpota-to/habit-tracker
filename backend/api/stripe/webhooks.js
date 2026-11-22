/**
 * Stripe webhooks — keep supporter status in sync with the subscription.
 *
 * Verifies the Stripe signature over the RAW request body, then writes the
 * subscription as a supporter entitlement (lib/stripe.js#syncStripeEntitlement:
 * one private row per Stripe subscription in trackerapp_supporter_entitlements,
 * sql/025, beside any App Store row the same DID has):
 *   - subscription active  → state 'active', tier from the price
 *   - subscription lapsed/cancelled/deleted → state 'inactive'
 * Only that subscription's row changes, so cancelling a Stripe plan never
 * clears support bought through the App Store. Each write carries the event's
 * `created`: Stripe retries events and doesn't deliver them in order, and an
 * event older than the one stored is not applied.
 *
 * A write that fails answers 500, never 200: Stripe sends an event again only
 * when it didn't get a 2xx, so a 200 over a failed write loses the event.
 *
 * The DID is carried through Stripe metadata from checkout (see
 * create-checkout-session.js) and recovered via resolveUserDid() fallbacks.
 */

const {
  getStripe,
  planForPriceId,
  syncStripeEntitlement,
  resolveUserDid,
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

  let event;
  try {
    const rawBody = await getRawBody(req);
    const signature = req.headers['stripe-signature'];
    const endpointSecret = process.env.STRIPE_WEBHOOK_SECRET;
    if (endpointSecret) {
      event = stripe.webhooks.constructEvent(rawBody, signature, endpointSecret);
    } else {
      console.warn('⚠️ STRIPE_WEBHOOK_SECRET not set — skipping signature verification.');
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
    // 200 anyway would drop the event; return 500 so Stripe retries. A failed
    // entitlement write (SUPPORTER_WRITE_FAILED) lands here too.
    res.status(500).json({ success: false, error: error.message });
  }
};

async function syncSubscription(stripe, subscription, eventCreated) {
  if (!subscription || !subscription.id) {
    console.warn('⚠️ Subscription event without a subscription id - skipping.');
    return;
  }
  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for subscription', subscription.id, '- skipping.');
    return;
  }

  const priceId = subscription.items?.data?.[0]?.price?.id;
  const tier = planForPriceId(priceId);
  const active = ACTIVE_STATUSES.has(subscription.status);

  // Throws when the row couldn't be written (the handler answers 500).
  const row = await syncStripeEntitlement({ did, subscription, active, tier, eventCreated });
  if (!row) {
    console.log(`📋 Supporter ${did}: an older event for ${subscription.id}, not applied`);
    return;
  }
  console.log(`✅ Supporter ${did} → ${active ? 'active' : 'inactive'} (${tier || 'unknown tier'})`);
}

async function deactivateSubscription(stripe, subscription, eventCreated) {
  if (!subscription || !subscription.id) {
    console.warn('⚠️ Subscription event without a subscription id - skipping.');
    return;
  }
  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for deleted subscription', subscription.id, '- skipping.');
    return;
  }
  // The tier is left as it was (a null never clears it). Throws when the row
  // couldn't be written (the handler answers 500).
  const row = await syncStripeEntitlement({ did, subscription, active: false, tier: null, eventCreated });
  if (!row) {
    console.log(`📋 Supporter ${did}: an older event for ${subscription.id}, not applied`);
    return;
  }
  console.log(`✅ Supporter ${did} → inactive (subscription deleted)`);
}
