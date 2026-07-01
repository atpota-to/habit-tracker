/**
 * Stripe Checkout Session — start a recurring supporter subscription.
 *
 * The frontend submits a form POST here (so the browser follows the 303 to
 * Stripe's hosted checkout). It sends a `plan` name ("monthly"/"yearly") which
 * we map to a Stripe price id server-side, plus the user's DID/handle which we
 * stamp into Stripe metadata so the webhook can attribute the subscription back
 * to the account. `price_id` is also accepted directly for flexibility.
 */

const config = require('../../lib/config');
const { getStripe, priceIdForPlan } = require('../../lib/stripe');

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  const stripe = getStripe();
  if (!stripe) {
    return res.status(503).json({ error: 'Stripe is not configured on this backend.' });
  }

  try {
    const { plan, price_id, user_did, user_handle } = req.body || {};

    const priceId = price_id || priceIdForPlan(plan);
    if (!priceId) {
      return res.status(400).json({ error: 'Unknown or missing plan / price_id.' });
    }

    // Metadata rides on both the session and the subscription so the webhook can
    // recover the DID from whichever object it receives.
    const metadata = {
      user_did: user_did || '',
      user_handle: user_handle || '',
      plan: plan || '',
      source: 'tracker-app',
    };

    const domain = config.frontendUrl;
    const session = await stripe.checkout.sessions.create({
      mode: 'subscription',
      billing_address_collection: 'auto',
      line_items: [{ price: priceId, quantity: 1 }],
      allow_promotion_codes: true,
      success_url: `${domain}/settings?support=success&session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${domain}/settings?support=cancelled`,
      metadata,
      subscription_data: { metadata },
    });

    res.redirect(303, session.url);
  } catch (error) {
    console.error('❌ Error creating checkout session:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
