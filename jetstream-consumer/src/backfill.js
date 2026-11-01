// backfill.js
// One-shot backfill: replay `com.atproto.repo.listRecords` for a set of repos
// (DIDs/handles) through the SAME registry, mapper and ingest path the live
// consumer uses (repo.js, ingest.js), so records created BEFORE the consumer
// went live land in the AppView.
//
// Why this is needed: the firehose only carries NEW commits. Any tracker / folder
// / challenge created before `tracker-jetstream.service` started is absent from the
// `trackerapp_*` tables until it is replayed (you'll see entries whose parent
// tracker is missing). This walks each repo and re-ingests everything.
//
// It does NOT import index.js (importing that self-starts the live firehose
// consumer); both go through ingest.js#ingestCommit.
//
// Usage — run from the consumer dir so `.env` + node_modules resolve:
//   node src/backfill.js                      # discover DIDs already seen in the AppView
//   node src/backfill.js alice.bsky.social    # one or more explicit handles
//   node src/backfill.js did:plc:abc123        # ...or explicit DIDs
//   DRY_RUN=true node src/backfill.js you.tld  # fetch + map + log, write NOTHING
//
// Writes are idempotent upserts (conflict on `uri`/`key`), and a re-run leaves
// `indexed_at` (the feeds' order) as it was, so it is safe to re-run. An
// account the consumer purged and couldn't read back (it is still in
// trackerapp_inactive_accounts) is restored as the read-back does it
// (repo.js#backfillRepo): its rows at their own time, then that row cleared. Run
// alongside the live consumer, a record deleted while its repo is being read
// can come back; run it again (or let the next delete commit settle it). A
// repo whose DID document names a host the host rules refuse (outbound.js:
// not https on a public DNS name) is skipped with that error.

import { createClient } from '@supabase/supabase-js';
import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { ALL_TABLES } from './collections.js';
import { flush, getStats, stopWriter } from './db.js';
import { toDid, backfillRepo } from './repo.js';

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
    try {
      const { pds, listed, failed, restored, cleared } = await backfillRepo(did, {
        onCollection: async (collection, n, end) => {
          await flush({ force: true }); // drain the writer buffer as we go
          if (end && n) logger.info('  collection', { collection, records: n });
        },
      });
      logger.info('repo', { did, pds, listed, failed, ...(restored ? { restored, cleared } : {}) });
      totalListed += listed;
    } catch (err) {
      logger.error('cannot read repo: skipping', { did, err: String(err) });
    }
    await flush({ force: true }); // drain after each repo
  }
  await stopWriter({ deadlineMs: 60000 }); // final drain

  logger.info('Backfill complete', { repos: dids.length, listed: totalListed, ...getStats() });
  if (config.dryRun) logger.info('[dry-run] nothing was written');
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    logger.error('backfill fatal', { err: String(err) });
    process.exit(1);
  });
