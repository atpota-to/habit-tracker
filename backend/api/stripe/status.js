/**
 * Supporter status for the signed-in user, across every provider (Stripe, the
 * App Store, Patreon; sql/027's entitlements, lib/supporters.js's union rule),
 * and the ways to have all of it without paying: given by hand, an active paid
 * membership of Anisota (sql/037), or earned by inviting friends (sql/042).
 *
 * GET with the frontend session token (Bearer). Resolves the token → DID (same
 * store the OAuth session endpoint uses), then answers:
 *   200 { success, authenticated, stripeConfigured, appStoreConfigured,
 *         supporter: { active, tier, source, sources, endedAt } | null,
 *         admin: boolean,
 *         limits: { trackers, boards } | null,
 *         groups: { free, supporters } | null,
 *         prices: { monthly, yearly } | null,
 *         invites: { steps, days, joined, counted, given, until, waiting, granted, friends } | null,
 *         billing: [{ provider, renews, until }] }
 * `stripeConfigured` is whether someone can pay here and have it count.
 * `limits` is what the app allows without supporting it (lib/limits.js), the
 * same for everyone: the app lifts it for a supporter, and for 30 days after
 * `endedAt`, when support that has ended did.
 * `groups` is how many groups one may have on the app's own group host without
 * and with support (lib/group-room.js, D-73), null where there is no host.
 * `prices` is what the plans cost at Stripe now (lib/stripe.js#planPrices): the
 * plans that have a price id here, each `{ amount, currency, interval, count,
 * taxIncluded }`, or null for one Stripe didn't answer for or that can't be
 * said in a few words; the whole null where Stripe can't take a payment. Never
 * a price id. The Support sheet words it; with none it says that Checkout
 * shows the price. Reading it never fails or holds up this answer for long.
 * `source` and `tier` are the most recently updated active entitlement's (or,
 * with none active, the latest one's), one that is paid for before one that
 * isn't; `sources` lists every provider that is active now ('apple', 'patreon',
 * 'stripe', then 'anisota', 'grant', 'invites'), empty when none is.
 * `invites` is how the friends this account invited stand, and what they earn
 * (lib/invites.js): asking counts them and gives what is earned, so it is asked
 * beside the rows and they are read again when it gave something. Null when it
 * can't be said, and the apps then offer nothing for inviting.
 * `admin` is whether this account may change who has full access
 * (api/admin/access.js, which asks again for itself).
 * `billing` is what goes on, or may go on, billing them: every row not over, a
 * Sandbox purchase too (lib/supporters.js#billingOf), for the page that
 * deletes an account.
 * `supporter: null` with success:true means "not a supporter", so it is only
 * ever sent for rows the read actually answered. When they can't be read
 * (lib/stripe#getSupporter throws), this answers 503 success:false, which the
 * client reads as unknown and keeps what it knew.
 * Never exposes Stripe or App Store ids to the client — just the badge-relevant bits.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getSupporter, isStripeReady, planPrices, SUPPORTER_READ_FAILED } = require('../../lib/stripe');
const { isAppStoreConfigured } = require('../../lib/appstore');
const { freeLimits } = require('../../lib/limits');
const { readInvites } = require('../../lib/invites');
const { groupRule } = require('../../lib/group-room');
const config = require('../../lib/config');

function groupOffer() {
  if (!config.groupHostUrl) return null;
  const { free, supporters } = groupRule();
  return { free, supporters };
}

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

    // Asked beside the rows, and never the reason this fails.
    const pricesRead = planPrices().catch(() => null);
    const invitesRead = readInvites(validation.userDid).catch(() => null);
    let row;
    let invites;
    try {
      [row, invites] = await Promise.all([getSupporter(validation.userDid), invitesRead]);
      // Just given: the rows read beside it are from before.
      if (invites && invites.granted) row = await getSupporter(validation.userDid);
    } catch (error) {
      if (error && error.code === SUPPORTER_READ_FAILED) {
        return res.status(503).json({ success: false, authenticated: true, error: 'Supporter status unavailable' });
      }
      throw error;
    }
    const supporter = row
      ? { active: !!row.active, tier: row.tier || null, source: row.source || 'stripe', sources: row.sources || [], endedAt: row.endedAt || null }
      : null;

    res.json({
      success: true,
      authenticated: true,
      stripeConfigured: isStripeReady(),
      appStoreConfigured: isAppStoreConfigured(),
      supporter,
      admin: !!(row && row.admin),
      limits: freeLimits(),
      groups: groupOffer(),
      prices: await pricesRead,
      invites,
      billing: row ? row.billing || [] : [],
    });
  } catch (error) {
    console.error('❌ [Supporter status] Error:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
