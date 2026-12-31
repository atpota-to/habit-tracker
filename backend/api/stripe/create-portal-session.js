/**
 * Stripe Billing Portal — let an existing supporter manage/cancel their support.
 *
 * POST with the frontend session token (Bearer). Resolves token → DID, looks up
 * the stored Stripe customer id for that DID (the newest Stripe entitlement's,
 * kept after the plan ends, so a lapsed supporter still reaches the portal),
 * and 303-redirects to the hosted billing portal. 404 when the DID has none
 * (never a Stripe supporter, or one through the App Store or Patreon only).
 * The frontend submits this as a form POST so the browser follows the redirect.
 */

const config = require('../../lib/config');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getStripe, getSupporter, SUPPORTER_READ_FAILED } = require('../../lib/stripe');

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
    // Accept the token from the Authorization header or a form field (form POSTs
    // can't set headers, so the frontend passes it in the body).
    const authHeader = req.headers.authorization;
    const token = authHeader && authHeader.startsWith('Bearer ')
      ? authHeader.substring(7)
      : (req.body && req.body.session_token);
    if (!token) {
      return res.status(401).json({ error: 'Missing session token' });
    }

    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      return res.status(401).json({ error: 'Invalid or expired session' });
    }

    let row;
    try {
      row = await getSupporter(validation.userDid);
    } catch (error) {
      // Couldn't read the row: say so, never "no customer on file".
      if (error && error.code === SUPPORTER_READ_FAILED) {
        return res.status(503).json({ error: 'Supporter status unavailable. Try again.' });
      }
      throw error;
    }
    if (!row || !row.stripe_customer) {
      return res.status(404).json({ error: 'No Stripe customer on file for this account.' });
    }

    const portalSession = await stripe.billingPortal.sessions.create({
      customer: row.stripe_customer,
      return_url: `${config.frontendUrl}/settings`,
      // The account's default portal may be another app's.
      ...(process.env.STRIPE_PORTAL_CONFIGURATION ? { configuration: process.env.STRIPE_PORTAL_CONFIGURATION } : {}),
    });

    res.redirect(303, portalSession.url);
  } catch (error) {
    console.error('❌ Error creating portal session:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
