/**
 * Stripe Checkout Session — start a recurring supporter subscription.
 *
 * The frontend submits a form POST here (so the browser follows the 303 to
 * Stripe's hosted checkout) with its frontend session token (a form field,
 * since a form POST can't set an Authorization header; a Bearer header works
 * too) and a `plan` name ("monthly"/"yearly"). The account is the session's,
 * never a DID the client sends: anyone could otherwise attach a subscription to
 * any DID's supporter row. The plan maps to its Stripe price id server-side,
 * and no price id is taken from the client, so only our own plans can be
 * bought here. The DID (and the handle, a display hint) are stamped into Stripe
 * metadata so the webhook can attribute the subscription back to the account.
 */

const config = require('../../lib/config');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getStripe, priceIdForPlan, PLAN_ENV } = require('../../lib/stripe');

// A handle is only shown, never used to find the account (the row is keyed by
// the session's DID), so it is kept when it reads as one and dropped otherwise.
const HANDLE_RE = /^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]([a-z0-9-]{0,61}[a-z0-9])?$/;
function cleanHandle(value) {
  const handle = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return handle.length <= 253 && HANDLE_RE.test(handle) ? handle : '';
}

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

    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith('Bearer ')
      ? authHeader.substring(7)
      : body.session_token;
    if (typeof token !== 'string' || !token) {
      return res.status(401).json({ error: 'Missing session token' });
    }
    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      // Couldn't ask is not "signed out".
      if (validation.error) {
        return res.status(503).json({ error: 'Session validation temporarily unavailable, please retry' });
      }
      return res.status(401).json({ error: 'Invalid or expired session' });
    }

    const plan = typeof body.plan === 'string' && Object.prototype.hasOwnProperty.call(PLAN_ENV, body.plan)
      ? body.plan
      : null;
    const priceId = plan ? priceIdForPlan(plan) : null;
    if (!priceId) {
      return res.status(400).json({ error: 'Unknown or missing plan.' });
    }

    // Metadata rides on both the session and the subscription so the webhook can
    // recover the DID from whichever object it receives.
    const metadata = {
      user_did: validation.userDid,
      user_handle: cleanHandle(body.user_handle),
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
