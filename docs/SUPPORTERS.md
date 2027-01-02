# Supporting the app (Stripe, the App Store, Patreon)

You and Settings invite optional financial support (plan P6.15 and P18.8,
D-47; over `services/supporterService.js` and `hooks/useSupportInfo.js`):
someone who isn't a supporter has a **Support card** at the foot of You and at the top of
Settings (`screens/you/SupportCard.jsx`) and, on desktop, a **Support the
app** link in the sidebar; a supporter has the Support the app row in
Settings (`screens/settings/SettingsRows.jsx`). Each opens the Support sheet
("Where it is offered, and the sheet", below). Three paths, one badge:

- **Stripe**: a recurring subscription (monthly / yearly) run through the BFF
  backend, offered on the web.
- **The App Store**: the same two subscriptions bought in the iOS app with
  StoreKit (the app is planned: `docs/ios/port/24-supporters-storekit.md`;
  the backend side below is built).
- **Patreon**: a plain outbound link (no tracking); a Patreon supporter's
  badge is entered by hand (Patreon, below).

Three more ways in cost nothing: a list admins keep, a membership of
Anisota ("Full access without paying", below), and bringing friends ("Earned
by inviting friends", below).

All are optional. If neither Stripe nor Patreon is configured (no
`VITE_BACKEND_URL`, or the backend's status says Stripe isn't set up, and
`VITE_PATREON_URL` is empty) and you aren't a supporter, neither the card,
the link nor the row is shown, so it's safe to ship before wiring payments.

**What a supporter gets** (D-43): the badge, and no limit on how many active
trackers and custom boards they can use. No feature is paid, and nobody is
shown an ad, supporter or not, so the words never offer "no ads" as
something support buys. The badge is a mark with no word, a seal with a heart
cut out of it, after a supporter's name on You, feed cards, replies, the
leaderboard and a profile's head (`screens/you/SupporterBadge.jsx`,
`hooks/useSupporters.js`). It is a button named Supporter, and a press opens
a short sheet saying whose badge it is and what support pays for, with
Support the app for someone who could (`app/overlays.js#openSupporter`,
`screens/you/SupporterSheet.jsx`). The limits are under "The free limits",
below.

## Where it is offered, and the sheet (D-47)

`src/utils/supportPitch.js` holds the rules and every word (pure;
`scripts/check-support.mjs`).

