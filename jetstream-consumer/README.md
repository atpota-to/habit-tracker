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

Until a table exists the consumer logs `Table does not exist — skipping` once and
drops those rows, then continues; create the tables (run the SQL) and restart.

## How it works

```
Jetstream ws ──▶ router (index.js) ──▶ batch writer (db.js) ──▶ Supabase
                      │
                      ├─▶ handle resolver (resolver.js)  [background, off write path]
                      └─▶ cursor (cursor.js)             [throttled to disk]
```

- **Leveled logging** (`src/logger.js`) — quiet at `info`; per-event detail at `debug`.
- **Multi-host subscribe + dedupe** (`src/jetstream.js`) — consumes several
  Jetstream instances at once; duplicates are harmless (idempotent upsert by uri,
  deletes de-duped).
- **Handle resolution with caching** (`src/resolver.js`) — handles are resolved
  before a row is saved (so feeds never show a placeholder), cached +
  in-flight-deduped, and refreshed on firehose identity (rename) events.
- **Batched, de-duplicated writes** (`src/db.js`) — buffered per table, de-duped
  by conflict key (fixes "ON CONFLICT cannot affect row twice").
- **Cursor persistence** (`src/cursor.js`) — resumes from `tracker-cursor.txt`
  (5 s rewind) so a quick restart loses no events.

## Run locally

Always do a **dry run first** to verify column mappings against live traffic
without writing anything:

```bash
cp .env.template .env   # fill in SUPABASE_URL / SUPABASE_KEY (service role)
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

```bash
# from repo root — note the DISTINCT target dir (not anisota's)
rsync -av --exclude node_modules --exclude .env jetstream-consumer/ root@HOST:/root/tracker-jetstream-consumer/
ssh root@HOST 'cd /root/tracker-jetstream-consumer && npm install --omit=dev'
# create the env file: SUPABASE_URL + SUPABASE_KEY (service-role) for the atpota.to project
ssh root@HOST 'cp /root/tracker-jetstream-consumer/.env.template /root/tracker-jetstream-consumer/.env && nano /root/tracker-jetstream-consumer/.env'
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

## Configuration

All knobs live in [`src/config.js`](src/config.js) and are overridable via env.
See [`.env.template`](.env.template). The only required vars are `SUPABASE_URL`
and `SUPABASE_KEY` (service-role key).
