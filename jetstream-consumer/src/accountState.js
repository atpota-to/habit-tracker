// accountState.js
// The last account event applied for each DID, so account events and the
// commits around them are applied in the order the account's host sent them,
// not the order they reach us.
//
// Events reach us out of order: two Jetstream hosts deliver every account
// event twice (one may lag the other by seconds), and a reconnect replays a
// few seconds. So:
//   * an account event is applied only when its `time` (the host's timestamp,
//     com.atproto.sync.subscribeRepos#account) is newer than the last one
//     applied for that DID. A late copy of an older deactivation, arriving
//     after the account came back, changes nothing;
//   * while the last event applied says the account is inactive (deleted,
//     taken down, suspended, deactivated), a create or update for it is a late
//     copy of a commit from before (an inactive account's host sends none) and
//     is not written (ingest.js), so a purged account's rows can't come back.
// An event without a usable `time` is applied in arrival order.
//
// Kept for accountStateTtlMs, at most accountStateMax DIDs (every account on
// the network sends these events, not only the ones this app indexes).

import { config } from './config.js';

/** The statuses whose rows are purged (desynchronized and throttled keep theirs). */
export const PURGE_STATUSES = new Set(['deleted', 'takendown', 'suspended', 'deactivated']);

// did -> { active, status, time, at, remembered }, oldest first.
const accounts = new Map();

function prune(now) {
  for (const [did, v] of accounts) {
    if (accounts.size <= config.accountStateMax && now - v.at < config.accountStateTtlMs) break;
    accounts.delete(did);
  }
}

function current(did, now = Date.now()) {
  const v = accounts.get(did);
  return v && now - v.at < config.accountStateTtlMs ? v : null;
}

/**
 * Note one account event. Returns false when it is not newer than the last
 * one applied for its DID (a copy, or an older event arriving late): the
 * caller then ignores it.
 */
export function noteAccount(account, now = Date.now()) {
  const did = account?.did;
  if (typeof did !== 'string') return false;
  const time = Date.parse(account.time);
  const had = current(did, now);
  if (had && Number.isFinite(time) && Number.isFinite(had.time) && time <= had.time) return false;
  accounts.delete(did);
  accounts.set(did, {
    active: account.active === true,
    status: account.active === false ? account.status ?? null : null,
    time: Number.isFinite(time) ? time : NaN,
    at: now,
    remembered: false,
  });
  if (accounts.size > config.accountStateMax) prune(now);
  return true;
}

/** The purge status the account last had, while it still has it; else null. */
export function inactiveStatus(did) {
  const v = current(did);
  return v && !v.active && PURGE_STATUSES.has(v.status) ? v.status : null;
}

/** True the first time it is called for the account's current inactive spell. */
export function markRemembered(did) {
  const v = current(did);
  if (!v || v.remembered) return false;
  v.remembered = true;
  return true;
}

/** For tests. */
export function _resetAccounts() {
  accounts.clear();
}