- **The card** (You, after the badges; Settings, before the rows): the heart,
  "Support the app", the monthly price ("$5 a month") and one line: how much
  of what is free is in use ("10 of 12 active trackers · 0 of 2 custom
  boards", with a slot per tracker), the day the limits come back in the 30
  days after support ends, or with no limits "Paid for by the people who use
  it, not by ads." It shows to everyone who isn't a supporter once the
  status is known (this launch's read, or the reading kept on the device),
  so it never flashes for a supporter.
- **The sheet**: "Ethogram is paid for by the people who use it, not by ads
  or by selling your data.", what is free (the same slots and line), what
  support gives as ticked lines with a preview of your name wearing the
  badge, and in the sheet's foot, always in view, a button for each plan
  that says what pressing it costs: "Support for $5 a month", the primary,
  and "Support for $50 a year", which says how many months a year saves
  when it saves one or more; then a line about stopping and tax. A press
  goes straight to Checkout. (The plans were first a radio group over one
  button; on a phone the yearly one sat under the fold and wasn't seen.)
  Patreon is a quiet link under the card. A supporter's sheet is as it was:
  thanks, and Manage.
- **The prices are Stripe's own.** `/api/stripe/status` answers `prices: {
  monthly?, yearly? }`, each `{ amount, currency, interval, count,
  taxIncluded }`, read from the two configured prices
  (`backend/lib/stripe.js#planPrices`: at most every ten minutes, 30 seconds
  after a failure, 2.5 s at the longest, never failing the status). A plan
  with no price id isn't a key; one Stripe didn't answer for, or that can't
  be said in a few words (tiered, metered, archived, a custom amount), is
  null, and the sheet then offers it by name, as before. No price id is ever
  sent. Changing a price in Stripe means a new price id in the backend's
  settings and a Redeploy; the sheet follows within ten minutes.
- **What the button can't promise.** Checkout may show another currency
  (Stripe's Adaptive Pricing) or add tax, so the amount paid can differ from
  the button's; the sheet says tax may be added (or "Tax included" where the
  price says so) and nothing about currency. Turn Adaptive Pricing off for
  these prices if the button's figure must be the one charged.

## The free limits (D-43)

Without supporting the app, so many active trackers and custom boards can be
used at once. The numbers are the backend's, `FREE_TRACKERS` and `FREE_BOARDS`
(`backend/lib/limits.js`), so they can be raised or taken away without a
release. `/api/stripe/status` answers them as `limits: { trackers, boards }`
(either null for no limit) beside `supporter`, whose `endedAt` says when support
ended. **They are null while Stripe can't take a payment** (`isStripeReady`: the
key, the webhook's secret and a price), whatever the two are set to, since a
limit nobody can lift is a wall.

- **The app applies them, on use.** The web's rules are `src/utils/limits.js`
  (pure; `scripts/check-limits.mjs`), and the store marks each tracker and board
  past a limit (`overLimit`), refusing what D-43 says it can't do. Nothing on
  the server refuses a write: the outbox drops one that is refused for good, so
  a mistake there would lose what somebody logged.
- **Which stay in use:** the oldest. The rest are read only until one is
  archived or support starts. Nothing is deleted, moved or hidden.
- **After support ends** there are 30 days before the limits apply again.
- **When the app can't ask,** it goes by its last answer
  (`state/limitsStore.js`, the device's `tracker-support-<did>`), and with none
  it limits nothing.
- **To turn them off:** unset both and redeploy the backend. Each app takes the
  new answer the next time it opens or comes back to the front.

### Groups on our own host (D-73)

Support also gives up to five groups at a time on `groups.ethogram.app`, with
no wait, where anyone else has one, once they have logged on seven different
days. Unlike the limits above, **the server enforces it**, in every app: nothing
anyone wrote is lost by a refusal. `docs/GROUPS.md`, "Who may start a group",
has the rule, and `/api/stripe/status` says the two numbers as `groups: { free,
supporters }` (null with no host set), which is where the Support sheet's "Start
up to 5 groups, with no wait" comes from. There are no 30 days here when
support ends, and nothing to lose: their groups go on, and only a new one has to
wait for room.

## Full access without paying (D-55)

Everything a supporter has, for two kinds of people who don't pay (`sql/037`):

| | Who | Where it is | How it starts and ends |
|---|---|---|---|
| `grant` | people on a list admins keep | a row each in `trackerapp_supporter_entitlements` (`provider = 'grant'`, `external_id` the DID, `tier` `admin` or `member`) | Settings → Admin → **People with full access**, or the statement below |
| `anisota` | every current member of Anisota | nothing of ours: the private view `trackerapp_anisota_members` reads `public.membership_tiers`, which Anisota's server keeps in the same Supabase project | by itself, with the membership there |

**The first admin** is made by hand, in the Supabase SQL editor:

```sql
select trackerapp.trackerapp_set_access('did:plc:…', 'admin');
```

It answers `ok`. From then on an admin does it in the app, at
`/settings/access`, by name or handle. By hand, `'member'` gives full access and
`null` takes it away (`last_admin` means it was refused: the list always keeps
one admin).

- **Who is an Anisota member**: a row whose `tier` is `cocoon`, `moth`,
  `lepidopterist` or `team`, the same four Anisota's server counts
  (`anisota-cocoon`, `lib/membership.js`). That covers Stripe subscriptions,
  people put on one of its lists by hand, and its team. A cancelled membership
  is a member until the period ends, since Anisota's row changes only then.
  **If Anisota adds a tier, add it here too**: `sql/037`'s view and
  `check-access`.
- **Patrons of Anisota's old Patreon** who have never opened Anisota since have
  no row there, so nothing here knows them. Opening Anisota once makes one, or an
  admin adds them here.
- **The badge** (`trackerapp_supporters`) has both, but only for accounts that
  have used Ethogram (two kinds of public record, the rule of 032's
  `trackerapp_accounts_here`): the view is open to anyone, and must not be a list
  of Anisota's members. It never says which way.
- **When it ends**, the badge goes at once and the free limits wait 30 days
  from then, as for any support (`endedAt`: when an admin took it away, or when
  Anisota's row last changed for someone who had paid).
- **`/api/stripe/status`** reads both. `source` is `anisota` or `grant` only when
  nothing that is paid for counts, so a subscription is always the one the sheet
  offers to manage; `sources` has every one; `admin: true` is said to an admin. If
  the view can't be read, whoever has other support keeps it and anyone else is
  told "unknown" (503), never "not a supporter".
- **The server** is `backend/lib/access.js` behind `GET` and `POST
  /api/admin/access`. Every call asks the database whether the session's account
  is an admin now, and the one write, `trackerapp_set_access`, asks again in the
  same transaction. `GET` answers the list (DIDs and roles) and how many Anisota
  members there are, never who.
- **Delete account** deletes a `grant` row; Anisota's are Anisota's.
- **Anisota's migrations**: one that drops `public.membership_tiers`, or changes
  the type of a column the view reads, is refused while the view stands on it.
  037's header says what to drop first; run 037 again after.
- **Checks**: `cd backend && npm run check` runs `check-access` (the SQL for real,
  over PGlite, and the endpoint); `node scripts/check-full-access.mjs` the web.

## Earned by inviting friends (D-77)

Three friends give three months of everything a supporter has, ten give a year
(`sql/042`). Asked for and decided by the owner on 2027-01-02.

- **The numbers** are `STEPS` and `DAYS` in `backend/lib/invites.js`, and go out
  with the status, so changing them needs no SQL and no release of either app.
  The apps promise nothing where the status says nothing (`invites: null`: no
  `sql/042`, an older backend, a read that failed).
- **A friend counts** when their account says who invited them (the public
  `app.ethogram.referral` record), they are new (they first accepted the terms
  after the person who invited them did, and said so within 14 days of it), they
  have made a tracker, and they have logged by hand on three different days. A
  day is the day our index first heard of the log, and the log is for that day or one
  of the two before it, so it takes three days of use and not one evening.
- **Who never counts**: an account that only logs in a private space, since the
  index never hears of it; one whose trackers only count themselves; yourself.
- **It is worked out when the person's app asks** for their status
  (`trackerapp_invites`, called by `api/stripe/status.js`): who counts is
  written to `trackerapp_invited_friends` (private), and a step that has been
  reached becomes a row of `trackerapp_supporter_entitlements`, `provider =
  'invites'`, `external_id` `<DID>/<friends>`, with its end. No job runs for it.
- **Each step once, the highest reached.** At ten it is a year from that day.
- **Beside other support it waits.** Somebody who pays, or was given full access,
  earns the step and it begins at the first ask after that ends (`waiting` in
  the answer). If they start paying while it runs, it runs on beside it.
- **Everything else is as for any support**: the public badge, the limits, 30
  days after it ends, `endedAt`. `source` is `invites` only when nothing that is
  paid for counts.
- **By hand**: to take one back, set its row's `state` to `expired` and
  `expires_at` to now; the step isn't given again, since its row is there.
- **Delete account** deletes the friends they brought and the rows it earned.
  When it was the friend who deleted theirs, the count stays and who it was is
  taken off.
- **The status's answer**: `invites: { steps, days, joined, counted, given,
  until, waiting, granted, friends: [{ did, state }] }`, `state` being
  `counted`, `started` or `before` (here before the invite). Only ever the
  asker's own.
- **The words** are `src/utils/invites.js` (pure; `scripts/check-invites.mjs`);
  the SQL, run for real over PGlite, is `backend/scripts/check-invites.mjs`.
- **After any re-run** of 028, 031, 032, 034, 038, 040 or 041, run `sql/042` again: it makes
  two of their functions with its table in them.

## How it fits together

```
 web ── form POST (plan, session token) ──► api/stripe/create-checkout-session ──► Stripe Checkout
 Stripe ── webhook ──► api/stripe/webhooks ──┐
                                             │ trackerapp_apply_entitlement('stripe', …)
 iOS ── POST api/appstore/account-token ──►  │   trackerapp_appstore_accounts (did → random UUID)
 iOS ── purchase(.appAccountToken(uuid)) ──► App Store
 iOS ── POST api/appstore/verify (JWS) ──────┤ trackerapp_apply_entitlement('apple', …) + trackerapp_claim_entitlement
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
- **Ordered writes.** Every event goes through
  `trackerapp_apply_entitlement` (EXECUTE for `service_role` only), and an
  event older than the stored one (`signed_at`: Stripe's `event.created`,
  Apple's `signedDate`) is not applied, so a retried or out-of-order event
  can't undo a refund or revive a lapsed subscription. A `signed_at` counts
  as at most five minutes past the database's clock (and a Stripe event's
  as at most now, `lib/stripe.js#stripeSignedAt`), so an event dated in the
  future can't hold a row against every real one after it. The one other
  write is a verify's claim of a purchase nobody holds:
  `trackerapp_claim_entitlement` (EXECUTE for `service_role` only) fills
  the empty DID and changes nothing else.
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
  { active, tier, source, sources } | null, prices }` (`prices`: what the
  plans cost, above; `source` the provider of the
  newest support that counts, `sources` every provider that counts now:
  `apple`, `patreon`, `stripe`), and `billing`, what an account that deletes
  its data has to be told: each subscription that may still charge, with
  whether it renews and until when. `supporter` also carries `endedAt`, and the
  answer `limits` ("The free limits"), so someone whose support ended reads
  `{ active: false, endedAt }`. 200 with `supporter: null` means not a
  supporter; 503 means unknown: a web page already open keeps what it knew,
  but one loaded while the status answers 503 can't tell a supporter, and
  its sheet still offers checkout.
- `sql/016`'s table is kept, private, as `trackerapp_supporters_016` (its
  rows, with their handles and Stripe ids, were copied into entitlements),
  a record of 016's rows until a later migration drops it. It is not a
  rollback path: the backend from before 027 still runs, but its webhook
  writes into what is now a view, fails, and answers Stripe 200, so those
  events are lost (Deploy order, below).

### Stripe

- Price ids live **only on the backend** (`STRIPE_PRICE_MONTHLY` /
  `_YEARLY`). The frontend posts a plan name (`"monthly"`/`"yearly"`); the
  backend maps it.
- **The Stripe account is shared with Anisota**, which sells memberships from
  it. A Stripe event goes to every endpoint of the account, and Anisota's
  webhook acts on any subscription whose metadata has a `user_did`: a cancelled
  one ends that person's membership there. So this app stamps **`ethogram_did`**
  and never `user_did` (`lib/stripe.js#DID_KEY`), and its own webhook skips a
  subscription that names nobody under that key and that it holds no row for.
  For the same reason the billing portal has a configuration of its own
  (`STRIPE_PORTAL_CONFIGURATION`): the account's default one is Anisota's.
- **Tax.** Checkout asks Stripe to work it out (`automatic_tax`), as Anisota's
  does. It adds none until the account has a tax registration for the place.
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
  the billing-portal endpoint still finds the customer (it opens the
  customer of the newest Stripe row that counts now, and only with none,
  the newest one); the web sheet offers **Manage your support** only while
  one of the account's Stripe plans counts (and Stripe is offered).
- **A Stripe row with no account** (`did` and `customer_ref` empty) belonged to
  someone who deleted their data (`sql/028`,
  `docs/design/account-deletion.md` §9.5). While it counts as live it is still
  to cancel: the deletion tries at once, with no refund, and `/push/send` tries
  again every five minutes (it needs `CRON_SECRET` and the scheduler, not the
  reminders themselves). No later event gives it an account again.
- **A payment for an account we hold nothing of** is cancelled when its event
  comes, if it is at one of the supporter prices: a Checkout page paid after a
  deletion. A subscription to anything else the Stripe account sells is left
  alone. A Checkout page is open for 31 minutes, no longer.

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
  Sandbox); another app's transaction fails verification (`400 invalid`),
  and it refuses another of this app's products (`422 not_ours`) or a
  family-shared one (`422 family_shared`). It binds the subscription to the
  session's DID only: a token issued to another DID, or a row another DID
  holds, is `409 other_account`. A purchase with no token (bought outside
  the app, an offer code) is claimed by the first account that verifies it:
  its event is applied without a DID, then claimed on its own
  (`trackerapp_claim_entitlement`, which fills an empty DID and nothing
  else, in one statement), so another account verifying it at the same
  moment gets `409 other_account`, never the purchase, and a JWS signed
  before the notification that stored the purchase (an older event, which
  changes no state) still claims it. A purchase whose token belongs to nobody
  any more (its account deleted its data) is claimed **only by Restore**, which
  sends `claim: true`; anyone else gets their own `supporter` and
  `unclaimed: true`, and the app offers Restore. With the In-App Purchase key set the
  backend then stamps that DID's token on it with **Set App Account
  Token**. Answers the same `supporter` as the status.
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
  `APPSTORE_SANDBOX_BADGES=true`, which only a backend with its own Supabase
  project may set, never one sharing production's database: whichever
  backend writes a row decides its `counts`, and the public view reads
  `counts` alone, so that backend's Sandbox rows would light production's
  badge (and production's session tokens work there too, since the sessions
  live in the same tables). Xcode's StoreKit Testing is never verified.
