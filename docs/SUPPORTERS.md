# Supporting the app (Stripe and Patreon)

You and Settings have a **Support the app** row (plan P6.15,
`screens/settings/SettingsRows.jsx`, over `services/supporterService.js` and
`hooks/useSupportInfo.js`) that opens the Support sheet. Two ways to support:

- **Stripe**: a recurring subscription (monthly or yearly) run through the BFF
  backend. Supporter status is kept server-side and turns on the badge.
- **Patreon**: a plain outbound link, with no tracking.

Both are optional. When neither is set up (no `VITE_BACKEND_URL`, or the
backend's status says Stripe isn't set up, and `VITE_PATREON_URL` is empty) and
you aren't a supporter, the row isn't shown, so the app can ship before
payments are wired.

The sheet promises one thing: a supporter badge beside your name ("Nothing
you track depends on it."). Monthly and Yearly wait until your supporter
status is known: when it isn't, opening the sheet reads it again ("Checking
your supporter status"), and when no answer comes it says "Your supporter
status didn’t load." with Try again, so checkout never opens on a guess. A
Stripe supporter gets **Manage your support** (the Stripe billing portal), a
Patreon one **Manage on Patreon**.

## How it fits together

```
Support the app ─► useSupportInfo ─► supporterService.js
                                    │  form POST (plan, session token, handle)
                                    ▼
        backend/api/stripe/create-checkout-session.js ─► Stripe Checkout
                                                              │ webhook
                                                              ▼
        backend/api/stripe/webhooks.js ─► trackerapp_supporters (Supabase)
                                                              ▲  GET (Bearer)
          useSupportInfo ◄── backend/api/stripe/status.js ───┘
```

- Price ids live **only on the backend** (`STRIPE_PRICE_MONTHLY` and
  `_YEARLY`). The frontend posts a plan name (`monthly` or `yearly`); the
  backend maps it, and takes no price id from the client, so only the app's
  own plans can be bought.
- The account is the signed-in session's, never a DID the client sends. Its
  DID and handle ride Stripe metadata (on the Checkout Session and the
  subscription) so the webhook can attribute the subscription to it.
- `trackerapp_supporters` (one row per DID, `sql/016_supporters.sql`) is the
  source of truth for "is this account a supporter".
- `GET /api/stripe/status` answers `{ success, authenticated, stripeConfigured,
  supporter: { active, tier, source } | null }`, never a Stripe id. When the
  row can't be read it answers 503, and the app keeps what it knew rather than
  offering checkout again. An account that only opened checkout has a row and
  reads `active: false`.

## One account, one paying subscription

Checkout refuses a second subscription, and settles the last checkout it
opened before it opens another:

- **A row that tracks a paying subscription.** When the account's row is
  active and tracks a Stripe subscription, checkout asks Stripe about it.
  Still paying (`active`, `trialing` or `past_due`, `lib/stripe.js#PAYING_STATUSES`,
  which the webhook reads too) is refused as `support=already`; so is a
  subscription Stripe couldn't be asked about, since the row is then trusted.
  One Stripe says has ended, or doesn't have (a missed event, a row written
  under test keys before the switch to live ones), doesn't block checkout.
- **The checkout record.** Each checkout records its Checkout Session on the
  account's row (`trackerapp_supporters.stripe_checkout_session`, `sql/025`
  section 7, service role only), making an inactive row when there is none.
  The webhook can land after the person is back in the app, so the next
  checkout looks that session up in Stripe first:

  | The last checkout | Then |
  |---|---|
  | paid, and its subscription still pays | refused: `support=already` |
  | still open (a tab left on Stripe's page) | expired, so only the new one can be paid; checkout goes on |
  | expired, unknown to Stripe, or paid for a subscription that has ended or never paid (`incomplete`) | checkout goes on |
  | Stripe couldn't be asked, or an open one couldn't be closed | refused: `reason=unavailable` |

- **Two at once.** The record is a compare-and-set on what the row held, so of
  two checkouts that read the same row only one is recorded. The other's
  session is expired before anyone sees it, and its caller gets
  `unavailable`. A session that couldn't be recorded at all (`sql/025` not
  applied, Supabase down) is expired and refused the same way: every checkout
  then answers `unavailable` until the column exists.
- **The customer.** A checkout for an account Stripe already knows reuses the
  row's customer, so Manage reaches every subscription it has; a customer
  Stripe no longer has (deleted in the dashboard) gets a new one.

The webhook (`api/stripe/webhooks.js`) reads each event against Stripe's
current view of its subscription, fetched by id, since Stripe neither orders
nor de-duplicates deliveries:

- paying on one of the app's plans (a plan's price now, or one listed in
  `STRIPE_PRICE_PREVIOUS`): the row is active, with that tier;
- paying on any other price: only a row that already tracks that subscription
  stays active; no other row is turned on;
- not paying: the row turns inactive, but only while it tracks that
  subscription, so an older subscription ending never turns off the newer
  one. A first subscription that hasn't paid yet still leaves its ids on the
  row its checkout made.

A write that fails answers 500, and Stripe sends the event again.

## Changing a price

Set `STRIPE_PRICE_PREVIOUS` whenever you change `STRIPE_PRICE_MONTHLY` or
`STRIPE_PRICE_YEARLY`: comma-separated `plan:price_…` pairs, such as
`monthly:price_old`. A subscription on a listed price counts as that plan, so
a Checkout opened on the old price and paid after the change still gets its
badge. Listed prices are never offered at checkout. An entry that isn't
`monthly:` or `yearly:` followed by a price id is ignored, with a warning in
the log.

## Time limits

