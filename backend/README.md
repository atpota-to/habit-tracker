# tracker: the OAuth BFF backend

A confidential-client **Backend-for-Frontend (BFF)** for ATProto / Bluesky
OAuth, deployed as its own Vercel project.

The browser never holds OAuth tokens. This service is a confidential OAuth
client (built on [`@atproto/oauth-client-node`](https://github.com/bluesky-social/atproto/tree/main/packages/oauth/oauth-client-node))
that:

1. runs the OAuth flow with the user's authorization server,
2. stores the resulting `OAuthSession` in Supabase,
3. hands the frontend an opaque **30-day session token**,
4. makes the XRPC calls the app needs (and blob uploads) against the user's
   PDS on the frontend's behalf, through an allow-list, and
5. does what needs a key or a secret the browser can't hold: reading other
   members' private spaces, asking an Open Social group host, sending
   check-in reminders, keeping private reports, and Stripe.

It is adapted from the `anisota-cocoon` backend. Deploying it, and every
variable: `../docs/SETUP.md`.

## Endpoints

All under the deployment origin (rewrites in `vercel.json`):

| Route | Method | Purpose |
|---|---|---|
| `/oauth/login?handle=<h>&redirect_uri=<frontend>` | GET | Start the flow; redirects to the authorization server. The return address, the handle and whether to ask for spaces (`spaces=off` asks for the base scope) are kept server side under the library's `state`. |
| `/oauth/callback` | GET | The authorization server redirects here; exchanges the code, stores the session, mints a frontend token, and redirects to the return address with `?session=<token>&did=<did>` added (its own query, the `?signin=` nonce, kept). A failure goes back there with `?error=&error_description=`; a refusal of the space grants signs in once more without them. A repeated callback replays the first one's answer. |
| `/oauth/session` | GET (`Authorization: Bearer <token>`) | `{ success, authenticated, oauthSessionMissing, capabilities, user: { did, handle, … } }`; `capabilities` says what the granted scope covers (spaces, each space type, groups). |
| `/oauth/proxy` | POST (`Authorization: Bearer`, `X-XRPC-Method: <nsid>`, optional `X-Atproto-Proxy`) | Runs an allowed XRPC method against the user's PDS: the repo methods, `app.bsky.actor.getProfile`, and the space methods for the app's three space types; `{ success, data }`. Every other NSID is refused. |
| `/oauth/upload-blob` | POST (`Authorization: Bearer`) | `{ blob: <base64>, encoding }` → uploads, returns the blob ref. |
| `/oauth/logout` | POST (`Authorization: Bearer`) | Revokes the tokens with the authorization server, deletes the account's sessions and push subscriptions, and drops this instance's space credentials. |
| `/spaces/read` | POST (`Authorization: Bearer`) | `{ space, collections, dids? }` reads a space across its writers, or `{ space, record: { did, collection, rkey } }` one record, with a space credential only the backend holds. `404 not_configured` while spaces are off. |
| `/groups/host` | POST (`Authorization: Bearer`) | `{ method, params }` for an Open Social group host: `getActorGroups`, `getGroup` or `createSpace`, only to the hosts in `GROUP_HOSTS`. |
| `/moderation/report` | POST (`Authorization: Bearer`) | A private report into `trackerapp_reports` (`../docs/MODERATION.md`). `503 not_configured` without Supabase or `sql/021`. |
| `/push/config` | GET | Check-in reminders: `{ configured, publicKey }` (the VAPID key browsers subscribe with; `configured: false` until the reminder env is set). |
| `/push/subscription` | POST (`Authorization: Bearer`) | `{ action: 'put', subscription, schedule }` turns a check-in's reminder on for this browser; `'delete'` (`endpoint`, optional `checkinId`) turns it off; `'status'` (`endpoint`) lists what this browser is reminded about. |
| `/push/send` (cron: `/api/push/send`) | GET or POST (`Authorization: Bearer <CRON_SECRET>`) | Sends the reminders that are due. Point a scheduler at it every 5 minutes (`vercel.json` has no `crons` block; `../docs/SETUP.md` §8). |
| `/api/stripe/create-checkout-session` | POST (a form, or Bearer) | Starts a supporter subscription; a form caller always gets a 303 (to Stripe, or back to `/settings?support=…`). |
| `/api/stripe/create-portal-session` | POST (a form, or Bearer) | Opens the Stripe billing portal, the same way. |
| `/api/stripe/status` | GET (`Authorization: Bearer`) | `{ success, authenticated, stripeConfigured, supporter }`. |
| `/api/stripe/webhooks` | POST (Stripe-signed) | Keeps `trackerapp_supporters` in step with the subscription (`../docs/SUPPORTERS.md`). |
| `/oauth-client-metadata.json` | GET | The OAuth client metadata document. |
| `/jwks.json` | GET | The public JWKS (verifies the `private_key_jwt` client assertions). |

Every endpoint that needs the user's OAuth session restores it through
`lib/restore.js` (three tries): `401 OAUTH_SESSION_MISSING` only when it is
gone, `503 VALIDATION_TRANSIENT_ERROR` when it couldn't be read just now,
never a sign-out.

Reminders are optional and env-gated (`VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`,
`VAPID_SUBJECT`, `CRON_SECRET`, plus `sql/024_push_reminders.sql`); `npm run
vapid` prints all four. Setup: `../docs/SETUP.md` §8; design:
`../docs/design/reminders.md`.

## Generate an OAuth key

The confidential client authenticates with `private_key_jwt`, which needs an
ES256 key pair. Generate one and paste the printed line into your env:

```bash
npm install
npm run keys
# → OAUTH_PRIVATE_KEY_1={"kty":"EC",...}
```

The value is a full **private** JWK (keep it secret). The public half is
derived and published at `/jwks.json`, so this one value is all you store. Add
`OAUTH_PRIVATE_KEY_2` and `_3` later to rotate keys.

## Environment variables

`env.example` lists them with comments; `../docs/SETUP.md` §3 has the tables.
Sign-in needs:

| Var | What |
|---|---|
| `SUPABASE_URL` | The Supabase project URL. |
| `SUPABASE_SERVICE_KEY` | The service-role key (bypasses RLS; keep secret). |
| `OAUTH_PRIVATE_KEY_1` | Private ES256 JWK (from `npm run keys`). `_2` and `_3` optional. Required in production. |
| `BASE_URL` | `https://<backend-domain>`, the stable origin `client_uri` and `jwks_uri` are built from. |
| `OAUTH_CLIENT_ID` | `https://<backend-domain>/oauth-client-metadata.json`. |
| `OAUTH_REDIRECT_URI` | `https://<backend-domain>/oauth/callback`. |
| `FRONTEND_URL` | The frontend origin, the only one sign-in returns to. |

Each optional feature is off until its variables are set: reminders (above),
private spaces and Open Social groups (`ENABLE_SPACES`, `SPACE_SCOPES`,
`GROUP_HOSTS`, `SPACES_ALLOW_INSECURE_HOSTS`, `APP_NAME`; SETUP §9) and
supporters (`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`,
`STRIPE_PRICE_MONTHLY`, `STRIPE_PRICE_YEARLY`, `STRIPE_PRICE_PREVIOUS`; SETUP
§10). `PLC_URL` (default `https://plc.directory`) finds a `did:plc`'s PDS for
reminders and spaces.

**Outbound host rules.** Every host this backend calls on someone's behalf
(a space's authority and writers, a DID document's host, a group host, the
PDS a reminder reads from, `PLC_URL`) must be `https` on the default port at a
public DNS name whose addresses are all public, with no redirects, a timeout
and a byte cap (`lib/config.js#outboundUrl`, `lib/spaces.js#safeFetch`).
`SPACES_ALLOW_INSECURE_HOSTS=true` lifts them for local development and is
ignored in production. A `PLC_URL` that fails them logs a warning at start,
and then no `did:plc` resolves.

## Database

Apply these SQL files (in `../sql/`) to the Supabase project, and add the
`trackerapp` schema to its API's Exposed schemas:

- `001_oauth_tables.sql`: `trackerapp_oauth_sessions`, `…_oauth_state`,
  `…_frontend_sessions`. Required for sign-in.
- `002_oauth_locks.sql`: `trackerapp_oauth_locks` and the
  `…_acquire_oauth_lock` / `…_release_oauth_lock` functions (the
  cross-instance refresh lock). Required for sign-in.
- `016_supporters.sql` and `025_review_fixes.sql` for supporters (checkout
  records each Checkout Session in `025`'s column, and answers `unavailable`
  without it), `021_moderation.sql` for reports, `024_push_reminders.sql` for
  reminders.

The whole list, and what `025` must come before: `../docs/SETUP.md` §1.

## Time limits

`vercel.json` gives `api/oauth/proxy.js` 60 s and every other function 30 s;
the proxy's entry comes before the `api/**/*.js` catch-all. The code is timed
inside those numbers: the proxy gives up on a space call 58 s after the
request came in, `/spaces/read` has 20 s, `/oauth/upload-blob` and
`/groups/host` give their session restores a 25 s deadline, the reminder run claims
nothing it can't send by 27 s, and Stripe's Checkout and Manage answer within
25 s. The details: `../docs/SETUP.md` §11.

## Deploy

Deploy as **its own Vercel project**, separate from the frontend:

- **Root Directory** = `backend/` (Vercel project settings).
- Set the env vars above in the project.
- Point your custom domain at it and make sure `BASE_URL`, `OAUTH_CLIENT_ID`
  and `OAUTH_REDIRECT_URI` use that exact domain.
- Add a Vercel Firewall rate-limit rule on `/oauth/login` and
  `/oauth/callback` (nothing in the code throttles them by address).

The frontend is a second Vercel project (the repo root) that reaches this
backend through `VITE_BACKEND_URL`; CORS is set here for cross-origin calls.

## Checks

```bash
npm install
npm run check
```

Four benches, all against fakes, with no network: `check-push` (the reminder
schedule and the send run), `check-session` (the session lock and the
restores), `check-stripe` (the supporter endpoints) and `check-spaces` (the
space calls, `/spaces/read`, the group host, the scopes and the sign-in
fallback). `check-spaces`' cross-checks against the dev dependency
`@atproto/crypto` are skipped without the install.

## Local development

```bash
npm install
npm run dev   # vercel dev
```

For local OAuth, `OAUTH_CLIENT_ID` and `OAUTH_REDIRECT_URI` must be a publicly
reachable address the authorization server can fetch and redirect to: point
them at the deployed backend or a tunnel (e.g. ngrok), not `localhost`.
