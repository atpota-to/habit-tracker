# Supporting the app (Stripe, the App Store, Patreon)

You and Settings have a **Support the app** row (plan P6.15,
`screens/settings/SettingsRows.jsx`, over `services/supporterService.js` and
`hooks/useSupportInfo.js`) that opens the Support sheet, inviting optional
financial support. Three paths, one badge:

- **Stripe**: a recurring subscription (monthly / yearly) run through the BFF
  backend, offered on the web.
- **The App Store**: the same two subscriptions bought in the iOS app with
  StoreKit (the app is planned: `docs/ios/port/24-supporters-storekit.md`;
  the backend side below is built).
- **Patreon**: a plain outbound link (no tracking).

All are optional. If neither Stripe nor Patreon is configured (no
`VITE_BACKEND_URL`, or the backend's status says Stripe isn't set up, and
`VITE_PATREON_URL` is empty) and you aren't a supporter, the web row isn't
shown, so it's safe to ship before wiring payments.

**What a supporter gets: the badge, and nothing more.** The sheet says so
("Nothing you track depends on it."). The badge shows on You, feed cards,
replies and the leaderboard (`screens/you/SupporterBadge.jsx`,
`hooks/useSupporters.js`), and someone's profile carries a Supporter chip.
Nothing else in the app reads supporter status.

## How it fits together

```
 web ── form POST (plan, session token) ──► api/stripe/create-checkout-session ──► Stripe Checkout
 Stripe ── webhook ──► api/stripe/webhooks ──┐
                                             │ trackerapp_apply_entitlement('stripe', …)
 iOS ── POST api/appstore/account-token ──►  │   trackerapp_appstore_accounts (did → random UUID)
 iOS ── purchase(.appAccountToken(uuid)) ──► App Store
 iOS ── POST api/appstore/verify (JWS) ──────┤ trackerapp_apply_entitlement('apple', …)
 App Store ── api/appstore/notifications ────┤   (+ trackerapp_appstore_notifications, the log)
                                             ▼
                      trackerapp_supporter_entitlements   (private: one row per subscription)
                                             │
                      trackerapp_supporters  (public VIEW: did, status; current supporters only) ◄── the badge (anon reads)
 web + iOS ── GET api/stripe/status (Bearer) ◄── the union for the session's DID
```

- **One row per subscription** (`sql/027_supporters_apple.sql`):
  `trackerapp_supporter_entitlements`, keyed `(provider, external_id)`:
  a Stripe subscription id, an App Store original transaction id, or
  `legacy:<did>` for a row carried over from `sql/016`. It holds the DID,
  the state (`active`, `grace`, `billing_retry`, `expired`, `refunded`,
  `revoked`, `inactive`), the plan (`tier`, `product_id`), the App Store's
  environment, `counts` (false for a Sandbox purchase unless
  `APPSTORE_SANDBOX_BADGES`), the expiry and grace dates, `will_renew`, the
  Stripe customer id (`customer_ref`) and `signed_at`. Private: RLS on, no
  policy, revoked from `anon` and `authenticated`.
- **Ordered writes.** Every write goes through
  `trackerapp_apply_entitlement` (EXECUTE for `service_role` only), and an
  event older than the stored one (`signed_at`: Stripe's `event.created`,
  Apple's `signedDate`) is not applied, so a retried or out-of-order event
  can't undo a refund or revive a lapsed subscription. A `signed_at` counts
  as at most five minutes past the database's clock (and a Stripe event's
  as at most now, `lib/stripe.js#stripeSignedAt`), so an event dated in the
  future can't hold a row against every real one after it.
- **The union.** A DID is a supporter while any of its rows counts and is
  `active` (and not more than a day past `expires_at`) or in `grace` (until
  `grace_expires_at`). `trackerapp_supporters` is now a **view** of exactly
  that: one row per DID that supports **now**, `did` and `status` (always
  `active`, kept so the web's `status=eq.active` query is unchanged). A DID
  whose support ended, was refunded or was only ever a Sandbox purchase
  (TestFlight, App Review) is absent, not `inactive`, so anyone can read who
  supports and nobody can read how, how much, or who stopped. `backend/lib/supporters.js` has its JS twins
  (`isActiveNow`, `mergeEntitlement`: a parity contract with the SQL) and
  `readSupport`, which `/api/stripe/status` answers from:
  `{ success, authenticated, stripeConfigured, appStoreConfigured, supporter:
  { active, tier, source, sources } | null }` (`source` the provider of the
  newest support that counts, `sources` every provider that counts now:
  `apple`, `patreon`, `stripe`). 200 with `supporter: null` means not a
  supporter; 503 means unknown (the clients keep what they knew).
- `sql/016`'s table is kept, private, as `trackerapp_supporters_016` (its
  rows, with their handles and Stripe ids, were copied into entitlements);
  it is dropped by a later migration once no rollback is wanted.

