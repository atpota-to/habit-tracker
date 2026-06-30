# Setup & deployment

This app has three runtimes — the **frontend** (this repo root), the **BFF
backend** (`backend/`), and the **Jetstream consumer** (`jetstream-consumer/`,
deferred to the social phase) — plus **Supabase**. The BFF needs Supabase tables
and OAuth keys before login works.

## 1. Supabase

Create (or pick) a Supabase project. In the SQL editor, run, in order:

- `sql/001_oauth_tables.sql` — **required for auth** (`oauth_sessions`, `oauth_state`, `frontend_sessions`).
- `sql/002_oauth_locks.sql` — **required for auth** (cross-instance token-refresh lock).
- `sql/010_appview_tables.sql` — the AppView tables. Optional until you run the consumer (social phase).

Note these from Project Settings → API:
- `SUPABASE_URL` (project URL)
- service-role key → backend `SUPABASE_SERVICE_KEY` (secret; server-only)
- anon key → frontend `VITE_SUPABASE_ANON_KEY` (public)

## 2. OAuth keys (backend)

The confidential client signs with a private JWK. Generate one:

```bash
cd backend
npm install
npm run keys      # prints OAUTH_PRIVATE_KEY_1=... — copy it into the backend env
```

## 3. Deploy — two Vercel projects from this one repo

**Backend** (Vercel project, **Root Directory = `backend/`**). Env:

| Var | Value |
|-----|-------|
| `SUPABASE_URL` | your project URL |
| `SUPABASE_SERVICE_KEY` | service-role key |
| `OAUTH_PRIVATE_KEY_1` | from `npm run keys` |
| `OAUTH_CLIENT_ID` | `https://<backend-domain>/oauth-client-metadata.json` |
| `OAUTH_REDIRECT_URI` | `https://<backend-domain>/oauth/callback` |
| `FRONTEND_URL` | `https://<frontend-domain>` (allowed redirect target) |

**Frontend** (Vercel project, Root Directory = repo root). Env:

| Var | Value |
|-----|-------|
| `VITE_USE_BACKEND_OAUTH` | `true` |
| `VITE_BACKEND_URL` | `https://<backend-domain>` |
| `VITE_SUPABASE_URL` | your project URL |
| `VITE_SUPABASE_ANON_KEY` | anon key |

Deploy the backend first so `OAUTH_CLIENT_ID` resolves, then the frontend.

## 4. Local development

```bash
npm install
npm run dev      # frontend on http://localhost:3000
```

OAuth needs the client metadata served over HTTPS at a URL the PDS can fetch, so
`client_id` can't be `localhost`. Two options:

- **Easiest:** deploy the backend once and point the local frontend at it
  (`VITE_BACKEND_URL=https://<backend-domain>`, `VITE_USE_BACKEND_OAUTH=true`).
  Add your local `http://localhost:3000` to the backend's allowed `FRONTEND_URL`
  handling so the callback can return to it.
- Or run the backend locally behind an HTTPS tunnel (e.g. `cloudflared`/`ngrok`)
  and set `OAUTH_CLIENT_ID`/`OAUTH_REDIRECT_URI` to the tunnel URL.

## 5. Verify the pipeline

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

## 6. AppView / consumer (social phase — later)

The `jetstream-consumer/` is authored but not deployed. When social lands:

1. Run `sql/010_appview_tables.sql`.
2. On a long-running host (VPS/Fly/Railway — **not** Vercel serverless; it holds a
   WebSocket), set `SUPABASE_URL` + `SUPABASE_KEY` (service role) and run it with
   `DRY_RUN=true` first to validate column mappings, then for real.
3. Sanity check native JSONB: `select record->>'name' from tracker_records` returns
   the bare name (not a quoted string).

See `jetstream-consumer/README.md` for the systemd unit and details.
