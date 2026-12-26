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
// The reading is ingest.js's, shared with accounts.js (an account that came back):
// at most 50,000 records and 10 minutes for one repo. It does NOT import index.js —
// importing that self-starts the live firehose consumer. Accounts that are away
// from their host (sql/028) are skipped: their copy went on purpose.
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
import { ALL_TABLES } from './collections.js';
import { flush, getStats, readAway } from './db.js';
import { resolvePds } from './hosts.js';
import { readRepo } from './ingest.js';

const HTTP_TIMEOUT_MS = 15000;
const BSKY = 'https://public.api.bsky.app';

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

  let total = 0;
  for (const did of dids) {
    // Asked for each: one can leave while the others are read.
    const away = await readAway();
    if (away.some((row) => row.did === did)) {
      logger.info('away from its host — skipping repo', { did });
      continue;
    }
    const pds = await resolvePds(did);
    if (!pds) {
      logger.error('cannot resolve PDS — skipping repo', { did });
      continue;
    }
    try {
      const records = await readRepo(did, pds, { notify: true });
      logger.info('repo', { did, pds, records });
      total += records;
    } catch (err) {
      logger.error('repo not read whole', { did, pds, err });
    }
  }
  await flush(); // final drain

  logger.info('Backfill complete', { repos: dids.length, records: total, ...getStats() });
  if (config.dryRun) logger.info('[dry-run] nothing was written');
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    logger.error('backfill fatal', { err: String(err) });
    process.exit(1);
  });
