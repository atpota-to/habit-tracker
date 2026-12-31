# Tracker Jetstream Consumer

Consumes the Bluesky / ATProto firehose via [Jetstream](https://github.com/bluesky-social/jetstream)
and writes `app.ethogram.*` records into Supabase, powering the AppView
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
> anisota's `/root/jetstream-consumer`). It subscribes only to `app.ethogram.*`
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
  nsid: 'app.ethogram.list',
  table: 'trackerapp_tracker_records', // must already exist in the trackerapp schema
  conflictKey: 'uri',                // 'uri', or 'did' for one-row-per-user
  fields: { ...same('name', 'color'), archivedAt: 'archived_at' }, // recordField -> dbColumn
  // filter: (r) => !!r,   // optional (record)=>bool to skip records; we ingest ALL
  //                       // visibilities and gate display via RLS on `visibility`.
  derive: ({ record }) => ({ kind: 'list', record }), // extra/computed columns
}
```

All tables live in the dedicated **`trackerapp` schema** (the client sets
`db: { schema: 'trackerapp' }` in `src/db.js`, so the `table` names below resolve
to `trackerapp.<name>`). Current entries:

| NSID | Table (schema `trackerapp`) | Notes |
|---|---|---|
| `app.ethogram.number` | `trackerapp_tracker_records` | `kind='number'`. `inputMethod` → `input_method`; `goal`, `rating` promoted. A measured amount (D-24) promotes `dimension` and the owner's pin `unitOverride` → `unit_override` (NULL for free text, a non-amount or a connected tracker; `sql/025_units.sql`). |
| `app.ethogram.time` | `trackerapp_tracker_records` | `kind='time'`. `categories` promoted (`sql/022`). |
| `app.ethogram.list` | `trackerapp_tracker_records` | `kind='list'`. `vocabulary` promoted. |
| `app.ethogram.dataset` | `trackerapp_tracker_records` | `kind='dataset'`. `fields`, `rollups` promoted to jsonb (a column's or rollup's `dimension` rides inside them). |
| `app.ethogram.game` | `trackerapp_tracker_records` | `kind='game'`. `format`, `roundFields` → `round_fields`, `scoring` promoted (`sql/023`). |
| `app.ethogram.project` | `trackerapp_tracker_records` | `kind='project'`. `milestones` promoted to jsonb. |
| `app.ethogram.entry` | `trackerapp_entry_records` | `tracker` is a durable at-uri string → `tracker_uri`. A measured tracker's `value` is already in its base unit; nothing converts here. A workout's public route (D-28) promotes its polyline only, `route.polyline` → `route` (NULL without one; `sql/026_routes.sql`). A private route is never in an entry, so never here. |
| `app.ethogram.folder` | `trackerapp_folder_records` | Phase-2 social. `members` (at-uri array) promoted to jsonb. |
| `app.ethogram.challenge` | `trackerapp_challenge_records` | Phase-2 social. `template.unit` → `unit`, `template.dimension` → `dimension` (an amount's only, `sql/025`); `goal`, `template`, `allowlist` promoted. `notify()` → challenge-invite rows. |
| `app.ethogram.challengeParticipant` | `trackerapp_challenge_participant_records` | Phase-2 social. `challenge`/`tracker` at-uri strings. `notify()` → challenge-join row for the owner. |
| `app.ethogram.comment` | `trackerapp_comment_records` | Phase-2 social. `notify()` → reply row for `subjectDid` (skips unlisted). |
| `app.ethogram.follow` | `trackerapp_follow_records` | `subject` → `subject_did`. `notify()` → follow row. |
| `app.ethogram.block` | `trackerapp_block_records` | `subject` → `subject_did`. No `notify()`, ever. |
| `app.ethogram.like` | `trackerapp_like_records` | `notify()` → like row for `subjectDid`. |
| `app.ethogram.progress` | `trackerapp_progress_records` | Singleton, keyed on `did`. |
| `app.ethogram.referral` | `trackerapp_referral_records` | Singleton, keyed on `did`. `notify()` → referral row. |
| `app.ethogram.preferences` | `trackerapp_graph_settings` | Singleton, keyed on `did`. Only `bskyGraph` is kept: whether the account's Bluesky follows and blocks count here, and its exceptions (`sql/032`). |

The challenge leaderboard (`sql/025`) compares a challenge's `dimension` with
each participant tracker's, so standings leave out a tracker that measures
something else (D-25). The list of dimensions in `src/collections.js` is a copy
of `src/utils/units.js#DIMENSIONS` in the app; keep the two equal.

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
                      ├─▶ an account's own queue (order.js, router.js)
                      ├─▶ handle resolver (resolver.js)
                      ├─▶ accounts that leave (accounts.js) ──▶ their host (hosts.js, ingest.js)
                      ├─▶ Bluesky follows and blocks (graph.js) ◀── a Jetstream ws of its own
                      └─▶ cursor (cursor.js)             [throttled to disk]
