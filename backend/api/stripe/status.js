/**
 * Supporter status for the signed-in user.
 *
 * GET with the frontend session token (Bearer). Resolves the token → DID (same
 * store the OAuth session endpoint uses), then returns the supporter row. Shape:
 *   { success, authenticated, supporter: { active, tier, source } | null }
 * Never exposes Stripe ids to the client — just the badge-relevant bits.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getSupporter, isStripeConfigured } = require('../../lib/stripe');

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

    const row = await getSupporter(validation.userDid);
    const supporter = row
      ? { active: row.status === 'active', tier: row.tier || null, source: row.source || 'stripe' }
      : null;

    res.json({
      success: true,
      authenticated: true,
      stripeConfigured: isStripeConfigured(),
      supporter,
    });
  } catch (error) {
    console.error('❌ [Supporter status] Error:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