- **Manage.** An App Store subscription is changed in the Apple Account's
  settings, not Stripe's portal: the web sheet tells someone who supports
  only through the App Store so, with no Manage button.
- Off until `APPSTORE_BUNDLE_ID` and `APPSTORE_APP_APPLE_ID` are set (and
  Supabase): each endpoint answers `503 not_configured`, and the status says
  `appStoreConfigured: false`.

### Patreon

A link only (`VITE_PATREON_URL`); the sheet offers **Manage on Patreon** to
a supporter whose newest support is Patreon, unless a Stripe plan counts too
and Stripe is offered (then **Manage your support**, so that plan can be
cancelled from Settings, as the Terms say). With no link set, a supporter
only through Patreon has nothing to press: the sheet offers Stripe's portal
only while a Stripe plan counts. Rows carried over from `sql/016` with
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
what is now a view). Then `sql/028_account_deletion.sql`, before the backend
that deletes accounts, and **again after any later run of 027**
(`docs/SETUP.md` §1). Then `sql/037_full_access.sql`, after 034 and before the
backend that reads it, and again after any later run of 027 or 028: it makes
`trackerapp_supporters` and `trackerapp_delete_account` again.

**On the shared project both are applied**: 027 on 2026-12-17, minutes
after the backend from PR #174 went live (its BEFORE APPLYING query listed
nothing, and 016's table was empty, so no entitlement was copied;
`docs/SETUP.md` §1). There the order below binds in one way still: never
run the backend from before 027 again. On any other project follow it
whole.

