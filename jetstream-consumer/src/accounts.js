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
// At once. At most readBackConcurrency read-backs run at a time (each lists
// every collection of a repo, and accounts that failed together, after a big
// host's outage, come due together). The rest wait their turn on the list of
// accounts to check, still holding their event; one already found on the
// purged list isn't asked about again while it waits. A PDS picks its own
// listing cursors, so one attempt lists for at most readBackAttemptMs and a
// cursor seen before ends a listing (repo.js): a PDS that pages forever holds
// a slot for an attempt's time, not for good.
//
// The sweep. A restart forgets the later rounds, and an activation the
// firehose never delivered (a gap past the cursor's rewind) is never seen, so
// a minute after start and every inactiveSweepMs after, the remembered
// deactivated accounts are asked about at their own PDS
// (com.atproto.sync.getRepoStatus: { did, active, status?, rev? }); one that
// answers active is read back as if its activation had just arrived, with no
// event to hold (a restart sweeps again). Only deactivated ones: an account
// deactivates and comes back at its own PDS, while a takedown or a suspension
// can be another service's (the PDS this was checked against never sets
// 'suspended'), and its PDS answering active wouldn't lift it; every purge
// keeps the remembered row's status the account's latest (db.js), so one
// deactivated and then taken down isn't swept. Bounded: at
// most inactiveSweepMax accounts a sweep (the next goes on from the last one
// asked, and wraps), readBackConcurrency asks at once; an account this
// process knows about already (an event since, a read-back waiting, running
// or to be tried again) isn't asked. Each sweep logs one line of counts.
//
// Every subscriber gets every account's events (wantedCollections doesn't
// filter them), so the active ones are checked in batches against the
// purged list, not one by one.

import { config } from './config.js';
import { logger } from './logger.js';
import { holdCursor, releaseCursor } from './cursor.js';
import { enqueuePurge, hasPendingPurge, selectIn, selectPage, deleteMatch, flush, newTally, whenWritten, purgeMark, purgedSince } from './db.js';
import { PURGE_STATUSES, noteAccount, inactiveStatus } from './accountState.js';
import { syncRepo, repoStatus } from './repo.js';

export { PURGE_STATUSES };

const INACTIVE = 'trackerapp_inactive_accounts';
const CHECK_CHUNK = 50;
const MAX_WAITING = 20000;
const ATTEMPTS = 3;
const MAX_RETRYING = 1000;
const SWEEP_FIRST_MS = 60 * 1000;
const SWEEP_STATUS = 'deactivated';

// DIDs active again, to check: did -> { t, mark, round, via, purgedAt } (the
// event's time_us, held against the cursor, or null for a later round or the
// sweep; the purge mark when it came back; 0, or which later round this is;
// 'sweep' when the sweep found it; its inactive row's purged_at once a check
// found it and it waits for a free slot).
const comeBack = new Map();
const syncing = new Map(); // did -> its read-back in progress
// DIDs whose read-back gave up, to try again: did -> { mark, round, due,
// tallies } (the round to run, when, and the writes of the round before),
// oldest first.
const retrying = new Map();
let timer = null;
let sweepFirst = null;
let sweepTimer = null;
let sweepAfter = null; // the last DID the last sweep asked about: the next goes on from there
let sweeping = null;

function letGo(did) {
  retrying.delete(did);
  const w = comeBack.get(did);
  if (!w) return;
  comeBack.delete(did);
  releaseCursor(w.t);
}

/** Past MAX_WAITING accounts to check, the oldest is let go (said, when it was found to need a read-back). */
function boundWaiting() {
  if (comeBack.size <= MAX_WAITING) return;
  const [did, w] = comeBack.entries().next().value;
  letGo(did);
  if (w.purgedAt != null) logger.error('Too many read-backs waiting: the oldest let go; run `node src/backfill.js <did>`', { did, max: MAX_WAITING });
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
    boundWaiting();
  }
}

/**
 * Check the accounts active again against the purged list, and read back the
 * ones found, at most readBackConcurrency at once. `now`: when it is, for the
 * read-backs due to be tried again.
 */
export async function checkReactivated(now = Date.now()) {
  retryDue(now);
  if (!comeBack.size) return;
  // A purge not yet written would land after a read-back: wait for it.
  const ready = [...comeBack.keys()].filter((d) => !hasPendingPurge(d) && !syncing.has(d));
  let waiting = 0;
  // Found at an earlier check, waiting for a free slot: their turn first.
  for (const d of ready) {
    const w = comeBack.get(d);
    if (w.purgedAt == null) continue;
    if (syncing.size >= config.readBackConcurrency) waiting++;
    else start(d, w, w.purgedAt);
  }
  const ask = ready.filter((d) => comeBack.has(d) && comeBack.get(d).purgedAt == null);
  for (let i = 0; i < ask.length; i += CHECK_CHUNK) {
    const part = ask.slice(i, i + CHECK_CHUNK);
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
      if (!purgedAt.has(d)) {
        comeBack.delete(d);
        if (w.round) logger.info('Read-back no longer needed: the inactive row is gone', { did: d, round: w.round });
        releaseCursor(w.t);
        continue;
      }
      if (syncing.size >= config.readBackConcurrency) {
        // At the limit: it waits its turn, still holding its event.
        w.purgedAt = purgedAt.get(d);
        waiting++;
        continue;
      }
      start(d, w, purgedAt.get(d));
    }
  }
  if (waiting) logger.debug('Read-backs at the limit: the rest wait their turn', { running: syncing.size, waiting, limit: config.readBackConcurrency });
}

