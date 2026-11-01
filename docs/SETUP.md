# Setup and deployment

The app runs as four pieces:

- the **frontend** (this repo root), a Vercel project;
- the **BFF backend** (`backend/`), a second Vercel project, which holds every
  OAuth token and makes the calls a browser can't;
- the **Jetstream consumer** (`jetstream-consumer/`), a long-running worker that
  copies public records from the firehose into the AppView tables. It is
  authored but **not deployed**;
- **Supabase**, where every table, view and function lives in the `trackerapp`
  Postgres schema.

Personal tracking needs only the frontend, the backend and Supabase's session
tables: writes go to each person's PDS, and their own reads come from it. The
social surfaces read the AppView, and say they are coming online until the
consumer runs.

## Status: what's done, what's left

- [x] The code for all three runtimes is in this repo; deploy from `main`.
- [x] SQL `001` to `025_review_fixes.sql` are applied to the shared
  atpota.to project (ref `zdzjtziydmwkxbzlkwxv`), and the leaderboard was
  refreshed after `025` (2026-11-01; §1).
- [ ] Expose the `trackerapp` schema (Dashboard → Project Settings → API →
  Exposed schemas). Sign-in fails until it is (§1).
- [ ] Generate the backend's OAuth signing key (§2) and copy the Supabase
  `service_role` key (§1).
- [ ] Deploy the backend, then the frontend, then set the backend's
  `FRONTEND_URL` and redeploy it (§3).
- [ ] Add a Vercel Firewall rate-limit rule for the sign-in routes (§3).
- [ ] Sign in and check that a write reaches your PDS (§5).
- [ ] Optional: reminders (§8), private spaces and groups (§9), supporters
  (§10).
- [ ] The social phase: deploy the consumer (§6).

**The orders that matter.**

1. `sql/025` goes in before the backend's supporter checkout, the frontend
   that reads `trackerapp_feed_entries` and orders standings by `score`, and
   the consumer (§1).
2. The backend deploys before the frontend, so `OAUTH_CLIENT_ID` names a live
   metadata document (§3).
3. For spaces: publish the lexicons and add their `_lexicon` DNS records, then
   set `ENABLE_SPACES`, then deploy the frontend (§9).

## 1. Supabase

Every migration creates its objects in the `trackerapp` schema (`CREATE
SCHEMA IF NOT EXISTS trackerapp`), with the `trackerapp_` prefix kept on every
name. Run them in file-name order (where two share a number, `014_*` and
`017_*`, the alphabetical order works). Each is written to be re-run, but a
re-run of an older one can put back what a later one replaced (see `025`
below).

| Migration | What it adds | Who can read it | On atpota.to |
|---|---|---|---|
| `001_oauth_tables.sql` | `trackerapp_oauth_sessions`, `…_oauth_state`, `…_frontend_sessions` (and the `…_update_updated_at_column` trigger function) | service role only: RLS on, no policies (they hold OAuth tokens) | applied |
| `002_oauth_locks.sql` | `trackerapp_oauth_locks`, `…_acquire_oauth_lock` / `…_release_oauth_lock` (the cross-instance refresh lock) | service role only | applied |
| `010_appview_tables.sql` | `trackerapp_tracker_records`, `…_entry_records`, `…_challenge_records`, `…_challenge_participant_records`, the `…_challenge_leaderboard` materialized view | public read (the AppView is world-readable) | applied |
| `011_folder_tables.sql` | `trackerapp_folder_records` | public read | applied |
| `012_challenge_allowlist.sql` | `allowlist` and `visibility` on challenges; the leaderboard rebuilt to honour the allowlist | (alters) | applied |
| `013_notification_tables.sql` | `trackerapp_comment_records`, `trackerapp_notifications` | public read | applied |
| `014_social_graph_engagement.sql` | `trackerapp_follow_records`, `trackerapp_like_records`, feed indexes on entries | public read | applied |
| `014_tracker_discovery.sql` | `source_uri` / `source_did` on trackers, the `trackerapp_tracker_discovery` view (Discover) | public read | applied |
| `015_entry_auto_backfill.sql` | `auto` and `backfill` on entries (connected trackers) | (alters) | applied |
| `016_supporters.sql` | `trackerapp_supporters` (§10) | service role writes; `025` narrows the public read | applied |
| `017_leveling.sql` | `trackerapp_progress_records`, the `trackerapp_levels` view | public read | applied |
| `017_logbook.sql` | `title` on entries | (alters) | applied 2026-11-01 |
| `018_referrals.sql` | `trackerapp_referral_records`, the `trackerapp_referrals` view; levels re-cut | public read | applied |
| `019_substrate_recut.sql` | the substrate columns on trackers and entries; levels re-cut; rows of the retired NSIDs cleared | (alters) | applied 2026-11-01 |
| `020_challenge_goal_rework.sql` | `substrate`, `goal` and `template` on challenges; the leaderboard rebuilt | (alters) | applied |
| `021_moderation.sql` | `trackerapp_block_records`; `engagement` on trackers; `trackerapp_reports` | blocks public read; reports service role only (`docs/MODERATION.md`) | applied |
| `022_time_substrate.sql` | time columns; levels and the leaderboard re-cut | (alters) | applied 2026-11-01 |
| `023_game_substrate.sql` | game columns; levels re-cut | (alters) | applied 2026-11-01 |
| `024_push_reminders.sql` | `trackerapp_push_subscriptions`, `trackerapp_push_schedules` (§8) | service role only: RLS on, no policies, revoked from `anon` and `authenticated` (they hold device times) | applied 2026-11-01 |
| `025_review_fixes.sql` | the review's fixes (below) | see below | applied 2026-11-01 |

