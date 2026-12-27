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
//   node src/backfill.js                      # every account we hold anything of
//   node src/backfill.js alice.bsky.social    # one or more explicit handles
//   node src/backfill.js did:plc:abc123        # ...or explicit DIDs
//   DRY_RUN=true node src/backfill.js you.tld  # fetch + map + log, write NOTHING
//
// Writes are idempotent upserts (conflict on `uri`/`key`), so it is safe to run
// while the live consumer is also running, and safe to re-run.

import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { flush, getStats, nextDids, readAway } from './db.js';
import { resolvePds, whoHas } from './hosts.js';
import { readRepo } from './ingest.js';

/** handle (or did) -> did */
async function toDid(handleOrDid) {
  if (handleOrDid.startsWith('did:')) return handleOrDid;
  const did = await whoHas(handleOrDid.replace(/^@/, ''));
  if (!did) throw new Error(`could not resolve handle: ${handleOrDid}`);
  return did;
}

/** Every account the database holds anything of (sql/028), a page at a time. */
async function discoverDids() {
  const dids = [];
  for (;;) {
    const page = await nextDids(dids.at(-1) ?? '');
    if (!page.length) return dids.filter((did) => /^did:[a-z0-9]+:.+$/.test(did));
    dids.push(...page);
  }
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
    logger.info('No targets given — every account we hold anything of');
    dids = await discoverDids();
  }
  dids = [...new Set(dids)];

  if (!dids.length) {
    logger.warn('Nothing to backfill. Pass handles/DIDs, e.g. `node src/backfill.js you.bsky.social`.');
    return;
  }
  logger.info('Backfilling repos', { count: dids.length, dryRun: config.dryRun });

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
