# Setup & deployment

This app has three runtimes — the **frontend** (this repo root), the **BFF
backend** (`backend/`), and the **Jetstream consumer** (`jetstream-consumer/`,
deferred to the social phase) — plus **Supabase**.

## Status — what's done, what's left

- ✅ **Code is on `main`** — frontend (repo root), BFF backend (`backend/`), and the
  Jetstream consumer (`jetstream-consumer/`) all live in this repo; deploy from `main`.
- ✅ **Supabase schema is applied** to the shared **atpota.to** project
  (ref `zdzjtziydmwkxbzlkwxv`). All objects live in a dedicated **`trackerapp`
  Postgres schema** (e.g. `trackerapp.trackerapp_oauth_sessions`), coexisting with
  Anisota (`public`) and the aturi app (`aturi`). Nothing more to run there. (Details in §1.)
- ▢ **Expose the `trackerapp` schema** in the dashboard (API → Exposed schemas).
  This is **required before login works** — the backend reaches its tables through
  PostgREST, which ignores un-exposed schemas. Can't be done in SQL (§1).
- ▢ **Generate the backend OAuth signing key** (§2).
- ▢ **Grab the Supabase `service_role` key** from the dashboard for the backend (§1).
- ▢ **Deploy two Vercel projects** — backend first, then frontend — with env vars (§3).
- ▢ **Backfill** the backend's `FRONTEND_URL` once the frontend domain exists, redeploy (§3).
- ▢ **Verify** login + a write reaching your PDS (§5).
- ▢ **Reminders** (optional): VAPID keys, `CRON_SECRET`, `sql/024`, the cron (§8).
- ▢ **Private spaces and groups** (optional, alpha): publish the lexicons, the
  `_lexicon` DNS record, then `ENABLE_SPACES` (§9). Order matters.

The consumer / AppView (§6) stays deferred until the social phase.

## 1. Supabase — ✅ schema applied (shared `atpota.to` project)

Already applied by migration to project `zdzjtziydmwkxbzlkwxv`. All objects live in
a dedicated **`trackerapp` schema** (object names keep the `trackerapp_` prefix,
matching the `aturi.aturi_*` convention); RLS verified on every table.

| Migration | Objects (in schema `trackerapp`) | RLS |
|-----------|----------------------------------|-----|
| `sql/001_oauth_tables.sql` | `trackerapp_oauth_sessions`, `…_oauth_state`, `…_frontend_sessions` (+ `…_update_updated_at_column` trigger fn) | on, **no policies** → service-role only (these hold OAuth tokens) |
| `sql/002_oauth_locks.sql` | `trackerapp_oauth_locks` (+ `…_acquire_oauth_lock` / `…_release_oauth_lock` fns) | on, no policies → service-role only |
| `sql/010_appview_tables.sql` | `trackerapp_tracker_records`, `…_entry_records`, `…_challenge_records`, `…_challenge_participant_records`, `…_challenge_leaderboard` (matview) | on + **public SELECT** (AppView is world-readable) |
| `sql/011_folder_tables.sql` | `trackerapp_folder_records` (folders/groups) | on + public SELECT |
| `sql/012_challenge_allowlist.sql` | adds `allowlist`/`visibility` cols to `…_challenge_records`; rebuilds `…_challenge_leaderboard` to enforce the allowlist | (alters existing) |
| `sql/013_notification_tables.sql` | `trackerapp_comment_records`, `trackerapp_notifications` (consumer-derived) | on + public SELECT |
| `sql/014_social_graph_engagement.sql` | `trackerapp_follow_records`, `trackerapp_like_records` (+ feed indexes on `…_entry_records`): the follow graph and likes behind Friends | on + public SELECT |
| `sql/024_push_reminders.sql` | `trackerapp_push_subscriptions`, `trackerapp_push_schedules` (check-in reminders, §8) — **not applied yet** | on, **no policies**, revoked from anon/authenticated → service-role only (they hold device times) |

