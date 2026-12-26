// router.js
// Event -> the account's own queue (order.js) -> the batch writer (db.js).

import { logger } from './logger.js';
import { BY_NSID } from './collections.js';
import { buildRow, makeUri } from './mapper.js';
import { enqueueUpsert, enqueueDelete } from './db.js';
import { knownHandle, resolveHandle, onIdentity, isTracked } from './resolver.js';
import { enqueueNotifications } from './ingest.js';
import { inOrder, isNewer } from './order.js';

/** `accounts` is accounts.js's; `counts` gets `matched`. Returns the handler: a promise, or nothing when the event is done with. */
export function createRouter({ accounts, counts = { matched: 0 } }) {
  const renames = new Map(); // did -> the handle it is to have, while a change waits its turn

  function onCommit(def, event) {
    const { did, commit } = event;
    const uri = makeUri(did, def.nsid, commit.rkey);
    if (!isNewer(uri, commit.rev)) return undefined;
    accounts.touch(did, uri, event.time_us);

    if (commit.operation === 'delete') {
      counts.matched++;
      enqueueDelete({ table: def.table, uri });
      // The notification it caused holds a copy of it.
      if (def.notify) enqueueDelete({ table: 'trackerapp_notifications', uri, column: 'reason_uri' });
      logger.debug('Delete', { collection: def.nsid, uri });
      return undefined;
    }

    if (def.filter && !def.filter(commit.record)) return undefined;
    counts.matched++;
    // The handle comes BEFORE saving, so the row lands correct.
    const handle = knownHandle(did, def.table);
    if (handle) return save(def, event, uri, handle);
    return resolveHandle(did, def.table).then((found) => save(def, event, uri, found));
  }

  function save(def, event, uri, handle) {
    const { did, commit } = event;
    enqueueUpsert(buildRow(def, event, handle));
    logger.debug('Upsert queued', { collection: def.nsid, op: commit.operation, did, handle });
    // Derived notifications (challenge invites/joins, comment replies), keyed by
    // a synthetic `key`.
    enqueueNotifications(def, { record: commit.record, did, handle, uri });
  }

  return function onEvent(event) {
    const { did } = event;
    if (event.kind === 'commit') {
      const def = BY_NSID.get(event.commit?.collection);
      return def ? inOrder(did, () => onCommit(def, event)) : undefined;
    }
    if (event.kind === 'identity') {
      const handle = event.identity?.handle;
      if (!handle || !isTracked(did)) return undefined;
      const waits = renames.has(did);
      renames.set(did, handle);
      if (waits) return undefined; // the change that is due takes the newest
      return inOrder(did, () => {
        const newest = renames.get(did);
        renames.delete(did);
        return onIdentity(did, newest);
      });
    }
    return event.kind === 'account' ? accounts.onAccount(event) : undefined;
  };
}
