# Tracker Jetstream Consumer

Consumes the Bluesky / ATProto firehose via [Jetstream](https://github.com/bluesky-social/jetstream)
and writes **public** `to.atpota.tracker.*` records into Supabase, powering the
AppView (activity feed, public accountability, challenges, leaderboards).

It is a faithful copy of anisota's generic, registry-driven consumer with **one
deliberate deviation: it writes NATIVE JSONB** (see "JSON storage" below).

> ⚠️ **NOT deployed yet.** This worker is authored but not running. It is a
> long-lived WebSocket process and only powers social features, which are out of
> scope for the current pass. Deploy it when social lands (see "Deploy" below).
> Existing public records can be backfilled one-shot by replaying `listRecords`
> through the same row mapper.

## JSON storage — native JSONB (the anisota footgun, avoided)

anisota's consumer `JSON.stringify()`s every object/array value, so its jsonb
columns are stored as *string scalars* (`jsonb_typeof = 'string'`). That forces
every reader to decode first — `col->>'key'` returns NULL until you run it
through a `anisota_jsonb()` helper. We **do not** do that.

[`src/mapper.js`](src/mapper.js) passes objects/arrays through **as-is**, so
`supabase-js` stores real jsonb. Query it directly:

```sql
select record->>'name' from tracker_records;     -- returns the bare name
select milestones from tracker_records where kind = 'project';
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
  table: 'tracker_records',          // must already exist in Supabase
  conflictKey: 'uri',                // 'uri', or 'did' for one-row-per-user
  fields: { ...same('name', 'color'), archivedAt: 'archived_at' }, // recordField -> dbColumn
  filter: (r) => r.visibility === 'public', // skip non-public records
  derive: ({ record }) => ({ kind: 'habit', record }), // extra/computed columns
}
```

Current entries:

| NSID | Table | Notes |
|---|---|---|
| `to.atpota.tracker.habit` | `tracker_records` | `kind='habit'`. Public only. |
| `to.atpota.tracker.target` | `tracker_records` | `kind='target'`. Public only. |
| `to.atpota.tracker.average` | `tracker_records` | `kind='average'`. Public only. `target` → `target_value`. |
| `to.atpota.tracker.project` | `tracker_records` | `kind='project'`. Public only. `milestones` promoted to jsonb. |
| `to.atpota.tracker.entry` | `entry_records` | Public only. `tracker` is a durable at-uri string → `tracker_uri`. |
| `to.atpota.tracker.folder` | `folder_records` | Phase-2 social. Public only. `members` (at-uri array) promoted to jsonb. |
| `to.atpota.tracker.challenge` | `challenge_records` | Phase-2 social. `metric.unit` → `unit`; `allowlist` promoted; skips `visibility='unlisted'`. `notify()` → challenge-invite rows. |
| `to.atpota.tracker.challengeParticipant` | `challenge_participant_records` | Phase-2 social. `challenge`/`tracker` at-uri strings. `notify()` → challenge-join row for the owner. |
| `to.atpota.tracker.comment` | `comment_records` | Phase-2 social. Public only. `notify()` → reply row for `subjectDid`. |

Some entries also define an optional **`notify(ctx)`** that returns rows for the
derived `notifications` table (challenge invites/joins, comment replies); the
router upserts them keyed by a synthetic `key`, skipping self-notifications.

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
select record->>'name' from tracker_records limit 5;
```

## Deploy (when social lands — not now)

Long-running WebSocket worker; run it under systemd on a small always-on host
(VPS / Fly / Railway). Unit file: [`tracker-jetstream.service`](tracker-jetstream.service).

```bash
# from repo root
rsync -av --exclude node_modules --exclude .env jetstream-consumer/ root@HOST:/root/jetstream-consumer/
ssh root@HOST 'cd /root/jetstream-consumer && npm install --omit=dev'
# install/refresh the unit (reads /root/jetstream-consumer/.env)
ssh root@HOST 'cp /root/jetstream-consumer/tracker-jetstream.service /etc/systemd/system/tracker-jetstream.service && systemctl daemon-reload && systemctl enable --now tracker-jetstream'
```

For a **registry-only change** (just `src/collections.js`, no new deps), copy
that one file and restart — no `npm install` needed:

```bash
scp jetstream-consumer/src/collections.js root@HOST:/root/jetstream-consumer/src/collections.js
ssh root@HOST 'systemctl restart tracker-jetstream && journalctl -u tracker-jetstream -n 25 --no-pager'
```

## Configuration

All knobs live in [`src/config.js`](src/config.js) and are overridable via env.
See [`.env.template`](.env.template). The only required vars are `SUPABASE_URL`
and `SUPABASE_KEY` (service-role key).