> **`011`–`014` are ✅ applied** to the shared `atpota.to` project (idempotent, so
> safe to re-run; run in order if applying to a fresh project — `010` first). `014`
> adds the follow graph and like tables behind Friends, and the entry feed
> indexes. The frontend features these back (folders, challenge allowlist,
> notifications, comments, Friends' Following and All feeds, follows, likes)
> still degrade gracefully until the **consumer is deployed** (to populate the
> tables) and the **`trackerapp` schema is exposed** in the API for the
> frontend to read them. The
> `…_challenge_leaderboard` matview needs a `REFRESH` (or pg_cron) once participant
> data exists.

### Expose the schema — ▢ required before launch

A new Postgres schema is invisible to the REST/JS API until you add it to
**Dashboard → Project Settings → API → Exposed schemas** (add `trackerapp`). That
step also grants the `anon` / `authenticated` / `service_role` roles `USAGE` on the
schema. **This isn't only a social-features thing** — the backend writes the OAuth
session tables through PostgREST too, so login fails with `PGRST106` until the
schema is exposed. It can't be done in SQL. (Fine to leave until launch while the
app is dormant.) The client code already targets the schema (see §3 / the
`db: { schema: 'trackerapp' }` option in each `createClient`).

### Connection values (from Project Settings → API)

- `SUPABASE_URL` = `https://zdzjtziydmwkxbzlkwxv.supabase.co`
- **anon key** (public) → frontend `VITE_SUPABASE_ANON_KEY`. Safe to expose; it's
  embedded in the frontend bundle. Only needed once the AppView/consumer is live
  (social phase) — the frontend reads personal data through the BFF, not Supabase.
- **`service_role` key** (secret) → backend `SUPABASE_SERVICE_KEY`. Copy it from
  the dashboard; the backend uses it to read/write the session + lock tables
  (it bypasses RLS). **Never commit it or expose it client-side.**

> **Starting a fresh, dedicated project instead?** Run `sql/001` + `sql/002`
> (required for auth) and `sql/010` (AppView; optional until the consumer runs) in
> the SQL editor, in order. Each file does `CREATE SCHEMA IF NOT EXISTS trackerapp`
> and creates its objects there, then you expose `trackerapp` as above. If you'd
> rather use the `public` schema in a project of your own, drop the `trackerapp.`
> qualifiers and set each client's `db.schema` back to `public`.

## 2. OAuth signing key (backend) — ▢ remaining

The confidential client signs with a private JWK. Generate one:

```bash
cd backend
npm install
npm run keys      # prints OAUTH_PRIVATE_KEY_1=... — copy it into the backend env
```

## 3. Deploy — two Vercel projects from this one repo — ▢ remaining

Both projects build from this repo's **`main`** branch — set each Vercel project's
*Production Branch* to `main`. They differ only in **Root Directory** (below), so
import the same repo twice.

**Backend** (Vercel project, **Root Directory = `backend/`**). Env:

| Var | Value |
|-----|-------|
| `SUPABASE_URL` | `https://zdzjtziydmwkxbzlkwxv.supabase.co` |
| `SUPABASE_SERVICE_KEY` | `service_role` key (from §1) |
| `OAUTH_PRIVATE_KEY_1` | from `npm run keys` |
| `BASE_URL` | `https://<backend-domain>` — your **stable** backend domain |
| `OAUTH_CLIENT_ID` | `https://<backend-domain>/oauth-client-metadata.json` |
| `OAUTH_REDIRECT_URI` | `https://<backend-domain>/oauth/callback` |
| `FRONTEND_URL` | `https://<frontend-domain>` (allowed redirect target) |

Private spaces and Open Social groups add their own variables, all off by
default: `ENABLE_SPACES`, `SPACE_SCOPES`, `GROUP_HOSTS` (§9).

