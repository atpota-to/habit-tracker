// backfill.js
// One-shot backfill: replay `com.atproto.repo.listRecords` for a set of repos
// (DIDs/handles) through the SAME registry + mapper the live consumer uses, so
// records created BEFORE the consumer went live land in the AppView.
//
// Why this is needed: the firehose only carries NEW commits. Any tracker / folder
// / challenge created before `tracker-jetstream.service` started is absent from the
// `trackerapp_*` tables until it is replayed (you'll see entries whose parent
// tracker is missing). This walks each repo and re-ingests everything.
//
// It deliberately MIRRORS index.js#onEvent (the create/update branch + notify()),
// reusing the pure building blocks (registry, mapper, db writer, resolver). It does
// NOT import index.js — importing that self-starts the live firehose consumer.
// index.js#onEvent is the source of truth; if that logic changes, update this too.
//
// Usage — run from the consumer dir so `.env` + node_modules resolve:
//   node src/backfill.js                      # discover DIDs already seen in the AppView
//   node src/backfill.js alice.bsky.social    # one or more explicit handles
//   node src/backfill.js did:plc:abc123        # ...or explicit DIDs
//   DRY_RUN=true node src/backfill.js you.tld  # fetch + map + log, write NOTHING
//
// Writes are idempotent upserts (conflict on `uri`/`key`), so it is safe to run
// while the live consumer is also running, and safe to re-run.

import { createClient } from '@supabase/supabase-js';
import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { BY_NSID, WANTED_COLLECTIONS, ALL_TABLES } from './collections.js';
import { buildRow, makeUri } from './mapper.js';
import { enqueueUpsert, flush, getStats } from './db.js';
import { resolveHandle } from './resolver.js';

const HTTP_TIMEOUT_MS = 15000;
const PLC = 'https://plc.directory'; // matches resolver.js (ops script, not app code)
const BSKY = 'https://public.api.bsky.app';
const PAGE = 100; // listRecords page size (max)
const FLUSH_EVERY = 200; // drain the writer buffer periodically

