# tracker — OAuth BFF backend

A confidential-client **Backend-for-Frontend (BFF)** for ATProto / Bluesky OAuth.

The browser never holds OAuth tokens. Instead this service is a confidential
OAuth client (built on [`@atproto/oauth-client-node`](https://github.com/bluesky-social/atproto/tree/main/packages/oauth/oauth-client-node))
that:

1. runs the OAuth flow with the user's PDS,
2. stores the resulting `OAuthSession` in Supabase,
3. hands the frontend an opaque **30-day session token**, and
4. proxies all authenticated XRPC calls (and blob uploads) to the user's PDS on
   the frontend's behalf.

This gives much longer-lived sessions than browser-only OAuth and keeps tokens
off the client. It is a faithful adaptation of the proven `anisota-cocoon`
backend, stripped down to just the OAuth essentials.

## Endpoints

All under the deployment origin (rewrites in `vercel.json`):

| Route | Method | Purpose |
|---|---|---|
| `/oauth/login?handle=<h>&redirect_uri=<frontend>` | GET | Start the flow; redirects to the PDS authorize URL. Round-trips `redirect_uri` via `state`. `redirect_uri` is an address on the frontend, or a native app's callback (below). |
| `/oauth/callback` | GET | PDS redirects here; exchanges the code, stores the session, mints a frontend token, redirects to the frontend (or the native app's callback) with `?session=<token>&did=<did>`. |
| `/oauth/session` | GET (`Authorization: Bearer <token>`) | `{ success, authenticated, oauthSessionMissing, user:{ did, handle, ... } }`. |
| `/oauth/proxy` | POST (`Authorization: Bearer`, `X-XRPC-Method: <nsid>`, optional `X-Atproto-Proxy`) | Executes the XRPC method against the user's PDS; `{ success, data }`. |
| `/oauth/upload-blob` | POST (`Authorization: Bearer`) | `{ blob:<base64>, encoding }` → uploads, returns the blob ref. |
| `/oauth/logout` | POST (`Authorization: Bearer`) | Revokes tokens with the PDS and deletes the session(s). |
| `/oauth-client-metadata.json` | GET | OAuth client metadata document. |
| `/jwks.json` | GET | Public JWKS (verifies the `private_key_jwt` client assertions). |
| `/push/config` | GET | Check-in reminders: `{ configured, publicKey }` (the VAPID key browsers subscribe with; `configured: false` until the reminder env is set). |
| `/push/subscription` | POST (`Authorization: Bearer`) | `{ action: 'put', subscription, schedule }` turns a check-in's reminder on for this browser; `'delete'` (`endpoint`, optional `checkinId`) turns it off; `'status'` (`endpoint`) lists what this browser is reminded about. |
| `/push/send` (cron: `/api/push/send`) | GET or POST (`Authorization: Bearer <CRON_SECRET>`) | Sends the reminders that are due. `vercel.json` runs it every 5 minutes. |

Reminders are optional and env-gated (`VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`,
`VAPID_SUBJECT`, `CRON_SECRET`, plus `sql/024_push_reminders.sql`); `npm run
vapid` prints all four, `npm run check` tests the schedule maths. Setup:
`../docs/SETUP.md` §8; design: `../docs/design/reminders.md`.

A native app signs in through the same two endpoints, naming its own
custom-scheme callback as `redirect_uri` (the iOS app's is
`to.atpota.tracker://oauth/callback`). Only the exact addresses listed in
`NATIVE_REDIRECT_URIS` are accepted, and with it unset none is. The PDS still
redirects to this backend's https `/oauth/callback`, so the client metadata
does not change; the custom scheme is only where the backend sends the app
afterwards, with `?session=&did=`, or `?error=` when the sign-in was refused or
failed. A native sign-in asks the PDS for its consent page every time
(`prompt=consent`) and passes on no other query param. `npm run
check:native-auth` tests it (no network, no Supabase). Design:
`../docs/ios/port/03-services.md` §2.5.

Leave `NATIVE_REDIRECT_URIS` unset until the iOS app signs in. A custom scheme
is not delivered only to the app that owns it, and this backend cannot tell
the app from another caller, so with it set another app on the same device
can start a sign-in on that address and receive the session once the person
agrees at their host. What would close that is an owner decision (03 §2.5,
"Who can receive a native redirect"; `00-conventions.md` I-10).

## Generate an OAuth key

The confidential client authenticates with `private_key_jwt`, which needs an
ES256 keypair. Generate one and paste the printed line into your env:

```bash
npm install
npm run keys
# → OAUTH_PRIVATE_KEY_1={"kty":"EC",...}
```

The value is a full **private** JWK (keep it secret). The public half is derived
and published at `/jwks.json` automatically — you only store this one value. Add
`OAUTH_PRIVATE_KEY_2` / `_3` later if you want to rotate keys.

## Environment variables

See `env.example`. Summary:

| Var | What |
|---|---|
| `SUPABASE_URL` | Supabase project URL. |
| `SUPABASE_SERVICE_KEY` | Service-role key (bypasses RLS; keep secret). |
| `OAUTH_PRIVATE_KEY_1` | Private ES256 JWK (from `npm run keys`). `_2`/`_3` optional. |
| `OAUTH_CLIENT_ID` | `https://<backend-domain>/oauth-client-metadata.json`. |
| `OAUTH_REDIRECT_URI` | `https://<backend-domain>/oauth/callback`. |
| `FRONTEND_URL` | The frontend origin to redirect back to (also the only allowed web redirect target). |
| `NATIVE_REDIRECT_URIS` | Optional. Native apps' sign-in callbacks: exact custom-scheme URLs, comma-separated (`to.atpota.tracker://oauth/callback` for the iOS app). Unset allows none; an http(s) URL here is ignored. Leave unset until the iOS app signs in (above). |

## Database

Apply these SQL files (in `../sql/`) to your Supabase project before logging in:

- `001_oauth_tables.sql` — `oauth_sessions`, `oauth_state`, `frontend_sessions`.
- `002_oauth_locks.sql` — `oauth_locks` + `acquire_oauth_lock` / `release_oauth_lock`
  RPCs (the cross-instance refresh lock).

## Deploy

Deploy as **its own Vercel project**, separate from the frontend:

- **Root Directory** = `backend/` (Vercel project settings).
- Set all the env vars above in the project.
- Point your custom domain at it and make sure `OAUTH_CLIENT_ID` /
  `OAUTH_REDIRECT_URI` use that exact domain.

The frontend is a second Vercel project (repo root) that reaches this backend via
`VITE_BACKEND_URL`; CORS is already configured here for cross-origin calls.

## Local development

```bash
npm install
npm run dev   # vercel dev
```

For local OAuth you need the `OAUTH_CLIENT_ID` / `OAUTH_REDIRECT_URI` to be a
publicly reachable URL the PDS can fetch and redirect to — point them at the
deployed backend or a tunnel (e.g. ngrok), not `localhost`.