> **Set `BASE_URL`, `OAUTH_CLIENT_ID`, and `OAUTH_REDIRECT_URI` explicitly** to your
> stable backend domain. If you don't, they fall back to Vercel's per-deployment
> `VERCEL_URL` (e.g. `tracker-backend-abc123.vercel.app`), which changes on every
> deploy — that would make `client_uri` and `jwks_uri` (derived from `BASE_URL`)
> point at a dead URL and break OAuth. `NODE_ENV=production` is set by Vercel
> automatically (it's also what enforces "a private key is required").

**Frontend** (Vercel project, Root Directory = repo root). Env:

| Var | Value |
|-----|-------|
| `VITE_USE_BACKEND_OAUTH` | `true` |
| `VITE_BACKEND_URL` | `https://<backend-domain>` |
| `VITE_SUPABASE_URL` | `https://zdzjtziydmwkxbzlkwxv.supabase.co` (optional until social) |
| `VITE_SUPABASE_ANON_KEY` | anon key (optional until social) |

**Order (resolves the chicken-and-egg):**

1. Deploy the **backend** first so `OAUTH_CLIENT_ID` resolves to a live metadata URL.
2. Deploy the **frontend**, pointing `VITE_BACKEND_URL` at the backend.
3. Set the backend's `FRONTEND_URL` to the real frontend domain and **redeploy the
   backend** (the callback only redirects back to an allowed origin).

## 4. Local development

```bash
npm install
npm run dev      # frontend on http://localhost:3000
```

OAuth needs the client metadata served over HTTPS at a URL the PDS can fetch, so
`client_id` can't be `localhost`. Two options:

- **Easiest:** deploy the backend once and point the local frontend at it
  (`VITE_BACKEND_URL=https://<backend-domain>`, `VITE_USE_BACKEND_OAUTH=true`).
  Add your local `http://localhost:3000` to the backend's `FRONTEND_URL` so the
  callback can return to it.
- Or run the backend locally behind an HTTPS tunnel (e.g. `cloudflared`/`ngrok`)
  and set `BASE_URL`/`OAUTH_CLIENT_ID`/`OAUTH_REDIRECT_URI` to the tunnel URL.

## 5. Verify the pipeline — ▢ remaining

1. Sign in with a real Bluesky handle. Confirm your handle shows in the sidebar
   (desktop) or at the top of You (phone).
2. Make a **Yes or no** tracker (New tracker in the sidebar on desktop, New on
   Trackers on a phone) and tick it on the Trackers list. Then confirm the
   records are really on your PDS (not just local state):
   - Resolve your PDS: open `https://plc.directory/<your-did>` → the `#atproto_pds`
     service endpoint.
   - `https://<your-pds>/xrpc/com.atproto.repo.listRecords?repo=<your-did>&collection=to.atpota.tracker.number`
     → the tracker.
   - `…collection=to.atpota.tracker.entry` → an entry with today's `date` and `value:1`.
3. The same day, open the tracker, choose **Log** *name* and answer **Not done**
   (or answer **No, not today** in a check-in) → re-list: the **same entry
   rkey** now has `value:0` (deterministic-rkey upsert, no duplicate). Ticking
   a ticked one on the list clears the day instead: the entry is deleted.
4. **An amount** tracker: log a number → entry `value == round(input * 10^scale)`.
5. **A project** tracker: tick a step → re-list `…collection=to.atpota.tracker.project`
   → that record's `milestones[i].done` is `true` with a `doneAt` (read-merge-write;
   the record still calls steps milestones).
6. Delete a tracker (its settings, More) → it and its entries disappear from
   `listRecords`.

