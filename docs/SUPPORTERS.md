# Supporting the app (Stripe, Patreon and the App Store)

You and Settings have a **Support the app** row (plan P6.15,
`screens/settings/SettingsRows.jsx`, over `services/supporterService.js` and
`hooks/useSupportInfo.js`) that opens the Support sheet, inviting optional
financial support. Three ways to pay:

- **Stripe** (the web app): a recurring subscription (monthly or yearly) run
  through the BFF backend.
- **Patreon** (the web app): a plain outbound link (no tracking).
- **The App Store** (the iOS app): the same two plans as auto-renewable
  subscriptions sold through Apple. The iOS app shows no Stripe or Patreon
  link. See "App Store (iOS)" below; the spec is
  `docs/ios/port/24-supporters-storekit.md`.

**What a supporter gets** is one thing, whichever way they paid: a supporter
badge beside their name, for as long as the support lasts. The sheet says so
("Support pays for running the app, and a supporter badge shows beside your
name. Nothing you track depends on it."). Nothing else is promised or built:
no feed prominence, no credit, no extra features.

All of it is optional. If nothing is configured (no `VITE_BACKEND_URL`, or the
backend's status says Stripe isn't set up, and `VITE_PATREON_URL` is empty)
and you aren't a supporter, the row isn't shown, so it's safe to ship before
wiring payments.

## How it fits together

```
Support the app ─► useSupportInfo ─► supporterService.js
                                    │  form POST (plan, session token)
                                    ▼
        backend/api/stripe/create-checkout-session.js ─► Stripe Checkout
                                                              │ webhook
                                                              ▼
        backend/api/stripe/webhooks.js ─► trackerapp_supporter_entitlements
                                           (private; one row per subscription)
 iOS app ─► backend/api/appstore/verify.js ─────────────────► (same table)
 Apple   ─► backend/api/appstore/notifications.js ──────────► (same table)
                                                              │
          useSupportInfo ◄── backend/api/stripe/status.js ◄───┤  GET (Bearer)
          the badge beside names ◄── trackerapp_supporters ◄──┘  (public view)
```

- Price ids live **only on the backend** (`STRIPE_PRICE_MONTHLY` / `_YEARLY`).
  The frontend posts a plan name (`"monthly"`/`"yearly"`); the backend maps
  it, and sells nothing else: a price in the form is not read.
- **Checkout is bound to the session.** The form carries the frontend
  session token (`session_token`, as the billing portal's does), and the DID
  that will wear the badge is the session's, never one from the form: 401
  without a session. That DID rides through Stripe metadata, so the webhook
  can attribute the subscription back to the account. (The web still sends
  `user_did` for a backend older than this; the backend ignores it.)
- **The webhook takes only signed events about this app's plans.** Without
  `STRIPE_WEBHOOK_SECRET` it answers 503 and writes nothing (and the status
  says `stripeConfigured: false`, so the web offers no checkout whose payment
  could never become a badge). A subscription on a price that isn't one of
  the two plans is answered 200 and not written, unless it is already on
  file, so another product billed from the same Stripe account lights no
  badge here.
- **Entitlements** (`sql/025_supporters_apple.sql`,
  `backend/lib/supporters.js`). `trackerapp_supporter_entitlements` is
  private (service role only) and holds one row per Stripe subscription, per
  App Store subscription and per hand-entered Patreon row. A DID is a
  supporter while **any** of its rows is active, so cancelling a Stripe plan
  never takes the badge from someone still paying through the App Store, and
  the other way round. Every write carries when the provider signed the
  event (Stripe's `event.created`, Apple's `signedDate`), and an event older
  than the one stored is not applied, so retries and late deliveries can't
  undo a newer change. Stripe's `event.created` is in whole seconds, so
  within one second a subscription's `created` counts before its `updated`
  and `updated` before `deleted`, whichever arrives first (Checkout makes
  `created`, incomplete, and `updated`, active, together); two `updated`
  events of the same second still apply in the order they arrive.
- **The public badge** is `trackerapp_supporters`, a view with two columns,
  `did` and `status`, and one row per DID that supports the app now (its
  `status` is always `active`; someone who lapsed, was refunded or bought in
  the Sandbox has no row). The web and the iOS app read it with the public
  key, as they read the old table. It shows no provider, tier, customer id
  or transaction id. (Before 025 it was a table whose `stripe_customer` and
  `stripe_subscription` columns anyone could read.) The view runs with its
  owner's rights on purpose, because the client roles cannot read the table
  under it: Supabase's advisor reports a "security definer view", which is
  expected. Never set `security_invoker` on it; every badge would go dark.
- **Your own status** is `GET /api/stripe/status` (Bearer):
  `{ success, authenticated, stripeConfigured, appStoreConfigured,
  supporter: { active, tier, source, sources } | null }`. `source` and
  `tier` are those of the active row changed last; `sources` lists every
  provider active now (`apple`, `patreon`, `stripe`). `supporter: null` means
  "not a supporter"; a 503 means the backend couldn't read it, and the client
  keeps what it knew.

## Setup (Stripe and Patreon)

### 1. Database
Run `sql/016_supporters.sql`, then `sql/025_supporters_apple.sql`, against the
shared Supabase project. (The `trackerapp` schema must already be in the
project's API → *Exposed schemas*, same as the other tables.) Stripe needs
025 too: the webhook writes entitlements. On a project that already runs the
supporters feature, follow the order in "Deploying sql/025" below.

### 2. Stripe dashboard
1. Create two **recurring** prices (monthly, yearly) under a "Supporter" product.
2. Add a webhook endpoint at `https://<backend-domain>/api/stripe/webhooks`
   subscribed to:
   - `customer.subscription.created`
   - `customer.subscription.updated`
   - `customer.subscription.deleted`
3. Enable the **Customer Billing Portal** (Settings → Billing → Customer portal)
   so supporters can manage or cancel. The sheet's **Manage your support**
   button uses it (a Patreon supporter gets **Manage on Patreon** instead, and
   someone who supports only through the App Store gets a line saying it is
   changed in their Apple Account settings).

### 3. Backend env (`backend/`)
```
STRIPE_SECRET_KEY=sk_...
STRIPE_WEBHOOK_SECRET=whsec_...
STRIPE_PRICE_MONTHLY=price_...
STRIPE_PRICE_YEARLY=price_...
```
The first two are both required: without the webhook secret the webhook
refuses every event (503) and checkout is not offered. For local work,
`stripe listen` prints a `whsec_…` to use.
`FRONTEND_URL` (already set for OAuth) is where Stripe returns the user after
checkout; success lands on `/settings?support=success`.

### 4. Frontend env (root)
```
VITE_PATREON_URL=https://www.patreon.com/yourpage   # optional
```
Stripe is reached through the existing `VITE_BACKEND_URL`; there's no Stripe key
in the browser (Checkout is a hosted redirect).

## App Store (iOS)

The iOS app sells the supporter subscription through Apple (StoreKit 2): one
subscription group, `Supporter`, with `to.atpota.tracker.supporter.monthly`
and `to.atpota.tracker.supporter.yearly`. The app side is not built yet (port
plan N6.5); the backend side is, and is off until its env is set.

### The flow

1. **Who a purchase belongs to.** `POST /api/appstore/account-token` (Bearer)
   gives the signed-in DID its app account token: one random UUID per DID,
   kept in the private `trackerapp_appstore_accounts`. The app passes it to
   the purchase, and Apple returns it in every transaction and notification.
   The backend never takes a DID from a request body.
2. **The purchase.** The app posts the signed transaction to
   `POST /api/appstore/verify` (Bearer). The backend verifies Apple's
   signature (Production first, then Sandbox), checks the purchase belongs
   to the session's DID, writes the entitlement row and answers
   `{ success, supporter }`, so the badge shows at once. A purchase that
   carries another DID's token answers `409 other_account`.
3. **Every later change** (renewal, a failed payment and its grace period,
   expiry, refund, revoke) comes from Apple as an App Store Server
   Notification (V2) to `POST /api/appstore/notifications`. Each is verified,
   logged once by its `notificationUUID` in the private
   `trackerapp_appstore_notifications`, and applied in order. A transaction
   of an earlier period than the one on file never moves the row: not when
   the app posts it, and not when Apple refunds an earlier charge of a
   subscription it says still stands. A transaction an upgrade replaced is
   ignored (`422 superseded` from verify).
4. **Sandbox** purchases (TestFlight, sandbox testers, App Review) are stored
   but light no public badge unless `APPSTORE_SANDBOX_BADGES=true`.
5. **On the web** an App Store supporter wears the badge like anyone else.
   Their Support sheet reads "You support the app through the App Store. You
   can change it in your Apple Account settings." and has no **Manage your
   support** button, since Stripe's portal has nothing to show. The web never
   offers checkout to anyone the status calls a supporter.

`backend/lib/appstore.js` holds the verification and the mapping from Apple's
events to a state; `backend/scripts/check-appstore.mjs` (`npm run
check:appstore` in `backend/`) checks all of it with no network.

### Backend env (`backend/`)

```
APPSTORE_BUNDLE_ID=to.atpota.tracker
# The app's Apple ID, a number: App Store Connect → the app → App Information → Apple ID.
APPSTORE_APP_APPLE_ID=
# OCSP revocation checks on Apple's signing certificates (default on).
# APPSTORE_ONLINE_CHECKS=false
# true lets Sandbox purchases (TestFlight, sandbox testers) light the public
# badge. Keep false in production; a staging backend may set it.
APPSTORE_SANDBOX_BADGES=false
# Optional In-App Purchase key (Users and Access → Integrations → In-App
# Purchase): Set App Account Token for purchases made outside the app, test
# notifications, notification history. The key on one line, \n for newlines.
APPSTORE_ISSUER_ID=
APPSTORE_KEY_ID=
APPSTORE_PRIVATE_KEY=
```

The first two are required. Without them the three `/api/appstore/*`
endpoints answer `503 not_configured` and `status` says
`appStoreConfigured: false`. They also need Supabase and `sql/025`.
`backend/env.example` has the same block with its comments.

### App Store Connect

1. The Paid Apps agreement must be active (Agreements, Tax, and Banking).
2. The app record for `to.atpota.tracker`; its **Apple ID** (App
   Information) is `APPSTORE_APP_APPLE_ID`.
3. Monetization → Subscriptions: the group `Supporter` with the two
   subscriptions above, both at level 1, Family Sharing off. Billing Grace
   Period on, 16 days, all renewals.
4. App Information → **App Store Server Notifications**: the Production and
   the Sandbox Server URL are both
   `https://<backend-domain>/api/appstore/notifications`, **Version 2**.
5. Optional: an In-App Purchase key (Users and Access → Integrations →
   In-App Purchase) for the three `APPSTORE_*` key variables.
6. With the key set, call **Request a Test Notification** and check its
   status: the endpoint answers the `TEST` notification with 200 and writes
   only its log row.

The full list (prices, localizations, review notes, sandbox testers, the
first submission) is spec 24 §3 and §9.1.

## Deploying sql/025

For a project that already runs the supporters feature on `sql/016`. The
order matters.

0. **Before anything, look at the 016 table** (the SQL editor, read only).
   016 kept one row per DID and the entitlements keep one per subscription,
   so two 016 rows that name one Stripe subscription become one entitlement
   (the row written last holds it, and the other DID loses the badge). This
   lists any such rows; no rows means nothing is dropped:

   ```sql
   SELECT COALESCE(NULLIF(stripe_subscription, ''), 'legacy:' || did) AS external_id,
          count(*), array_agg(did)
   FROM trackerapp.trackerapp_supporters
   GROUP BY 1, CASE WHEN source IN ('stripe', 'patreon') THEN source ELSE 'stripe' END
   HAVING count(*) > 1;
   ```

1. **Deploy the backend first** (and the web with it: checkout now needs the
   session token the new web sends). Until step 2 its Stripe and App Store
   writes fail with 500, which Stripe retries for up to three days and Apple
   for about six and a half, and `/api/stripe/status` answers 503, which the
   clients read as unknown. A page already open keeps what it knew; a page
   loaded in the gap doesn't know who supports the app, so its sheet shows
   the plans to a supporter too. The badge beside names is not affected.
   Keep the gap short. `STRIPE_WEBHOOK_SECRET` must be set by now: without
   it this backend answers every Stripe event 503.
2. **The same day, apply `sql/025_supporters_apple.sql`.** It moves the 016
   table aside as `trackerapp_supporters_016` (readable by nobody), carries
   its rows into the entitlements in that same run, creates the view, grants
   the backend's role (`service_role`) the three private tables by name and
   reloads PostgREST's schema cache. It is safe to run twice: a later run
   never reads the old table again. The retried events then land.
   **Then check the backend can read what it wrote to:** signed in on the
   web, `GET /api/stripe/status` must answer 200, not 503 (a 503 that stays
   means the backend's role cannot reach the new tables; the badge beside
   names would still work, since the view reads with its owner's rights, so
   nothing else shows it).
3. Not the other way round. The old webhook only logs a failed upsert and
   still answers 200, and it cannot write to a view, so every Stripe event
   that arrived between the migration and the new backend would be lost.
4. After an outage longer than Apple's retries, **Get Notification History**
   (the App Store Server API, with the In-App Purchase key) lists what was
   missed; posting each `signedPayload` to the notifications endpoint again
   is safe.
5. `trackerapp_supporters_016` is dropped in a later migration, once no
   rollback is wanted.

**Rolling back** (to the old backend on the 016 table). The kept table holds
supporters as they were when 025 ran: nothing the new backend wrote since is
in it.

```sql
DROP VIEW trackerapp.trackerapp_supporters;
ALTER TABLE trackerapp.trackerapp_supporters_016 RENAME TO trackerapp_supporters;
-- then run sql/016_supporters.sql again (it restores the read policy), and:
GRANT SELECT ON trackerapp.trackerapp_supporters TO anon, authenticated;
NOTIFY pgrst, 'reload schema';
```

Then redeploy the old backend. The entitlement rows stay where they are.
Applying 025 again later carries the 016 table over once more: a row the
old backend changed while rolled back (a cancellation, say) replaces the
entitlement of the first attempt, because it was written later, and a row
it did not touch leaves the entitlement as the new backend last wrote it.

The backend's logs carry the event or notification type and errors, never a
signed payload, an app account token or a customer id.

## Notes

- The badge shows on You, feed cards, replies and the leaderboard
  (`screens/you/SupporterBadge.jsx`, `hooks/useSupporters.js`), and someone's
  profile carries a Supporter chip. All of them read the public
  `trackerapp_supporters` view.
- `backend/api/stripe/webhooks.js` disables Vercel's body parser
  (`export const config = { api: { bodyParser: false } }`) so Stripe's signature
  can be verified over the raw body, the same pattern as anisota-cocoon. The
  App Store endpoints keep the parser: Apple posts JSON and the signed payload
  verifies itself.
- A webhook write that fails answers 500, never 200, and so does a lookup
  that failed while finding whose subscription an event is about (the row,
  or Stripe's own customer and checkout-session lookups). Stripe sends an
  event again only when it didn't get a 2xx. An event with nobody to give it
  to is answered 200 only when every lookup answered and none named a DID.
- Stripe checkout and the App Store path are both bound to the session:
  nobody chooses the DID that wears the badge by typing it into a request.
- `scripts/check-referrals.mjs` (from the repo root) checks the Stripe status,
  portal, webhook and checkout over entitlement rows, and the sheet's App
  Store line.
