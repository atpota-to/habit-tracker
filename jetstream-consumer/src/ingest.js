// ingest.js
// Reading an account's records at its host, through the same registry and
// mapper as the live events: for an account that came back (accounts.js), and
// for the one-shot backfill (backfill.js).

import { logger } from './logger.js';
import { BY_NSID, WANTED_COLLECTIONS } from './collections.js';
import { buildRow, makeUri } from './mapper.js';
import { enqueueUpsert, flush, isIndexed } from './db.js';
import { resolveHandle } from './resolver.js';
import { network } from './hosts.js';

const PAGE = 100; // listRecords' most
const PAGE_MS = 15_000;
const PAGE_BYTES = 5_000_000; // 100 of the longest notes there are take 4

/** Queue the rows for the notifications a record causes, never for its own author. */
export function enqueueNotifications(def, { record, did, handle, uri }) {
  if (!def.notify) return;
  for (const n of def.notify({ record, did, handle, uri })) {
    if (n && n.recipient_did && n.recipient_did !== did) {
      enqueueUpsert({ table: 'trackerapp_notifications', conflictKey: 'key', key: n.key, row: n });
    }
  }
}

/**
 * Queue one listRecords row. The address is built from the account and the
 * collection asked for, never taken from the host's answer.
 * `skip(uri)`, asked last: true when the network has said something newer.
 */
export async function ingest(did, collection, rec, { notify = true, skip } = {}) {
  const def = BY_NSID.get(collection);
  const record = rec?.value;
  if (!def || typeof record !== 'object' || record === null) return false;
  if (def.filter && !def.filter(record)) return false;
  const rkey = rec.uri.split('/').pop();
  const uri = makeUri(did, def.nsid, rkey);
  const handle = await resolveHandle(did, def.table);
  if (skip?.(uri)) return false;
  enqueueUpsert(buildRow(def, { did, commit: { collection, operation: 'create', rkey, record, cid: rec.cid } }, handle));
  if (notify) enqueueNotifications(def, { record, did, handle, uri });
  return true;
}

/**
 * Every record of one collection. A cursor seen before ends it. Throws when the
 * host doesn't answer: what was read until then isn't the whole. `read.bytes`
 * counts what came.
 */
export async function* listRecords(pds, did, collection, { until = Infinity, read = { bytes: 0 }, limit = PAGE, bytes = PAGE_BYTES, oldestFirst = false } = {}) {
  const seen = new Set();
  let cursor;
  do {
    const url = `${pds}/xrpc/com.atproto.repo.listRecords?repo=${encodeURIComponent(did)}&collection=${collection}&limit=${limit}${oldestFirst ? '&reverse=true' : ''}${cursor ? `&cursor=${encodeURIComponent(cursor)}` : ''}`;
    const got = await network.get(url, { ms: Math.min(PAGE_MS, until - Date.now()), bytes });
    read.bytes += got?.size ?? 0;
    if (got?.status !== 200 || !Array.isArray(got.json?.records)) {
      throw Object.assign(new Error(`listRecords: ${got ? `status ${got.status}` : 'no answer'}`), { answered: Boolean(got) });
    }
    yield* got.json.records;
    cursor = typeof got.json.cursor === 'string' ? got.json.cursor : undefined;
    if (seen.has(cursor)) return;
    seen.add(cursor);
  } while (cursor && Date.now() < until);
}

/** True when the host, asked for one record of each kind, has none; false when it has, or didn't say. */
export async function hasNone(pds, did, { ms = 60_000 } = {}) {
  const until = Date.now() + ms;
  try {
    for (const collection of WANTED_COLLECTIONS) {
      const first = await listRecords(pds, did, collection, { until, limit: 1, bytes: 256_000 }).next();
      if (!first.done) return false;
    }
  } catch {
    return false;
  }
  return Date.now() < until;
}

/**
 * True when the index lacks the oldest record of one of these kinds: the account
 * was deleted here, or new while nobody listened, and only what it made since is
 * there. False when it has them all, or somebody didn't say.
 */
export async function lacksOldest(pds, did, kinds, { ms = 60_000 } = {}) {
  const until = Date.now() + ms;
  try {
    for (const { nsid, table } of kinds) {
      const { value } = await listRecords(pds, did, nsid, { until, limit: 1, bytes: 256_000, oldestFirst: true }).next();
      if (value && !(await isIndexed(table, makeUri(did, nsid, value.uri.split('/').pop())))) return true;
    }
  } catch {
    /* no answer proves nothing */
  }
  return false;
}

/**
 * Every record this app indexes of one account; `max` of them, `bytes` and `ms`
 * at most: a host is a stranger's, and could go on for ever. `live()` false stops it.
 * Returns how many were queued; throws when the host didn't give all of it.
 */
export async function readRepo(did, pds, { max = 50_000, bytes = 100_000_000, ms = 600_000, live = () => true, notify = false, skip } = {}) {
  const until = Date.now() + ms;
  const read = { bytes: 0 };
  const isOver = () => listed >= max || read.bytes >= bytes || Date.now() >= until;
  let listed = 0;
  let queued = 0;
  let failed = null;
  for (const collection of WANTED_COLLECTIONS) {
    let n = 0;
    try {
      for await (const rec of listRecords(pds, did, collection, { until, read })) {
        if (!live() || isOver()) break;
        listed += 1;
        const took = await ingest(did, collection, rec, { notify, skip }).catch((err) => {
          logger.debug('A record could not be read', { did, collection, err });
        });
        if (!took) continue;
        n += 1;
        if (n % PAGE === 0) await flush(); // never more than a page or two waits here
      }
    } catch (err) {
      if (Date.now() < until) {
        // out of time is not a host that failed
        failed = err;
        if (!err.answered) break; // one kind refused leaves the others to read
      }
    }
    queued += n;
    if (n) logger.debug('Read', { did, collection, records: n });
    if (!live()) break;
    if (isOver()) {
      logger.warn('A repo was too much to read whole', { records: listed, bytes: read.bytes });
      break;
    }
  }
  await flush();
  if (failed) throw failed;
  return queued;
}