```

- **Leveled logging** (`src/logger.js`) — quiet at `info`; per-event detail at `debug`.
- **Multi-host subscribe + dedupe** (`src/jetstream.js`) — consumes several
  Jetstream instances at once.
- **Order** (`src/order.js`) — everything of one account goes one after another,
  from both hosts, so a create waiting for its handle can't land after its own
  delete. The newest `commit.rev` of each record is remembered (50,000 to 100,000
  records), and an event that isn't newer is ignored. Accounts don't wait for
  each other.
- **Handles that lead back** (`src/resolver.js`, `src/hosts.js#askHandle`) —
  anyone can write any handle in their own DID document, and the network doesn't
  promise that the one in an identity event was checked. So a handle is stored
  only when the account's document names it and it resolves to that account
  (asked of Bluesky's public API); otherwise `unknown`. It is looked up before a
  first row is saved, and cached. An identity event only starts another look, one
  a minute per account at most, beside the queue; when the handle changed, the
  rows and the notifications are put right. No answer isn't a no: the last handle
  that was confirmed stays, and it is asked again after 1, 5, 30 and 120 minutes.
  So it is when the event names another handle than the one that was found.
- **Batched, de-duplicated writes** (`src/db.js`) — buffered per table, de-duped
  by conflict key (fixes "ON CONFLICT cannot affect row twice"), deletes before
  upserts. A database that doesn't answer is asked twice more, then waited for
  (or for a key it takes: that needs a restart); a value it refuses costs that
  record, not the batch (whoever else's are in it).
- **No more than it can hold** (`src/pressure.js`) — over about 16 MB
  (`HOLD_MAX_BYTES`) of records that aren't written yet, both sockets wait until
  they are. A flood of long records, or a database that is away, costs time, not
  the process.
- **Accounts that leave** (`src/accounts.js`, `sql/028_account_deletion.sql`) — see
  below.
- **Cursor persistence** (`src/cursor.js`) — resumes from `tracker-cursor.txt`
  (5 s rewind): saved every 5 s at the oldest event that isn't in the database
  yet, so a restart or a crash loses none that waited for a handle or a host. The
  file is replaced whole, never written in place.

## Bluesky follows and blocks

An account can count who it follows and blocks on Bluesky here (D-36,
`sql/032_bluesky_graph.sql`). [`src/graph.js`](src/graph.js) keeps those lists for
the accounts that say so, and for nobody else:

- **On**: both lists are read whole at the account's host (`listRecords`, the
  newest 10,000 of each), after listening for it has begun, so nothing falls
  between the two.
- **Then** a Jetstream subscription of its own brings those accounts' follows
  and blocks as they come. It names each account (10,000 at most), so the rest of
  Bluesky never comes here. It sends nothing until it is told who
  (`requireHello`), and with nobody to name it is closed: an empty list would
  mean everyone.
- **Settled**: a few seconds after a change, `trackerapp_settle_graph` drops
  what a whole reading didn't see and puts the notifications right (someone
  here is told once that they are followed; a block never tells).
- **Off**, or gone: its rows go.

