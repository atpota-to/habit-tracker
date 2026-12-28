// graph.js
// Bluesky follows and blocks, for the accounts whose preferences say they count
// here (sql/032, docs/design/decisions.md D-36). Those accounts' lists are read
// whole at their host once, then kept up by a subscription of their own: only
// their DIDs and only the two kinds, so the rest of Bluesky never comes here.
//
//   settings changed   on: read the list, listen; off: what we had of it goes
//   a follow or block  written or deleted as it comes, then settled
//   every 10 minutes   the settings again (a row the backfill wrote, a host
//                      that didn't answer), and each list a week old
//
// "Settled" is sql/032's trackerapp_settle_graph: what a whole reading didn't
// see goes, and the notifications are put right. Losing this file's place, or
// all it holds in memory, costs a reading and nothing else.

import fs from 'fs';
import path from 'path';
import { config } from './config.js';
import { saveFile } from './cursor.js';
import { logger } from './logger.js';
import { makeUri } from './mapper.js';
import { isNewer } from './order.js';
import { enqueueDelete, enqueueUpsert, flush, isDropped, readGraph, readGraphs, run } from './db.js';
import { resolvePds } from './hosts.js';
import { listRecords } from './ingest.js';
import { connectAccounts } from './jetstream.js';
import { limiter } from './accounts.js';

export const KINDS = {
  'app.bsky.graph.follow': { on: 'follows', readAt: 'follows_read_at', table: 'trackerapp_bsky_follow_records', since: 'p_follows_since' },
  'app.bsky.graph.block': { on: 'blocks', readAt: 'blocks_read_at', table: 'trackerapp_bsky_block_records', since: 'p_blocks_since' },
};
const COLLECTIONS = Object.keys(KINDS);
const isDid = (v) => typeof v === 'string' && v.length <= 2048 && /^did:[a-z]+:./.test(v);

function later(ms, task) {
  const timer = setTimeout(task, ms);
  timer.unref?.();
  return () => clearTimeout(timer);
}