On atpota.to the project's migration history shows `014_tracker_discovery`
to `018` and `020`, `021` applied before this branch (`021` before `020`;
`017_leveling`'s objects are there, though it has no entry of its own); `017_logbook`, `019`, `022`,
`023`, `024` and `025` went in on 2026-11-01, in that order, after a rehearsal
of that exact order on a scratch Postgres. `019`'s `TRUNCATE` emptied the
AppView's tracker and entry tables (test rows of two accounts, all in the PDS);
a copy is in `trackerapp.zz_backup_20261101_tracker_records` and
`…_entry_records` (service role only): drop both once the consumer has
re-indexed.

### `025_review_fixes.sql`

One migration for every SQL change the code review asked for. In order, it:

1. narrows `trackerapp_supporters` for `anon` and `authenticated` to the
   `did` and `status` columns of active rows (the badge); every other column
   (the handle, the tier, the Stripe ids) stays with the service role;
2. re-cuts `trackerapp_levels` (the same columns and weights, still mirroring
   `src/utils/leveling.js#XP`): entries count once per (tracker, day, `auto`)
   for every substrate, follows and likes once per subject, a milestone's
   `done` is compared as jsonb so one malformed record can't make the view
   fail, and a self-referral scores nothing (in `trackerapp_referrals` too);
3. rebuilds `trackerapp_challenge_leaderboard`: one participant row per
   challenge and DID (the newest record), an allowlist that isn't an array
   read as no list, and a `score` column the app orders by;
4. adds the `trackerapp_feed_entries` view: a public entry whose tracker is
   still public (or isn't indexed), so switching a tracker off your profile
   takes its earlier entries off every feed; and replaces the feed indexes;
5. indexes `trackerapp_notifications(reason_uri)` and `(actor_did)`, so the
   consumer can delete a notification with the record behind it;
6. adds `trackerapp_inactive_accounts` (service role only) and
   `trackerapp_purge_accounts(p_dids, p_statuses, p_remember)` (EXECUTE for
   the service role only), the consumer's account purge. A deleted account
   also loses the notifications it received and its push subscriptions and
   schedules, once `024` is applied (the function looks the tables up when it
   runs, so `025` doesn't need `024`);
7. adds `trackerapp_supporters.stripe_checkout_session` (service role only),
   the Checkout Session the backend opened last for the account (§10).

**What it needs.** Everything through `023`: it alters `016`'s table and
re-creates views over `017` to `023`'s tables.

**Before what.** Apply it before deploying:

- the backend's supporter checkout. Without section 7's column every checkout
  answers `unavailable`, and the log says `Couldn't record checkout … (is
  sql/025 applied?)`;
- the frontend. It reads `trackerapp_feed_entries` and orders public standings
  by `score`; without them every feed and the public standings fail to load;
- the consumer. It calls the three-argument purge function and reads and
  clears `trackerapp_inactive_accounts`. Without them it logs `Function (apply
  sql/025) does not exist: skipping, asking again later` and drops the account
  events it saw meanwhile, so a deleted or taken-down account stays on every
  surface.

**Then refresh the leaderboard once:**

```sql
REFRESH MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard;
```

**Re-apply it after re-running an earlier migration that defines one of its
objects**, then refresh the leaderboard again. Each of these puts back an older
version:

| Re-running | Undoes |
|---|---|
| `016` | the narrowed supporters read: its "Public read access" policy comes back, so the lapsed rows' `did` and `status` show again |
| `018`, `019`, `022`, `023` | the `trackerapp_levels` counting rules (`018` also `trackerapp_referrals`) |
| `010`, `012`, `020`, `022` | the leaderboard: it is dropped and rebuilt without `score`, and the frontend's standings read fails |
| `014_social_graph_engagement.sql`, `015` | nothing that breaks: the feed indexes `025` dropped (`idx_trackerapp_entry_records_did_indexed`, `…_feed`) come back beside its own, and every entry write keeps two more indexes up to date |
| `017_leveling.sql` | nothing: after `018` it stops with an error at its levels view (it lacks the later `referrals` column), and the view stays as it was |

`trackerapp_feed_entries` is `SELECT e.*` over the entry table as it was when
`025` ran: a later migration that adds a column to
`trackerapp_entry_records` has to re-create the view.

**Test it first.** Before applying it to the shared project, run the purge
function's checks against a scratch Postgres that has `001` to `025` applied:

```bash
cd jetstream-consumer
DATABASE_URL=postgres://… npm run test:sql
```

(`test/purge-accounts.sql` runs in a transaction it rolls back.)

### Expose the schema: required before sign-in works

A new Postgres schema is invisible to the REST API until it is added under
**Dashboard → Project Settings → API → Exposed schemas** (add `trackerapp`).
That step also grants the `anon`, `authenticated` and `service_role` roles
`USAGE` on it. The backend writes the OAuth session tables through PostgREST,
so sign-in fails with `PGRST106` until the schema is exposed. It can't be done
in SQL. Every client already targets the schema: `db: { schema: 'trackerapp' }`
in the backend's and the consumer's supabase-js clients, and `schema:
'trackerapp'` in the frontend's PostgREST client.

### Connection values (Project Settings → API)

- `SUPABASE_URL` = `https://zdzjtziydmwkxbzlkwxv.supabase.co`
- **anon key** (public) → the frontend's `VITE_SUPABASE_ANON_KEY`. It is in the
  frontend bundle, so it is safe to expose. The frontend uses it only for the
  AppView reads; personal data goes through the backend.
- **`service_role` key** (secret) → the backend's `SUPABASE_SERVICE_KEY` and
  the consumer's `SUPABASE_KEY`. It bypasses RLS. Never commit it or ship it to
  a browser.

> **A fresh project of your own?** Run `001` and `002` (required for sign-in),
> then the rest in order once the AppView matters, and expose `trackerapp` as
> above. To use the `public` schema instead, drop the `trackerapp.`
> qualifiers and point every client's schema back at `public`.

## 2. OAuth signing key (backend)

The backend is a confidential OAuth client and signs its client assertions
with a private ES256 JWK:

```bash
cd backend
npm install
npm run keys      # prints OAUTH_PRIVATE_KEY_1=...; copy it into the backend env
```

The public half is published at `/jwks.json`. `OAUTH_PRIVATE_KEY_2` and `_3`
are there for rotating keys.

## 3. Deploy: two Vercel projects from this one repo

Both projects build from this repo's `main` (set each project's *Production
Branch* to `main`). They differ only in **Root Directory**, so import the repo
twice.

**Backend** (Root Directory `backend/`). The env it needs for sign-in:

| Var | Value |
|-----|-------|
| `SUPABASE_URL` | `https://zdzjtziydmwkxbzlkwxv.supabase.co` |
| `SUPABASE_SERVICE_KEY` | the `service_role` key (§1) |
| `OAUTH_PRIVATE_KEY_1` | from `npm run keys` (§2) |
| `BASE_URL` | `https://<backend-domain>`, your **stable** backend domain |
| `OAUTH_CLIENT_ID` | `https://<backend-domain>/oauth-client-metadata.json` |
| `OAUTH_REDIRECT_URI` | `https://<backend-domain>/oauth/callback` |
| `FRONTEND_URL` | `https://<frontend-domain>`, the one origin sign-in returns to |

> **Set `BASE_URL`, `OAUTH_CLIENT_ID` and `OAUTH_REDIRECT_URI` explicitly.**
> Without them they fall back to Vercel's per-deployment `VERCEL_URL` (e.g.
> `tracker-backend-abc123.vercel.app`), which changes on every deploy, so
> `client_uri` and `jwks_uri` would name a dead address and break OAuth. Vercel
> sets `NODE_ENV=production` itself; in production a private key is required.

The optional features add their own variables, each off until set:

| Feature | Variables | Where |
|---|---|---|
| Check-in reminders | `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`, `CRON_SECRET`, optional `PUSH_ENDPOINT_HOSTS` | §8 |
| Private spaces and Open Social groups | `ENABLE_SPACES`, `SPACE_SCOPES`, `GROUP_HOSTS`, `SPACES_ALLOW_INSECURE_HOSTS`, `APP_NAME` | §9 |
| Supporters | `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_MONTHLY`, `STRIPE_PRICE_YEARLY`, optional `STRIPE_PRICE_PREVIOUS` | §10 |
| Finding a `did:plc`'s PDS (reminders, spaces) | `PLC_URL` | below |

`PLC_URL` is the PLC directory the backend asks for a `did:plc`'s document
(default `https://plc.directory`). Like every host the backend calls on
someone's behalf, it must pass the outbound host rules (§11): `https`, the
default port, a public DNS name. One that fails them logs `⚠️ PLC_URL fails
the outbound host rules (https, default port, a public name), so no did:plc can
be resolved` when the backend starts, and then no reminder read and no space
read finds a `did:plc` account's PDS. `SPACES_ALLOW_INSECURE_HOSTS=true` lifts
the rules outside production, for a local PLC.

Tuning, rarely needed: `FRONTEND_SESSION_CACHE_TTL_MS` (60 s: how long an
instance trusts a session token it checked, so a sign-out on another instance
is honoured within that), `OAUTH_SESSION_CACHE_TTL_MS` (60 s, the restored
OAuth sessions an instance keeps), `OAUTH_CALLBACK_REPLAY_TTL_MS` (5 min) and
`OAUTH_CALLBACK_REPLAY_WAIT_MS` (8 s) for a callback the browser asks for
twice, and `USER_AGENT`.

**Function time limits** (`backend/vercel.json`): `api/oauth/proxy.js` runs up
to 60 s and every other function up to 30 s (the `api/**/*.js` entry). The
backend's checks (`check-spaces`, `check-push`, `check-stripe`) read the first
key that matches a file, so a function given its own limit goes above the
catch-all. The timing inside each function is built around these numbers (§11).

**Frontend** (Root Directory = repo root):

| Var | Value |
|-----|-------|
| `VITE_USE_BACKEND_OAUTH` | `true` |
| `VITE_BACKEND_URL` | `https://<backend-domain>` |
| `VITE_SUPABASE_URL` | `https://zdzjtziydmwkxbzlkwxv.supabase.co` (leave unset until the AppView is live) |
| `VITE_SUPABASE_ANON_KEY` | the anon key (the same) |
| `VITE_PATREON_URL` | optional: the Patreon page the Support sheet links to |
| `VITE_APP_URL` | optional: the frontend's own origin, for share links built where `window.location` isn't there |

Leave both Supabase variables unset until the consumer runs: unset, every
social surface says it is coming online. A placeholder or a wrong project makes
every AppView read fail instead, and a block read that fails hides other
people's profiles, trackers and check-ins (`docs/MODERATION.md` §3).

**Order** (the chicken and egg):

1. Deploy the **backend** first, so `OAUTH_CLIENT_ID` resolves to a live
   metadata document.
2. Deploy the **frontend**, with `VITE_BACKEND_URL` pointing at the backend.
3. Set the backend's `FRONTEND_URL` to the real frontend origin and
   **redeploy the backend**: the callback only returns to that origin.

**Rate-limit the sign-in routes.** Nothing in the code throttles
`/oauth/login` and `/oauth/callback` by address, and each login sends a pushed
authorization request and writes a state row. A made-up callback is answered
at once (it never waits for a replay), but add a Vercel Firewall rate-limit
rule on those two paths of the backend project (for example 30 requests a
minute per IP). The other limits live in the code: 120 `/spaces/read` calls
and 60 `/groups/host` calls a minute per person per backend instance, and 20
reports an hour per account.

## 4. Local development

```bash
npm install
npm run dev      # the frontend on http://localhost:3000
```

OAuth needs the client metadata served over HTTPS at an address the PDS can
fetch, so `client_id` can't be `localhost`. Two ways:

- **Easiest:** deploy a backend and point the local frontend at it
  (`VITE_BACKEND_URL=https://<backend-domain>`, `VITE_USE_BACKEND_OAUTH=true`).
  A backend returns a sign-in only to its one `FRONTEND_URL` origin, so use a
  backend deployment of its own for this, with
  `FRONTEND_URL=http://localhost:3000`: pointing the production one at
  localhost breaks the deployed app's sign-in.
- Or run the backend locally (`cd backend && npm run dev`, which is `vercel
  dev`) behind an HTTPS tunnel (`cloudflared`, `ngrok`) and set `BASE_URL`,
  `OAUTH_CLIENT_ID` and `OAUTH_REDIRECT_URI` to the tunnel's address.

Against a local PDS or PLC (http, a port, `localhost`), set
`SPACES_ALLOW_INSECURE_HOSTS=true` on a backend that isn't in production;
reminders and spaces refuse those hosts otherwise.

## 5. Verify the pipeline

1. Sign in with a real Bluesky handle. Your handle shows in the sidebar
   (desktop) or at the top of You (phone).
2. Make a **Yes or no** tracker (New tracker in the sidebar on desktop, New on
   Trackers on a phone) and tick it on the Trackers list. Then check that the
   records are on your PDS, not only in local state:
   - find your PDS: `https://plc.directory/<your-did>` → the `#atproto_pds`
     service endpoint;
   - `https://<your-pds>/xrpc/com.atproto.repo.listRecords?repo=<your-did>&collection=to.atpota.tracker.number`
     → the tracker;
   - `…collection=to.atpota.tracker.entry` → an entry with today's `date` and
     `value: 1`.
3. The same day, open the tracker, choose **Log** *name* and answer **Not done**
   (or answer **No, not today** in a check-in) → list again: the **same entry
   rkey** now has `value: 0` (the deterministic per-day rkey, no duplicate).
   Ticking a ticked one on the list clears the day: the entry is deleted.
4. **An amount** tracker: log a number → `value == round(input * 10^scale)`.
5. **A project** tracker: tick a step → list
   `…collection=to.atpota.tracker.project` → that record's
   `milestones[i].done` is `true` with a `doneAt` (the record still calls steps
   milestones).
6. Delete a tracker (its settings, More) → it and its entries are gone from
   `listRecords`.

After a sign-in, the backend has written a session row (service role only):
`select sub, updated_at from trackerapp.trackerapp_oauth_sessions order by updated_at desc limit 5;`
in the Supabase SQL editor (the anon key can't read this table).

## 6. AppView / consumer (the social phase)

`jetstream-consumer/` is authored and tested but not deployed. It subscribes
to Jetstream, writes every public `to.atpota.tracker.*` record of the 16 NSIDs
in its registry (`src/collections.js`) into the `trackerapp_*` tables, derives
the notifications, and purges an account that is deleted, taken down,
suspended or deactivated. When the social phase lands:

1. **Apply the SQL through `025`** (§1). The consumer drops the rows of a
   table that doesn't exist (and asks about it again every minute), keeps the
   rows that need a column a migration hasn't added yet in its buffer (at most
   `MAX_BUFFERED_ROWS`, 20000, the oldest dropped past that), and without
   `025` drops the account purges.
2. **A long-running host** (a VPS under systemd, Fly, Railway), not Vercel: it
   holds a WebSocket. `jetstream-consumer/README.md` (Deploy) has the systemd
   steps for running it beside anisota's consumer on the same droplet, in its
   own directory, with `tracker-jetstream.service`.
3. **The env.** Copy `jetstream-consumer/.env.example` to `.env`. Only
   `SUPABASE_URL` and `SUPABASE_KEY` (the service-role key) are required;
   every other line is commented out at its default. The unit file sets
   `NODE_ENV=production`.
4. **Dry run first:** `npm run dry-run` reads the firehose and maps every
   record but writes nothing. Then `npm start` (or the unit) for real.
5. **Check native JSONB:**
   `select record->>'name' from trackerapp.trackerapp_tracker_records limit 5;`
   returns bare names, not quoted strings.
6. **Backfill** what was written before the consumer started:
   `node src/backfill.js` (every DID the AppView has seen), or with handles or
   DIDs as arguments; `DRY_RUN=true` to only look. It replays `listRecords`
   through the same mapper, is safe to re-run (a re-run leaves `indexed_at`,
   the feeds' order, alone), and restores an account the consumer purged and
   couldn't read back, at its records' own times.

**Accounts.** An account event (deleted, taken down, suspended, deactivated)
purges every row the account wrote and the notifications it caused, through
`trackerapp_purge_accounts`; a deleted account also loses the notifications it
received and its reminders. Every other status is remembered in
`trackerapp_inactive_accounts`, and when the account is active again its repo
is read back from its PDS, with the rows at their own time. A minute after
start and every 6 hours, the remembered *deactivated* accounts are asked about
at their own PDS (`com.atproto.sync.getRepoStatus`) and the active ones read
back, which covers a restart and an activation the firehose never delivered.
Taken-down and suspended accounts wait for their own event or
`node src/backfill.js <did>`. Each sweep logs one `Inactive accounts swept`
line with its counts.

The knobs for this, all optional (defaults in `.env.example` and
`src/config.js`):

| Var | Default | What |
|---|---|---|
| `ACCOUNT_STATE_TTL_MS`, `ACCOUNT_STATE_MAX` | 1 h, 100000 | how long, and for how many DIDs, the last account event is kept to order the next |
| `READBACK_RETRY_MS` | 30000 | the wait between read-back attempts (times the attempt number) |
| `READBACK_WRITE_WAIT_MS` | 300000 | how long a read-back waits for its rows to be written |
| `READBACK_RECHECK_MS`, `READBACK_RECHECK_ROUNDS` | 10 min, 6 | after a read-back gives up, when and how many more times it is tried (0: never) |
| `READBACK_CONCURRENCY` | 4 | read-backs at once, and the sweep's asks at once |
| `READBACK_ATTEMPT_MS` | 10 min | how long one read-back attempt may list a repo before it counts as failed (a listing also ends at a cursor its PDS gave before); `backfill.js` has no such limit |
| `INACTIVE_SWEEP_MS`, `INACTIVE_SWEEP_MAX` | 6 h, 500 | how often the remembered deactivated accounts are asked about, and at most how many a sweep (0 turns the sweep off) |
| `ALLOW_INSECURE_REPO_HOSTS` | false | development only; see below |

**The host rules.** Read-backs, `backfill.js`, the sweep and the handle checks
call a DID's `did:web` host, the PDS its document names and a claimed handle's
host only over `https` on the default port, at a DNS name that isn't local and
resolves only to public addresses, with no redirects and bodies capped at
5 MB (`src/outbound.js`, the same rules as the backend's). A host that fails
them is never called: its account isn't read back, and its handle is stored as
`unknown`. `ALLOW_INSECURE_REPO_HOSTS=true` lifts them for a local PDS. It is
ignored when `NODE_ENV=production`, and the log says so: never rely on it on
the droplet.

`jetstream-consumer/README.md` has the rest: the registry, the ordering and
cursor rules, the tests (`npm test`, `npm run test:sql`) and every variable.

## 7. Troubleshooting

- **Sign-in hangs on the backend domain ("waiting for…", never redirects), or
  `/jwks.json` answers 500.** The OAuth client failed to initialize, almost
  always from bad client-metadata env; the function log says `Failed to
  initialize OAuth client`, and `/oauth/session`, `/oauth/proxy` and
  `/oauth/upload-blob` answer `503 VALIDATION_TRANSIENT_ERROR` (the app keeps
  the saved session and tries again). Open
  `https://<backend>/oauth-client-metadata.json`: `client_id`, `client_uri`
  and `jwks_uri` must all be absolute `https` URLs on the backend's host. Set
  `OAUTH_CLIENT_ID`, `OAUTH_REDIRECT_URI` and `BASE_URL` with the `https://`
  scheme (a missing scheme defaults to https, but set it). `client_id` must
  equal `<BASE_URL>/oauth-client-metadata.json`, and `redirect_uris[0]` must be
  `<BASE_URL>/oauth/callback`, on the same host.
- **Sign-in returns `Invalid redirect_uri. Must be an allowed frontend URL.`**
  The backend's `FRONTEND_URL` must equal the origin the app is loaded from
  (e.g. `https://<frontend>.vercel.app`). The frontend sends the page's own
  address as the return target (its path and a one-time `?signin=` nonce, on
  its origin), and the backend allows only `FRONTEND_URL`'s origin. Fix it and
  redeploy the backend.
- **Sign-in comes back, but the app is still signed out** (the address loses
  its `?session=&did=` and nothing else happens). The app takes a session only
  from a sign-in this browser started in the last 15 minutes: `signIn()` keeps
  a nonce in local storage and the return must carry it back as `?signin=`
  (`oauth-client-backend.js`). A return opened in another browser or profile,
  after the site's storage was cleared, or more than 15 minutes later is
  refused on purpose; sign in again from the same browser. A backend that
  dropped the return address's own query would lose the nonce too: the
  callback adds `session` and `did` to that address and keeps its query
  (`backend/api/oauth/callback.js`).
- **A failed sign-in comes back with `?error=<code>&error_description=…`.** The
  callback sends a failed sign-in back to the page it started from (its
  `?signin=` nonce kept): `access_denied` (the person cancelled at their host),
  `expired` (the link was already used, or is past its hour), `invalid_scope`
  (the host refused the scope even without spaces), otherwise the host's own
  OAuth code or `server_error`. A login that can't start (an unknown handle, a
  client that didn't initialize) does the same from `/oauth/login`, with the
  reason in `error_description`. A script that sends `Accept:
  application/json` gets JSON.
- **Sign-in fails with a PostgREST `PGRST106` "schema must be one of…".** The
  `trackerapp` schema isn't exposed (§1).
- **The backend's `/` shows Vercel's `404: NOT_FOUND`.** Expected: there is no
  `/` route. Health-check `/oauth-client-metadata.json` or `/jwks.json`.
- **Every checkout comes back "Couldn't start checkout".** `sql/025` isn't
  applied (the log names it), or Stripe or Supabase didn't answer within 25 s
  (§10).
- **The Reminders switch says the server isn't set up.** `/push/config`
  answers `configured: false`: one of the §8 variables, Supabase or the
  `web-push` package is missing (the backend log lists which). A deploy refused
  on the Hobby plan over `"*/5 * * * *"`: see §8 step 4.
- **Reminders stopped on one device.** Notification permission was revoked or
  the push service expired the subscription (the next send deletes it).
  Opening that check-in's setup on the device shows the switch's real state;
  turn it on again.
- **`/push/send` reports `skipped.budget` often.** The run ran out of its 30 s
  (§8): those reminders go out on the next run. If it keeps happening, the run
  needs more time or more concurrency (a code change: `lib/push.js`).
- **Spaces are on, but Private spaces says sign in again.** The session was
  granted before `ENABLE_SPACES` was set, or before a declaration it needs was
  published: `/oauth/session`'s `capabilities.spaceTypes` reads the scope the
  session actually holds. Signing out and in again asks for it. If it then says
  the account's sign-in server doesn't allow this yet, that server refused the
  space grants and the sign-in fell back (§9).

## 8. Check-in reminders (web push): optional

A device can turn on reminders for a check-in at set times or random moments
(the Reminders switch on `/check-ins/:id`), so it is reminded when the app is
closed. Design: `docs/design/reminders.md`. It is **env-gated**: until every
step below is done, `/push/config` answers `configured: false`, the switch says
"Reminders aren't set up on this app's server yet", and nothing else changes.

**What turning it on shares.** The device sends that check-in's times (or its
random window), days and time zone to the backend, which keeps them in two
private tables (service role only, like the moderation reports). That is the
one exception to decision D-1's "times stay on the device" (its note), and the
switch says so. Nothing goes to the user's PDS.

1. **Apply the migration.** Run `sql/024_push_reminders.sql` in the Supabase
   SQL editor. It creates `trackerapp_push_subscriptions` and
   `trackerapp_push_schedules` with RLS on, no policy, and privileges revoked
   from `anon` and `authenticated`.
2. **Generate the VAPID keys and a cron secret.**
   ```bash
   cd backend
   npm run vapid      # prints VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT, CRON_SECRET
   ```
   (The same format as `npx web-push generate-vapid-keys`.) Keep the private
   key and the secret secret. A new key pair later strands the existing
   subscriptions; devices subscribe again when someone next opens a check-in's
   setup.
3. **Set the backend env** (the `backend/` Vercel project):

   | Var | Value |
   |-----|-------|
   | `VAPID_PUBLIC_KEY` | from `npm run vapid` (public: browsers subscribe with it) |
   | `VAPID_PRIVATE_KEY` | from `npm run vapid` (secret) |
   | `VAPID_SUBJECT` | `mailto:you@yourdomain` or an `https://` URL: a contact for the push services |
   | `CRON_SECRET` | from `npm run vapid` (secret): the Bearer token `/push/send` requires |
   | `PUSH_ENDPOINT_HOSTS` | optional: more push-service host suffixes, comma-separated (FCM, Mozilla, Apple and Windows are built in; any other endpoint is refused) |
   | `PLC_URL` | optional: the PLC directory (§3), shared with spaces |

   The frontend needs nothing new: it reaches the backend through
   `VITE_BACKEND_URL`.
4. **The scheduler.** Something has to call `/push/send` every 5 minutes.
   `backend/vercel.json` ships **without** a `crons` block on purpose: on the
   Hobby plan a cron may run at most once a day and a more frequent one fails
   the deploy, and this backend is the BFF every sign-in goes through. The
   default is an outside scheduler (a GitHub Actions `schedule`,
   cron-job.org, a VPS crontab):
   ```bash
   curl -fsS -H "Authorization: Bearer $CRON_SECRET" https://<backend-domain>/push/send
   ```
   On a paid plan (Pro or above) a Vercel cron works instead: add this to
   `backend/vercel.json`, after `rewrites` (Vercel runs crons on production
   deployments only, and sends `CRON_SECRET` as the Bearer token itself):
   ```json
   "crons": [{ "path": "/api/push/send", "schedule": "*/5 * * * *" }]
   ```
   Until a scheduler calls it, nothing is sent, though the switch can already
   be turned on.
5. **Redeploy the backend** (it installs `web-push`), then check
   `https://<backend-domain>/push/config` → `{"configured": true, "publicKey": "B…"}`.
   If it says `false`, the backend log names what is missing (never the
   values).
6. **Try it.** Install the app (on iPhone and iPad web push works only from a
   home-screen app, iOS 16.4 or later), open a check-in at set times, turn on
   **Remind me on this device** and allow notifications. At its next time a
   notification reads "Time for your evening check-in" and opens the check-in.
   `select checkin_id, next_due_at from trackerapp.trackerapp_push_schedules;`
   shows what is scheduled.

**What a run does.** It takes up to 200 due rows, 6 at a time, and for each
account reads its DID document (from `PLC_URL`, or the `did:web` host), then
asks its PDS whether the account is active (`com.atproto.sync.getRepoStatus`)
and reads the public check-ins record, then the occurrence record. Every one
of those requests keeps to the outbound host rules (§11), with 4 s and 1 MB
each. A PDS the rules refuse is never asked, and that account's reminders
still go out, since a read that couldn't be made never stops one (so a
check-in paused or deleted there isn't seen). A deactivated,
taken-down or suspended account gets no reminder; its schedule stays and moves
on, for when the account comes back.

The run fits the function's 30 s: every read gives up 15 s after the run
started and no row starts after that; a reminder is claimed only while the
claim, the 8 s send and the store call after it still end by 27 s. A row left
unclaimed stays due for the next run, 5 minutes on, and a moment more than 30
minutes late is skipped, not sent. The answer is counts only:
`{ success, due, sent, gone, failed, skipped: { reason: n } }`, where the
reasons are `claimed`, `late`, `changed`, `paused`, `done`, `missing`,
`deleted`, `inactive`, `orphan` and `budget` (no time left this run).

**Rows go away** when the device turns the reminder off (also when its
notifications are blocked, or when this server says reminders are off:
turning one off needs only Supabase), when the account signs out
(`/oauth/logout` deletes every subscription of the account, as it ends every
session), when a push service says the subscription is gone (404 or 410), when
the public check-ins record stops listing the check-in (it is never reminded
about from then on; the row goes after a day, so a schedule ahead of the
device's outbox isn't lost), and when the consumer purges a deleted account
(`sql/025`; only once the consumer is deployed).

**Checks.** `cd backend && npm run check` runs `scripts/check-push.mjs` among
the others: the schedule maths, the random moments against the app's, the send
run's clock and skip reasons, and the host rules on its reads; with `web-push`
installed it also signs and encrypts a test push with a generated key pair.

## 9. Private spaces and Open Social groups (atproto Spaces): optional, alpha

A record written into a space is not on the firehose, so no relay or AppView
sees it. It is access control, not encryption: the account's host, the space's
host and every app a member signs in to read it in the clear. Design and
behaviour: `docs/SPACES.md`. The app speaks the **October 29 2026 spaces
alpha** (`0.0.0-spaces-alpha-20261029171913`): Bluesky's spaces-alpha PDS and
Open Social group hosts such as opensocial.fyi. A host on an older alpha
answers with refusals the app words as "can't reach it now".

Three kinds of space, one lexicon each (`lexicons/`):

| Space type | What it is | Who reads it |
|---|---|---|
| `to.atpota.tracker.personal` | your private trackers (skey `self`) | only you |
| `to.atpota.tracker.group` | a group made in the app (skey a TID) | the people its owner added |
| `to.atpota.tracker.hostedGroup` | the app's space in an Open Social group (skey `self`) | whoever the group's admins choose (its members, at first); the group's host keeps a copy |

Everything here is **env-gated** and off by default. Until `ENABLE_SPACES` is
set, sign-in asks for nothing new and the app offers no private space.

### Backend env

| Var | Value |
|-----|-------|
| `ENABLE_SPACES` | `true` turns spaces on (the master switch). Unset: off; the proxy answers every space method `501 MethodNotImplemented`, and `/spaces/read` and `/groups/host` answer `404 not_configured`. |
| `SPACE_SCOPES` | `typed` (the default, and the only production setting) or `wildcard` (development, or an authorization server that can't resolve lexicons). Anything else logs a warning and uses `typed`. |
| `GROUP_HOSTS` | Open Social group hosts, comma-separated `https://` origins. Unset means `https://opensocial.fyi` while spaces are on; empty, `off`, `none` or `false` turns Open Social groups off. An entry that isn't a plain https origin (a path, a query, a port, a local name) is skipped with a warning. |
| `SPACES_ALLOW_INSECURE_HOSTS` | `true` lets the backend call `http://`, ports, `localhost` and private addresses (the space reads, the group host calls, `PLC_URL` and the reminder reads), **for local development only**. Ignored, with a warning, when `NODE_ENV=production`. Never set it on a deployment. |
| `PLC_URL` | optional: the PLC directory for a `did:plc` (§3; the same variable as reminders). |
| `APP_NAME` | optional: the name a group host shows for the space the app adds to a group (default `[App name]`, decision D-14). |

**What each scope form asks for.** `typed` adds one grant per space type, with
no collections:

```
space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete
space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete
space:to.atpota.tracker.hostedGroup?authority=*      (only while GROUP_HOSTS names a host)
```

The authorization server resolves each named type as a published
`"type": "space"` lexicon when it asks for consent, and fills in the
declaration's collections when it issues (and refreshes) the token. That is
why the lexicons must be published first (below). `wildcard` asks instead for
one `space:*?authority=*` grant naming the collections itself: it lets the app
read every space you can read, and create, re-policy or delete every space you
own, in any app. The backend's proxy and `/spaces/read` refuse every space type
but the three, so the app never uses that breadth, but the grant is that wide,
and the Private spaces setting says so when it is on.

`transition:generic` grants no space access; it does cover the service auth the
group host calls use, so no `rpc:` scope is needed.

### Deploy, in this order

1. **Publish the lexicons.** `scripts/publish-lexicons.mjs` writes every
   `lexicons/*.json` (27 today, among them the space declarations `personal`,
   `group` and `hostedGroup`, and `membership`, which the group declaration
   lists) into a publishing account's public repo as
   `com.atproto.lexicon.schema` records, the rkey each lexicon's NSID;
   re-running replaces them.
   ```bash
   node scripts/publish-lexicons.mjs --dry-run      # validate and print; needs no account, writes nothing
   LEXICON_HANDLE=<publisher handle> LEXICON_APP_PASSWORD=<app password> \
     node scripts/publish-lexicons.mjs              # publish
   ```
   Use an app password, never the account password. The script finds the
   account's DID from the handle's `https://<handle>/.well-known/atproto-did`
   (not its DNS record), then its PDS from the DID document (`PLC_DIRECTORY`
   names another PLC directory). When that doesn't work, pass the DID as
   `LEXICON_HANDLE`, or set `LEXICON_PDS` (an `https://` origin). No check or
   build runs this script: it writes to a real account.
2. **Add the DNS records it prints**, one per NSID authority, naming the
   publishing account's DID:
   ```
   _lexicon.tracker.atpota.to            TXT  "did=<publisher did>"
   _lexicon.dashboard.tracker.atpota.to  TXT  "did=<publisher did>"
   ```
   Every space type and `membership` resolve through the first; the second is
   the board widget record's (spaces don't need it). Wait until they resolve
   (`dig TXT _lexicon.tracker.atpota.to`). Authorization servers cache
   lexicons for a few minutes, and a token's collections come from the
   declaration as published: a declaration changed later (a new collection)
   reaches tokens only after that cache turns over and the token refreshes,
   so publish such a change before the code that writes the new collection
   ships.
3. **Turn spaces on**: set `ENABLE_SPACES=true` on the backend (leave
   `SPACE_SCOPES` unset for `typed`) and redeploy it. If a typed declaration
   can't be resolved, a Bluesky authorization server refuses the sign-in with
   `invalid_scope`; the backend then signs that person in once more without
   spaces (below), so sign-in keeps working while spaces don't.
4. **Deploy the frontend.** Joining a group writes
   `to.atpota.tracker.membership`, which a token can write only once the group
   declaration that lists it was published (step 1) and the token was issued
   after that.
5. **Existing sessions** keep the scope they were granted. Anyone signed in
   before step 3 signs out and in again to get the space grants; the Private
   spaces setting tells them to.

### When an authorization server refuses spaces

A refusal shows up at the authorization page (the callback receives
`error=invalid_scope`), when the token is issued (`invalid_request` naming a
lexicon), or already at PAR. In every case the backend starts the sign-in once
more with the base scope only (`/oauth/login?…&spaces=off`), keeping the
person's handle, the page they started on and its `?signin=` nonce. A sign-in
that already left spaces out is never retried, so this can't loop. Only a
refusal of the grants themselves is remembered (400 days, until the next
sign-in): the session then reports `capabilities.spacesRefused`, and the app
says the account's sign-in server doesn't allow private spaces yet, without
telling them to sign in again. A declaration the server couldn't look up (a
DNS blip, the publishing PDS down) is remembered as nothing: the session reads
as not granted, which says to sign in again.

`/oauth/session` reports, from the scope the session was actually granted:
`spaces`, `spaceTypes: { personal, group, hostedGroup }`, `spacesEnv`,
`spacesRefused`, `groups` (hostedGroup granted and a group host configured),
`spacesWildcard` and `groupHosts` (their names). When the granted scope
couldn't be read it adds `scopeUnknown: true`, with the scope fields `null`
rather than `false`.

### Open Social groups

With spaces on and `GROUP_HOSTS` naming a host, the app can show the groups a
person is in there, and a member of a group who holds its `space.create` can
add the app to it: the host makes
`at://<group>/space/to.atpota.tracker.hostedGroup/self`, readable by the
group's members, with nothing written as the group. The backend calls a host
with standard service auth minted by the person's own PDS, only for
`getActorGroups`, `getGroup` and `createSpace` (`POST /groups/host`), and only
on the configured hosts. Asking a host tells it who the person is and that
they use this app, so the app asks only after the person turns the lookup on
(Look them up on Groups and challenges, or Private spaces; per device, and off
until then: decision D-30, a default pending the owner), for a group their own
PDS already lists, or for a group link they chose to open.

The group's host keeps a copy of everything in its spaces, and the group's
admins decide who can read it; they can open it to anyone. The app reads the
space's access each time it asks the host about the group, and while anyone
can read it never offers the group for a new tracker or challenge; a tracker
of yours already there still takes your logs, and says anyone can read them
(decision D-29, the default the code ships with, pending the owner).

### Check

`cd backend && npm run check` runs `scripts/check-spaces.mjs` among the
others: the credential's did:key and RFC 9421 signature (verified as the PDS
verifies it), the refusal codes, the cache and its single retry, paging and
the caps, the backend's copy of each declaration's collections against
`lexicons/`, the outbound host rules, the proxy's allow-list and timing,
`vercel.json`'s limits, the group host calls, the scope strings and per-type
coverage, and the sign-in fallback, all against fakes, with no network. Its
cross-checks against `@atproto/crypto` (a dev dependency) are skipped without
`npm install`.

