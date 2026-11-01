// accounts.js
// Jetstream `account` events: an account deleted, taken down, suspended or
// deactivated emits no per-record deletes, so its rows would stay on every
// AppView surface (feeds, levels, replies, follower counts, notifications).
// On such an event the writer purges every row the account wrote
// (db.enqueuePurge, sql/025's trackerapp_purge_accounts), and the database
// remembers the purged accounts that can come back (every status but
// deleted). When one is active again, its repo is read back from its PDS
// (repo.syncRepo) and its inactive row is cleared once those rows are written.
//
// Order. Account events are applied in the order their host sent them
// (accountState.js): a late copy of an older event, from the second Jetstream
// host or a reconnect's replay, is ignored, so a stale deactivation can't
// purge an account that came back. A read-back stops, and leaves the inactive
// row, when the account is purged again while it reads; the row is cleared
// only as it was read (its purged_at), so a purge that lands meanwhile keeps
// its own.
//
// Restarts. An account active again holds its event against the saved cursor
// until it has been checked and, if it was purged, read back and written, so
// a restart replays the event and reads it back then.
//
// Every subscriber gets every account's events (wantedCollections doesn't
// filter them), so the active ones are checked in batches against the
// purged list, not one by one.

import { config } from './config.js';
import { logger } from './logger.js';
import { holdCursor, releaseCursor } from './cursor.js';
import { enqueuePurge, hasPendingPurge, selectIn, deleteMatch, flush, newTally, whenWritten, purgeMark, purgedSince } from './db.js';
import { PURGE_STATUSES, noteAccount, inactiveStatus } from './accountState.js';
import { syncRepo } from './repo.js';

export { PURGE_STATUSES };

const INACTIVE = 'trackerapp_inactive_accounts';
const CHECK_CHUNK = 50;
const MAX_WAITING = 20000;
const ATTEMPTS = 3;

// DIDs active again, to check: did -> { t, mark } (the event's time_us, held
// against the cursor, and the purge mark when it came back).
const comeBack = new Map();
const syncing = new Map(); // did -> its read-back in progress
let timer = null;

function letGo(did) {
  const w = comeBack.get(did);
  if (!w) return;
  comeBack.delete(did);
  releaseCursor(w.t);
}

/** Route one account event. `t` is its time_us (held until the purge is written). */
export function onAccount(account, t = null) {
  const did = account?.did;
  if (typeof did !== 'string' || !did.startsWith('did:')) return;
  if (!noteAccount(account)) {
    logger.debug('Account event older than the last one applied: ignored', { did, time: account.time });
    return;
  }
  if (account.active === false) {
    if (PURGE_STATUSES.has(account.status)) {
      letGo(did);
      enqueuePurge({ did, status: account.status, t });
      logger.debug('Account inactive: purge queued', { did, status: account.status });
    }
    return;
  }
  if (account.active === true) {
    letGo(did);
    holdCursor(t);
    comeBack.set(did, { t, mark: purgeMark() });
    // Bounded: while the check can't run, the oldest are let go.
    if (comeBack.size > MAX_WAITING) letGo(comeBack.keys().next().value);
  }
}

/** Check the accounts active again against the purged list, and read back the ones found. */
export async function checkReactivated() {
  if (!comeBack.size) return;
  // A purge not yet written would land after a read-back: wait for it.
  const ready = [...comeBack.keys()].filter((d) => !hasPendingPurge(d) && !syncing.has(d));
  for (let i = 0; i < ready.length; i += CHECK_CHUNK) {
    const part = ready.slice(i, i + CHECK_CHUNK);
    const { data, error } = await selectIn(INACTIVE, 'did', part, 'did,purged_at');
    if (error) {
      logger.debug('Reactivation check failed; will ask again', { err: error.message });
      return;
    }
    const purgedAt = new Map((data || []).map((row) => [row.did, row.purged_at]));
    for (const d of part) {
      const w = comeBack.get(d);
      // Inactive again while we asked, or another check started its read-back.
      if (!w || syncing.has(d)) continue;
      comeBack.delete(d);
      if (!purgedAt.has(d)) {
        releaseCursor(w.t);
        continue;
      }
      const running = readBack(d, w, purgedAt.get(d)).finally(() => {
        syncing.delete(d);
        releaseCursor(w.t);
      });
      syncing.set(d, running);
    }
  }
}

/** Is the account inactive again, or purged since it came back? */
const purgedAgain = (did, mark) => !!inactiveStatus(did) || purgedSince(did, mark);

async function readBack(did, { mark }, purgedAt) {
  for (let attempt = 1; attempt <= ATTEMPTS; attempt++) {
    if (purgedAgain(did, mark)) {
      logger.info('Account inactive again: read-back stopped', { did });
      return;
    }
    try {
      const tally = newTally();
      const { listed, failed } = await syncRepo(did, {
        requireRev: true,
        since: mark,
        restore: { purgedAt },
        tally,
        onCollection: (_c, _n, end) => (end ? flush() : undefined),
      });
      if (failed.length && !purgedAgain(did, mark)) throw new Error(`collections not read: ${failed.join(', ')}`);
      const written = !purgedAgain(did, mark) && (await whenWritten(tally));
      if (purgedAgain(did, mark)) {
        logger.info('Account inactive again: read-back stopped', { did });
        return;
      }
      if (!written) throw new Error(`rows not written (${tally.waiting} waiting, ${tally.lost} lost)`);
      // Only the row as we read it: a purge written meanwhile left its own.
      const { error } = await deleteMatch(INACTIVE, { did, purged_at: purgedAt });
      if (error) throw new Error(`inactive row not cleared: ${error.message || error.code || 'failed'}`);
      logger.info('Account active again: repo read back', { did, records: listed });
      return;
    } catch (err) {
      logger.warn('Read-back failed', { did, attempt, err: String(err?.message || err) });
      if (attempt < ATTEMPTS) await new Promise((r) => setTimeout(r, config.readBackRetryMs * attempt));
    }
  }
  logger.error('Account active again but its repo could not be read back; run `node src/backfill.js <did>`', { did });
}

/** For tests: wait for every read-back in progress. */
export async function _readBacksDone() {
  while (syncing.size) await Promise.all([...syncing.values()]);
}

/** For tests. */
export function _resetAccountsQueue() {
  for (const d of [...comeBack.keys()]) letGo(d);
}

export function startAccounts() {
  if (timer) return;
  timer = setInterval(() => {
    checkReactivated().catch((err) => logger.warn('Reactivation check threw', { err: String(err) }));
  }, config.reactivationCheckMs);
  if (timer.unref) timer.unref();
}

export function stopAccounts() {
  if (timer) clearInterval(timer);
  timer = null;
}
