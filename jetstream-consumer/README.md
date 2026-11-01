# Tracker Jetstream Consumer

Consumes the Bluesky / ATProto firehose via [Jetstream](https://github.com/bluesky-social/jetstream)
and writes `to.atpota.tracker.*` records into Supabase, powering the AppView
(activity feed, public accountability, challenges, leaderboards). It ingests **all
visibilities** (public + unlisted); `visibility` is a *discoverability* flag the app
applies at the surface (the global feed / public profile filter `visibility='public'`),
while challenges, shared trackers, and self-views read regardless. AppView reads are
permissive (the records are already public on the firehose).

It is a faithful copy of anisota's generic, registry-driven consumer with **one
deliberate deviation: it writes NATIVE JSONB** (see "JSON storage" below).

> **Deploy target.** Long-lived WebSocket worker; run it under systemd on an
> always-on host. Easiest: **alongside the anisota consumer on the same droplet**,
> as a SECOND service in its OWN directory (`/root/tracker-jetstream-consumer`, NOT
> anisota's `/root/jetstream-consumer`). It subscribes only to `to.atpota.tracker.*`
> and writes the `trackerapp` schema, so it never touches anisota's collections or
> tables. See "Deploy" below. Records created before it starts can be backfilled
> one-shot by replaying `listRecords` through the same row mapper.

## JSON storage — native JSONB (the anisota footgun, avoided)

anisota's consumer `JSON.stringify()`s every object/array value, so its jsonb
columns are stored as *string scalars* (`jsonb_typeof = 'string'`). That forces
every reader to decode first — `col->>'key'` returns NULL until you run it
through a `anisota_jsonb()` helper. We **do not** do that.

[`src/mapper.js`](src/mapper.js) passes objects/arrays through **as-is**, so
`supabase-js` stores real jsonb. Query it directly:

```sql
select record->>'name' from trackerapp.trackerapp_tracker_records;   -- bare name
select milestones from trackerapp.trackerapp_tracker_records where kind = 'project';
```

No decode helper, no `JSON.parse` on read. The matching DDL lives in
[`../sql/010_appview_tables.sql`](../sql/010_appview_tables.sql).

## The registry

[`src/collections.js`](src/collections.js) is the only file you edit to index a
new lexicon NSID. Each entry maps a collection (NSID) → a Supabase table +
promoted columns:

```js
{
  nsid: 'to.atpota.tracker.number',
  table: 'trackerapp_tracker_records', // must already exist in the trackerapp schema
  conflictKey: 'uri',                // 'uri', or 'did' for one-row-per-user
  fields: { ...same('name', 'color'), archivedAt: 'archived_at' }, // recordField -> dbColumn
  // filter: (r) => !!r,   // optional (record)=>bool to skip records; we ingest ALL
  //                       // visibilities and gate display via RLS on `visibility`.
  derive: ({ record }) => ({ kind: 'number', goal: record?.goal ?? null, record }), // extra/computed columns
}
```

All tables live in the dedicated **`trackerapp` schema** (the client sets
`db: { schema: 'trackerapp' }` in `src/db.js`, so the `table` names below resolve
to `trackerapp.<name>`). The 16 entries:

| NSID | Table (schema `trackerapp`) | Notes |
|---|---|---|
| `to.atpota.tracker.number` | `trackerapp_tracker_records` | `kind='number'` (the old habit, target and average). `inputMethod` → `input_method`; `goal` and `rating` promoted. |
| `to.atpota.tracker.time` | `trackerapp_tracker_records` | `kind='time'`. `input_method` (`clock` when absent), `goal`, `categories` promoted. |
| `to.atpota.tracker.list` | `trackerapp_tracker_records` | `kind='list'` (the old logbook). `input_method`, `vocabulary`, `goal` promoted. |
| `to.atpota.tracker.dataset` | `trackerapp_tracker_records` | `kind='dataset'`. `input_method` (`form` when absent), `fields`, `rollups`, `goal` promoted. |
| `to.atpota.tracker.game` | `trackerapp_tracker_records` | `kind='game'`. `input_method` (`scorecard` when absent), `format`, `roundFields` → `round_fields`, `scoring`, `rollups`, `goal` promoted. |
| `to.atpota.tracker.project` | `trackerapp_tracker_records` | `kind='project'`. `milestones` promoted; `startDate` → `start_date`, `targetDate` → `target_date`. No goal. |
| `to.atpota.tracker.entry` | `trackerapp_entry_records` | `tracker` (an at-uri string) → `tracker_uri`, `trackerKind` → `tracker_kind`, `date` → `entry_date`; `value`, `note`, `title`, `choice`, `visibility`, `fields`, `rounds`, `opponent`, `result`, `startedAt` → `started_at`, `endedAt` → `ended_at`; `auto` and `backfill` as booleans. |
| `to.atpota.tracker.folder` | `trackerapp_folder_records` | `name`, `description`, `color`, `icon`, `visibility`, `archivedAt` → `archived_at`; `members` (an at-uri array) promoted. |
| `to.atpota.tracker.challenge` | `trackerapp_challenge_records` | `name`, `description`, `substrate`, `visibility`, `startDate` → `start_date`, `endDate` → `end_date`; `template.unit` → `unit`; `goal`, `template`, `allowlist` promoted. `notify()` → a `challenge_invite` row per DID on the allowlist. |
| `to.atpota.tracker.challengeParticipant` | `trackerapp_challenge_participant_records` | `challenge` and `tracker` (at-uri strings) → `challenge_uri`, `tracker_uri`; `trackerKind` → `tracker_kind`. `notify()` → a `challenge_join` row for the challenge's owner. |
| `to.atpota.tracker.comment` | `trackerapp_comment_records` | `subject`, `text`, `visibility`, `subjectDid` → `subject_did`, `subjectCollection` → `subject_collection`. `notify()` → a `comment` row for `subjectDid` (none for an unlisted comment). |
| `to.atpota.tracker.follow` | `trackerapp_follow_records` | `subject` (the followed DID) → `subject_did`. `notify()` → a `follow` row. |
| `to.atpota.tracker.block` | `trackerapp_block_records` | `subject` (the blocked DID) → `subject_did`. No `notify()`: a block never notifies. |
| `to.atpota.tracker.like` | `trackerapp_like_records` | `subject` (an at-uri), `subjectDid` → `subject_did`, `subjectCollection` → `subject_collection`. `notify()` → a `like` row for the subject's author. |
| `to.atpota.tracker.progress` | `trackerapp_progress_records` | One row per account (`conflictKey: 'did'`). `equippedBadge` → `equipped_badge`, `claimedLevel` → `claimed_level`, `updatedAt` → `updated_at`. |
| `to.atpota.tracker.referral` | `trackerapp_referral_records` | One row per account (`conflictKey: 'did'`). `referrer` → `referrer_did`, `via`. `notify()` → a `referral` row for the referrer. |

The six trackers also promote `name`, `description`, `color`, `icon`,
`visibility`, `archivedAt` → `archived_at`, `engagement` and a copy's
`source.uri`/`source.did` → `source_uri`/`source_did`, and every row keeps the
whole record in `record`. The app's other collections are not indexed: the
check-ins (`checkins`, `checkin`), the running clock (`timer`), `profile`,
`preferences` and the boards (`dashboard`, `dashboard.widget`) are personal
records, and nothing in a space reaches the firehose.

All rows are ingested regardless of visibility; RLS gates public reads via the
`visibility` column. Some entries also define an optional **`notify(ctx)`** that
returns rows for the derived `notifications` table (challenge invites and
joins, replies, follows, likes, referrals); the router upserts them keyed by a
synthetic `key`, skipping self-notifications.

> ⚠️ Column casing matters. Postgres folds unquoted identifiers to lowercase, so
> an `archived_at` column will **not** match an `archivedAt` record field. Map it
> explicitly: `{ archivedAt: 'archived_at' }`.

Until a table exists the consumer logs `Table does not exist: skipping` once and
drops those rows, then continues, and asks again every minute
(`MISSING_TABLE_RECHECK_MS`), so applying the SQL needs no restart. A missing
*column* is different: those rows wait and are retried (see below), so apply a
migration before deploying a registry change that writes its columns.

## How it works

```
Jetstream ws ──▶ router (index.js) ──▶ ingest (ingest.js) ──▶ batch writer (db.js) ──▶ Supabase
                      │                     │
                      │                     └─▶ handle resolver (resolver.js)  [verified, cached]
                      ├─▶ account events (accounts.js) ──▶ purge / read back (repo.js)  [host rules: outbound.js]
                      └─▶ cursor (cursor.js)             [throttled to disk, behind unwritten rows]
```

- **Leveled logging** (`src/logger.js`): quiet at `info`; per-event detail at `debug`.
- **Multi-host subscribe** (`src/jetstream.js`): consumes several Jetstream
  instances at once. Duplicates are harmless: upserts are idempotent by uri, and
  `src/ingest.js` keeps the newest repo revision (`commit.rev`) applied per
  record, so a late or replayed copy of an older commit (the second host, a
  reconnect's rewind, a create still waiting on its handle) never undoes a newer
  one. Deletes are never skipped as duplicates.
- **Values made safe** (`src/mapper.js`): records come from anyone, so each
  value is fitted to its column (integers, dates, timestamps, text) and NUL
  characters and unpaired surrogates are stripped, in jsonb too. `indexed_at` is
  the column's default, set once on insert: an edit, a replay or a backfill
  re-run doesn't move old activity to the top of the feeds. The one exception
  is a read-back (below), which sets it to when the record happened; so does
  `node src/backfill.js <did>` for an account still in
  `trackerapp_inactive_accounts` (one whose read-back gave up), and it then
  clears that row.
- **Verified handles** (`src/resolver.js`): a handle is stored only when the DID
  document claims it and it resolves back to that DID (DNS TXT, then
  `/.well-known/atproto-did`, then the Bluesky AppView); anything else is stored
  as `unknown`. Resolved before a row is saved, cached + in-flight-deduped, and
  refreshed (and verified) on identity events, notifications' `actor_handle` too.
  The did:web document and the handle's `/.well-known/atproto-did` are fetched
  under the host rules below, so a handle or did:web host that isn't https on
  a public DNS name is never called (the handle is then `unknown`).
- **Batched writes that don't lose rows** (`src/db.js`): buffered per table,
  de-duped by conflict key. A row Postgres refuses is split out of its batch
  and dropped alone; a passing failure (an outage, a timeout, a missing column)
  keeps the rows and retries with a growing wait (`RETRY_MAX_MS`), dropping the
  oldest past `MAX_BUFFERED_ROWS`. Shutdown waits for the flush in progress.
- **Notifications follow their record**: deleting a like, follow, reply or
  referral deletes its notification; an edited challenge drops the invites it
  no longer sends (needs `sql/025`'s `reason_uri` index).
- **Account events** (`src/accounts.js`, `src/accountState.js`): an account
  deleted, taken down, suspended or deactivated is purged (`sql/025`'s
  `trackerapp_purge_accounts`; a deleted account also loses its check-in
  reminders, `sql/024`'s push tables). Every status but deleted is remembered
  in `trackerapp_inactive_accounts` when the purge deleted rows of it or
  dropped rows of it still waiting in the buffer. One that comes back is read
  back from its PDS:
  - account events apply in the order their host sent them (their `time`), so
    a late copy of an older deactivation from the second host is ignored, and
    while an account is inactive a create or update for it (a late copy, or
    one that was waiting on its handle) is not written;
  - the read-back needs the repo's revision (`getLatestCommit`), stops when
    the account is purged again, and clears the inactive row only once its rows
    are written (`READBACK_WRITE_WAIT_MS`), and only as it read it (its
    `purged_at`); a failed attempt waits `READBACK_RETRY_MS` times its number;
  - restored rows and their notifications get `indexed_at` = the record's
    `createdAt` (never later than now, else the purge time), so they sort at
    their own time and a recipient doesn't see an old like or follow as new;
  - the event that brought the account back holds the cursor until then, and
    each row the read-back enqueued holds it until written, so a restart reads
    it back again, even after a read-back that gave up with rows still waiting;
  - a read-back that gives up on all three attempts (its PDS down for longer
    than they take) is tried again every `READBACK_RECHECK_MS` (10 min), at
    most `READBACK_RECHECK_ROUNDS` (6) more times, while the account is still
    active as far as the consumer knows and its inactive row is still there;
    each round is logged, and the last says to run `node src/backfill.js
    <did>`. A round is skipped, and counts, while the last one's rows still
    wait to be written (they hold the cursor). The later rounds hold none of
    their own (a row of theirs that replaces a live write still waiting keeps
    holding that write's event), so a restart forgets them: the sweep below
    then finds a deactivated account active at its PDS, and any other waits
    for its next activation or `backfill.js`;
  - at most `READBACK_CONCURRENCY` (4) read-backs run at once (each lists
    every collection of a repo, and accounts that failed together come due
    together); the rest wait their turn, still holding their event, and one
    already found on the purged list isn't asked about again while it waits.
    So that a PDS that pages forever (or very slowly) can't hold a slot for
    good, one attempt lists the repo for at most `READBACK_ATTEMPT_MS`
    (10 min) and a listing ends at a cursor its PDS gave before; either
    counts as a failed attempt, tried again as above;
  - the sweep: a minute after start and every `INACTIVE_SWEEP_MS` (6 h)
    after, at most `INACTIVE_SWEEP_MAX` (500) of the remembered *deactivated*
    accounts are asked about at their own PDS
    (`com.atproto.sync.getRepoStatus`, `READBACK_CONCURRENCY` at a time; the
    next sweep goes on from the last one asked, and wraps), and the ones it
    says are active are read back as above, holding no event (a restart
    sweeps again). That covers a restart, which forgets the later rounds, and
    an activation the firehose never delivered. An account the consumer knows
    about already (an event since, a read-back waiting, running or to be
    tried again) isn't asked. Taken-down and suspended accounts aren't asked
    at all: a takedown or a suspension can be another service's, and the
    account's PDS answering active wouldn't lift it, so they wait for their
    own event or `backfill.js`. Every purge keeps the remembered row's status
    the account's latest (`sql/025`'s purge rewrites it only when it deleted
    rows), so a deactivated account taken down later isn't swept. Each sweep logs one `Inactive accounts swept`
    line with its counts (`asked`, `active`, `inactive`, `unknown`,
    `skipped`, `more`);
  - the host rules (`src/outbound.js`, the backend's): a read-back,
    `backfill.js`, the sweep and the handle checks call a DID's did:web host,
    its PDS and a claimed handle's host only
    over https on the default port, at a DNS name that isn't local (no IP
    literal, no `localhost` or `.internal`-style name) and resolves only to
    public addresses (no loopback, private, link-local or CGNAT address);
    they follow no redirect and refuse a body over 5 MB. A host that fails
    them is never called: its account isn't read, and the read-back's
    warning says the host rules refused it. `ALLOW_INSECURE_REPO_HOSTS=true`
    lifts them for a local PDS in development; it is ignored when `NODE_ENV`
    is `production` (the unit file sets it), and the log says so.
- **Cursor persistence** (`src/cursor.js`): resumes from `tracker-cursor.txt`
  (5 s rewind). The saved position stays at the oldest event whose rows aren't
  written yet, so an outage, a crash or a restart replays them.

## Run locally

Always do a **dry run first** to verify column mappings against live traffic
without writing anything:

```bash
cp .env.example .env    # fill in SUPABASE_URL / SUPABASE_KEY (service role)
npm install
npm run dry-run         # reads the firehose, logs, writes NOTHING
npm start               # for real (after the SQL tables exist)
```

After a real run, confirm native JSONB landed (proves no decode helper needed):

```sql
select record->>'name' from trackerapp.trackerapp_tracker_records limit 5;
```

## Deploy

Long-running WebSocket worker; run it under systemd. To reuse the DigitalOcean
droplet that already runs the anisota consumer, install it as a SECOND service in
its **own** directory `/root/tracker-jetstream-consumer` (anisota's lives in
`/root/jetstream-consumer` — keep them separate). Unit file:
[`tracker-jetstream.service`](tracker-jetstream.service) (already points at the
tracker dir + `.env`).

Apply the SQL through `sql/025_review_fixes.sql` first: this consumer calls its
`trackerapp_purge_accounts(p_dids, p_statuses, p_remember)`, reads and clears
`trackerapp_inactive_accounts` and prunes notifications by `reason_uri`.
Without it the purge is skipped with a warning (`apply sql/025`) and asked
about again every `MISSING_TABLE_RECHECK_MS`.

```bash
# from repo root — note the DISTINCT target dir (not anisota's)
rsync -av --exclude node_modules --exclude .env jetstream-consumer/ root@HOST:/root/tracker-jetstream-consumer/
ssh root@HOST 'cd /root/tracker-jetstream-consumer && npm install --omit=dev'
# create the env file: SUPABASE_URL + SUPABASE_KEY (service-role) for the atpota.to project
ssh root@HOST 'cp /root/tracker-jetstream-consumer/.env.example /root/tracker-jetstream-consumer/.env && nano /root/tracker-jetstream-consumer/.env'
# install/enable the unit (separate from anisota-jetstream.service)
ssh root@HOST 'cp /root/tracker-jetstream-consumer/tracker-jetstream.service /etc/systemd/system/tracker-jetstream.service && systemctl daemon-reload && systemctl enable --now tracker-jetstream'
ssh root@HOST 'journalctl -u tracker-jetstream -f'
```

For a **registry-only change** (just `src/collections.js`, no new deps), copy
that one file and restart — no `npm install` needed:

```bash
scp jetstream-consumer/src/collections.js root@HOST:/root/tracker-jetstream-consumer/src/collections.js
ssh root@HOST 'systemctl restart tracker-jetstream && journalctl -u tracker-jetstream -n 25 --no-pager'
```

## Tests

```bash
npm install
npm test        # node --test: ordering, bad values, outages, notifications, accounts, read-backs and the sweep, host rules, handles, this README's registry table, .env.example
DATABASE_URL=postgres://… npm run test:sql   # sql/025's purge against a real Postgres
```

No network: Supabase is `test/fakeSupabase.js` (its purge does what `sql/025`'s
does) and the PLC directory, a PDS, handle hosts and DNS (TXT records, and the
addresses the host rules check) are stubbed.
`test/purge-accounts.sql` needs a scratch database with `sql/001` to `025`
applied; it runs in a transaction it rolls back.

## Configuration

All knobs live in [`src/config.js`](src/config.js) and are overridable via env.
[`.env.example`](.env.example) lists every variable with its default (copy it
to `.env`; the repo's `.gitignore` keeps `.env` and every other `.env.*` out of
git). The only required vars are `SUPABASE_URL` and `SUPABASE_KEY`
(service-role key). `DELETE_DEDUP_WINDOW_MS` and
`DELETE_CACHE_MAX` are gone (deletes are ordered by revision instead:
`REV_CACHE_TTL_MS`, `REV_CACHE_MAX`).
Account events: `REACTIVATION_CHECK_MS` (how often accounts active again are
checked), `ACCOUNT_STATE_TTL_MS` and `ACCOUNT_STATE_MAX` (how long, and for how
many DIDs, the last account event is kept to order the next),
`READBACK_RETRY_MS` and `READBACK_WRITE_WAIT_MS` (a read-back's wait between
attempts, and for its rows to be written), and `READBACK_RECHECK_MS` and
`READBACK_RECHECK_ROUNDS` (after a read-back gives up, how long until it is
tried again and how many more times; 0 turns that off), `READBACK_CONCURRENCY`
(read-backs at once, and the sweep's asks at once), `READBACK_ATTEMPT_MS` (how
long one read-back attempt may list a repo), `INACTIVE_SWEEP_MS` and
`INACTIVE_SWEEP_MAX` (how often the remembered deactivated accounts are asked
about at their PDS, and at most how many a sweep; 0 turns the sweep off) and
`ALLOW_INSECURE_REPO_HOSTS` (development only: lifts the host rules; ignored
when `NODE_ENV=production`).
