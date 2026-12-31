/**
 * What the app allows without supporting it (D-42): how many active trackers
 * and how many custom boards. The numbers live here, on the server, so they can
 * be raised or taken away with no release of either app:
 *
 *   FREE_TRACKERS   how many active trackers (at least 1; unset: no limit)
 *   FREE_BOARDS     how many custom boards (0 or more; unset: no limit)
 *
 * The apps apply them (the web's utils/limits.js, TrackerKit's Limits.swift);
 * the server refuses no write. And there are none, whatever is set, while
 * support can't be paid for on the web: a limit nobody can lift is a wall.
 */

const { isStripeReady } = require('./stripe');

const whole = (v, least) => {
  const text = String(v ?? '').trim();
  return /^\d{1,5}$/.test(text) && Number(text) >= least ? Number(text) : null;
};

/** `{ trackers, boards }`, either null for no limit, or null for none at all. */
function freeLimits(env = process.env, { payable = isStripeReady() } = {}) {
  if (!payable) return null;
  const trackers = whole(env.FREE_TRACKERS, 1);
  const boards = whole(env.FREE_BOARDS, 0);
  return trackers === null && boards === null ? null : { trackers, boards };
}

module.exports = { freeLimits };