**Deploy order** (minutes apart, not hours):

1. Deploy the backend (with the App Store env below, if wanted). Until 027
   is applied its Stripe and App Store writes fail with 500 (Stripe retries
   for up to three days, Apple as above) and `/api/stripe/status` answers
   503 for everyone: a web page already open keeps what it knew, but one
   loaded in the gap can't tell a supporter, so its sheet offers checkout
   even to someone already paying. Keep the gap short.
2. Apply `sql/027` as soon as the backend is live. Not the other way round:
   the old webhook only logs a failed write into the view and answers 200,
   so Stripe would never retry those events. For the same reason, once 027
   is applied with Stripe on, **never run the backend from before it
   again**: no rollback or revert past this release (fix forward). If it
   ran anyway, resend that window's `customer.subscription.*` events once
   the new backend is back (Stripe Dashboard: the webhook's events, Resend;
   or `stripe events resend <id>`).
3. The web. Its checkout posts only a session token, which only this
   backend reads: against an older backend it would start a subscription
   with no DID the webhook could attribute, ever (and, with no row naming
   the payer, Manage your support finds nothing), while the old web against
   this backend is refused (401) before any payment. Both Vercel projects
   build from `main` (`docs/SETUP.md` §3), so a merge starts both builds at
   once and either can go live first. So where an older backend is live
   with Stripe on, deploy this backend ahead of the merge (promote its
   preview of the release, or `vercel deploy --prod` in `backend/`), apply
   027, then merge. Where none is live yet, merge, then apply 027 once the
   backend is up.

