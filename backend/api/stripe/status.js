/**
 * Supporter status for the signed-in user.
 *
 * GET with the frontend session token (Bearer). Resolves the token → DID (same
 * store the OAuth session endpoint uses), then returns that DID's support
 * through any provider (Stripe, the App Store, Patreon). Shape:
 *   { success, authenticated, stripeConfigured, appStoreConfigured,
 *     supporter: { active, tier, source, sources } | null }
 * `source` and `tier` are those of the active entitlement changed last, and
 * `sources` lists every provider active now ('apple', 'patreon', 'stripe'), so
 * a client can tell where the support can be changed; with none active,
 * `active` is false and `sources` is empty. The two `…Configured` flags say
 * whether this backend can sell through Stripe and take App Store purchases.
 *
 * `supporter: null` with success:true means "not a supporter", so it is only
 * ever sent for a read that actually answered. When the status can't be read
 * (lib/stripe#getSupporter throws), this answers 503 success:false, which the
 * client reads as unknown and keeps what it knew.
 * Never exposes Stripe or App Store ids to the client, just the badge-relevant bits.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getSupporter, isStripeConfigured, SUPPORTER_READ_FAILED } = require('../../lib/stripe');
const { appStoreConfig, isAppStoreConfigured } = require('../../lib/appstore');

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'GET') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'Missing authorization' });
    }
    const token = authHeader.substring(7);
    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      const code = validation.error ? 503 : 401;
      return res.status(code).json({ success: false, authenticated: false });
    }

    let row;
    try {
      row = await getSupporter(validation.userDid);
    } catch (error) {
      if (error && error.code === SUPPORTER_READ_FAILED) {
        return res.status(503).json({ success: false, authenticated: true, error: 'Supporter status unavailable' });
      }
      throw error;
    }
    const supporter = row
      ? { active: row.active === true, tier: row.tier || null, source: row.source, sources: row.sources || [] }
      : null;

    res.json({
      success: true,
      authenticated: true,
      stripeConfigured: isStripeConfigured(),
      appStoreConfigured: isAppStoreConfigured(appStoreConfig()),
      supporter,
    });
  } catch (error) {
    console.error('❌ [Supporter status] Error:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
