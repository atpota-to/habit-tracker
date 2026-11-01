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
 *
 * One account, one paying subscription: an account whose row tracks an
 * active Stripe subscription is refused a second one (the app may not know it
 * pays: its status read can fail, or the webhook land late) unless Stripe
 * says that subscription has ended (a row left stale), and a checkout
 * for an account Stripe already knows reuses that customer, so Manage reaches
 * every subscription it has. A row that can't be read refuses checkout too.
 *
 * Every answer to a form POST is a 303: to Stripe, or back to the app's
 * Settings with what went wrong (lib/stripe#supportResponder); a Bearer caller
 * gets JSON instead.
 */

const config = require('../../lib/config');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const {
  getStripe,
  getSupporter,
  priceIdForPlan,
  subscriptionStillPaying,
  supportResponder,
  PLAN_ENV,
  SUPPORTER_READ_FAILED,
} = require('../../lib/stripe');

// A handle is only shown, never used to find the account (the row is keyed by
// the session's DID), so it is kept when it reads as one and dropped otherwise.
const HANDLE_RE = /^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]([a-z0-9-]{0,61}[a-z0-9])?$/;
function cleanHandle(value) {
  const handle = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return handle.length <= 253 && HANDLE_RE.test(handle) ? handle : '';
}

// A Stripe error naming a customer it no longer has (deleted in the dashboard).
const isMissingCustomer = (error) =>
  !!error && error.code === 'resource_missing' && error.param === 'customer';

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  const body = req.body || {};
  const plan = typeof body.plan === 'string' && Object.prototype.hasOwnProperty.call(PLAN_ENV, body.plan)
    ? body.plan
    : null;
  const answer = supportResponder(req, res, { frontendUrl: config.frontendUrl, from: 'checkout' });
  const fail = (status, reason, error) => answer.fail(status, reason, error, { plan });

  const stripe = getStripe();
  if (!stripe) {
    return fail(503, 'unavailable', 'Stripe is not configured on this backend.');
  }

  try {
    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith('Bearer ')
      ? authHeader.substring(7)
      : body.session_token;
    if (typeof token !== 'string' || !token) {
      return fail(401, 'signed_out', 'Missing session token');
    }
    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      // Couldn't ask is not "signed out".
      if (validation.error) {
        return fail(503, 'unavailable', 'Session validation temporarily unavailable, please retry');
      }
      return fail(401, 'signed_out', 'Invalid or expired session');
    }

    const priceId = plan ? priceIdForPlan(plan) : null;
    if (!priceId) {
      return fail(400, 'failed', 'Unknown or missing plan.');
    }

    // What this account already has. Couldn't read it is not "nothing": a
    // checkout now could be this account's second subscription.
    let row;
    try {
      row = await getSupporter(validation.userDid);
    } catch (error) {
      if (error && error.code === SUPPORTER_READ_FAILED) {
        return fail(503, 'unavailable', 'Supporter status unavailable. Try again.');
      }
      throw error;
    }
    // The row's word, checked with Stripe: a row left active on a
    // subscription Stripe has ended must not refuse checkout for good. When
    // Stripe can't be asked, the row is trusted.
    if (row && row.status === 'active' && row.stripe_subscription) {
      if ((await subscriptionStillPaying(stripe, row.stripe_subscription)) !== false) {
        return answer.already('This account already has an active supporter subscription.');
      }
      console.warn(`⚠️ ${validation.userDid}'s row tracks ${row.stripe_subscription}, which Stripe says has ended; checkout goes on.`);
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
    const params = {
      mode: 'subscription',
      billing_address_collection: 'auto',
      line_items: [{ price: priceId, quantity: 1 }],
      allow_promotion_codes: true,
      success_url: `${domain}/settings?support=success&session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${domain}/settings?support=cancelled`,
      metadata,
      subscription_data: { metadata },
    };
    let session;
    if (row && row.stripe_customer) {
      try {
        session = await stripe.checkout.sessions.create({ ...params, customer: row.stripe_customer });
      } catch (error) {
        // A customer deleted in Stripe: start fresh, as for a new account.
        if (!isMissingCustomer(error)) throw error;
        console.warn(`⚠️ Stripe no longer has customer ${row.stripe_customer}; checking out as a new customer.`);
      }
    }
    if (!session) session = await stripe.checkout.sessions.create(params);

    res.redirect(303, session.url);
  } catch (error) {
    console.error('❌ Error creating checkout session:', error);
    fail(500, 'failed', error.message);
  }
};