### 2. Stripe dashboard
1. Create two **recurring** prices (monthly, yearly) under a "Supporter" product,
   with a tax code (`txcd_10103000`, software as a service for personal use, as
   Anisota's).
2. Add a webhook endpoint at `https://<backend-domain>/api/stripe/webhooks`
   subscribed to:
   - `customer.subscription.created`
   - `customer.subscription.updated`
   - `customer.subscription.deleted`
   Set its secret on the backend before anyone can subscribe. Until then this
   endpoint answers 503 to every event of the account, Anisota's too, and
   Stripe retries them for days.
3. Create a **Customer portal** configuration for this app (cancel at the end of
   the period, switch between the two prices, the app's terms and privacy) and
   put its id in `STRIPE_PORTAL_CONFIGURATION`. Leave the account's default one
   alone: it is Anisota's. The sheet's **Manage your support** button
   uses it (a Patreon supporter with no Stripe plan gets **Manage on Patreon**
   instead, and an App Store one the line about the Apple Account's settings).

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
STRIPE_PORTAL_CONFIGURATION=bpc_...  (this app's own; unset, the account's default)
FREE_GROUPS, SUPPORTER_GROUPS, GROUP_DAYS  (D-73; unset: 1, 5 and 7)
FREE_TRACKERS=10                    (the free limits; unset, no limit)
FREE_BOARDS=2

APPSTORE_BUNDLE_ID=app.ethogram
APPSTORE_APP_APPLE_ID=<the app's Apple ID>
# APPSTORE_ONLINE_CHECKS=false      (OCSP checks on Apple's certificates; default on)
APPSTORE_SANDBOX_BADGES=false       (true only on a backend with its own Supabase project)
APPSTORE_ISSUER_ID=                 (optional, the In-App Purchase key)
APPSTORE_KEY_ID=
APPSTORE_PRIVATE_KEY=               (one line, \n for newlines; a secret)
```
A restricted key is enough for `STRIPE_SECRET_KEY`: write on Checkout Sessions,
Customer portal and Subscriptions, read on Customers, Products and Prices
(Prices is what the sheet's amounts are read with: without it the plans are
offered by name alone).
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
  union, the merge and the claim, with `sql/027`'s rules read against them
  as text, Apple's events, who owns a purchase, the three endpoints
  over fakes, Stripe's write path, webhook and checkout over a fake Stripe,
  and the real library refusing forged payloads); the root
  `scripts/check-referrals.mjs` covers the status and the portal.