/** Start the account's read-back (the check found its inactive row). */
function start(did, w, purgedAt) {
  comeBack.delete(did);
  const running = readBack(did, w, purgedAt)
    .then((res) => {
      if (res.outcome === 'failed') later(did, w, res.tallies);
    })
    .finally(() => {
      syncing.delete(did);
      releaseCursor(w.t);
    });
  syncing.set(did, running);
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
async function readBack(did, { mark, t, round = 0, via = null }, purgedAt) {
  const tallies = [];
  const which = { ...(round ? { round } : {}), ...(via ? { via } : {}) };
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
        deadline: Date.now() + config.readBackAttemptMs,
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

// ---- the sweep ---------------------------------------------------------------

/** Does this process know about the account already (an event since, a read-back waiting, running or to be tried again)? */
const knownHere = (did) => comeBack.has(did) || syncing.has(did) || retrying.has(did) || !!inactiveStatus(did) || hasPendingPurge(did);

/** Run `fn` over `items`, at most `limit` at once. */
async function pooled(items, limit, fn) {
  let next = 0;
  const worker = async () => {
    while (next < items.length) await fn(items[next++]);
  };
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
}

/**
 * Ask the remembered deactivated accounts' PDSes whether they are active, at
 * most `max` of them, and put the ones that are on the accounts to check (the
 * next check reads them back). One sweep at a time. Resolves the counts it
 * logs: { asked, active, inactive, unknown, skipped }, or { error }.
 */
export function sweepInactive({ max = config.inactiveSweepMax } = {}) {
  if (!sweeping) sweeping = runSweep(max).finally(() => (sweeping = null));
  return sweeping;
}

async function runSweep(max) {
  const page = (after) => selectPage(INACTIVE, 'did', { column: 'did', match: { status: SWEEP_STATUS }, after, limit: max });
  let from = sweepAfter;
  let { data, error } = await page(from);
  // The last sweep ended on the last row: start again from the first.
  if (!error && !data?.length && from != null) ({ data, error } = await page((from = null)));
  if (error) {
    const err = error.message || error.code || 'failed';
    logger.warn('Inactive accounts sweep: the remembered accounts did not load; trying at the next sweep', { err });
    return { error: err };
  }
  const rows = data || [];
  const dids = rows.map((r) => r.did).filter((d) => typeof d === 'string' && d.startsWith('did:'));
  // The next sweep goes on past the last row read, or from the start once a page comes back short.
  sweepAfter = rows.length >= max ? rows[rows.length - 1].did : null;
  const counts = { asked: 0, active: 0, inactive: 0, unknown: 0, skipped: 0 };
  await pooled(dids, config.readBackConcurrency, async (did) => {
    if (knownHere(did)) {
      counts.skipped++;
      return;
    }
    const mark = purgeMark();
    counts.asked++;
    const st = await repoStatus(did);
    if (st.active === true) {
      // An account event, or a purge, while we asked: that takes it from here.
      if (knownHere(did) || purgedSince(did, mark)) {
        counts.skipped++;
        return;
      }
      counts.active++;
      comeBack.set(did, { t: null, mark, round: 0, via: 'sweep' });
      boundWaiting();
      logger.info('Account active at its PDS: reading it back', { did, via: 'sweep' });
    } else if (st.active === false) {
      counts.inactive++;
      logger.debug('Account still not active at its PDS', { did, status: st.status });
    } else {
      counts.unknown++;
      logger.debug('Account status not known at its PDS', { did, why: st.unknown });
    }
  });
  logger.info('Inactive accounts swept', { ...counts, from: from ?? 'start', more: sweepAfter != null });
  return counts;
}

/** For tests: wait for every read-back in progress. */
export async function _readBacksDone() {
  while (syncing.size) await Promise.all([...syncing.values()]);
}

/** For tests. */
export function _resetAccountsQueue() {
  for (const d of [...comeBack.keys()]) letGo(d);
  retrying.clear();
  sweepAfter = null;
}

/** For tests: the read-backs waiting to be tried again, did -> round. */
export function _retrying() {
  return new Map([...retrying].map(([did, r]) => [did, r.round]));
}

/** Check the accounts active again every reactivationCheckMs; sweep `sweepFirstMs` after start, then every inactiveSweepMs. */
export function startAccounts({ sweepFirstMs = SWEEP_FIRST_MS } = {}) {
  if (timer) return;
  timer = setInterval(() => {
    checkReactivated().catch((err) => logger.warn('Reactivation check threw', { err: String(err) }));
  }, config.reactivationCheckMs);
  if (timer.unref) timer.unref();
  if (config.inactiveSweepMs > 0) {
    const sweep = () => sweepInactive().catch((err) => logger.warn('Inactive accounts sweep threw', { err: String(err) }));
    sweepFirst = setTimeout(() => {
      sweepFirst = null;
      sweep();
      sweepTimer = setInterval(sweep, config.inactiveSweepMs);
      if (sweepTimer.unref) sweepTimer.unref();
    }, Math.min(sweepFirstMs, config.inactiveSweepMs));
    if (sweepFirst.unref) sweepFirst.unref();
  }
}

export function stopAccounts() {
  if (timer) clearInterval(timer);
  if (sweepFirst) clearTimeout(sweepFirst);
  if (sweepTimer) clearInterval(sweepTimer);
  timer = null;
  sweepFirst = null;
  sweepTimer = null;
}