## 10. Supporters (Stripe): optional

The Support the app row and its sheet, the checkout rules and the return
codes: `docs/SUPPORTERS.md`. To set it up:

1. **SQL:** `016_supporters.sql`, then `025_review_fixes.sql` (§1). Checkout
   records each Checkout Session in `025`'s column, and without it every
   checkout answers `unavailable`.
2. **Stripe dashboard:** two recurring prices (monthly, yearly); a webhook
   endpoint at `https://<backend-domain>/api/stripe/webhooks` for
   `customer.subscription.created`, `.updated` and `.deleted`; the Customer
   Billing Portal turned on.
3. **Backend env:**

   | Var | Value |
   |-----|-------|
   | `STRIPE_SECRET_KEY` | `sk_…`. Unset: every Stripe endpoint answers 503 and the sheet offers Patreon only (if `VITE_PATREON_URL` is set) |
   | `STRIPE_WEBHOOK_SECRET` | `whsec_…`, the webhook endpoint's signing secret. Required: without it the webhook refuses every event with a 503 (Stripe keeps retrying), so no badge ever turns on |
   | `STRIPE_PRICE_MONTHLY`, `STRIPE_PRICE_YEARLY` | the two `price_…` ids; the frontend posts only the plan's name |
   | `STRIPE_PRICE_PREVIOUS` | optional: prices a plan used before, comma-separated `plan:price_…` pairs (`monthly:price_old`). Set it whenever you change a `STRIPE_PRICE_*`, or a checkout opened on the old price and paid after the change never gets a badge. Never offered at checkout |

   `FRONTEND_URL` (already set) is where Stripe returns people: `/settings`.