After login works, sanity-check the backend wrote a session row (service-role only):
`select sub, updated_at from trackerapp.trackerapp_oauth_sessions order by updated_at desc limit 5;`
(run it in the Supabase SQL editor — the anon key can't read this table).

## 6. AppView / consumer (social phase — later)

The `jetstream-consumer/` is authored (registry points at the `trackerapp_` tables)
but not deployed. The AppView tables already exist (§1), so when social lands:

1. On a long-running host (VPS/Fly/Railway — **not** Vercel serverless; it holds a
   WebSocket), set `SUPABASE_URL` + `SUPABASE_KEY` (service role) and run it with
   `DRY_RUN=true` first to validate column mappings, then for real.
2. Sanity check native JSONB:
   `select record->>'name' from trackerapp.trackerapp_tracker_records` returns the
   bare name (not a quoted string).
3. Backfill pre-existing public records by replaying `listRecords` through the same
   row mapper (one-shot), then leave the consumer running on the firehose.

See `jetstream-consumer/README.md` for the systemd unit and details.

## 7. Troubleshooting

- **Login hangs on the backend domain ("waiting for…", never redirects), or
  `/jwks.json` returns 500.** The OAuth client failed to initialize — almost
  always bad client-metadata env. Open `https://<backend>/oauth-client-metadata.json`:
  `client_id`, `client_uri`, and `jwks_uri` must all be absolute **https** URLs on
  your backend's host. Set `OAUTH_CLIENT_ID`, `OAUTH_REDIRECT_URI`, and `BASE_URL`
  **with the `https://` scheme** (the backend now defaults a missing scheme to
  https, but set it explicitly). `client_id` must equal
  `<BASE_URL>/oauth-client-metadata.json`, and `redirect_uris[0]` must be
  `<BASE_URL>/oauth/callback` — same host as `client_id`.
- **Login returns `Invalid redirect_uri. Must be an allowed frontend URL.`** The
  backend's `FRONTEND_URL` must equal the exact origin you load the app from
  (e.g. `https://<frontend>.vercel.app`). The frontend sends the page's own
  address as the redirect target (its path and a one-time `?signin=` nonce
  on its origin); the backend only allows `FRONTEND_URL`'s origin. Update it
  and redeploy the backend.
- **Sign-in comes back, but the app is still signed out** (the address loses
  its `?session=&did=` and nothing else happens). The app takes a session only
  from a sign-in this browser started in the last 15 minutes: `signIn()` keeps
  a nonce in local storage and the return must carry it back as `?signin=`
  (`oauth-client-backend.js`). A return opened in another browser or
  profile, after the site's storage was cleared, or more than 15 minutes
  later is refused on purpose; sign in again from the same browser. A
  backend that drops the redirect target's own query would lose the nonce
  too: it must add `session` and `did` to that address, not replace its
  query (`backend/api/oauth/callback.js` does).
- **Login errors with a PostgREST / `PGRST106` "schema must be one of…" message.**
  The `trackerapp` schema isn't exposed — add it under Project Settings → API →
  Exposed schemas (see §1).
- **The backend root `/` shows a Vercel `404: NOT_FOUND`.** Expected — there is no
  `/` route. Health-check `/oauth-client-metadata.json` or `/jwks.json` instead.
- **The Reminders switch says the server isn't set up.** `/push/config` answers
  `configured: false`: one of the §8 env vars, Supabase or the `web-push`
  package is missing (the backend log lists which). A deploy with
  `"*/5 * * * *"` refused on the Hobby plan: see §8 step 4.
- **Reminders stopped on one device.** Notification permission was revoked or
  the push service expired the subscription (the next send deletes it). Opening
  that check-in's setup on the device shows the switch's real state; turn it
  on again.
- **A failed sign-in comes back with `?error=<code>&error_description=…`.** The
  callback sends a failed sign-in back to the page it started from (its
  `?signin=` nonce kept): `access_denied` (the person cancelled at their host),
  `expired` (the link was already used, or is past its hour), `invalid_scope`
  (the host refused the scope even without spaces), otherwise the host's own
  OAuth code or `server_error`. A login that can't start (an unknown handle, a
  client that didn't initialize) does the same from `/oauth/login`, with the
  reason in `error_description`. A script that sends `Accept: application/json`
  still gets JSON.
- **Spaces are on but Private spaces says sign in again.** The session was
  granted before `ENABLE_SPACES` was set (or before a declaration it needs was
  published): `/oauth/session`'s `capabilities.spaceTypes` reads the scope the
  session actually holds. Signing out and in again asks for it. If it then says
  the account's sign-in server doesn't allow this yet, that server refused the
  space grants and the sign-in fell back (§9).

## 8. Check-in reminders (web push) — ▢ optional

A device can turn on reminders for a check-in at set times or random moments
(the Reminders switch on `/check-ins/:id`), so it is reminded when the app is
closed. Design: `docs/design/reminders.md`. It is **env-gated**: until every
step below is done, `/push/config` answers `configured: false` and the switch
says "Reminders aren't set up on this app's server yet", and nothing else
changes.

**What turning it on shares.** The device sends that check-in's times (or its
random window), days and its time zone to the backend, which keeps them in two
private tables (service role only, like the moderation reports). That is the
one exception to decision D-1's "times stay on the device" (its note), and the
switch says so. Nothing goes to the user's PDS.

