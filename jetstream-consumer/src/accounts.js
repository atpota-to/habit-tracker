// accounts.js
// Jetstream `account` events: an account deleted, taken down, suspended or
// deactivated emits no per-record deletes, so its rows would stay on every
// AppView surface (feeds, levels, replies, follower counts, notifications).
// On such an event the writer purges every row the account wrote
// (db.enqueuePurge, sql/025's trackerapp_purge_accounts), and the database
// remembers the purged accounts that can come back (every status but
// deleted). When one is active again, its repo is read back from its PDS
// (repo.syncRepo) and the reminder is cleared.
//
// Every subscriber gets every account's events (wantedCollections doesn't
// filter them), so the active ones are checked in batches against the
// purged list, not one by one.

import { config } from './config.js';
import { logger } from './logger.js';
import { enqueuePurge, hasPendingPurge, selectIn, deleteIn, flush } from './db.js';
import { syncRepo } from './repo.js';

const INACTIVE = 'trackerapp_inactive_accounts';
/** The statuses whose rows are purged (desynchronized and throttled keep theirs). */
export const PURGE_STATUSES = new Set(['deleted', 'takendown', 'suspended', 'deactivated']);
const CHECK_CHUNK = 50;
const MAX_WAITING = 20000;
const ATTEMPTS = 3;

const comeBack = new Set(); // DIDs active again, to check
const syncing = new Set();
let timer = null;

/** Route one account event. `t` is its time_us (held until the purge is written). */
export function onAccount(account, t = null) {
  const did = account?.did;
  if (typeof did !== 'string' || !did.startsWith('did:')) return;
  if (account.active === false) {
    if (PURGE_STATUSES.has(account.status)) {
      comeBack.delete(did);
      enqueuePurge({ did, status: account.status, t });
      logger.debug('Account inactive: purge queued', { did, status: account.status });
    }
    return;
  }
  if (account.active === true) {
    comeBack.add(did);
    // Bounded: while the check can't run, the oldest are let go.
    if (comeBack.size > MAX_WAITING) comeBack.delete(comeBack.values().next().value);
  }
}

/** Check the accounts active again against the purged list, and read back the ones found. */
export async function checkReactivated() {
  if (!comeBack.size) return;
  // A purge not yet written would land after a read-back: wait for it.
  const ready = [...comeBack].filter((d) => !hasPendingPurge(d) && !syncing.has(d));
  for (let i = 0; i < ready.length; i += CHECK_CHUNK) {
    const part = ready.slice(i, i + CHECK_CHUNK);
    const { data, error } = await selectIn(INACTIVE, 'did', part, 'did');
    if (error) {
      logger.debug('Reactivation check failed; will ask again', { err: error.message });
      return;
    }
    for (const d of part) comeBack.delete(d);
    for (const row of data || []) readBack(row.did);
  }
}

async function readBack(did) {
  syncing.add(did);
  try {
    for (let attempt = 1; attempt <= ATTEMPTS; attempt++) {
      try {
        const { listed, failed } = await syncRepo(did, { onCollection: (_c, _n, end) => (end ? flush() : undefined) });
        await flush({ force: true });
        if (failed.length) throw new Error(`collections not read: ${failed.join(', ')}`);
        await deleteIn(INACTIVE, 'did', [did]);
        logger.info('Account active again: repo read back', { did, records: listed });
        return;
      } catch (err) {
        logger.warn('Read-back failed', { did, attempt, err: String(err?.message || err) });
        if (attempt < ATTEMPTS) await new Promise((r) => setTimeout(r, 30000 * attempt));
      }
    }
    logger.error('Account active again but its repo could not be read; run `node src/backfill.js <did>`', { did });
  } finally {
    syncing.delete(did);
  }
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
