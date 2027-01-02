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
| `/oauth/login?handle=<h>&redirect_uri=<frontend>` | GET | Start the flow; redirects to the PDS authorize URL (or answers `{ authUrl }` for `Accept: application/json`). Round-trips `redirect_uri` via `state`. |
| `/oauth/callback` | GET | PDS redirects here; exchanges the code, stores the session, mints a frontend token, redirects to the frontend (or the native app) with `?session=<token>&did=<did>`. |
| `/oauth/step-up` | POST (`Authorization: Bearer`) | `{ collections, redirect_uri }` → `{ authUrl }`: sign in again with write access to more collections. |
| `/oauth/session` | GET (`Authorization: Bearer <token>`) | `{ success, authenticated, oauthSessionMissing, capabilities, grants, issuer, pds, user:{ did, handle, ... } }`. `issuer` is the server the account signed in at; `pds` the https address its writes go to, where its own public records can be read with no sign-in. Either is `null` when it can't be read. |
| `/oauth/proxy` | POST (`Authorization: Bearer`, `X-XRPC-Method: <nsid>`, optional `X-Atproto-Proxy`) | Executes the XRPC method against the user's PDS; `{ success, data }`. |
| `/oauth/upload-blob` | POST (`Authorization: Bearer`) | The picture itself as the body, its type the `Content-Type` (`image/*`) → uploads, returns the blob ref. `{ blob:<base64>, encoding }` in JSON is taken too (the iOS app's, and any other kind of file). An answer about a picture sent as itself carries `form: 'bytes'`; one that doesn't makes the app send the JSON once. Either way at most about 3.3 MB, 413 past it. |
| `/oauth/logout` | POST (`Authorization: Bearer`) | Revokes tokens with the PDS and deletes the session(s). |
| `/api/admin/usage` | GET (`Authorization: Bearer`) | How much the app is used (D-71), for an admin (D-55) and nobody else (403 `NOT_ADMIN`, asked of the database at every call). `{ success, usage: { timeZone, today, first, counted, totals, day, week, month, top } }`: a row for each day, week and month with something in it, and who logged the most. 503 `NOT_SET_UP` until `sql/040` is applied. |
| `/moderation/review` | GET, POST (`Authorization: Bearer`) | A moderator's queue and actions (D-66, `../docs/MODERATION.md` §4), for an account `MODERATOR_DIDS` names and nobody else (403 `not_moderator`). GET → `{ success, reports, standing, log, excerpts }`. POST `{ action: 'hide' \| 'limit' \| 'stop' \| 'dismiss', subject: { type, did, uri? }, note? }` or `{ action: 'lift', id, reopen? }` → `{ success, action, already }`. The actor is the session's DID. `already: true` when it had been done (a limit asked where a stop stands answers the stop). Dismiss takes any address a report can carry (a record in a space too); hide only a public record's. 400 `protected` for another moderator, 404 `not_found` for an action already undone, 503 `not_configured` until `sql/038` is applied; with `MODERATOR_DIDS` unset, 403 for everyone. |
| `/api/admin/groups` | GET (`Authorization: Bearer`) | The groups on the group host we run and how many people are in each (D-70, `../group-host/README.md` "Counting the groups"), for a moderator (`MODERATOR_DIDS`) or an admin (`/api/admin/access`'s list): `{ success, host, counts: 'ready' \| 'unset' \| 'failed', at, people, groups: [{ did, address, since, members, state, public }] }`. Never who is in one. `counts` other than `ready` is the host's public list with every figure null. 403 `NOT_STAFF`, 404 `NO_HOST` where `GROUP_HOST_URL` isn't ours, 503 when neither the count nor the list came. |
| `/account/terms` | POST (`Authorization: Bearer`) | `{ version, policyDate, client?, news? }` → `{ success, accepted, news }`: keeps that the session's account accepted that version of the terms (D-40; the first acceptance of a version stands). `news: true` also turns the newsletter on, where an address is kept for the account and `ENABLE_EMAIL` is on; it never turns anything off. 503 `not_configured` until `sql/034` is applied. |
| `/account/email` | GET, POST (`Authorization: Bearer`) | The address kept for the session's account and its two opt-ins: `{ success, email, confirmed, news, notifications }` (`email: null` when none is kept). POST `{ news?, notifications? }` changes a choice; 409 `NO_EMAIL` with no address kept (D-41, `../docs/EMAIL.md`). An address is never taken from a request, never logged, and never in `/oauth/session`'s answer, which says only `terms: { accepted }` and `email: { held }`. |
| `/email/unsubscribe` | GET, POST (`?did=&kind=&token=`) | The link in every newsletter and digest: GET shows one button, POST turns that kind off (also RFC 8058 one-click). The token is an HMAC with `EMAIL_UNSUBSCRIBE_SECRET`; no sign-in. |
| `/email/notify` (cron: `/api/email/notify`) | GET or POST (`Authorization: Bearer <CRON_SECRET>`) | The daily notification digest, to accounts that turned email notifications on. `vercel.json` runs it at 14:00 UTC. 503 until Resend is set up (`../docs/SETUP.md` §9a). |
| `/email/newsletter` | POST (`Authorization: Bearer <EMAIL_ADMIN_SECRET>`) | Sends a newsletter issue to accounts that turned the newsletter on; a dry run unless `dryRun` is `false`. |
| `/oauth-client-metadata.json` | GET | OAuth client metadata document. |
| `/jwks.json` | GET | Public JWKS (verifies the `private_key_jwt` client assertions). |
| `/push/config` | GET | Check-in reminders: `{ configured, publicKey }` (the VAPID key browsers subscribe with; `configured: false` until the reminder env is set). |
| `/push/subscription` | POST (`Authorization: Bearer`) | `{ action: 'put', subscription, schedule }` turns a check-in's reminder on for this browser; `'delete'` (`endpoint`, optional `checkinId`) turns it off; `'status'` (`endpoint`) lists what this browser is reminded about. |
| `/push/send` (cron: `/api/push/send`) | GET or POST (`Authorization: Bearer <CRON_SECRET>`) | Sends the reminders that are due. `vercel.json` runs it every 5 minutes. |
| `/api/stripe/create-checkout-session` | POST (form: `plan`, `session_token`; or `Authorization: Bearer`) | Supporters: a 303 to Stripe Checkout for the monthly or yearly price, for the session's DID (a DID, handle or price id in the form is ignored; 401 without a live session, 400 for an unknown plan). |
| `/api/stripe/create-portal-session` | POST (`Authorization: Bearer`, or the form field `session_token`) | A 303 to Stripe's billing portal for the session's Stripe customer (the newest Stripe subscription that counts now, else the newest; 404 when there is none, 503 when it couldn't be read). |
| `/api/stripe/webhooks` | POST (Stripe-signed, raw body) | Stripe's subscription events → one supporter entitlement per subscription (only the supporter prices count). 503 and nothing applied without `STRIPE_WEBHOOK_SECRET`, unless `NODE_ENV=development`. |
| `/api/stripe/status` | GET (`Authorization: Bearer`) | `{ success, authenticated, stripeConfigured, appStoreConfigured, supporter: { active, tier, source, sources } \| null }`: the union of every provider for the session's DID (503: unknown). |
| `/api/appstore/account-token` | POST (`Authorization: Bearer`) | `{ appAccountToken }`: the session DID's random UUID for an App Store purchase (issued once, kept). |
| `/api/appstore/verify` | POST (`Authorization: Bearer`) | `{ signedTransaction, signedRenewalInfo? }` from StoreKit → verified, bound to the session's DID, applied; answers `{ supporter }` as the status (400 invalid, 409 `other_account`, 422 not ours or family-shared). |
| `/api/appstore/notifications` | POST (Apple) | App Store Server Notifications V2 (Production and Sandbox): verified, logged by `notificationUUID`, applied once. |

Reminders are optional and env-gated (`VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`,
`VAPID_SUBJECT`, `CRON_SECRET`, plus `sql/024_push_reminders.sql`); `npm run
vapid` prints all four, `npm run check` tests the schedule maths. Setup:
`../docs/SETUP.md` §8; design: `../docs/design/reminders.md`.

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
| `FRONTEND_URL` | The frontend origin to redirect back to (the allowed web redirect target). |
| `ENABLE_EMAIL` | Optional: `true` asks each account's host at sign-in for permission to read its email address (`account:email`) and keeps the address in `trackerapp_account_emails` (D-41; needs `sql/027_account_email`, `028_email_sending` and `034`; `../docs/EMAIL.md`). Off, nothing is asked for or kept. A host that refuses the word is asked again without it. |
| `MODERATOR_DIDS` | Optional: the accounts that moderate (D-66), DIDs separated by commas or spaces. Unset, nobody does. A change goes live with a Redeploy. |
| `GROUP_HOST_CENSUS_KEY` | Optional: with a group host of our own, the key its count of groups is read with; the same as in the droplet's `.env`, 32 characters or more (D-70). Unset, `/api/admin/groups` has no figures. |
| `RESEND_API_KEY`, `EMAIL_FROM`, `EMAIL_UNSUBSCRIBE_SECRET`, `EMAIL_ADMIN_SECRET` | Optional: sending email through Resend (`../docs/SETUP.md` §9a has each, and the optional `EMAIL_REPLY_TO`, `EMAIL_POSTAL_ADDRESS`, `EMAIL_APP_URL`). Without the first three nothing sends. |
| `NATIVE_HTTPS_REDIRECTS` | Optional: the native app's claimed https callback(s), comma-separated, e.g. `https://<frontend-domain>/oauth/native` (an associated domain of the app). The one to use. Leave unset until the iOS app ships. |
| `NATIVE_REDIRECT_URIS` | Optional fallback: a private-use scheme callback, e.g. `app.ethogram://oauth/callback`. Any app on a device can claim a scheme: don't set it in production where the https kind works (below). |
| `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_MONTHLY`, `STRIPE_PRICE_YEARLY` | Optional: Stripe supporters (unset, the Stripe endpoints answer 503 and the web sheet offers Patreon only). With Stripe on, the webhook secret is required: without it the webhook applies nothing. |
| `STRIPE_PORTAL_CONFIGURATION` | Optional: the billing portal configuration (`bpc_…`) Manage your support opens. Unset, the Stripe account's default. |
| `GROUP_GATE_SECRET` | Optional: what the gate in front of the app's own group host asks `/groups/gate` with (D-73, `../group-host/README.md`). Unset, that answers 503. |
| `GROUP_DAYS`, `FREE_GROUPS`, `SUPPORTER_GROUPS` | Optional: how many days of logging before a first group there, and how many at a time without and with support (`lib/group-room.js`). Unset: 7, 1 and 5. |
| `USAGE_TIME_ZONE` | Optional: whose midnight a day starts at in the usage figures (D-71), as `Europe/London`. Unset, Eastern time (`America/New_York`). |
| `FREE_TRACKERS`, `FREE_BOARDS` | Optional: how many active trackers and custom boards the apps allow without supporting them (D-43, `lib/limits.js`). Unset, no limit; neither applies while Stripe can't take a payment. |
| `APPSTORE_BUNDLE_ID`, `APPSTORE_APP_APPLE_ID` | Optional: App Store supporters (both needed; unset, `/api/appstore/*` answers `503 not_configured`). The bundle id is `app.ethogram`; the Apple ID is the app's, from App Store Connect. |
| `APPSTORE_ONLINE_CHECKS` | Optional: `false` turns off OCSP checks on Apple's signing certificates (default on). |
| `APPSTORE_SANDBOX_BADGES` | Optional: `true` lets Sandbox purchases (TestFlight, sandbox testers) light the public badge. Keep it off in production, and set it only on a backend with its own Supabase project, never one sharing production's database: the public view reads each row's `counts` alone, so its Sandbox rows would light production's badge (and production's session tokens work there too). |
| `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID`, `APPSTORE_PRIVATE_KEY` | Optional: the In-App Purchase key (the `.p8` on one line, `\n` for newlines; a secret). Lets the backend stamp an account on a purchase made outside the app, and read Apple's notification history. |

### Native app sign-in

The iOS app (`../docs/ios/`) signs in through this same backend. It calls
`/oauth/login?handle=<h>&redirect_uri=<its callback>` with
`Accept: application/json`, opens the `authUrl` it gets back in an
`ASWebAuthenticationSession`, and the callback ends at its callback with
`?session=<token>&did=<did>` (or `?error=<message>` for a denial, or a
failure once the sign-in's state was read). The account's server still
redirects only to this backend's https callback; the client metadata does
not change. The app's callback is one of two kinds, each listed exactly:

- **A claimed https address** (`NATIVE_HTTPS_REDIRECTS`, the one to use),
  e.g. `https://<frontend-domain>/oauth/native`: the app holds that host as
  an associated domain (`webcredentials`, its `apple-app-site-association`
  served there) and its session intercepts the address
  (`ASWebAuthenticationSession.Callback.https(host:path:)`). No other app
  can claim it, so a session sent there reaches the app's own sheet, or the
  person's own browser when someone else started the sign-in from a link
  (on the frontend's domain the web app drops a `?session=` it didn't ask
  for; on another, nothing at that path may read the query). The entry must
  be https, canonical, on a public domain, with a path and no port, query
  or fragment. Don't list that path for universal links (`applinks`).
- **A private-use scheme** (`NATIVE_REDIRECT_URIS`, the fallback, off unless
  set), e.g. `app.ethogram://oauth/callback`. Any app on a device can
  register a scheme, and the session goes to whichever app claims it, so a
  sign-in an attacker started (a link to `/oauth/login` naming the victim's
  handle) could end in the attacker's app. So a scheme sign-in asks the
  account's server for its consent page (`prompt=consent`), and is refused
  (`400 { code: 'NATIVE_CONSENT_UNSUPPORTED' }`, before anything is sent to
  the server) when the server's metadata doesn't list `consent` in
  `prompt_values_supported`; one that ignored the prompt would bring back
  the silent approval a returning account gets. Even then the person may
  approve a consent page they didn't start: don't set it in production
  where the https kind works. The backend warns at start when it is set.

Both kinds:

- A native redirect must be one of the entries character for character;
  `isAllowedFrontend` never matches an opaque origin (every custom-scheme,
  `data:` or `file:` URL has the origin `"null"`), and a web redirect must be
  http or https on `FRONTEND_URL`'s origin. An entry in the wrong list, or
  not in canonical form, is ignored with a warning naming its list.
- A native sign-in passes no other query param on to the account's server.
- `/oauth/step-up` takes the same native redirects.
- So does `/groups/login` (signing in as an Atmosphere Group,
  `../docs/GROUPS.md`), and it answers with the `redirect_uri` it kept, so the
  app opens nothing that would end on the website. Its return carries
  `group-signin` with `group` or `error`, never a session: that stays on this
  server, under the person whose token asked. So the scheme kind forces no
  consent page there. Any app or page can forge that return: the app asks
  `/groups/session` whether it is signed in. A repeat of the same return is
  sent the same way as the first, as at `/oauth/callback`, and a host that
  doesn't say who approved is refused.
- With both unset, the web flow is exactly as before. `npm run check` runs
  `scripts/check-native-auth.mjs`, which pins both, and
  `scripts/check-groups.mjs` for the group sign-in.

### Supporters

Stripe, the App Store and Patreon all end in one private table,
`trackerapp_supporter_entitlements` (`../sql/027_supporters_apple.sql`):
one row per subscription, written through `trackerapp_apply_entitlement`,
which never lets an older event overwrite a newer one, and
`trackerapp_claim_entitlement`, which only fills the DID of a purchase nobody
holds (a verify's claim). The public badge reads the `trackerapp_supporters` view: the DIDs
that support now (`did`, and `status` always `active`), nobody who stopped,
was refunded or only bought in Sandbox. `lib/supporters.js` (the union rule, the merge and the claim, the
SQL's JS twins), `lib/stripe.js`, `lib/appstore.js` (Apple's events, who owns
a purchase, verification: Production first, then Sandbox), `lib/apple-roots.js`
(Apple Root CA - G3, embedded) and `lib/appstore-db.js` (the account tokens
and the notification log). `npm run check` runs `scripts/check-appstore.mjs`
(also `npm run check:appstore`). The flow, setup and deploy order:
`../docs/SUPPORTERS.md`.

## Database

Apply these SQL files (in `../sql/`) to your Supabase project before logging in:

- `001_oauth_tables.sql` — `oauth_sessions`, `oauth_state`, `frontend_sessions`.
- `002_oauth_locks.sql` — `oauth_locks` + `acquire_oauth_lock` / `release_oauth_lock`
  RPCs (the cross-instance refresh lock; `lib/refresh-lock.js` says when it is
  taken, and why `@atproto/oauth-client` is pinned).

The optional features need their own: `024_push_reminders.sql` (reminders),
`016_supporters.sql` then `027_supporters_apple.sql` (supporters; deploy this
backend first, then apply 027 right after it is live, and never run a backend
from before 027 again once it is in: `../docs/SUPPORTERS.md`),
`021_moderation.sql` (reports), `038_moderation_actions.sql` (what moderators
do about them; deploy this backend and the web app first, then apply it, then
set `MODERATOR_DIDS`: `../docs/SETUP.md` §9b; never expose the
`trackerapp_private` schema it makes), `027_account_email.sql`,
`028_email_sending.sql` and `034_terms_and_email.sql` (the terms step, and
with `ENABLE_EMAIL` the account's address and its email choices; without 034
nobody is asked to accept anything and `/account/terms` answers 503).
`../docs/SETUP.md` has the full list and what is applied where.

## Deploy

Deploy as **its own Vercel project**, separate from the frontend:

- **Root Directory** = `backend/` (Vercel project settings).
- Set all the env vars above in the project.
- A push to `main` that changes nothing that runs here isn't built
  (`scripts/skip-build.sh`, `vercel.json`'s `ignoreCommand`). A changed env var
  needs a Redeploy of the current deployment (`../docs/SETUP.md` §3).
- Point your custom domain at it and make sure `OAUTH_CLIENT_ID` /
  `OAUTH_REDIRECT_URI` use that exact domain.

The frontend is a second Vercel project (repo root) that reaches this backend via
`VITE_BACKEND_URL`; CORS is already configured here for cross-origin calls.
A browser keeps the answer to its preflight for up to two hours
(`Access-Control-Max-Age` in `vercel.json`), so a request header or a method
the app is to send for the first time is allowed here, and live, two hours
before the app sends it.

## Local development

```bash
npm install
npm run dev   # vercel dev
```

For local OAuth you need the `OAUTH_CLIENT_ID` / `OAUTH_REDIRECT_URI` to be a
publicly reachable URL the PDS can fetch and redirect to — point them at the
deployed backend or a tunnel (e.g. ngrok), not `localhost`.

The backend asks the hosts accounts name only over https and only at public
addresses (`lib/hosts.js`; `npm run check` covers it). To have it read from a PDS
on your own machine, name that origin in `PRIVATE_HOST_ORIGINS`
(`env.example`), in development only.
