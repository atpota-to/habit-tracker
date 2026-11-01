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
// a restart replays the event and reads it back then. Each row the read-back
// enqueues holds the same event until it is written, so a read-back that gave
// up with rows still waiting (an outage longer than its attempts) is replayed
// too, and its inactive row is still there to find.
//
// Giving up. A read-back that fails every attempt (its PDS down for longer
// than they take) is tried again later: every readBackRecheckMs, at most
// readBackRecheckRounds more times, while the account is still active as far
// as this process knows (an account event since lets it go) and its inactive
// row is still there (backfill.js clears it). These later rounds hold no
// cursor of their own: a hold that long would make a restart replay that much
// of the whole network's firehose, so a restart forgets them and the row waits
// for the next activation or backfill.js. A row of theirs that replaces one
// still waiting (a live write of the account) keeps holding that one's event
// (db.js), so the live write is still replayed. A round is skipped, and
// counts, while rows of the round before still wait to be written: those
// hold the event that brought the account back, and a fresh read would only
// wait behind them.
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
const MAX_RETRYING = 1000;

// DIDs active again, to check: did -> { t, mark, round } (the event's
// time_us, held against the cursor, or null for a later round; the purge mark
// when it came back; 0, or which later round this is).
const comeBack = new Map();
const syncing = new Map(); // did -> its read-back in progress
// DIDs whose read-back gave up, to try again: did -> { mark, round, due,
// tallies } (the round to run, when, and the writes of the round before),
// oldest first.
const retrying = new Map();
let timer = null;

function letGo(did) {
  retrying.delete(did);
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

/**
 * Check the accounts active again against the purged list, and read back the
 * ones found. `now`: when it is, for the read-backs due to be tried again.
 */
export async function checkReactivated(now = Date.now()) {
  retryDue(now);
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
        if (w.round) logger.info('Read-back no longer needed: the inactive row is gone', { did: d, round: w.round });
        releaseCursor(w.t);
        continue;
      }
      const running = readBack(d, w, purgedAt.get(d))
        .then((res) => {
          if (res.outcome === 'failed') later(d, w, res.tallies);
        })
        .finally(() => {
          syncing.delete(d);
          releaseCursor(w.t);
        });
      syncing.set(d, running);
    }
  }
}

/** Is the account inactive again, or purged since it came back? */
const purgedAgain = (did, mark) => !!inactiveStatus(did) || purgedSince(did, mark);

/** A read-back gave up: try it again in readBackRecheckMs, at most readBackRecheckRounds more times. */
function later(did, { mark, round = 0 }, tallies, now = Date.now(), why = 'Read-back gave up; trying again later') {
  // Inactive again, or active again since: that event takes it from here.
  if (purgedAgain(did, mark) || comeBack.has(did)) return;
  const next = round + 1;
  if (next > config.readBackRecheckRounds) {
    logger.error('Account active again but its repo could not be read back; run `node src/backfill.js <did>`', { did, rounds: round });
    return;
  }
  retrying.delete(did);
  retrying.set(did, { mark, round: next, due: now + config.readBackRecheckMs, tallies });
  logger.warn(why, { did, round: next, of: config.readBackRecheckRounds, inMs: config.readBackRecheckMs });
  if (retrying.size > MAX_RETRYING) {
    const [old] = retrying.keys();
    retrying.delete(old);
    logger.error('Too many read-backs to try again: the oldest let go; run `node src/backfill.js <did>`', { did: old, max: MAX_RETRYING });
  }
}

/** Put the read-backs due to be tried again back on the accounts to check. */
function retryDue(now) {
  const due = [...retrying].filter(([, r]) => r.due <= now); // at most MAX_RETRYING
  for (const [did, r] of due) {
    retrying.delete(did);
    if (purgedAgain(did, r.mark) || comeBack.has(did) || syncing.has(did)) continue;
    if (r.tallies.some((x) => x.waiting > 0)) {
      // The round before still has rows waiting: they hold the event that
      // brought the account back. This round is skipped, and counts.
      later(did, r, r.tallies, now, 'Read-back rows still waiting to be written; trying again later');
      continue;
    }
    comeBack.set(did, { t: null, mark: r.mark, round: r.round });
  }
}

/** Read the account's repo back. Returns { outcome: 'done' | 'stopped' | 'failed', tallies }. */
async function readBack(did, { mark, t, round = 0 }, purgedAt) {
  const tallies = [];
  const which = round ? { round } : {};
  for (let attempt = 1; attempt <= ATTEMPTS; attempt++) {
    if (purgedAgain(did, mark)) {
      logger.info('Account inactive again: read-back stopped', { did });
      return { outcome: 'stopped', tallies };
    }
    try {
      const tally = newTally();
      tallies.push(tally);
      const { listed, failed } = await syncRepo(did, {
        requireRev: true,
        since: mark,
        restore: { purgedAt },
        tally,
        t,
        onCollection: (_c, _n, end) => (end ? flush() : undefined),
      });
      if (failed.length && !purgedAgain(did, mark)) throw new Error(`collections not read: ${failed.join(', ')}`);
      const written = !purgedAgain(did, mark) && (await whenWritten(tally));
      if (purgedAgain(did, mark)) {
        logger.info('Account inactive again: read-back stopped', { did });
        return { outcome: 'stopped', tallies };
      }
      if (!written) throw new Error(`rows not written (${tally.waiting} waiting, ${tally.lost} lost)`);
      // Only the row as we read it: a purge written meanwhile left its own.
      const { error } = await deleteMatch(INACTIVE, { did, purged_at: purgedAt });
      if (error) throw new Error(`inactive row not cleared: ${error.message || error.code || 'failed'}`);
      logger.info('Account active again: repo read back', { did, records: listed, ...which });
      return { outcome: 'done', tallies };
    } catch (err) {
      logger.warn('Read-back failed', { did, attempt, ...which, err: String(err?.message || err) });
      if (attempt < ATTEMPTS) await new Promise((r) => setTimeout(r, config.readBackRetryMs * attempt));
    }
  }
  return { outcome: 'failed', tallies };
}

/** For tests: wait for every read-back in progress. */
export async function _readBacksDone() {
  while (syncing.size) await Promise.all([...syncing.values()]);
}

/** For tests. */
export function _resetAccountsQueue() {
  for (const d of [...comeBack.keys()]) letGo(d);
  retrying.clear();
}

/** For tests: the read-backs waiting to be tried again, did -> round. */
export function _retrying() {
  return new Map([...retrying].map(([did, r]) => [did, r.round]));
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