1. **Apply the migration.** Run `sql/024_push_reminders.sql` in the Supabase SQL
   editor (idempotent). It creates `trackerapp_push_subscriptions` and
   `trackerapp_push_schedules` in the `trackerapp` schema with RLS on, no
   policy, and privileges revoked from `anon` and `authenticated`.
2. **Generate the VAPID keys and a cron secret.**
   ```bash
   cd backend
   npm run vapid      # prints VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT, CRON_SECRET
   ```
   (Same format as `npx web-push generate-vapid-keys`.) Keep the private key
   and the secret secret. Changing the key pair later strands existing
   subscriptions; devices re-subscribe when someone next opens a check-in's
   setup.
3. **Set the backend env** (Vercel project for `backend/`):

   | Var | Value |
   |-----|-------|
   | `VAPID_PUBLIC_KEY` | from `npm run vapid` (public; the app subscribes with it) |
   | `VAPID_PRIVATE_KEY` | from `npm run vapid` (secret) |
   | `VAPID_SUBJECT` | `mailto:you@yourdomain` or an `https://` URL: a contact for the push services |
   | `CRON_SECRET` | from `npm run vapid` (secret); Vercel sends it to the cron as a Bearer token |
   | `PUSH_ENDPOINT_HOSTS` | optional: extra push-service host suffixes, comma-separated (FCM, Mozilla, Apple and Windows are built in; anything else is refused) |
   | `PLC_URL` | optional: the PLC directory for finding a user's PDS (default `https://plc.directory`) |

   The frontend needs nothing new: it already reaches the backend through
   `VITE_BACKEND_URL`.
4. **The scheduler.** Something has to call `/push/send` every 5 minutes.
   `backend/vercel.json` ships **without** a `crons` block on purpose: on the
   Hobby plan a cron may run at most once a day and a more frequent one fails
   the deploy, and this backend is the BFF every sign-in goes through. The
   default is an outside scheduler (a GitHub Actions `schedule`, cron-job.org,
   a VPS crontab):
   ```bash
   curl -fsS -H "Authorization: Bearer $CRON_SECRET" https://<backend-domain>/push/send
   ```
   On a paid plan (Pro or above) you can use a Vercel cron instead: add this to
   `backend/vercel.json`, after `rewrites` (Vercel runs crons on production
   deployments only, and sends `CRON_SECRET` as the Bearer token itself):
   ```json
   "crons": [{ "path": "/api/push/send", "schedule": "*/5 * * * *" }]
   ```
   Each run sends the reminders that are due (a reminder more than 30 minutes
   late is skipped, not sent) and answers counts only:
   `{ success, due, sent, gone, failed, skipped }`. Until a scheduler calls it,
   nothing is sent, though the switch can already be turned on.
5. **Redeploy the backend** (it installs `web-push`), then check:
   `https://<backend-domain>/push/config` → `{"configured": true, "publicKey": "B…"}`.
   If it says `false`, the backend log names what is missing (never the values).
6. **Try it.** Install the app (on iPhone and iPad web push works only from a
   home screen app, iOS 16.4 or later), open a check-in at set times, turn on
   **Remind me on this device**, and allow notifications. At its next time a
   notification reads "Time for your evening check-in" and opens the check-in.
   `select checkin_id, next_due_at from trackerapp.trackerapp_push_schedules;`
   in the SQL editor shows what is scheduled.

