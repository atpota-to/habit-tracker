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
| `sql/014_social_graph_engagement.sql` | `trackerapp_follow_records`, `trackerapp_like_records` (+ feed indexes on `…_entry_records`) — the Feed tab's graph + engagement | on + public SELECT |

> **`011`–`014` are ✅ applied** to the shared `atpota.to` project (idempotent, so
> safe to re-run; run in order if applying to a fresh project — `010` first). `014`
> adds the Feed tab's follow graph + like tables and entry feed indexes. The
> frontend features these back (folders, challenge allowlist, notifications,
> comments, the global/following feed, follows, likes) still degrade gracefully
> until the **consumer is deployed** (to populate the tables) and the **`trackerapp`
> schema is exposed** in the API for the frontend to read them. The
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

1. Sign in with a real Bluesky handle. Confirm the header shows your handle.
2. Create a **habit**, click **Yes**. Then confirm the record is really on your PDS
   (not just local state):
   - Resolve your PDS: open `https://plc.directory/<your-did>` → the `#atproto_pds`
     service endpoint.
   - `https://<your-pds>/xrpc/com.atproto.repo.listRecords?repo=<your-did>&collection=to.atpota.tracker.habit`
   - `…collection=to.atpota.tracker.entry` → an entry with today's `date` and `value:1`.
3. Click **No** on the same habit, same day → re-list: the **same entry rkey** now
   has `value:0` (deterministic-rkey upsert, no duplicate).
4. **target:** log a number → entry `value == round(input * 10^scale)`.
5. **project:** check a milestone → re-list `…collection=to.atpota.tracker.project`
   → that record's `milestones[i].done` is `true` with a `doneAt` (read-merge-write).
6. Delete a tracker → it disappears from `listRecords`.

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

## 6b. Bluesky notification bot (`bot/`) — optional companion service

A companion Bluesky bot account that delivers a user's tracker notifications to
their own Bluesky identity (private DM and/or public @-mention). It's a **second**
long-running service on the same host as the consumer, and it's purely additive —
the in-app header bell works with or without it.

1. Apply `sql/024_notify_prefs.sql` and redeploy the consumer (it now indexes the
   `to.atpota.tracker.notify` opt-in record → `trackerapp_notify_prefs`).
2. Create the bot's Bluesky account + an app password **with DM access enabled**.
3. Set `VITE_BOT_HANDLE=<bot-handle>` on the **frontend** so Settings names/links
   the bot (optional but recommended).
4. Run `bot/` on the long-running host (its own systemd unit, alongside the
   consumer). Required env: `SUPABASE_URL`, `SUPABASE_KEY`, `BOT_IDENTIFIER`,
   `BOT_APP_PASSWORD`.

Full details in `docs/BOT.md` and `bot/README.md`.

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
  (e.g. `https://<frontend>.vercel.app`). The frontend sends its own origin as the
  redirect target; the backend only allows `FRONTEND_URL`'s origin. Update it and
  redeploy the backend.
- **Login errors with a PostgREST / `PGRST106` "schema must be one of…" message.**
  The `trackerapp` schema isn't exposed — add it under Project Settings → API →
  Exposed schemas (see §1).
- **The backend root `/` shows a Vercel `404: NOT_FOUND`.** Expected — there is no
  `/` route. Health-check `/oauth-client-metadata.json` or `/jwks.json` instead.