### Stripe

- Price ids live **only on the backend** (`STRIPE_PRICE_MONTHLY` /
  `_YEARLY`). The frontend posts a plan name (`"monthly"`/`"yearly"`); the
  backend maps it.
- **Checkout is session-bound.** The web posts the plan and its session
  token (the `session_token` form field, or `Authorization: Bearer`); the
  backend takes the DID from the session and stamps it into Stripe metadata,
  so the webhook can attribute the subscription back to the account. A DID,
  handle or price id in the form is ignored (401 without a live session, 400
  for a plan it doesn't know), so no one can start a subscription in someone
  else's name. The handle is no longer sent to Stripe or stored on our side.
- **The webhook only takes signed events.** Without
  `STRIPE_WEBHOOK_SECRET` it answers 503 and applies nothing, except under
  `NODE_ENV=development` (vercel dev, the Stripe CLI).
- The webhook writes one entitlement per subscription: `active` for
  `active`/`trialing`/`past_due` on one of the supporter prices, else
  `inactive` (a subscription to any other price the Stripe account sells
  never lights the badge). A lapsed Stripe row keeps its customer id, so
  **Manage your support** (the billing portal) still opens for someone whose
  subscription ended; the portal opens the customer of the newest Stripe row
  that counts now, and only with none, the newest one.

### App Store (iOS)

- **Who a purchase belongs to.** `POST /api/appstore/account-token`
  (Bearer) returns the session DID's app account token, a random UUID issued
  once per DID and kept in `trackerapp_appstore_accounts`. The app passes it
  to the purchase, and Apple returns it in every transaction and
  notification. Only that endpoint, behind the session, binds a token to a
  DID, and a DID in a request body is always ignored.
- **`POST /api/appstore/verify`** (Bearer, `{ signedTransaction,
  signedRenewalInfo? }`): the app posts what it bought or found so the badge
  shows at once. It verifies the JWS against Apple's root (Production, else
  Sandbox), refuses another app's or a family-shared one (422), and binds
  the subscription to the session's DID only: a token issued to another DID,
  or a row another DID holds, is `409 other_account`. A purchase with no
  token (bought outside the app, an offer code) is claimed by the first
  account that verifies it, and with the In-App Purchase key set the backend
  stamps that DID's token on it with **Set App Account Token**. Answers the
  same `supporter` as the status.
- **`POST /api/appstore/notifications`**: App Store Server Notifications V2,
  Production and Sandbox. Verified, logged by `notificationUUID` in
  `trackerapp_appstore_notifications` (type, subtype, environment, the
  original transaction id, times; never the payload), applied once (a
  duplicate answers 200), and owned by the token's DID, else the row's, else
  stored unclaimed (no badge for anyone until a verify claims it). A
  notification that doesn't verify answers 400; a database error 500, and
  Apple retries 5 times over about 6.5 days (production only).
- Apple's events and the state they set (`lib/appstore.js#entitlementFromApple`):
  a purchase, renewal or `REFUND_REVERSED` is `active`; a failed renewal in
  the billing grace period is `grace`; after it `billing_retry`; `EXPIRED`
  `expired`; `REFUND` `refunded`; `REVOKE` or a family revoke `revoked`.
  Spec 24 §4.4 has the whole table.
- **Environments.** Production purchases light the badge; Sandbox ones
  (TestFlight, sandbox testers, App Review) only with
  `APPSTORE_SANDBOX_BADGES=true`. Xcode's StoreKit Testing is never
  verified.
- **Manage.** An App Store subscription is changed in the Apple Account's
  settings, not Stripe's portal: the web sheet tells someone who supports
  only through the App Store so, with no Manage button.
- Off until `APPSTORE_BUNDLE_ID` and `APPSTORE_APP_APPLE_ID` are set (and
  Supabase): each endpoint answers `503 not_configured`, and the status says
  `appStoreConfigured: false`.

### Patreon

A link only (`VITE_PATREON_URL`); the sheet offers **Manage on Patreon** to
a supporter whose source is Patreon. Rows carried over from `sql/016` with
`source = 'patreon'` became `provider = 'patreon'`, `external_id =
'legacy:<did>'`. A new one is entered by hand through the function, e.g.
`select * from trackerapp.trackerapp_apply_entitlement('patreon',
'<member id>', '<did>', 'active', null, null, null, true, null, null, null,
null, now());` (and `'inactive'` when it ends).

## Setup

### 1. Database

`sql/016_supporters.sql`, then `sql/027_supporters_apple.sql`, against the
shared Supabase project (the `trackerapp` schema must already be in the
project's API → *Exposed schemas*, same as the other tables). 027 reloads
PostgREST's schema cache itself. Before applying it, run the query in its
header ("BEFORE APPLYING"): it lists anything else built on
`trackerapp_supporters`, which the rename would carry along to the private
table. Once 027 is applied, 016 can't be run again (it stops at its index on
what is now a view).

