/**
 * Stripe webhooks — keep supporter status in sync with the subscription.
 *
 * Verifies the Stripe signature over the RAW request body, then upserts the
 * supporter's row in trackerapp_supporters:
 *   - subscription active  → status 'active', tier from the price
 *   - subscription lapsed/cancelled/deleted → status 'inactive'
 *
 * The DID is carried through Stripe metadata from checkout (see
 * create-checkout-session.js) and recovered via resolveUserDid() fallbacks.
 */

const {
  getStripe,
  planForPriceId,
  upsertSupporter,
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
        await syncSubscription(stripe, event.data.object);
        break;
      case 'customer.subscription.deleted':
        await deactivateSubscription(stripe, event.data.object);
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

async function syncSubscription(stripe, subscription) {
  const { did, handle } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for subscription', subscription.id, '- skipping.');
    return;
  }

  const priceId = subscription.items?.data?.[0]?.price?.id;
  const tier = planForPriceId(priceId);
  const active = ACTIVE_STATUSES.has(subscription.status);

  await upsertSupporter(did, {
    handle: handle || undefined,
    status: active ? 'active' : 'inactive',
    tier: tier || undefined,
    source: 'stripe',
    stripe_customer: subscription.customer || undefined,
    stripe_subscription: subscription.id || undefined,
  });

  console.log(`✅ Supporter ${did} → ${active ? 'active' : 'inactive'} (${tier || 'unknown tier'})`);
}

async function deactivateSubscription(stripe, subscription) {
  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.warn('⚠️ No user_did for deleted subscription', subscription.id, '- skipping.');
    return;
  }
  await upsertSupporter(did, {
    status: 'inactive',
    stripe_customer: subscription.customer || undefined,
    stripe_subscription: subscription.id || undefined,
  });
  console.log(`✅ Supporter ${did} → inactive (subscription deleted)`);
}
