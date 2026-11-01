/**
 * Stripe Billing Portal — let an existing supporter manage/cancel their support.
 *
 * POST with the frontend session token (Bearer, or a form field). Resolves
 * token → DID, looks up the stored Stripe customer id for that DID, and
 * 303-redirects to the hosted billing portal. The frontend submits this as a
 * form POST so the browser follows the redirect; every other answer to a form
 * POST is a 303 back to the app's Settings with what went wrong
 * (lib/stripe#supportResponder), and a Bearer caller gets JSON instead. It
 * goes out within 25 s (lib/stripe#answerInTime) even when Stripe or Supabase
 * hangs: then it is `unavailable`.
 */

const config = require('../../lib/config');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { answerInTime, getStripe, getSupporter, supportResponder, SUPPORTER_READ_FAILED } = require('../../lib/stripe');

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  const answer = supportResponder(req, res, { frontendUrl: config.frontendUrl, from: 'manage' });
  const { fail } = answer;

  const stripe = getStripe();
  if (!stripe) {
    return fail(503, 'unavailable', 'Stripe is not configured on this backend.');
  }

  await answerInTime(answer, () => portal(req, stripe, answer));
};

async function portal(req, stripe, answer) {
  const { fail } = answer;
  try {
    // Accept the token from the Authorization header or a form field (form POSTs
    // can't set headers, so the frontend passes it in the body).
    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith('Bearer ')
      ? authHeader.substring(7)
      : (req.body && req.body.session_token);
    if (!token) {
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

    let row;
    try {
      row = await getSupporter(validation.userDid);
    } catch (error) {
      // Couldn't read the row: say so, never "no customer on file".
      if (error && error.code === SUPPORTER_READ_FAILED) {
        return fail(503, 'unavailable', 'Supporter status unavailable. Try again.');
      }
      throw error;
    }
    if (!row || !row.stripe_customer) {
      return fail(404, 'not_found', 'No Stripe customer on file for this account.');
    }

    const portalSession = await stripe.billingPortal.sessions.create({
      customer: row.stripe_customer,
      return_url: `${config.frontendUrl}/settings`,
    });

    answer.go(portalSession.url);
  } catch (error) {
    console.error('❌ Error creating portal session:', error);
    fail(500, 'failed', error.message);
  }
}
