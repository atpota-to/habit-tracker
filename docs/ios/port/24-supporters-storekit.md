# iOS port 24 · Supporters through the App Store (StoreKit 2)

**Status (2026-10-20): spec. No code yet.** Written in a Linux cloud session
from the web app's supporter feature in full and Apple's documentation as of
this date. The TrackerKit halves in §6 were compiled and their 16 tests run
with Swift 6.4.1 on Linux under 00 §1.2's strict flags; the backend code in
§5 was run (`check-appstore.mjs`, 84 checks, against fakes; the verifiers
also built against the real 3.1.0 library); the SQL in §5.3 was applied
twice over `sql/016` with Supabase-style roles and its grants and vectors
checked. A second, adversarial pass re-ran all three and corrected what the
verification log lists. The app-target Swift in §7 uses
only declarations read from Apple's DocC JSON (§2) but could not be compiled
here (StoreKit is Apple-only). Anything not confirmed is marked
**[unverified]**.

**Update (2026-12-17): web `2ac5180` and S0.7 as built** (this file followed
web `71efad6` until then). §5's server half is code now:
`sql/027_supporters_apple.sql` (not 025: 025 and 026 were taken),
`backend/lib/{supporters,appstore,appstore-db,apple-roots}.js`,
`backend/api/appstore/*` and the Stripe changes, with
`check-appstore.mjs` at 219 checks (184 as first built; PR #174's review
added the claim, `trackerapp_claim_entitlement`, and checks of 027's
text). Deployed with #174's merge, and 027 applied minutes after, the
same day (§5.11). Where a §5 code block differs from the built file, the
built file is the source of truth and the note before the block says how
it differs. §6 to §9 are still spec (no Swift of this file is in `ios/`).
The update log at the end lists every change. The spec follows the web at
`7ad3c23` (main after #177, which changed nothing here, and #176, which
changed only the legal pages' words, §9.5).

**Owner decision (2026-10-20).** On iOS people support the app by
subscribing in the app through Apple's system (StoreKit). This replaces I-6's
default in 00 §8 (hide every purchase path).

**Precedence.** 00-conventions.md stays binding for layout, targets,
isolation and naming. This file owns supporters on iOS and **supersedes**, on
iOS: I-6's default (00 §8); 03 §2.11 (Stripe link-out); 03 §3.8's
`SupporterService.checkoutURL`/`portalURL`, `patreonURL`, `stripeEnabled`;
13 §12.7's "iOS: App Review" paragraph and its Monthly/Yearly/Patreon
buttons; 13 §12.8 on iOS (there is no Stripe return); 00 §4.3's
`Tracker/Platform/SupportLinks.swift` (deleted); `AppConfig.patreonURL` and
`TRACKER_PATREON_URL`. The web keeps Stripe and Patreon unchanged except the
small changes in §5.8 and §5.9 (S0.7 also made Stripe's checkout
session-bound and its webhook fail closed, §5.8).

Contents: 0 short version · 1 the web feature and what changes · 2 StoreKit 2
on iOS 27 · 3 products and App Review · 4 how it fits together · 5 server ·
6 TrackerKit halves · 7 app-target StoreKit service · 8 the Support row and
sheet · 9 App Store Connect and configuration · 10 tests · 11 changes
elsewhere · 12 owner questions · verification log.

---

## 0. The short version

- **What is sold.** One subscription group, `Supporter`, with two
  auto-renewable subscriptions that mirror the web's Stripe plans:
  `app.ethogram.supporter.monthly` (1 month) and
  `app.ethogram.supporter.yearly` (1 year), both at group level 1.
  Family Sharing off (turning it on can't be undone), Billing Grace
  Period on (16 days), no free trial, offers, commitment plans or bundles
  in v1.
- **What supporters get** is exactly what the web sheet promises and no more:
  the badge, and no free limits (web D-43; 00 C-304): "Support pays for running
  the app. You can keep as many active trackers and custom boards as you like,
  and a supporter badge shows beside your name." While the server sets no
  limits it is "Support pays for running the app, and a supporter badge shows
  beside your name." The badge shows on every surface
  that already shows it (You's head, feed cards, replies, the leaderboard,
  profiles), on iOS and the web, for as long as the subscription lasts.
- **No other way to pay on iOS.** The app shows no Stripe checkout, Patreon
  link or web link in any storefront (§3.5). Someone who already supports on
  the web or Patreon sees a read-only line and is never offered a second
  payment.
- **Server (S0.7, built and deployed, 027 applied; §5.11).** `trackerapp_supporters` becomes
  a public **view** (`did`, `status`) over a private
  `trackerapp_supporter_entitlements` table that holds Stripe, App Store
  and Patreon rows; a DID is a supporter while any of its rows is active
  (the union rule). The view lists current supporters only, `status`
  always `'active'`: a DID whose support ended, was refunded or was only
  ever Sandbox is absent, never `'inactive'`. New:
  `sql/027_supporters_apple.sql`,
  `backend/lib/{supporters,appstore,appstore-db,apple-roots}.js`,
  `backend/api/appstore/{account-token,verify,notifications}.js` (App Store
  Server Notifications V2 with Apple's `@apple/app-store-server-library`
  3.1.0), `backend/scripts/check-appstore.mjs`. The Stripe webhook moves onto
  entitlements so cancelling one provider never clears the other.
- **Who a purchase belongs to.** The backend issues each DID one random
  app account token, only behind the BFF session; the app passes it to
  `purchase(..., options: [.appAccountToken(_:)])`; Apple returns it in every
  transaction and notification. The backend never takes a DID from a request
  body (§4.2).
- **App.** TrackerKit gets the pure halves (`SupportPlans`,
  `AppStoreSubscription` and the readings, `SupportSheetModel`,
  `SupportWords`); the app target gets `Platform/Store/AppStoreSupport.swift`
  (the one StoreKit owner: `Transaction.updates` from launch, products,
  purchase through SwiftUI's `PurchaseAction`, verify, finish, restore) and
  `StoreKitMapping.swift`. The Support sheet keeps Concept D's look: two
  price buttons, the renewal sentence, Terms of use · Privacy policy ·
  Restore purchases; supporters get `Manage your support`
  (`manageSubscriptionsSheet`).
- **App Review.** The main risk is 3.1.2(a) "ongoing value" for a
  badge-only subscription (§3.4). Plan B, ready in App Store Connect but not
  submitted: a non-renewing "Supporter for a year" (I-47).
- **Plan.** S0.7 (backend and SQL; built 2026-12-16, deployed in §5.11's
  order on 2026-12-17), K3.8 (TrackerKit halves), N6.5 (StoreKit
  in the app), F7.4 (App Store Connect and the sandbox run-through). Owner
  questions: I-47 plan B, I-48 Terms and Privacy policy URLs, I-49 a US-only
  web link.
- **Nothing else waits on it.** A1–A6 and every other spec's files are
  unchanged apart from the edits listed in §11. Until N6.5 lands,
  `SupportModel.offers` stays `.unavailable` (nothing attaches StoreKit), so
  the Settings screen built in A5.15 shows the Support row only to existing
  supporters, read-only: exactly I-6's old default. The backend half (S0.7)
  is deployed (§5.11); it changes nothing the web shows except the App
  Store supporter line.

---

## 1. The web feature this ports, and what changes

### 1.1 The web today (read in full)

| Piece | What it does |
|---|---|
| `backend/lib/stripe.js` | Stripe client; plan name ⇄ price id (`STRIPE_PRICE_MONTHLY`/`_YEARLY`); `upsertSupporter(did, fields)` and `getSupporter(did)` on `trackerapp_supporters` (a read failure throws `SUPPORTER_READ_FAILED`, never "not a supporter"); `resolveUserDid` from Stripe metadata |
| `backend/api/stripe/create-checkout-session.js` | form POST `{ plan, user_did, user_handle }`, **not authenticated**, 303 to Stripe Checkout; success and cancel return to the web's `/settings?support=…` |
| `backend/api/stripe/webhooks.js` | `customer.subscription.created/updated` → `status: active` for `active`, `trialing`, `past_due`, else `inactive`; `deleted` → `inactive` |
| `backend/api/stripe/status.js` | GET, Bearer → `{ success, authenticated, stripeConfigured, supporter: { active, tier, source } \| null }`; 503 when the row couldn't be read |
| `backend/api/stripe/create-portal-session.js` | Bearer or form token → Stripe billing portal |
| `sql/016_supporters.sql` | `trackerapp_supporters` (did PK, handle, status, tier, source, stripe_customer, stripe_subscription), RLS on, **public SELECT on every column** |
| `src/services/supporterService.js` | `startCheckout`, `openBillingPortal`, `fetchSupportInfo` (`ok:false` = unknown), `readSupporterSet` (strict) |
| `src/hooks/useSupportInfo.js`, `useSupportReturn.js`, `useSupporters.js` | one shared reading, 3 s re-read, 3/8/15 s re-check after checkout; the return toast; the batched badge cache (5 min TTL) |
| `src/screens/settings/SettingsRows.jsx` | the `Support the app` row and sheet: `You’re a supporter. Thank you.` / the pitch; `Monthly`, `Yearly`, `On Patreon`; `Manage your support` or `Manage on Patreon`; `Checkout shows the price before you pay, and you can stop any time.`; `You’re offline. Supporting needs a connection.`; the foot `Done` for a supporter, else `Not now` (never `Close`: the sheet's × has that name); the row, like every row that opens a sheet, says it opens a dialog (`aria-haspopup="dialog"`) |
| `src/screens/you/SupporterBadge.jsx` | the heart chip, `.sm` 28 pt and `.xs` 22 pt, never coloured; its name is its word, `Supporter`, and beside a name (`.xs`) a hidden ` · ` makes the heading or row that holds it read `Mira Okafor · Supporter`; since 2027-01-01 the web's is a mark with no word that opens a sheet (web D-47), which the app doesn't carry (00's I-146) |

No migration after 016 touches the supporters table.

That table is the web at `71efad6`, before S0.7. Since S0.7 (web
`2ac5180`, merged to main with #174, `3ecea517`): `sql/027` turns `trackerapp_supporters` into
the view of current supporters (§5.3); checkout takes the account from the
session (a Bearer header or the `session_token` form field) and only
`plan` from the form, and `supporterService.startCheckout` posts `{ plan,
session_token }` (§5.8); the webhook writes entitlement rows and applies
nothing without `STRIPE_WEBHOOK_SECRET` (§5.8); `status` answers
`appStoreConfigured` and `supporter: { active, tier, source, sources }`
(§5.8); the portal reads the newest active Stripe row's customer (§5.4
`stripeCustomerOf`); `SettingsRows.jsx` has the App Store line (§5.9).
`SupporterBadge.jsx` and `useSupportReturn.js` are unchanged;
`useSupporters.js`, `useSupportInfo.js` and `feedService.js#loadSupporterSet`
changed only in comments (the badge's set read is the same query).

### 1.2 What reading it turned up (fixed by §5)

1. **`stripe_customer` and `stripe_subscription` are readable by anyone.**
   016's policy (`USING (true)` for `anon`, `authenticated`) lets every row
   through, and the schema's table grants cover every column, so
   `GET /rest/v1/trackerapp_supporters?select=*` returns Stripe customer
   ids (reproduced against 016 in this pass). 03 §2.6 already warns
   readers never to ask for `*`. §5.3 replaces the table with a view that
   has only `did` and `status`.
2. **One status per DID cannot hold two providers.** `deactivateSubscription`
   writes `status: inactive` whatever else the DID pays through. With Apple
   added, cancelling a Stripe plan would take the badge from someone still
   paying Apple. §4.3's union rule and §5.8's Stripe change fix it.
3. **`docs/SUPPORTERS.md` and CLAUDE.md's Status still describe a supporter
   badge "+ feed prominence, in-app credit, and advanced features (coming
   soon)".** The Concept D sheet promises only the badge, and nothing gives supporters
   feed prominence or credit. iOS promises only the badge (§3.2), the rule
   D-23 / I-4 sets for referral rewards (show only rewards that exist).
   The doc is updated in S0.7 (§11.3).

All three are fixed as built (S0.7): 027's view has `did` and `status`
only, Stripe writes its own entitlement rows, and `docs/SUPPORTERS.md`
("What a supporter gets: the badge, and nothing more") and CLAUDE.md
("Three ways in, one badge") promised the badge alone until D-43 (00 C-304). The build's review
found three more, fixed there too: the view as §5.3 first wrote it still
listed everyone who had ever supported, as `inactive` (SEC-2: it now lists
current supporters only); checkout took the DID from the form (SEC-3: it
takes the session's); and one event dated in the future could hold a row
against every real one (SEC-4: `signed_at` counts as at most now + 5
minutes, §5.3, §5.4). PR #174's review found one more, fixed there too: a
verify whose JWS was signed before the notification that stored an
unclaimed purchase couldn't claim it, since the ordered write skipped the
older event whole (C1: `trackerapp_claim_entitlement` fills an empty DID
and nothing else, §5.3, §5.7).

### 1.3 What iOS does instead

- The purchase is an App Store subscription, attributed to the signed-in
  DID by an app account token the backend issued to that DID (§4.2).
- The badge is lit by the backend from Apple's signed data: the app posts
  each transaction it sees (`/api/appstore/verify`) and Apple posts every
  later change (App Store Server Notifications V2,
  `/api/appstore/notifications`).
- The Support sheet reads the backend's union (`/api/stripe/status`, now
  with `sources`) and this device's StoreKit status together (§6.4).

---

## 2. StoreKit 2 on iOS 27 (verified)

Every row was read from `developer.apple.com/tutorials/data/documentation/
storekit/...json` on 2026-10-20 (availability as the JSON gives it). The
app's deployment target is iOS 27, so every API below is available.

### 2.1 What the app uses

| API | Declaration (as published) | Since | Use here |
|---|---|---|---|
| `Product.products(for:)` | `static func products<Identifiers>(for identifiers: Identifiers) async throws -> [Product]` | 15.0 | load both plans (§7.3) |
| `Product.displayPrice`, `.id`, `.type`, `.subscription` | `let displayPrice: String` … `let subscription: Product.SubscriptionInfo?` | 15.0 | the button label; the type and period check |
| `Product.SubscriptionInfo.subscriptionGroupID`, `.subscriptionPeriod` | `let subscriptionGroupID: String`; `let subscriptionPeriod: Product.SubscriptionPeriod` | 15.0 | status and manage sheet need the group id; the period must be `.monthly` / `.yearly` (`static var`, 16.4) |
| `Product.SubscriptionInfo.status(for:)` | `static func status(for groupID: String) async throws -> [Product.SubscriptionInfo.Status]` | 15.0 | this Apple Account's state in the group |
| `Product.SubscriptionInfo.Status` | `state: RenewalState`, `transaction: VerificationResult<Transaction>`, `renewalInfo: VerificationResult<RenewalInfo>`; `static var updates` | 15.0 | mapped to `AppStoreSubscription` |
| `RenewalState` | `.subscribed`, `.expired`, `.inBillingRetryPeriod`, `.inGracePeriod`, `.revoked` (a `RawRepresentable` struct: `switch` needs `default`) | 15.0 | §7.2 |
| `RenewalInfo` | `willAutoRenew: Bool`, `gracePeriodExpirationDate: Date?`, `isInBillingRetry: Bool`, `expirationReason`, `appAccountToken: UUID?` (back-deployed, 18.4) | 15.0 | renews or ends; grace end |
| `PurchaseAction` (SwiftUI environment `\.purchase`) | `@MainActor @preconcurrency struct PurchaseAction`; `func callAsFunction(_ product: Product, options: Set<Product.PurchaseOption>) async throws -> Product.PurchaseResult` | 17.0 | **the purchase call**: Apple's docs tell SwiftUI apps to use `PurchaseAction` rather than `purchase(options:)` (which they now point watchOS apps to); it presents the confirmation next to the view's scene |
| `Product.PurchaseOption.appAccountToken(_:)` | `static func appAccountToken(_ token: UUID) -> Product.PurchaseOption` | 15.0 | the DID's token (§4.2) |
| `Product.PurchaseResult` | `.success(VerificationResult<Transaction>)`, `.userCancelled`, `.pending` (+ `@unknown default`) | 15.0 | §7.5 |
| `Transaction.updates` | `static var updates: Transaction.Transactions` | 15.0 | listened to from launch; "If your app has unfinished transactions, the updates listener receives them once, immediately after the app launches" |
| `Transaction.currentEntitlements` | latest transaction per subscription that is `subscribed` or `inGracePeriod`; refunded or revoked ones don't appear | 15.0 | the fallback reading before products load (§7.3) |
| `Transaction.finish()` | `func finish() async` ("after you deliver the purchased content or enable the purchased service") | 15.0 | after the backend has the purchase (§7.5) |
| `Transaction` fields | `originalID: UInt64`, `productID`, `expirationDate`, `revocationDate`, `revocationType: Transaction.RevocationType?` (26.4: `.fullRefund`, `.proratedRefund`, `.familyRevocation`, `.assignmentRevocation`), `ownershipType` (`.purchased`, `.familyShared`, `.assigned` (27 SDK)), `appAccountToken: UUID?`, `environment: AppStore.Environment` (16.0: `.production`, `.sandbox`, `.xcode`) | 15.0 | §7.2 |
| `VerificationResult` | `.verified(T)`, `.unverified(T, VerificationError)`; `jwsRepresentation: String` | 15.0 | only `.verified` counts; the JWS goes to the backend |
| `AppStore.canMakePayments` | `static var canMakePayments: Bool` | 15.0 | false under Screen Time purchase limits (§8.3 `cannotPay`) |
| `AppStore.sync()` | `static func sync() async throws` ("displays a system prompt… call only in response to an explicit user action") | 15.0 | `Restore purchases` |
| `manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` | `nonisolated func manageSubscriptionsSheet(isPresented: Binding<Bool>, subscriptionGroupID: String) -> some View` | 17.0 | `Manage your support` |
| `Storefront.updates` | `static var updates: Storefront.Storefronts` | 15.0 | reload prices when the storefront changes |
| `StoreKitError` | `.userCancelled`, `.networkError(URLError)`, `.systemError`, `.notAvailableInStorefront`, `.notEntitled`, `.unsupported` (18.4), `.invalidPresentationContext` (**27.0**), `.unknown` | 15.0 | §7.2 `words(for:)` |
| `Product.PurchaseError` | `.productUnavailable`, `.purchaseNotAllowed`, `.ineligibleForOffer`, … `.paymentMethodBindingConfigurationRequired` (26.5) | 15.0 | §7.2 |
| `StoreKitTest.SKTestSession` | `init(contentsOf:)`, `disableDialogs`, `clearTransactions()`, `buyProduct(identifier:options:) async throws -> Transaction` (17.0), `expireSubscription(productIdentifier:)`, `refundTransaction(identifier:)`, `askToBuyEnabled`, `approveAskToBuyTransaction(identifier:)`, `billingGracePeriodIsEnabled`, `shouldEnterBillingRetryOnRenewal`, `forceRenewalOfSubscription(productIdentifier:)` | 14.0 | §10.3 |

All of `Product`, `Transaction`, `VerificationResult`, `Status`, `RenewalInfo`,
`Transaction.Transactions`, `AppStore.Environment`, `Storefront`,
`Product.PurchaseOption` and `Product.SubscriptionPeriod` are `Sendable`
(DocC "Conforms To"); `RenewalState`, `RevocationType`, `OwnershipType` and
`AppStore.Environment` are `Equatable` `RawRepresentable` structs.

### 2.2 iOS 26 and 27 additions (and whether this app uses them)

| Added | What | Here |
|---|---|---|
| 26.0 | `SubscriptionOfferView` (merchandises one offer); `AppStore.presentMerchandising(_:from:)`; the old `promotionalOffer(offerID:keyID:nonce:signature:timestamp:)` options deprecated in favour of `promotionalOffer(_:compactJWS:)` | not used (no offers) |
| 26.2 | `AppStore.ageRatingCode` | not used |
| 26.4 (SDK 26.5) | monthly subscriptions with a 12-month commitment: `Product.SubscriptionInfo.pricingTerms`, `BillingPlanType`, `CommitmentInfo`, the `.billingPlanType(_:)` purchase option, `Transaction.billingPlanType`/`commitmentInfo`, `RenewalInfo.renewalBillingPlanType`/`commitmentInfo`; `Transaction.revocationType` (and `revocationTypeStringRepresentation` deprecated) | not used: commitment plans attach to 1-year products only, and a supporter plan with a commitment is the opposite of "stop any time" |
| 26.5 | `Product.PurchaseError.paymentMethodBindingConfigurationRequired` ("use `PaymentMethodBinding` to prompt the customer"; `PaymentMethodBinding` itself is 16.4, server-entitled apps only) | not used; the error maps to the generic failure |
| **27.0** | `offerCodeRedemption(options:isPresented:onCompletion:)` now returns `Result<VerificationResult<Transaction>, any Error>` and takes `Set<RedeemOption>`; the old `offerCodeRedemption(isPresented:onCompletion:)` and `presentOfferCodeRedeemSheet(in:)` are **deprecated in 27.0**; UIKit `presentOfferCodeRedeemSheet(from:options:)` | not in v1 (no offer codes). If the owner makes codes later, use only the 27 API |
| **27.0** | subscription Bundles and Suites: `Product.SubscriptionInfo.BundledSubscription`, `bundledSubscriptions`, `ProductType.subscriptionBundle`/`.subscriptionSuite`, `Transaction.bundle*` ids, `RenewalInfo.willUnbundle`, `RevocationReason.upgradedToBundle` ("testing in Xcode 27, more details later in 2026", WWDC26 210) | not used |
| **27.0** | multiseat (groups and organizations, WWDC26 391): `Transaction.OwnershipType.assigned`, `RevocationType.assignmentRevocation`; server: `inAppOwnershipType` `ASSIGNED`, `revocationType` `ASSIGNMENT_REVOKE` (API 1.22, sandbox only) | not sold; an assigned seat earns no badge (§5.5) |
| **27.0** | `AppTransaction.all`, `AppTransaction.StoreType`, `storeType`; `StoreKitError.invalidPresentationContext` | not used; the error maps to the generic failure |

Also current and relevant: App Store Server API **1.22 (2026-09-28)**,
recommended hosts `api.storekit.apple.com` / `api.storekit-sandbox.apple.com`
since 2026-05-05 (the library chooses them), **Set App Account Token** (1.16,
2025-06-09; not for `FAMILY_SHARED` transactions) and **Finish Transaction**
(1.20, 2026-04-13; not used: the app finishes on the device). WWDC26 210
also moves In-App Purchase review into the unified review submission (IAPs
added to a draft submission with app versions).

### 2.3 Deliberately not used

- **`SubscriptionStoreView` and the other StoreKit views** (`ProductView`,
  `StoreView`, `subscriptionStoreControlStyle(.buttons | .picker | …)`,
  `storeButton(_:for:)` with `.restorePurchases`/`.policies`/`.redeemCode`,
  `subscriptionStorePolicyDestination(url:for:)`, `.termsOfService` /
  `.privacyPolicy`). They are verified and would satisfy the disclosure rules
  with less code, but they draw StoreKit's own layout and tinted controls,
  which Concept D's flat, accent-free sheet (spec §2 principles 1 and 3,
  §3.5's depth rule; 13 §12.7) and the
  web's two buttons can't match, and their words aren't ours to test. The
  custom sheet in §8 shows the same facts (§3.4) with Concept D primitives.
  If App Review ever asks for StoreKit's own UI, `SubscriptionStoreView(groupID:)`
  with `.subscriptionStoreControlStyle(.buttons)`, `.storeButton(.visible, for: .restorePurchases, .policies)`
  and both `subscriptionStorePolicyDestination(url:for:)` is the drop-in.
- **`refundRequestSheet(for:isPresented:onDismiss:)`** (15.0). Apple's own
  "Report a Problem" handles refunds; a refund button on a support sheet
  earns no place (copy rule). A refund still reaches the backend (§4.4).
- **StoreKit `Message` handling.** The system shows billing-issue and
  price-consent sheets itself at launch (since 16.4); the app doesn't defer
  them.
- **`AppTransaction`.** The app was never paid, so there is nothing to
  migrate.
- **Promotional, introductory, win-back and code offers; Retention
  Messaging; Advanced Commerce.** None in v1.

### 2.4 Swift 6.4 notes

- `AppStoreSupport` is an app-target `@MainActor @Observable final class`
  (A3; one stored property per `var`, 00 §6.4 pitfall 1). Its listeners are
  `Task { [weak self] in for await r in Transaction.updates { await self?.handle(r, …) } }`:
  the task inherits the main actor, and suspends between elements.
- `PurchaseAction` is `@MainActor`: read it from the sheet's environment
  (`@Environment(\.purchase) private var purchase`) and pass it to
  `AppStoreSupport.purchase(_:using:)` on the main actor. Never store it.
- `StoreKitMapping` is a `nonisolated enum` of `static` functions, so the
  `TrackerTests` StoreKit tests and any actor can call it (00 §6.1: values a
  nonisolated context builds are `nonisolated`).
- TrackerKit never imports StoreKit (00 §6.3). The app maps StoreKit types to
  TrackerKit's `AppStoreSubscription` / `SupportOffer` values, all `Sendable`.
- `RenewalState`, `OwnershipType` and `RevocationType` are structs with
  static members (`static let`; the back-deployed `.assigned` and
  `.assignmentRevocation` are `static var`): `switch` on them through `~=`
  with a `default:`;
  compare `tx.revocationType != .familyRevocation` as an optional.
- `VerificationResult.signature` is a CryptoKit type; the app never touches
  it (00 §6.3: no CryptoKit in app code). `jwsRepresentation` is a `String`.
- TrackerKit's `SupporterService` calls are `nonisolated(nonsending)`
  (00 §1.2): `SupportModel` awaits them on the main actor.

---

## 3. Products and App Review

### 3.1 The subscription group and products

| | Monthly | Yearly |
|---|---|---|
| Subscription group (reference name) | `Supporter` | same |
| Group display name (en) | `Supporter` | same |
| Reference name (≤ 64) | `Supporter Monthly` | `Supporter Yearly` |
| Product id (≤ 100) | `app.ethogram.supporter.monthly` | `app.ethogram.supporter.yearly` |
| Type, duration | auto-renewable, 1 month | auto-renewable, 1 year |
| Group level | 1 | 1 (same level: switching is a crossgrade, the change applies at the next renewal, and nobody can hold both) |
| Display name (en, ≤ 30) | `Supporter, monthly` | `Supporter, yearly` |
| Description (en, ≤ 45) | `No limit on trackers or boards, and a badge.` | same |
| Price | the App Store price point nearest the web's Stripe monthly price | nearest the Stripe yearly price |
| Availability | every storefront the app is in | same |
| Family Sharing | **off** | **off** |
| Tax category | the default | the default |
| Tier written to the backend | `monthly` | `yearly` (the web's plan names, `backend/lib/stripe.js` `PLAN_ENV`) |

Limits are App Store Connect's (display name 2–30, description ≤ 45,
reference name ≤ 64, product id ≤ 100, review notes ≤ 4000). The product ids
are compile-time constants (`SupportPlans`, §6.2) and in the backend's
`PRODUCT_TIERS` (§5.5): ids are scoped to the bundle id, so no xcconfig key.

**App level:** Billing Grace Period **on, 16 days, all renewals** (Apple
offers 3, 16 or 28 days). A supporter keeps the badge while Apple retries a
failed payment in the grace period; after it, the badge is off until the
payment recovers (§4.4).

**Why Family Sharing is off.** The badge is a public statement that a named
person supports the app; a family member would wear one someone else paid
for. Apple: "Please note that this can't be undone." The backend also ignores
any `FAMILY_SHARED` (and multiseat `ASSIGNED`) transaction (§5.5), so turning
it on by mistake lights no badge.

### 3.2 What a supporter gets on iOS (and nothing more)

- No limit on active trackers or custom boards (web D-43; 00 C-304), where the
  server sets one, and for 30 days after support ends.
- The supporter badge (`SupporterBadge`, 13 §10.4) beside their name wherever
  the app already prints it, on iOS and on the web, for as long as the
  subscription is active or in its grace period.
- `Supporter` as the Support row's value in Settings (not on You, whose
  head wears the badge).

No feature is only for supporters: tracking, check-ins, Health, intents and
Apple Intelligence are everyone's, on the trackers in use. No feed prominence,
credit, colour schemes or "advanced features" are promised or built
(§1.2.3; I-4 / D-23: only rewards that exist). If supporters are ever given
more, the sheet's sentence, the product description and §3.4's review notes
change together.

### 3.3 Prices

The owner picks the two App Store price points in App Store Connect (base
storefront: the one the Stripe prices are in; Apple equalizes the others).
Apple's commission is not passed on: the yearly-to-monthly ratio should
match Stripe's so the web and the app read as the same offer. This is a
configuration step (F7.4), not an owner question.

### 3.4 App Review

**Guidelines read: "Last Updated: October 16, 2026".**

- **3.1.1** requires In-App Purchase to unlock features or functionality in
  the app; the badge is shown in the app, so it is sold through StoreKit.
  3.1.1 also says "Apps may use in-app purchase currencies to enable
  customers to 'tip' the developer", which keeps a tip jar open as the
  last fallback (I-47).
- **3.1.2(a), the main risk.** "If you offer an auto-renewable subscription,
  you must provide ongoing value to the customer, and the subscription period
  must last at least seven days and be available across all of the user's
  devices." The examples are content and services (new levels, episodic
  content, SaaS, cloud support, "apps that offer consistent, substantive
  updates").
  - *For:* the badge is a standing, server-maintained status shown for the
    whole period on every device and on the web (the "all of the user's
    devices" test passes through the DID, not the Apple Account); the
    subscription funds an app under continuous development; periods are 1
    month and 1 year.
  - Since D-43 it also lifts the limits on active trackers and custom boards
    for as long as it lasts, which answers "ongoing value" better than a badge
    alone (00 C-304).
  - *Against:* a reviewer may read a badge as a one-off cosmetic, not
    ongoing value.
  - **Plan B (I-47), prepared but not submitted:** a **non-renewing
    subscription** `app.ethogram.supporter.oneyear`, display name
    `Supporter for a year`, which lights the badge for 365 days from purchase
    (stacking on any time left). Non-renewing subscriptions are outside
    3.1.2(a), still go through IAP (3.1.1), and the backend already has the
    DID to make them "available across devices". §5.5's
    `entitlementFromApple` gains one branch for it (`ONE_TIME_CHARGE`,
    `expiresAt = max(existing, purchaseDate) + 365 d`), the sheet one button.
    Its first submission needs a new app version too (App Store Connect:
    the first product of each type goes with an app version).
    A consumable tip with no badge is the other option, but it would give an
    iOS supporter less than a web supporter.
- **3.1.2(b)** "should not be able to inadvertently subscribe to multiple
  variations": both plans are in one group at one level, and the sheet
  never offers a plan to anyone who already supports, through any provider
  (§8.3).
- **3.1.2(c) and the subscriptions page's sign-up rules** ("Subscription
  name and duration, and the content or services provided"; "Full renewal
  price, shown clearly and prominently"; "A way for current subscribers to
  sign in or restore purchases"; the billed amount "the most prominent
  pricing element"). The sheet shows, before the purchase sheet: what you
  get (the pitch sentence), the duration and the **full renewal price as
  the most prominent price** (each button is the price: `£2.99 a month`,
  `£24.99 a year`), the renewal terms sentence, `Restore purchases`, and
  links to the **Terms of use** and the **Privacy policy**. App Store
  metadata needs the same two links (§9.1). The subscription's own name
  (`Supporter`) is not printed on our sheet (Apple's purchase sheet shows
  it); if App Review asks for it, the one change is the renewal sentence
  starting `Supporter renews automatically until you cancel.`
  **[unverified: how strictly review reads "name" for a custom sheet]**.
- **3.1.3(b) Multiplatform Services** allows showing on iOS what was bought
  on the web, "provided those items are also available as in-app purchases
  within the app". With StoreKit in place, a Stripe or Patreon supporter's
  badge on iOS is within it.
- **Account-bound purchase.** The app needs an account for everything
  (5.1.1(v)); the purchase is attached to the signed-in DID, and the sheet
  only exists signed in.
- **Review notes (draft, ≤ 4000):** "Supporter (monthly or yearly) shows a
  supporter badge beside the subscriber's name throughout the app (the You
  tab, feed cards, replies, the leaderboard, profiles) and on the web app,
  for as long as the subscription lasts. It also lifts the limits on active
  trackers and custom boards (app-review.md has the words as sent). To see
  it: sign in with the demo account below, open You, then All settings, then
  Support the app, and subscribe with a sandbox account. The badge appears on
  the You tab at once." plus the demo account (F7.3).
- **Review screenshot:** the Support sheet in the `offer` state on an iPhone,
  both prices visible (any screenshot size the app supports).

### 3.5 Stripe and Patreon links on iOS, per storefront (2026)

From 3.1.1(a) and 3.1.3 as of 2026-10-16: outside the **United States**
storefront, apps "may not include buttons, external links, or other calls to
action that direct customers to purchasing mechanisms other than in-app
purchase", except through a StoreKit External Purchase (Link) Entitlement in
the regions that have one (entitlement
`com.apple.developer.storekit.custom-purchase-link.allowed-regions` with
ISO region codes; Apple's entitlement page, iOS 26.2, lists Brazil, Japan
and the EU member states). On the US storefront "this prohibition does not apply",
and no entitlement is needed. Commission on US link-outs after the 2025
injunction is **[unverified]** (secondary sources disagree).

**Decision for v1: no outside purchase path or link on iOS, in any
storefront.** It keeps one code path, no storefront detection, no
entitlement and no fee question, and StoreKit now covers everyone. I-49 asks
whether to add a US-only Patreon or web link later.

### 3.6 Existing Stripe and Patreon supporters on iOS

They wear the badge as before (the public view counts every provider). On
iOS their Support sheet says `You’re a supporter. Thank you.` and, as its
reading, `You support the app on the web. You can change it there.` (or
`on Patreon`), with **no button and no link** (managing a web subscription
from the app would be a link to an outside purchase mechanism outside the
US). They are never offered an Apple plan (§8.3), so nobody pays twice by
accident. The web keeps `Manage your support` (Stripe portal).

Someone who doesn't pay (web D-55: an Anisota member, or given full access by
an admin; sources `anisota` and `grant`) is never told they support the app on
the web: the sheet says how they came by it, with no reading and no button
(00 C-322).

### 3.7 Accounts and Apple Accounts

- **One Apple Account, two app accounts on one device.** A subscription is
  per Apple Account and belongs to the DID whose token it carries. Signed in
  as the other DID, the sheet says `This Apple Account already supports the
  app for another account you use here.` and offers `Manage your support`
  only (buying again in the same group would be a crossgrade of the same
  subscription, not a second one). No other DID is ever named. Moving a
  subscription between DIDs is not in v1 (it would need Set App Account
  Token behind a confirmation).
- **Several accounts signed in on one device** (P9.1, D-29; 03 §2.2a: a
  switch is an in-process store swap, not a reload). The same rules hold
  for whichever account is active: the subscription stays the DID's whose
  token it carries, and a switch re-reads both halves for the account
  switched to (§6.7, §7.4), so nothing of one account's support shows
  under another's. A transaction StoreKit delivers while another account
  is active (an Ask to Buy approved after a switch, say) is posted under
  the active account's session, answers 409 `other_account` and is
  finished (C-92); Apple's notification names the token's DID, so the
  badge still reaches the account that bought it. One with no token goes
  to the first account that verifies it, as before (§4.2).
- **One app account, a second Apple Account** (another device): the backend
  says the DID supports through Apple, this device's StoreKit sees nothing,
  and the sheet says `You support the app through the App Store with another
  Apple Account.` with no buttons.

---

## 4. How it fits together

```
 iOS app                                      backend (BFF, Vercel)                    Supabase (trackerapp)
 ───────                                      ────────────────────                     ─────────────────────
 SupportModel ── POST /api/appstore/account-token (Bearer) ──► token for session DID ──► trackerapp_appstore_accounts
      │                                                                                    (did → random UUID)
 AppStoreSupport ── PurchaseAction(product, [.appAccountToken(uuid)]) ──► App Store
      │  ◄─ .success(.verified(tx)) / Transaction.updates
      ├─ POST /api/appstore/verify (Bearer, JWS) ──► verify (Production, else Sandbox)
      │                                               claimFor(session DID, token's DID, row's DID)
      │                                               trackerapp_apply_entitlement ─────► trackerapp_supporter_entitlements
      │                                               + trackerapp_claim_entitlement (an unclaimed purchase: its did only)
      │  ◄─ { supporter }                                                                  (stripe | apple | patreon rows)
      └─ tx.finish()
 App Store ── POST /api/appstore/notifications (signedPayload) ──► verify, dedupe by notificationUUID
                                                                   owner = token's DID ?? row's DID ──► (same table)
 Stripe ── POST /api/stripe/webhooks ──► apply_entitlement(provider 'stripe') ──────────────► (same table)
 web + app ── GET trackerapp_supporters?select=did&status=eq.active&did=in.(…) (anon) ──► VIEW: did, status
                                                                                          (current supporters only; status always 'active')
 web + app ── GET /api/stripe/status (Bearer) ──► union for the session DID: { active, tier, source, sources }
```

### 4.1 Environments

| Environment | Verified by | Public badge | Notes |
|---|---|---|---|
| Production | `SignedDataVerifier(…, Environment.PRODUCTION, bundleId, appAppleId)` | yes | App Store builds |
| Sandbox | `SignedDataVerifier(…, Environment.SANDBOX, bundleId)` | only with `APPSTORE_SANDBOX_BADGES=true`, set only on a backend with its own Supabase project (§5.2) | TestFlight, sandbox testers, **App Review** (the reviewer still sees the badge on their own You tab, which reads the device's StoreKit status, §6.4) |
| Xcode (StoreKit Testing) | never: signed by Xcode's local certificate, and the library skips signature checks for `XCODE`/`LOCAL_TESTING`, so the backend never builds such a verifier | no | the app doesn't post `.xcode` transactions (§7.5) |

Verification tries Production first and Sandbox when Production answers
`INVALID_ENVIRONMENT` (Apple's pattern), or, for a notification,
`INVALID_APP_IDENTIFIER`: a Sandbox notification carries no `appAppleId`
("It isn't present in the sandbox environment"), and the library's
Production verifier checks that before the environment (read in 3.1.0's
`verifyNotification` and reproduced against it). A transaction nested in a
notification is verified in the notification's environment (§5.5
`makeVerify`).

### 4.2 Who a purchase belongs to: the app account token

Options considered:

1. **A UUID the app derives from the DID** (UUIDv5). No round trip, but
   anyone can compute any DID's token, so a purchase could be attributed to
   someone who never paid (a public badge is a public claim), and a
   notification still needs a table to find the DID (a hash can't be
   reversed). A token derived from the DID is also a stable identifier for
   the person in Apple's records; a random one is not.
2. **A keyed hash of the DID** (HMAC with a server secret). Unforgeable,
   but still needs the table for notifications, and rotating the secret
   orphans every subscription.
3. **A random UUID the backend issues once per DID, behind the session,
   stored in `trackerapp_appstore_accounts`. Chosen.** Only an authenticated
   session can learn a DID's token, so only that DID's purchases carry it;
   notifications look the token up; nothing about the DID is in the token.

Rules (§5.5 `claimFor`, `ownerFor`; all checked):

- **verify** binds to the session DID only. A token issued to another DID,
  or a row another DID already holds, is `409 other_account`. A purchase with
  no token (bought outside the app, an offer code, or before tokens) is
  claimed by the first verifying session if nobody holds it: its event is
  applied without a DID, then claimed in one statement that fills only an
  empty DID (`trackerapp_claim_entitlement`), so another account verifying
  it at the same moment gets `409 other_account`, and a JWS signed before
  the notification that stored it still claims it (§5.7). With the In-App
  Purchase key configured the backend then stamps the DID's token on it with
  **Set App Account Token**, so later notifications name the DID too.
- **A token whose account deleted its data belongs to nobody** (since 26
  December 2026; `docs/design/account-deletion.md` §9.6): `verify` answers the
  caller's own `supporter` with `unclaimed: true` and claims nothing. Only
  Restore sends `claim: true`, which claims it. The app hands every renewal
  over by itself, so without this the next account on the phone would have
  got a public badge nobody asked for.
- **notifications** take the token's DID, else the row's, else store the
  row unclaimed (`did` NULL: no badge for anyone until a verify claims it).
- A DID in a request body is ignored, always.

### 4.3 The union rule

A DID is a supporter at `now` while **any** of its entitlement rows is
active (the view and `isActiveNow`, identical, §5.3–§5.4):

- `counts` is true (Production, or Sandbox with `APPSTORE_SANDBOX_BADGES`),
  and
- `state = 'active'` and (`expires_at` is NULL (Stripe) or
  `expires_at + 1 day > now`), or
- `state = 'grace'` and `COALESCE(grace_expires_at, expires_at + 1 day) > now`.

The one-day slack covers a renewal notification that lands after the old
period ends; an `EXPIRED`, `REFUND` or `DID_FAIL_TO_RENEW` notification
turns the row off at once regardless. The status endpoint's `source` and
`tier` are the most recently updated active row's; `sources` lists every
active provider (`apple`, `patreon`, `stripe`).

The public view holds exactly the DIDs this rule passes, each with
`status` `'active'` (027 as built, SEC-2): a DID with no active row is
absent, never `'inactive'`, so no reader may expect `'inactive'`, and
absent means "not a supporter now". The web's and the app's reads
(`select=did&status=eq.active&did=in.(…)`, §4) work unchanged; the
`status` filter is now redundant but harmless.

### 4.4 Apple's events → entitlement state → badge

| Event (V2 notification, or a verify) | `data.status` | Entitlement state | Badge |
|---|---|---|---|
| `SUBSCRIBED` (`INITIAL_BUY`, `RESUBSCRIBE`), `DID_RENEW` (incl. `BILLING_RECOVERY`), `OFFER_REDEEMED`, `RENEWAL_EXTENDED`, `DID_CHANGE_RENEWAL_PREF`, `DID_CHANGE_RENEWAL_STATUS` | 1 | `active` (`will_renew` from renewal info) | on |
| `DID_FAIL_TO_RENEW` `GRACE_PERIOD` | 4 | `grace` until `gracePeriodExpiresDate` | on |
| `DID_FAIL_TO_RENEW` (no subtype), `GRACE_PERIOD_EXPIRED` | 3 | `billing_retry` | off |
| `EXPIRED` (`VOLUNTARY`, `BILLING_RETRY`, `PRICE_INCREASE`, `PRODUCT_NOT_FOR_SALE`) | 2 | `expired` | off |
| `REFUND` (any `revocationType` but a family revoke, incl. `REFUND_PRORATED`) | 5 | `refunded` | off |
| `REVOKE`, or `revocationType` `FAMILY_REVOKE` | 5 | `revoked` | off |
| `REFUND_REVERSED` | 1 | back to `active` | on |
| verify (no notification) | — | from `revocationDate`, renewal info (`isInBillingRetryPeriod`, grace date) or `expiresDate` | |
| `TEST`, `CONSUMPTION_REQUEST`, `PRICE_INCREASE`, `RENEWAL_EXTENSION`, `REFUND_DECLINED`, `EXTERNAL_PURCHASE_TOKEN`, `METADATA_UPDATE`, `MIGRATION`, `PRICE_CHANGE`, `RESCIND_CONSENT`, `ONE_TIME_CHARGE` (until plan B) | | unchanged | |
| another product, `FAMILY_SHARED` or `ASSIGNED` ownership | | ignored (200) | |

Precedence (first match): a `revocationDate` (except on `REFUND_REVERSED`,
which reinstates whatever the transaction still says), then
`REFUND`/`REVOKE`, then `data.status`, then the type, then renewal info,
then expiry. Renewal info counts only when its `originalTransactionId` is
the transaction's: the library checks Apple's signature on renewal info
but not its bundle id, so this check is load-bearing (`appstore.js` as
built). **Ordering:**
every write carries `signed_at` (the notification's `signedDate`, or the
transaction's on verify; Stripe's `event.created`, never later than
now), and an event older than the stored one is not applied, so retries
and Apple's unordered delivery can't undo a refund, and a stale JWS posted
by a device can't revive one (it can still claim an unclaimed purchase's
DID, never its state: §5.7). A `signed_at` counts as at most now + 5
minutes (027's function and `mergeEntitlement` alike, SEC-4), so one
future-dated event
can't hold a row against every real one; a NULL stays NULL.
**Idempotency:** notifications are logged by `notificationUUID`; one already
processed answers `200 { duplicate: true }`; one seen but not finished is
processed again.

Apple retries a V2 notification that doesn't get a 200–206 (a 40x or 50x)
five times, at 1, 12, 24, 48 and 72 hours after the previous attempt, about
6.5 days in all (production only; sandbox sends once). After an outage,
**Get Notification History** recovers them (§5.11).

---

## 5. Server

### 5.1 Files

| File | New or changed | What |
|---|---|---|
| `sql/027_supporters_apple.sql` | new | §5.3 (written as 025; built as 027, since `025_oauth_scopes.sql`, `025_units.sql` and `026_routes.sql` came first); PR #174's review added `trackerapp_claim_entitlement`, the only write besides the ordered one |
| `backend/lib/supporters.js` | new | provider-neutral entitlements: the union rule, the ordered merge, the claim (`claimEntitlement`, `liveStore().claim`), live store, `readSupport` (§5.4) |
| `backend/lib/appstore.js` | new | config, `entitlementFromApple`, `claimFor`, `ownerFor`, `makeVerify`, the live verifiers and API client (§5.5) |
| `backend/lib/apple-roots.js` | new | Apple Root CA - G3, embedded (§5.5) |
| `backend/lib/appstore-db.js` | new | the two private App Store tables (§5.6) |
| `backend/api/appstore/account-token.js`, `verify.js`, `notifications.js` | new | §5.7 |
| `backend/lib/stripe.js`, `api/stripe/webhooks.js`, `status.js`, `create-portal-session.js` | changed | onto entitlements; `status` gains `sources` and `appStoreConfigured` (§5.8) |
| `backend/api/stripe/create-checkout-session.js` | changed (S0.7, not in the first draft) | session-bound, `plan` only (§5.8) |
| `backend/scripts/check-appstore.mjs` | new | §5.10 (219 checks after PR #174's review; 184 as first built); `package.json` `"check:appstore": "node scripts/check-appstore.mjs"`, and `"check"` runs it after `check-push` and `check-native-auth` |
| `backend/package.json` | changed | `"@apple/app-store-server-library": "^3.1.0"` (3.1.0, 2026-05-06, the latest; it covers API 1.21 and the notification fields used here) |
| `backend/env.example` | changed | §5.2 |
| `src/screens/settings/SettingsRows.jsx`, `src/hooks/useSupportInfo.js` | changed | the web's App Store supporter line; since PR #174's review the sheet's choice is `useSupportInfo.js#supportSheetChoice` (§5.9) |
| `src/services/supporterService.js` | changed (S0.7) | `startCheckout` posts `{ plan, session_token }` and throws `Not signed in.` without a session (§5.8) |
| `src/hooks/useSupporters.js`, `src/services/feedService.js` | changed (S0.7) | comments only: the set read is the view (§5.3) |
| `scripts/check-referrals.mjs` | changed (S0.7) | the status and portal cases on entitlement rows, and `supportSheetChoice` (§5.9); 22 cases |
| `scripts/preview/{flags,shoot,socialFixture}.mjs`, `scripts/preview/README.md`, `scripts/check-preview-social.mjs` | changed (S0.7) | `--stripe appstore`: the fake BFF answers an App Store-only supporter |
| `src/constants/legal.js` | changed (S0.7) | the App Store in the privacy policy and the terms; `POLICY_DATE` December 17, 2026: S0.7 moved it from December 14 with its supporter lines, main's P9.1 moved it to December 16 for its accounts paragraph, and the branch moved it to December 17 once both were in, since main's December 16 text has no App Store lines (§9.5, I-48); PR #174's review added Patreon and the App Store random ID's own lines on that date |
| `docs/SUPPORTERS.md` | changed | App Store section; the promise is the badge only (§11.3) |
| `docs/SETUP.md`, `docs/design/data-map.md` §3.11, `backend/README.md`, CLAUDE.md | changed (S0.7) | 027 and its deploy order; `sources` and `appStoreOnly`; the App Store endpoints (§11.3) |

No `vercel.json` change: the routes are called as `/api/appstore/…` (like
`/api/stripe/…`), the Apple root is embedded (no file to bundle), and the
existing `api/**/*.js` `maxDuration: 30` covers OCSP checks. Apple posts
JSON, so the default body parser stays on (the JWS verifies itself; unlike
Stripe there is no raw-body signature).

### 5.2 Backend environment

Built (`backend/env.example` is the source of truth): this block with
`sql/027`, a line under its first comment (`Both of these are needed (with
Supabase above). ../docs/SUPPORTERS.md.`) and one on the key (`A secret:
set it in the Vercel project's env vars, never in a committed file.`).
"Configured" means `APPSTORE_BUNDLE_ID` and an `APPSTORE_APP_APPLE_ID`
that is a safe integer above 0 (`appStoreConfig`), plus a Supabase client.
The Stripe block above it now says `STRIPE_WEBHOOK_SECRET` is required with
Stripe on (§5.8). "Run 027 first" is about turning the App Store on: the
backend itself is deployed before 027 (§5.11). `APPSTORE_SANDBOX_BADGES`'s
comment is the built one (PR #174's review, SEC-R1; the first draft said
"a staging backend may set it"): a staging backend that sets it needs its
own Supabase project.

```
# ── App Store supporters (optional; the iOS app's Support sheet) ────────────
# Run sql/027_supporters_apple.sql first. Leave unset to keep the App Store
# endpoints off (503 not_configured); the iOS sheet then can't be bought from.
APPSTORE_BUNDLE_ID=app.ethogram
# The app's Apple ID: App Store Connect → the app → App Information → Apple ID.
APPSTORE_APP_APPLE_ID=
# OCSP revocation checks on the signing certificates (default on).
# APPSTORE_ONLINE_CHECKS=false
# Let Sandbox purchases (TestFlight, sandbox testers) light the public badge.
# Keep false in production. true only on a backend with its own Supabase
# project, never one sharing production's database (SUPABASE_URL above): the
# public view reads each row's `counts` alone, so its Sandbox rows would light
# production's badge, and production's session tokens work there too.
APPSTORE_SANDBOX_BADGES=false
# Optional In-App Purchase key (Users and Access → Integrations → In-App
# Purchase): Set App Account Token for purchases made outside the app, test
# notifications, notification history. One line, \n for newlines.
APPSTORE_ISSUER_ID=
APPSTORE_KEY_ID=
APPSTORE_PRIVATE_KEY=
```

### 5.3 `sql/027_supporters_apple.sql`

**Built as `sql/027_supporters_apple.sql`, the source of truth.** It
differs from the block below in:

- **The view lists current supporters only** (SEC-2): `SELECT e.did,
  'active'::text AS status … GROUP BY e.did HAVING bool_or(<the union
  rule>)`, not a `CASE` giving `'inactive'`. A DID whose support ended, was
  refunded or was only ever Sandbox is absent. No reader may expect
  `'inactive'`; the web's and the app's reads work as before (§4.3).
- **Grants hardened.** `REVOKE ALL ON … trackerapp_supporters FROM anon,
  authenticated` before its `GRANT SELECT` (the schema's default
  privileges would otherwise leave anon write privileges on the view);
  `GRANT SELECT, INSERT, UPDATE, DELETE` to `service_role` on the three
  private tables, beside the revokes; and a note that a table-level
  `REVOKE` also takes back any column-level grant.
- **The function clamps `signed_at`** (SEC-4): it stores `CASE WHEN
  p_signed_at IS NULL THEN NULL ELSE LEAST(p_signed_at, NOW() + INTERVAL
  '5 minutes') END`, so NULL stays NULL and one future-dated event can't
  hold a row; `mergeEntitlement` matches (§5.4).
- **The header** has a BEFORE APPLYING query (`pg_depend` and `pg_proc`:
  any view or function built on the old table, none in the repo) and says
  that once 027 has run 016 can't be run again (`docs/SETUP.md`: it stops
  at its index on what is now a view); 027 itself can. Step 2's backfill
  is the block's (`signed_at` = the 016 row's `updated_at`), now with a
  comment saying why: an older Stripe event can't move the row back.

PR #174's review (C1, SEC-R1 and the deploy findings) changed it again:

- **The claim, a second write function** (C1):
  `trackerapp_claim_entitlement(p_provider TEXT, p_external_id TEXT,
  p_did TEXT) RETURNS SETOF trackerapp.trackerapp_supporter_entitlements`,
  `LANGUAGE sql`, `SET search_path = trackerapp, pg_temp`, not `SECURITY
  DEFINER`, after the apply function: `UPDATE … SET did = p_did,
  updated_at = NOW() WHERE e.provider = p_provider AND e.external_id =
  p_external_id AND e.did IS NULL AND p_did IS NOT NULL RETURNING e.*`. It
  fills an unclaimed purchase's `did` and nothing else (`state` and
  `signed_at` stay the stored event's), in one statement, so of two
  accounts verifying the same purchase at once the second gets no row
  (verify answers it 409, §5.7), never a move; and it claims even when the
  device's JWS was signed before the notification that stored the row,
  which apply's ordering guard skips whole. Step 7 revokes it from
  `PUBLIC, anon, authenticated` and grants `EXECUTE` to `service_role`, as
  the apply function; its comment says both write functions are revoked,
  and the closing `NOTIFY` picks up "the view and the functions". JS twin:
  `claimEntitlement` (§5.4).
- **The header** lists six objects: item 5 is "the ordered write path (the
  claim, 6, is the only other write)", with the 5-minute bound and
  "future-dated events can't … hold it" (the block's item 5 is "the one
  write path"), and item 6 is the claim. Item 2 is the view of current
  supporters only (SEC-2, above). **PARITY** names three pairs (the view
  and `isActiveNow`, apply's `ON CONFLICT` rule and `mergeEntitlement`,
  the claim and `claimEntitlement`) and says `check-appstore.mjs` runs the
  vectors through the JS twins and compares the file's view, apply and
  claim, as whole statements, and its grants with the text they stand
  for, running no SQL (§5.10).
- **DEPLOY ORDER** (deploy-1 to deploy-3): the migration right after the
  backend is live (minutes, not hours), not "the same day"; until it lands
  the status answers 503 for everyone, and a web page loaded in that gap
  can't tell a supporter and still offers checkout (one already open keeps
  what it knew). New: once 027 has run with Stripe on, never run the
  pre-027 backend again (no rollback or revert past it: fix forward), since
  its webhook answers Stripe 200 on a failed write into the view; if it ran
  anyway, resend that window's `customer.subscription.*` events once the
  new backend is back (the Stripe Dashboard's Resend, or `stripe events
  resend <id>`). §5.11 has the whole order.
- **016's table** (step 2's comment): kept, readable by nobody, as a
  record of 016's rows until a later migration drops it; not a rollback
  path, since the pre-027 backend's webhook writes into what is now a
  view, fails, and still answers Stripe 200. The
  block's comment says it "stays one release for rollback".
- **The `counts` column comment** (SEC-R1): false for Sandbox unless the
  backend runs with `APPSTORE_SANDBOX_BADGES=true`, "which only a backend
  with its own Supabase project may: the view reads counts alone,
  whichever backend wrote the row".

The build's own runs, in PGlite 0.6.3 (001 to 026 as a non-superuser
owner, then 027 twice), all passed (the builder's 52 checks, the
reviewers' 161 and 72); the last, after the SEC fixes, 113/113, which also
applies this 027 over the build's first, `CASE`-view 027. After PR #174's
review the reviewers' runner (001 to 027, 027 twice) passes 178/178: its
161 and 17 for the claim (the grants, `PUBLIC` with no `EXECUTE`, a stale
event that apply alone leaves unclaimed and the claim fills, the view
then listing the DID, a claimed row never moving, a refunded row claimed
but lighting no badge, a NULL DID claiming nothing). The paragraph
below is the first draft's run.

Verified on PostgreSQL 16 with `anon`, `authenticated` and `service_role`
(BYPASSRLS) roles and the schema's default grants: applied over 016 with two
seed rows, then applied again (idempotent); the backfill carried both rows;
`anon` read the view (`did`, `status` only) but got `insufficient_privilege`
on the entitlements, accounts and `_016` tables and on the function;
`service_role` applied an event, an older event returned no row, a newer
refund kept `did` and `tier`; the slack and grace vectors of §5.10 matched
inside one transaction. Supabase's linter will flag the view as a "security
definer view": that is intended (it exposes two safe columns of a private
table).

```sql
-- ============================================================================
-- 027_supporters_apple.sql — Supporters through the App Store (trackerapp schema)
--
-- docs/ios/port/24-supporters-storekit.md §5. The iOS app sells the supporter
-- subscription through Apple; the web keeps Stripe. A DID can support through
-- either, or both, so support becomes a set of ENTITLEMENTS and the public
-- badge is their union:
--
--   1. trackerapp_supporter_entitlements (PRIVATE) — one row per
--      (provider, external_id): a Stripe subscription (sub_…), an App Store
--      subscription (its originalTransactionId) or a hand-entered Patreon
--      row. did is NULL for an App Store purchase nobody has claimed yet.
--   2. trackerapp_supporters (PUBLIC VIEW, replaces the 016 table of that
--      name) — did, status ('active' | 'inactive'). The web and the app read
--      it as before (select=did&status=eq.active&did=in.(…)); it shows
--      nothing else: no provider, tier, customer or transaction id. The 016
--      table also exposed stripe_customer to anon; this closes that.
--   3. trackerapp_appstore_accounts (PRIVATE) — the app account token the
--      backend issued to each DID (Apple returns it in every transaction).
--   4. trackerapp_appstore_notifications (PRIVATE) — App Store Server
--      Notifications already handled, by notificationUUID (idempotency).
--   5. trackerapp_apply_entitlement(...) — the one write path: an upsert
--      that applies an event only when it is at least as new as the stored
--      one (signed_at), so retried and out-of-order events can't move a row
--      backwards. Service role only.
--
-- PARITY: the view's active rule is backend/lib/supporters.js#isActiveNow
-- (scripts/check-appstore.mjs holds the vectors). Change both together.
--
-- DEPLOY ORDER: the backend that writes entitlements FIRST, then this
-- migration the same day. Until it lands, the new backend's writes fail with
-- 500 (Stripe and Apple retry them) and its status reads answer 503
-- (unknown). Not the other way round: the old Stripe webhook only logs a
-- failed upsert into the view and still answers 200, so Stripe never
-- retries those events.
--
-- Idempotent: safe to re-run. Run after 016.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. trackerapp_supporter_entitlements (PRIVATE) ─────────────────────────
-- provider          'stripe' | 'apple' | 'patreon'
-- external_id       sub_… (Stripe), originalTransactionId (App Store), any id (Patreon)
-- did               the supporter; NULL = an App Store purchase not yet claimed
-- state             active | grace | billing_retry | expired | refunded | revoked | inactive
-- tier              'monthly' | 'yearly' (the web's plan names)
-- product_id        the App Store product id (NULL for Stripe)
-- environment       'Production' | 'Sandbox' (App Store), NULL for Stripe
-- counts            whether the row may light the public badge (false for Sandbox
--                   unless the backend runs with APPSTORE_SANDBOX_BADGES=true)
-- expires_at        end of the paid period (App Store); NULL for Stripe
-- grace_expires_at  end of the billing grace period while state = 'grace'
-- will_renew        auto-renew on (App Store renewal info)
-- customer_ref      the Stripe customer id (cus_…), for the billing portal
-- signed_at         when the provider signed the event last applied (ordering)
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_supporter_entitlements (
  provider          TEXT NOT NULL CHECK (provider IN ('stripe', 'apple', 'patreon')),
  external_id       TEXT NOT NULL,
  did               TEXT,
  state             TEXT NOT NULL CHECK (state IN ('active', 'grace', 'billing_retry', 'expired', 'refunded', 'revoked', 'inactive')),
  tier              TEXT,
  product_id        TEXT,
  environment       TEXT,
  counts            BOOLEAN NOT NULL DEFAULT TRUE,
  expires_at        TIMESTAMPTZ,
  grace_expires_at  TIMESTAMPTZ,
  will_renew        BOOLEAN,
  customer_ref      TEXT,
  signed_at         TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (provider, external_id)
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_supporter_entitlements_did
  ON trackerapp.trackerapp_supporter_entitlements(did) WHERE did IS NOT NULL;

-- ── 2. Move the 016 table aside and carry its rows over ────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'trackerapp' AND c.relname = 'trackerapp_supporters' AND c.relkind = 'r'
  ) THEN
    ALTER TABLE trackerapp.trackerapp_supporters RENAME TO trackerapp_supporters_016;
  END IF;
END $$;

DO $$
BEGIN
  IF to_regclass('trackerapp.trackerapp_supporters_016') IS NOT NULL THEN
    INSERT INTO trackerapp.trackerapp_supporter_entitlements
      (provider, external_id, did, state, tier, customer_ref, signed_at, created_at, updated_at)
    SELECT
      CASE WHEN s.source IN ('stripe', 'patreon') THEN s.source ELSE 'stripe' END,
      COALESCE(s.stripe_subscription, 'legacy:' || s.did),
      s.did,
      CASE WHEN s.status = 'active' THEN 'active' ELSE 'inactive' END,
      s.tier, s.stripe_customer, s.updated_at, s.created_at, s.updated_at
    FROM trackerapp.trackerapp_supporters_016 s
    ON CONFLICT (provider, external_id) DO NOTHING;

    -- The old table stays one release for rollback, readable by nobody.
    EXECUTE 'DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_supporters_016';
    EXECUTE 'REVOKE ALL ON trackerapp.trackerapp_supporters_016 FROM anon, authenticated';
  END IF;
END $$;

-- ── 3. The public badge: a view over the entitlements ──────────────────────
CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS
SELECT
  e.did,
  CASE WHEN bool_or(
    e.counts AND (
      (e.state = 'active' AND (e.expires_at IS NULL OR e.expires_at + INTERVAL '1 day' > NOW()))
      OR (e.state = 'grace' AND COALESCE(e.grace_expires_at, e.expires_at + INTERVAL '1 day') > NOW())
    )
  ) THEN 'active' ELSE 'inactive' END AS status
FROM trackerapp.trackerapp_supporter_entitlements e
WHERE e.did IS NOT NULL
GROUP BY e.did;

GRANT SELECT ON trackerapp.trackerapp_supporters TO anon, authenticated;

-- ── 4. trackerapp_appstore_accounts (PRIVATE) ──────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_appstore_accounts (
  did               TEXT PRIMARY KEY,
  app_account_token UUID NOT NULL UNIQUE,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── 5. trackerapp_appstore_notifications (PRIVATE) ─────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_appstore_notifications (
  notification_uuid       UUID PRIMARY KEY,
  notification_type       TEXT NOT NULL,
  subtype                 TEXT,
  environment             TEXT,
  original_transaction_id TEXT,
  signed_at               TIMESTAMPTZ,
  received_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at            TIMESTAMPTZ
);

-- ── 6. The write path ──────────────────────────────────────────────────────
-- Returns the stored row, or no row when the event is older than the stored
-- one. did, tier, product_id and customer_ref fill in or change, never clear.
-- JS twin: backend/lib/supporters.js#mergeEntitlement.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_apply_entitlement(
  p_provider TEXT, p_external_id TEXT, p_did TEXT, p_state TEXT, p_tier TEXT,
  p_product_id TEXT, p_environment TEXT, p_counts BOOLEAN, p_expires_at TIMESTAMPTZ,
  p_grace_expires_at TIMESTAMPTZ, p_will_renew BOOLEAN, p_customer_ref TEXT, p_signed_at TIMESTAMPTZ
) RETURNS SETOF trackerapp.trackerapp_supporter_entitlements
LANGUAGE sql
SET search_path = trackerapp, pg_temp
AS $$
  INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e
    (provider, external_id, did, state, tier, product_id, environment, counts,
     expires_at, grace_expires_at, will_renew, customer_ref, signed_at)
  VALUES
    (p_provider, p_external_id, p_did, p_state, p_tier, p_product_id, p_environment, COALESCE(p_counts, TRUE),
     p_expires_at, p_grace_expires_at, p_will_renew, p_customer_ref, p_signed_at)
  ON CONFLICT (provider, external_id) DO UPDATE SET
    did              = COALESCE(EXCLUDED.did, e.did),
    state            = EXCLUDED.state,
    tier             = COALESCE(EXCLUDED.tier, e.tier),
    product_id       = COALESCE(EXCLUDED.product_id, e.product_id),
    environment      = COALESCE(EXCLUDED.environment, e.environment),
    counts           = EXCLUDED.counts,
    expires_at       = EXCLUDED.expires_at,
    grace_expires_at = EXCLUDED.grace_expires_at,
    will_renew       = EXCLUDED.will_renew,
    customer_ref     = COALESCE(EXCLUDED.customer_ref, e.customer_ref),
    signed_at        = COALESCE(EXCLUDED.signed_at, e.signed_at),
    updated_at       = NOW()
  WHERE e.signed_at IS NULL OR EXCLUDED.signed_at IS NULL OR EXCLUDED.signed_at >= e.signed_at
  RETURNING e.*;
$$;

-- ── 7. Lock the private objects down ───────────────────────────────────────
-- RLS on with NO permissive policy and client privileges revoked (as 021 and
-- 024): PostgREST never serves these rows. The service-role key the backend
-- uses keeps its access. A function in an exposed schema is callable through
-- PostgREST by anyone with EXECUTE, so the write path is revoked from the
-- client roles too.
ALTER TABLE trackerapp.trackerapp_supporter_entitlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_appstore_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_appstore_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_supporter_entitlements FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_appstore_accounts FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_appstore_notifications FROM anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ) TO service_role;

-- PostgREST: pick up the view and the function.
NOTIFY pgrst, 'reload schema';
```

### 5.4 `backend/lib/supporters.js`

**Built: `backend/lib/supporters.js` is the source of truth.** It differs
from the block below in:

- `SIGNED_AT_SLACK_MS` (5 minutes, exported): `mergeEntitlement` counts an
  incoming `signed_at` as at most `nowMs` + 5 minutes before comparing,
  NULL left alone, as 027's function does (SEC-4). The doc comment now
  names `environment` among the fields that only ever fill in or change
  (the code below already keeps the stored one when none comes in).
- `stripeCustomerOf(rows, nowMs)` (new, exported; SEC-3): the customer of
  the newest Stripe row that counts now and names one, else of the newest
  Stripe row that names one, so a lapsed Stripe supporter still reaches
  the portal and a newer row that isn't this account's paying
  subscription never takes over Manage. §5.8's `getSupporter` used the
  first row found.
- `liveStore(getClient = null)` takes the Supabase client getter
  (`lib/stripe.js` passes its own; the check scripts' stub loader needs
  it), and its `run(code, fn)` codes a thrown request as well as an
  `{ error }` answer (`SUPPORTER_READ_FAILED` or `SUPPORTER_WRITE_FAILED`),
  so a network failure is a 503, never "not a supporter". `forDid` returns
  `[]` for anything that isn't an array.
- The header says the view lists only DIDs that pass `isActiveNow`
  (anyone else absent, never `'inactive'`).
- `claimEntitlement(existing, did, nowMs = Date.now())` (new, exported;
  PR #174's review, C1): the JS twin of 027's
  `trackerapp_claim_entitlement`. With a stored row whose `did` is null
  and a DID given, it answers `{ row: { ...existing, did, updated_at },
  applied: true }`; with no row, a row already claimed or no DID,
  `{ row: existing || null, applied: false }`. Nothing else changes, so a
  claim never revives a state or moves `signed_at`.
- `liveStore()` gains `claim(provider, externalId, did)`:
  `rpc('trackerapp_claim_entitlement', { p_provider, p_external_id:
  String(externalId), p_did })` through `run(SUPPORTER_WRITE_FAILED, …)`,
  answering the row, or `null` when it already had a DID. The check
  script's in-memory store has the same `claim` over `claimEntitlement`.
- The header names the claim as the one other write ("a verify applies an
  unclaimed purchase's event without a did, then claims it there, so the
  first account keeps it and a stale event still claims it"), and says
  `check-appstore.mjs` runs the vectors through the JS and checks 027's
  rule text against these constants, running no SQL (the block: "asserts
  the vectors both must satisfy").

`isActiveNow`, `supporterUnion`, `toRow`, `readSupport` and `PROVIDERS`
are as below.

```js
/**
 * Supporter entitlements, provider-neutral (sql/027_supporters_apple.sql).
 *
 * One PRIVATE row per (provider, external_id) in
 * trackerapp_supporter_entitlements: a Stripe subscription (sub_…), an App
 * Store subscription (its originalTransactionId) or a hand-entered Patreon
 * row. The PUBLIC badge (trackerapp_supporters) is a view over these rows:
 * a DID supports the app while ANY of its rows is active now (the union
 * rule). `isActiveNow` is the JS twin of the view's rule; keep them equal
 * (scripts/check-appstore.mjs asserts the vectors both must satisfy).
 *
 * Writes go through the SQL function trackerapp_apply_entitlement, which
 * applies an event only when it is at least as new as the stored one
 * (`signed_at`), so retried and out-of-order Stripe events and App Store
 * notifications can't move a row backwards. `mergeEntitlement` is its JS
 * twin, used by the check script's fake database.
 */

const ENTITLEMENTS_TABLE = 'trackerapp_supporter_entitlements';
// Mirrors the view's `interval '1 day'`: an App Store renewal lands a little
// after the old period ends, and a late notification shouldn't blink the badge.
const EXPIRY_SLACK_MS = 24 * 60 * 60 * 1000;
const PROVIDERS = ['apple', 'patreon', 'stripe'];
const STATES = ['active', 'grace', 'billing_retry', 'expired', 'refunded', 'revoked', 'inactive'];
const SUPPORTER_READ_FAILED = 'SUPPORTER_READ_FAILED';
const SUPPORTER_WRITE_FAILED = 'SUPPORTER_WRITE_FAILED';

const ms = (v) => (v == null ? null : typeof v === 'number' ? v : Date.parse(v));
const iso = (v) => (v == null ? null : new Date(ms(v)).toISOString());

function coded(code, message) {
  const err = new Error(message);
  err.code = code;
  return err;
}

/** Does this row make its DID a supporter at `nowMs`? (The view's rule.) */
function isActiveNow(row, nowMs) {
  if (!row || row.did == null || row.counts === false) return false;
  const exp = ms(row.expires_at);
  if (row.state === 'active') return exp == null || exp + EXPIRY_SLACK_MS > nowMs;
  if (row.state === 'grace') {
    const until = row.grace_expires_at != null ? ms(row.grace_expires_at) : exp == null ? null : exp + EXPIRY_SLACK_MS;
    return until != null && until > nowMs;
  }
  return false;
}

/**
 * The status endpoint's `supporter` for one DID's rows:
 *   null                                        no row at all
 *   { active:false, tier, source, sources:[] }  rows, none active (latest row's tier and provider)
 *   { active:true, tier, source, sources }      the most recently updated active row's tier
 *                                               and provider; `sources` every active provider
 */
function supporterUnion(rows, nowMs) {
  const list = (rows || []).filter((r) => r && r.did != null);
  if (!list.length) return null;
  const newest = (a, b) => (ms(b.updated_at) || 0) - (ms(a.updated_at) || 0);
  const active = list.filter((r) => isActiveNow(r, nowMs)).sort(newest);
  if (!active.length) {
    const last = [...list].sort(newest)[0];
    return { active: false, tier: last.tier || null, source: last.provider, sources: [] };
  }
  const sources = PROVIDERS.filter((p) => active.some((r) => r.provider === p));
  return { active: true, tier: active[0].tier || null, source: active[0].provider, sources };
}

/**
 * The JS twin of trackerapp_apply_entitlement's ON CONFLICT rule: the stored
 * row after `incoming` (or `existing` unchanged, `applied:false`, when the
 * incoming event is older than the stored one). `did`, `tier`, `product_id`
 * and `customer_ref` only ever fill in or change, never clear.
 */
function mergeEntitlement(existing, incoming, nowMs = Date.now()) {
  if (!existing) return { row: { ...incoming, created_at: iso(nowMs), updated_at: iso(nowMs) }, applied: true };
  const older = existing.signed_at != null && incoming.signed_at != null && ms(incoming.signed_at) < ms(existing.signed_at);
  if (older) return { row: existing, applied: false };
  return {
    applied: true,
    row: {
      ...existing,
      ...incoming,
      did: incoming.did ?? existing.did ?? null,
      tier: incoming.tier ?? existing.tier ?? null,
      product_id: incoming.product_id ?? existing.product_id ?? null,
      environment: incoming.environment ?? existing.environment ?? null,
      customer_ref: incoming.customer_ref ?? existing.customer_ref ?? null,
      signed_at: incoming.signed_at ?? existing.signed_at ?? null,
      created_at: existing.created_at,
      updated_at: iso(nowMs),
    },
  };
}

/** Row fields from an entitlement event (camelCase in, the table's columns out). */
function toRow(e) {
  if (!PROVIDERS.includes(e.provider)) throw new Error(`Unknown provider ${e.provider}`);
  if (!STATES.includes(e.state)) throw new Error(`Unknown state ${e.state}`);
  return {
    provider: e.provider,
    external_id: String(e.externalId),
    did: e.did ?? null,
    state: e.state,
    tier: e.tier ?? null,
    product_id: e.productId ?? null,
    environment: e.environment ?? null,
    counts: e.counts !== false,
    expires_at: iso(e.expiresAt),
    grace_expires_at: iso(e.graceExpiresAt),
    will_renew: e.willRenew ?? null,
    customer_ref: e.customerRef ?? null,
    signed_at: iso(e.signedAt),
  };
}

/** Live database access (service role). The check script swaps in a fake. */
function liveStore() {
  const { getSupabaseClient } = require('./supabase');
  const db = () => {
    const supabase = getSupabaseClient();
    if (!supabase) throw coded(SUPPORTER_READ_FAILED, 'Supabase unavailable');
    return supabase;
  };
  return {
    async apply(e) {
      const r = toRow(e);
      const { data, error } = await db().rpc('trackerapp_apply_entitlement', {
        p_provider: r.provider, p_external_id: r.external_id, p_did: r.did, p_state: r.state,
        p_tier: r.tier, p_product_id: r.product_id, p_environment: r.environment, p_counts: r.counts,
        p_expires_at: r.expires_at, p_grace_expires_at: r.grace_expires_at, p_will_renew: r.will_renew,
        p_customer_ref: r.customer_ref, p_signed_at: r.signed_at,
      });
      if (error) throw coded(SUPPORTER_WRITE_FAILED, error.message);
      return Array.isArray(data) && data.length ? data[0] : null; // null: older than the stored event
    },
    async byExternalId(provider, externalId) {
      const { data, error } = await db().from(ENTITLEMENTS_TABLE).select('*')
        .eq('provider', provider).eq('external_id', String(externalId)).maybeSingle();
      if (error) throw coded(SUPPORTER_READ_FAILED, error.message);
      return data || null;
    },
    async forDid(did) {
      const { data, error } = await db().from(ENTITLEMENTS_TABLE).select('*').eq('did', did);
      if (error) throw coded(SUPPORTER_READ_FAILED, error.message);
      return data || [];
    },
  };
}

/** `{ rows, supporter }` for a DID; throws SUPPORTER_READ_FAILED when it couldn't ask. */
async function readSupport(did, { store = liveStore(), nowMs = Date.now() } = {}) {
  if (!did) return { rows: [], supporter: null };
  const rows = await store.forDid(did);
  return { rows, supporter: supporterUnion(rows, nowMs) };
}

module.exports = {
  ENTITLEMENTS_TABLE,
  EXPIRY_SLACK_MS,
  PROVIDERS,
  STATES,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  isActiveNow,
  supporterUnion,
  mergeEntitlement,
  toRow,
  liveStore,
  readSupport,
};
```

### 5.5 `backend/lib/appstore.js` and `backend/lib/apple-roots.js`

**Built: `backend/lib/appstore.js` and `apple-roots.js` are the source of
truth.** `apple-roots.js` exports the same root and hash (only its comment
differs). `appstore.js` differs from the block below in:

- `entitlementFromApple`: a `revocationDate` decides `refunded` or
  `revoked` except on `REFUND_REVERSED`, which reinstates whatever the
  transaction still says (§4.4; this closes the second pass's open
  question on a reversed refund). The renewal-info guard (renewal info
  counts only when its `originalTransactionId` is the transaction's) is
  unchanged, and its comment now says why it is load-bearing: the
  library's `verifyAndDecodeRenewalInfo` checks Apple's signature but not
  the bundle id.
- `V` covers the library's `VerificationStatus` 0 to 7
  (`INVALID_CHAIN_LENGTH` 5, `INVALID_CERTIFICATE` 6, `FAILURE` 7), with a
  `V_NAME` lookup (not exported).
- `makeVerify`'s error carries `statuses` (each verifier's, by name, as
  `Production:INVALID_ENVIRONMENT`, for the logs) beside `status` and
  `retryable`.
- `appStoreConfig`: `appAppleId` must be a safe integer above 0, else
  `null` (and the App Store is not configured).
- The header's `APPSTORE_SANDBOX_BADGES` line (PR #174's review, SEC-R1):
  "Default off. Only on a backend with its own Supabase project: the
  writer decides a row's `counts`, and the public view reads it alone."
  (the block: "Default off in production"). `sandboxBadges` is read as
  below.

```js
/**
 * App Store supporters: verifying Apple's signed data and turning it into a
 * supporter entitlement (docs/ios/port/24-supporters-storekit.md §5).
 *
 * Config (env):
 *   APPSTORE_BUNDLE_ID        app.ethogram (required)
 *   APPSTORE_APP_APPLE_ID     the app's numeric Apple ID from App Store Connect
 *                             (required: the Production verifier checks it)
 *   APPSTORE_ONLINE_CHECKS    'false' turns off OCSP revocation checks (default on)
 *   APPSTORE_SANDBOX_BADGES   'true' lets Sandbox purchases light the public badge
 *                             (TestFlight, App Review). Default off in production.
 *   APPSTORE_ISSUER_ID, APPSTORE_KEY_ID, APPSTORE_PRIVATE_KEY
 *                             optional In-App Purchase key (App Store Server API):
 *                             Set App Account Token, test notifications, recovery.
 *
 * The pure functions (entitlementFromApple, claimFor, ownerFor, isAccountToken)
 * take no I/O; the library is required lazily so scripts/check-appstore.mjs
 * loads this file without the backend's dependencies.
 */

const { createHash } = require('node:crypto');
const { APPLE_ROOT_CA_G3_BASE64, APPLE_ROOT_CA_G3_SHA256 } = require('./apple-roots');

const PRODUCT_TIERS = {
  'app.ethogram.supporter.monthly': 'monthly',
  'app.ethogram.supporter.yearly': 'yearly',
};
// data.status in a V2 notification (Apple's `status`): 1 active, 2 expired,
// 3 billing retry, 4 billing grace period, 5 revoked.
const STATUS_STATE = { 1: 'active', 2: 'expired', 3: 'billing_retry', 4: 'grace', 5: 'revoked' };
// Notification types that never change a supporter's standing here.
const IGNORED_TYPES = new Set([
  'TEST', 'CONSUMPTION_REQUEST', 'PRICE_INCREASE', 'RENEWAL_EXTENSION', 'REFUND_DECLINED',
  'EXTERNAL_PURCHASE_TOKEN', 'METADATA_UPDATE', 'MIGRATION', 'PRICE_CHANGE', 'RESCIND_CONSENT',
  'ONE_TIME_CHARGE',
]);
const TOKEN_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
// Library VerificationStatus values (jws_verification.d.ts).
const V = { OK: 0, VERIFICATION_FAILURE: 1, RETRYABLE_VERIFICATION_FAILURE: 2, INVALID_APP_IDENTIFIER: 3, INVALID_ENVIRONMENT: 4 };

function appStoreConfig(env = process.env) {
  const appAppleId = env.APPSTORE_APP_APPLE_ID ? Number(env.APPSTORE_APP_APPLE_ID) : null;
  return {
    bundleId: env.APPSTORE_BUNDLE_ID || '',
    appAppleId: Number.isSafeInteger(appAppleId) ? appAppleId : null,
    onlineChecks: env.APPSTORE_ONLINE_CHECKS !== 'false',
    sandboxBadges: env.APPSTORE_SANDBOX_BADGES === 'true',
    api: env.APPSTORE_ISSUER_ID && env.APPSTORE_KEY_ID && env.APPSTORE_PRIVATE_KEY
      ? { issuerId: env.APPSTORE_ISSUER_ID, keyId: env.APPSTORE_KEY_ID, privateKey: env.APPSTORE_PRIVATE_KEY.replace(/\\n/g, '\n') }
      : null,
  };
}

const isAppStoreConfigured = (cfg = appStoreConfig()) => !!(cfg.bundleId && cfg.appAppleId);

/** A lower-cased UUID, or null. Apple returns app account tokens lower-case. */
function isAccountToken(v) {
  return typeof v === 'string' && TOKEN_RE.test(v.toLowerCase()) ? v.toLowerCase() : null;
}

/**
 * The entitlement an App Store transaction describes, or `{ ignore }`.
 * `tx` / `renewal` are the library's decoded JWSTransactionDecodedPayload and
 * JWSRenewalInfoDecodedPayload; `type`/`subtype`/`status` come from a
 * notification (absent on the verify path); `signedAt` orders events.
 */
function entitlementFromApple({ type = null, subtype = null, status = null, tx, renewal = null, signedAt, nowMs, sandboxBadges = false }) {
  if (!tx || !tx.originalTransactionId) return { ignore: 'no_transaction' };
  const tier = PRODUCT_TIERS[tx.productId];
  if (!tier) return { ignore: 'not_ours' };
  // Only the purchaser's own copy: not a Family Sharing copy, nor a seat an
  // organization assigned (ASSIGNED, multiseat, API 1.22).
  if (tx.inAppOwnershipType && tx.inAppOwnershipType !== 'PURCHASED') {
    return { ignore: tx.inAppOwnershipType === 'FAMILY_SHARED' ? 'family_shared' : 'not_purchased' };
  }
  if (renewal && renewal.originalTransactionId !== tx.originalTransactionId) renewal = null;

  let state;
  if (tx.revocationDate != null) state = tx.revocationType === 'FAMILY_REVOKE' ? 'revoked' : 'refunded';
  else if (type === 'REFUND') state = 'refunded';
  else if (type === 'REVOKE') state = 'revoked';
  else if (STATUS_STATE[status]) state = STATUS_STATE[status];
  else if (type === 'EXPIRED') state = 'expired';
  else if (type === 'GRACE_PERIOD_EXPIRED') state = 'billing_retry';
  else if (type === 'DID_FAIL_TO_RENEW') state = subtype === 'GRACE_PERIOD' ? 'grace' : 'billing_retry';
  else if (renewal && renewal.isInBillingRetryPeriod) state = renewal.gracePeriodExpiresDate > nowMs ? 'grace' : 'billing_retry';
  else state = tx.expiresDate > nowMs ? 'active' : 'expired';

  const environment = tx.environment || null;
  return {
    provider: 'apple',
    externalId: String(tx.originalTransactionId),
    productId: tx.productId,
    tier,
    state,
    environment,
    counts: environment === 'Production' || (environment === 'Sandbox' && sandboxBadges),
    expiresAt: tx.expiresDate ?? null,
    graceExpiresAt: state === 'grace' ? renewal?.gracePeriodExpiresDate ?? null : null,
    willRenew: renewal ? renewal.autoRenewStatus === 1 : null,
    signedAt: signedAt ?? tx.signedDate ?? null,
    token: isAccountToken(tx.appAccountToken) || isAccountToken(renewal?.appAccountToken),
  };
}

/**
 * Who a verify call may attach the transaction to. The session's DID only:
 * a token the backend issued to another DID, or a row another DID already
 * holds, is a conflict (409 other_account), never a move.
 */
function claimFor({ sessionDid, tokenDid, existingDid }) {
  if (tokenDid) return tokenDid === sessionDid ? { did: sessionDid, claimed: false } : { conflict: 'other_account' };
  if (existingDid && existingDid !== sessionDid) return { conflict: 'other_account' };
  return { did: sessionDid, claimed: !existingDid };
}

/** Who a notification's transaction belongs to: its token's DID, else the row's, else nobody yet. */
const ownerFor = ({ tokenDid, existingDid }) => tokenDid || existingDid || null;

/** True when the embedded root is Apple Root CA - G3 (checked by the check script). */
function rootFingerprintOk() {
  const der = Buffer.from(APPLE_ROOT_CA_G3_BASE64, 'base64');
  return createHash('sha256').update(der).digest('hex') === APPLE_ROOT_CA_G3_SHA256;
}

/**
 * `verify(kind, jws)` → `{ value, environment }`. Tries Production first and
 * Sandbox when Production says INVALID_ENVIRONMENT (Apple's pattern), or, for
 * a notification, INVALID_APP_IDENTIFIER: a Sandbox notification carries no
 * appAppleId, and the library's Production verifier checks that before the
 * environment. The Sandbox verifier still checks the signature, the bundle id
 * and the environment. Never builds an Xcode or LocalTesting verifier, which
 * skip signature checks. Errors carry `retryable` (OCSP network trouble) for a 503.
 */
function makeVerify(verifiers) {
  const call = (v, kind, jws) => {
    if (kind === 'notification') return v.verifyAndDecodeNotification(jws);
    if (kind === 'transaction') return v.verifyAndDecodeTransaction(jws);
    if (kind === 'renewal') return v.verifyAndDecodeRenewalInfo(jws);
    throw new Error(`Unknown kind ${kind}`);
  };
  return async function verify(kind, jws, { environment } = {}) {
    const order = environment === 'Sandbox' ? ['Sandbox'] : environment === 'Production' ? ['Production'] : ['Production', 'Sandbox'];
    let last;
    for (const env of order) {
      const v = verifiers[env];
      if (!v) continue;
      try {
        return { value: await call(v, kind, jws), environment: env };
      } catch (e) {
        last = e;
        const otherEnv = e && (e.status === V.INVALID_ENVIRONMENT || (kind === 'notification' && e.status === V.INVALID_APP_IDENTIFIER));
        if (otherEnv) continue;
        break;
      }
    }
    const err = new Error('Apple signed data did not verify');
    err.status = last?.status ?? V.VERIFICATION_FAILURE;
    err.retryable = last?.status === V.RETRYABLE_VERIFICATION_FAILURE;
    throw err;
  };
}

/** The live verifiers (Production needs the app's Apple ID). */
function liveVerifiers(cfg = appStoreConfig()) {
  const { SignedDataVerifier, Environment } = require('@apple/app-store-server-library');
  const roots = [Buffer.from(APPLE_ROOT_CA_G3_BASE64, 'base64')];
  return {
    Production: new SignedDataVerifier(roots, cfg.onlineChecks, Environment.PRODUCTION, cfg.bundleId, cfg.appAppleId),
    Sandbox: new SignedDataVerifier(roots, cfg.onlineChecks, Environment.SANDBOX, cfg.bundleId),
  };
}

/** An App Store Server API client for `environment`, or null without the In-App Purchase key. */
function apiClient(environment, cfg = appStoreConfig()) {
  if (!cfg.api) return null;
  const { AppStoreServerAPIClient, Environment } = require('@apple/app-store-server-library');
  const env = environment === 'Sandbox' ? Environment.SANDBOX : Environment.PRODUCTION;
  return new AppStoreServerAPIClient(cfg.api.privateKey, cfg.api.keyId, cfg.api.issuerId, cfg.bundleId, env);
}

module.exports = {
  PRODUCT_TIERS,
  STATUS_STATE,
  IGNORED_TYPES,
  V,
  appStoreConfig,
  isAppStoreConfigured,
  isAccountToken,
  entitlementFromApple,
  claimFor,
  ownerFor,
  rootFingerprintOk,
  makeVerify,
  liveVerifiers,
  apiClient,
};
```

```js
/**
 * Apple Root CA - G3, the root of every App Store JWS chain (StoreKit
 * transactions, renewal info, server notifications). DER, base64; from
 * https://www.apple.com/certificateauthority/AppleRootCA-G3.cer
 * (valid to 2039-04-30). Embedded rather than read from disk so Vercel's
 * bundler can't leave it behind. scripts/check-appstore.mjs checks the hash.
 */
module.exports = {
  APPLE_ROOT_CA_G3_SHA256: '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179',
  APPLE_ROOT_CA_G3_BASE64:
    'MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBSb290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtfTjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySrMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gAMGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM6BgD56KyKA==',
};
```

The embedded certificate is `https://www.apple.com/certificateauthority/AppleRootCA-G3.cer`
(DER, 583 bytes, `CN=Apple Root CA - G3`, valid to 2039-04-30, SHA-256
`63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79`).
The library requires root certificates as DER buffers; G3 is the root of
App Store JWS chains (the library also checks the leaf's OID
`1.2.840.113635.100.6.11.1` and the intermediate's `1.2.840.113635.100.6.2.1`).

### 5.6 `backend/lib/appstore-db.js`

**Built: `backend/lib/appstore-db.js` is the source of truth.** It differs
from the block below only in `liveAppleDb(getClient = null)`, which takes
the Supabase client getter as `liveStore` does (§5.4).

```js
/**
 * The two PRIVATE App Store tables (sql/027): the app account token issued
 * to each DID, and the log of notifications already handled (idempotency).
 * Service role only; RLS on with no policy, client roles revoked.
 */

const { randomUUID } = require('node:crypto');

const ACCOUNTS_TABLE = 'trackerapp_appstore_accounts';
const NOTIFICATIONS_TABLE = 'trackerapp_appstore_notifications';

function liveAppleDb() {
  const { getSupabaseClient } = require('./supabase');
  const db = () => {
    const supabase = getSupabaseClient();
    if (!supabase) throw new Error('Supabase unavailable');
    return supabase;
  };
  return {
    /** The DID's token, issued once (a random v4 UUID) and the same ever after. */
    async tokenFor(did) {
      const ins = await db().from(ACCOUNTS_TABLE)
        .upsert({ did, app_account_token: randomUUID() }, { onConflict: 'did', ignoreDuplicates: true });
      if (ins.error) throw new Error(ins.error.message);
      const { data, error } = await db().from(ACCOUNTS_TABLE).select('app_account_token').eq('did', did).single();
      if (error) throw new Error(error.message);
      return String(data.app_account_token).toLowerCase();
    },
    async didForToken(token) {
      const { data, error } = await db().from(ACCOUNTS_TABLE).select('did').eq('app_account_token', token).maybeSingle();
      if (error) throw new Error(error.message);
      return data ? data.did : null;
    },
    /** 'new' | 'pending' (seen, not finished: process again) | 'done'. */
    async notificationState(uuid) {
      const { data, error } = await db().from(NOTIFICATIONS_TABLE).select('processed_at').eq('notification_uuid', uuid).maybeSingle();
      if (error) throw new Error(error.message);
      return !data ? 'new' : data.processed_at ? 'done' : 'pending';
    },
    async recordNotification(n, environment) {
      const { error } = await db().from(NOTIFICATIONS_TABLE).upsert({
        notification_uuid: n.notificationUUID,
        notification_type: n.notificationType,
        subtype: n.subtype || null,
        environment,
        signed_at: n.signedDate ? new Date(n.signedDate).toISOString() : null,
      }, { onConflict: 'notification_uuid', ignoreDuplicates: true });
      if (error) throw new Error(error.message);
    },
    async markProcessed(uuid, originalTransactionId) {
      const { error } = await db().from(NOTIFICATIONS_TABLE)
        .update({ processed_at: new Date().toISOString(), original_transaction_id: originalTransactionId || null })
        .eq('notification_uuid', uuid);
      if (error) throw new Error(error.message);
    },
  };
}

module.exports = { ACCOUNTS_TABLE, NOTIFICATIONS_TABLE, liveAppleDb };
```

### 5.7 The three endpoints

**Built: `backend/api/appstore/{account-token,verify,notifications}.js` are
the source of truth;** `account-token.js` and `notifications.js` keep the
logic of the blocks below. All three differ in what they document and
log: a verification failure logs its `statuses` (never a JWS or a token),
`notifications.js` names its 64 KB limit `MAX_PAYLOAD`, and each header
lists every answer. `verify.js` also differs in how it writes (PR #174's
review, C1), between `claimFor` and the stamp:

- `held` is whether the row read had a DID. The event is applied with
  `did: claim.claimed ? null : claim.did`, so a purchase nobody held when
  it was read is applied without a DID (the block applies `did:
  claim.did`), and `landed` keeps the row apply returned (`null` when the
  event was older than the stored one).
- When `claim.claimed`, or when apply skipped the event and nobody held
  the row (`!landed && !held`), it calls
  `entitlements.claim('apple', e.externalId, did)` (027's
  `trackerapp_claim_entitlement`, §5.3), which fills only an empty DID;
  `landed` becomes its row. So a JWS signed before the notification that
  stored an unclaimed purchase (Apple signs the transaction before the
  notification that embeds it), which apply skips whole, still claims it,
  leaving the stored state and `signed_at` as they were; and an event
  whose token names this DID fills the DID through apply, or through the
  claim when apply skipped it.
- When that claim lands nothing and the verify was claiming
  (`claim.claimed`), it reads the row again and answers `409
  other_account` when another DID now holds it: another verify claimed it
  between this one's read and its write, a conflict, never a move. The
  same DID's other verify winning is a 200.
- Set App Account Token stamps only once its claim landed: `!e.token &&
  claim.claimed && landed` (with `claim.claimed`, `landed` is the claim's
  row; the block has no `landed`), so a verify whose claim another one
  won stamps nothing.
- Its header's 200 line reads "applied (or older than what is stored:
  then only an unclaimed purchase's did is filled)" and its 409 line adds
  "(also one that claimed it after this read it)".

The store the handlers take (`deps.entitlements`) therefore has `claim`
beside `apply`, `byExternalId` and `forDid` (§5.4). Their URLs are
`${TrackerBackendURL}/api/appstore/…`. What the app receives, in full:

| Endpoint (POST, JSON) | Answer | Body | The app (§6.6, §6.7) |
|---|---|---|---|
| `account-token` (Bearer) | 200 | `{ success:true, appAccountToken }` (a lower-case UUID, issued once per DID and kept) | `token = .ready` |
| | 401 | `{ success:false, authenticated:false }` (no or refused session) | throws: `.failed` |
| | 503 | `{ success:false, authenticated:false }` (the session store failed) | throws: `.failed` |
| | 503 | `{ success:false, code:'not_configured' }` (no App Store settings or Supabase; checked first) | throws: `.failed` |
| | 503 | `{ success:false, code:'retry' }` (the token couldn't be read or written) | throws: `.failed` |
| | 405 | not a POST | throws: `.failed` |
| `verify` (Bearer; `{ signedTransaction, signedRenewalInfo?, claim? }`, each JWS ≤ 16 KB) | 200 | `{ success:true, supporter, unclaimed:true }`: the token is of an account that deleted its data, and no `claim` was sent | `.unclaimed(info)` |
| | 200 | `{ success:true, supporter }` (the status's union after this purchase; also when the event was older than the one stored, which then only claims an unclaimed purchase) | `.supporter(info)` |
| | 400 | `{ success:false, code:'invalid' }` (didn't verify, or isn't a JWS) | `.rejected("invalid")` |
| | 401, 503 | `{ success:false, authenticated:false }` (the session) | `.unavailable` |
| | 409 | `{ success:false, code:'other_account' }` (another DID's token or row, or a claim another DID won after this verify read the row) | `.otherAccount` |
| | 422 | `{ success:false, code: 'not_ours' \| 'family_shared' \| 'not_purchased' \| 'no_transaction' }` | `.rejected(code)` |
| | 503 | `{ success:false, code: 'not_configured' \| 'retry' }` | `.unavailable` |
| | 500 | `{ success:false }` (a database error) | `.unavailable` |
| | 405 | not a POST (the app never sends one) | `.unavailable` |
| `notifications` (Apple only; `{ signedPayload }` ≤ 64 KB) | 200 | `{ success:true }`, or `{ success:true, duplicate:true }` | (not the app's) |
| | 400, 503, 500 | `invalid`; `not_configured` or `retry`; a database error | Apple retries |

A verify for a purchase with no token that the session claims also stamps
the DID's token on it through Set App Account Token when the In-App
Purchase key is set and its claim landed (§4.2). `GET /api/stripe/status`
is §5.8's.

`POST /api/appstore/account-token`:

```js
/**
 * The app account token for the signed-in DID (24 §4.2, §5.7): a random UUID the
 * backend issues once per DID and keeps in trackerapp_appstore_accounts. The
 * app passes it to Product.purchase as .appAccountToken, and Apple returns it
 * in every transaction and notification, which is how a notification names
 * its DID. Only this endpoint, behind the session, ever binds a token to a
 * DID, so a client can't claim someone else's.
 *
 * POST, Bearer. 200 { success:true, appAccountToken } | 401 | 503.
 */

const { isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');

async function handleAccountToken(req, res, deps) {
  if (req.method === 'OPTIONS') return res.status(200).end();
  if (req.method !== 'POST') return res.status(405).json({ success: false, error: 'Method not allowed' });
  if (!deps.configured) return res.status(503).json({ success: false, code: 'not_configured' });
  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Bearer ')) return res.status(401).json({ success: false, authenticated: false });
  const session = await deps.validateSession(auth.substring(7));
  if (!session.userDid) return res.status(session.error ? 503 : 401).json({ success: false, authenticated: false });
  try {
    return res.status(200).json({ success: true, appAccountToken: await deps.appleDb.tokenFor(session.userDid) });
  } catch (error) {
    console.error('❌ [App Store account token]', error && error.message);
    return res.status(503).json({ success: false, code: 'retry' });
  }
}

function liveDeps() {
  const { liveAppleDb } = require('../../lib/appstore-db');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  return {
    configured: isAppStoreConfigured(appStoreConfig()) && !!require('../../lib/supabase').getSupabaseClient(),
    appleDb: liveAppleDb(),
    validateSession: (t) => frontendSessionStore.validateWithDetails(t),
  };
}

let deps = null;
module.exports = (req, res) => handleAccountToken(req, res, (deps = deps || liveDeps()));
module.exports.handleAccountToken = handleAccountToken;
```

`POST /api/appstore/verify`:

```js
/**
 * The app posts a subscription it bought (or found) so the badge shows at
 * once instead of waiting for Apple's notification (24 §4.2, §5.7).
 *
 * POST, Bearer session token, JSON { signedTransaction, signedRenewalInfo? }
 * (StoreKit's VerificationResult.jwsRepresentation). The DID is the
 * session's, never the body's. Answers:
 *   200 { success:true, supporter }            applied (or older than what is stored)
 *   400 { success:false, code:'invalid' }      didn't verify, or isn't a JWS
 *   401 { success:false, authenticated:false } no or invalid session (503 when the
 *                                              session store failed: retry)
 *   409 { success:false, code:'other_account' } the subscription belongs to another DID
 *   422 { success:false, code:'not_ours'|'family_shared'|'not_purchased'|'no_transaction' }
 *   503 { success:false, code:'not_configured'|'retry' }
 */

const { entitlementFromApple, claimFor, isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');
const { readSupport } = require('../../lib/supporters');

const MAX_JWS = 16 * 1024;
const jws = (v) => (typeof v === 'string' && v.length <= MAX_JWS && v.split('.').length === 3 ? v : null);

async function handleVerify(req, res, deps) {
  if (req.method === 'OPTIONS') return res.status(200).end();
  if (req.method !== 'POST') return res.status(405).json({ success: false, error: 'Method not allowed' });
  if (!deps.configured) return res.status(503).json({ success: false, code: 'not_configured' });

  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Bearer ')) return res.status(401).json({ success: false, authenticated: false });
  const session = await deps.validateSession(auth.substring(7));
  if (!session.userDid) return res.status(session.error ? 503 : 401).json({ success: false, authenticated: false });
  const did = session.userDid;

  const signedTransaction = jws(req.body && req.body.signedTransaction);
  if (!signedTransaction) return res.status(400).json({ success: false, code: 'invalid' });
  const signedRenewal = jws(req.body && req.body.signedRenewalInfo);

  let tx;
  let environment;
  let renewal = null;
  try {
    ({ value: tx, environment } = await deps.verify('transaction', signedTransaction));
    if (signedRenewal) renewal = (await deps.verify('renewal', signedRenewal, { environment })).value;
  } catch (e) {
    return res.status(e && e.retryable ? 503 : 400).json({ success: false, code: e && e.retryable ? 'retry' : 'invalid' });
  }

  try {
    const nowMs = deps.now();
    const e = entitlementFromApple({ tx, renewal, signedAt: tx.signedDate, nowMs, sandboxBadges: deps.cfg.sandboxBadges });
    if (e.ignore) return res.status(422).json({ success: false, code: e.ignore });

    const tokenDid = e.token ? await deps.appleDb.didForToken(e.token) : null;
    const existing = await deps.entitlements.byExternalId('apple', e.externalId);
    const claim = claimFor({ sessionDid: did, tokenDid, existingDid: existing && existing.did });
    if (claim.conflict) return res.status(409).json({ success: false, code: claim.conflict });

    await deps.entitlements.apply({ ...e, did: claim.did });
    // Bought outside the app (an offer code in the App Store) or before tokens:
    // stamp this DID's token on it so later notifications name the DID too.
    if (!e.token && claim.claimed && deps.setAppAccountToken) {
      try {
        await deps.setAppAccountToken(environment, e.externalId, await deps.appleDb.tokenFor(did));
      } catch (err) {
        console.warn('⚠️ [App Store verify] Set App Account Token failed:', err && err.message);
      }
    }
    const { supporter } = await readSupport(did, { store: deps.entitlements, nowMs });
    return res.status(200).json({ success: true, supporter });
  } catch (error) {
    console.error('❌ [App Store verify]', error && error.message);
    return res.status(500).json({ success: false });
  }
}

function liveDeps() {
  const { makeVerify, liveVerifiers, apiClient } = require('../../lib/appstore');
  const { liveStore } = require('../../lib/supporters');
  const { liveAppleDb } = require('../../lib/appstore-db');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const cfg = appStoreConfig();
  const configured = isAppStoreConfigured(cfg) && !!require('../../lib/supabase').getSupabaseClient();
  return {
    configured,
    cfg,
    verify: configured ? makeVerify(liveVerifiers(cfg)) : null,
    entitlements: liveStore(),
    appleDb: liveAppleDb(),
    validateSession: (t) => frontendSessionStore.validateWithDetails(t),
    setAppAccountToken: cfg.api
      ? (env, otid, token) => apiClient(env, cfg).setAppAccountToken(otid, { appAccountToken: token })
      : null,
    now: () => Date.now(),
  };
}

let deps = null;
module.exports = (req, res) => handleVerify(req, res, (deps = deps || liveDeps()));
module.exports.handleVerify = handleVerify;
```

`POST /api/appstore/notifications`:

```js
/**
 * App Store Server Notifications V2 (24 §4.4, §5.7). App Store Connect sends the
 * Production and Sandbox notifications here (App Information → App Store
 * Server Notifications, Version 2).
 *
 * POST { signedPayload } from Apple. Answers:
 *   200 { success:true }                    applied, ignored (a type or product that
 *                                           doesn't change the badge), or a duplicate
 *   400 { success:false, code:'invalid' }   the payload didn't verify (Apple retries a
 *                                           genuine one 5 times over about 6.5 days: time to fix config)
 *   503 { success:false, code:'not_configured' | 'retry' }  no App Store or Supabase config,
 *                                           or OCSP couldn't be reached
 *   500 { success:false }                   a database error (Apple retries)
 * Never logs a JWS or a token.
 */

const { entitlementFromApple, ownerFor, IGNORED_TYPES, isAppStoreConfigured, appStoreConfig } = require('../../lib/appstore');

async function handleNotification(req, res, deps) {
  if (req.method !== 'POST') return res.status(405).json({ success: false, error: 'Method not allowed' });
  if (!deps.configured) return res.status(503).json({ success: false, code: 'not_configured' });
  const signedPayload = req.body && req.body.signedPayload;
  if (typeof signedPayload !== 'string' || signedPayload.length > 64 * 1024) {
    return res.status(400).json({ success: false, code: 'invalid' });
  }

  let n;
  let environment;
  try {
    ({ value: n, environment } = await deps.verify('notification', signedPayload));
  } catch (e) {
    return res.status(e && e.retryable ? 503 : 400).json({ success: false, code: e && e.retryable ? 'retry' : 'invalid' });
  }

  try {
    const uuid = n.notificationUUID;
    if ((await deps.appleDb.notificationState(uuid)) === 'done') {
      return res.status(200).json({ success: true, duplicate: true });
    }
    await deps.appleDb.recordNotification(n, environment);

    let otid = null;
    const data = n.data || {};
    if (!IGNORED_TYPES.has(n.notificationType) && data.signedTransactionInfo) {
      const { value: tx } = await deps.verify('transaction', data.signedTransactionInfo, { environment });
      const renewal = data.signedRenewalInfo
        ? (await deps.verify('renewal', data.signedRenewalInfo, { environment })).value
        : null;
      const e = entitlementFromApple({
        type: n.notificationType, subtype: n.subtype, status: data.status, tx, renewal,
        signedAt: n.signedDate, nowMs: deps.now(), sandboxBadges: deps.cfg.sandboxBadges,
      });
      if (!e.ignore) {
        otid = e.externalId;
        const tokenDid = e.token ? await deps.appleDb.didForToken(e.token) : null;
        const existing = await deps.entitlements.byExternalId('apple', e.externalId);
        await deps.entitlements.apply({ ...e, did: ownerFor({ tokenDid, existingDid: existing && existing.did }) });
      }
    }
    await deps.appleDb.markProcessed(uuid, otid);
    return res.status(200).json({ success: true });
  } catch (error) {
    if (error && error.retryable) return res.status(503).json({ success: false, code: 'retry' });
    console.error('❌ [App Store notification]', n && n.notificationType, error && error.message);
    return res.status(500).json({ success: false });
  }
}

function liveDeps() {
  const { makeVerify, liveVerifiers } = require('../../lib/appstore');
  const { liveStore } = require('../../lib/supporters');
  const { liveAppleDb } = require('../../lib/appstore-db');
  const cfg = appStoreConfig();
  const configured = isAppStoreConfigured(cfg) && !!require('../../lib/supabase').getSupabaseClient();
  return {
    configured,
    cfg,
    verify: configured ? makeVerify(liveVerifiers(cfg)) : null,
    entitlements: liveStore(),
    appleDb: liveAppleDb(),
    now: () => Date.now(),
  };
}

let deps = null;
module.exports = (req, res) => handleNotification(req, res, (deps = deps || liveDeps()));
module.exports.handleNotification = handleNotification;
```

Each handler takes its dependencies as an argument (`handleX(req, res,
deps)`) and builds the live ones lazily on the first request, so the check
script loads it without Supabase or the Apple library (`moderation/report.js`
defers its `require`s into the handler the same way, though it takes no
`deps` argument).
CORS is the `vercel.json` `/api/(.*)` header block (already `*` with
`Authorization`).

### 5.8 Stripe onto entitlements, and the status shape

**Built: `backend/lib/stripe.js` and `backend/api/stripe/*.js` are the
source of truth.** They differ from the sketch below in:

- `stripe.js`: `store = () => liveStore(getSupabaseClient)`;
  `stripeSignedAt(eventCreated, nowMs)` is `min(eventCreated * 1000,
  nowMs)` (null when not a finite number), not `eventCreated * 1000`;
  `syncStripeEntitlement(…, { nowMs })` uses it; `getSupporter` returns
  `stripe_customer: stripeCustomerOf(rows, now)` (§5.4: the newest active
  Stripe row's, else the newest one's; the sketch took the first row
  found) and codes any uncoded read error as `SUPPORTER_READ_FAILED`.
  Exports drop `upsertSupporter` (which `syncStripeEntitlement` replaces)
  and add `syncStripeEntitlement`, `stripeSignedAt` and
  `SUPPORTER_WRITE_FAILED`.
- `webhooks.js` fails closed: without `STRIPE_WEBHOOK_SECRET` it answers
  `503 'Webhook signing is not configured.'` and applies nothing (only
  `NODE_ENV=development` skips the signature check). `active` is
  `ACTIVE_STATUSES.has(status) && tier !== null`, so a price that isn't
  one of the two supporter prices is written `inactive`. A failed write
  answers 500 (Stripe retries); an event older than the stored one answers
  200 with a log line. The module is CommonJS throughout:
  `module.exports.config = { api: { bodyParser: false } }` (was an ESM
  `export const config`).
- `create-checkout-session.js` (not in the sketch; SEC-3) is session-bound:
  the session token from `Authorization: Bearer` or the `session_token`
  form field, checked with `validateWithDetails`; the DID is the
  session's, and the body's `user_did`, `user_handle` and `price_id` are
  ignored. Only `plan` (`monthly` | `yearly`) is read. Answers: 303 to
  Stripe Checkout; 400 `Unknown or missing plan.`; 401 (no token, or not a
  live session); 503 (Stripe not configured, or the session store failed);
  405 (not a POST); 500 (Stripe refused the session).
  The Stripe metadata is `{ user_did, plan, source: 'tracker-app' }` (no
  handle). The web's `startCheckout` posts `{ plan, session_token }`, so
  deploy the backend before, or with, the web.
- `create-portal-session.js` changed only in its comment: it opens the
  portal for `getSupporter().stripe_customer`, answers 404 when there is
  none (an App Store-only or Patreon-only supporter) and 503 on a read
  failure.

`status.js`, every answer (Bearer):

| Answer | Body |
|---|---|
| 200 | `{ success:true, authenticated:true, stripeConfigured, appStoreConfigured, supporter: { active, tier, source, sources } \| null }` |
| 401 | `{ success:false, authenticated:false, error:'Missing authorization' }` (no Bearer), or `{ success:false, authenticated:false }` (a refused session) |
| 503 | `{ success:false, authenticated:false }` (the session store failed) |
| 503 | `{ success:false, authenticated:true, error:'Supporter status unavailable' }` (the rows couldn't be read) |
| 500 | `{ success:false, error }` |
| 405 | not a GET |

`supporter: null` means no row at all; rows with none active read
`{ active:false, tier, source, sources: [] }` (`tier` and `source` the
latest row's); active, `source` and `tier` are the most recently updated
active row's and `sources` every active provider in `apple`, `patreon`,
`stripe` order. The app reads `supporter` (§6.6) and not
`appStoreConfigured` (§6.6 says why).

`backend/lib/stripe.js` (sketch; names kept so the endpoints change little):

```js
const { liveStore, readSupport, SUPPORTER_READ_FAILED } = require('./supporters');

// Replaces upsertSupporter: one Stripe subscription = one entitlement row.
async function syncStripeEntitlement({ did, subscription, active, tier, eventCreated }) {
  return liveStore().apply({
    provider: 'stripe',
    externalId: subscription.id,
    did,
    state: active ? 'active' : 'inactive',
    tier: tier || null,
    customerRef: subscription.customer || null,
    signedAt: eventCreated ? eventCreated * 1000 : null, // Stripe event.created (seconds): orders retries
  });
}

// Same contract as before (throws SUPPORTER_READ_FAILED), now the union.
async function getSupporter(did) {
  const { rows, supporter } = await readSupport(did); // throws SUPPORTER_READ_FAILED
  if (!supporter) return null;
  const stripe = rows.find((r) => r.provider === 'stripe' && r.customer_ref);
  return { ...supporter, status: supporter.active ? 'active' : 'inactive', stripe_customer: stripe ? stripe.customer_ref : null };
}
```

`webhooks.js`: `syncSubscription(stripe, event.data.object, event.created)`
and `deactivateSubscription(…, event.created)` call `syncStripeEntitlement`
(`active` from `ACTIVE_STATUSES` as today; `false` on `deleted`).
`liveStore().apply` throws `SUPPORTER_WRITE_FAILED`; the webhook already
answers 500 on a throw, so Stripe retries. `handle` is no longer stored
(display convenience only; nothing read it).

`status.js` answers (additions in **bold**; `supporter: null` with 200 still
means "not a supporter", 503 still means unknown):

```
200 { success: true, authenticated: true, stripeConfigured: bool, appStoreConfigured: bool,
      supporter: { active, tier: 'monthly'|'yearly'|null, source: 'stripe'|'apple'|'patreon', sources: [...] } | null }
```

`create-portal-session.js` keeps reading `row.stripe_customer` (now from the
Stripe entitlement, which survives a deactivation, so a lapsed Stripe
supporter can still reach the portal).

### 5.9 The web side of an App Store supporter

**Built (S0.7) as written below, with one difference:** the App Store note
shows whenever `appStoreOnly` and not `manageOnPatreon`, whatever
`showStripe` is (the plan below put it in place of the `Manage your
support` button, which only exists with Stripe on). At HEAD (web
`2ac5180` plus S0.7) `SettingsRows.jsx` has `manageOnPatreon` at line 359,
`supportSources` and `appStoreOnly` at 362 to 363, `supportActions` at 366
to 368, the sheet's `initialFocus` at 541, the foot at 545, the supporter
branch at 550 to 566 (the note at 557 to 558: `You support the app through
the App Store. You can change it in your Apple Account settings.`) and the
offline line at 590; the support row (lines 199 to 208) is unchanged.
Main's changes to the file since `71efad6` (Units, Accounts, the legal
rows, Your data's parts hold) don't touch the row or the sheet.
`check-referrals.mjs` had 21 cases at S0.7, passing (`node
scripts/check-referrals.mjs`); its `backend status` check (from line 428)
answers entitlement rows and covers `Apple active, Stripe lapsed`, `both
counting` and `only a lapsed row`, and the portal's 503, 404 (no row; an
App Store supporter), 303 and a lapsed Stripe supporter's 303.

**PR #174's review (copy-1) moved the sheet's choice into one pure
function,** `useSupportInfo.js#supportSheetChoice({ isSupporter,
supporter, showStripe, patreonUrl })` → `{ manageOnPatreon, appStoreOnly,
manageStripe, actions }`, which `SettingsRows.jsx` reads (line 360) in
place of its own `manageOnPatreon`, `supportSources`, `appStoreOnly` and
`supportActions`. `sources` falls back to `[source]` when an older backend
sends none. `manageStripe` is `isSupporter && showStripe && sources has
'stripe'`; `manageOnPatreon` is the newest support being Patreon with a
Patreon link set, and now false when `manageStripe` (a Stripe plan that
counts keeps `Manage your support`, so it can be cancelled from Settings,
as the Terms say); `appStoreOnly` is as above; `actions` is
`manageOnPatreon || manageStripe` for a supporter, else `showStripe ||
patreonUrl`. The supporter branch (lines 542 to 560) draws `Manage your
support` on `manageStripe`, not on `support.showStripe`, so a supporter
only through Patreon with no link, or only through Stripe with Stripe
off, has only `Done`. The note (line 550), `initialFocus` (533), the foot
(535) and the offline line (582) are as above, read off the choice; the
support row (lines 199 to 208) is unchanged. `check-referrals.mjs` has 22
cases: the new `the Support sheet: a Stripe plan that counts keeps Manage
your support (supportSheetChoice)` runs the choice through Patreon newest
with a Stripe plan (Stripe on and off), Patreon alone with and without a
link, Stripe alone with Stripe off, the App Store with each of the others,
an older backend's `source` alone and someone who isn't a supporter, and
checks that the sheet keeps no copy of the rule. The iOS sheet offers no
Stripe or Patreon button (§3.5, §8), so none of this reaches §6.4.

Rebased onto the web at `71efad6`; line numbers are that commit's.

- `src/hooks/useSupportInfo.js` (unchanged since `80b1978`): no code change.
  `supporterService.js#fetchSupportInfo` passes `data.supporter` through
  whole (line 78), so `sources` reaches `useSupportInfo().supporter` as the
  backend sends it. The doc comment's return shape (lines 33 to 35) becomes
  `{ active, tier, source, sources }`.
- `src/screens/settings/SettingsRows.jsx`: beside `manageOnPatreon`
  (line 288), `appStoreOnly = support.isSupporter && sources has 'apple'
  and not 'stripe'`. In the supporter branch (lines 469 to 484), when
  `manageOnPatreon` is false and `appStoreOnly` is true, no `Manage your
  support` button (the Stripe portal has nothing to show) and in its place
  the note `You support the app through the App Store. You can change it in
  your Apple Account settings.` (`s.sheetNote`); Patreon as today.
  `supportActions` (line 290) counts that button only where it is drawn
  (`manageOnPatreon || (support.showStripe && !appStoreOnly)` for a
  supporter), so that sheet has nothing to press: focus starts on the sheet
  (line 460), the offline line (line 507) is not shown, and the foot reads
  `Done` (line 464). The web never offers Stripe checkout to anyone the
  status calls a supporter (unchanged).
- The root `scripts/check-referrals.mjs` (unchanged since `80b1978`): its
  `backend status` check (lines 428 to 501) loads `lib/stripe.js` against a
  Supabase stub that answers one `trackerapp_supporters` row through
  `maybeSingle` (lines 430 to 435); the stub answers the entitlement rows
  that `liveStore().forDid` reads instead (§5.4), for the status cases and
  the portal's (lines 477 to 497, whose `stripe_customer` now comes from the
  Stripe row's `customer_ref`, §5.8); the `a row` case (line 475) expects
  `sources: ['stripe']` beside `active`, `tier` and `source`; and a new case
  gives an active Apple row beside a lapsed Stripe one and expects
  `{ active: true, source: 'apple', sources: ['apple'] }`.

### 5.10 `backend/scripts/check-appstore.mjs`

**Built: `backend/scripts/check-appstore.mjs` is the source of truth, 219
checks in nineteen groups** (`cd backend && node scripts/check-appstore.mjs` →
`219/219 checks passed`, run 2026-12-17 under Node 22 with `node_modules`;
`npm run check` runs it after `check-push` and `check-native-auth`; 184
in sixteen groups as first built). Every check in the
block below is in it (`TEST → 200, nothing written` reworded as `TEST →
200, logged, nothing written`); it adds the build's cases (the vectors
for 027's view and clamp, the coded live store, the Stripe write path,
webhook and checkout, and the real library refusing what Apple didn't
sign) and loads `lib/*.js` through a stub loader, which is why
`liveStore` and `liveAppleDb` take a client getter (§5.4, §5.6). PR #174's
review added 35 (C1, copy-3): a group that reads `sql/027` as text (no SQL
runs: comments dropped, whitespace folded) and compares the view's whole
statement, apply's `INSERT`, its 5-minute bound and ordering guard, which
columns its `DO UPDATE SET` fills in or replaces (against
`mergeEntitlement` given an event of all nulls), the claim's whole body,
both functions' `LANGUAGE sql` and fixed `search_path` with no `SECURITY
DEFINER`, their revokes, and every grant the file makes, with the JS
twins and the constants (`EXPIRY_SLACK_MS` the view's two `INTERVAL '1
day'`, `SIGNED_AT_SLACK_MS` apply's `INTERVAL '5 minutes'`); the claim's
live-store calls (a failed claim `SUPPORTER_WRITE_FAILED`, a row already
claimed `null`, the RPC's name and three parameters); a verify whose JWS
was signed before the notification still claiming an unclaimed purchase
(and a refunded one, which stays refunded; and one carrying Bob's
token, which claims it and stamps nothing), with `claimEntitlement`'s own
cases; and a claim another account wins between the read and the write
answering 409, the row staying the winner's and nothing stamped (the
same account's other verify winning: 200, nothing stamped). The fake
store has `claim` over `claimEntitlement`. By group:

| Checks | Group |
|---|---|
| 29 | `entitlementFromApple` maps Apple state to a supporter state |
| 20 | the union rule on `isActiveNow` (the view's text is checked against it below) |
| 7 | `mergeEntitlement` is order-proof |
| 16 | `sql/027`'s rules read as their JS twins (the text, not a database) |
| 8 | `claimFor` and `ownerFor` |
| 15 | verification order, the embedded root and the config |
| 12 | the live store over a fake Supabase client: errors are coded, never "not a supporter" |
| 13 | notifications: applied once, in order, idempotent |
| 7 | notifications: Sandbox, renewal info, retries and config |
| 5 | notifications: a purchase with no token waits to be claimed |
| 11 | verify: a JWS signed before the notification still claims an unclaimed purchase (C1) |
| 5 | verify: a claim another account wins between the read and the write is a conflict, never a move |
| 15 | verify: session-bound, never the body |
| 2 | Stripe and Apple together |
| 7 | account token |
| 11 | Stripe's write path: `syncStripeEntitlement`'s exact arguments |
| 17 | Stripe webhook: only signed events, and only the supporter prices count (SEC-3, SEC-4) |
| 13 | Stripe checkout: the session's DID and a plan name, never the body's (SEC-3) |
| 6 | the real verifiers refuse what Apple did not sign (a JWS with no certificate chain is `INVALID_CERTIFICATE`; skipped, not failed, without `npm install`) |

The block below is the first draft's (84 checks, 2026-10-20), kept for
its reasoning.

Run here: `84/84 checks passed`.

```js
#!/usr/bin/env node
/**
 * check-appstore — the App Store supporter bench (docs/ios/port/24 §5.10).
 *
 * Pure: no network, no Supabase, no Apple library. Asserts the mapping from
 * Apple's signed data to an entitlement, the union rule (and its parity with
 * the trackerapp_supporters view's vectors), the claim rules, the
 * Production-then-Sandbox verification order, the embedded Apple root, and
 * the three handlers over an in-memory database: idempotent and
 * order-proof notifications, a refund a stale verify can't undo, Stripe and
 * Apple together.
 *
 *   node scripts/check-appstore.mjs     → exits 0 when all pass
 */

import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const A = require('../lib/appstore.js');
const S = require('../lib/supporters.js');
const { handleNotification } = require('../api/appstore/notifications.js');
const { handleVerify } = require('../api/appstore/verify.js');
const { handleAccountToken } = require('../api/appstore/account-token.js');

let failures = 0;
let checks = 0;
const ok = (cond, what) => {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
  }
};
const group = async (name, fn) => {
  console.log(name);
  await fn();
};

const NOW = Date.parse('2026-10-20T12:00:00Z');
const DAY = 24 * 60 * 60 * 1000;
const MONTHLY = 'app.ethogram.supporter.monthly';
const YEARLY = 'app.ethogram.supporter.yearly';
const ALICE = 'did:plc:alice0000000000000000000';
const BOB = 'did:plc:bob00000000000000000000000';
const TOKEN_A = '8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77';
const TOKEN_B = '1b2c3d4e-0000-4000-8000-00000000000b';

const tx = (over = {}) => ({
  originalTransactionId: '2000000123456789', transactionId: '2000000123456790', productId: MONTHLY,
  bundleId: 'app.ethogram', environment: 'Production', inAppOwnershipType: 'PURCHASED',
  purchaseDate: NOW - 5 * DAY, expiresDate: NOW + 25 * DAY, signedDate: NOW - 5 * DAY,
  appAccountToken: TOKEN_A, ...over,
});

await group('entitlementFromApple maps Apple state to a supporter state', () => {
  const m = (args) => A.entitlementFromApple({ nowMs: NOW, signedAt: NOW, ...args });
  ok(m({ tx: tx() }).state === 'active', 'a live transaction with no notification is active');
  ok(m({ tx: tx({ expiresDate: NOW - 1 }) }).state === 'expired', 'past expiry without status is expired');
  ok(m({ type: 'SUBSCRIBED', subtype: 'INITIAL_BUY', status: 1, tx: tx() }).state === 'active', 'SUBSCRIBED status 1');
  ok(m({ type: 'DID_RENEW', status: 1, tx: tx() }).state === 'active', 'DID_RENEW');
  ok(m({ type: 'DID_FAIL_TO_RENEW', subtype: 'GRACE_PERIOD', status: 4, tx: tx(), renewal: { originalTransactionId: '2000000123456789', gracePeriodExpiresDate: NOW + 16 * DAY } }).state === 'grace', 'grace from status 4');
  ok(m({ type: 'DID_FAIL_TO_RENEW', tx: tx() }).state === 'billing_retry', 'DID_FAIL_TO_RENEW without a status or grace subtype');
  ok(m({ type: 'DID_FAIL_TO_RENEW', subtype: 'GRACE_PERIOD', tx: tx() }).state === 'grace', 'grace subtype without a status');
  ok(m({ type: 'GRACE_PERIOD_EXPIRED', status: 3, tx: tx() }).state === 'billing_retry', 'grace expired → billing retry');
  ok(m({ type: 'EXPIRED', subtype: 'VOLUNTARY', status: 2, tx: tx() }).state === 'expired', 'EXPIRED');
  ok(m({ type: 'REFUND', status: 5, tx: tx({ revocationDate: NOW, revocationReason: 0, revocationType: 'REFUND_FULL' }) }).state === 'refunded', 'REFUND');
  ok(m({ type: 'REFUND', status: 1, tx: tx() }).state === 'refunded', 'REFUND wins over a stale status');
  ok(m({ type: 'REFUND_REVERSED', status: 1, tx: tx() }).state === 'active', 'REFUND_REVERSED reinstates');
  ok(m({ type: 'REVOKE', tx: tx({ revocationDate: NOW, revocationType: 'FAMILY_REVOKE' }) }).state === 'revoked', 'a family revoke is revoked, not refunded');
  ok(m({ tx: tx({ revocationDate: NOW, revocationType: 'REFUND_PRORATED' }) }).state === 'refunded', 'a prorated refund turns the badge off');
  ok(m({ tx: tx({ productId: 'com.other.app.pro' }) }).ignore === 'not_ours', 'another product is ignored');
  ok(m({ tx: tx({ inAppOwnershipType: 'FAMILY_SHARED' }) }).ignore === 'family_shared', 'a family-shared copy earns no badge');
  ok(m({ tx: null }).ignore === 'no_transaction', 'no transaction');
  ok(m({ tx: tx({ inAppOwnershipType: 'ASSIGNED' }) }).ignore === 'not_purchased', 'an assigned seat earns no badge');
  const e = m({ tx: tx({ productId: YEARLY, appAccountToken: TOKEN_A.toUpperCase() }), renewal: { originalTransactionId: '2000000123456789', autoRenewStatus: 0 } });
  ok(e.tier === 'yearly' && e.token === TOKEN_A && e.willRenew === false, 'tier, lower-cased token, will-renew');
  ok(m({ tx: tx({ appAccountToken: 'not-a-uuid' }) }).token === null, 'a malformed token is no token');
  ok(m({ tx: tx(), renewal: { originalTransactionId: 'other', autoRenewStatus: 1 } }).willRenew === null, 'renewal info for another subscription is dropped');
  ok(m({ tx: tx({ environment: 'Sandbox' }) }).counts === false, 'Sandbox does not light the public badge');
  ok(m({ tx: tx({ environment: 'Sandbox' }), sandboxBadges: true }).counts === true, 'unless APPSTORE_SANDBOX_BADGES');
  ok(m({ tx: tx({ environment: 'Xcode' }), sandboxBadges: true }).counts === false, 'Xcode never counts');
});

await group('the union rule (the view and isActiveNow agree on these vectors)', () => {
  const row = (over) => ({ did: ALICE, provider: 'apple', counts: true, state: 'active', expires_at: new Date(NOW + DAY).toISOString(), updated_at: new Date(NOW).toISOString(), ...over });
  const vectors = [
    [row({}), true, 'active, expires tomorrow'],
    [row({ expires_at: new Date(NOW - DAY + 1).toISOString() }), true, 'expired 1 day minus 1 ms ago: inside the slack'],
    [row({ expires_at: new Date(NOW - DAY).toISOString() }), false, 'expired exactly 1 day ago: out (strict >)'],
    [row({ provider: 'stripe', expires_at: null }), true, 'Stripe active (no expiry kept)'],
    [row({ state: 'grace', grace_expires_at: new Date(NOW + 1).toISOString() }), true, 'grace until a moment from now'],
    [row({ state: 'grace', grace_expires_at: new Date(NOW).toISOString() }), false, 'grace ended now'],
    [row({ state: 'grace', grace_expires_at: null, expires_at: null }), false, 'grace with no dates'],
    [row({ state: 'billing_retry' }), false, 'billing retry'],
    [row({ state: 'refunded' }), false, 'refunded'],
    [row({ counts: false }), false, 'Sandbox row'],
    [row({ did: null }), false, 'unclaimed row'],
  ];
  for (const [r, want, what] of vectors) ok(S.isActiveNow(r, NOW) === want, what);
  ok(S.supporterUnion([], NOW) === null, 'no rows: null');
  const both = S.supporterUnion([
    row({ provider: 'stripe', tier: 'yearly', expires_at: null, updated_at: '2026-01-01T00:00:00Z' }),
    row({ tier: 'monthly', updated_at: '2026-10-01T00:00:00Z' }),
  ], NOW);
  ok(both.active && both.source === 'apple' && both.tier === 'monthly' && both.sources.join() === 'apple,stripe', 'Stripe and Apple: newest active wins, both listed');
  const lapsed = S.supporterUnion([row({ state: 'expired', tier: 'yearly' })], NOW);
  ok(lapsed.active === false && lapsed.source === 'apple' && lapsed.sources.length === 0, 'none active: inactive with the latest provider');
  const stripeGone = S.supporterUnion([row({ provider: 'stripe', state: 'inactive', expires_at: null }), row({})], NOW);
  ok(stripeGone.active && stripeGone.sources.join() === 'apple', 'a cancelled Stripe plan leaves the Apple one standing');
});

await group('mergeEntitlement is order-proof', () => {
  const a = { provider: 'apple', external_id: '1', did: ALICE, state: 'active', signed_at: '2026-10-01T00:00:00Z', tier: 'monthly' };
  const older = S.mergeEntitlement(a, { ...a, state: 'expired', did: null, signed_at: '2026-09-01T00:00:00Z' }, NOW);
  ok(!older.applied && older.row.state === 'active', 'an older event is not applied');
  const newer = S.mergeEntitlement(a, { ...a, state: 'refunded', did: null, tier: null, signed_at: '2026-10-02T00:00:00Z' }, NOW);
  ok(newer.applied && newer.row.state === 'refunded' && newer.row.did === ALICE && newer.row.tier === 'monthly', 'a newer event applies and never clears did or tier');
  const same = S.mergeEntitlement(a, { ...a, state: 'grace' }, NOW);
  ok(same.applied && same.row.state === 'grace', 'an equal signed_at applies (a retry of the same event is harmless)');
});

await group('claimFor and ownerFor', () => {
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: ALICE }).did === ALICE, 'own token');
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: BOB }).conflict === 'other_account', "someone else's token");
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: null, existingDid: BOB }).conflict === 'other_account', "a row someone else holds");
  const c = A.claimFor({ sessionDid: ALICE, tokenDid: null, existingDid: null });
  ok(c.did === ALICE && c.claimed === true, 'an unclaimed purchase is claimed by the session');
  ok(A.claimFor({ sessionDid: ALICE, tokenDid: ALICE, existingDid: BOB }).did === ALICE, 'the token wins over a stale row');
  ok(A.ownerFor({ tokenDid: BOB, existingDid: ALICE }) === BOB, 'notification: token first');
  ok(A.ownerFor({ tokenDid: null, existingDid: ALICE }) === ALICE, 'notification: then the row');
  ok(A.ownerFor({ tokenDid: null, existingDid: null }) === null, 'notification: else unclaimed');
});

await group('verification order and the embedded root', async () => {
  const thrower = (status) => ({ verifyAndDecodeTransaction: async () => { const e = new Error('x'); e.status = status; throw e; } });
  const good = (env) => ({ verifyAndDecodeTransaction: async () => ({ environment: env }) });
  const v1 = A.makeVerify({ Production: thrower(A.V.INVALID_ENVIRONMENT), Sandbox: good('Sandbox') });
  ok((await v1('transaction', 'a.b.c')).environment === 'Sandbox', 'falls back to Sandbox on INVALID_ENVIRONMENT');
  const v2 = A.makeVerify({ Production: thrower(A.V.VERIFICATION_FAILURE), Sandbox: good('Sandbox') });
  let e2; try { await v2('transaction', 'a.b.c'); } catch (e) { e2 = e; }
  ok(e2 && !e2.retryable, 'a bad signature does not try Sandbox');
  const v3 = A.makeVerify({ Production: thrower(A.V.RETRYABLE_VERIFICATION_FAILURE), Sandbox: good('Sandbox') });
  let e3; try { await v3('transaction', 'a.b.c'); } catch (e) { e3 = e; }
  ok(e3 && e3.retryable, 'OCSP trouble is retryable');
  const v4 = A.makeVerify({ Production: good('Production'), Sandbox: good('Sandbox') });
  ok((await v4('transaction', 'a.b.c', { environment: 'Sandbox' })).environment === 'Sandbox', 'a nested JWS uses its notification\'s environment');
  const noAppleId = { verifyAndDecodeNotification: async () => { const e = new Error('x'); e.status = A.V.INVALID_APP_IDENTIFIER; throw e; } };
  const v5 = A.makeVerify({ Production: noAppleId, Sandbox: { verifyAndDecodeNotification: async () => ({ notificationType: 'TEST' }) } });
  ok((await v5('notification', 'a.b.c')).environment === 'Sandbox', 'a Sandbox notification (no appAppleId) falls back to Sandbox');
  const v6 = A.makeVerify({ Production: thrower(A.V.INVALID_APP_IDENTIFIER), Sandbox: good('Sandbox') });
  let e6; try { await v6('transaction', 'a.b.c'); } catch (e) { e6 = e; }
  ok(e6 && e6.status === A.V.INVALID_APP_IDENTIFIER, 'a transaction for another app does not try Sandbox');
  ok(A.rootFingerprintOk(), 'the embedded root is Apple Root CA - G3');
  ok(A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'app.ethogram', APPSTORE_APP_APPLE_ID: '6700000000' })), 'configured with bundle id and Apple ID');
  ok(!A.isAppStoreConfigured(A.appStoreConfig({ APPSTORE_BUNDLE_ID: 'app.ethogram' })), 'not configured without the Apple ID');
});

// ── An in-memory database and fake Apple for the handlers ─────────────────
function world() {
  const rows = new Map();
  const tokens = new Map([[ALICE, TOKEN_A], [BOB, TOKEN_B]]);
  const notes = new Map();
  const signed = new Map(); // jws → { kind, value, environment }
  let n = 0;
  const sign = (kind, value, environment = 'Production') => { const j = `h.${++n}.s`; signed.set(j, { kind, value, environment }); return j; };
  const entitlements = {
    async apply(e) {
      const r = S.toRow(e);
      const key = `${r.provider}:${r.external_id}`;
      const { row, applied } = S.mergeEntitlement(rows.get(key), r, NOW);
      rows.set(key, row);
      return applied ? row : null;
    },
    async byExternalId(p, id) { return rows.get(`${p}:${id}`) || null; },
    async forDid(did) { return [...rows.values()].filter((r) => r.did === did); },
  };
  const appleDb = {
    async tokenFor(did) { if (!tokens.has(did)) tokens.set(did, `00000000-0000-4000-8000-${String(tokens.size).padStart(12, '0')}`); return tokens.get(did); },
    async didForToken(t) { for (const [d, tk] of tokens) if (tk === t) return d; return null; },
    async notificationState(u) { const x = notes.get(u); return !x ? 'new' : x.done ? 'done' : 'pending'; },
    async recordNotification(nn) { if (!notes.has(nn.notificationUUID)) notes.set(nn.notificationUUID, { done: false }); },
    async markProcessed(u) { notes.get(u).done = true; },
  };
  const verify = async (kind, j, { environment } = {}) => {
    const s = signed.get(j);
    if (!s || s.kind !== kind || (environment && environment !== s.environment)) { const e = new Error('bad'); e.status = 1; throw e; }
    return { value: s.value, environment: s.environment };
  };
  const deps = {
    configured: true, cfg: { sandboxBadges: false }, verify, entitlements, appleDb, now: () => NOW,
    validateSession: async (t) => ({ userDid: t === 'alice' ? ALICE : t === 'bob' ? BOB : null, error: null }),
    setAppAccountToken: null,
  };
  return { rows, notes, sign, deps };
}
function res() {
  const r = { statusCode: 0, body: null };
  r.status = (c) => { r.statusCode = c; return r; };
  r.json = (b) => { r.body = b; return r; };
  r.end = () => r;
  return r;
}
const post = (body, token) => ({ method: 'POST', body, headers: token ? { authorization: `Bearer ${token}` } : {} });
const notification = (w, type, subtype, status, t, signedDate, uuid, environment = 'Production') =>
  post({ signedPayload: w.sign('notification', { notificationType: type, subtype, notificationUUID: uuid, signedDate,
    data: { environment, status, signedTransactionInfo: w.sign('transaction', t, environment) } }, environment) });

await group('notifications: applied once, in order, idempotent', async () => {
  const w = world();
  const r1 = res(); await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW - 5 * DAY, 'u1'), r1, w.deps);
  ok(r1.statusCode === 200, 'SUBSCRIBED → 200');
  const row = w.rows.get('apple:2000000123456789');
  ok(row && row.did === ALICE && row.state === 'active' && row.counts, 'the token names Alice; active; counts');
  const r2 = res(); await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx(), NOW - 5 * DAY, 'u1'), r2, w.deps);
  ok(r2.statusCode === 200 && r2.body.duplicate === true, 'the same notificationUUID again is a duplicate');
  const r3 = res(); await handleNotification(notification(w, 'REFUND', null, 5, tx({ revocationDate: NOW, revocationType: 'REFUND_FULL' }), NOW - DAY, 'u2'), r3, w.deps);
  ok(w.rows.get('apple:2000000123456789').state === 'refunded', 'REFUND turns it off');
  const r4 = res(); await handleNotification(notification(w, 'DID_RENEW', null, 1, tx(), NOW - 2 * DAY, 'u3'), r4, w.deps);
  ok(r4.statusCode === 200 && w.rows.get('apple:2000000123456789').state === 'refunded', 'an older DID_RENEW arriving late does not undo the refund');
  const r5 = res(); await handleNotification(notification(w, 'TEST', null, null, tx(), NOW, 'u4'), r5, w.deps);
  ok(r5.statusCode === 200, 'TEST → 200, nothing written');
  const r6 = res(); await handleNotification(notification(w, 'SUBSCRIBED', null, 1, tx({ productId: 'com.other' }), NOW, 'u5'), r6, w.deps);
  ok(r6.statusCode === 200 && w.rows.size === 1, 'another product → 200, nothing written');
  const r7 = res(); await handleNotification(post({ signedPayload: 'forged.jws.value' }), r7, w.deps);
  ok(r7.statusCode === 400, 'a payload that does not verify → 400');
  const r8 = res(); await handleNotification(post({}), r8, w.deps);
  ok(r8.statusCode === 400, 'no signedPayload → 400');
  const r9 = res(); await handleNotification({ method: 'GET', headers: {} }, r9, w.deps);
  ok(r9.statusCode === 405, 'GET → 405');
});

await group('notifications: a purchase with no token waits to be claimed', async () => {
  const w = world();
  await handleNotification(notification(w, 'SUBSCRIBED', 'INITIAL_BUY', 1, tx({ appAccountToken: undefined }), NOW, 'n1'), res(), w.deps);
  ok(w.rows.get('apple:2000000123456789').did === null, 'stored unclaimed (no badge for anyone)');
  const r = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: undefined, signedDate: NOW })) }, 'bob'), r, w.deps);
  ok(r.statusCode === 200 && r.body.supporter.active && w.rows.get('apple:2000000123456789').did === BOB, 'the first verify claims it for its session');
  const r2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ appAccountToken: undefined, signedDate: NOW })) }, 'alice'), r2, w.deps);
  ok(r2.statusCode === 409 && r2.body.code === 'other_account', 'a second account cannot take it');
});

await group('verify: session-bound, never the body', async () => {
  const w = world();
  const r0 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }), r0, w.deps);
  ok(r0.statusCode === 401, 'no session → 401');
  const r1 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()), did: BOB }, 'alice'), r1, w.deps);
  ok(r1.statusCode === 200 && w.rows.get('apple:2000000123456789').did === ALICE, "a DID in the body is ignored: Alice's token, Alice's session");
  const r2 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx()) }, 'bob'), r2, w.deps);
  ok(r2.statusCode === 409, "Bob can't verify Alice's purchase");
  const r3 = res(); await handleVerify(post({ signedTransaction: 'nope' }, 'alice'), r3, w.deps);
  ok(r3.statusCode === 400, 'not a JWS → 400');
  const r4 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ inAppOwnershipType: 'FAMILY_SHARED' })) }, 'alice'), r4, w.deps);
  ok(r4.statusCode === 422 && r4.body.code === 'family_shared', 'family shared → 422');
  // A refund notification, then the device posts its older JWS: stays refunded.
  await handleNotification(notification(w, 'REFUND', null, 5, tx({ revocationDate: NOW }), NOW, 'v1'), res(), w.deps);
  const r5 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ signedDate: NOW - 5 * DAY })) }, 'alice'), r5, w.deps);
  ok(r5.statusCode === 200 && r5.body.supporter.active === false && w.rows.get('apple:2000000123456789').state === 'refunded', 'a stale JWS cannot undo a refund');
  const r6 = res(); await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ environment: 'Sandbox' }), 'Sandbox') }, 'bob'), r6, w.deps);
  ok(r6.statusCode === 409, 'Sandbox purchases bind by token too');
});

await group('Stripe and Apple together', async () => {
  const w = world();
  await w.deps.entitlements.apply({ provider: 'stripe', externalId: 'sub_1', did: ALICE, state: 'active', tier: 'yearly', customerRef: 'cus_1', signedAt: NOW - 30 * DAY });
  await handleVerify(post({ signedTransaction: w.sign('transaction', tx({ signedDate: NOW })) }, 'alice'), res(), w.deps);
  await w.deps.entitlements.apply({ provider: 'stripe', externalId: 'sub_1', did: ALICE, state: 'inactive', signedAt: NOW });
  const { supporter } = await S.readSupport(ALICE, { store: w.deps.entitlements, nowMs: NOW });
  ok(supporter.active && supporter.sources.join() === 'apple' && supporter.source === 'apple', 'cancelling Stripe keeps the Apple badge');
  ok(w.rows.get('stripe:sub_1').customer_ref === 'cus_1', 'the Stripe customer id survives a deactivation (portal still opens)');
});

await group('account token', async () => {
  const w = world();
  const r = res(); await handleAccountToken(post({}, 'alice'), r, w.deps);
  ok(r.statusCode === 200 && r.body.appAccountToken === TOKEN_A, "the DID's one token");
  const r2 = res(); await handleAccountToken(post({}), r2, w.deps);
  ok(r2.statusCode === 401, 'no session → 401');
  const r3 = res(); await handleAccountToken(post({}, 'carol'), r3, { ...w.deps, validateSession: async () => ({ userDid: 'did:plc:carol', error: null }) });
  ok(r3.statusCode === 200 && A.isAccountToken(r3.body.appAccountToken), 'a new DID gets a fresh UUID');
});

console.log(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
```

### 5.11 Deploy order and operations

**State (2026-12-17, later): steps 1 and 2 are done on the shared
project.** The backend went live with PR #174's merge (no Stripe, App Store
or Patreon settings yet, so the web's Support row stays hidden), and 027
was applied minutes after as `trackerapp_027_supporters_apple`: the BEFORE
APPLYING query listed nothing, and 016's table was empty, so no
entitlement was copied. From here step 2's rule binds: never run the
backend from before 027 again. Step 3 waits on F7.4, with the `APPSTORE_*`
settings (§5.2). The order below is `docs/SETUP.md`'s and
`docs/SUPPORTERS.md`'s as built, for any other project.

1. Deploy the backend with the new env (§5.2; `APPSTORE_SANDBOX_BADGES`
   false in production, true only on a backend with its own Supabase
   project) ahead of the web. The web's checkout posts only
   `session_token`, which only the new backend reads (§5.8): against an
   older backend it would start a subscription no webhook could attribute
   to a DID, while the old web against the new backend is refused (401)
   before any payment. Both Vercel projects build from `main`
   (`docs/SETUP.md` §3), so a merge starts both builds and either can go
   live first: where an older backend is live with Stripe on, deploy the
   new one ahead of the merge (promote its preview of the release, or
   `vercel deploy --prod` in `backend/`), apply 027 (step 2), then merge;
   where none is live yet, merge, then apply 027 once the backend is up.
   Until step 2, its Stripe and App Store writes fail with 500 (Stripe
   retries for up to three days, Apple as §4.4) and `/api/stripe/status`
   answers 503 for everyone: a web page already open keeps what it knew,
   but one loaded in the gap can't tell a supporter, so its sheet offers
   checkout even to someone already paying. Keep the gap short.
2. Right after the backend is live (minutes, not hours), run 027's BEFORE
   APPLYING query (its header: any view or function built on the old
   table; expect no rows), then apply `sql/027` to the shared project (the
   `trackerapp` schema is already exposed). It reloads PostgREST's schema
   cache itself. Not the other way round: the old webhook only logs a
   failed upsert into the view and answers 200, so Stripe would never
   retry those events. For the same reason, once 027 has run with Stripe
   on, never run the backend from before 027 again: no rollback or revert
   past this release (fix forward). If it ran anyway, resend that window's
   `customer.subscription.*` events once the new backend is back (the
   Stripe Dashboard: the webhook's events, Resend; or `stripe events
   resend <id>`). Once 027 has run, 016 can't be run again (skip it when
   `trackerapp_supporters_016` exists); 027 itself can.
3. App Store Connect: set both notification URLs (§9.1 step 7), then call
   **Request a Test Notification** (`AppStoreServerAPIClient.requestTestNotification()`,
   needs the In-App Purchase key) and check `Get Test Notification Status`;
   the endpoint answers `TEST` with 200 and writes nothing but the log row.
4. After an outage longer than Apple's retries: **Get Notification History**
   (`getNotificationHistory(null, { startDate, endDate, onlyFailures: true })`,
   then each `paginationToken`) and post each `signedPayload` to the
   endpoint (idempotent).
5. The `trackerapp_supporters_016` table is kept, readable by nobody, as a
   record of 016's rows until a later migration drops it. It is not a
   rollback path: the backend from before 027 still runs, but its webhook
   writes into what is now a view, fails, and answers Stripe 200 (step 2).

Logs carry the notification type and errors, never a JWS, a token or a
customer id.

---

## 6. TrackerKit halves

### 6.1 Files and owners (all owner 24 unless noted)

| Canonical path | Contents |
|---|---|
| `Util/Social/SupportPlans.swift` | `SupportPlan`, `SupportPlans` (§6.2) |
| `Util/Social/AppStoreSubscription.swift` | `AppStoreSubscription`, `AppStoreReading`, `SupportOffer`, `SupportOffersReading`, `SupportActivity`, `SupportTokenReading` (§6.3) |
| `Util/Social/SupportSheetModel.swift` | `SupportServerReading`, `SupportInputs`, `SupportSheetState`, `SupportAction`, `SupportSheetContent`, `SupportSheetModel` (§6.4) |
| `Util/Social/SupportWords.swift` | every iOS support string (§6.5) |
| `Services/SupporterService.swift` (owner 03) | `SupporterInfo.sources`; `appAccountToken(token:)`, `verifyAppStore(...)`; removes `checkoutURL`, `portalURL`, `patreonURL`, `stripeEnabled` (§6.6) |
| `Net/AppConfig.swift` (owner 03) | `termsURL`, `privacyPolicyURL`; removes `patreonURL` (§6.6) |
| `Store/Social/SupportModel.swift` (owner 13) | gains the App Store readings and the token and verify calls, and P9.1's `accountChanged(to:)` and `forgetToken(of:)` (§6.7) |
| `Util/Social/SupportStatus.swift` (owner 13) | unchanged; its `isSupporter` reads `SupportSheetModel.isSupporter` |
| `Tests/TrackerKitTests/Util/Social/SupportSheetModelTests.swift` | §6.8 |
| `Tests/TrackerKitTests/Store/SupportModelTests.swift` (new; 13 has no `SupportModel` suite, 00 §4.6) | §10.1 |

Names checked against every type the port specs declare and StoreKit's
public names: no collision (00 §6.4 pitfall 35). The TrackerKit struct is
`SupportSheetContent` because 13's app view is `SupportSheet`.

### 6.2 `Util/Social/SupportPlans.swift`

```swift
import Foundation

/// The two ways to support the app, named as the web's Stripe plans name them
/// (`backend/lib/stripe.js` PLAN_ENV), so a tier reads the same from either provider.
public enum SupportPlan: String, Sendable, Codable, CaseIterable, Hashable {
    case monthly, yearly
}

/// Product-id config. Compile-time constants: product ids are scoped to the
/// bundle id, so they never differ between builds.
public enum SupportPlans {
    public static let monthlyID = "app.ethogram.supporter.monthly"
    public static let yearlyID = "app.ethogram.supporter.yearly"
    /// Display order in the sheet: monthly first (the web's primary button).
    public static let productIDs: [String] = [monthlyID, yearlyID]
    /// The subscription group's reference name in App Store Connect.
    public static let groupReferenceName = "Supporter"

    public static func plan(forProductID id: String) -> SupportPlan? {
        switch id {
        case monthlyID: .monthly
        case yearlyID: .yearly
        default: nil
        }
    }

    public static func productID(for plan: SupportPlan) -> String {
        switch plan {
        case .monthly: monthlyID
        case .yearly: yearlyID
        }
    }
}
```

### 6.3 `Util/Social/AppStoreSubscription.swift`

```swift
import Foundation

/// A Linux-safe mirror of what StoreKit says about this Apple Account's
/// supporter subscription. Built in the app target by `StoreKitMapping` from
/// `Product.SubscriptionInfo.Status` and its verified `Transaction` and
/// `RenewalInfo`; TrackerKit never imports StoreKit.
public struct AppStoreSubscription: Sendable, Equatable {
    public enum Renewal: String, Sendable, Equatable {
        case subscribed, inGracePeriod, inBillingRetry, expired, revoked
    }

    public var plan: SupportPlan
    public var originalTransactionID: String
    public var renewal: Renewal
    public var willAutoRenew: Bool
    public var expiresAt: Date?
    public var gracePeriodEndsAt: Date?
    /// Set when the latest transaction was revoked; `refunded` says whether
    /// that revocation was a refund (as opposed to a Family Sharing revoke).
    public var revokedAt: Date?
    public var refunded: Bool
    /// Lower-cased UUID string, or nil when the purchase carried none.
    public var appAccountToken: String?
    /// "Production", "Sandbox" or "Xcode" (`AppStore.Environment.rawValue`).
    public var environment: String
    /// `VerificationResult.jwsRepresentation` of the latest transaction and of
    /// the renewal info, posted to `/api/appstore/verify`.
    public var signedTransaction: String
    public var signedRenewalInfo: String?

    public init(
        plan: SupportPlan, originalTransactionID: String, renewal: Renewal, willAutoRenew: Bool,
        expiresAt: Date?, gracePeriodEndsAt: Date? = nil, revokedAt: Date? = nil, refunded: Bool = false,
        appAccountToken: String?, environment: String, signedTransaction: String, signedRenewalInfo: String? = nil
    ) {
        self.plan = plan
        self.originalTransactionID = originalTransactionID
        self.renewal = renewal
        self.willAutoRenew = willAutoRenew
        self.expiresAt = expiresAt
        self.gracePeriodEndsAt = gracePeriodEndsAt
        self.revokedAt = revokedAt
        self.refunded = refunded
        self.appAccountToken = appAccountToken
        self.environment = environment
        self.signedTransaction = signedTransaction
        self.signedRenewalInfo = signedRenewalInfo
    }

    /// Supporting now, as far as this device knows.
    public var entitles: Bool { revokedAt == nil && (renewal == .subscribed || renewal == .inGracePeriod) }
}

/// The device's StoreKit reading of the Supporter group.
public enum AppStoreReading: Sendable, Equatable {
    case unknown                              // not read yet
    case none                                 // read: this Apple Account never subscribed
    case subscription(AppStoreSubscription)   // the group's latest status (any state)
}

/// One plan as the App Store sells it in this storefront.
public struct SupportOffer: Sendable, Equatable {
    public var plan: SupportPlan
    /// `Product.displayPrice`, already localized ("£2.99").
    public var displayPrice: String
    public init(plan: SupportPlan, displayPrice: String) {
        self.plan = plan
        self.displayPrice = displayPrice
    }
}

public enum SupportOffersReading: Sendable, Equatable {
    case loading
    case loaded([SupportOffer])   // never empty: an empty answer is `.unavailable`
    case unavailable              // the App Store sells neither plan here
    case failed                   // couldn't ask (offline, StoreKit error)
}

public enum SupportActivity: Sendable, Equatable {
    case idle
    case purchasing(SupportPlan)
    case pending                  // Ask to Buy: waiting for approval
    case restoring
}

public enum SupportTokenReading: Sendable, Equatable {
    case unknown
    case ready(String)            // lower-cased UUID from POST /api/appstore/account-token
    case failed
}
```

### 6.4 `Util/Social/SupportSheetModel.swift` (the pure merge)

```swift
import Foundation

/// The backend's answer: `.answered(nil)` means "not a supporter"; `.unknown`
/// (not asked yet) and `.failed` (asked, no answer) are never read as that.
public enum SupportServerReading: Sendable, Equatable {
    case unknown
    case failed
    case answered(SupporterInfo?)

    public var supporter: SupporterInfo? {
        if case .answered(let s) = self { return s }
        return nil
    }
}

/// Everything the Support row and sheet read, gathered by `SupportModel`.
public struct SupportInputs: Sendable, Equatable {
    public var backendConfigured: Bool
    public var signedIn: Bool
    public var online: Bool
    /// `AppStore.canMakePayments` (false under Screen Time purchase limits).
    public var canMakePayments: Bool
    /// The backend's status for this DID (`/api/stripe/status`).
    public var server: SupportServerReading
    public var store: AppStoreReading
    public var offers: SupportOffersReading
    public var activity: SupportActivity
    public var token: SupportTokenReading
    /// `/api/appstore/verify` answered `other_account` for this subscription.
    public var linkedElsewhere: Bool

    public init(
        backendConfigured: Bool = true, signedIn: Bool = true, online: Bool = true, canMakePayments: Bool = true,
        server: SupportServerReading = .answered(nil), store: AppStoreReading = .unknown, offers: SupportOffersReading = .loading,
        activity: SupportActivity = .idle, token: SupportTokenReading = .unknown, linkedElsewhere: Bool = false
    ) {
        self.backendConfigured = backendConfigured
        self.signedIn = signedIn
        self.online = online
        self.canMakePayments = canMakePayments
        self.server = server
        self.store = store
        self.offers = offers
        self.activity = activity
        self.token = token
        self.linkedElsewhere = linkedElsewhere
    }
}

public enum SupportSheetState: String, Sendable, Equatable {
    case hidden, loading, offer, purchasing, pending, unavailable, cannotPay, tokenFailed
    case active, ending, grace, billingRetry, linkedElsewhere
    case web, patreon, otherAppleAccount
}

public enum SupportAction: Sendable, Equatable {
    case subscribe(SupportOffer, primary: Bool)
    case loadingPrices
    case manage
}

public struct SupportSheetContent: Sendable, Equatable {
    public var state: SupportSheetState
    public var description: String
    public var reading: String?
    public var actions: [SupportAction]
    /// The plan whose button is busy (`SupportWords.purchasing`).
    public var busyPlan: SupportPlan?
    /// Every action is disabled (offline, a purchase or restore under way, no token yet).
    public var actionsDisabled: Bool
    public var notes: [String]
    /// The row under the plans: Terms of use · Privacy policy · Restore purchases.
    public var showsLinks: Bool
    public var restoring: Bool
}

public enum SupportSheetModel {
    /// Wears the badge on You and prints "Supporter" on the row: the backend's
    /// union, or this device's own active subscription for this account.
    public static func isSupporter(_ i: SupportInputs) -> Bool {
        if i.server.supporter?.active == true { return true }
        if case .subscription(let s) = i.store, s.entitles, isMine(i, s) { return true }
        return false
    }

    /// This Apple Account's subscription counts for the signed-in DID: it carries
    /// this DID's token, or none (bought outside the app or before tokens: this
    /// DID's until verify says otherwise). A token, while this DID's own hasn't
    /// loaded, never counts: it may be another DID's (C-89).
    static func isMine(_ i: SupportInputs, _ s: AppStoreSubscription) -> Bool {
        if isLinkedElsewhere(i, s) { return false }
        if s.appAccountToken == nil { return true }
        if case .ready = i.token { return true }
        return false
    }

    /// Shown while a way to support exists (optimistic while prices load, like
    /// the web's `stripeConfigured == null`) or you are a supporter.
    public static func rowShown(_ i: SupportInputs) -> Bool {
        guard i.backendConfigured, i.signedIn else { return false }
        if isSupporter(i) { return true }
        if case .subscription = i.store { return true }
        return i.offers != .unavailable
    }

    public static func rowValue(_ i: SupportInputs, supporterInHead: Bool) -> String {
        isSupporter(i) && !supporterInHead ? SupportWords.rowValue : ""
    }

    static func isLinkedElsewhere(_ i: SupportInputs, _ s: AppStoreSubscription) -> Bool {
        if i.linkedElsewhere { return true }
        guard let theirs = s.appAccountToken, case .ready(let mine) = i.token else { return false }
        return theirs != mine
    }

    public static func resolve(_ i: SupportInputs, day: (Date) -> String) -> SupportSheetContent {
        var sheet = SupportSheetContent(state: .hidden, description: SupportWords.pitch, reading: nil, actions: [],
                                 busyPlan: nil, actionsDisabled: false, notes: [], showsLinks: false, restoring: false)
        guard i.backendConfigured, i.signedIn else { return sheet }
        let elsewhere: [String] = i.server.supporter?.active == true ? i.server.supporter?.sources ?? [] : []
        var former: String?

        func finish(_ s: inout SupportSheetContent) -> SupportSheetContent {
            if !i.online, !s.actions.isEmpty || s.showsLinks {
                s.actionsDisabled = true
                s.notes.append(SupportWords.offline)
            }
            return s
        }

        // 1. This Apple Account's own subscription.
        if case .subscription(let s) = i.store {
            let live = s.entitles || s.renewal == .inBillingRetry
            if live, isLinkedElsewhere(i, s) {
                sheet.state = .linkedElsewhere
                sheet.description = elsewhere.isEmpty ? SupportWords.pitch : SupportWords.thanks
                sheet.reading = SupportWords.linkedElsewhere
                sheet.actions = [.manage]
                return finish(&sheet)
            }
            if s.entitles {
                sheet.description = SupportWords.thanks
                sheet.actions = [.manage]
                if s.renewal == .inGracePeriod {
                    sheet.state = .grace
                    let end = s.gracePeriodEndsAt ?? s.expiresAt
                    sheet.reading = end.map { SupportWords.grace(until: day($0)) } ?? SupportWords.billingRetry
                } else if let end = s.expiresAt {
                    sheet.state = s.willAutoRenew ? .active : .ending
                    sheet.reading = s.willAutoRenew ? SupportWords.renews(s.plan, on: day(end)) : SupportWords.ends(s.plan, on: day(end))
                } else {
                    sheet.state = .active
                }
                if elsewhere.contains("stripe") { sheet.notes.append(SupportWords.alsoOnTheWeb) }
                return finish(&sheet)
            }
            if s.renewal == .inBillingRetry, s.revokedAt == nil {
                sheet.state = .billingRetry
                sheet.description = SupportWords.didNotRenew
                sheet.reading = SupportWords.billingRetry
                sheet.actions = [.manage]
                return finish(&sheet)
            }
            if s.revokedAt != nil {
                former = s.refunded ? SupportWords.refunded : SupportWords.endedNoDate
            } else {
                former = s.expiresAt.map { SupportWords.ended(on: day($0)) } ?? SupportWords.endedNoDate
            }
        }

        // 2. Supporting another way: never offer a second payment.
        if !elsewhere.isEmpty {
            sheet.description = SupportWords.thanks
            if elsewhere.contains("apple") {
                sheet.state = .otherAppleAccount
                // Until this device's StoreKit reading arrives, it may be this Apple Account's own.
                sheet.reading = i.store == .unknown ? nil : SupportWords.otherAppleAccount
            } else if elsewhere.contains("stripe") {
                sheet.state = .web
                sheet.reading = SupportWords.onTheWeb
            } else {
                sheet.state = .patreon
                sheet.reading = SupportWords.onPatreon
            }
            return finish(&sheet)
        }

        // 3. A purchase waiting for Ask to Buy.
        if i.activity == .pending {
            sheet.state = .pending
            sheet.reading = SupportWords.pending
            sheet.showsLinks = true
            return finish(&sheet)
        }

        // 4. Nothing to sell here.
        sheet.reading = former
        if !i.canMakePayments {
            sheet.state = .cannotPay
            sheet.reading = SupportWords.cannotPay
            return sheet
        }
        switch i.offers {
        case .unavailable:
            sheet.state = .unavailable
            sheet.reading = SupportWords.unavailable
            return sheet
        case .failed where i.online:
            sheet.state = .tokenFailed
            sheet.reading = SupportWords.tokenFailed
            return sheet
        case .failed, .loading:
            sheet.state = .loading
            sheet.actions = [.loadingPrices]
            sheet.actionsDisabled = true
            sheet.notes = [SupportWords.renewalTerms]
            sheet.showsLinks = true
            return finish(&sheet)
        case .loaded(let offers):
            sheet.state = .offer
            sheet.actions = offers.enumerated().map { .subscribe($0.element, primary: $0.offset == 0) }
            sheet.notes = [SupportWords.renewalTerms]
            sheet.showsLinks = true
        }

        // 5. The offer's own conditions: a token to buy with, and the backend's
        // answer first, so someone who supports on the web is never offered a
        // second payment before their status arrives.
        if i.token == .failed || i.server == .failed {
            sheet.state = .tokenFailed
            sheet.reading = SupportWords.tokenFailed
            sheet.actionsDisabled = true
        } else if i.token == .unknown || i.server == .unknown {
            sheet.actionsDisabled = true
        }
        switch i.activity {
        case .purchasing(let plan):
            sheet.state = .purchasing
            sheet.busyPlan = plan
            sheet.actionsDisabled = true
        case .restoring:
            sheet.restoring = true
            sheet.actionsDisabled = true
        case .idle, .pending:
            break
        }
        return finish(&sheet)
    }
}
```

### 6.5 `Util/Social/SupportWords.swift`

```swift
import Foundation

/// Every string the Support sheet, its row and its toasts show on iOS.
/// Web strings are verbatim (curly apostrophes as the web ships them, I-33).
public enum SupportWords {
    public static let title = "Support the app"
    public static let rowValue = "Supporter"

    // Descriptions (the sheet's lede). The first two are the web's.
    // With limits set, `LimitsWords.pitch` (00 C-304).
    public static let pitch = "Support pays for running the app, and a supporter badge shows beside your name."
    public static let thanks = "You’re a supporter. Thank you."
    public static let didNotRenew = "Your support didn’t renew."

    // Plan buttons: the amount billed is the most prominent price on the sheet.
    public static func priceLabel(_ offer: SupportOffer) -> String {
        switch offer.plan {
        case .monthly: "\(offer.displayPrice) a month"
        case .yearly: "\(offer.displayPrice) a year"
        }
    }
    public static func priceAccessibility(_ offer: SupportOffer) -> String {
        switch offer.plan {
        case .monthly: "Support monthly, \(offer.displayPrice) a month"
        case .yearly: "Support yearly, \(offer.displayPrice) a year"
        }
    }
    public static let purchasing = "Waiting for the App Store"
    public static let loadingPrices = "Loading prices"

    // Notes.
    public static let renewalTerms = "It renews automatically until you cancel. To stop the next payment, cancel at least a day before it renews."
    public static let offline = "You’re offline. Supporting needs a connection."

    // The link row.
    public static let terms = "Terms of use"
    public static let privacy = "Privacy policy"
    public static let restore = "Restore purchases"
    public static let restoring = "Restoring"
    public static let manage = "Manage your support"

    // The foot (web SettingsRows.jsx): never "Close", which is the scaffold's ×.
    public static let done = "Done"          // a supporter (SupportSheetModel.isSupporter)
    public static let notNow = "Not now"     // everyone else

    public static func planWord(_ plan: SupportPlan) -> String {
        switch plan {
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        }
    }

    // Readings (one line under the lede). `day` is YouSettings.longDay.
    public static func renews(_ plan: SupportPlan, on day: String) -> String {
        "\(planWord(plan)) through the App Store. It renews on \(day)."
    }
    public static func ends(_ plan: SupportPlan, on day: String) -> String {
        "\(planWord(plan)) through the App Store. It ends on \(day)."
    }
    public static func grace(until day: String) -> String {
        "The App Store couldn’t take the last payment. Your badge stays until \(day) while it tries again."
    }
    public static let billingRetry = "The App Store is still trying to take the payment. The badge comes back once it does."
    public static func ended(on day: String) -> String { "Your support ended on \(day)." }
    public static let endedNoDate = "Your support has ended."
    public static let refunded = "Your support was refunded, so the badge is off."
    public static let onTheWeb = "You support the app on the web. You can change it there."
    public static let onPatreon = "You support the app on Patreon. You can change it there."
    public static let alsoOnTheWeb = "You also support the app on the web. You can change that there."
    public static let otherAppleAccount = "You support the app through the App Store with another Apple Account."
    public static let linkedElsewhere = "This Apple Account already supports the app for another account you use here."
    public static let pending = "Waiting for approval. It goes through on its own once it’s approved."
    public static let cannotPay = "Purchases are turned off on this device."
    public static let unavailable = "Supporting through the App Store isn’t available here yet."
    public static let tokenFailed = "Supporting isn’t available right now. Try again later."

    // Toasts.
    public static let thankYouToast = "Thank you for supporting the app. Your badge shows once the payment is confirmed."
    public static let approvedToast = "You’re a supporter. Thank you."
    public static let nothingToRestore = "There’s no support to restore on this Apple Account."
    public static let restoreFailed = "Couldn’t restore. Try again."
    public static let networkFailed = "Couldn’t reach the App Store. Try again."
    public static let notInStorefront = "Supporting isn’t available in your country or region."
    public static let notAllowed = "Purchases are turned off on this device."
    public static let planUnavailable = "That plan isn’t available right now."
    public static let unverified = "The App Store couldn’t confirm the purchase. Try again later."
    public static let purchaseFailed = "Couldn’t start the purchase. Try again."
    public static let manageFailed = "Couldn’t open your subscriptions. Try again."
}
```

### 6.6 `SupporterService` and `AppConfig` (owner 03)

`SupporterInfo` gains `sources`, decoded leniently (an older backend sends
none):

```swift
import Foundation

/// 03's `SupporterInfo` (Services/SupporterService.swift), with the `sources`
/// field this spec adds. Decoded leniently (00 §6.4 pitfall 5): an older
/// backend sends no `sources`, which reads as `[source]` when active.
public struct SupporterInfo: Sendable, Equatable, Codable {
    public var active: Bool
    public var tier: String?
    public var source: String?
    /// Providers with an active entitlement now: "stripe", "apple", "patreon".
    public var sources: [String]

    public init(active: Bool, tier: String? = nil, source: String? = nil, sources: [String] = []) {
        self.active = active
        self.tier = tier
        self.source = source
        self.sources = sources
    }

    private enum CodingKeys: String, CodingKey { case active, tier, source, sources }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        active = try c.decodeIfPresent(Bool.self, forKey: .active) ?? false
        tier = try c.decodeIfPresent(String.self, forKey: .tier)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        if let s = try c.decodeIfPresent([String].self, forKey: .sources) {
            sources = s
        } else {
            sources = active ? [source ?? "stripe"] : []
        }
    }
}
```

`SupporterService` (03 §3.8) becomes:

```swift
public enum SupportVerifyAnswer: Sendable, Equatable {
    case supporter(SupporterInfo?)   // 200: the union after this purchase
    case otherAccount                // 409 other_account
    case rejected(String)            // 400 invalid, 422 not_ours / family_shared / not_purchased / no_transaction
    case unavailable                 // no backend or token, offline, 401, 405, 5xx, a body that isn't JSON: try later (§5.7)
}

public struct SupporterService: Sendable {
    public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?)
    public func fetchSupportInfo(token: String?) async -> SupportInfo                 // unchanged; supporter now has `sources`
    public func readSupporterSet(_ dids: [String?]) async -> Set<String>?             // unchanged
    /// POST /api/appstore/account-token (Bearer). Throws XRPCError{status} on any non-200.
    public func appAccountToken(token: String?) async throws -> String                // lower-cased UUID
    /// POST /api/appstore/verify (Bearer, JSON { signedTransaction, signedRenewalInfo? }).
    public func verifyAppStore(token: String?, signedTransaction: String, signedRenewalInfo: String?) async -> SupportVerifyAnswer
}
```

The backend as built sends `sources` always (§5.8), and lists them in
`apple`, `patreon`, `stripe` order; the lenient decode stays for an older
backend. The status also answers `appStoreConfigured` (S0.7). The app
doesn't read it: `SupportInfo` keeps `ok`, `supporter` and
`stripeConfigured` (03 §2.8.14, §3.8). A backend without the App Store
settings answers the token call 503 `not_configured`, so `token` is
`.failed` and the sheet reads `tokenFailed` with the plans disabled
(§8.3): one gate, the token, and no new input. Every failure §5.7 lists
maps as its table says: a verify answer of 401, 500 or 503 is
`.unavailable`, so the transaction stays unfinished (C-92).

Both new calls use `${TrackerBackendURL}/api/appstore/…` (no rewrite, like
Stripe's). `checkoutURL`, `portalURL`, `patreonURL`, `stripeEnabled` and
`Platform/SupportLinks.swift` are deleted from the port. `AppConfig` gains
`termsURL: URL` (default Apple's standard EULA,
`https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`) and
`privacyPolicyURL: URL?` from `TrackerTermsURL` / `TrackerPrivacyPolicyURL`
(§9.2); `patreonURL` goes.

### 6.7 `SupportModel` (owner 13 file, this spec's behaviour)

13 §12.7's model keeps its server rules (one read in flight, `RECENT_MS`
1.5 s, a read again 3 s after the first, a failed read keeps what this
account knew, another account's reading never shows, signing out clears
it) and gains:

```swift
@MainActor @Observable public final class SupportModel {
    public private(set) var server: SupportServerReading = .unknown   // 13's reading, typed
    public private(set) var store: AppStoreReading = .unknown
    public private(set) var offers: SupportOffersReading = .unavailable   // until AppStoreSupport.start()
    public private(set) var activity: SupportActivity = .idle
    public private(set) var token: SupportTokenReading = .unknown
    public private(set) var linkedElsewhere = false
    public private(set) var canMakePayments = true

    public func inputs(online: Bool, signedIn: Bool, backendConfigured: Bool) -> SupportInputs
    public var isSupporter: Bool                       // SupportSheetModel.isSupporter(inputs)

    // Set by the app's AppStoreSupport (§7):
    public func storeChanged(_ reading: AppStoreReading)
    public func offersChanged(_ reading: SupportOffersReading)
    public func activityChanged(_ activity: SupportActivity)
    public func canMakePaymentsChanged(_ value: Bool)

    // Network:
    public func loadToken() async                       // once per DID per session; .failed on error
    public func verify(_ s: AppStoreSubscription) async -> SupportVerifyOutcome
    public func signedOut()                              // clears every field above and every cached token

    // Accounts (P9.1, D-29; the rules below):
    public func accountChanged(to did: String)          // the active DID is now `did` (a switch, an account added, a carry-on)
    public func forgetToken(of did: String)             // `did` was signed out of or forgotten here: its cached token goes
}
public enum SupportVerifyOutcome: Sendable, Equatable { case verified, otherAccount, rejected, retryLater }
```

Rules:

- `server`: `.answered(info)` from a read the backend answered (`ok: true`);
  a failed read keeps this DID's earlier answer (13's rule); with none, it
  is `.failed` while **online** and `.unknown` while **offline**. So
  `.failed` means "the backend is down", which disables buying (§8.3), and
  someone who supports on the web is never offered a plan before their
  status arrives.
- `token`: `POST /api/appstore/account-token` when the sheet opens, before
  a purchase, and whenever `storeChanged` delivers a subscription that
  carries a token while `token` is `.unknown` (so You's head can tell this
  DID's subscription from another's without the sheet, §8.5); cached in
  memory per DID; `.failed` on any error (the sheet says so and disables
  buying).
- `verify(_:)`: posts `s.signedTransaction` and `s.signedRenewalInfo`.
  `.supporter(info)` → `server = .answered(info)`, `linkedElsewhere =
  false`, `.verified`. `.otherAccount` → `linkedElsewhere = true`,
  `.otherAccount`. `.rejected` → `.rejected`. `.unavailable` → starts 13's
  re-check at 3, 8 and 15 s (stopping once active, `recheckAfterCheckout`
  renamed `recheckAfterPurchase`) and returns `.retryLater`.
- An account change (a different DID signs in) clears `token`,
  `linkedElsewhere` and `server`, keeps `offers`, and the app calls
  `AppStoreSupport.refresh()` (the StoreKit reading is per Apple Account,
  not per DID, so it is read again but not cleared).

**Several accounts on one device** (P9.1, D-29). On the web a switch
reloads the page, which drops `useSupportInfo`'s shared reading. On iOS a
switch is an in-process store swap (03 §2.2a, 02 §3.10
`switchStores(to:)`, 11 C-197), so the model starts over itself, by
these rules (13 §1.3 and 02 §3.10 point here):

- **When.** The active DID changes when you switch (Welcome back or the
  Accounts sheet), when a sign-in adds an account, and when you sign out
  of the account you're in and another is still signed in here (03
  `logout` → `SignOutResult.next`). `SupportModel`'s row of 02's
  account-change hub (02 §3.10, C-129, row 7) carries both calls:
  at `arrived(did)`, once `switchStores(to:)` has bound the stores, it
  calls `support.accountChanged(to: did)` and then starts
  `appStore.refresh()` in a `Task`; at `leaving(did, why)` it calls
  `support.forgetToken(of: did)` for `.signedOut` and `.forgotten`, never
  for `.switched`. A sign-out with no next account is `signedOut()`, and
  a sign-in with nothing bound is the sign-in path, as before.
- **`accountChanged(to:)`** (a no-op for the DID already active): the
  account-change rule above (`server` and `token` `.unknown`,
  `linkedElsewhere` false), and also `activity` back to `.idle` and the
  3, 8 and 15 s re-checks stopped. Then 13's status read starts for the
  new DID, as at sign-in. `offers`, `store` and `canMakePayments` are
  kept (they belong to the storefront and the Apple Account, not the
  DID) and `refresh()` reads them again; when the subscription carries a
  token, `storeChanged` asks for the new DID's own (from this session's
  cache when it is there, else `POST /api/appstore/account-token`), so
  until it is known the subscription never counts for the new DID
  (`isMine`, C-89).
- **An answer belongs to the DID that asked.** A status read, a token or
  a verify that comes back after the change writes nothing into the
  model (13 §1.3: an answer for the account left is dropped). A verify
  still returns its outcome, so `AppStoreSupport` finishes the
  transaction by the backend's answer (C-92).
- **An Ask to Buy waiting** was bought with the token of the account
  left. Once approved, `Transaction.updates` delivers it while another
  account is active: it is posted under that account's session, answers
  409 and is finished (§3.7), and no approved toast shows (the activity
  was reset).
- **The token cache** is memory only, keyed by DID: a switch keeps the
  account left's, so switching back asks nothing; `forgetToken(of:)`
  drops one account's and `signedOut()` drops them all. Nothing of support is kept
  on disk per account, so the swap has nothing else to rebind: the
  container keeps its `support` and `appStore` instances (02 C-127),
  and `AppStoreSupport`'s listeners keep running.

### 6.8 Tests (`SupportSheetModelTests`, 16 cases, all passing on Linux)

```swift
import Foundation
import Testing
@testable import TrackerKit

private let renewal = Date(timeIntervalSince1970: 1_792_972_800)   // 2026-10-26T00:00:00Z
private let day: @Sendable (Date) -> String = { _ in "Monday 26 October" }
private let monthly = SupportOffer(plan: .monthly, displayPrice: "£2.99")
private let yearly = SupportOffer(plan: .yearly, displayPrice: "£24.99")
private let mine = "8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77"

private func sub(_ r: AppStoreSubscription.Renewal = .subscribed, renew: Bool = true, token: String? = mine,
         revoked: Bool = false, refunded: Bool = false) -> AppStoreReading {
    .subscription(AppStoreSubscription(
        plan: .monthly, originalTransactionID: "2000000123456789", renewal: r, willAutoRenew: renew,
        expiresAt: renewal, gracePeriodEndsAt: r == .inGracePeriod ? renewal : nil,
        revokedAt: revoked ? renewal : nil, refunded: refunded, appAccountToken: token,
        environment: "Production", signedTransaction: "eyJ.x.y"))
}

@Suite struct SupportSheetModelTests {
    @Test func offerWithPrices() {
        let s = SupportSheetModel.resolve(SupportInputs(store: .none, offers: .loaded([monthly, yearly]), token: .ready(mine)), day: day)
        #expect(s.state == .offer)
        #expect(s.description == SupportWords.pitch)
        #expect(s.actions == [.subscribe(monthly, primary: true), .subscribe(yearly, primary: false)])
        #expect(s.notes == [SupportWords.renewalTerms])
        #expect(s.showsLinks && !s.actionsDisabled && s.reading == nil)
        #expect(SupportWords.priceLabel(monthly) == "£2.99 a month")
        #expect(SupportWords.priceAccessibility(yearly) == "Support yearly, £24.99 a year")
    }

    @Test func waitsForTheBackendsAnswer() {
        let u = SupportSheetModel.resolve(SupportInputs(server: .unknown, store: .none, offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(u.state == .offer && u.actionsDisabled)
        let f = SupportSheetModel.resolve(SupportInputs(server: .failed, store: .none, offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(f.state == .tokenFailed && f.actionsDisabled)
        // Your own active subscription shows whatever the backend says.
        #expect(SupportSheetModel.resolve(SupportInputs(server: .failed, store: sub(), token: .ready(mine)), day: day).state == .active)
    }

    @Test func waitsForTheToken() {
        let s = SupportSheetModel.resolve(SupportInputs(store: .none, offers: .loaded([monthly]), token: .unknown), day: day)
        #expect(s.state == .offer && s.actionsDisabled)
        let f = SupportSheetModel.resolve(SupportInputs(store: .none, offers: .loaded([monthly]), token: .failed), day: day)
        #expect(f.state == .tokenFailed && f.actionsDisabled && f.reading == SupportWords.tokenFailed)
    }

    @Test func loadingAndOffline() {
        let l = SupportSheetModel.resolve(SupportInputs(store: .unknown, offers: .loading), day: day)
        #expect(l.state == .loading && l.actions == [.loadingPrices] && l.actionsDisabled)
        let o = SupportSheetModel.resolve(SupportInputs(online: false, store: .none, offers: .failed), day: day)
        #expect(o.state == .loading && o.notes == [SupportWords.renewalTerms, SupportWords.offline])
        let u = SupportSheetModel.resolve(SupportInputs(store: .none, offers: .failed), day: day)
        #expect(u.state == .tokenFailed && u.actions.isEmpty)
    }

    @Test func purchasingAndPending() {
        let p = SupportSheetModel.resolve(SupportInputs(store: .none, offers: .loaded([monthly, yearly]), activity: .purchasing(.yearly), token: .ready(mine)), day: day)
        #expect(p.state == .purchasing && p.busyPlan == .yearly && p.actionsDisabled)
        let a = SupportSheetModel.resolve(SupportInputs(store: .none, offers: .loaded([monthly]), activity: .pending, token: .ready(mine)), day: day)
        #expect(a.state == .pending && a.reading == SupportWords.pending && a.actions.isEmpty && a.showsLinks)
    }

    @Test func activeRenewingAndEnding() {
        let r = SupportSheetModel.resolve(SupportInputs(store: sub(), offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(r.state == .active && r.description == SupportWords.thanks)
        #expect(r.reading == "Monthly through the App Store. It renews on Monday 26 October.")
        #expect(r.actions == [.manage] && !r.showsLinks)
        let e = SupportSheetModel.resolve(SupportInputs(store: sub(renew: false), token: .ready(mine)), day: day)
        #expect(e.state == .ending && e.reading == "Monthly through the App Store. It ends on Monday 26 October.")
    }

    @Test func graceKeepsTheBadgeRetryDoesNot() {
        let g = SupportInputs(store: sub(.inGracePeriod), token: .ready(mine))
        #expect(SupportSheetModel.resolve(g, day: day).state == .grace)
        #expect(SupportSheetModel.isSupporter(g))
        let b = SupportInputs(store: sub(.inBillingRetry), token: .ready(mine))
        let s = SupportSheetModel.resolve(b, day: day)
        #expect(s.state == .billingRetry && s.description == SupportWords.didNotRenew && s.actions == [.manage])
        #expect(!SupportSheetModel.isSupporter(b))
    }

    @Test func expiredAndRefundedOfferAgain() {
        let x = SupportSheetModel.resolve(SupportInputs(store: sub(.expired), offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(x.state == .offer && x.reading == "Your support ended on Monday 26 October.")
        let r = SupportSheetModel.resolve(SupportInputs(store: sub(.revoked, revoked: true, refunded: true), offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(r.state == .offer && r.reading == SupportWords.refunded)
    }

    @Test func stripeAndPatreonAreReadOnly() {
        let web = SupporterInfo(active: true, tier: "monthly", source: "stripe", sources: ["stripe"])
        let w = SupportSheetModel.resolve(SupportInputs(server: .answered(web), store: .none, offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(w.state == .web && w.actions.isEmpty && w.reading == SupportWords.onTheWeb && w.description == SupportWords.thanks)
        let pat = SupporterInfo(active: true, source: "patreon", sources: ["patreon"])
        #expect(SupportSheetModel.resolve(SupportInputs(server: .answered(pat), store: .none), day: day).state == .patreon)
        let both = SupportSheetModel.resolve(SupportInputs(server: .answered(SupporterInfo(active: true, source: "apple", sources: ["apple", "stripe"])), store: sub(), token: .ready(mine)), day: day)
        #expect(both.state == .active && both.notes == [SupportWords.alsoOnTheWeb])
        let other = SupportSheetModel.resolve(SupportInputs(server: .answered(SupporterInfo(active: true, source: "apple", sources: ["apple"])), store: .none, offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(other.state == .otherAppleAccount && other.actions.isEmpty)
        // Before this device's StoreKit reading arrives, that Apple Account may be this one.
        let early = SupportSheetModel.resolve(SupportInputs(server: .answered(SupporterInfo(active: true, source: "apple", sources: ["apple"])), store: .unknown), day: day)
        #expect(early.state == .otherAppleAccount && early.reading == nil && early.description == SupportWords.thanks)
        // A web supporter whose old Apple subscription lapsed is still read-only.
        let lapsed = SupportSheetModel.resolve(SupportInputs(server: .answered(web), store: sub(.expired), offers: .loaded([monthly]), token: .ready(mine)), day: day)
        #expect(lapsed.state == .web)
    }

    @Test func linkedElsewhere() {
        let i = SupportInputs(store: sub(token: "00000000-0000-4000-8000-000000000000"), offers: .loaded([monthly]), token: .ready(mine))
        let s = SupportSheetModel.resolve(i, day: day)
        #expect(s.state == .linkedElsewhere && s.reading == SupportWords.linkedElsewhere && s.actions == [.manage])
        #expect(!SupportSheetModel.isSupporter(i))
        // No token on the transaction (bought before tokens): mine until verify says otherwise.
        #expect(SupportSheetModel.isSupporter(SupportInputs(store: sub(token: nil), token: .ready(mine))))
        #expect(SupportSheetModel.resolve(SupportInputs(store: sub(token: nil), token: .ready(mine), linkedElsewhere: true), day: day).state == .linkedElsewhere)
        // A token can't be ruled out as another DID's until this DID's token loads: no badge yet.
        #expect(!SupportSheetModel.isSupporter(SupportInputs(store: sub(), token: .unknown)))
        #expect(SupportSheetModel.isSupporter(SupportInputs(store: sub(token: nil), token: .unknown)))
    }

    @Test func cannotPayAndUnavailable() {
        let c = SupportSheetModel.resolve(SupportInputs(canMakePayments: false, store: .none, offers: .loaded([monthly])), day: day)
        #expect(c.state == .cannotPay && c.actions.isEmpty && !c.showsLinks)
        let u = SupportInputs(store: .none, offers: .unavailable)
        #expect(SupportSheetModel.resolve(u, day: day).state == .unavailable)
        #expect(!SupportSheetModel.rowShown(u))
        #expect(SupportSheetModel.rowShown(SupportInputs(store: .unknown, offers: .loading)))
    }

    @Test func rowAndHidden() {
        #expect(!SupportSheetModel.rowShown(SupportInputs(backendConfigured: false)))
        #expect(SupportSheetModel.resolve(SupportInputs(signedIn: false), day: day).state == .hidden)
        let s = SupportInputs(store: sub(), token: .ready(mine))
        #expect(SupportSheetModel.rowValue(s, supporterInHead: false) == "Supporter")
        #expect(SupportSheetModel.rowValue(s, supporterInHead: true) == "")
    }

    @Test func offlineDisablesManage() {
        let s = SupportSheetModel.resolve(SupportInputs(online: false, store: sub(), token: .ready(mine)), day: day)
        #expect(s.actionsDisabled && s.notes == [SupportWords.offline])
        let w = SupportSheetModel.resolve(SupportInputs(online: false, server: .answered(SupporterInfo(active: true, source: "stripe", sources: ["stripe"])), store: .none), day: day)
        #expect(w.notes.isEmpty)   // nothing to press: no offline line (web parity)
    }

    @Test func lenientSupporterInfo() throws {
        let old = try JSONDecoder().decode(SupporterInfo.self, from: Data(#"{"active":true,"tier":"monthly","source":"stripe"}"#.utf8))
        #expect(old.sources == ["stripe"])
        let new = try JSONDecoder().decode(SupporterInfo.self, from: Data(#"{"active":true,"tier":"yearly","source":"apple","sources":["apple","stripe"]}"#.utf8))
        #expect(new.sources == ["apple", "stripe"])
        let none = try JSONDecoder().decode(SupporterInfo.self, from: Data(#"{"active":false}"#.utf8))
        #expect(none.sources.isEmpty)
    }

    @Test func plans() {
        #expect(SupportPlans.plan(forProductID: "app.ethogram.supporter.yearly") == .yearly)
        #expect(SupportPlans.plan(forProductID: "app.ethogram.supporter") == nil)
        #expect(SupportPlans.productIDs.map { SupportPlans.plan(forProductID: $0) } == [.monthly, .yearly])
    }

    @Test func copyRules() {
        let all = [SupportWords.pitch, SupportWords.thanks, SupportWords.didNotRenew, SupportWords.renewalTerms, SupportWords.offline,
                   SupportWords.billingRetry, SupportWords.refunded, SupportWords.onTheWeb, SupportWords.onPatreon, SupportWords.alsoOnTheWeb,
                   SupportWords.otherAppleAccount, SupportWords.linkedElsewhere, SupportWords.pending, SupportWords.cannotPay,
                   SupportWords.unavailable, SupportWords.tokenFailed, SupportWords.thankYouToast, SupportWords.nothingToRestore,
                   SupportWords.restoreFailed, SupportWords.networkFailed, SupportWords.notInStorefront, SupportWords.planUnavailable,
                   SupportWords.unverified, SupportWords.purchaseFailed, SupportWords.manageFailed, SupportWords.endedNoDate,
                   SupportWords.renews(.yearly, on: "Monday 26 October"), SupportWords.grace(until: "Monday 26 October")]
        for s in all {
            #expect(!s.contains("!") && !s.contains("—") && !s.contains("–"), "\(s)")
            #expect(!s.lowercased().contains("encrypt") && !s.lowercased().contains("private"), "\(s)")
        }
    }
}
```

In the repo the suite pins `JSCalendar(Europe/London)` and `en_US` like every
suite (00 §4.6); these vectors pass a fixed `day` closure, so they don't
depend on either. `SocialServicesTests` gains the `SupporterService` cases of
§10.1.

---

## 7. App target: the StoreKit service

### 7.1 Files

| Path | Contents |
|---|---|
| `Tracker/Platform/Store/AppStoreSupport.swift` | `@MainActor @Observable final class AppStoreSupport` (§7.3) |
| `Tracker/Platform/Store/StoreKitMapping.swift` | `nonisolated enum StoreKitMapping` (§7.2) |
| `Tracker/Screens/Settings/SupportSheet.swift` (owner 13 file) | rewritten per §8 |
| `ios/Config/Tracker.storekit` | the local StoreKit configuration (§9.6) |
| `TrackerTests/Store/AppStoreSupportTests.swift` | StoreKit Testing (§10.3) |

`AppContainer` (00 §3.15) gains `let support: SupportModel` and `let
appStore: AppStoreSupport`; `AppContainer.live()` builds them and calls
`appStore.start()` (so `Transaction.updates` is listened to before launch
finishes, the same moment C-41 sets the notification delegate). Both go into
the environment in `AppRootView`. Its row of the account-change hub (02
§3.10, C-129) calls `support.forgetToken(of: did)` at `leaving` for
`.signedOut` and `.forgotten`, and `support.accountChanged(to:)` then
`appStore.refresh()` at `arrived` (§6.7); a switch keeps both
instances.

The code below has not been compiled (no StoreKit on Linux); every StoreKit
call matches a declaration in §2.1.

### 7.2 `Tracker/Platform/Store/StoreKitMapping.swift`

```swift
import StoreKit
import TrackerKit

nonisolated enum StoreKitMapping {
    /// The plan a product sells, only when it is the auto-renewable period the plan promises.
    static func offer(_ product: Product) -> SupportOffer? {
        guard let plan = SupportPlans.plan(forProductID: product.id),
              product.type == .autoRenewable,
              let period = product.subscription?.subscriptionPeriod,
              period == (plan == .monthly ? Product.SubscriptionPeriod.monthly : .yearly)
        else { return nil }
        return SupportOffer(plan: plan, displayPrice: product.displayPrice)
    }

    /// The group's reading: this Apple Account's own subscription, preferring
    /// one that entitles, else the one that expired last.
    static func reading(_ statuses: [Product.SubscriptionInfo.Status]) -> AppStoreReading {
        let mine = statuses.compactMap(subscription)
        if let live = mine.first(where: \.entitles) { return .subscription(live) }
        guard let last = mine.max(by: { ($0.expiresAt ?? .distantPast) < ($1.expiresAt ?? .distantPast) }) else { return .none }
        return .subscription(last)
    }

    static func subscription(_ status: Product.SubscriptionInfo.Status) -> AppStoreSubscription? {
        guard case .verified(let tx) = status.transaction,
              tx.ownershipType == .purchased,
              let plan = SupportPlans.plan(forProductID: tx.productID)
        else { return nil }
        var info: Product.SubscriptionInfo.RenewalInfo?
        if case .verified(let r) = status.renewalInfo { info = r }
        let renewal: AppStoreSubscription.Renewal = switch status.state {
        case .subscribed: .subscribed
        case .inGracePeriod: .inGracePeriod
        case .inBillingRetryPeriod: .inBillingRetry
        case .revoked: .revoked
        default: .expired
        }
        return AppStoreSubscription(
            plan: plan,
            originalTransactionID: String(tx.originalID),
            renewal: renewal,
            willAutoRenew: info?.willAutoRenew ?? false,
            expiresAt: tx.expirationDate,
            gracePeriodEndsAt: info?.gracePeriodExpirationDate,
            revokedAt: tx.revocationDate,
            refunded: tx.revocationDate != nil && tx.revocationType != .familyRevocation,
            appAccountToken: tx.appAccountToken?.uuidString.lowercased(),
            environment: environmentName(tx.environment),
            signedTransaction: status.transaction.jwsRepresentation,
            signedRenewalInfo: status.renewalInfo.jwsRepresentation)
    }

    static func environmentName(_ e: AppStore.Environment) -> String {
        e == .xcode ? "Xcode" : e == .sandbox ? "Sandbox" : "Production"
    }

    /// The toast for a purchase that threw; nil when the person cancelled (say nothing).
    static func words(for error: any Error) -> String? {
        if let e = error as? StoreKitError {
            switch e {
            case .userCancelled: return nil
            case .networkError: return SupportWords.networkFailed
            case .notAvailableInStorefront: return SupportWords.notInStorefront
            default: return SupportWords.purchaseFailed
            }
        }
        if let e = error as? Product.PurchaseError {
            switch e {
            case .purchaseNotAllowed: return SupportWords.notAllowed
            case .productUnavailable: return SupportWords.planUnavailable
            default: return SupportWords.purchaseFailed
            }
        }
        return SupportWords.purchaseFailed
    }
}
```

### 7.3 `Tracker/Platform/Store/AppStoreSupport.swift`

```swift
import StoreKit
import TrackerKit

/// The app's one StoreKit owner. Started from AppContainer.live() so that
/// Transaction.updates is listened to "as soon as your app launches" (Apple).
@MainActor @Observable
final class AppStoreSupport {
    private(set) var groupID: String?
    private let model: SupportModel
    private let toasts: ToastCenter
    @ObservationIgnored private var products: [SupportPlan: Product] = [:]
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []

    init(model: SupportModel, toasts: ToastCenter) {
        self.model = model
        self.toasts = toasts
    }

    func start() {
        guard listeners.isEmpty else { return }
        model.offersChanged(.loading)                 // the row may show from now on (§8.1)
        listeners.append(Task { [weak self] in
            for await result in Transaction.updates { await self?.handle(result, origin: .updates) }
        })
        listeners.append(Task { [weak self] in
            for await _ in Storefront.updates { await self?.loadOffers(force: true) }
        })
        Task { await refresh() }
    }

    /// Launch, every foreground (C-41's scenePhase hook), the sheet opening, a new DID.
    func refresh() async {
        model.canMakePaymentsChanged(AppStore.canMakePayments)
        await loadOffers(force: false)
        await readStatus()
    }

    func loadOffers(force: Bool) async {
        if case .loaded = model.offers, !force { return }
        if case .loaded = model.offers {} else { model.offersChanged(.loading) }
        do {
            let found = try await Product.products(for: SupportPlans.productIDs)
            var offers: [SupportOffer] = []
            var byPlan: [SupportPlan: Product] = [:]
            for id in SupportPlans.productIDs {
                guard let product = found.first(where: { $0.id == id }),
                      let offer = StoreKitMapping.offer(product) else { continue }
                byPlan[offer.plan] = product
                offers.append(offer)
            }
            products = byPlan
            groupID = found.first?.subscription?.subscriptionGroupID
            model.offersChanged(offers.isEmpty ? .unavailable : .loaded(offers))
        } catch {
            model.offersChanged(.failed)
        }
    }

    func readStatus() async {
        if let groupID {
            if let statuses = try? await Product.SubscriptionInfo.status(for: groupID) {
                model.storeChanged(StoreKitMapping.reading(statuses))
            }   // a throw keeps what was known
            return
        }
        // No products yet (offline at launch): current entitlements still find a subscriber.
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result, SupportPlans.plan(forProductID: tx.productID) != nil,
                  let status = await tx.subscriptionStatus else { continue }
            model.storeChanged(StoreKitMapping.reading([status]))
            return
        }
    }

    func purchase(_ plan: SupportPlan, using purchase: PurchaseAction) async {
        guard let product = products[plan] else {
            toasts.push(SupportWords.planUnavailable, .error)
            return
        }
        guard case .ready(let token) = model.token, let uuid = UUID(uuidString: token) else { return }
        model.activityChanged(.purchasing(plan))
        do {
            let result = try await purchase(product, options: [.appAccountToken(uuid)])
            switch result {
            case .success(let verification):
                model.activityChanged(.idle)
                await handle(verification, origin: .purchase)
            case .pending:
                model.activityChanged(.pending)      // Ask to Buy: Transaction.updates delivers it later
            case .userCancelled:
                model.activityChanged(.idle)         // say nothing: the person closed Apple's sheet
            @unknown default:
                model.activityChanged(.idle)
            }
        } catch {
            model.activityChanged(.idle)
            if let words = StoreKitMapping.words(for: error) { toasts.push(words, .error) }
        }
    }

    func restore() async {
        model.activityChanged(.restoring)
        defer { model.activityChanged(.idle) }
        do {
            try await AppStore.sync()
        } catch {
            if let e = error as? StoreKitError, case .userCancelled = e { return }
            toasts.push(SupportWords.restoreFailed, .error)
            return
        }
        await readStatus()
        if case .subscription(let s) = model.store, s.entitles || s.renewal == .inBillingRetry {
            _ = await model.verify(s)
        } else {
            toasts.push(SupportWords.nothingToRestore, .info)
        }
    }

    private enum Origin { case purchase, updates }

    private func handle(_ result: VerificationResult<Transaction>, origin: Origin) async {
        guard case .verified(let tx) = result else {
            if origin == .purchase { toasts.push(SupportWords.unverified, .error) }
            return                                    // unfinished: offered again at the next launch
        }
        guard SupportPlans.plan(forProductID: tx.productID) != nil else {
            await tx.finish()
            return
        }
        let wasPending = model.activity == .pending
        await readStatus()                            // the sheet and You's badge change at once
        if tx.environment == .xcode {
            await tx.finish()                         // StoreKit Testing: no server can verify it
        } else if case .subscription(let s) = model.store, s.originalTransactionID == String(tx.originalID) {
            switch await model.verify(s) {
            case .verified, .otherAccount, .rejected: await tx.finish()
            case .retryLater: break                   // unfinished: Transaction.updates hands it back at launch
            }
        } else {
            await tx.finish()                         // an older transaction of a subscription read since
        }
        if origin == .purchase {
            toasts.push(SupportWords.thankYouToast, .info, ttl: .milliseconds(6000))
        } else if wasPending, model.isSupporter {
            model.activityChanged(.idle)
            toasts.push(SupportWords.approvedToast, .info)
        }
    }
}
```

### 7.4 When it runs

| Moment | Calls |
|---|---|
| Launch (`AppContainer.live()`) | `start()`: both listeners, then `refresh()` |
| Foreground (C-41 `scenePhase`, same 30 s floor as the resync) | `refresh()` |
| The network comes back (as built) | `refresh()` |
| `Product.SubscriptionInfo.Status.updates` (a third listener, as built) | the plan turned off, ended or refunded shows while the app is open |
| The Support sheet opens | `refresh()`, `model.loadToken()`, `model` status read (13) |
| `manageSubscriptionsSheet` closes | `refresh()` |
| The active DID changes with an account bound (a switch, an account added at sign-in, a sign-out that carries on): the hub's `arrived` | `model.accountChanged(to:)` (§6.7), then `refresh()` |
| Signed out of, or forgot, an account here: the hub's `leaving` (`.signedOut`, `.forgotten`) | `model.forgetToken(of: did)` (its cached token) |
| Sign-out with no account left here | `model.signedOut()`; listeners keep running (a later purchase on this Apple Account finishes once someone signs in) |

The background refresh task (C-41) does nothing StoreKit-related.

### 7.5 Purchase, verify, finish

| Outcome | The app | Finished? |
|---|---|---|
| `.success(.verified)`, backend 200 | the sheet shows `active`; thank-you toast | yes |
| `.success(.verified)`, backend 409 `other_account` | `linkedElsewhere` state | yes (it is delivered: it belongs to another account here) |
| `.success(.verified)`, backend 400/422 with one of its codes | nothing more (logged) | yes |
| `.success(.verified)`, backend unreachable | local state shows `active`; re-checks at 3, 8, 15 s | **no**: `Transaction.updates` hands it back at the next launch, and the notification may light the badge first |
| `.success(.unverified)` | error toast `unverified` | no |
| `.pending` | `pending` state until `Transaction.updates` delivers it (then the approved toast) | — |
| `.userCancelled` | nothing | — |
| throws | the toast from `StoreKitMapping.words(for:)` | — |
| `environment == .xcode` | local state only | yes, without posting |

As built (2026-12-25): a transaction is finished once the server has answered
about it, or about a later one of the same subscription, never because an
older one was handed over. Only `success: true` or a code the endpoint names is
an answer: a 200 or a 400 with neither (a proxy's page) counts as
unreachable. The thank-you shows as soon as StoreKit has verified the
purchase. Restore purchases while Ask to Buy waits goes back to waiting when it
finds nothing, fails or is cancelled.

---

## 8. The Support row and sheet (13 §11.2's `support` row and §12.7, on iOS)

### 8.1 The row

`Support the app` in the `Support` group, value `Supporter` (not on You).
Shown when `SupportSheetModel.rowShown(inputs)`: signed in with a backend,
and you are a supporter, this Apple Account has any subscription in the
group, or prices are loading, loaded or failed to load (anything but
`.unavailable`; optimistic, like the web's `stripeConfigured == null`).
Hidden when the App Store sells neither plan here and you don't support.

### 8.2 The sheet

10's `SheetScaffold`, as every Settings sheet (13 §12), title `Support the app`, description per §8.3, foot
`Done` (`SupportWords.done`) when `SupportModel.isSupporter`, else `Not now` (`SupportWords.notNow`)
(secondary, full width). Never `Close`: the scaffold's × is already named that (10), and the web
dropped its `Close` foot for the same reason (`SettingsRows.jsx`, `support.isSupporter ? 'Done' :
'Not now'`). Body, in order:

1. The **reading** (15/500 `dim`), when the state has one.
2. The **actions**: plan buttons side by side, the first primary (ink), the
   second secondary, each labelled with its price (`£2.99 a month`); at
   accessibility text sizes they stack (`ViewThatFits`). `Manage your
   support` is one secondary sm button. While prices load, two
   `SkeletonBlock`s (10) the size of the plan buttons, one accessibility
   element `Loading prices`.
3. The **notes** (13/500 `dim`): the renewal sentence under the plans, and
   the offline line.
4. The **link row** under the notes when `showsLinks`: `Terms of use` ·
   `Privacy policy` · `Restore purchases` (`text`-variant `sm` buttons of
   10's `ConceptButtonStyle`, 44 pt high, wrapping). Terms and Privacy
   open 11's in-app Safari sheet over this one (`openLegal(.terms)`,
   `openLegal(.privacy)`; C-194, as the landing and Settings do;
   was `openURL`); a missing
   privacy URL fails the Release build (§9.2), so the row never has a dead
   link (a Debug build without one leaves `Privacy policy` out, as 11
   does). Restore is busy `Restoring` while `restoring`.

`.manageSubscriptionsSheet(isPresented: $managing, subscriptionGroupID:
appStore.groupID ?? "")` on the sheet's content; `Manage your support` sets
`managing` only once `groupID` is known (otherwise
`.manageSubscriptionsSheet(isPresented:)`). Presenting it over our own sheet
is **[unverified]** on iOS 27; if it doesn't present, close ours first and
present from Settings.

### 8.3 Every state (exact copy; `{date}` is `YouSettings.longDay(date, now, locale)`)

| State | When | Description | Reading | Actions | Notes |
|---|---|---|---|---|---|
| `hidden` | no backend, or signed out | | | | (row hidden) |
| `loading` | prices loading, or failed while offline | pitch | (a former reading if any) | two skeletons, disabled | renewal sentence (+ offline line) |
| `offer` | prices loaded; backend answered; token ready | pitch | none, or `Your support ended on {date}.` / `Your support has ended.` / `Your support was refunded, so the badge is off.` | `{price} a month` (primary), `{price} a year` | renewal sentence |
| (waiting) | as `offer`, token, status or the App Store's own reading not back yet | pitch | as `offer` | plans disabled | renewal sentence |
| `purchasing` | Apple's sheet is up | pitch | as `offer` | the tapped plan busy `Waiting for the App Store`; all disabled | renewal sentence |
| `pending` | Ask to Buy | pitch | `Waiting for approval. It goes through on its own once it’s approved.` | none | (link row) |
| `tokenFailed` | prices failed online, or token or status failed | pitch | `Supporting isn’t available right now. Try again later.` | plans disabled (when prices loaded) | renewal sentence (when prices loaded) |
| `unavailable` | the App Store sells neither plan here | pitch | `Supporting through the App Store isn’t available here yet.` | none | none (no link row) |
| `cannotPay` | `AppStore.canMakePayments` false | pitch | `Purchases are turned off on this device.` | none | none |
| `active` | subscribed, renews | `You’re a supporter. Thank you.` | `Monthly through the App Store. It renews on {date}.` | `Manage your support` | `You also support the app on the web. You can change that there.` when Stripe is active too |
| `ending` | subscribed, auto-renew off | `You’re a supporter. Thank you.` | `Yearly through the App Store. It ends on {date}.` | `Manage your support` | as `active` |
| `grace` | in Billing Grace Period | `You’re a supporter. Thank you.` | `The App Store couldn’t take the last payment. Your badge stays until {date} while it tries again.` | `Manage your support` | as `active` |
| `billingRetry` | billing retry, after or without grace | `Your support didn’t renew.` | `The App Store is still trying to take the payment. The badge comes back once it does.` | `Manage your support` | |
| `linkedElsewhere` | this Apple Account's subscription carries another DID's token, or verify said so | pitch (or thanks when this DID supports another way) | `This Apple Account already supports the app for another account you use here.` | `Manage your support` | |
| `web` | the backend says Stripe (no local subscription) | `You’re a supporter. Thank you.` | `You support the app on the web. You can change it there.` | none | |
| `web`, without paying | the backend says `anisota` or `grant` and nothing paid for (00 C-322) | `Everything a supporter has comes with your Anisota membership. Thank you.` or `You’ve been given everything a supporter has.` | none | none | |
| `patreon` | the backend says Patreon | `You’re a supporter. Thank you.` | `You support the app on Patreon. You can change it there.` | none | |
| `otherAppleAccount` | the backend says Apple, this device sees none (never while this account's own subscription is held here, ended) | `You’re a supporter. Thank you.` | `You support the app through the App Store with another Apple Account.` (none until this device's StoreKit reading arrives) | none | |

Pitch = `Support pays for running the app, and a supporter badge shows beside
your name.`, or with limits set `Support pays for running the app. You can keep
as many active trackers and custom boards as you like, and a supporter badge
shows beside your name.` (web, verbatim; `LimitsWords.pitch`). To someone who
isn't a supporter the sheet then says what there is without it, over the
reading: `Without it you can keep 10 active trackers and 2 custom boards.`, or
for 30 days after support ended `Your support has ended. From 26 October you can
keep 10 active trackers and 2 custom boards, and the rest will be read only.`, in
place of `Your support ended on …` (`LimitsWords.without`; 00 C-304). Renewal
sentence = `It renews automatically until you cancel. To stop the next
payment, cancel at least a day before it renews.` Offline line = `You’re
offline. Supporting needs a connection.` (web, verbatim), shown, with every
action disabled, whenever the state has an action or the link row (never on
a state with nothing to press, as the web).

Since 2027-01-01 the web's sheet no longer prints the pitch or the `Without
it` sentence: it opens on `Ethogram is paid for by the people who use it,
not by ads or by selling your data.`, shows what is free and what support
gives as a card, and puts Stripe's price on a button for each plan in the
sheet's foot (two buttons since the web's P18.9, the same day; web D-47,
`src/utils/supportPitch.js`). `limits.js#supportWords` and
`withoutSupportWords` still answer the sentences quoted above, so the
fixture holds and the app's sheet says what it said (00's I-146).

Copy check (§6.8 `copyRules`): sentence case, no exclamation marks, no em or
en dashes, "private" and "encrypted" never appear (no space is involved),
one privacy fact per screen (the badge's visibility is the pitch's "shows
beside your name"; no extra sentence), and one fact, one place: the price
is on the button only, the renewal date in the reading only.

### 8.4 Toasts

| When | Text | Kind, time |
|---|---|---|
| A purchase succeeded | `Thank you for supporting the app. Your badge shows once the payment is confirmed.` (web) | info, 6 s |
| Ask to Buy approved later | `You’re a supporter. Thank you.` | info, 3.5 s |
| Unverified purchase | `The App Store couldn’t confirm the purchase. Try again later.` | error |
| Network | `Couldn’t reach the App Store. Try again.` | error |
| Not in this storefront | `Supporting isn’t available in your country or region.` | error |
| Purchases not allowed | `Purchases are turned off on this device.` | error |
| Product unavailable | `That plan isn’t available right now.` | error |
| Any other purchase error | `Couldn’t start the purchase. Try again.` | error |
| Restore found nothing | `There’s no support to restore on this Apple Account.` | info |
| Restore failed | `Couldn’t restore. Try again.` | error |
| Manage sheet failed | `Couldn’t open your subscriptions. Try again.` | error |

The web's `Checkout cancelled. Nothing was charged.` has no iOS counterpart
(Apple's sheet closing already says it), nor does `Sign in first to become a
supporter.` (the sheet exists only signed in).

### 8.5 The badge elsewhere

You's head wears `SupporterBadge` when `SupportModel.isSupporter` (the
backend's union, or this device's own entitling subscription for this DID:
one carrying this DID's token or none, never one whose token can't be
checked yet, §6.4 `isMine`) or the public view says so (13 §13, unchanged),
so a purchase shows at once on You even before the backend answers, and an
App Reviewer on Sandbox sees it. The token loads as soon as StoreKit reports
a subscription that carries one (§6.7). Every other surface (cards,
replies, leaderboard, profiles) reads the
public view through `SocialCaches.supporters` (13, 5 min TTL) unchanged; a
new supporter's badge reaches other people within that TTL.

### 8.6 Accessibility

- The sheet's title is a header; description, reading and notes are static
  text in that order; the plan buttons follow.
- A plan button's label is `Support monthly, £2.99 a month`
  (`SupportWords.priceAccessibility`), with the price as an input label for
  Voice Control (`accessibilityInputLabels`; I-128); busy, its value is `Waiting for the
  App Store`; disabled buttons say so (system).
- Skeletons are one element, `Loading prices`, `.updatesFrequently`.
- `Terms of use` and `Privacy policy` carry the link trait; `Restore
  purchases` is a button; all 44 pt.
- When a state changes while the sheet is open (purchase done, Ask to Buy
  approved, restore found a subscription), post an announcement of the new
  description (`AccessibilityNotification.Announcement`).
- Initial focus: the first enabled action, else the sheet (web
  `initialFocus` rule).
- The foot button is `Done` or `Not now` (§8.2), so VoiceOver never meets
  two buttons named `Close` in one sheet.
- The badge's own reading is 13 §10.4's: the word `Supporter`, read after
  the name it sits beside (`Mira Okafor · Supporter`, web
  `SupporterBadge.jsx`).
- Dynamic Type: no caps; the plan buttons stack at accessibility sizes; the
  link row wraps.
- Contrast: Concept D tokens only (10); the badge stays ink.

### 8.7 DEBUG states for screenshots

A DEBUG launch argument `-support-state <name>` (any `SupportSheetState`
raw value, plus `waiting`) makes `SupportModel.inputs` return a fixed
`SupportInputs` for that state with fixture prices `£2.99` / `£24.99` and
`{date}` = the fixture's now + 6 days, so F7.2 can shoot every row of §8.3
in both themes and sizes (the iOS counterpart of a `--variant` in
`scripts/preview/shoot.mjs`).

---

## 9. App Store Connect and configuration

### 9.1 App Store Connect (F7.4; owner or an Admin)

1. **Business:** the Paid Apps agreement active (Agreements, Tax, and
   Banking). In-App Purchase does not work without it.
2. **App record** for `app.ethogram`; note its **Apple ID** (App
   Information) for `APPSTORE_APP_APPLE_ID`.
3. **App Information:** Privacy Policy URL (required for every app); License
   Agreement: Apple's standard EULA unless I-48 says otherwise; put the Terms
   of use link in the app description too (Apple: "your app and App Store
   metadata must include links to your Terms of Use and Privacy Policy").
4. **Monetization → Subscriptions:** create the group `Supporter`; add the
   group localization (English: display name `Supporter`).
5. **Create both subscriptions** (§3.1): reference name, product id,
   duration, price, availability (all storefronts), Family Sharing off,
   English localization (display name, description), review screenshot
   (§3.4) and review notes. Put both at **level 1**.
6. **Billing Grace Period:** on, 16 days, all renewals.
7. **App Store Server Notifications** (App Information): Production Server
   URL and Sandbox Server URL both
   `https://<backend-domain>/api/appstore/notifications`, **Version 2**.
   Firewalls: Apple posts from `17.0.0.0/8`; TLS 1.2+.
8. **In-App Purchase key** (Users and Access → Integrations → In-App
   Purchase; Admin): generate, download the `.p8` once, note key id and
   issuer id → `APPSTORE_*` (optional, §5.2).
9. **Sandbox testers** (Users and Access → Sandbox), one per test case of
   §10.4.
10. **First submission:** the first subscription group and its subscriptions
    must be submitted **with a new app version**; add both products to the
    same review submission (WWDC26 210's unified submission). Plan B's
    product (§3.4) is created but not submitted.
11. **App Privacy:** §9.5.

### 9.2 xcconfig and Info.plist

`Config/Base.xcconfig` (00 §1.4) adds, and drops `TRACKER_PATREON_URL`:

```
TRACKER_TERMS_URL = https:/$()/www.apple.com/legal/internet-services/itunes/dev/stdeula/
TRACKER_PRIVACY_POLICY_URL =
```

`project.yml` `targets.Tracker.info.properties` (00 §1.3 edit 4) adds
`TrackerTermsURL: $(TRACKER_TERMS_URL)` and
`TrackerPrivacyPolicyURL: $(TRACKER_PRIVACY_POLICY_URL)`, and drops
`TrackerPatreonURL`. 00 §1.3 edit 8 gains a second Release check:

```yaml
    - name: Check privacy policy
      basedOnDependencyAnalysis: false
      script: '[ "$CONFIGURATION" != Release ] || [ -n "$TRACKER_PRIVACY_POLICY_URL" ] || { echo "error: TRACKER_PRIVACY_POLICY_URL is empty"; exit 1; }'
```

No product ids, group id or price in config: product ids are constants,
the group id is read from the loaded products, prices come from StoreKit.

### 9.3 `project.yml` (edits to 23 §4.3, after 00 §1.3)

```yaml
fileGroups:
  - Config/Tracker.storekit          # in the navigator, in no target
schemes:
  Tracker:
    run:
      config: Debug
      storeKitConfiguration: Config/Tracker.storekit
```

XcodeGen 2.46's `SchemeGenerator` writes this as the launch action's
`StoreKitConfigurationFileReference` with `options.schemePathPrefix`
(default `../../`, right for this non-workspace project) prepended (read in
its source). First-Mac-build check: the Tracker scheme's Run → Options shows
`Tracker.storekit` selected **[unverified]**.

### 9.4 Entitlements and capabilities

**None to add.** In-App Purchase has no entitlement key on iOS: the
capability is on by default for an explicit App ID (Apple DTS on the
developer forums; Apple's entitlements reference lists no IAP key, only the
unrelated `com.apple.developer.in-app-payments` for Apple Pay merchant ids
and the `storekit.external-*` entitlements this app doesn't use).
`Tracker.entitlements` is unchanged, and 00 §2's rule stands: never use
Xcode's Signing & Capabilities editor. If a provisioning error names a
`storekit` or `in-app-purchase` entitlement, don't add a key: check the App
ID is explicit (`app.ethogram`). No App Group, widget or intent change:
nothing outside the app reads support state, whichever account is active
(P9.1 changes nothing here: support keeps nothing in the App Group).

### 9.5 Privacy

- **`PrivacyInfo.xcprivacy` (app):** `NSPrivacyCollectedDataTypes` gains
  `NSPrivacyCollectedDataTypePurchaseHistory`, linked to the user (true),
  tracking (false), purposes `NSPrivacyCollectedDataTypePurposeAppFunctionality`
  (the backend keeps each subscription's original transaction id, plan,
  state and expiry against the DID). The widget's manifest is unchanged.
- **App Privacy label:** Purchases → Purchase History: collected, linked to
  identity, App Functionality, not tracking.
- **The label's other rows** are 25 §10.4's; the App Privacy answers
  (§9.1 item 11) and the app's manifest are this section's row and those
  together. One of them is **Search History**, for 14's book and film
  search: collected, **not linked** to identity (the words go from the
  device to Bookhive's or Wikidata's search with no account, 14 §0 item
  7), App Functionality, not tracking; in the manifest,
  `NSPrivacyCollectedDataTypeSearchHistory` with
  `NSPrivacyCollectedDataTypeLinked` false. It is I-12's third item,
  declared, not linked, in the manifest as built (its default; 25 §10.4, 00
  C-80), the owner's confirmation still to come (25 §12). The policy's *Bookhive and Wikidata* line (below) says the
  same to people.
- **Data kept:** only what §5.3's columns list. The backend never stores a
  JWS, price, currency or storefront, though the transaction carries them.
- **Public:** only `did` and `status`, and only for a DID that supports
  now (027 as built: one who stopped, was refunded or only bought in
  Sandbox is absent); that someone supports is public by design (the
  badge), how and how much is not.
- **Privacy policy** (owner, I-48) must say: supporting through the App
  Store sends the purchase's identifiers to the app's server to show the
  badge; the badge is public; Apple handles payment. S0.7 wrote these into
  the web's `src/constants/legal.js` (`POLICY_DATE` `December 17, 2026`:
  S0.7 moved it from December 14 with the Supporters lines, `2ac5180`
  set December 16 for P9.1's accounts paragraph, and the branch moved it
  to December 17 over both), pending
  the owner's review (I-48): the privacy policy's Supporters
  paragraph (the App Store's transaction ID and whether it was a test
  purchase; since PR #174's review: "For the App Store, the iOS app asks
  us for a random ID for your account (when you open its support options,
  or when it finds an App Store subscription on your device), so we can
  match Apple’s updates to your account, and we keep a log of those
  updates"), `Apple’s App Store` under the services, the Apple Account's
  subscription settings under your choices, the supporter records kept
  after support ends with the log; and the terms' Supporting and Refunds
  paragraphs (`ask Apple for a refund there`). PR #174's review also gave
  the random ID its own retention line ("we keep it until you ask us to
  delete it, whether or not you went on to support {app}, because a
  purchase made with it later must still find your account"), let you ask
  to delete it, named it in the short version ("in the iOS app, a random
  ID that links App Store purchases to your account") and added Patreon
  (the Supporters paragraph's member ID, the services, your choices, the
  terms); `POLICY_DATE` stays December 17, 2026. #174's merge
  (`3ecea517`) brought these lines to main, and #176 (`7ad3c23`, Books
  and Films, D-31) added two items and changed one paragraph, with
  `POLICY_DATE` still `December 17, 2026`: under *What you save in your
  account*, "**Books and films:** a Books tracker saves the books you add
  as Bookhive records, and a Films tracker saves the films you log, your
  stars and reviews as Popfeed records, in your account, where those apps
  read them. They’re public whatever the tracker’s own setting, and
  deleting the tracker leaves them there: remove a book or a film in {app}
  or in those apps."; under *Services we rely on*, "**Bookhive and
  Wikidata:** when you look for a book or a film, the words you type go to
  Bookhive’s or Wikidata’s search, and a book’s cover is loaded from where
  Bookhive keeps it (such as Goodreads’ image servers), which means they
  can see your IP address when it does."; and the terms' *Other services*
  reads "{app} works with services we don’t run, such as your account
  host, Bluesky, Bookhive and Popfeed. We aren’t responsible for them, and
  their own terms apply." None of it touches the supporter lines. The
  page is the web's `/privacy`, the URL I-48's default names once it is
  deployed.

### 9.6 The StoreKit configuration file (`ios/Config/Tracker.storekit`)

Made in Xcode (File → New → File → StoreKit Configuration File, **not**
synced with App Store Connect, so tests can edit it), committed. Contents:
one subscription group `Supporter` with the two products of §3.1 (ids,
1 month / 1 year, level 1, English display name and description, prices
`2.99` and `24.99` in the GBP storefront), Family Sharing off, Billing Grace
Period on (the editor's subscription options **[unverified menu path]**;
tests set `billingGracePeriodIsEnabled` themselves). Storefront `GBR`, locale
`en_GB` for the shots in §8.7 and the vectors in §10.3. It lives in
`Config/` (outside every synchronized folder, so it is never bundled); tests
open it by path (§10.3).

### 9.7 Sandbox and TestFlight

TestFlight builds use the sandbox environment, so their purchases are
`Sandbox` (no public badge unless the backend sets
`APPSTORE_SANDBOX_BADGES=true`, which only a backend with its own Supabase
project may, §5.2). Sandbox subscriptions renew on an
accelerated schedule; on device, Settings → Developer → Sandbox Apple
Account changes the renewal rate and lets you cancel **[unverified on iOS
27]**. Ask to Buy: `purchase(product, options: [.appAccountToken(uuid),
.simulatesAskToBuyInSandbox(true)])` in a DEBUG-only path.

---

## 10. Tests and vectors

### 10.1 TrackerKit (Linux and Mac)

- `SupportSheetModelTests` (§6.8): 16 cases, passing on Swift 6.4.1 Linux.
- `SocialServicesTests` gains, against `MockTransport`:
  - `appAccountToken`: 200 `{success:true, appAccountToken:"8F6C…"}` →
    `"8f6c…"`; 401 → throws `XRPCError(status: 401)`; 503 → throws; no
    token → throws without a request.
  - `verifyAppStore`: 200 `{success:true, supporter:{active:true, tier:"monthly", source:"apple", sources:["apple"]}}` →
    `.supporter(…sources ["apple"])`; 409 `{code:"other_account"}` →
    `.otherAccount`; 422 `{code:"family_shared"}` → `.rejected("family_shared")`;
    400 → `.rejected("invalid")`; 401, 500, 503, a thrown fetch, non-JSON →
    `.unavailable`; the body is exactly `{"signedTransaction":…,"signedRenewalInfo":…}`
    (the key omitted when nil) with `Authorization: Bearer …`.
  - `fetchSupportInfo` with and without `sources` (§6.6's lenient decode).
- `SupportModelTests` (new, `Tests/TrackerKitTests/Store/`; 13 declares no
  `SupportModel` suite): a failed status read with no earlier answer
  online → `.failed`, offline → `.unknown`, after an answer → keeps it
  (online or not); `verify` 409 sets `linkedElsewhere`; `.unavailable`
  schedules the 3/8/15 s re-checks (with `FixedStoreClock`); a DID change
  clears `token`, `linkedElsewhere`, `server`; `storeChanged` with a
  subscription carrying a token and `token == .unknown` requests the
  token once (one `MockTransport` request). P9.1 (§6.7):
  `accountChanged(to: B)` with A's token ready, `activity == .pending` and
  re-checks scheduled → `server == .unknown`, `token == .unknown`,
  `linkedElsewhere == false`, `activity == .idle`, and A's re-checks
  don't fire (with the clock advanced 15 s the only status requests are
  B's own: the read at the change and 13's read 3 s later);
  `accountChanged(to: B)` again → nothing; a status read started as A and
  answered after `accountChanged(to: B)` (B's own read held) → `server`
  still `.unknown`; a verify started
  as A answering 200 after the change → returns `.verified`, `server`
  unchanged; back to A, `storeChanged` with A's token → `token ==
  .ready(A's)` and no token request; `forgetToken(of: A)` then back to
  A → one token request; `signedOut()` → every cached token gone.

### 10.2 Backend

`cd backend && npm install && node scripts/check-appstore.mjs` → `219/219
checks passed` as built after PR #174's review (run 2026-12-17; 184 as
first built; §5.10 has the nineteen groups; `npm run check` runs it with
`check-push` and `check-native-auth`). The
first draft's 84 were: Apple-state mapping (24 cases), the union and slack
vectors (15), order-proof merge (3), claim and owner rules (8), verification
order and the root fingerprint (9), notification idempotency and ordering
(10), unclaimed purchases (3), session binding and stale JWS (7), Stripe
with Apple (2), account token (3). The SQL vectors of §5.3 are the same
boundaries; change both together (the built script also reads 027's
view, apply and claim as text against the JS twins, §5.10). The root
`scripts/check-referrals.mjs` (22 cases) covers the status and the portal
over entitlement rows, and the web sheet's `supportSheetChoice` (§5.9).

### 10.3 StoreKit Testing in Xcode (`TrackerTests/Store/AppStoreSupportTests.swift`)

App-hosted Swift Testing suite, `.serialized` (one test environment exists,
`SKTestSession` docs). Setup per test:
`let session = try SKTestSession(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Config/Tracker.storekit").standardized)`
(the simulator reads the Mac's file system), `session.disableDialogs =
true`, `session.clearTransactions()`, `session.resetToDefaultState()`.
`AppStoreSupport` is built over a `SupportModel` whose `SupporterService`
uses a `MockTransport` (so "the backend" is scripted).

| Case | Steps | Expect |
|---|---|---|
| prices | `loadOffers` | `.loaded` monthly `£2.99`, yearly `£24.99`; `groupID` set |
| buy | `session.buyProduct(identifier: monthlyID, options: [.appAccountToken(uuid)])` then `readStatus` | `.subscription` `.subscribed`, token = uuid, `environment == "Xcode"`; no verify request (Xcode) |
| grace | `billingGracePeriodIsEnabled = true`, `shouldEnterBillingRetryOnRenewal = true`, `forceRenewalOfSubscription` | `.inGracePeriod`; sheet state `grace`; `isSupporter` |
| retry | grace off, retry on, force renewal | `.inBillingRetry`; state `billingRetry`; not a supporter |
| expire | `expireSubscription(productIdentifier:)` | `.expired`; state `offer` with `Your support ended on …` |
| refund | `refundTransaction(identifier:)` | revoked, refunded; reading `refunded` |
| Ask to Buy | `askToBuyEnabled = true`, purchase through the service, `approveAskToBuyTransaction` | `.pending` then subscribed via `Transaction.updates`; approved toast |
| other DID | buy with another UUID, model token = mine | state `linkedElsewhere`; no plan buttons |
| crossgrade | buy monthly, then yearly | one subscription in the group (`status(for:)` has one purchaser entry) |
| finish rule | with `.sandbox`-like mapping stubbed: backend 503 | transaction left unfinished (`Transaction.unfinished` contains it) **[the Xcode environment always finishes; this case drives `handle` with a stub, not StoreKit]** |
| simulated errors | `try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)` (17.0; `SKTestFailures.Purchase.generic(StoreKitError)`), then purchase; and `.purchase(.productUnavailable)` | toasts `networkFailed`, `planUnavailable` |
| simulated load failure | `setSimulatedError(.generic(.networkError(…)), forAPI: .loadProducts)` | `offers == .failed`; sheet `tokenFailed` online |

### 10.4 Sandbox end to end (F7.4, logged in the README)

1. Monthly purchase on a TestFlight build with a fresh sandbox tester: the
   sheet shows `active` at once; the backend has an `apple` row `Sandbox`,
   claimed by the DID; with `APPSTORE_SANDBOX_BADGES=true` (a staging
   backend, which must have its own Supabase project, never production's:
   the view reads `counts` alone, §5.2) the public view lists the DID
   (`active`); without it the DID is absent.
2. Let it renew twice (accelerated): `DID_RENEW` logged twice, `expires_at`
   moves.
3. Cancel in Settings: `DID_CHANGE_RENEWAL_STATUS AUTO_RENEW_DISABLED`, the
   sheet says `ending`; then `EXPIRED VOLUNTARY`, the DID is gone from the
   view (it never says `inactive`).
4. Resubscribe yearly: `SUBSCRIBED RESUBSCRIBE`, tier `yearly`.
5. A second app account on the same device: `linkedElsewhere`; verify 409.
   Switch to it from the Accounts sheet with the first still signed in
   (P9.1): the sheet and You read the second account's state at once,
   never the first's badge; switch back: `active` with no token request.
6. Delete the app, reinstall, sign in: `currentEntitlements` finds it; no
   purchase needed; Restore says nothing new.
7. A Stripe supporter account signs in on iOS: state `web`, no buttons.
8. Production after launch: one real purchase by the owner; refund it via
   reportaproblem.apple.com: `REFUND` arrives, the badge goes within the
   cache TTL.

---

## 11. Changes this implies elsewhere

### 11.1 Port plan (docs/ios/README.md)

- **S0.7** (Phase 0, after S0.5): **Backend: App Store supporters** (24 §5):
  `sql/027_supporters_apple.sql`, `lib/{supporters,appstore,appstore-db,apple-roots}.js`,
  `api/appstore/{account-token,verify,notifications}.js`, Stripe moved onto
  entitlements and `status` with `sources` (§5.8), the web's App Store line
  (§5.9), `docs/SUPPORTERS.md`; `node scripts/check-appstore.mjs` passes.
  Independent of the Swift work; the owner deploys the backend (ahead of
  the web's merge where an older backend is live with Stripe on), applies
  027 right after it is live, never the other way round, and never runs
  the backend from before 027 again (§5.11's order), before N6.5's
  sandbox run. **Built 2026-12-16** (184 checks, 219 after PR #174's
  review added the claim; checkout session-bound and the webhook failing
  closed came with it, §5.8); not deployed, 027 not applied.
- **K3.8** (Phase 3, after K3.2 and K3.5): **Supporters in TrackerKit** (24
  §6): `SupportPlans`, `AppStoreSubscription` and the readings,
  `SupportSheetModel`, `SupportWords`, `SupporterService`'s two calls and
  `sources`, `AppConfig`'s two URLs, `SupportModel`'s App Store inputs; the
  §6.8 and §10.1 suites.
- **N6.5** (Phase 6, after A5.15 and K3.8): **Support the app with
  StoreKit** (24 §7–§8): `Platform/Store/AppStoreSupport.swift`,
  `StoreKitMapping.swift`, the rewritten `SupportSheet`, `AppContainer`
  wiring, `Config/Tracker.storekit` and the scheme (§9.3), the xcconfig and
  Info.plist keys (§9.2), the privacy manifest entry (§9.5),
  `AppStoreSupportTests` (§10.3), the `-support-state` shots (§8.7).
- **F7.3** amended: "supporters (I-6)" becomes "supporters (24 §3.4)" (25
  §11.6 amends the same item for the Health notes; keep both).
- **F7.4** (new, after F7.3): **In-App Purchase in App Store Connect and the
  sandbox run-through** (24 §9.1, §10.4); needs S0.7 deployed and N6.5.
- "Decisions for the owner": replace the I-6 bullet with "**I-6 (decided
  2026-10-20) Supporting the app on iOS**: in-app subscriptions through
  StoreKit (24). Still open: I-47 (plan B if App Review rejects), I-48
  (Terms and Privacy policy), I-49 (a US-only web link)." The count line
  above the bullets becomes "49 (I-1 to I-49)", and *Known risks* gains
  "App Review 3.1.2(a) for a badge-only subscription (24 §3.4; plan B,
  I-47)".

### 11.2 `00-conventions.md` (apply exactly)

1. **Header:** "Owner questions still open are in §8 (I-1 … I-41)" becomes
   "(I-1 … I-49)" (I-42 to I-46 are 25-health-opt-in.md's), and the
   precedence line names `24-supporters-storekit.md` among the port specs.
2. **§1.1 tree:** `Config/` gains `Tracker.storekit   StoreKit Testing
   configuration (24 §9.6; in no target)`; `Platform/` becomes `Auth/
   Health/ Notifications/ Background/ Store/ + Haptics, ImagePrep,
   NetworkMonitor, DeviceTraits` (drop `SupportLinks`); `TrackerTests/`
   becomes `IntentsTests/ IntelligenceEvals/ ViewModels/ Store/`.
3. **§1.3 edit 4:** replace `TrackerPatreonURL: $(TRACKER_PATREON_URL)` with
   `TrackerTermsURL: $(TRACKER_TERMS_URL)` and
   `TrackerPrivacyPolicyURL: $(TRACKER_PRIVACY_POLICY_URL)`.
4. **§1.3 edit 8:** add the `Check privacy policy` pre-build script of 24
   §9.2 after `Check web origin`.
5. **§1.3 new edit 10:** top-level `fileGroups: [Config/Tracker.storekit]`
   and `schemes.Tracker.run.storeKitConfiguration: Config/Tracker.storekit`
   (24 §9.3); first-Mac-build check that the scheme shows it.
6. **§1.4:** replace `TRACKER_PATREON_URL =` with
   `TRACKER_TERMS_URL = https:/$()/www.apple.com/legal/internet-services/itunes/dev/stdeula/`
   and `TRACKER_PRIVACY_POLICY_URL =`; add: "A Release build with an empty
   `TRACKER_PRIVACY_POLICY_URL` fails the `Check privacy policy` pre-build
   script (24 §9.2)."
7. **§2 table:** the `Tracker*` config keys row lists `TrackerTermsURL`,
   `TrackerPrivacyPolicyURL` instead of `TrackerPatreonURL`; new row
   `In-App Purchase | on by default for the explicit App ID; no entitlement
   key; nothing added to Tracker.entitlements | App ID / App Store Connect |
   24 §9.4`; new row `StoreKit configuration | Config/Tracker.storekit, the
   Tracker scheme's Run option | project.yml | 24 §9.3`; the privacy
   manifests row's `NSPrivacyCollectedDataTypes` (which 25 §11.1 points at
   25 §10.4's Health and Fitness entries) also lists
   `NSPrivacyCollectedDataTypePurchaseHistory` (linked, not tracking,
   `NSPrivacyCollectedDataTypePurposeAppFunctionality`) from N6.5 (24 §9.5);
   the Capabilities row adds "In-App Purchase (App ID default, no key)".
8. **§3.15:** `AppContainer` gains `let support: SupportModel; let appStore:
   AppStoreSupport`; `live()` builds both and calls `appStore.start()`
   (24 §7.1).
9. **§4.1 `Util/` (Social):** new row `Util/Social/SupportPlans.swift`,
   `AppStoreSubscription.swift`, `SupportSheetModel.swift`,
   `SupportWords.swift` | `SupportPlan`, `SupportPlans`,
   `AppStoreSubscription`, `AppStoreReading`, `SupportOffer`,
   `SupportOffersReading`, `SupportActivity`, `SupportTokenReading`,
   `SupportServerReading`, `SupportInputs`, `SupportSheetState`,
   `SupportAction`, `SupportSheetContent`, `SupportSheetModel`,
   `SupportWords` | 24. **`Net/AppConfig.swift`:** contents add `termsURL`,
   `privacyPolicyURL`; `patreonURL` removed. **`Services/SupporterService.swift`**
   stays owner 03 with 24's behaviour (`appAccountToken`, `verifyAppStore`,
   `SupportVerifyAnswer`; no `checkoutURL`/`portalURL`).
   **`Store/Social/SupportModel.swift`** stays owner 13 with 24's App Store
   inputs (`SupportVerifyOutcome`).
10. **§4.3 Platform:** delete the `Tracker/Platform/SupportLinks.swift` row;
    add `Tracker/Platform/Store/AppStoreSupport.swift`,
    `StoreKitMapping.swift` | `AppStoreSupport` (the one StoreKit owner),
    `StoreKitMapping` (`nonisolated`) | 24. The `Screens/Settings/` row's
    `SupportSheet.swift` follows 24 §8.
11. **§4.5:** add `TrackerTests/Store/AppStoreSupportTests.swift`
    (StoreKit Testing, `.serialized`) | 24.
12. **§4.6:** the `Util/` row adds 24: `SupportSheetModelTests` (in
    `Util/Social/`); the `Store/` row adds 24: `SupportModelTests` (new);
    `SocialServicesTests` gains 24 §10.1's `SupporterService` cases.
13. **§6.4 pitfalls:** add "41. `PurchaseAction` is `@MainActor` and exists
    only in a view's environment: read it with `@Environment(\.purchase)`
    and pass it per call, never store it (24 §2.4)." and "42. StoreKit's
    `RenewalState`, `OwnershipType`, `RevocationType` and
    `AppStore.Environment` are `RawRepresentable` structs: `switch` on them
    needs `default:` (24 §2.4)."
14. **§7:** add
    - `C-89 | Supporter status on iOS (13 §12.7 server-only vs StoreKit) |
      the backend's union (any provider) or this device's own entitling App
      Store subscription for this DID; never a subscription carrying another
      DID's token, nor a tokened one before this DID's token has loaded |
      the badge shows at once after a purchase, and on Sandbox for App
      Review`
    - `C-90 | Offering a plan | never while the backend's answer is unknown
      or failed, nor to anyone it calls a supporter through any provider |
      nobody pays twice (3.1.2(b))`
    - `C-91 | Stripe, Patreon and web links on iOS (03 §2.11, 13 §12.7) |
      none in any storefront; Stripe and Patreon supporters see a read-only
      line | 3.1.1(a)/3.1.3 outside the US; one code path (I-49)`
    - `C-92 | Finishing App Store transactions | after the backend answered
      verify (200, 409, 400, 422), or at once in the Xcode environment;
      never on an unverified result or an unreachable backend | the badge
      is delivered by the backend; StoreKit re-offers unfinished
      transactions at launch`
15. **§8:** replace I-6 with "**I-6 Supporting the app on iOS. DECIDED
    2026-10-20 (owner): people subscribe in the app through StoreKit
    (24-supporters-storekit.md).** Two auto-renewable plans in the
    `Supporter` group feed `trackerapp_supporters` through App Store Server
    Notifications V2 and a verify endpoint; no Stripe, Patreon or web link
    on iOS (C-91). Touches 03, 13, 24." and add I-47, I-48, I-49 from 24
    §12 under a new heading **Supporters**.

### 11.3 Other files

- **03-services.md**: §1.20 and §2.8.14 gain the two calls and `sources`;
  §1.22's endpoint table gains the three `/api/appstore/*` rows; §2.4.10's
  `status` shape gains `sources`, `appStoreConfigured`; new §2.4.x for
  `/api/appstore/*`; §2.6's `trackerapp_supporters` row becomes "view
  (027) | `did`, `status`" (the `stripe_customer` warning goes with the
  column); §2.11 is replaced by a pointer here; §3.8's `SupporterService`
  and §3.2's `AppConfig` as §6.6; §4 step 12 drops `SupportLinks`.
  (Done in 03 as it stands on 2026-12-17: §2.4.10 has S0.7's answers and
  §2.6's row reads "view since 027", current supporters only.)
- **13-screens-social-you.md**: §11.2 `support` row's "Shown" → §8.1; §12.7's
  iOS paragraph and buttons → §8; §12.8 "On iOS" → none; §19.2 question 1 →
  decided; §20's `SupportStatus` row notes `SupportSheetModel`.
- **README.md**: §11.1's items; Mac setup's config list gains
  `TRACKER_PRIVACY_POLICY_URL`.
- **docs/SUPPORTERS.md**: an "App Store (iOS)" section (the flow of §4, env
  of §5.2, App Store Connect of §9.1), and "what supporters get" corrected
  to the badge only.
- **backend/README.md**, **backend/env.example**: §5.2.
- **docs/design/data-map.md** §3.11 (still that number at `71efad6`, which
  added `ok`): `fetchSupportInfo` → `{ ok, supporter: { active, tier,
  source, sources } | null, stripeConfigured }`.
- The last three bullets were done by S0.7 (2026-12-16), with
  `docs/SETUP.md` (027 ▢ not applied, its deploy order) and CLAUDE.md's
  Supporters paragraph; data-map §3.11 also names `appStoreOnly`. PR
  #174's review carried its fixes into `docs/SUPPORTERS.md`,
  `docs/SETUP.md`, `backend/README.md` and `backend/env.example` (the
  claim, the deploy order in minutes, never the pre-027 backend again,
  016's table a record, `APPSTORE_SANDBOX_BADGES` only with its own
  Supabase project) and data-map §3.11 (`supportSheetChoice`); CLAUDE.md's
  two lines are in the last update log's "For 00, the README and
  CLAUDE.md".

---

## 12. Open questions for the owner

Numbered after 25-health-opt-in.md's I-42 to I-46 (renumber if another
session adds items first). The build proceeds on each default.

- **I-47 Plan B if App Review rejects the badge-only subscription under
  3.1.2(a).** Options: a non-renewing `Supporter for a year` (the badge for
  365 days, stacking); consumable tips with no badge; argue the case with
  App Review only. **Default: submit the auto-renewable pair; keep the
  non-renewing product configured but unsubmitted, and switch to it if
  rejected (§3.4).**
- **I-48 Terms of use and Privacy policy.** Options: Apple's standard EULA
  and a privacy policy page on the web app's origin; the owner's own terms.
  The same page carries 25 §10.5's Apple Health section and §9.5's
  supporter lines (one policy, one URL).
  **Default: Apple's standard EULA (`TRACKER_TERMS_URL`'s default); a
  privacy policy page the owner publishes, at `{TRACKER_WEB_APP_URL}/privacy`
  once it exists; the Release build fails until `TRACKER_PRIVACY_POLICY_URL`
  is set.** The page exists in the web app since `ddecb23` (`/privacy`,
  from `src/constants/legal.js`; `POLICY_DATE` `December 16, 2026` at
  `2ac5180`), and S0.7 (2026-12-16) added the App Store lines (§9.5),
  with `POLICY_DATE` `December 17, 2026` on main since #174's merge
  (`3ecea517`; still that date at `7ad3c23`, where #176 added the Books
  and films lines, §9.5), waiting for the owner's review; the default is unchanged and the question stays
  open. 11 refines it with two owner questions, each touching 11, 13 and
  24 (and the first 25): I-74, how iOS shows the
  pages (default: the web pages in an in-app Safari sheet, which §8.2's
  link row uses), and I-75, which Terms iOS links (default: Apple's
  standard EULA, as here; `{webAppURL}/terms` through `TRACKER_TERMS_URL`
  becomes possible once S0.7's App Store terms are live on the web). Both
  defaults agree with this one. For that review: the
  policy said the random ID is given "when you open its support options",
  but §6.7 also asks for it when StoreKit reports a subscription carrying
  a token, so on a device whose Apple Account supports one account,
  signing in as or switching to another gives that account an ID too
  (wanted for C-89). PR #174's review widened the sentence: the iOS app
  asks for it "when you open its support options, or when it finds an App
  Store subscription on your device", which covers §6.7's case, and the
  ID is kept until you ask us to delete it (§9.5).
- **I-49 A US-only Patreon or web link.** 3.1.1(a) and 3.1.3 allow outside
  purchase links on the US storefront without an entitlement; the commission
  on them is unclear. **Default: no link anywhere in v1 (C-91).**

---

## Verification log

### First pass (authoring), 2026-10-20, Linux cloud session (no Xcode)

- **Apple docs** (DocC JSON under `developer.apple.com/tutorials/data/
  documentation/`): every `storekit/…` symbol of §2.1 and §2.2 with its
  availability and declaration; `Product`, `Transaction` (all properties and
  `transaction-properties`), `Product.SubscriptionInfo` (+ `Status`,
  `RenewalState`, `RenewalInfo`), `Product.PurchaseOption`,
  `PurchaseResult`, `PurchaseAction`, `VerificationResult`, `AppStore`,
  `AppTransaction`, `StoreKitError`, `Product.PurchaseError`, `RedeemOption`
  (27.0, no documented members), StoreKit views and their modifiers,
  `Transaction.RevocationType`/`OwnershipType`/`RevocationReason` members,
  `Product.SubscriptionPeriod` (`.monthly`/`.yearly`, Equatable), the
  conformances of §2.1; `storekittest/sktestsession` members,
  `FailableStoreKitAPI` (`.purchase`, `.loadProducts`, …) and
  `SKTestFailures.Purchase` (`.generic(StoreKitError)`,
  `.purchase(Product.PurchaseError)`);
  `appstoreserverapi` (topics, changelog to 1.22 of 2026-09-28,
  `appAccountToken`, Set App Account Token); `appstoreservernotifications`
  (notificationType values and the event tables, responding and retry
  schedule, enabling: TLS 1.2, `17.0.0.0/8`); `bundleresources/entitlements`
  (no IAP key); the privacy manifest data-type constants
  (`NSPrivacyCollectedDataTypePurchaseHistory`).
- **WWDC26 210 "What's new in Apple In-App Purchase"** transcript: 12-month
  commitment plans (26.4 API, 26.5 SDK), Bundles and Suites (Xcode 27),
  the offer code redemption API returning a `VerificationResult` with
  `RedeemOption`, the unified review submission. Session 391 (multiseat)
  listed; its types read from DocC.
- **App Review Guidelines** "Last Updated: October 16, 2026": 3.1.1 (incl.
  tips), 3.1.1(a), 3.1.2(a)–(c), 3.1.3 and (b), 3.2.1(vi), 3.2.2(iv),
  5.1.1(v). **Auto-renewable subscriptions** page: the sign-up screen
  requirements, Terms and Privacy links, billing amount most prominent,
  Billing Grace Period 3/16/28 days, Family Sharing "can't be undone".
  **App Store Connect Help**: create-subscription steps, field limits
  (reference name 64, product id 100, display name 2–30, description 45,
  review notes 4000), first subscription with a new app version.
- **`@apple/app-store-server-library`**: npm versions (3.1.0, 2026-05-06,
  latest); the 3.1.0 tarball's README, CHANGELOG and type definitions read
  (`SignedDataVerifier(appleRootCertificates, enableOnlineChecks,
  environment, bundleId, appAppleId?)`, `verifyAndDecodeNotification/
  Transaction/RenewalInfo`, `VerificationStatus`, `Environment` values,
  `AppStoreServerAPIClient(signingKey, keyId, issuerId, bundleId,
  environment)` with `setAppAccountToken`, `requestTestNotification`,
  `getNotificationHistory`, `getAllSubscriptionStatuses`; decoded payload
  fields; `Status` 1–5; `InAppOwnershipType`, `RevocationType` values) and
  its verification source (Xcode/LocalTesting skip signature checks; the
  leaf and intermediate OIDs; environment and app identifier checks). Not
  executed.
- **Apple Root CA - G3** fetched from apple.com; subject, expiry and SHA-256
  checked with OpenSSL; embedded and re-checked by the check script.
- **XcodeGen 2.46.0** `ProjectSpec.md` and `SchemeGenerator.swift` read:
  `run.storeKitConfiguration`, `options.schemePathPrefix`.
- **Run here:** §6's Swift (16 tests) with Swift 6.4.1 on Linux, 00 §1.2's
  flags, no warnings; `check-appstore.mjs` 82/82 under Node 22; `sql/025`
  on PostgreSQL 16 as described in §5.3.
- **Repo:** every supporter file of §1.1 read in full; 00 (§0–§8), 03
  (§1.20, §2.4.10, §2.8.14, §2.11, §3.8), 13 (§10, §11, §12.7–§12.8, §19.2,
  §20), README, 25-health-opt-in.md's numbering.
- **[unverified]:** presenting `manageSubscriptionsSheet` over an open
  sheet (§8.2); the scheme picking up the StoreKit file (§9.3); the sandbox
  renewal-rate setting's location on iOS 27 (§9.7); commission on US
  link-outs (§3.5).

### Second pass (adversarial), 2026-10-20, Linux cloud session (no Xcode)

**Counts.** 146 concrete claims checked: 52 Apple API names, signatures and
availabilities (DocC JSON for `storekit/…`, `storekittest/…`,
`swiftui/view/…`, `bundleresources/…`, `appstoreserverapi/…`,
`appstoreservernotifications/…`), 14 App Review, subscriptions-page and
App Store Connect statements (the guidelines page "Last Updated: October
16, 2026", `developer.apple.com/app-store/subscriptions/`, App Store
Connect Help), 6 WWDC26 210 and 391 statements, 19 Node library claims
(the 3.1.0 tarball's typings and `jws_verification.js`, plus the installed
library run), 31 cross-spec references (00, 03, 05, 10, 13, 23, 25, README,
`docs/design/spec.md`), 24 claims about the web app's code (`backend/`,
`sql/`, `src/`, `scripts/`). **32 corrections** (below), 11 residual
concerns. Re-run after the corrections: §6's Swift with Swift 6.4.1 on
Linux under 00 §1.2's flags, 16 tests passing, no warnings; §5's backend
extracted from this file, `84/84 checks passed` under Node 22; §5.3's SQL
applied twice over `sql/016` in PGlite 0.3.11 (PostgreSQL 17 in WASM) with
`anon`, `authenticated` and a `BYPASSRLS` `service_role` and the schema's
default grants: 23 checks passed (016's `anon` read of `stripe_customer`
reproduced; backfill once; the view's two columns; `anon` denied on the
three private tables, the `_016` table and the function, `authenticated`
denied the function; ordering and never-clear; nine view vectors; unclaimed
rows hidden; the union). The Apple Root CA - G3 bytes were fetched again and
matched byte for byte (583 bytes, SHA-256 `63343abf…3e9179`).

**Corrections (old -> new).**

1. Owner items I-46, I-47, I-48 -> I-47, I-48, I-49: 25-health-opt-in.md
   now uses I-42 to I-46 (its I-46 is a sensitive tracker's public shape);
   00's header range, §0, §3.4, §3.5, §9.1, §9.5, §11, §12 follow.
2. `makeVerify` fell back to Sandbox only on `INVALID_ENVIRONMENT`, so every
   Sandbox notification answered 400: a Sandbox notification has no
   `appAppleId` (Apple: "It isn't present in the sandbox environment") and
   3.1.0's `verifyNotification` throws `INVALID_APP_IDENTIFIER` before it
   checks the environment (reproduced with the installed library) -> also
   falls back on `INVALID_APP_IDENTIFIER` for notifications; two new checks
   (82 -> 84; the verification group 7 -> 9); §4.1 says why.
3. Deploy order "this migration, then the backend (the old webhook's writes
   fail with 500 and Stripe retries them)" -> backend first, then 025 the
   same day: the old `upsertSupporter` only logs an error and the old
   webhook still answers 200, so events in the gap were lost (SQL header,
   §5.11 steps 1-2, §11.1 S0.7).
4. `SupportSheetModel.isSupporter` counted a subscription carrying a token
   while this DID's token was still `.unknown` (it loaded only with the
   sheet), so You's head could wear another DID's badge, against C-89 ->
   `isMine` (a token counts only once this DID's token is known); §6.7's
   token also loads when `storeChanged` reports a tokened subscription;
   §8.5, C-89's text and two test expectations follow.
5. `otherAppleAccount` printed "with another Apple Account" before this
   device's StoreKit reading arrived (it may be this Apple Account) -> no
   reading while `store == .unknown`; §8.3's row and one test expectation.
6. §2.2 "26.5: `PaymentMethodBinding`" -> only the purchase error is 26.5;
   `PaymentMethodBinding` is 16.4 (server-entitled apps).
7. §2.4 "00 §6.4.1" -> "00 §6.4 pitfall 1"; "`static let` members" -> also
   the back-deployed `static var` `.assigned` / `.assignmentRevocation`.
8. §3.2 "13 §10" -> "13 §10.4" (13 §10 is Achievements); §8.5 "13 §10" ->
   "13 §13" (You's head rule).
9. §3.4 3.1.2(c) "the sheet shows the name and duration" -> it shows the
   duration; the subscription's name is on Apple's sheet only, with the
   one-line fallback and an **[unverified]** mark.
10. §3.4 plan B gains: its first submission needs a new app version.
11. §3.5 "the EU, Japan and Brazil per secondary sources **[unverified]**"
    -> Apple's entitlement page (iOS 26.2): Brazil, Japan, the EU states.
12. §4.2 "Apple also asks that the token carry no personal data" (not in
    Apple's current pages) -> this spec's own reason.
13. §4.4 and `notifications.js` "five times at 1, 12, 24, 48 and 72 hours" /
    "over 3 days" -> after the previous attempt, about 6.5 days; a 40x or
    50x is retried.
14. `verify.js`'s 422 codes gain `not_purchased` (an assigned seat).
15. §5.7 "the pattern `moderation/report.js` uses" -> report.js defers its
    `require`s but takes no `deps` argument.
16. §5.9 `check-referrals.mjs` -> the root `scripts/check-referrals.mjs`.
17. §5.11 step 4: `getNotificationHistory(null, { startDate, endDate,
    onlyFailures: true })` and its `paginationToken`.
18. §1.2.1 "016's policy grants `SELECT` on every column" -> the policy
    passes every row and the schema's grants cover every column.
19. §1.2.3 "also D-23 / I-4's rule" -> the rule D-23 / I-4 sets for
    referral rewards.
20. §2.3 "spec §2.5" (no such section; §2 item 5 is "No scores on people")
    -> spec §2 principles 1 and 3, §3.5's depth rule.
21. "`SupportModelTests` (13's `Store/` suite)" (00 §4.6 lists none) -> a
    new suite (§6.1, §10.1, §11.2 item 12).
22. §6.7 "a failed read offline is `.unknown`" (dropped a known answer) ->
    a failed read keeps this DID's answer; `.failed`/`.unknown` only with
    none.
23. §8.1 "prices loading or loaded" -> anything but `.unavailable` (as
    `rowShown` reads).
24. §8.2 "two `Skeleton` buttons", "10's `ActionLink`" -> `SkeletonBlock`s;
    `text`-variant `sm` `ConceptButtonStyle` buttons (`ActionLink` is the
    navigate-or-perform wrapper).
25. §9.6 "Editor → Subscription Options" -> **[unverified menu path]**.
26. §11.1 F7.3 rewrote the whole line, against 25 §11.6's amendment of it
    -> replace only "supporters (I-6)"; README's count line and *Known
    risks* added.
27. §11.2 item 1 "Header and §8 intro" (the intro has no range) -> the
    header and its precedence line.
28. §11.2 item 7 "plus Health & Fitness once a tracker may publish Health
    values (I-12)" (contradicts 25 §11.1) -> alongside 25 §10.4's entries.
29. §11.3 "03 §3.10 `AppConfig`" (§3.10 is `AppVersion`) -> 03 §3.2; 03
    §2.6's `trackerapp_supporters` row and §1.22's endpoint table added.
30. §12 I-48 gains: one policy page, shared with 25 §10.5's Health section.
31. §0 "Family Sharing off (it can't be undone)" -> "turning it on can't be
    undone" (Apple: "Please note that this can't be undone").
32. Header: 82 checks -> 84, and the second pass named.

**Confirmed as written (selection).** Every §2.1 declaration and
availability; `PurchaseAction`'s docs pointing SwiftUI apps to it and
watchOS apps to `purchase(options:)`; `Transaction.updates`' quoted aside;
`currentEntitlements`' rules; `RenewalInfo.appAccountToken` back-deployed
before 18.4; `revocationType` 26.4 and its four members; `.assigned` and
the Bundles and Suites API back-deployed before 27; `offerCodeRedemption`'s
27 form and the old one deprecated in 27; App Store Server API 1.22
(2026-09-28), the 2026-05-05 hosts (the library's `PRODUCTION_URL`), Set
App Account Token 1.16 (family transactions refused), Finish Transaction
1.20; the quoted 3.1.1, 3.1.1(a), 3.1.2(a), 3.1.2(b) and 3.1.3(b) text; Billing
Grace Period 3, 16 or 28 days for all renewals; the field limits; the first
subscription with a new app version; WWDC26 210 (one-year products, 26.5
SDK and 26.4 OS, Bundles "testing in Xcode 27", the unified submission);
the library's constructor orders, `VerificationStatus` 0 to 4, `Environment`
strings, the Xcode and LocalTesting skip and the two OIDs; 016's columns
and policy, no later migration on it, 024 the last; the web's reads select
`did` with `status=eq.active` (the view serves them unchanged); the web
copy quoted in §1.1, §8.3 and §8.4; `validateWithDetails`'s shape;
`vercel.json`'s CORS and `maxDuration`; XcodeGen 2.46's
`run.storeKitConfiguration` and `schemePathPrefix` default `../../`; plan
ids S0.7, K3.8, N6.5 and F7.4 free; C-89 to C-92 and pitfalls 41 and 42
free after 25.

**Residual concerns.**

- The app-target Swift of §7 is still uncompiled (no StoreKit on Linux):
  `for await` over `Transaction.updates` and `Storefront.updates` in a
  main-actor `Task` under Swift 6.4's checks, and calling the `purchase`
  parameter inside a method also named `purchase`, are the first things the
  Mac build confirms.
- `REFUND_REVERSED`: if its transaction still carried `revocationDate`,
  §4.4's precedence would keep the row `refunded` **[unverified]**; the
  bench's vector has no `revocationDate`.
- Finishing on a 400 `invalid`: StoreKit already verified the JWS on the
  device, so a 400 means backend configuration, and the device won't post
  it again; the badge then waits for Apple's notification retries (about
  6.5 days) or Restore. F7.4's test notification catches this before
  launch; not finishing on 400 is the alternative if it bites.
- The sheet can read `active` for the moment before this DID's token loads
  (the badge does not, correction 4).
- The web's Stripe checkout is unauthenticated and takes `user_did` from
  the form (pre-existing), so anyone paying can light a badge on any DID;
  the App Store path is session-bound. Authenticating checkout is a web
  change outside this file.
- No rate limit on `account-token` and `verify` (both need a session).
- 3.1.2(a) for a badge-only subscription stays the main review risk
  (plan B, I-47); 3.1.2(c)'s "name" on a custom sheet (correction 9).
- Commission on US link-outs **[unverified]**; the sandbox renewal-rate
  setting's place on iOS 27 **[unverified]**; presenting
  `manageSubscriptionsSheet` over an open sheet **[unverified]**; the
  scheme picking up `Tracker.storekit` **[unverified]**.
- WWDC26 210 gives 26.4 (OS) and 26.5 (SDK) for commitment plans; DocC
  marks the symbols 26.4. Not used here.
- The SQL ran on PGlite, not Supabase: the "security definer view" linter
  note and PostgREST's schema reload are expected, not observed.
- 25-health-opt-in.md was being edited during this pass; the numbers read
  (I-42 to I-46, C-83 to C-88, no new pitfalls) decide I-47 to I-49, C-89
  to C-92 and pitfalls 41 to 42. Renumber again if 25 changes.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against the web at `71efad6` (PRs #158 to #164) with `git diff
80b1978 71efad6` on every web file this spec cites.

**Changed.**

- §1.1 table: the `SettingsRows.jsx` row gains the sheet's foot (`Done` for
  a supporter, else `Not now`, never `Close`) and the rows' "opens a
  dialog" naming (`aria-haspopup="dialog"` through `opens(id)`, #159); the
  `SupporterBadge.jsx` row gains its reading (`Supporter`; beside a name a
  hidden ` · `, so `Mira Okafor · Supporter`, #159).
- §5.9: rebased onto the files at `71efad6` with that commit's line
  numbers. `useSupportInfo.js` needs only its doc comment (the status's
  `supporter` already passes through whole); the `SettingsRows.jsx` patch
  names `appStoreOnly`, the supporter branch (lines 469 to 484) and
  `supportActions` (line 290), so an App Store-only supporter's sheet has
  nothing to press, starts focus on the sheet, shows no offline line and
  reads `Done`; the `check-referrals.mjs` change names the stub (lines 430
  to 435), the `a row` case (line 475) and the portal cases it must move
  onto entitlement rows.
- §6.5 `SupportWords`: `done` and `notNow` (web `SettingsRows.jsx`).
- §8.2: the foot is `Done` when `SupportModel.isSupporter`, else `Not now`
  (was `Close`, which 10's `SheetScaffold` already uses for its ×).
- §8.6: the foot's names, and the badge's reading (13 §10.4).
- §11.3: data-map §3.11 keeps its number; its `fetchSupportInfo` shape now
  starts with `ok`.

**Checked and unchanged.** `backend/lib/stripe.js`, the four
`backend/api/stripe/*.js`, `sql/016_supporters.sql`,
`src/services/supporterService.js`, `src/hooks/useSupportInfo.js`,
`useSupportReturn.js`, `useSupporters.js` and `scripts/check-referrals.mjs`
did not change, so §1.1's other rows, §1.2's findings, §5.1's file table
and §5.3 to §5.8 stand; the backend's only changes (`api/oauth/callback.js`
joining `error` as a query param, a comment in `lib/config.js` on
`client_name`) touch no supporter path. The web strings §8.3 and §8.4 quote
(the pitch, the thanks, the offline line, the thank-you toast,
`Checkout cancelled. Nothing was charged.`, `Sign in first to become a
supporter.`) are unchanged. spec §2 principles 1 and 3 and §3.5's depth rule
(§2.3) are unchanged; §3.5 now also holds the motion rules, which this sheet
leaves to the native presentation. D-23 matches §3.2 already (only what
exists). D-22: the row and sheet exist only signed in (§8.3 `hidden`);
signed out, a public profile still wears the badge, read from the public
view with no session (`useSupporters.js`, unchanged). D-8: no space is
involved, so `notEncrypted` never appears (§6.8 `copyRules`). No string here
names the app, so nothing reads `AppInfo.name`. I-47 to I-49 are untouched
by D-8, D-22 and D-23.

**Not re-run.** The Swift in §6 was not recompiled (the only code change is
the two `SupportWords` constants, which no test reads yet), and
`check-appstore.mjs` was not re-run (no backend file it covers changed).

## Update log (2026-12-17: web 71efad6 → 2ac5180, and the backend as built)

Read against the web at `2ac5180` (P9.1, D-29: several accounts on one
device; #172; the legal pages of `ddecb23`) with `git diff 71efad6 HEAD`
on every file this spec cites, and against S0.7 as built on this branch
(`sql/027_supporters_apple.sql`, `backend/lib/{supporters,appstore,appstore-db,apple-roots,stripe}.js`,
`backend/api/appstore/*`, `backend/api/stripe/*`, `backend/env.example`,
`backend/package.json`, `src/services/supporterService.js`,
`src/screens/settings/SettingsRows.jsx`, `src/constants/legal.js`,
`docs/SETUP.md`, `docs/SUPPORTERS.md`) with the build report's decisions 2
to 5 and its thirteen deviations from §5. Every §5 code block was diffed
against its built file. For P9.1: 03 §2.2a and §3.4, 02 §3.10, 11 §2.1,
§2.11 and C-197, and 13 §1.3 and §12.7 as they stand at this
reconcile. Run: `cd backend && node scripts/check-appstore.mjs` →
`184/184 checks passed` (with `node_modules`, so the real-library group
ran; per-group counts from a scratch copy that prints them), `node
scripts/check-referrals.mjs` → `21 passed, 0 failed`; the 73 named checks
of §5.10's first-draft block were matched by message against the built
script (all there, one reworded).

### Reconcile (2026-12-17: web 71efad6 → 2ac5180, and what the build found)

| Section | Change | Rests on |
|---|---|---|
| Header | an Update paragraph: web `2ac5180`, S0.7 built (027, 184 checks), nothing deployed, built files win over §5's blocks; the precedence line names checkout and the webhook | build report; `docs/SETUP.md` |
| §0 | Server: built, not deployed; 027; the view lists current supporters only (`'active'`, the rest absent); Plan: S0.7 built; the backend half can be deployed any time | `sql/027` |
| §1.1 | a paragraph on what S0.7 changed since the table's `71efad6`; which supporter files changed only in comments | `git diff 71efad6 HEAD` |
| §1.2 | the three findings fixed as built; the build's SEC-2, SEC-3 and SEC-4 | build report |
| §3.7 | several accounts signed in on one device (P9.1): the subscription stays the token's DID's; a transaction delivered under another account answers 409 and is finished | 03 §2.2a; `appstore.js#claimFor` |
| §4 | the diagram's view row: current supporters only | `sql/027` |
| §4.3 | the view holds exactly the DIDs the union rule passes; no reader may expect `'inactive'`; absent = not a supporter now | `sql/027`, decision 2 |
| §4.4 | precedence: `revocationDate` except on `REFUND_REVERSED`; renewal info only for its own `originalTransactionId` (load-bearing); Stripe's `signed_at` at most now; every `signed_at` at most now + 5 minutes | `appstore.js`, `stripe.js#stripeSignedAt`, `sql/027`, decisions 3 and 4 |
| §5.1 | `sql/027`; checkout's row; check-appstore 184 and `npm run check`; rows for `supporterService.js`, the comment-only files, `check-referrals.mjs`, the harness's `--stripe appstore`, `legal.js`, and the docs S0.7 changed | `git diff 2ac5180 HEAD --stat` |
| §5.2 | built note: the two added lines, what "configured" means (`APPSTORE_APP_APPLE_ID` a safe integer above 0), the webhook secret required | `backend/env.example`, `appstore.js#appStoreConfig` |
| §5.3 | built note (the view's `HAVING`, the hardened grants, the clamp, the BEFORE APPLYING query, 016 not re-runnable, the backfill's new comment); the build's PGlite runs; 025 → 027 in the block's title line | `sql/027`, build report |
| §5.4 | built note: `SIGNED_AT_SLACK_MS`, `stripeCustomerOf`, `liveStore(getClient)` and its `run()`, `forDid`; 025 → 027 in the block's comment | `backend/lib/supporters.js` |
| §5.5 | built note: `REFUND_REVERSED`, the load-bearing renewal check, `V` 0 to 7 and `V_NAME`, `statuses`, `appAppleId > 0`; `apple-roots.js` exports unchanged | `backend/lib/appstore.js`, `apple-roots.js` |
| §5.6 | built note: `liveAppleDb(getClient)`; 025 → 027 in the block's comment | `backend/lib/appstore-db.js` |
| §5.7 | built note and every answer the app receives (405 on both, the session-store 503, verify's 500), with the app's mapping | `backend/api/appstore/*` |
| §5.8 | built note: `stripeSignedAt`, `getSupporter` (`stripeCustomerOf`, coded errors), the webhook failing closed, an unknown price `inactive`, CommonJS, the exports (`upsertSupporter` gone), checkout session-bound (`plan` only; 303, 400, 401, 405, 500, 503), the portal's 404; every `status` answer | `backend/lib/stripe.js`, `backend/api/stripe/*` |
| §5.9 | built note: the App Store note whatever `showStripe` is; HEAD's line numbers; check-referrals' 21 cases | `SettingsRows.jsx`, `scripts/check-referrals.mjs` |
| §5.10 | built note: 184 checks in sixteen groups (table); the first draft's block kept, every check of it in the built script | `backend/scripts/check-appstore.mjs` |
| §5.11 | state: nothing deployed, 027 not applied; the backend before or with the web; the BEFORE APPLYING query; 016 not re-runnable | `docs/SETUP.md`, `docs/SUPPORTERS.md`, `sql/027` |
| §6.1 | `SupportModel` row: `accountChanged(to:)`, `forgetToken(of:)` | §6.7 |
| §6.6 | `sources` always sent as built; `appStoreConfigured` not read (one gate: the token call's 503 `not_configured` → `tokenFailed`), agreeing with 03 §2.8.14; verify's 401, 500 and 503 → `.unavailable` | `status.js`, `account-token.js`, 03 §2.8.14 and §3.8 |
| §6.7 | API: `accountChanged(to:)`, `forgetToken(of:)`, `signedOut()` drops every cached token; new **Several accounts on one device**: when (11 §2.11's boot effect, the `leaving` sink), what clears (also `activity` and the re-checks), what is kept (`offers`, `store`, `canMakePayments`; the token cache across a switch), answers for the account left dropped, a pending Ask to Buy | 03 §2.2a, §3.4; 02 §3.10; 11 §2.1, §2.11, C-197; 13 §1.3 |
| §7.1 | the account-change wiring | §6.7 |
| §7.4 | the active DID changes; signed out of or forgot an account; sign-out with no account left | §6.7 |
| §8.2 | the link row's Terms and Privacy open 11's in-app Safari sheet (`openLegal`), not `openURL`; a Debug build without the privacy URL leaves that link out | 11 §10.3, C-194 |
| §8.5 | "the public table" → "the public view" (027) | `sql/027` |
| §9.4 | P9.1 changes nothing outside the app | as above |
| §9.5 | public only for a DID that supports now; the App Store lines S0.7 wrote into `legal.js`, and its move of `POLICY_DATE` to December 16 | `sql/027`, `src/constants/legal.js`, `git diff 84e31c2 f4de974` |
| §10.1 | `SupportModelTests` gains the P9.1 vectors | §6.7 |
| §10.2 | 184 checks as built; check-referrals' 21 cases | the runs above |
| §10.4 | step 1 and 3: present in or absent from the view (never `inactive`); step 5: a switch both ways | `sql/027`, §6.7 |
| §11.1 | S0.7: 027, built 2026-12-16, not deployed | build report |
| §11.3 | 03's and the docs' items marked done | 03 §2.4.10, §2.6; `docs/*` |
| §12 | I-48: the page exists on the web, pending review; S0.7 moved `POLICY_DATE`; 11's I-74 and I-75 refine it; the "when you open its support options" sentence against §6.7's token load | `src/constants/legal.js`, 11 §10.3 |

**Checked and unchanged.** §2 (StoreKit), §3.1 to §3.6, §6.2 to §6.5,
§6.8 (16 cases), §7.2, §7.3, §7.5 and §8: the web strings §8.3 and §8.4
quote (the pitch, the thanks, the offline line, the thank-you toast,
`Checkout cancelled. Nothing was charged.`, `Sign in first to become a
supporter.`) are unchanged at HEAD, and the web's own App Store note is
quoted in §5.9. `SupporterBadge.jsx`, `useSupportReturn.js` and
`sql/016_supporters.sql` are unchanged; `useSupporters.js`,
`useSupportInfo.js` and `feedService.js#loadSupporterSet` changed only in
comments, so the badge's set read (`select=did&status=eq.active&did=in.(…)`)
is the same query (it still works on the view). `backend/vercel.json`
changed only for main's `/oauth/step-up` rewrite: §5.1's "No `vercel.json`
change" stands. #172 (the launch reveal) and the legal pages' routes touch
nothing here; §9.2's `TRACKER_PRIVACY_POLICY_URL` is still I-48's.
I-47 and I-49 are untouched by the build. C-89 to C-91 and C-93 stand as
written; C-92 stands, its "unreachable backend" now also covering the built
verify's 500 (§5.7).

**Not re-run.** No Swift of this file was compiled (nothing of 24 is in
`ios/` yet; §6's 16 tests are the 2026-10-20 run); the new §6.7 rules and
§10.1 vectors are spec only. The SQL was not applied to a database in this
pass (the build's own run is the build report's). The App Store sandbox
(§10.4) needs a Mac and App Store Connect.

**Checked again (adversarial pass, same day).** Every changed line was
read against the built files, `git log` and the runs above. Fixed: S0.7
was built 2026-12-16, not 12-17 (its commits `f4de974` and `c36eb62`;
nothing in `backend/` or `sql/` since); S0.7 itself moved `POLICY_DATE`
from December 14 to December 16 with its supporter lines (`git diff
84e31c2 f4de974 -- src/constants/legal.js`), so it was not "left at the
date `2ac5180` set" (§5.1, §9.5, §12, For 00); §5.3's backfill
`signed_at` is the block's, with a new comment in step 2, not the
header's; §5.4's `environment` change is the doc comment's only;
§5.8's exports also drop `upsertSupporter` and checkout also answers 405
and 500; §5.7's verify also answers 405; §5.1's harness row names its
README; §8.5 reads "view". Added: the build's PGlite runs (§5.3); 11's
I-74 and I-75 (§12, For 00); the README's file list, check
line and view wording, and 00 §4.7's harness files (For 00).

### For 00 and the README

Added by the reconcile:

- **00 §4.7** (the table outside `ios/`): `sql/025_supporters_apple.sql`
  → `sql/027_supporters_apple.sql`, its "Number: the next free one when it
  lands" dropped, and "`trackerapp_supporters` becomes a public view
  (`did`, `status`)" → "a public view of current supporters only (`did`,
  `status` always `'active'`; anyone else absent)"; the Stripe row adds
  `backend/api/stripe/create-checkout-session.js` (session-bound, `plan`
  only) and "the webhook applies nothing without its secret"; the
  `check-appstore.mjs` row "84 checks" → "184 checks" and `"check"` runs
  it; the web row adds `src/services/supporterService.js` (`startCheckout`
  posts `{ plan, session_token }`) and the harness's `--stripe appstore`
  (`scripts/preview/{flags,shoot,socialFixture}.mjs`,
  `scripts/preview/README.md`, `scripts/check-preview-social.mjs`), and
  the docs row adds `docs/SETUP.md`, CLAUDE.md and `src/constants/legal.js`
  (the App Store lines; `POLICY_DATE` December 16, 2026, which S0.7 moved
  from December 14 with them, I-48). The deploy line under
  the table: "Deploy the backend first (before or with the web), then the
  same day run 027's BEFORE APPLYING query and apply `sql/027`; once it
  has run, 016 can't be run again. S0.7 is built; nothing is deployed."
- **New files for 00 §4**: none (S0.7's files are already in §4.7; only
  their number and counts change).
- **Renames for 00 §5**: none. `SupportModel` gains two members,
  `accountChanged(to:)` and `forgetToken(of:)` (24 §6.7); the §4 row for
  `Store/Social/SupportModel.swift` may name them.
- **Pitfall for 00 §6.4**: "The public `trackerapp_supporters` view (027)
  lists only DIDs that support now, `status` always `'active'`: absent
  means not a supporter, and no reader may expect or filter for
  `'inactive'` (24 §4.3)."
- **C-229 (proposed; owners 24, 02, 11, 13)**: `SupportModel` on an
  account change (P9.1) follows 24 §6.7: its row of 02's account-change
  hub (02 C-129) calls `support.accountChanged(to:)` then
  `appStore.refresh()` at `arrived`, once `switchStores(to:)` has bound
  the stores, and `support.forgetToken(of:)` at `leaving` for
  `.signedOut` and `.forgotten`, never for `.switched`; `server`, `token`, `linkedElsewhere` and `activity` start
  over and the re-checks stop, while `offers`, `store` and
  `canMakePayments` are kept and read again; an answer for the account
  left writes nothing (a verify's outcome still decides finishing,
  C-92); a transaction StoreKit delivers while another account is active
  is verified as that account (409 → finished). Reason: one rule for the
  one per-account object 02 §3.10 leaves to its owner, and 13 §1.3 and 02
  §3.10 already point here.
- **C-194 (11's, applied)**: 24 §8.2's link row now opens the legal
  pages through `openLegal` too, so the ruling's surfaces are the
  landing's foot, Settings' About and the Support sheet; add 24 to its
  owners. No other C-new names 24. 11's owner questions I-74 (how
  iOS shows the legal pages) and I-75 (which Terms iOS links) touch
  24 and refine I-48; their defaults (the in-app Safari sheet; Apple's
  standard EULA) agree with 24 §8.2 and §12, which now name them.
- **C-92 (unchanged; a note)**: "an unreachable backend" covers the
  built verify's 401, 500 and 503 answers; the transaction stays
  unfinished.
- **I-48 (still open; a note)**: the privacy page exists in the web app
  (`/privacy`, `src/constants/legal.js`, `POLICY_DATE` December 16, 2026,
  which S0.7 moved from December 14 with its App Store lines and main's
  P9.1 set too), waiting for the owner's review; 11's I-74 and
  I-75 refine it; its "a random ID when
  you open its support options" is narrower than 24 §6.7, which also asks
  for the token when StoreKit reports a tokened subscription (24 §12).
- **README build plan**: tick **S0.7** (built 2026-12-16: 027, 184 checks,
  check-referrals 21; not deployed, 027 not applied) and in its item and
  the "App Store supporters (S0.7)" paragraph read `sql/027` for
  `sql/025`, "184 checks" for "84 checks", and the deploy order as above
  (backend before or with the web, the BEFORE APPLYING query, 027 the same
  day). The item's file list adds `backend/api/stripe/create-checkout-session.js`
  (session-bound), `src/services/supporterService.js`,
  `src/constants/legal.js`, `docs/SETUP.md`, CLAUDE.md and the harness's
  `--stripe appstore`; its check line may read `cd backend && npm install
  && npm run check` (check-push, check-native-auth and check-appstore's
  184) and the web's `node scripts/check-referrals.mjs` (21). The
  paragraph's "a public view (`did`, `status`)" becomes "a public view of
  current supporters only (`did`, `status`)", and the docs table's row for
  24 reads `sql/027`. N6.5 gains 24 §6.7's account-change wiring (its row
  of 02's account-change hub: `accountChanged(to:)` at `arrived`,
  `forgetToken(of:)` at `leaving`; 02 C-129) and K3.8 the §10.1 P9.1 vectors; F7.4 keeps "needs S0.7
  deployed".

## Update log (2026-12-17: PR #174's review, as fixed)

Read against the fixes for PR #174's review (C1, SEC-R1, deploy-1 to
deploy-3, copy-1 to copy-6) in `git diff HEAD` at `f8543f7`:
`sql/027_supporters_apple.sql`, `backend/lib/{supporters,appstore}.js`,
`backend/api/appstore/verify.js`, `backend/env.example`,
`backend/scripts/check-appstore.mjs`, `backend/README.md`,
`src/hooks/useSupportInfo.js`, `src/screens/settings/SettingsRows.jsx`,
`scripts/check-referrals.mjs`, `src/constants/legal.js`,
`docs/SUPPORTERS.md`, `docs/SETUP.md` and `docs/design/data-map.md`. Each
§5 block that quotes a changed file was diffed against it. Run: `cd
backend && node scripts/check-appstore.mjs` → `219/219 checks passed`
(per-group counts from a scratch copy that prints them); `node
scripts/check-referrals.mjs` → `22 passed, 0 failed`; the reviewers'
PGlite runner over `sql/001` to `027` (027 twice) → `178 passed, 0
failed`.

| Section | Change | Rests on |
|---|---|---|
| Header | 219 checks (184 as first built); the review added the claim | the check run |
| §1.2 | C1 beside SEC-2 to SEC-4: a stale verify couldn't claim; the claim fixes it | `verify.js`, `sql/027` |
| §4 | the diagram's verify path adds `trackerapp_claim_entitlement` | `sql/027`, `verify.js` |
| §4.1 | Sandbox row: `APPSTORE_SANDBOX_BADGES` only on a backend with its own Supabase project | `env.example`, `docs/SUPPORTERS.md` |
| §4.2 | verify: an unclaimed purchase applied without a DID, then claimed; a racing account gets 409; a JWS signed before the notification still claims | `verify.js` |
| §4.4 | Ordering: a stale JWS can claim a DID, never a state | `verify.js` |
| §5.1 | rows for 027 (the claim), `supporters.js` (the claim), check-appstore (219), `SettingsRows.jsx` and `useSupportInfo.js` (`supportSheetChoice`), check-referrals (22), `legal.js` (Patreon, the random ID's lines) | `git diff HEAD --stat` |
| §5.2 | the block's `APPSTORE_SANDBOX_BADGES` comment is the built one, and the note says so | `backend/env.example` |
| §5.3 | built note: the claim function and its grants; the header (six objects, PARITY's three pairs and the text check, DEPLOY ORDER in minutes, never the pre-027 backend again, Stripe's resend); 016's table a record, not a rollback path; the `counts` comment; the runner's 178 | `sql/027`, the PGlite run |
| §5.4 | built note: `claimEntitlement`, `liveStore().claim`, the header | `backend/lib/supporters.js` |
| §5.5 | built note: the header's `APPSTORE_SANDBOX_BADGES` line | `backend/lib/appstore.js` |
| §5.7 | built note: `verify.js`'s write (apply without a DID, the claim, the re-read and 409, the stamp only once the claim landed) and its header; the store's `claim`; the table's 200 and 409 rows; the stamp sentence | `backend/api/appstore/verify.js` |
| §5.9 | `supportSheetChoice` and `Manage your support` on `manageStripe`; the working tree's line numbers; check-referrals 22 (21 at S0.7) | `useSupportInfo.js`, `SettingsRows.jsx`, `check-referrals.mjs` |
| §5.10 | 219 checks in nineteen groups; what the review's 35 assert; the table's three new groups, the renamed union group, the live store 9 → 12 | `backend/scripts/check-appstore.mjs` |
| §5.11 | step 1: ahead of the web, and of the merge where an older backend is live with Stripe on; the 503 gap; the Sandbox flag. Step 2: right after the backend is live; never the pre-027 backend again; the resend. Step 5: 016's table a record, not a rollback path | `docs/SUPPORTERS.md`, `docs/SETUP.md`, `sql/027` |
| §9.5 | the policy's random ID sentence as widened, its retention and deletion lines, the short version, Patreon; `POLICY_DATE` unchanged | `src/constants/legal.js` |
| §9.7 | the Sandbox flag only with its own Supabase project | `backend/env.example` |
| §10.2 | 219 checks, nineteen groups, the text checks; check-referrals 22 with `supportSheetChoice` | the runs above |
| §10.4 | step 1: a staging backend needs its own Supabase project | `backend/env.example` |
| §11.1 | S0.7's deploy order; 219 after the review | `docs/SUPPORTERS.md` |
| §11.3 | the review's doc changes; CLAUDE.md's two lines (below) | `git diff HEAD` |
| §12 | I-48: the random ID sentence widened, which covers §6.7's case | `src/constants/legal.js` |

**Checked and unchanged.** §2, §3, §6 to §8 (the iOS sheet offers no
Stripe or Patreon button, so copy-1 doesn't reach §6.4; a 409 still maps
to `.otherAccount`, §6.6), §5.6 and §5.8 (`appstore-db.js`, `stripe.js`
and `api/stripe/*` are unchanged), `account-token.js` and
`notifications.js`, and the §5 code blocks themselves (first drafts kept
for their reasoning; the notes say how the built files differ) apart from
§5.2's one comment. The earlier update logs and verification passes are
history and keep their counts.

**Not re-run.** No Swift (nothing of 24 is in `ios/`); no SQL beyond the
PGlite runner; the App Store sandbox (§10.4) needs a Mac and App Store
Connect.

### For 00, the README and CLAUDE.md

- **Done with this entry** (the lines that state 027's deploy order or
  its write path): 00 §4.7's `sql/027` row (the claim, the only other
  write; 016's table a record, not a rollback path), its
  `backend/lib/supporters.js` row (`claimEntitlement`) and the deploy line
  under the table (right after the backend is live, ahead of the web's
  merge where an older backend is live with Stripe on, never the pre-027
  backend again, `APPSTORE_SANDBOX_BADGES` only with its own Supabase
  project); the README's "App Store supporters (S0.7, built)" paragraph
  and S0.7's item, their deploy order only.
- **Left for their owners (counts):** 00 §4.7's check-appstore row "184
  checks" → "219 checks", its web row "check-referrals: 21" → "22" (and
  `supportSheetChoice`), and the 184 in 00 §1 (line ~171) and its
  session note (line ~3630) if they are meant to be current; the
  README's "has 184 checks" (the S0.7 paragraph), S0.7's check line (184
  and 21) and its session log's "184 checks, the web's check-referrals
  21".
- **CLAUDE.md:** the Supporters paragraph's "written only through
  `trackerapp_apply_entitlement`, which never lets an older event
  overwrite a newer one, nor a future-dated one hold a row" should also
  name `trackerapp_claim_entitlement`, which only fills an unclaimed
  purchase's DID; the Deferred paragraph's "deploy the backend first, then
  apply 027 the same day" should read right after the backend is live,
  never the other way round, never run the pre-027 backend again, and,
  where an older backend is live with Stripe on, deploy the backend ahead
  of the merge.

## Update log (2026-12-17: deployed, 027 applied)

The backend from PR #174 went live with its merge, and `sql/027` was
applied to the shared project minutes after, as
`trackerapp_027_supporters_apple`, in §5.11's order: the BEFORE APPLYING
query listed nothing; 016's table was empty, so no entitlement was
copied; `trackerapp_supporters` reads as a view of `did` and `status`;
anon and authenticated read the view and nothing else, through PostgREST
too (401 on the three private tables, `trackerapp_supporters_016` and
both functions); service_role holds what §5.3 grants. The live 016 table
kept a policy 027 doesn't name (`Active supporters are public`, from the
never-merged `trackerapp_025_review_fixes`): inert without a privilege,
`docs/SETUP.md` §1 says why. No Stripe, App Store or Patreon settings
are on the live backend yet, so nothing writes entitlements and the
web's Support row stays hidden.

| Section | Change | From |
|---|---|---|
| the update note under the title | deployed, 027 applied | this run |
| §0 | the Server bullet "built and deployed, 027 applied"; the Plan bullet's S0.7; the closing bullet's backend half "is deployed" | this run |
| §5.11 | the state: steps 1 and 2 done on the shared project; step 2's rule binds from here; step 3 waits on F7.4 with the `APPSTORE_*` settings | this run, `docs/SETUP.md`, `docs/SUPPORTERS.md` |

No vector, code block or count changed. Carried into 00 §4.7's deploy
line, the README's status line, S0.7's paragraph and item, `docs/SETUP.md`,
`docs/SUPPORTERS.md` and CLAUDE.md's Deferred paragraph.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Read with `git diff 2ac5180 9c1794f` (#177) and `git diff 3ecea517 7ad3c23e` (#176) on every web
file this spec cites. Three moved: `src/constants/legal.js` (#176's Books and films lines, below),
and `scripts/preview/shoot.mjs` and `scripts/check-preview-social.mjs` (the pace and library
variants; neither touches `--stripe` or a supporter fixture: `grep -i 'stripe\|support\|patreon'`
on both diffs finds nothing). The supporter code (`backend/api/stripe/*`, `backend/api/appstore/*`,
`backend/lib/supporters.js`, `appstore.js`, `appstore-db.js`, `sql/027`, `supporterService.js`,
`useSupportInfo.js`, `SettingsRows.jsx`, `SupporterBadge.jsx`) is unchanged in both, so no vector,
code block or count moved. #176's scroll edges reach the support sheet only through 10's sheet
(`SheetScaffold`), which is 10's to carry. `POLICY_DATE` is `December 17, 2026` at `3ecea517` and
`7ad3c23e` (`grep` on both), as it was on this branch.

| Section | Change | From |
|---|---|---|
| the update note under the title | Update (2026-12-17, web `7ad3c23`): the spec follows the web at `7ad3c23` | this log |
| §1.1 (after the file table) | Update (2026-12-17, web `7ad3c23`): S0.7's changes are on main since #174's merge (`3ecea517`), not "this branch" | `git log` (`3ecea517` is #174's merge) |
| §9.5 | Update (2026-12-17, web `7ad3c23`): the `POLICY_DATE` history: #174's merge brought the lines to main, and #176 added "**Books and films:** …" (What you save in your account) and "**Bookhive and Wikidata:** …" (Services we rely on) and changed the terms' Other services ("… such as your account host, Bluesky, Bookhive and Popfeed. …"), verbatim; the date stays `December 17, 2026`; no supporter line changed | `src/constants/legal.js` at `7ad3c23` (lines 47, 91, 153; `POLICY_DATE` line 20); `git diff 3ecea517 7ad3c23e -- src/constants/legal.js` |
| §12 I-48 | Update (2026-12-17, web `7ad3c23`): `POLICY_DATE` `December 17, 2026` on main since `3ecea517`, still so at `7ad3c23` | as §9.5 |
| §9.5 | Reconcile (2026-12-17, web `7ad3c23`): **The label's other rows** are 25 §10.4's, and the App Privacy answers and the manifest are both lists together; among them **Search History** for 14's book and film search (collected, not linked, App Functionality, not tracking; `NSPrivacyCollectedDataTypeSearchHistory`, `Linked` false), declared by the default of I-12's third item while the owner's confirmation is pending | packet (r00); 00 I-12 (third item), C-80 and §2's privacy manifests row; 25 §10.4, §12; `catalogService.js` (no account, no key, never the backend); 14 §0 item 7, §2.8; Apple's `NSPrivacyCollectedDataType` reference (fetched 2026-12-18) |
| §9.5 | Critic (2026-12-18): Search History is declared once the owner confirms I-12's third item (default: declare it, not linked), as 00 §2's privacy manifests row and C-80 say; until then its dictionary waits in the manifest's XML comment (25 §10.4) | 00 §2's privacy manifests row, C-80, I-12 (binding); 25 §10.4, §12; critic findings F2, F36 |
| For 00 and the README | Critic (2026-12-18): the Search History bullet says 00 carries it as declared once the owner confirms I-12's third item, not by its default while pending | 00 §2's privacy manifests row, C-80; F36 |
| §9.5, For 00 and the README | Critic (2026-12-18): F7.3 settles I-12's label confirmations with the owner, so Search History's dictionary waits in the manifest's XML comment until the owner confirms, and with no answer by F7.3 it goes in on its default (declared, not linked; 00 C-80) | 00 C-80 and §2's privacy manifests row (binding); README step 5 and F7.3; 25 §10.4, §12; third-pass findings H10 and H2 (24's part; one point, applied once) |

### For 00 and the README

- No new Swift file, suite, ruling or owner question from 24, and no build-plan change.
- I-48 stays open with its default. The owner's review of the policy now also covers #176's two
  items and the terms' Other services (14's and 11's to quote; 24 only records the history).
- Search History (I-12's third item; 00 C-80 and §2's privacy manifests row carry it): declared
  once the owner confirms it (default: declare it, not linked); until then its dictionary waits
  in the manifest's XML comment, and with no answer by F7.3 it goes in on its default (00 C-80,
  as 00 §2's privacy manifests row and the README's F7.3 say). 25 §10.4 holds the label's row
  and the manifest's dictionary, 25 §12 the question, and 24 §9.5 points there.
  24's Purchase History row is unchanged. 14 §0 item 7 and §2.8 say what the searches send.
- README: S0.10's 24 item (the `POLICY_DATE` history, §9.5) is carried.

## Update log (2026-12-25: as built)

Built (README K3.8, N6.5, S0.7's app half) and driven with Xcode's local App Store;
Apple's own purchase, Restore and Manage sheets have never been seen, and no
sandbox account has been used. Corrected in place: §3.4, §7.4, §7.5, §8.3, §8.6. The
rest, where this spec and the files differ:

| Section | As built |
|---|---|
| §3.4 | the review notes to paste are in `docs/ios/app-review.md`; a sandbox purchase lights the badge for the buyer alone |
| §6.1 | `Util/Social/SupportStatus.swift` was not written: its reading is part of `SupportModel` |
| §6.4 | an active answer with no `sources` counts as its `source`; a provider the app doesn't know reads as `web`; support that counts is looked at first, whatever else is so; a subscription not yet known to be this account's reads the pitch; how one ended is told only of this account's own; tokens compare ignoring case |
| §6.7 | `SupportModel(…)` takes its parts in an `init`; `readStatusTwice()` is the read when a page opens (now, and 3 s later); `signedOut()` keeps the plans and `canMakePayments`; a verify that lands drops a status read sent before it |
| §7.3 | `status(for:)` can answer an empty list instead of throwing, so both fall through to `Transaction.currentEntitlements`, then a transaction handed over since launch, and end in `.none` once the App Store has said what it sells; `Transaction.unfinished` is settled at every refresh with someone signed in |
| §8.2 | the reading and the notes are 13/600, the web's CSS (`SheetNote`); VoiceOver starts at the title, as in every sheet; the terms and the policy open over the sheet by UIKit, since a `.sheet` round a `SheetScaffold` spoils its height |
| §8.3 | Manage is `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`, which can fail and so be said to |
| §9.5 | no part of the privacy manifest waits in a comment (00 §2) |
| §9.6, §10.3 | the tests buy with `buyProduct`, never `Product.purchase`, which in a test isn't local; Cancel, the errors and `.pending` come from the test's closure |
| §10.1 | the re-checks' timers are `StoreTimers` (`ManualStoreTimers` in tests) |

## Update log (2026-12-26: Delete account)

00 I-110 settled, C-258; `docs/design/account-deletion.md` §9.6, §10, §13.6.
Here: a purchase whose account deleted its data (§4.2, §5.7). As built:

- `SupportSheetState` has `unclaimed`, drawn before `linkedElsewhere`:
  "This Apple Account pays for support that isn’t linked to an account. Restore
  it to this one?" with Restore, which sends `claim: true`.
- The status also answers `billing`, `[{ provider, renews, until }]`: what goes
  on billing the account, for Delete account's lines. An App Store subscription
  can't be cancelled by us; both apps say so before and after.
- `sql/028_account_deletion.sql` takes `trackerapp_apply_entitlement` up with
  one line about `did`: run it again after any rerun of `027`.

Restore after a deletion has only met the fakes, never Apple's sandbox.

## Update log (2027-01-01: full access without paying, web D-55)

`sql/037_full_access.sql` adds the provider `grant` and the view
`trackerapp_anisota_members`; `trackerapp_supporters` has both, for accounts
that are here. The status's `source` and `sources` may say `anisota` or
`grant`. Here: §3.6, §8.3 and 00 C-322 (`SupportSheetModel.otherSupport`,
`withoutPaying`, `rowValue`; `SupportReading.via`). After any rerun of `027`,
run `037` again.