Every 10 minutes the settings are read again, and a list a week old is read
again. The place is kept in `tracker-graph-cursor.json` beside the cursor
(`GRAPH_CURSOR_FILE`); losing it costs a reading of each list and nothing else.
Without `sql/032` this does nothing, and the app doesn't offer it.

## Accounts that leave

Jetstream sends every account's `account` events whatever collections are asked
for. For one we hold something of (one read, shared by those that come together),
the account's **present host** is asked, and what it says is acted on, never the
event by itself:

| It says | At once | Then |
|---|---|---|
| active | an account that was away is read again (`ingest.js`), without notifications | |
| not active | the index's copy goes (what others sent them stays, in case they come back), reminders stop | everything we hold of it after 90 days |
| `RepoNotFound`, or 410 from the directory | the same | everything at once when the notice said `deleted`, else when it is still so 7 days on |
| nothing | asked again after 1, 5, 30 and 120 minutes | then as not active; while the network still brings what they do, the 90 days begin again |

A host is a stranger's server: an answer is 256 KB at most, a page of records
5 MB and 300,000 values, one account 50,000 records, 100 MB and 10 minutes. All of
it fits beside the rest in the 256 MB this process has.

A minute after launch and once a day: old sessions are swept, each account that
is away is asked about again, and the standings are worked out. Once a week, one
account a second, every account is looked at, for what was missed while this was
down (`tracker-looks.json`, beside the cursor, has the place; deleting it only
starts the week again). A copy goes there only when the host lists none of this
app's collections and, asked for a record of each, has none. Its handle is
looked up again. And when the index lacks its oldest record of some kind, all of
its records are read: it was deleted and came back, or was new, while this was
down. One the database holds nothing of isn't looked at, so an account that came
back and has made nothing since needs `node src/backfill.js <handle>`.
`DRY_RUN` asks all of this and writes none of it.

`sql/028` goes first. Without it this runs as before and says once that accounts
that leave go unheard. The rules are in
[`../docs/design/account-deletion.md`](../docs/design/account-deletion.md) §11.

## Checks

