/**
 * Stripe Checkout Session — start a recurring supporter subscription.
 *
 * The frontend submits a form POST here (so the browser follows the 303 to
 * Stripe's hosted checkout) with its session token, as the billing portal's
 * (create-portal-session.js): the `session_token` form field, or an
 * `Authorization: Bearer` header. The subscription is for the session's DID,
 * stamped into Stripe metadata so the webhook can attribute it back to the
 * account; nothing in the body names the account (a `user_did` or
 * `user_handle` there is ignored), so no one can start a subscription in
 * someone else's name. The body's `plan` ("monthly" | "yearly") is mapped to
 * a Stripe price id server-side; a price id is never taken from the body.
 *
 *   303 → Stripe Checkout
 *   400 unknown or missing plan
 *   401 no session token, or not a live session
 *   503 Stripe not configured, or the session couldn't be checked
 */

const config = require('../../lib/config');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { DID_KEY, getStripe, priceIdForPlan } = require('../../lib/stripe');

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
    const body = req.body || {};

    // The token from the Authorization header or the form field (a form POST
    // can't set headers, so the frontend passes it in the body).
    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith('Bearer ')
      ? authHeader.substring(7)
      : body.session_token;
    if (!token || typeof token !== 'string') {
      return res.status(401).json({ error: 'Missing session token' });
    }
    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      return res.status(validation.error ? 503 : 401).json({ error: 'Invalid or expired session' });
    }

    const plan = typeof body.plan === 'string' ? body.plan : '';
    const priceId = priceIdForPlan(plan);
    if (!priceId) {
      return res.status(400).json({ error: 'Unknown or missing plan.' });
    }

    // Metadata rides on both the session and the subscription so the webhook can
    // recover the DID from whichever object it receives.
    const metadata = {
      [DID_KEY]: validation.userDid,
      plan,
      source: 'tracker-app',
    };

    // Stripe's least is 30 minutes: an open payment page doesn't outlive an
    // account's deletion by a day (docs/design/account-deletion.md §9.5).
    const expiresAt = Math.floor(Date.now() / 1000) + 31 * 60;
    const domain = config.frontendUrl;
    const session = await stripe.checkout.sessions.create({
      mode: 'subscription',
      billing_address_collection: 'auto',
      line_items: [{ price: priceId, quantity: 1 }],
      allow_promotion_codes: true,
      // Tax where the account is registered to collect it (Stripe's Tax
      // settings), which is nowhere until it says so.
      automatic_tax: { enabled: true },
      success_url: `${domain}/settings?support=success&session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${domain}/settings?support=cancelled`,
      expires_at: expiresAt,
      metadata,
      subscription_data: { metadata },
    });

    res.redirect(303, session.url);
  } catch (error) {
    console.error('❌ Error creating checkout session:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