async function getJson(url) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), HTTP_TIMEOUT_MS);
  try {
    const res = await fetch(url, {
      signal: controller.signal,
      headers: { 'User-Agent': 'TrackerBackfill/1.0', Accept: 'application/json' },
    });
    if (!res.ok) {
      logger.debug('GET not ok', { url, status: res.status });
      return null;
    }
    return await res.json();
  } catch (err) {
    logger.debug('GET threw', { url, err: String(err) });
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/** handle (or did) -> did */
async function toDid(handleOrDid) {
  if (handleOrDid.startsWith('did:')) return handleOrDid;
  const handle = handleOrDid.replace(/^@/, '');
  const data = await getJson(`${BSKY}/xrpc/com.atproto.identity.resolveHandle?handle=${encodeURIComponent(handle)}`);
  if (!data?.did) throw new Error(`could not resolve handle: ${handleOrDid}`);
  return data.did;
}

/** did -> PDS service endpoint (did:plc via the PLC directory, did:web via well-known). */
async function resolvePds(did) {
  let doc;
  if (did.startsWith('did:web:')) {
    const parts = did.slice('did:web:'.length).split(':').map(decodeURIComponent);
    const host = parts[0];
    const path = parts.length > 1 ? `/${parts.slice(1).join('/')}/did.json` : '/.well-known/did.json';
    doc = await getJson(`https://${host}${path}`);
  } else {
    doc = await getJson(`${PLC}/${encodeURIComponent(did)}`);
  }
  const svc = Array.isArray(doc?.service)
    ? doc.service.find((s) => s.id === '#atproto_pds' || s.type === 'AtprotoPersonalDataServer')
    : null;
  if (!svc?.serviceEndpoint) throw new Error(`no #atproto_pds endpoint for ${did}`);
  return svc.serviceEndpoint.replace(/\/$/, '');
}

/** Async-iterate every record in a repo collection, following the cursor. */
async function* listRecords(pds, did, collection) {
  let cursor;
  do {
    const url = new URL(`${pds}/xrpc/com.atproto.repo.listRecords`);
    url.searchParams.set('repo', did);
    url.searchParams.set('collection', collection);
    url.searchParams.set('limit', String(PAGE));
    if (cursor) url.searchParams.set('cursor', cursor);
    const data = await getJson(url.toString());
    if (!data) return;
    for (const rec of data.records || []) yield rec; // { uri, cid, value }
    cursor = data.cursor;
  } while (cursor);
}

const rkeyOf = (uri) => uri.split('/').pop();

/**
 * Ingest one listRecords row. Faithful mirror of index.js#onEvent's create/update
 * branch: resolve handle -> buildRow -> enqueue, then run def.notify().
 */
async function ingest(did, collection, rec) {
  const def = BY_NSID.get(collection);
  if (!def) return false;
  const record = rec.value;
  if (def.filter && !def.filter(record)) return false;
  const rkey = rkeyOf(rec.uri);
  const handle = await resolveHandle(did, def.table);
  const event = { did, commit: { collection, operation: 'create', rkey, record, cid: rec.cid } };
  enqueueUpsert(buildRow(def, event, handle));
  if (def.notify) {
    const uri = makeUri(did, def.nsid, rkey);
    for (const n of def.notify({ record, did, handle, uri })) {
      if (n && n.recipient_did && n.recipient_did !== did) {
        enqueueUpsert({ table: 'trackerapp_notifications', conflictKey: 'key', key: n.key, row: n });
      }
    }
  }
  return true;
}

/** Best-effort: distinct DIDs already present in any trackerapp_* record table. */
async function discoverDids() {
  const sb = createClient(config.supabaseUrl, config.supabaseKey, {
    auth: { persistSession: false },
    db: { schema: 'trackerapp' },
  });
  const dids = new Set();
  for (const table of ALL_TABLES) {
    const { data, error } = await sb.from(table).select('did').limit(10000);
    if (error) {
      logger.debug('discover query failed', { table, err: error.message });
      continue;
    }
    for (const r of data || []) if (r.did) dids.add(r.did);
  }
  return [...dids];
}

async function main() {
  assertConfig();
  // We drive flushing explicitly below, so disable the writer's auto-flush-at-N
  // (avoids a fire-and-forget flush racing our awaited flush()).
  config.batchMaxRows = Number.MAX_SAFE_INTEGER;

  const args = process.argv.slice(2).filter(Boolean);
  let dids;
  if (args.length) {
    dids = [];
    for (const a of args) {
      try {
        dids.push(await toDid(a));
      } catch (err) {
        logger.error('skip target (unresolvable)', { target: a, err: String(err) });
      }
    }
  } else {
    logger.info('No targets given — discovering DIDs already seen in the AppView');
    dids = await discoverDids();
  }
  dids = [...new Set(dids)];

  if (!dids.length) {
    logger.warn('Nothing to backfill. Pass handles/DIDs, e.g. `node src/backfill.js you.bsky.social`.');
    return;
  }
  logger.info('Backfilling repos', { count: dids.length, dids, dryRun: config.dryRun });

  let totalListed = 0;
  for (const did of dids) {
    let pds;
    try {
      pds = await resolvePds(did);
    } catch (err) {
      logger.error('cannot resolve PDS — skipping repo', { did, err: String(err) });
      continue;
    }
    logger.info('repo', { did, pds });
    for (const collection of WANTED_COLLECTIONS) {
      let n = 0;
      try {
        for await (const rec of listRecords(pds, did, collection)) {
          if (await ingest(did, collection, rec)) n++;
          if (n % FLUSH_EVERY === 0 && n) await flush();
        }
      } catch (err) {
        logger.error('listRecords failed', { did, collection, err: String(err) });
      }
      if (n) logger.info('  collection', { collection, records: n });
      totalListed += n;
    }
    await flush(); // drain after each repo
  }
  await flush(); // final drain

  logger.info('Backfill complete', { repos: dids.length, listed: totalListed, ...getStats() });
  if (config.dryRun) logger.info('[dry-run] nothing was written');
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    logger.error('backfill fatal', { err: String(err) });
    process.exit(1);
  });