Every Stripe request is given up on after 8 s without an answer and tried once
more (`lib/stripe.js#STRIPE_TIMEOUT_MS`, `STRIPE_NETWORK_RETRIES`), so one call
takes about 17 s at most. A checkout can make several calls in a row, so
Checkout and Manage answer within 25 s (`SUPPORT_ANSWER_BY_MS`) of the request
coming in, inside the function's 30 s, whatever Stripe or Supabase is doing.
Late, a form POST gets a 303 back to
`/settings?support=error&reason=unavailable&from=…`, and a Bearer caller a 503
with `code: 'unavailable'` and the error "Stripe did not answer in time. Try
again."; the log says `no answer from Stripe or Supabase within 25000 ms;
answering unavailable`.

A checkout session the late work opens after that answer is never handed out.
The backend expires it if the platform lets the late work finish; otherwise
Stripe expires it on its own (24 hours after it was made, Stripe's default:
the backend sets no `expires_at`), and nothing can be paid through it, since
nobody has its address. One recorded on the row but not handed out is expired
by the account's next checkout.

The webhook has no such deadline. One event can make up to three Stripe calls
(the subscription, then the customer and its checkout sessions to find the
DID), which can pass the function's 30 s; Stripe then sends the event again,
and handling it twice changes nothing.

## Back in the app

Stripe sends people back to `/settings?support=success&session_id=…` or
`?support=cancelled`. Checkout and Manage are reached by a top-level form POST,
which can't read JSON, so every other answer to a form caller is a 303 back to
Settings with a code (`lib/stripe.js#supportReturnUrl`):
`?support=already`, or `?support=error&reason=<reason>&from=checkout|manage`
(and `&plan=` for checkout). A Bearer caller (a script) gets the status and
JSON instead: `{ success: false, error, code: <reason> }`, or 409 with `code:
'already_supporter'`.

| Reason | When |
|---|---|
| `unavailable` | Stripe isn't configured; the session store, the supporter row or the last checkout couldn't be read; the new checkout couldn't be recorded; no answer within 25 s |
| `signed_out` | no session token, or an invalid or expired one |
| `not_found` | Manage, for an account with no Stripe customer on its row |
| `failed` | an unknown plan, or an unexpected error |

`hooks/useSupportReturn.js` reads the code once, says it in a toast and takes
the parameters off the address:

| Address | Toast |
|---|---|
| `support=success` | Thank you for supporting the app. Your badge shows once the payment is confirmed. (Then it reads your status again a few times, since the webhook can land later.) |
| `support=cancelled` | Checkout cancelled. Nothing was charged. |
| `support=already` | You’re already a supporter, so nothing was charged. |
| `error`, `from=checkout`, `signed_out` | Sign in again to start checkout. Nothing was charged. |
| `error`, `from=checkout`, any other reason | Couldn’t start checkout. Nothing was charged. (Try again, when the plan is known) |
| `error`, `from=manage`, `signed_out` | Sign in again to manage your support. |
| `error`, `from=manage`, `not_found` | This account has no Stripe billing to manage. |
| `error`, `from=manage`, any other reason | Couldn’t open your billing. (Try again) |

## Setup

### 1. Database

Run `sql/016_supporters.sql`, then `sql/025_review_fixes.sql`, against the
Supabase project (`docs/SETUP.md` §1). `025` narrows the public read to the
badge and adds the checkout record; without it every checkout answers
`unavailable`. The `trackerapp` schema must be in the project's API → *Exposed
schemas*, as for every other table.

### 2. Stripe dashboard

1. Create two **recurring** prices (monthly, yearly) under a "Supporter"
   product.
2. Add a webhook endpoint at `https://<backend-domain>/api/stripe/webhooks`
   subscribed to:
   - `customer.subscription.created`
   - `customer.subscription.updated`
   - `customer.subscription.deleted`
3. Turn on the **Customer Billing Portal** (Settings → Billing → Customer
   portal), which **Manage your support** opens.

### 3. Backend env (`backend/`)

```
STRIPE_SECRET_KEY=sk_...
STRIPE_WEBHOOK_SECRET=whsec_...
STRIPE_PRICE_MONTHLY=price_...
STRIPE_PRICE_YEARLY=price_...
# STRIPE_PRICE_PREVIOUS=monthly:price_old,yearly:price_old   (optional)
```

Without `STRIPE_SECRET_KEY` every Stripe endpoint answers 503 and the sheet
offers Patreon only. `STRIPE_WEBHOOK_SECRET` is required: without it the
webhook refuses every event with a 503 (an unsigned body is never read as an
event), and Stripe keeps retrying. `FRONTEND_URL` (already set for OAuth) is
where Stripe returns people: `/settings`.

### 4. Frontend env (root)

```
VITE_PATREON_URL=https://www.patreon.com/yourpage   # optional
```

Stripe is reached through the existing `VITE_BACKEND_URL`; there is no Stripe
key in the browser (Checkout is a hosted redirect).

## Notes

- The badge shows on You, feed cards, replies and the leaderboard
  (`screens/you/SupporterBadge.jsx`, `hooks/useSupporters.js`), and someone's
  profile carries a Supporter chip. All of them read `trackerapp_supporters`,
  where since `sql/025` `anon` and `authenticated` may name only `did` and
  `status`, and see only the active rows (`feedService.loadSupporterSet` asks
  for `did` where `status` is active). The handle, the tier, the Stripe ids
  and the lapsed rows stay with the service role.
- `backend/api/stripe/webhooks.js` turns off Vercel's body parser
  (`export const config = { api: { bodyParser: false } }`) so Stripe's
  signature is verified over the raw body, the same pattern as anisota-cocoon.
- `cd backend && npm run check` runs `scripts/check-stripe.mjs` among the
  others: checkout's refusals and settling, the compare-and-set, the return
  addresses, the 25 s answer and the webhook's rules, against a fake Stripe
  and Supabase.