`npm run check` runs all of it over a made-up database, made-up hosts and a
made-up clock. `npm run measure` says how many events a second it takes
(`-- --src <dir>` for another version's `src`). Both need Node 22.15 or later and
no network.

`npm run check:columns` asks the real database (`.env`) whether it has every
column the registry writes. It only reads.

## Run locally

Always do a **dry run first** to verify column mappings against live traffic
without writing anything:

```bash
cp .env.example .env   # fill in SUPABASE_URL / SUPABASE_KEY (service role)
npm install
npm run dry-run         # reads the firehose, logs, writes NOTHING
npm start               # for real (after the SQL tables exist)
```

After a real run, confirm native JSONB landed (proves no decode helper needed):

```sql
select record->>'name' from trackerapp.trackerapp_tracker_records limit 5;
```

## Deploy

It runs under systemd on the owner's droplet, beside the anisota consumer, in its
**own** directory `/root/tracker-jetstream-consumer` (anisota's is
`/root/jetstream-consumer`). That directory is a plain copy of this one, with
`.env` and the cursors in it.

**A push to `main` that touches this folder puts it live**
([`consumer.yml`](../.github/workflows/consumer.yml)): GitHub runs `npm run check`,
then asks the droplet to deploy the commit, which it fetches itself
([`droplet/deploy.sh`](droplet/deploy.sh)). The droplet

- **stops, changing nothing**, when the database lacks a column the registry
  writes (`scripts/check-columns.mjs`; it says which), when
  `tracker-jetstream.service` isn't the unit installed, or when somebody edited
  the live files;
- **restarts only if the code changed** (`src/`, the package files);
- **goes back by itself** when the new code doesn't stay up and move its cursor.

| To | Do |
|---|---|
| Ship a change that needs SQL | apply the SQL in Supabase, then merge. Merged first: apply it, then Actions → Consumer → Run workflow |
| Roll back | Run workflow with an older commit's full SHA, or on the droplet `/opt/ethogram-deploy/deploy.sh <commit>` |
| Try a branch | `/opt/ethogram-deploy/deploy.sh <commit>` on the droplet |
| Restart on the same code | `FORCE=1 /opt/ethogram-deploy/deploy.sh` |
| See what was deployed | `/opt/ethogram-deploy/deploys.log` |
| See how it does | `journalctl -u tracker-jetstream -n 50` |

Records of a collection that is new to the registry, made before it was, come in
with the weekly look, or at once with `node src/backfill.js` in the live folder.

The unit's `ExecStart` is replaced on the droplet by a drop-in
(`/etc/systemd/system/tracker-jetstream.service.d/node22.conf`), since its
`/usr/bin/node` is an old one.

### Setting it up

Once, as root on the droplet. First, the key it reads this repository with, which it
needs while the repository is private:

```bash
ssh-keygen -t ed25519 -N '' -C 'consumer droplet, reads ethogram' -f /root/.ssh/ethogram_repo
# GitHub's host key, as GitHub publishes it: a deploy has nobody to ask whether to trust it
echo 'github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl' >> /root/.ssh/known_hosts
cat /root/.ssh/ethogram_repo.pub
```

Add the line it prints to the repository on GitHub (Settings → Deploy keys → Add deploy
key), with "Allow write access" left off. Then:

```bash
export GIT_SSH_COMMAND='ssh -i /root/.ssh/ethogram_repo -o IdentitiesOnly=yes'

# the live copy, its .env (SUPABASE_URL, and SUPABASE_KEY: the service-role key), and the unit
git clone git@github.com:atpota-to/ethogram.git /tmp/ethogram && cd /tmp/ethogram
cp -r jetstream-consumer /root/tracker-jetstream-consumer
cd /root/tracker-jetstream-consumer && npm ci --omit=dev && install -m 600 .env.example .env && nano .env
cp tracker-jetstream.service /etc/systemd/system/ && systemctl daemon-reload && systemctl enable --now tracker-jetstream

# deploys: the two scripts, a bare clone, and the commit that is live
install -d /opt/ethogram-deploy && install -m 755 droplet/*.sh /opt/ethogram-deploy/
git init --bare /opt/ethogram-deploy/repo.git
git -C /opt/ethogram-deploy/repo.git config core.sshCommand "$GIT_SSH_COMMAND"
git -C /opt/ethogram-deploy/repo.git remote add origin git@github.com:atpota-to/ethogram.git
git -C /opt/ethogram-deploy/repo.git fetch origin
git -C /tmp/ethogram rev-parse HEAD > /opt/ethogram-deploy/running
```

Then a second key, the other way round, for GitHub Actions to reach the droplet: its
public half in `/root/.ssh/authorized_keys`, after
`restrict,command="/opt/ethogram-deploy/ci-deploy.sh"`, and its private half in the
repository's `DROPLET_DEPLOY_KEY` secret and nowhere else. It can only ask for a commit
that is on `main`; what is on `main` runs as root there.

A droplet set up while the repository was public fetches from an `https://` address with
no key, which stops working the moment the repository is private. Before that, give it the
key above (the first block, and Deploy keys on GitHub), then:

```bash
git -C /opt/ethogram-deploy/repo.git config core.sshCommand 'ssh -i /root/.ssh/ethogram_repo -o IdentitiesOnly=yes'
git -C /opt/ethogram-deploy/repo.git remote set-url origin git@github.com:atpota-to/ethogram.git
git -C /opt/ethogram-deploy/repo.git fetch origin && echo 'reads GitHub with its key'
```

A deploy that can't read GitHub (`could not read Username`, `Permission denied
(publickey)`) stops there: nothing is deployed, and the consumer goes on with the code it
has. Mend the key, then Run workflow.

`/opt/ethogram-deploy` keeps its own copies of the two scripts: after changing
`droplet/`, copy them there by hand. A deploy says so when they differ.

## Configuration

All knobs live in [`src/config.js`](src/config.js) and are overridable via env.
[`.env.example`](.env.example) has their names. The only required vars are `SUPABASE_URL`
and `SUPABASE_KEY` (service-role key).
