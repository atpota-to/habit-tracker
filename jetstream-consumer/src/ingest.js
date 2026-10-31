// ingest.js
// One commit (create, update or delete) into the writer: the row, and the
// notifications the collection derives. Shared by the live consumer
// (index.js) and the repo backfill (backfill.js, accounts.js), so both apply
// the same rules.
//
// Ordering. Events reach us out of order: two Jetstream hosts deliver every
// commit twice, a reconnect replays a few seconds, and a create waits on
// handle resolution while a later delete of the same record doesn't. Every
// commit carries its repo revision (`commit.rev`, a TID that only grows for a
// repo), so the newest revision applied per record uri is kept, and anything
// not newer is ignored: a replayed create can't bring back a deleted like,
// follow, block or day's entry, and a delete is never skipped as a
// "duplicate" (a delete of the newest revision is simply applied; deletes are
// idempotent). The check happens at the moment of enqueueing, after any
// await, so a create that waited on its handle loses to the delete that
// overtook it.
//
// A read of a whole repo (listRecords) has no per-record revision. It writes
// with the repo's revision at the start of the read when it has one (`rev`),
// else only records this process hasn't seen a commit for.

import { config } from './config.js';
import { logger } from './logger.js';
import { buildRow, makeUri, cleanNotification } from './mapper.js';
import { enqueueUpsert, enqueueDelete, enqueuePrune } from './db.js';
import { resolveHandle } from './resolver.js';

const NOTIFICATIONS = 'trackerapp_notifications';

// uri -> { rev, at }, oldest first (a Map keeps insertion order; a claim
// re-inserts the uri at the end).
const applied = new Map();

function prune(now) {
  for (const [uri, v] of applied) {
    if (applied.size <= config.revCacheMax && now - v.at < config.revCacheTtlMs) break;
    applied.delete(uri);
  }
}

/**
 * May a write of `uri` at revision `rev` go ahead? Claims the revision if so.
 * `fromRepoRead`: a whole-repo read, which may equal the newest revision seen
 * (its snapshot was taken at that revision) but never go behind it, and with
 * no revision may only fill in a uri no commit was seen for.
 */
export function claimRev(uri, rev, { fromRepoRead = false } = {}) {
  const now = Date.now();
  const had = applied.get(uri);
  const fresh = had && now - had.at < config.revCacheTtlMs ? had : null;
  if (typeof rev !== 'string' || !rev) {
    if (fromRepoRead) return !fresh;
    return true; // a commit without a revision: arrival order is all there is
  }
  if (fresh && (fromRepoRead ? rev < fresh.rev : rev <= fresh.rev)) return false;
  applied.delete(uri);
  applied.set(uri, { rev, at: now });
  if (applied.size > config.revCacheMax) prune(now);
  return true;
}

/** For tests. */
export function _resetRevs() {
  applied.clear();
}

/**
 * Apply one commit. `commit` is Jetstream's { operation, collection, rkey,
 * record, cid, rev }; `t` the event's time_us (held against the cursor until
 * its rows are written). Returns what happened: 'upsert' | 'delete' |
 * 'stale' | 'filtered'.
 */
export async function ingestCommit(def, did, commit, { t = null, fromRepoRead = false } = {}) {
  const { operation, rkey, record, rev } = commit;
  const uri = makeUri(did, def.nsid, rkey);

  if (operation === 'delete') {
    if (!claimRev(uri, rev, { fromRepoRead })) return 'stale';
    enqueueDelete({ table: def.table, uri, key: def.conflictKey === 'did' ? did : uri, t });
    // The record's notifications go with it (a deleted reply's text, an
    // undone like or follow).
    if (def.notify) enqueuePrune({ reasonUri: uri, keep: [], t });
    logger.debug('Delete', { collection: def.nsid, uri });
    return 'delete';
  }

  // create / update: resolve the handle before saving so the row lands correct.
  if (def.filter && !def.filter(record)) return 'filtered';
  const handle = await resolveHandle(did, def.table);
  // After the await: a newer commit (a delete that didn't wait) may have won.
  if (!claimRev(uri, rev, { fromRepoRead })) return 'stale';
  enqueueUpsert({ ...buildRow(def, { did, commit }, handle), t });

  // Derived notifications (challenge invites/joins, replies, likes, follows,
  // referrals), keyed by a synthetic `key`; never to the author themselves.
  if (def.notify) {
    const rows = [];
    for (const n of def.notify({ record, did, handle, uri })) {
      if (n && n.recipient_did && n.recipient_did !== did) rows.push(cleanNotification(n));
    }
    // An edit replaces the record's notifications: the ones it no longer
    // derives (an invite taken off the list, a reply made unlisted) go.
    if (operation === 'update') enqueuePrune({ reasonUri: uri, keep: rows.map((n) => n.key), t });
    for (const n of rows) enqueueUpsert({ table: NOTIFICATIONS, conflictKey: 'key', key: n.key, row: n, t });
  }
  logger.debug('Upsert queued', { collection: def.nsid, op: operation, did, handle });
  return 'upsert';
}
