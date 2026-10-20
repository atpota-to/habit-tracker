# Supporting the app (Stripe + Patreon)

You and Settings have a **Support the app** row (plan P6.15,
`screens/settings/SettingsRows.jsx`, over `services/supporterService.js` and
`hooks/useSupportInfo.js`) that opens the Support sheet, inviting optional
financial support. Two paths:

- **Stripe** — a recurring subscription (monthly / yearly) run through the BFF
  backend. Supporter status is stored server-side and drives the in-app badge.
- **Patreon** — a plain outbound link (no tracking).

Both are optional. If neither is configured (no `VITE_BACKEND_URL`, or the
backend's status says Stripe isn't set up, and `VITE_PATREON_URL` is empty)
and you aren't a supporter, the row isn't shown, so it's safe to ship before
wiring payments.

## How it fits together

```
Support the app ─► useSupportInfo ─► supporterService.js
                                    │  form POST (plan, did, handle)
                                    ▼
        backend/api/stripe/create-checkout-session.js ─► Stripe Checkout
                                                              │ webhook
                                                              ▼
        backend/api/stripe/webhooks.js ─► trackerapp_supporters (Supabase)
                                                              ▲  GET (Bearer)
          useSupportInfo ◄── backend/api/stripe/status.js ───┘
```

- Price ids live **only on the backend** (`STRIPE_PRICE_MONTHLY` / `_YEARLY`).
  The frontend posts a plan name (`"monthly"`/`"yearly"`); the backend maps it.
- The user's DID/handle ride through Stripe metadata at checkout, so the webhook
  can attribute the subscription back to the account.
- `trackerapp_supporters` (one row per DID) is the source of truth for
  "is this account a supporter" — see `sql/016_supporters.sql`.

## Setup

### 1. Database
Run `sql/016_supporters.sql` against the shared Supabase project. (The
`trackerapp` schema must already be in the project's API → *Exposed schemas*,
same as the other tables.)

### 2. Stripe dashboard
1. Create two **recurring** prices (monthly, yearly) under a "Supporter" product.
2. Add a webhook endpoint at `https://<backend-domain>/api/stripe/webhooks`
   subscribed to:
   - `customer.subscription.created`
   - `customer.subscription.updated`
   - `customer.subscription.deleted`
3. Enable the **Customer Billing Portal** (Settings → Billing → Customer portal)
   so supporters can manage/cancel — the sheet's **Manage your support** button
   uses it (a Patreon supporter gets **Manage on Patreon** instead).

### 3. Backend env (`backend/`)
```
STRIPE_SECRET_KEY=sk_...
STRIPE_WEBHOOK_SECRET=whsec_...
STRIPE_PRICE_MONTHLY=price_...
STRIPE_PRICE_YEARLY=price_...
```
`FRONTEND_URL` (already set for OAuth) is where Stripe returns the user after
checkout — success lands on `/settings?support=success`.

### 4. Frontend env (root)
```
VITE_PATREON_URL=https://www.patreon.com/yourpage   # optional
```
Stripe is reached through the existing `VITE_BACKEND_URL`; there's no Stripe key
in the browser (Checkout is a hosted redirect).

## Notes

- The sheet promises one thing: a supporter badge beside your name ("Nothing
  you track depends on it."). The badge shows on You, feed cards, replies and
  the leaderboard (`screens/you/SupporterBadge.jsx`, `hooks/useSupporters.js`),
  and someone's profile carries a Supporter chip. All of them read
  `trackerapp_supporters`, which is public-readable for exactly this reason.
- `backend/api/stripe/webhooks.js` disables Vercel's body parser
  (`export const config = { api: { bodyParser: false } }`) so Stripe's signature
  can be verified over the raw body — same pattern as anisota-cocoon.
