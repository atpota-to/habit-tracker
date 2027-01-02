/**
 * Supporter status earned by inviting friends (D-73; docs/SUPPORTERS.md "Earned
 * by inviting friends"; sql/041_invite_rewards.sql has who counts).
 *
 * The numbers live here, on the server, so they can change with no release of
 * either app: the apps say whatever the status answers.
 *
 *   STEPS  so many friends, so many months. Each once, the highest reached.
 *   DAYS   how many different days a friend logs by hand before they count.
 *
 * The one read both counts and gives (trackerapp_invites), asked with the
 * supporter status (api/stripe/status.js): what is earned begins when the
 * person next opens the app, and no clock has to run here. It never fails the
 * status: with no answer (a database without sql/041 among them) the apps are
 * told nothing about it, and so offer nothing.
 */

const STEPS = Object.freeze([Object.freeze({ friends: 3, months: 3 }), Object.freeze({ friends: 10, months: 12 })]);
const DAYS = 3;
const STATES = ['counted', 'started', 'before'];
// PostgREST's for a function it doesn't know, and Postgres's own.
const NO_SUCH_FUNCTION = ['PGRST202', '42883'];

const count = (v) => (Number.isInteger(v) && v > 0 ? v : 0);

/** The database's answer as the apps get it, or null for one that isn't an answer. */
function invitesOf(data) {
  if (!data || typeof data !== 'object' || !Number.isInteger(data.counted)) return null;
  return {
    steps: STEPS.map((s) => ({ ...s })),
    days: DAYS,
    joined: count(data.joined),
    counted: count(data.counted),
    given: count(data.given) || null,
    until: data.until ? new Date(data.until).toISOString() : null,
    waiting: count(data.waiting) || null,
    granted: data.granted === true,
    friends: (Array.isArray(data.friends) ? data.friends : []).filter((f) => f && typeof f.did === 'string' && STATES.includes(f.state)).map((f) => ({ did: f.did, state: f.state })),
  };
}

/** How this account's invites stand, giving what they have earned; null when it can't be said. */
async function readInvites(did, { getClient = null } = {}) {
  if (!did) return null;
  try {
    const supabase = (getClient || require('./supabase').getSupabaseClient)();
    if (!supabase) return null;
    const { data, error } = await supabase.rpc('trackerapp_invites', { p_did: did, p_steps: STEPS, p_days: DAYS });
    if (error) {
      if (!NO_SUCH_FUNCTION.includes(error.code)) console.error('⚠️ [Invites] Could not be counted:', error.message);
      return null;
    }
    return invitesOf(data);
  } catch (error) {
    console.error('⚠️ [Invites] Could not be counted:', error.message);
    return null;
  }
}

module.exports = { STEPS, DAYS, NO_SUCH_FUNCTION, invitesOf, readInvites };