export function createGraph({ now = Date.now, after = later, connect = connectAccounts, file = path.resolve(process.cwd(), config.graphCursorFile) } = {}) {
  const cfg = config.graph;
  const counts = new Map(); // did -> its settings, for those that count either
  const reading = new Map(); // did -> { began, touched }: the records the network said something of since
  const failed = new Map(); // did -> { times, at }: a host that didn't answer
  const due = new Set(); // to be settled
  const reads = limiter(cfg.readsAtOnce);
  let stream = null;
  let cursor = null; // of the last event that came: weeks old, when nobody follows anybody
  let aliveAt = -Infinity; // when a host last showed it was there: until then nothing was missed
  let staleBefore = -Infinity; // lists read before this are read again
  let settling = null;
  let closed = false;

  // --- the subscription -----------------------------------------------------------
  let told = '';
  function listen() {
    const dids = [...counts.keys()].slice(0, cfg.maxDids);
    if (counts.size > cfg.maxDids) logger.warn('More accounts than one subscription takes; the rest are read once a week', { accounts: counts.size });
    const list = dids.join(' ');
    if (list === told || closed) return;
    told = list;
    // No accounts would mean all of them.
    if (!dids.length) {
      stream?.close();
      stream = null;
      aliveAt = -Infinity;
      return;
    }
    if (stream) return void stream.update();
    if (now() - aliveAt > cfg.downMs) aliveAt = now();
    stream = connect({ onEvent, alive, wanted: () => ({ collections: COLLECTIONS, dids: told.split(' '), cursor: from() }) });
  }

  /** Where a connection begins: a little before what we had for certain. */
  const from = () => Math.max(cursor ?? 0, (aliveAt - cfg.overlapMs) * 1000);

  function alive() {
    // Away for longer than the hosts keep what we missed, or nearly.
    if (now() - aliveAt > cfg.downMs) staleBefore = now();
    aliveAt = now();
  }

  function onEvent(event) {
    if (event.time_us) cursor = Math.max(cursor ?? 0, event.time_us);
    const { did, kind, commit } = event;
    const list = kind === 'commit' && KINDS[commit?.collection];
    if (!list || !counts.get(did)?.[list.on] || typeof commit.rkey !== 'string') return;
    const uri = makeUri(did, commit.collection, commit.rkey);
    if (!isNewer(uri, commit.rev)) return;
    reading.get(did)?.touched.add(uri);
    if (commit.operation === 'delete') enqueueDelete({ table: list.table, uri });
    else if (!write(list, did, uri, commit.record)) return;
    settleSoon(did);
  }

  function write(list, did, uri, record) {
    if (!isDid(record?.subject)) return false;
    enqueueUpsert({ table: list.table, conflictKey: 'uri', key: uri, row: { uri, did, subject_did: record.subject, seen_at: new Date(now()).toISOString() } });
    return true;
  }

  // --- settling ---------------------------------------------------------------------
  function settleSoon(did) {
    due.add(did);
    settling ??= after(cfg.settleMs, async () => {
      settling = null;
      const these = [...due];
      due.clear();
      await flush();
      for (const one of these) await settle(one).catch((err) => logger.warn('Bluesky follows not settled; the next change or the week does', { err }));
    });
  }
  const settle = (did, since = {}) => run('trackerapp_settle_graph', { p_did: did, ...since });

  // --- one account's settings ----------------------------------------------------------
  /** Acts on a row of the settings, or on its absence. */
  function take(did, row) {
    if (closed) return;
    if (!row?.follows && !row?.blocks) {
      failed.delete(did);
      // What we had of the lists goes.
      if (counts.delete(did) || row?.follows_read_at || row?.blocks_read_at) settleSoon(did);
      return;
    }
    counts.set(did, row);
    if (COLLECTIONS.some((nsid) => !row[KINDS[nsid].on] && row[KINDS[nsid].readAt])) settleSoon(did); // one of the two was turned off
    const old = COLLECTIONS.filter((nsid) => {
      const list = KINDS[nsid];
      const at = Date.parse(row[list.readAt] ?? '');
      return row[list.on] && !(at >= staleBefore && now() - at < cfg.againMs);
    });
    const wait = failed.get(did);
    if (!old.length || reading.has(did) || isDropped(did) || (wait && now() < wait.at)) return;
    reading.set(did, { began: now(), touched: new Set() });
    after(cfg.readyMs, () =>
      reads(() => readLists(did, old))
        .then(() => failed.delete(did))
        .catch((err) => {
          const times = failed.get(did)?.times ?? 0;
          failed.set(did, { times: times + 1, at: now() + cfg.retryMs[Math.min(times, cfg.retryMs.length - 1)] });
          logger.debug("An account's Bluesky lists were not read", { did, err });
        })
        .finally(() => {
          reading.delete(did);
          const latest = counts.get(did);
          // Turned on while the other was read.
          if (latest && !failed.has(did) && COLLECTIONS.some((nsid) => latest[KINDS[nsid].on] && !old.includes(nsid) && !latest[KINDS[nsid].readAt])) changed(did);
        }),
    );
  }

  async function readLists(did, nsids) {
    const pds = await resolvePds(did);
    if (!pds) throw new Error('no host');
    const { began, touched } = reading.get(did);
    const since = {};
    const until = Date.now() + cfg.readMs; // a host is a stranger's, and could go on for ever
    for (const nsid of nsids) {
      const list = KINDS[nsid];
      let n = 0;
      for await (const rec of listRecords(pds, did, nsid, { until })) {
        if (closed || !counts.get(did)?.[list.on]) return;
        if (n >= cfg.maxRecords) break;
        n += 1;
        // The address from what was asked for, never from the answer.
        const uri = makeUri(did, nsid, String(rec?.uri).split('/').pop());
        if (!touched.has(uri)) write(list, did, uri, rec?.value);
        if (n % 100 === 0) await flush();
      }
      if (Date.now() >= until) throw new Error('out of time'); // what came until then isn't the whole
      since[list.since] = new Date(began).toISOString();
    }
    await flush();
    if (closed) return;
    const fresh = await settle(did, since);
    const row = counts.get(did);
    if (row) for (const nsid of nsids) row[KINDS[nsid].readAt] = since[KINDS[nsid].since];
    logger.debug("Read an account's Bluesky lists", { did, lists: nsids.length, told: fresh });
  }

  /** The network brought an account's preferences: they are in the writer still. */
  const asking = new Set();
  function changed(did) {
    if (closed || asking.has(did)) return;
    asking.add(did);
    after(0, async () => {
      asking.delete(did);
      try {
        await flush();
        const row = await readGraph(did);
        const had = counts.has(did);
        take(did, row);
        listen();
        if (had) settleSoon(did); // someone undone here, or that taken back
      } catch (err) {
        if (!missing(err)) logger.warn('What an account counts was not read; the next look has it', { err });
      }
    });
  }

  let saidMissing = false;
  function missing(err) {
    if (!err.missing) return false;
    if (!saidMissing) logger.warn('sql/032_bluesky_graph.sql is not applied: Bluesky follows and blocks are not counted');
    saidMissing = true;
    return true;
  }

  // --- all of them -------------------------------------------------------------------------
  async function look() {
    try {
      const rows = await readGraphs();
      const there = new Set(rows.map(({ did }) => did));
      for (const did of [...counts.keys()]) if (!there.has(did)) counts.delete(did);
      for (const row of rows) take(row.did, row);
      listen();
    } catch (err) {
      if (!missing(err)) logger.warn('Who counts Bluesky follows and blocks was not read; the next look tries again', { err });
    }
  }

  function loadPlace() {
    try {
      const place = JSON.parse(fs.readFileSync(file, 'utf8'));
      if (Number.isFinite(place.cursor)) cursor = place.cursor;
      if (now() - place.at < cfg.downMs) aliveAt = place.at;
    } catch {
      /* the first start, or a file that is gone */
    }
    if (aliveAt === -Infinity) staleBefore = now();
  }

  return {
    changed,
    look,
    onEvent,
    size: () => counts.size,
    start() {
      loadPlace();
      (async function again() {
        await look();
        if (!closed) after(cfg.lookMs, again);
      })();
    },
    /** Where a restart begins, once what came until now is written. */
    async save(flushed) {
      if (config.dryRun || !stream) return;
      const place = { cursor, at: aliveAt };
      await flushed();
      try {
        saveFile(file, JSON.stringify(place));
      } catch (err) {
        logger.warn('Could not save where the Bluesky follows are', { err });
      }
    },
    close() {
      closed = true;
      settling?.();
      stream?.close();
    },
  };
}