**Deploy order** (all the same day):

1. Deploy the backend (with the App Store env below, if wanted). Until 027
   is applied its Stripe and App Store writes fail with 500 (Stripe retries
   for up to three days, Apple as above) and `/api/stripe/status` answers
   503 (the clients keep what they knew).
2. Apply `sql/027`. Not the other way round: the old webhook only logs a
   failed write into the view and answers 200, so Stripe would never retry
   those events.
3. The web (the same push is fine). Its checkout posts a session token,
   which only this backend reads: against an older backend it would start a
   subscription with no DID the webhook could attribute, while the old web
   against this backend is refused (401) before any payment.

### 2. Stripe dashboard
1. Create two **recurring** prices (monthly, yearly) under a "Supporter" product.
2. Add a webhook endpoint at `https://<backend-domain>/api/stripe/webhooks`
   subscribed to:
   - `customer.subscription.created`
   - `customer.subscription.updated`
   - `customer.subscription.deleted`
3. Enable the **Customer Billing Portal** (Settings → Billing → Customer portal)
   so supporters can manage/cancel: the sheet's **Manage your support** button
   uses it (a Patreon supporter gets **Manage on Patreon** instead, and an App
   Store one the line about the Apple Account's settings).

### 3. App Store Connect (for the iOS app)
Spec 24 §9.1 has every step. For the backend:
1. Note the app's **Apple ID** (App Information) for `APPSTORE_APP_APPLE_ID`.
2. **App Store Server Notifications** (App Information): the Production and
   Sandbox URLs both `https://<backend-domain>/api/appstore/notifications`,
   **Version 2**.
3. Optional, an **In-App Purchase key** (Users and Access → Integrations →
   In-App Purchase): its issuer id, key id and `.p8` go in the
   `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID` and `APPSTORE_PRIVATE_KEY`
   settings. It lets the backend stamp a token on a purchase made outside
   the app, request a test notification, and read the notification history.

### 4. Backend env (`backend/`)
```
STRIPE_SECRET_KEY=sk_...
STRIPE_WEBHOOK_SECRET=whsec_...
STRIPE_PRICE_MONTHLY=price_...
STRIPE_PRICE_YEARLY=price_...

APPSTORE_BUNDLE_ID=to.atpota.tracker
APPSTORE_APP_APPLE_ID=<the app's Apple ID>
# APPSTORE_ONLINE_CHECKS=false      (OCSP checks on Apple's certificates; default on)
APPSTORE_SANDBOX_BADGES=false       (true only on a staging backend)
APPSTORE_ISSUER_ID=                 (optional, the In-App Purchase key)
APPSTORE_KEY_ID=
APPSTORE_PRIVATE_KEY=               (one line, \n for newlines; a secret)
```
`FRONTEND_URL` (already set for OAuth) is where Stripe returns the user after
checkout: success lands on `/settings?support=success`. Keys and secrets go in
the Vercel project's environment variables, never in a committed file.

### 5. Frontend env (root)
```
VITE_PATREON_URL=https://www.patreon.com/yourpage   # optional
```
Stripe is reached through the existing `VITE_BACKEND_URL`; there's no Stripe key
in the browser (Checkout is a hosted redirect).

## Operations

- **After an App Store outage** longer than Apple's retries: **Get
  Notification History** (needs the In-App Purchase key;
  `getNotificationHistory(null, { startDate, endDate, onlyFailures: true })`,
  then each `paginationToken`) and post each `signedPayload` to the
  notifications endpoint again (it is idempotent).
- **Checking the endpoint:** App Store Connect's **Request a Test
  Notification** (or `requestTestNotification()`) is answered 200 and writes
  only its log row.
- Logs carry the notification type, verification statuses and errors, never
  a JWS, a token or a customer id.

## Notes

- `backend/api/stripe/webhooks.js` disables Vercel's body parser
  (`module.exports.config = { api: { bodyParser: false } }`, CommonJS like
  every other handler, so it loads in node) so Stripe's signature can be
  verified over the raw body, same pattern as anisota-cocoon. Apple's
  notifications keep the default parser: the JWS verifies itself.
- Apple's root certificate (Apple Root CA - G3) is embedded in
  `backend/lib/apple-roots.js` with its SHA-256, which `check-appstore.mjs`
  checks.
- `cd backend && npm run check` runs `scripts/check-appstore.mjs` (the
  union, the merge, Apple's events, who owns a purchase, the three endpoints
  over fakes, Stripe's write path, webhook and checkout over a fake Stripe,
  and the real library refusing forged payloads); the root
  `scripts/check-referrals.mjs` covers the status and the portal.
