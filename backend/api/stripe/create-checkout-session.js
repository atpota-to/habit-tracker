/**
 * Stripe Checkout Session — start a recurring supporter subscription.
 *
 * The frontend submits a form POST here (so the browser follows the 303 to
 * Stripe's hosted checkout) with a `plan` name ("monthly"/"yearly"), which we
 * map to a Stripe price id server-side, and the frontend session token in
 * `session_token` (a form POST can't set an Authorization header; a Bearer
 * header is taken too). The DID that will wear the badge is the session's,
 * never the body's: we stamp it into Stripe metadata so the webhook can
 * attribute the subscription back to the account. Only the two plans are
 * sold: the body can't name a price.
 *
 * Answers 303 to Stripe; 400 for an unknown plan; 401 with no or an invalid
 * session (503 when the session store failed: try again); 503 when Stripe
 * isn't set up here (the secret key and the webhook secret, without which a
 * payment would never become a badge).
 */

const config = require('../../lib/config');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getStripe, isStripeConfigured, priceIdForPlan } = require('../../lib/stripe');

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  const stripe = isStripeConfigured() ? getStripe() : null;
  if (!stripe) {
    return res.status(503).json({ error: 'Stripe is not configured on this backend.' });
  }

  try {
    const { plan, user_handle, session_token } = req.body || {};

    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith('Bearer ') ? authHeader.substring(7) : session_token;
    if (!token || typeof token !== 'string') {
      return res.status(401).json({ error: 'Missing session token' });
    }
    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      return res
        .status(validation.error ? 503 : 401)
        .json({ error: validation.error ? 'Session unavailable. Try again.' : 'Invalid or expired session' });
    }

    const priceId = typeof plan === 'string' ? priceIdForPlan(plan) : null;
    if (!priceId) {
      return res.status(400).json({ error: 'Unknown or missing plan.' });
    }

    // Metadata rides on both the session and the subscription so the webhook can
    // recover the DID from whichever object it receives. The handle is only a
    // label for whoever reads the Stripe dashboard; nothing is attributed by it.
    const metadata = {
      user_did: validation.userDid,
      user_handle: typeof user_handle === 'string' ? user_handle.slice(0, 253) : '',
      plan,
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
