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
  nsid: 'to.atpota.tracker.habit',
  table: 'trackerapp_tracker_records', // must already exist in the trackerapp schema
  conflictKey: 'uri',                // 'uri', or 'did' for one-row-per-user
  fields: { ...same('name', 'color'), archivedAt: 'archived_at' }, // recordField -> dbColumn
  // filter: (r) => !!r,   // optional (record)=>bool to skip records; we ingest ALL
  //                       // visibilities and gate display via RLS on `visibility`.
  derive: ({ record }) => ({ kind: 'habit', record }), // extra/computed columns
}
```

All tables live in the dedicated **`trackerapp` schema** (the client sets
`db: { schema: 'trackerapp' }` in `src/db.js`, so the `table` names below resolve
to `trackerapp.<name>`). Current entries:

| NSID | Table (schema `trackerapp`) | Notes |
|---|---|---|
| `to.atpota.tracker.habit` | `trackerapp_tracker_records` | `kind='habit'`. |
| `to.atpota.tracker.target` | `trackerapp_tracker_records` | `kind='target'`. |
| `to.atpota.tracker.average` | `trackerapp_tracker_records` | `kind='average'`. `target` → `target_value`. |
| `to.atpota.tracker.project` | `trackerapp_tracker_records` | `kind='project'`. `milestones` promoted to jsonb. |
| `to.atpota.tracker.entry` | `trackerapp_entry_records` | `tracker` is a durable at-uri string → `tracker_uri`. |
| `to.atpota.tracker.folder` | `trackerapp_folder_records` | Phase-2 social. `members` (at-uri array) promoted to jsonb. |
| `to.atpota.tracker.challenge` | `trackerapp_challenge_records` | Phase-2 social. `metric.unit` → `unit`; `allowlist` promoted. `notify()` → challenge-invite rows. |
| `to.atpota.tracker.challengeParticipant` | `trackerapp_challenge_participant_records` | Phase-2 social. `challenge`/`tracker` at-uri strings. `notify()` → challenge-join row for the owner. |
| `to.atpota.tracker.comment` | `trackerapp_comment_records` | Phase-2 social. `notify()` → reply row for `subjectDid` (skips unlisted). |

All rows are ingested regardless of visibility; RLS gates public reads via the
`visibility` column. Some entries also define an optional **`notify(ctx)`** that
returns rows for the derived `notifications` table (challenge invites/joins,
comment replies); the router upserts them keyed by a synthetic `key`, skipping
self-notifications.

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
                      ├─▶ account events (accounts.js) ──▶ purge / read back (repo.js)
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
    holding that write's event), so a restart forgets them: the row then waits
    for the account's next activation or `backfill.js`.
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
npm test        # node --test: ordering, bad values, outages, notifications, accounts and read-backs, handles, .env.example
DATABASE_URL=postgres://… npm run test:sql   # sql/025's purge against a real Postgres
```

No network: Supabase is `test/fakeSupabase.js` (its purge does what `sql/025`'s
does) and the PLC directory, a PDS, handle hosts and DNS are stubbed.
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
tried again and how many more times; 0 turns that off).