**Rows go away** when the device turns the reminder off (also when its
notifications are blocked, or when this server says reminders are off: turning
one off needs only Supabase), when the account signs out (`/oauth/logout`
deletes every subscription of the account, as it ends every session), when a
push service says the subscription is gone (404/410), and when the public
check-ins record stops listing the check-in (it is never reminded about from
then on; the row goes after a day, so a schedule ahead of the device's outbox
isn't lost).

**Checks.** `node backend/scripts/check-push.mjs` (or `npm run check` in
`backend/`) asserts the schedule maths and that the random moments match the
app's; with `web-push` installed it also signs and encrypts a test push with a
generated key pair.

## 9. Private spaces and Open Social groups (atproto Spaces): ▢ optional, alpha

Private spaces keep a tracker, a group's challenges and their entries off the
public network: a record written into a space is not on the firehose, so no
relay or AppView sees it. It is access control, not encryption: the account's
host, the space's host and every app a member signs in to read it in the
clear. Design: `docs/SPACES.md`. The app speaks the **October 29 2026 spaces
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
| `ENABLE_SPACES` | `true` turns spaces on (the master switch). Unset: off. |
| `SPACE_SCOPES` | `typed` (the default, and the only production setting) or `wildcard` (development, or an authorization server that can't resolve lexicons). See below. |
| `GROUP_HOSTS` | Open Social group hosts, comma-separated `https://` origins. Unset means `https://opensocial.fyi` while spaces are on; `off` (or empty) turns Open Social groups off. |
| `SPACES_ALLOW_INSECURE_HOSTS` | `true` lets the spaces reads and the group host calls reach `http://`, ports, `localhost` and private addresses, **for local development only**. Ignored when `NODE_ENV=production`. Never set it on a deployment. |
| `PLC_URL` | optional: the PLC directory for a `did:plc` (default `https://plc.directory`; the same variable as reminders). |
| `APP_NAME` | optional: the name a group host shows for the space the app adds to a group (default `[App name]`, decision D-14). |

Publishing the lexicons (step 1 below) runs on your machine, not the backend,
and reads `LEXICON_HANDLE` (the publishing account's handle or DID),
`LEXICON_APP_PASSWORD` (an app password for it) and, optionally,
`LEXICON_PDS` (its PDS, when the handle doesn't lead there).

**What each scope form asks for.** `typed` adds one grant per space type,
with no collections:

```
space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete
space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete
space:to.atpota.tracker.hostedGroup?authority=*      (only while GROUP_HOSTS names a host)
```

The authorization server resolves each named type as a published
`"type": "space"` lexicon when it asks for consent, and fills in the
declaration's collections when it issues (and refreshes) the token. That is why
the lexicons must be published first (below). `wildcard` asks instead for one
`space:*?authority=*` grant naming the collections itself: it lets the app read
every space you can read, and create, re-policy or delete every space you own,
in any app. The backend's proxy and `/spaces/read` refuse every space type but
the three, so the app never uses that breadth, but the grant is that wide, and
the Private spaces setting says so when it is on.

`transition:generic` grants no space access; it does cover the service auth the
group host calls use, so no `rpc:` scope is needed.

### Deploy, in this order

1. **Publish the lexicons.** Every `lexicons/*.json`, the four space-related
   ones above all (`personal`, `group` with `to.atpota.tracker.membership` in its
   collections, `hostedGroup`, `membership`), goes into a publishing account's
   repo as `com.atproto.lexicon.schema` records:
   ```bash
   LEXICON_HANDLE=<publisher handle> LEXICON_APP_PASSWORD=<app password> \
     node scripts/publish-lexicons.mjs --dry-run    # validate and print, write nothing
   LEXICON_HANDLE=<publisher handle> LEXICON_APP_PASSWORD=<app password> \
     node scripts/publish-lexicons.mjs              # publish
   ```
   Use an app password, never the account password. The script finds the
   account's PDS from the handle; set `LEXICON_PDS` (an `https://` origin) when
   it can't, or pass the DID as `LEXICON_HANDLE`.
2. **Add the DNS records it prints**, one per NSID authority:
   `_lexicon.tracker.atpota.to TXT "did=<publisher did>"` (every space type and
   `membership` resolve through this one) and
   `_lexicon.dashboard.tracker.atpota.to TXT "did=<publisher did>"` (the board
   widget record; spaces don't need it). Wait until they resolve
   (`dig TXT _lexicon.tracker.atpota.to`).
   Authorization servers cache lexicons for a few minutes, so a declaration
   changed later (a new collection) reaches tokens only after that cache turns
   over and the token refreshes.
3. **Turn spaces on**: set `ENABLE_SPACES=true` on the backend (leave
   `SPACE_SCOPES` unset for `typed`) and redeploy it. If any typed declaration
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
`error=invalid_scope`), or when the token is issued (`invalid_request` naming a
lexicon), and sometimes already at PAR. In every case the backend starts the
sign-in once more with the base scope only (`/oauth/login?…&spaces=off`),
keeping the person's handle, the page they started on and its `?signin=`
nonce. A sign-in that already left spaces out is never retried, so this can't
loop. The session then reports `capabilities.spacesRefused`, and the app says
the account's sign-in server doesn't allow private spaces yet, without telling
them to sign in again (it wouldn't help).

`/oauth/session` reports, from the scope the session was actually granted:
`spaces`, `spaceTypes: { personal, group, hostedGroup }`, `spacesEnv`,
`spacesRefused`, `groups` (hostedGroup granted and a group host configured),
`spacesWildcard` and `groupHosts` (their names).

### Open Social groups

With spaces on and `GROUP_HOSTS` naming a host, the app can show the groups a
person is in there, and an admin of a group (anyone holding the group's
`space.create`) can add the app to it: the host makes
`at://<group>/space/to.atpota.tracker.hostedGroup/self`, readable by the
group's members, with nothing written as the group. The backend calls a host
with standard service auth minted by the person's own PDS, only for
`getActorGroups`, `getGroup` and `createSpace` (`POST /groups/host`), and only on
the configured hosts. Asking a host tells it who the person is and that they
use this app, so the app asks only after the person turns the lookup on (Private
spaces, per device), or once their own PDS already lists one of these spaces.

The group's host keeps a copy of everything in its spaces, and the group's
admins decide who can read it; they can open it to anyone. The app reads the
space's access each time it asks the host about the group, and stops offering
the group as a place for private data while anyone can read it.

### What the backend calls, and its limits

`/spaces/read` mints a space credential per person and space (a fresh P-256
key each time, kept in memory on the backend instance only, reused until a
minute before it ends, at most ten minutes), then reads the space's writer set
from its authority's PDS and each writer's records from their own PDS. Every
host it calls must be `https://` on the default port, a DNS name that resolves
to public addresses only (no IP literals, no `localhost` or private names), with
no redirects followed, 10 s and 5 MB per response, and at most 200 calls per
read. Answers are cut down to the space type's collections and to about
3.5 MB of records (a Vercel function answers 4.5 MB at most; a read cut short
says `truncated`); errors come back as codes, never a host's text. A person may make 120 reads and 60 group host
calls a minute (per backend instance). Signing out drops that instance's
credentials for the account; another instance's end on their own.

### Rate limiting the sign-in routes

Nothing in the code throttles `/oauth/login` and `/oauth/callback` by address:
each login sends a pushed authorization request and writes a state row. A
made-up callback is answered at once (it no longer waits for a replay), but a
Vercel Firewall rate-limit rule on those two paths (for example 30 requests a
minute per IP) is still worth adding.

### Check

`npm run check` in `backend/` runs `scripts/check-spaces.mjs` among the others:
the credential's did:key and RFC 9421 signature (verified as the PDS verifies
it), the refusal codes, the cache and its single retry, paging and the caps,
the backend's copy of each declaration's collections against `lexicons/`, the
outbound host rules, the proxy's allow-list, the group host calls, the scope
strings and per-type coverage, and the sign-in fallback, all against fakes,
with no network.
