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
 * A deleted account's subscription (docs/design/account-deletion.md §9.5): one
 * whose row has no account on it, or that has no row and names a DID we hold
 * nothing of (a Checkout page paid, or an event delivered, after the
 * deletion). Its account is never looked up again or written; it is cancelled,
 * and until that works its row is what /push/send tries again.
 *
 * The DID is carried through Stripe metadata from checkout, under a name of
 * our own (lib/stripe.js#DID_KEY), and recovered via resolveUserDid()'s
 * fallbacks. Another app's subscription on the same Stripe account names
 * nobody under it, and is skipped.
 */

const {
  getStripe,
  tierOf,
  stripeRow,
  knowsAccount,
  cancelUnowned,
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
const UNPAID_STATUSES = new Set(['incomplete', 'incomplete_expired']);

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

/**
 * A deleted account's: kept with nobody on it, and cancelled when it is live.
 * One whose row has our plan on it stays ours when the prices here change.
 */
async function endUnowned(subscription, { stored, deleted = false, tier, eventCreated }) {
  const ours = tier !== null || !!(stored && stored.tier);
  const active = !deleted && ours && ACTIVE_STATUSES.has(subscription.status);
  await syncStripeEntitlement({ did: null, subscription: { id: subscription.id }, active, tier, eventCreated });
  if (active) {
    // Whatever Stripe says now, the row stays live until it is cancelled.
    await cancelUnowned({ ids: [subscription.id] }).catch((e) => console.error('❌ [Stripe] cancel after a deletion:', e && e.message));
  }
  console.log(`ℹ️ Stripe event for the subscription of a deleted account (${active ? 'live: cancelling it' : 'over'})`);
}

async function syncSubscription(stripe, subscription, eventCreated) {
  const tier = tierOf(subscription);
  const stored = await stripeRow(subscription.id);
  if (stored && !stored.did) return endUnowned(subscription, { stored, tier, eventCreated });
  // A first payment that hasn't gone through was never support: a row for it
  // would read as support that ended, and lift the free limits for a month
  // (lib/supporters.js#supportEndedAt).
  if (!stored && UNPAID_STATUSES.has(subscription.status)) return;

  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.log('ℹ️ Stripe subscription', subscription.id, 'names no account of ours: skipped');
    return;
  }

  if (!stored && !(await knowsAccount(did))) {
    // Never one on another price: that is something else this Stripe account
    // sells, to someone this app has never met.
    if (tier === null) return console.log('ℹ️ Stripe event for another product, of an account that isn\'t here: skipped');
    return endUnowned(subscription, { tier, eventCreated });
  }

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
  const stored = await stripeRow(subscription.id);
  if (stored && !stored.did) return endUnowned(subscription, { stored, deleted: true, tier: null, eventCreated });

  const { did } = await resolveUserDid(stripe, subscription);
  if (!did) {
    console.log('ℹ️ Deleted Stripe subscription', subscription.id, 'names no account of ours: skipped');
    return;
  }
  // Over, of an account we hold nothing of: there is nothing to keep of it.
  if (!stored && !(await knowsAccount(did))) return;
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