The Stripe routes are served at `/api/stripe/*` (no rewrite), within the 30 s
every function but the proxy has.

## 11. What the backend calls, and its limits

**The outbound host rules** (`backend/lib/config.js#outboundUrl`,
`lib/spaces.js#safeFetch`). Every host the backend calls on someone's behalf
for spaces (a space's authority, each writer's PDS, a DID document's host), for
an Open Social group host, and for reminders (a DID document's host, the PDS it
names, `PLC_URL`) must be `https` on the default port, at a DNS name (no IP
literal, no single-label name, no `localhost`, `.local`, `.internal`, `.lan`,
`.home.arpa`, `.localdomain` or `.onion`) whose addresses are all public (no
loopback, private, link-local, CGNAT, multicast or reserved address), with no
credentials in the URL. No redirect is followed, and each request has a
timeout and a byte cap. `SPACES_ALLOW_INSECURE_HOSTS=true` lifts the rules
outside production. The backend's calls to the signed-in person's own PDS go
through their OAuth session instead.

**Restoring a session** (`backend/lib/restore.js`). `/oauth/proxy`,
`/oauth/session`, `/oauth/upload-blob`, `/spaces/read` and `/groups/host`
restore the person's OAuth session with three tries, 800 ms and then 1600 ms
apart. Still none after every try is `401 OAUTH_SESSION_MISSING`
(`/oauth/session` answers 200 with `oauthSessionMissing: true`), and the app
asks to sign in again. (A session store read that fails for a moment looks
like a miss, which is why there are three tries.) A try that couldn't tell (a
timeout, the network, the authorization server answering 5xx, 408 or 429
during a refresh, or an OAuth client that didn't initialize) is `503
VALIDATION_TRANSIENT_ERROR`: try again, never a sign-out. A wait that would leave under 2 s before the endpoint's own deadline
isn't started, and that answers the 503 too. The deadlines: the proxy 58 s,
`/oauth/upload-blob` and `/groups/host` 25 s, `/spaces/read` 20 s;
`/oauth/session` has none of its own.

**The proxy** (`/oauth/proxy`, 60 s). It forwards only the methods the app
makes: the repo methods and `app.bsky.actor.getProfile`, and the space methods
for the app's three space types; never a method that mints a token for another
service. A space call gets 20 s on the person's PDS, and
`com.atproto.space.clearRecords` 55 s; every space call is given up on 58 s
after the request came in, so the answer still goes out, and one with under
1 s left isn't made (503 `VALIDATION_TRANSIENT_ERROR`). After an `Invalid
token` the proxy waits 1.2 s and restores the session again only while 3.2 s
remain before the 58 s; otherwise it answers the 503. A restore try itself,
and a repo or profile call, have no timeout of their own and can run to the
function's 60 s. The browser gives up on a proxy call after 30 s (on
`clearRecords` after 120 s), on `/spaces/read` and `/groups/host` after 45 s,
and on an upload after 120 s.

**`/spaces/read`** (30 s function). It mints a space credential per person and
space (a fresh P-256 key each time, kept in memory on that backend instance
only). A credential lives 600 s by default and 3600 s at most, as its own
`exp` says; it is reused until a minute before that `exp`, and taken as 600 s
when it names none (`lib/spaces.js`, `CREDENTIAL_MARGIN_MS`,
`DEFAULT_CREDENTIAL_LIFE_S`). The read then lists the space's writers from its
authority and each writer's records from their own PDS. One read has 20 s from
the request's start; writers not finished by then are named `timeout` and the rest comes
back. A read makes at most 200 calls (8 at a time), 10 s and 5 MB each, and
returns at most 20,000 records and about 3.5 MB of them (a Vercel function
answers 4.5 MB at most), from at most 1000 writers. The calls, records and
bytes are split into equal shares between the writers, so a slow or heavy
member never crowds out the others, and every writer cut short is named with
a code. Errors come back as codes, never a host's text. A person may make 120
reads a minute per backend instance. Signing out drops that instance's
credentials for the account; another instance's end on their own.
`docs/SPACES.md` has the request and answer shapes and the failure codes.

**`/groups/host`** (30 s function; its session restores have 25 s). Only
`getActorGroups`, `getGroup` and `createSpace`, only to the hosts in
`GROUP_HOSTS`, under the host rules, 60 calls a minute per person per
instance. A host whose `/.well-known/did.json` can't be read fails alone; the
other hosts are still asked.

**Reminders** (`/push/send`, 30 s). Every read keeps to the host rules, with
4 s and 1 MB per request, best effort: a read that fails never stops a
reminder. The run's clock is in §8.

**Stripe** (`/api/stripe/*`, 30 s). Each Stripe request is given up on after
8 s without an answer and tried once more, so one call takes about 17 s at
most. Checkout and Manage answer within 25 s whatever Stripe or Supabase is
doing: when they haven't finished, a form POST gets a 303 back to
`/settings?support=error&reason=unavailable`, a Bearer caller a 503 JSON
(`docs/SUPPORTERS.md`). The webhook has no such deadline: one event can make
up to three Stripe calls, which can pass 30 s, and Stripe then sends the event
again (handling it twice changes nothing).
