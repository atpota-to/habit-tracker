# The iOS app (SwiftUI, iOS 27)

A complete native port of the web app (Concept D) to iPhone and iPad, plus
five things only the native app has:

- **Apple Health**, synced both ways with trackers (20-healthkit.md), behind
  a clear opt-in flow: figures stay on the device unless you copy a
  tracker's figures into your account, and sensitive types never leave it
  (25-health-opt-in.md).
- **App Intents**: Shortcuts, Siri phrases, Spotlight, three Control Center
  controls, home-screen widgets and a Live Activity for the running timer
  (21-appintents-siri.md).
- **Apple Intelligence** through the on-device Foundation Models framework,
  always as suggestions you confirm (22-foundation-models.md). v1 ships only
  I-17's default set (shaping a typed idea into a tracker, suggesting a
  check-in question); log in words, weekly reflections and the rest are
  specified and wait for I-17.
- **Check-in reminders** as local notifications, so check-in times never
  leave the device (decision A5).
- **Supporting the app** with an App Store subscription through StoreKit
  (24-supporters-storekit.md). The web keeps Stripe and Patreon.

**Status (2026-12-18): the specs follow the web app at `d56a583` (main,
with #177, #176 and #179 carried), and the backend as built; TrackerKit
is started.** `d56a583` is `7ad3c23` plus #179 (2026-12-18: `routeParse.js`
reads GPX with a linear scanner in place of `parseGpx`'s expression),
which only 09 reads. `7ad3c23` is main after #176 (P10, D-31: Books and
Films kept in Bookhive's and Popfeed's own records, and the scroll
edges), which came after #177 (P9.2 and P9.3, D-30: a goal's plan, its
checkpoints and the pace) and #175, all on 2026-12-17. Built on
Linux (PR #174): the two backend changes (S0.5, S0.7; deployed with
#174's merge on 2026-12-17, `sql/027` applied minutes after), the
package and data halves of Phase 0 (S0.2, S0.4), and Phase 1 (K1.1 to
K1.4): 259 tests in 30 suites, no warnings. Then, on 2026-12-17, the export
tool's routes part (S0.8) and Phase 2's first items (K2.1, K2.1a, K2.1b,
K2.1c: dates and durations, units and figures, workouts and routes, the
GPX and FIT readers): 480 tests in 45 suites; and at the merge of main
(`42a9fe7`), #177's goal plan in the model and `Dates.dayStamp` and
`stampDay`: 487 tests in 45 suites. Then, on 2026-12-18 (`cbf4c1d3`),
K2.2's wave 1 (04 §4 steps 5 to 7: the streak and rate metrics, the
rollup parser, analytics and game analytics): 603 tests in 49 suites, no
warnings; and the same day (`8075ecc8`), wave 3 (04 §4 steps 8 to 10: the
goal engine, a goal's pace and checkpoints, a project's pace, the goal's
words and the goal form): 737 tests in 54 suites, no warnings; with the
docs fold's two pins (01 §4.2's negative zero, 04 §2.21.6's Start again
on a today that doesn't parse), 738 tests in 54 suites, no warnings.
There is no app, widget or Xcode project yet.
The specs were first written from the source at `80b1978` (2026-10-19),
brought up to `71efad6` (main after PR #164) on 2026-11-22, to `ddecb23`
(PRs #163 and #166 to #169: Phase 8, write access, motion, the legal pages)
on 2026-12-16, to `2ac5180` (main after #173's P9.1, the sign-in and
several accounts, and #172) on 2026-12-17 with what the build found, and to
`7ad3c23` the same day: the merge of `42a9fe7` brought #177's own edits to
01, 04, 05 and 06 and #175's fixes in 03, 09 and 10, and then the rest of
#177 ([S0.9](#phase-0--setup)) and all of #176 (S0.10) were carried, with
a new spec, 14; and to `d56a583` on 2026-12-18, the merge of #179 carried
into 09, the one spec that reads its files.
Phase 8 brought three new specs, 07, 08 and 09, and Phase 10 one, 14
(Books and films). Every spec ends with update logs saying what changed,
which web files it now follows and which vectors were recomputed; each
log's "For 00 and the README" list was folded into 00 and this file:
for `7ad3c23` on 2026-12-17, with what K2.2's wave 1 found folded in the
same pass, and last for what K2.2's wave 3 found, on 2026-12-18.
The first pass: the specs were written from the web app's source in full, then each one was
checked against that source (and against Apple's documentation for the
research files) and corrected in place: about 5,600 claims checked and about
250 corrections. 24 and 25, written the same day for the owner's two
decisions (I-6, I-12), each had a second, adversarial pass: 254 more claims
checked, 79 corrections. Every spec ends with its own verification log.

## Next session: start here

1. Read `port/00-conventions.md` §0 to §3 and §5 to §7 (about 2,300 lines).
   It is **binding**: where any other spec disagrees, it wins. It fixes the
   repository layout, the targets and identifiers, the core types, the
   renames (§5), the concurrency rules (§6) and 239 cross-spec rulings (§7,
   C-1 to C-239).
   Keep §4 (every file's path and owner, plus the backend, SQL and web files
   in §4.7) and §8 (owner decisions) open as lookups. A new ruling takes
   the next free number, 240, and a new owner question 110.
2. On a Mac, read this file's [Mac setup](#mac-setup) and do Phase 0's Mac
   items (S0.1, S0.2's Mac half, S0.3, S0.6). In a Linux session, read
   [TrackerKit on Linux](#trackerkit-on-linux). K2.2 is built: wave 1
   (04 §4 steps 5 to 7, `Metrics`, `Rollup`, `Analytics` and
   `GameAnalytics`) and wave 3 (steps 8 to 10, `GoalEngine` with
   `goalSeriesDays`, `GoalPace`, `Pace`, `GoalText` and `GoalForm`). The
   next items there are, as the build plan and 04 §4 order them: K2.3
   (04 §4 steps 18, 19 and 21, none of which reads the goal stack); then
   K2.4 (steps 13 to 17: the rest of wave 3, steps 13 and 15, with 14,
   16 and 17); then K2.4a (wave 4: steps 11, 12 and 20 with 08's
   `FieldPrivacy` and 07's `TrackerMetrics`), K2.4b (Books and films'
   model) and on through Phase 2; and K2.2's one open check, the
   Final_Sigma audit of TrackerKit's other `lowercased()` calls (K2.2's
   Left, 00 §6.4 pitfall 81). No spec carry waits first: every spec
   follows `d56a583` (00 and 09 name it; the others name `7ad3c23`, and
   #179 changed nothing they read: 00's Web baseline).
3. Take the first unchecked item in the [build plan](#build-plan). Each item
   names the spec sections it builds from; read those sections and the JS they
   cite before writing Swift. The JS is the ground truth for behaviour (at
   `d56a583`; if main has moved on, run `git diff d56a583 main -- <the
   files the section cites>` first and carry any change into the spec, as
   S0.9 and S0.10 did and the merge of #179 did into 09), except
   where 00 §7 or §8 records a deliberate deviation (for example C-12, C-43,
   C-45, C-60, I-41(a)); the artboards (`docs/design/artboards/png/`) are the
   ground truth for looks.
4. Never block on an open owner question: `00-conventions.md` §8 (I-1 to I-109)
   gives each one a default the build proceeds on. I-6 and I-12 are decided
   (24 and 25 specify them).
5. The `7ad3c23` round raised one owner question, I-109, and a third
   confirmation inside I-12 (Search History), and left the other points
   below for the owner, not numbered in 00 §8; the build follows each
   default:
   - **I-109, a goal's spec text round trip** (05 §2.8.4). The web's
     `goalLine` writes `overall` but never `current`, `countFrom`,
     `startDate` or `checkpoints`, so a total over a period comes back
     counting every entry and a goal counting from its start comes back
     counting everything; should `goalLine` write them, and should
     `spec.js` say what it loses? Default: the port keeps the web's
     behaviour (the web has no screen that parses spec text, and 22's
     `IdeaSpec` writes `current` on a total over a period). An answer
     other than the default changes both apps together.
   - **Search History on the App Privacy label**, I-12's third
     confirmation (00 §8): whether the book and film searches (a title
     sent from the device to Bookhive or Wikidata with no account, 14
     §2.8) count. Default: declare it, not linked, App Functionality, not
     tracking. It is declared once the owner confirms (C-80, 00 §2's
     privacy manifests row); until then its manifest dictionary sits in
     an XML comment of its own in 25 §10.4, as the user-content types'
     (I-12's first confirmation) sit in theirs. 25 §10.4 holds the row, 25 §12 the question; 24 §9.5
     points there. It blocks nothing: F7.3 settles I-12's label
     confirmations with the owner, and with no answer by then the
     dictionaries waiting on I-12 in 25 §10.4's XML comment go in on
     their defaults (C-80).
   - **Someone else's Books or Films tracker** reads as a connected
     amount (`What it tracks` · `An amount`), with no `Kept in` row and no
     shelf or diary, signed in and out; Track this too copies the
     connection, so the copy counts your own shelf or diary from now.
     Default: the web's (14 §11 item 1, 12 §12.4).
   - **Home's `+ Log` picker** leaves Books and Films out (their row's one
     tap and the page's foot open the library sheet), and Today shows one
     with no goal only once something counts today. Default: the web's
     (14 §11 item 2, 11 §3.5, §8.1).
   - **A hand-built connection that matches a library's** (Bookhive's
     finished books, Popfeed's diary of movies) becomes a Books or Films
     tracker with no flag, and its settings lose Disconnect. Default: the
     web's (14 §11 item 3, 12 §10.9).
   - **The flow's hint arrow** above a foot. Default: not drawn; the scroll
     indicators flash when a step opens, and the web's numbers are kept
     in case the owner wants it (10 §6.5).
   - **What Siri says** for a library tracker reached by a stale id: 21's
     `IntentFailure.connected` line. Default: 21's, its apostrophe curled
     (14 §11 item 4, 21 §7, §7.1).
   - **Posters and TMDB.** Default: no poster, the glyph on its tint,
     until the owner picks a source (14 §11 item 5; the web's own
     question, spec §10.34). 14 §11 items 6 to 10 follow the web's other
     choices.
   Web faults found on the way are in
   [Web faults for the owner](#web-faults-for-the-owner).

## The specs

| File | What it covers |
|---|---|
| `port/00-conventions.md` | **Binding.** Layout, targets, entitlements, core types, file ownership, renames, concurrency rules, cross-spec rulings, owner decisions |
| `port/01-model.md` | Every lexicon as raw-JSON records with typed lens views; rkeys, TIDs, SHA-256/base32, scale, local days, spaces URIs, JS number and date semantics |
| `port/02-store.md` | `trackerStore.js` and the other stores: state, every action, the outbox, snapshots, load and flush, the running clock, spaces, connections, auto-share |
| `port/03-services.md` | The BFF client and sign-in state machine, several accounts on one device, write access, every service, PostgREST queries, public Bluesky calls, the native sign-in backend change as built (S0.5), local reminders |
| `port/04-utils-core.md` | Check-ins (schedules, seeded random moments, flow, merge), goals and the pace toward them (P9.2, P9.3), metrics, analytics, rollups, leveling, time, datasets, projects, games, journal |
| `port/05-utils-trackers.md` | Tracker drafts and forms, settings, the spec parser, presets, glyphs, Home model, boards and tiles, charts, connections, export, first run, You |
| `port/06-utils-social.md` | Feed, friends, groups, spaces, challenges, engagement, moderation, notifications, profile, referrals, rich text facets, share text, OG links, permalinks |
| `port/07-utils-units-metrics.md` | Units, figures and measured records (P8.1); metrics on a tracker and their editor's model (P8.2) |
| `port/08-utils-privacy-areas.md` | Private form columns and their parts, the row locks (P8.3); Areas, their private parts and the area templates (P8.4, P8.7) |
| `port/09-utils-workouts-routes.md` | Workouts (P8.5, P8.7), routes, reading GPX and FIT files, and the import's model (P8.6) |
| `port/10-design-system.md` | Tokens in light and dark, the seven labels, type, shape, motion, layout, the scroll edges, icons, accessibility, every primitive as a SwiftUI view |
| `port/11-screens-home-checkin.md` | Shell, gate and router; Home; the check-in and its summary; check-ins and reminders; the log sheet; first run; landing; sign in and the Accounts sheet; the legal pages |
| `port/12-screens-trackers.md` | Trackers list and board, areas and an area's page, custom boards, a tracker's page and each substrate's parts (a workout's route and its import from a file), settings, New tracker |
| `port/13-screens-social-you.md` | Friends, profiles, moderation, notifications, groups and challenges, leaderboard, achievements, You, Settings and its sheets |
| `port/14-books-and-films.md` | Books and films (P10, D-31; owner 14): `library.js`'s model, the catalogue and library services, the library store, the sheets' models, the shelf and the diary on a Books or Films tracker's page, the book and film sheets, the cover, and the rules for writing Bookhive's and Popfeed's own records |
| `port/20-healthkit.md` | HealthKit on iOS 27, the two-way sync engine (echo-proof), the type mapping, workouts from Apple Health, privacy and App Review |
| `port/21-appintents-siri.md` | App Intents on iOS 27, entities, the intent set, App Shortcuts and Siri phrases, Spotlight, widgets, controls, the Live Activity |
| `port/22-foundation-models.md` | Foundation Models on iOS 27, the features, schemas and tools, errors, fallbacks when the model is unavailable |
| `port/23-swiftui-xcode27.md` | Xcode 27.1 / Swift 6.4 facts, the XcodeGen `project.yml` (validated with XcodeGen 2.46.0), Swift 6 pitfalls, the SwiftUI APIs the port uses |
| `port/24-supporters-storekit.md` | I-6 decided: supporting the app through StoreKit 2 subscriptions; App Review 3.1.x; the backend as built (S0.7), `sql/027` and App Store Server Notifications V2; the TrackerKit halves and the Support sheet's exact copy; App Store Connect and the sandbox run-through |
| `port/25-health-opt-in.md` | I-12 decided: the Apple Health opt-in flow; where figures go, sensitive types, every entry point and its exact copy, the consent gate (`HealthGate`) and device file, App Review, privacy label and manifest |

Each screen spec quotes every user-visible string verbatim and lists the
store actions and utils a screen calls.

**Test vectors** (computed by running the JS) are in 01 §6, 02 §5, 03 §5,
04 §5, 05 §5 (fixtures in §5.0), 06 §5 (environment in §5.0), 07 §5,
08 §5, 09 §5, 10 §3.7 and §13, and 14 §5 (environment in §5.0);
24 §6.8 and §10 and 25 §9.6 have their own (24 §6's Swift and its 16 tests
were compiled and run on Linux while the spec was written; they are not in
`ios/` yet: K3.8).
Test suites and their folders are listed in 00 §4.6. JSON fixtures come only
from `ios/Tools/export-trackerkit-data.mjs`, written into
`Tests/TrackerKitTests/Fixtures/` (C-57); the route and workout-file
fixtures come from its routes part (S0.8; C-149, C-178). Every suite pins
`Europe/London` and `en_US` unless a vector names another (00 §4.6); 14's
library suites pin `America/Los_Angeles`, check-library's own zone (14
§5.0).
`LexiconFixtureTests` reads `<repo>/lexicons/` in place (C-51, which
overrides 01 §6.14's copy), and `SourceLintTests` finds `Sources/` by the
same walk up from `#filePath` (C-117).

## Architecture in one page

Fixed in `00-conventions.md` §0 (A1 to A6):

```
ios/
  project.yml                 XcodeGen spec (source of truth) -> Tracker.xcodeproj (committed)
  Config/                     xcconfigs (backend URL, Supabase URL + anon key, web origin, terms and privacy URLs),
                              plists, entitlements, the StoreKit test configuration
  Tools/                      Node generators: tokens, the collation tables, icons, presets/emoji JSON, test fixtures
  Packages/TrackerKit/        one SwiftPM package
    TrackerKit                the core: models, utils, network, services, store. Foundation,
                              FoundationNetworking, Observation and Synchronization (Mutex only,
                              C-78), so it builds and tests on Linux too
    TrackerIntents            App Intents, entities, snippets, Live Activity attributes
    TrackerIntelligence       Foundation Models types, tools, sessions
  Tracker/                    the app: App/ DesignSystem/ Screens/ Platform/ Resources/
  TrackerWidgets/             widgets, the three controls, the Live Activity
  TrackerTests/ TrackerUITests/   Xcode-only test targets (App Intents tests, evals, accessibility audits)
```

- **Records** are stored as raw JSON with typed views over them, so fields
  the web app writes and the iOS app doesn't know survive a round trip.
- **The store** is one `@MainActor @Observable TrackerStore` with the web
  store's action names and the same outbox keys (`did::collection::rkey`, or
  `did::space::collection::rkey` for a record in a space; 02 §2.3). It keeps
  the same retry and drop rules, and a JSON snapshot for an instant cold
  launch. Offline works exactly as on the web.
- **Sign-in goes through the existing BFF.** The app first calls
  `GET /oauth/login?handle=…&redirect_uri=<the callback>` with
  `Accept: application/json` to get the `authUrl`, so errors show in the
  app. `ASWebAuthenticationSession` then opens that `authUrl`. The BFF
  callback ends at `<the callback>?session=…&did=…` (03 §2.5, §3.4). The
  callback is a claimed https address in a release build (I-61, once the
  owner sets it) and `to.atpota.tracker://oauth/callback` otherwise: the
  Debug default and the fallback, with the account's consent page forced
  (C-135). Each account's session token is kept in the Keychain under the
  App Group access group, so intents and widgets can call the API. The app
  never holds OAuth tokens.
- **Several accounts on one device** (P9.1, D-29; 03 §2.2a). One account is
  active. A switch rebinds the same stores to the other account in process,
  where the web reloads (C-127), and one hub tells every module of the
  change (`Tracker/App/AccountChangeHub.swift`, C-129).
- **Books and Films** (P10, D-31; 14) keep their records in Bookhive's and
  Popfeed's own collections in the account's repo. The app reads them
  when a page or a sheet opens, and writes them over the network, never
  the outbox, changing only what the sheet edits, keeping every field it
  doesn't know and naming the version it replaces (`swapRecord`), after
  asking for those collections' write access (C-132). The searches go
  from the device to Bookhive and Wikidata, never through the backend.
- **Two server changes, nothing else.** The lexicons, the AppView tables
  and every endpoint are reused as they are, except the native redirect and
  App Store supporters (below; every file is in 00 §4.7). Apple Health needs
  no server change, and Books and Films none of their own (the backend's
  scopes for Bookhive's and Popfeed's collections came with #176).
- Bundle id `to.atpota.tracker`, widgets `to.atpota.tracker.widgets`, App
  Group `group.to.atpota.tracker`. The display name reads
  `$(TRACKER_DISPLAY_NAME)` (default "Tracker") until the app has a name
  (I-2, D-14).

### The two backend changes

Both are built (PR #174), checked, and deployed with #174's merge on
2026-12-17; each still waits on settings only the owner can give (below).

**The native redirect (S0.5, built).** An app's address has no web origin,
so `isAllowedFrontend` never matches one; `backend/lib/config.js`'s
`nativeRedirectKind` lists native addresses instead, matched as exact
strings (03 §2.5). There are two kinds. `NATIVE_HTTPS_REDIRECTS`, a claimed
https address on a domain the app holds as an associated domain, is the one
to use. `NATIVE_REDIRECT_URIS`, the private-use scheme
`to.atpota.tracker://oauth/callback`, is the fallback, off unless set: any
app can claim a scheme, so a scheme sign-in forces the account's consent
page (`prompt=consent`) and is refused with 400
`NATIVE_CONSENT_UNSUPPORTED` when the account's server can't show one.
`login.js`, `callback.js` and `step-up.js` take both kinds (step-up for
03's write access), and their redirects are 307s (`res.redirect`).
`backend/scripts/check-native-auth.mjs` has 262 checks (03 §5.15). Left for
the owner, before A4.4: the https address and its
`apple-app-site-association` file (I-61, I-100) and the environment
variables on the deployed backend.

**App Store supporters (S0.7, built).** 24 §5: `sql/027_supporters_apple.sql`
keeps every subscription as a private entitlement row and turns
`trackerapp_supporters` into a public view of current supporters only
(`did`, `status`), so Stripe and the App Store both light the badge (it
also stops anon reading Stripe customer ids); three `/api/appstore/*`
endpoints verify purchases and take App Store Server Notifications V2; the
Stripe webhook moves onto the same table, and checkout is bound to the
session's DID. `backend/scripts/check-appstore.mjs` has 219 checks (184 as first built).
Deployed with #174's merge on 2026-12-17, and `sql/027` applied minutes
after the backend went live (its BEFORE APPLYING query listed nothing);
never run the backend from before 027 again (24 §5.11: the old backend
after 027 loses Stripe events). Left for the owner before N6.5's sandbox
run: the `APPSTORE_*` settings (24 §5.2).

## Mac setup

Requirements (23 §2): **Xcode 27.1 or later** (ships Swift 6.4; the Xcode
27.2 RC is out), on Apple silicon, with the iOS 27 simulator runtime. Use
**macOS 27** if you can: the package declares `.macOS(.v27)`, so
`swift test` on the Mac needs a macOS 27 host. On Tahoe 26.6+, run the
package's tests on a simulator instead (below).

```sh
sudo xcode-select --switch /Applications/Xcode.app && sudo xcodebuild -license accept && xcodebuild -runFirstLaunch   # 23 §2.2
xcodebuild -downloadPlatform iOS
xcrun swift --version            # expect Swift 6.4.x
brew install xcodegen            # `xcodegen --version` must print 2.46.0 (the version Linux sessions build)
brew install node@22 fonttools   # Node 22: the specs' vectors and fixtures were generated with it
export PATH="$(brew --prefix node@22)/bin:$PATH"
```

Work in a **Claude Code Desktop local session** with this repo as the project
folder. Its iOS Simulator pane lets Claude build, launch, tap through and
screenshot the app; cloud sessions can't reach a simulator.

**Fonts.** iOS needs static TrueType files (10 §4.1). Make them from the
variable fonts in `google/fonts`:

```sh
mkdir -p ios/Tracker/Resources/Fonts ios/Tracker/Resources/Licenses && cd ios/Tracker/Resources/Fonts
base=https://raw.githubusercontent.com/google/fonts/main/ofl
curl -fsSLo Gabarito-VF.ttf "$base/gabarito/Gabarito%5Bwght%5D.ttf"
curl -fsSLo RethinkSans-VF.ttf "$base/rethinksans/RethinkSans%5Bwght%5D.ttf"
curl -fsSLo ../Licenses/OFL-Gabarito.txt "$base/gabarito/OFL.txt"
curl -fsSLo ../Licenses/OFL-RethinkSans.txt "$base/rethinksans/OFL.txt"
for w in 700:Bold 800:ExtraBold; do
  fonttools varLib.instancer Gabarito-VF.ttf wght=${w%%:*} --update-name-table -q -o Gabarito-${w##*:}.ttf; done
for w in 400:Regular 500:Medium 600:SemiBold 700:Bold 800:ExtraBold; do
  fonttools varLib.instancer RethinkSans-VF.ttf wght=${w%%:*} --update-name-table -q -o RethinkSans-${w##*:}.ttf; done
rm *-VF.ttf
```

This was run in the Linux session to check it. The PostScript names come out
as `Gabarito-Bold`, `Gabarito-ExtraBold`, `RethinkSans-Regular`,
`-Medium`, `-SemiBold`, `-Bold`, `-ExtraBold`, matching 10 §4.1. The licence
names are the ones `AcknowledgementsView` reads (C-79). Rethink Sans's digits
are already fixed-width. Gabarito's are proportional, but the font has
`tnum`, so big numbers in Gabarito need `.monospacedDigit()`.

**Config** (after S0.2). Copy `ios/Config/Local.xcconfig.example` to
`Local.xcconfig` (gitignored) and set:

- `TRACKER_BACKEND_URL`, the same value as the web's `VITE_BACKEND_URL`.
- `TRACKER_SUPABASE_URL` and `TRACKER_SUPABASE_ANON_KEY`, the same values as
  `VITE_SUPABASE_*`.
- `TRACKER_WEB_APP_URL`, the web app's deployed origin (the backend's
  `FRONTEND_URL`). A Release build fails without it (C-35).
- `TRACKER_PRIVACY_POLICY_URL`, the privacy policy page the owner publishes
  (I-48's default: `{TRACKER_WEB_APP_URL}/privacy`). A Release build fails
  without it (24 §9.2). `TRACKER_TERMS_URL` already defaults to Apple's
  standard EULA; change it only if I-48 says so.
- `DEVELOPMENT_TEAM`, your team id, which device builds need (00 §1.3
  edit 2).
- `TRACKER_OAUTH_CALLBACK_URL`, the sign-in's callback (00 §1.4). It
  defaults to the scheme `to.atpota.tracker:/$()/oauth/callback`. A release
  build sets the https address once I-61 is answered, character for
  character the backend's `NATIVE_HTTPS_REDIRECTS` entry (C-135).
- Optional: `TRACKER_BOOKHIVE_URL` and `TRACKER_WIKIDATA_SPARQL_URL`, the
  web's `VITE_BOOKHIVE_URL` and `VITE_WIKIDATA_SPARQL_URL`. Unset or empty,
  they read as `https://bookhive.buzz` and
  `https://query.wikidata.org/sparql` (03 §3.2).

In an xcconfig, `//` starts a comment, so write URLs as `https:/$()/host`
(00 §1.4).

## TrackerKit on Linux

The core package builds and tests on Linux with the Swift 6.4.1 toolchain;
everything in `ios/` so far was built that way (Ubuntu 24.04). Data-layer
work can run in a cloud session alongside UI work on the Mac.

**Install** (or put these two lines in the cloud environment's setup
script):

```sh
curl -fsSL https://download.swift.org/swift-6.4.1-release/ubuntu2404/swift-6.4.1-RELEASE/swift-6.4.1-RELEASE-ubuntu24.04.tar.gz | tar xz -C /opt
ln -sf /opt/swift-6.4.1-RELEASE-ubuntu24.04/usr/bin/* /usr/local/bin/
swift --version                  # expect Swift version 6.4.1
```

From a Mac, run the same tests in Docker:

```sh
docker run --rm -v "$PWD":/w -w /w swift:6.4.1 swift test --package-path ios/Packages/TrackerKit --scratch-path /tmp/tk
```

**Run**, from the repo root:

```sh
swift test --package-path ios/Packages/TrackerKit          # 738 tests in 54 suites today

# a clean build has no warnings: prints nothing
rm -rf /tmp/tk && swift build --package-path ios/Packages/TrackerKit --scratch-path /tmp/tk --build-tests 2>&1 \
  | sed 's/\x1b\[[0-9;]*m//g' | grep -E ' (warning|error): '

# the exporters (Node 22): a second run says "0 written" or "unchanged"
node ios/Tools/export-trackerkit-data.mjs
node ios/Tools/export-tokens.mjs
node ios/Tools/export-collation.mjs
```

Re-run an exporter when a JS module it reads changes, and commit what it
writes (`ios/Tools/README.md` lists each tool's inputs). The collation
tables come from the running Node's ICU (78.3 today), so a Node upgrade can
change them.

**Zone data.** Swift 6.4.1's Foundation on Linux bundles tzdata 2025b,
where Node 22 carries 2026e, so an instant after a zone's rules changed
in between reads a different offset, and so perhaps a different local
day, on Linux than in Node. An hourly sweep of Foundation's 443 zone
ids, 1900 to 2030, finds (00 §4.6): `Africa/Casablanca` and `El_Aaiun`
from 2026-09-20 (Node +00, Foundation +01), `America/Vancouver`,
`Edmonton`, `Inuvik` and `Winnipeg` each winter from 2026-11-01 (04
§2.12.1), `Europe/Chisinau` for an hour at each clock change from 2022,
`Europe/Dublin` from 1925-09-20 to 1925-10-04, `Asia/Tehran` on 26 and
27 May 1979, `America/Bogota` on 2 and 3 May 1992, `America/Tijuana` in
1953 and 1961 to 1975, and the links to them (`America/Yellowknife`,
`Rainy_River`, `Santa_Isabel`). A suite pins those zones and dates only
by `TimeZone.timeZoneDataVersion`, as `DatesTests.stampDayRows` does; what a
differential run against Node finds there is zone data, not
code. On a device the zone data is the system's. Also on Linux (a Mac is
unchecked): `DateFormatter` traps (SIGILL) for a backward-link zone id
such as `America/Godthab` or `Asia/Calcutta` (`America/Nuuk` and
`Asia/Kolkata` work), so `DateWords`, and `Analytics.bucketLabel` through
it, crash there; tests pin canonical ids (a K1.1 follow-up, below).

**What still needs a Mac:** Xcode 27.1 and the app, widget and test targets;
generating and committing `Tracker.xcodeproj` (XcodeGen 2.46.0 itself also
builds and runs on Linux: `swift build -c release` in a clone; set `USER`);
the simulator and every screen check; the package's tests on the iOS
runtime (S0.6); App Intents metadata, StoreKit and HealthKit; and the check
that an https sign-in callback reaches the app through its associated
domain (`webcredentials:` and the `apple-app-site-association` file are
unverified, the backend's O4; S0.6).

## How each item is built

The same method as the web build (`docs/design/plan.md`). For each item:

1. A builder writes it.
2. Two reviewers read the code and the simulator screenshots: one for looks
   and accessibility, one for behaviour and data.
3. A fixer applies what they found.
4. A verifier checks the result.

Commit and push after every item.

**Done means:**

- It builds with **no warnings** under Swift 6 strict concurrency. The app
  and widget targets default to `MainActor` isolation (00 §6).
- TrackerKit's tests pass, with the item's vectors ported from its spec.
- A screen has been run in the simulator on an iPhone and an iPad, in light
  and dark. It has been compared with its artboard PNG, using the DEBUG
  `-fixture` launch argument (A4.3), and any deliberate difference is noted
  in its spec.
- VoiceOver reads it sensibly, it holds up at the largest Dynamic Type sizes,
  and its touch targets are at least 44pt (10 §8). Offline behaviour matches
  the web.
- The box below is ticked, with the PR number and a line in the session log.

**The checks** (00 §1.1–1.2):

```sh
# TrackerKit tests: macOS 27 host (on Tahoe 26.x use the simulator line below), and Linux (above)
swift test --package-path ios/Packages/TrackerKit
(cd ios/Packages/TrackerKit && xcodebuild -scheme TrackerKit-Package -destination 'platform=iOS Simulator,name=<from xcrun simctl list devices available>' test)

# file names are unique per target: prints nothing
for d in ios/Packages/TrackerKit/Sources/{TrackerKit,TrackerIntents,TrackerIntelligence} ios/Packages/TrackerKit/Tests/TrackerKitTests ios/Tracker ios/TrackerWidgets ios/TrackerTests ios/TrackerUITests; do
  find "$d" -name '*.swift' -exec basename {} \; | sort | uniq -d; done

# no app or widget type shadows a public TrackerKit type (C-25): prints nothing
comm -12 \
  <(grep -rhoE 'public (final )?(struct|enum|class|actor|protocol|typealias) [A-Za-z_]+' ios/Packages/TrackerKit/Sources/TrackerKit | awk '{print $NF}' | sort -u) \
  <(grep -rhoE '(struct|enum|class|actor|protocol|typealias) [A-Za-z_]+' ios/Tracker ios/TrackerWidgets | awk '{print $NF}' | sort -u)

# no `.none` compared with an optional in the app targets (C-117, 23 §2.2; TrackerKit's half is SourceLintTests): prints nothing
grep -rnE '[!=]= \.none|case \.none?' --include='*.swift' ios/Tracker ios/TrackerWidgets ios/TrackerTests \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//'

# the app builds without warnings: prints nothing
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E ' (warning|error): '

# app tests
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination 'platform=iOS Simulator,name=<from xcrun simctl list devices available>' test
```

## Build plan

Order: the core first (it is testable without a simulator), then the shell,
then screens, then the native-only features. Phase 4 can run alongside
Phases 2 and 3: A4.1 after K1.4; A4.2's gallery and `#Preview`s after K3.4;
A4.3 after K3.1 and K3.4; A4.4 after K3.1 and K3.2. S0.5 and S0.7, the two
backend changes, are built; what is left of them is the owner's deploy.
Phases 1 to 3 and S0.8 run on Linux ([above](#trackerkit-on-linux));
Phase 0's other open items need a Mac.

### Phase 0 · Setup

- [ ] **S0.1** Mac setup above; confirm `xcrun swift --version` is 6.4.
- [x] **S0.2** Scaffold `ios/` as 00 §1 describes. **The package half is
  built** (PR #174): `Package.swift` (§1.2); one stub file per package
  target, because SwiftPM rejects empty targets
  (`Sources/TrackerKit/TrackerKit.swift`, one guarded file each in
  `TrackerIntents` and `TrackerIntelligence`); `PackageTests` (3 tests);
  and the `.gitignore` additions. It builds and tests on Linux. **Left for
  the Mac**, with S0.1:
  - `project.yml` (23 §4.3 with §1.3's edits 1–9; edit 10, the StoreKit
    configuration, waits for N6.5) and `Config/` (§1.4). `xcodegen
    generate` writes the plists and entitlements (§2); never hand-edit
    them.
  - One stub file per app target, because git keeps no empty folders:
    `Tracker/App/TrackerApp.swift` (`@main`),
    `TrackerWidgets/TrackerWidgetsBundle.swift`, and one file each in
    `TrackerTests/` and `TrackerUITests/`.
  - Both asset catalogs: the app's `AppIcon` (rendered at 1024 from the
    web's `scripts/icons/icon-apple.svg`, 10 §3.6), `AccentColor` and
    `LaunchBackground` (the page colour per appearance, I-50); the widget's
    `WidgetBackground`, `AccentColor` and `Paper` (00 §4.3–4.4).
  - Then `cd ios && xcodegen generate`, build, and commit the generated
    project.
- [ ] **S0.3** Fonts and licences (above), and the DEBUG launch check of the
  PostScript names and `tnum` (10 §4.1, C-62). `UIAppFonts` is already in
  `project.yml` (00 §1.3 edit 7).
- [x] **S0.4** `ios/Tools/`, **the data half** (PR #174; `ios/Tools/README.md`):
  `export-trackerkit-data.mjs` (05 §4.2 step 0, C-57) with
  `models-fixture.mjs`, and its committed outputs (the emoji and
  onboarding-preset resources, the test fixtures and
  `Tracker/Resources/Preview/fixture-snapshot.json`); `export-tokens.mjs`
  (10 §3.2–3.3, built with K1.4); and `export-collation.mjs` (01 §4.14,
  built with K1.1). Run again, each writes nothing. Left:
  `export-icons.mjs` (10 §7) with its committed image sets. The routes
  part is S0.8 (built).
- [x] **S0.5** Backend: the native sign-in redirect (03 §2.5, §5.15;
  [above](#the-two-backend-changes)). Built (PR #174):
  `backend/lib/{config,oauth-client}.js`,
  `backend/api/oauth/{login,callback,step-up}.js`, `env.example`,
  `backend/README.md` and `backend/scripts/check-native-auth.mjs` (262
  checks). Check with `cd backend && npm install && npm run check`
  (check-push, check-native-auth and check-appstore). Left for the owner:
  the https address and its `apple-app-site-association` file (I-61,
  I-100) and the environment variables on the deployed backend, needed
  only before A4.4.
- [ ] **S0.6** First-Mac-build checks, each result logged here:
  - Whether the Simulator build needs `CODE_SIGNING_ALLOWED=NO` (00 §1.2).
  - That a Release archive holds no `fixture-snapshot.json` (00 §1.3 edit 8).
  - That a throwaway `AppIntent` and `AppShortcutsProvider` in
    `TrackerIntents` shows up in Shortcuts. If it doesn't, apply C-40's
    framework-target fallback now, before anything depends on the layout.
  - That an `ASWebAuthenticationSession` with `callback:
    .https(host:path:)` reaches the app through the associated domain and
    `apple-app-site-association` file I-61 names, before the
    `webcredentials:` entitlement is added (03 §2.5, 23 §8 item 7, I-100;
    the backend's O4).
  - 23 §8 items 10 to 13 (picking `.gpx` and `.fit` files, and reading them).
  - That the package's tests pass on the Mac too (the checks' first two
    lines): so far they have run only on Linux.
- [x] **S0.7** Backend: App Store supporters (24 §5; files in 00 §4.7;
  [above](#the-two-backend-changes)). Built (PR #174):
  `sql/027_supporters_apple.sql`,
  `backend/lib/{supporters,appstore,appstore-db,apple-roots}.js`,
  `backend/api/appstore/{account-token,verify,notifications}.js`, Stripe
  moved onto entitlements and `/api/stripe/status` with `sources` and
  `appStoreConfigured` (§5.8), `create-checkout-session.js` bound to the
  session, the web's App Store supporter line
  (`src/services/supporterService.js`, `src/constants/legal.js`) and its
  `scripts/check-referrals.mjs` case (§5.9), the harness's `--stripe
  appstore`, `package.json` and `env.example` (§5.1–§5.2), and
  `docs/SUPPORTERS.md`, `docs/SETUP.md`, `backend/README.md`,
  `docs/design/data-map.md` §3.11 and CLAUDE.md (§11.3). Check with
  `cd backend && npm install && npm run check` (check-appstore's 219
  checks, 184 as first built) and the web's `node scripts/check-referrals.mjs`
  (22).
  Deployed with #174's merge on 2026-12-17, and 027 applied minutes after
  the backend went live (its BEFORE APPLYING query listed nothing); the
  backend from before 027 never runs again (§5.11: it would lose Stripe
  events). The `APPSTORE_*` settings are left for N6.5's sandbox run.
- [x] **S0.8** The export tool's routes part (C-178, C-149; 05 §4.2 step 0,
  09 §5), built 2026-12-17: `ios/Tools/routes-fixture.mjs` and
  `workout-import-fixture.mjs` (verbatim copies of the benches' builders,
  each block found by its first line and the line after it, checked on
  every run) and `route-walks.mjs` (09 §5.1.12's 40 walks, seed 42); the
  routes part of `export-trackerkit-data.mjs` (the workout files handed
  over as base64, `FIXTURE_NOTES` by folder, the stale-file sweep
  recursive under `WorkoutFiles/` and never following a link); and its
  committed outputs: 69 workout files under
  `Tests/TrackerKitTests/Fixtures/WorkoutFiles/` (`samples/` 4, `encoded/`
  61, `import/` 4), `workout-files.json`, `route-tracks.json` (3.7 MB)
  and `workout-import.json`. Run again, it writes nothing, at `d56a583`
  too (#179 changed `check-routes.mjs` outside the copied blocks, which
  still match, and gave `parseGpx` a tokenizer that finds the same
  matches); 60,503 numbers decode exactly through `TrackerJSON`; 45 of
  45 polylines are Node's.
  `PackageTests` gains 2 (the files bundled, with the samples' and 09
  §5.2.3's bytes; the route fixtures decode exactly). Porting
  `encodeFitForTest` to Swift stays optional (C-178); K3.3a reads these
  fixtures too.
- [x] **S0.9** Carry the rest of #177 (P9.2 and P9.3, D-30: pace toward a
  goal) into the specs, after the merge of `42a9fe7` had brought #177's
  own edits to 01, 04, 05 and 06. Spec work, done on 2026-12-17 with Node
  22 vectors from #177's bench groups; each spec's "Update (2026-12-17:
  web 7ad3c23, …)" log says what:
  - 04: `goalPace.js` (§1.19, §2.21, §3.12: `GoalPace` and
    `GoalFigureFormatter`; §5.20, `GoalPaceTests`), `goalSeriesDays`
    (§2.6.9), `GoalText`'s P9.2 words and the check-in's pace in Swift
    (§3.5, §3.11), and the plan groups of check-checkin-flow,
    check-timeprojgame and check-tracker-form (§5.4, §5.8, §5.12, §5.14,
    §5.17); C-237, the one new ruling (an unreadable day key).
  - 05: the goal's figures moving with its precision and checkpoints, the
    checkpoint blockers, `goalLineFor`'s span, `goalEquals`, the page's
    pace (§2.5.14), `amountPlan`'s `countFrom`, the pace on rows, tiles and
    Home, and the presets' plan (§5.5.2, §5.13.7); what a spec text round
    trip keeps of a goal (§2.8.4, §5.4), I-109.
  - 01 (`#goal.checkpoints`' description, §2.11; `copyTracker`'s
    restart, §3.11), 02 (`maybeAutoShare`'s latch per start,
    `copyTracker`'s restart), 06 (`challengeProgressFor`,
    `logShareFigure`'s `since`), 07 (fact 23, a
    free amount kept at another precision), 10 (`ProgressBar`'s and
    `SolidHero`'s mark), 11 (`GoalWatcher`'s checkpoints; Home's, the
    check-in's and the challenge card's pace), 12 (§7.6, §7.14, §10.6,
    §10.11, §11.5), 13 (§7.4) and 22 (§11.2).
  - Its web faults are in [Web faults for the owner](#web-faults-for-the-owner).
- [x] **S0.10** Carry #176 (P10, D-31: Books and Films kept in Bookhive's
  and Popfeed's own records; and the scroll edges) into the specs. Spec
  work, done on 2026-12-17 with Node 22 vectors from check-library (119
  checks, pinned to `America/Los_Angeles`) and #176's groups of
  check-tracker-form, check-glyphs, check-shell and check-oauth-scopes:
  - 14, new: `library.js`, the catalogue and library services, the
    library store, the sheets' models, the shelf and the diary, the book
    and film sheets and the cover (§0 to §11).
  - 05 (the two kinds, `connection.js`'s bare day, the `film` glyph,
    `oneTap.js`, `boardTiles.js`, `homeModel.js`, `trackerPage.js`), 02
    (`syncLibraryCount`; the library store's reset at a sign-out and a
    switch), 03 (`allowedFor`, `hasWriteAccess` over a list, `AppConfig`'s
    two hosts), 10 (`StarRating`, `ScrollFoot`, `.scrollEdges`, §6.5), 11
    (the `.library` overlay, Home's one tap, the legal pages' new words),
    12 (New tracker's Books and Films, the page's and settings' library
    slots), 13 (the feet's scroll edges, a library tracker's challenge
    foot), 22 (§11.1: Log in words never logs a Books or Films tracker;
    §11.2: no shaped idea is one), 23 (§6.6: the APIs 10's scroll edges
    rest on, to check on the Mac), and 01, 20, 21, 24 and 25 (a line or
    a section each).
  - The data exporter's presets fixture predated #176: rerun at `7ad3c23`
    it rewrites only `preset-fields-london-2026-10-18T2020.json`
    (`film-log` and `film-count` wear `film`), committed with K2.2's wave
    1 (`cbf4c1d3`).
    `export-tokens.mjs` and `export-collation.mjs` write nothing.

### Phase 1 · TrackerKit foundation

Built on Linux (PR #174): with S0.2's 3, 259 tests in 30 suites, no
warnings. The counts below are each item's suites (`swift test list`).

- [x] **K1.1** `Util/Core`, the JS-semantics helpers: `JSCalendar`,
  `JSDate`/`LocalDay`/`ISOTime`, `jsRound`, `jsToFixed`, `jsNumberString`,
  `JSLocaleNumber`, `JSText`, `URIComponent`/`FormURLEncoding` (with the
  query values of `Net/HTTPTransport.swift`), `jsLocaleCompare` with
  `export-collation.mjs`'s tables, `JSFormat`'s number formats and
  `namesWords`, the date words, and `LogSink` (00 §3.10, §3.11; 01 §3.6,
  §4.11, §4.13–4.14; 04 §2.0, §3.2; 06 §3.2; vectors 01 §6.5–6.6, §6.10,
  04 §5.1, 06 §5.1); 04's steps 1 and 2 (`DayValue`). Its 2026-12-17
  follow-up (C-115, C-116): `JSDate.parseMs`, `JSDate.Forms` (`.gpx`, the
  GPX date forms) and `ISOTime.string(ms:)`, so an import's instants keep
  their milliseconds and V8's extended year reads as V8 reads it. 78 tests
  in 9 suites, the follow-up's 6 among them. Left, found by K2.1's verify
  (04 §3.2), for a K1.1 follow-up: `DateWords` is Julian before 1582
  (a `gregorianStartDate` of `Date(timeIntervalSince1970: -8.64e12 -
  864e3)`, just before JS's first date, fixes it; `Date.distantPast` is
  not early enough), and `JSEpoch.localMs` clamps its month and day at
  ±10⁸ (`addingDays`, `addingMonths`, `shiftWeek`); neither reaches a
  date the app writes. K2.2's wave 3 reads the Julian dates through
  `GoalPace`'s `dayText`, `whenText`, `paceRows` and `checkpointRow` and
  through `GoalText`'s words: a deadline of `0050-06-15T12:00:00.000Z`
  prints "Jun 17, 50" where the JS prints "Jun 15, 50"; the same
  `gregorianStartDate` fixes them.
  And, found by K2.2's wave 1: on Linux `DateWords` traps (SIGILL in
  `DateFormatter`) for a backward-link zone id (`America/Godthab`,
  `Asia/Calcutta`), which `Analytics.bucketLabel` reaches; reading the
  zone's canonical id first would fix it (a Mac is unchecked). Labels in
  `hi-IN` and `ru-RU` differ from Node's (ICU data, 00 §6.4 pitfall 12),
  and so, found by K2.2's wave 3, does `en_GB`'s September in every date
  `DateWords` prints: "Sep" in Swift on Linux, "Sept" in Node 22 (ICU
  78.3, CLDR 48); a device's ICU may differ again. `JSCalendar` clamps
  near JS's first date (`-271821-04-20` and `-21`), where the JS gives an
  Invalid Date (its documentation accepts it).
- [x] **K1.2** Model (373e2af): `JSONValue` and `OrderedJSON`, lenses,
  `RepoRecord`, `RecordPatch`, enums, defs, records, kinds, spaces,
  collections, the record builders and order, `FeatureFlags`, `AppInfo`,
  `Util/AtURI.swift` (owner 01), `Util/Core/JSCoercion.swift` (the
  `jsNumber` rows) and `Scale.clamp(JSONValue?)` (00 §3.1–3.4; 01 §4,
  §4.17), with the lexicon round-trip tests (01 §6, C-51). The `HealthLink`
  lens carries 20 §10's seven aggregations and `HealthCategoryMap` (the
  2026-12-17 follow-up; K3.7 no longer needs it). Then `SourceLintTests`,
  the `.none` lint over `Sources/` (C-117). 114 tests in 11 suites plus its
  rows in `ScaleTests` and `LabelsTests`, and `SourceLintTests`' 2. K2.2's
  wave 3 fold added `OrderedJSONTests.negativeZeroReadsAsZero` (01 §4.2:
  `-0`, `-0.0` and `-0e5` read as `.int(0)` through `TrackerJSON.decode`
  and `TrackerJSON.decoder`, where `JSON.parse` keeps -0, and
  `encode(.double(-0.0))` writes `0`; no stored record holds a -0), and
  `JSONCoding.swift`'s header names the difference.
- [x] **K1.3** Ids and scale: SHA-256, base32, TID (with `TID.from` and
  `tidFrom`, 09's import rkey), deterministic rkeys, `Scale`, and
  `SpaceURI` (the URI functions only) (01 §3.3–3.5, §4.10–4.12; vectors 01
  §6.1–6.4, §6.7). The leak-rule helpers are `Store/Pure/LeakRule.swift`
  (C-28), in K3.3. 37 tests in 6 suites.
- [x] **K1.4** `TrackerLabel` (`Util/Labels.swift`, 04 §3.3, C-23), `RGBA`,
  `ThemedColor`, `Contrast`; the generated tokens and `TokenOracle` from
  `ios/Tools/export-tokens.mjs` (10 §3.2–3.3), and the contrast tests (10
  §3.7, §13) with the iOS-only `--l-mark` on `--sunken` pair. 25 tests in 2
  suites. Left: the asset half of the launch-colour check, which needs the
  app (A4.1).

### Phase 2 · TrackerKit utils

Pure ports, each with its spec's test vectors. Port in dependency order
across the specs, not spec by spec (04 §4 "Depends on (other specs)",
05 §4.1, 06 §4, and 07, 08 and 09 §4). For example, Readings waits for 05's
`Kept` and `Connections` and 06's `FeedItem`; Project and CheckinSetup need
05's `TrackerPage` helpers. Phase 8 (07, 08, 09) threads through 04's order
in four waves (04 §4): K2.1, then K2.1a and K2.1b, then K2.2's steps 5
to 7 (step 7, `Analytics` and `GameAnalytics`, reads 07's and 09's
internal helpers; all built); then K2.2's goal stack (steps 8 to 10,
with P9.2's `GoalPace`; built) and K2.4's leveling and datasets (steps 13
and 15, the rest of wave 3, built with K2.4's steps 14, 16 and 17); then
K2.4a (wave 4: steps 11, 12 and 20 with 08's `FieldPrivacy` and 07's
`TrackerMetrics`), with the check-in flow. K2.3 (steps 18, 19 and 21)
reads none of the goal stack and comes first of what is left (04 §4).
P10's model (14) slots in as K2.4b, after 05's
`Connections` and before the library lines of K2.5 and K2.6. Each measured branch
is `measuredFigure(...) ?? <the old code>`, so the free-text vectors pass as
soon as 07's functions exist.

Built on Linux (2026-12-17): K2.1 to K2.1c, 219 tests in 15 suites; with
Phase 1, S0.2 and S0.8, 480 tests in 45 suites, no warnings. The merge of
main (#177) the same day added 7 (`Dates.dayStamp` and `stampDay` in
`DatesTests`, the goal plan in `LensRoundTripTests`): 487 tests in 45
suites. K2.2's wave 1 (2026-12-18, `cbf4c1d3`) added 116 tests in 4
suites: 603 tests in 49 suites, no warnings. Its wave 3 (2026-12-18,
`8075ecc8`) added 134 tests and 5 suites (one of the tests in
`FigureHelpersTests`): 737 tests in 54 suites, no warnings. Its docs
fold the same day added `OrderedJSONTests.negativeZeroReadsAsZero` (01
§4.2; K1.2) and pinned `canStartAgain` false in
`GoalPaceTests.aTodayThatDoesNotParse` (04 §2.21.6, C-237; still 32
tests): 738 tests in 54 suites, no warnings. Each item
was checked by a second agent against the JS with Node 22 (differential
runs over the ported functions), then by a critic pass.

- [x] **K2.1** Dates, `DurationText` (with `clockText` and `parseClock`),
  `NumMath`, `Schemes` and `Dates.routeDayWords` (04 §4 step 3's remainder
  and step 4; wave 1): `Util/Dates.swift`, `Util/Duration.swift`,
  `Util/NumMath.swift` and `Model/Schemes.swift` (04 §2.12, §3.3, §3.7;
  vectors 04 §5.12 and §5.13's Schemes rows). A day key reads as V8 reads
  `${key}T00:00:00` (the date-only forms and their range checks), and
  `initials` cuts UTF-16 code units (C-60). The number formats and
  `JSFormat.namesWords` are built (K1.1). 04's wave 1 ended with K2.2,
  which built steps 5 to 7. 53 tests in 4 suites; 58 after the merge of
  `42a9fe7` built `Dates.dayStamp` and `stampDay` (04 §2.12.1, §5.12).
- [x] **K2.1a** Units and figures (07, first half): `Util/Measure/Units.swift`,
  `Measure.swift`, `Figures.swift`, `FigureHelpers.swift` and
  `MeasureRecord.swift`, with 07 §5.1 to §5.4, `UnitsParityTests` included
  (wave 2). `defaultSystem` reads a tag as `Intl.Locale` does (its
  validity, the region and language aliases) and `deviceSystem` reads a
  region present against the table (C-158); a differential run of
  501,691 cases over 54 functions. 43 tests in 5 suites.
  `FigureHelpers.statusFigureOpts`' two `GoalStatus` overloads (07 §3.4),
  one line each over the `(type, unit)` form built here, are K2.2's
  (built with its wave 3, with one more `FigureHelpersTests` test).
- [x] **K2.1b** Workouts and routes, the core (09 §3.2, §3.6):
  `Workout.swift` (steps W1 and W2) and `WorkoutRoute.swift` (R1 to R3),
  and the declarations `TrackPoint`, `CadenceUnit` and `WorkoutSummary` in
  `WorkoutFile.swift`, which K2.1c extends, with 09 §5.1 and §5.5
  (`workout` is wave 2). Its route tests read S0.8's fixtures (all 45
  tracks); the polyline codec works on `Double`, as the JS does; a
  differential run of 59,085 cases. 66 tests in 2 suites. Left for K2.4a:
  09 §5.5.8's "With 07" rows (the default metrics over the bench's runs),
  which need `TrackerMetrics` and K2.2's goals.
- [x] **K2.1c** Workout files (09 §3.3 to §3.5): `GpxReader`, `FitDecoder`,
  `WorkoutFile` and `Services/WorkoutFileReader.swift` (R4 to R7; the
  package's `Services/` folder is new), exactly as 09 declares them, with
  09 §5.2 to §5.4. The GPX tokenizer is linear on unmatched `<`, as the
  web's is (#179's scanner, `d56a583`; 09 §2.2.2); `benchRunIsFitRun`
  checks K2.1b's FIT literal against the decoder. 57 tests in 4 suites. Not
  ported, as 09 §2.2.7 accepts: V8's merge order for 64 or more FIT
  sessions with mixed starts.
- [x] **K2.2** Goals, metrics, analytics, the rollup parser (04 §4 steps 5
  to 10), in two waves. **Wave 1** (2026-12-18, `cbf4c1d3`): steps 5 to 7,
  `Util/Metrics.swift` (`MetricsTests`, 39), `Util/Analytics/Rollup.swift`
  (`RollupTests`, 21), `Util/Analytics/Analytics.swift` (`AnalyticsTests`,
  42) and `Util/Analytics/GameAnalytics.swift` (`GameAnalyticsTests`, 14),
  116 tests in 4 suites. Each was compared with the JS under Node 22 in
  many zones (2,040,000 checks for `Metrics` alone, and a critic's probes
  over two million more): no mismatch outside 04's recorded differences,
  among them C-238 (a `habitStreak` target below 1 reads as 1, where the
  JS walk never ends), C-239 (a day key V8's legacy parser still reads
  past the added time, a parenthesised comment or a NUL, reads as no
  day; K2.1's `Dates.parseDayKey`) and a 00 §6.4 pitfall (an `indirect
  enum` tree's depth is capped: `Rollup.maxDepth`, 512, the
  `#rollup.expr` maxLength). **Wave 3** (2026-12-18, `8075ecc8`): steps
  8 to 10, `Util/Goals/GoalEngine.swift` (`GoalEngine` with
  `goalSeriesDays`, 04 §2.6; `GoalEngineTests`, 25),
  `Util/Goals/GoalPace.swift` (`GoalPace` with `GoalFigureFormatter`, 04
  §2.21, §3.12; `GoalPaceTests`, 32, which makes its own figure
  formatter), `Util/Pace.swift` (04 §2.15; `PaceTests`, 7),
  `Util/Goals/GoalText.swift` (with `countNouns`, `countText` and
  `goalSpan`, 04 §2.10, §3.5; `GoalTextTests`, 31) and
  `Util/Goals/GoalForm.swift` (`GoalFormModel`, 04 §2.9; `GoalFormTests`,
  38), and 07 §3.4's two `FigureHelpers.statusFigureOpts` overloads over
  `GoalStatus` (one more `FigureHelpersTests` test): 134 tests and 5
  suites. `GoalEngine` was compared with the JS under Node 22 in 35,000
  random cases across 7 zones and 6,000 realistic ones in each of 5
  zones, each other file in a differential run of its own, and a critic
  ran its own across 9 zones (about 9,300 cases in the five 2026-heavy
  zones, some 55,000 compared fields in London alone, and 5,700 to 7,000
  in each of the other four): 0 mismatches outside the differences 04
  and 00 record, among them C-237 (a plan whose origin, end or today's
  key doesn't parse draws no line and has no pace at all, `met` and
  `past` included, so a By when gone by unmet offers no Start again,
  pinned at the docs fold in `GoalPaceTests.aTodayThatDoesNotParse`; the
  head reads the goal's own status), C-179 (the goal code's tables read
  own keys), 04 §2.12.1's legacy date forms, and 00 §6.4's pitfalls 60
  (V8's powers of ten, kept in `GoalFormModel.nextCheckpoint`) and 81
  (JS `toLowerCase()`'s Final_Sigma, `GoalText.jsLowerCase`). Not
  ported, as 04 §3.12 accepts: V8's merge order for 64 or more
  checkpoints whose values don't read as numbers (the lexicon caps them
  at 12). **Left**, each for the item that ports it (04 §4, 05, 06, 12),
  and one check:
  - `GoalStatus.stopped` (C-153, 08's `ChallengeCountProblem`) joins
    `GoalStatus` with K2.4a's `FieldPrivacy` or K2.8's
    `Challenge.progress`, its one writer;
  - K2.4a: `Readings.fmtShort`, when it shares `GoalText`'s private
    copy, keeps its raw-scale read (a scale of `"1"` sets the places
    while `fromStored` divides by 1); `ProjectSteps.paceLine` meets
    `Pace.projectPace`'s no pace for a stored date that doesn't parse,
    where the JS prints "Behind the pace for …" (04 §2.15);
  - K2.5: 05's `TrackerSettings.goalEquals` (with 04 §5.14's two
    `goalEquals` rows), `goalMeasure` past its `.unit`, and
    `TrackerPage.goalFigureWords`; K2.8: `Groups.challengeFigure`;
    K2.9: `GoalFields.jsx`'s helpers and the form's reducer, in 12's
    `GoalFormState`;
  - the Final_Sigma audit, for the next Linux session: TrackerKit's
    other `lowercased()` calls (09's `Workout`, `WorkoutFile` and
    `WorkoutFileReader`, 07's `Units`, 04's `Labels` and `DateWords`)
    are not yet checked against JS `toLowerCase()` (00 §6.4 pitfall 81);
  - pins for the next Linux session, none of them a missing behaviour:
    04 §5.20's two rows computed at the fold and not yet in
    `GoalPaceTests` (a By when stamped `'0050-06-15T11:00:00.000Z'` or
    `'+010000-12-31T12:00:00.000Z'`, and today in the years 10000 and
    -5), and the 8 of `check-routes`' 16 unmatched texts that
    `GpxReaderTests.unmatchedTextIsLinear` lacks (an unclosed `<!--`,
    `<![CDATA[` or `<?` before `<a`s, `<a b="` before `<a `s, one long
    name, `<a/ `, `<a b='x'` with no `>`, `<a "<a '` alternating; 09
    §2.2.2).

  Step 8 is what 05's pace (K2.5, K2.6), the check-in's pace (K2.4a),
  06's `ChallengeReadings.paceLine`, `Groups.challengeFigure` and
  `ShareLog.logShareFigure` (K2.8), and the store's copy and auto-share
  (K3.5, K3.6) read.
- [ ] **K2.3** The check-in model, merge, setup, and the reminder planner
  (04 §4 steps 18, 19 and 21; 03's local reminders). The flow,
  `CheckinFlow` (step 20), is K2.4a's: it prints through `Readings`'
  `fmtReal` and `fmtShort` and reads 08's `fieldVisibility` (04 §4,
  wave 4).
- [ ] **K2.4** Leveling, time and clock, datasets (`DatasetSchema`'s units,
  columns and moving time, wave 3), games, journal (04 §4 steps 13 to 17:
  steps 13 and 15, `Leveling` and `LevelText`; `Dataset`, are the rest of
  wave 3, built with 14, 16 and 17), taken after K2.3 (04 §4). Projects
  move to K2.4a.
- [ ] **K2.4a** Wave 4 (04 §4 steps 11, 12 and 20 with 08's
  `FieldPrivacy` and 07's `TrackerMetrics`), written and tested together,
  since their JS imports one another in a ring (04 §4; in Swift, one
  module, the ring is harmless):
  - 07's second half, `Util/Measure/TrackerMetrics.swift` with 07 §5.5,
    and 09 §5.5.8's "With 07" rows (in its suite or in `WorkoutTests`);
  - 08's private fields, `FieldPrivacy`, `RowLocks` and `PrivateInputs`
    (the pure half) with 08 §5.1 to §5.3 (`metricVisibilityWords` last);
  - 04's `Readings`, `ProjectModel`, `ProjectSteps` and `Completions`
    (steps 11 and 12; K2.2's Left names what `Readings.fmtShort` and
    `ProjectSteps.paceLine` settle); then `CheckinFlow` (04 §4 step 20,
    with `privacySentence`, the measured and workout cards and
    `importedRowsOn`), after `Readings` and `FieldPrivacy`. Its P9.2 pace
    (what `cardMeta` puts first, and `answerReading`'s; 04 §3.11) lands
    once 05's `TrackerPage.paceReading` and `paceClause` are built (K2.5,
    05 §2.5.14), with 04 §5.4's `pace:` rows; 5.4's other rows pass
    before it.

  After K2.1a, K2.1b, K2.2 (built), K2.4's `DatasetSchema` and
  05's `Connections.unitFor`; before K2.5, whose `TrackerDraft.buildFields`
  calls `cleanMetrics`. Then `Util/Measure/MetricForm.swift` with 07 §5.6,
  after 05's `TrackerPage.figureSpec` and `repeatsFigure`.
- [ ] **K2.4b** Books and films' model (P10, D-31; 14 §4's L1 to L4):
  `Util/Trackers/Library.swift`, `LibraryBooks.swift` and
  `LibraryFilms.swift` (one `enum Library`; 14 §3.1 to §3.6), with
  `LibraryTests` (14 §5.1, every row in `America/Los_Angeles`, 14 §5.0).
  L1 first, then L2 and L3, then L4 (the head, the row and the tile;
  §5.1.17's rows 1 to 3 once all three files are in). After 01's
  `JSONValue` and `RepoRecord`, and 05's `Connections` (`getByPath`,
  `recordLocalDate` with the bare day, 05 §2.21.2): port `Connections`
  from K2.7 first, with 05 §5.15's bare-day rows green, and `GlyphName`
  with `.book` and `.film` ahead of the rest of K2.5's `TrackerGlyph`
  (the enum alone; 05 §4.2 step 1). Rows 3 and 4 of §5.1.16 go through
  `Connections.deriveEntries`. 05's six readers of `Library`
  (`TrackerGlyph`, `OneTap`, `TrackerForm`, `TrackerPage`, `BoardTiles`,
  `HomeModel`) come after it.
- [ ] **K2.5** Tracker drafts, forms, settings, the spec parser, presets,
  glyphs; `TrackerPage`'s `missingState` and `remoteReadFailure` and
  `OwnRecords` (05 §2.5.8, §2.36), which K2.8 needs. `TrackerDraft`,
  `TrackerForm`, `Spec`, `TrackerSettings` and `Kept` wait on K2.1a,
  K2.1b (through `WorkoutSubject`, C-183) and K2.4a; land `TrackerPage`'s
  Phase 8 functions (`figureSpec`, `repeatsFigure`, `metricTiles`,
  `workoutWeek`, `workoutRowWords`) before K2.6's `BoardTiles.metricLines`
  and `HomeModel`. Presets (with their regenerated resource) can land after
  K2.1a; `TrackerGlyphTests` reads the presets fixture as rerun at
  `7ad3c23` (`film-log` and `film-count` draw `film`), committed with
  K2.2's wave 1 (`cbf4c1d3`, S0.10).
  Since P9.2 the goal's movers and blockers (`TrackerDraft`,
  `TrackerForm`: `mapGoalFigures`, `checkpointProblemCount`,
  `countFromDay`, `goalSpan`) and `TrackerPage`'s pace (05 §2.5.14, with
  05 §5.5.2 green before K2.6's `BoardTiles` and `HomeModel`) come after
  K2.2's step 8 and GoalText (built; 05 §4.2 steps 4 and 5). Since P10
  `TrackerGlyph`, `OneTap`'s library action, `TrackerForm` (`kindOf`,
  `pickLibrary`, `inputWords`, the blocker, `logsItself`) and
  `TrackerPage`'s library head wait on K2.4b.
- [ ] **K2.6** The Home model, boards, tiles, charts, dashboards, one-tap,
  quick log, guardrails (05). `HomeModel.rankLine` needs 06's
  `Groups.gapWords` (C-108): port `Groups` from K2.8 first. 10's
  `TrackerRowDetails` (`DesignTokens/A11yText.swift`) lands with or before
  `BoardTiles.metricLines`, which returns it (C-193). The pace in a few
  words on the rows, the tiles and Home (`paceClause`; 05 §5.5.2) waits on
  K2.5's `TrackerPage` pace, and the library row, tile and Home lines
  (`libraryRowWords`, `libraryTile`) on K2.4b.
- [ ] **K2.7** Connections, export, folders, images, emoji search, first run,
  the landing (now the board's tiles only), You, Agent instructions (space
  trackers left out) (05). `Connections` is a leaf and lands first, ahead
  of K2.4b (05 §4.2 step 1). `ExportData` and `AgentInstructions` wait on
  K2.1a, K2.1b and K2.4a; `FirstRun.areaWrites` on K2.7a; `YouSettings`'
  Units row on K2.1a. `YouSettings.signOutMessage` gains `hasHealth:`
  (C-236) and needs 03's pure `Util/Auth/AccountList.swift` (`AccountEntry`,
  `carryOnWords`, with 03 §5.2a's `AccountListTests`), which lands with or
  before it.
- [ ] **K2.7a** Areas (08, P8.4 and P8.7): `AreaTemplates` and `Areas`, with
  08 §5.4 and §5.5. After 05's `OnboardingPresets`, `TrackerList`,
  `FolderMembers` and `Drafts.presetFields`, and 06's `Permalinks` (port it
  from K2.8 first). 05's `BoardGroups`, `FirstRun.areaWrites` and
  `TrackerForm.folderChoices` read it, so they are finished after it.
- [ ] **K2.8** Social: feed, friends, groups, spaces, challenges, engagement,
  moderation, notifications, profile, referrals, rich text, share, OG and
  `AppLinks.shareDestination`, permalinks (06). `FriendsFeed` and
  `Engagement` read 05's `OwnRecordsState`. After K2.1a, K2.4a's
  `FieldPrivacy` and K2.1b (the workout branches; `AppLinks.ogRouteParam`
  after `WorkoutRoute.coarseRoute`, both built). `ShareBoard` takes 05's `Dashboard`.
  Since P9.2 `ChallengeReadings.paceLine`, `Groups.challengeFigure` and
  `ShareLog.logShareFigure` come after K2.2's step 8 (built; 06 §2.19,
  §2.23, §2.25). Its tests go in
  their sources' subfolders of `Tests/TrackerKitTests/Util/` (00 §4.6).
- [ ] **K2.9** The screen specs' TrackerKit halves (10 §13, 11 §16, 12 §13,
  13 §20): `GatePhase`, `SyncWords`, `Paths`/`RouteParser`, `OverlayQueue`,
  `KeyboardRules`, `Theme`, `CheckinFlowEngine`, `ChartGeometry`,
  `A11yText`, `StepValue`, `PageTransition`, `publicPageOf`, `LoadNotice`
  and the rest, at 00 §4.1's paths with 00 §4.6's
  suites. Since Phase 8 and P9.1 also: `DesignMetrics` (A4.1 reads it);
  `RouteLineLayout` and `AmountFit`; `StepValue`'s `decimals` rounding and
  `stepText`; `A11yText`'s TrackerRow words (`detailLineText`,
  `trackerRowSpokenName`); 12's `NewAreaDraft`, `AreaEdit` (after K2.7a)
  and `LineBreaks` (`FolderSheetDraft` is dropped); `SettingsWords`
  (C-204) and the Phase 8 exports of `TrackerForm` and `GoalForm`, after
  07's, 08's and 09's ports; and 11's `SignInIdentity`. Since `7ad3c23`
  also: 10's `ScrollEdgeState` (`DesignTokens/ScrollEdgeState.swift`, with
  `ScrollEdgeStateTests`), `StarSteps` (in `StepValue`),
  `A11yText.starText`, `ProgressBarGeometry` (in `ChartGeometry`) and
  `DesignMetrics.fadeEdge` and `fadeFoot` (10 §13); 12's `GoalFormState`
  plan helpers (`timeHours`, `countUnit`, `planLook`, `currentFigure`,
  `checkpointNameExample`; 12 §13, with `GoalFormStateTests`), after
  K2.2's step 8 and GoalText (built); and `OverlayQueue`'s `.library`
  kind (11 §2.8, check-shell L602 and L606 to L609). The store-backed
  models (`LevelingModel`, `Store/Social/*`) come after K3.5.
- [ ] **K2.10** The Health opt-in core (25 §2, §9.4, §9.6; 20 §4, §9, §11):
  `HealthPolicy`, `HealthConsent`, `HealthGate`, `HealthAccess`,
  `HealthLinkFlow`, `HealthJoinConsent`, `HealthReview`, `HealthWords` and
  `HealthCopyScope`, with
  25 §9.6's vectors (P1–P29, S1–S8, R1–R9, T1–T12, F1–F18, W1–W22, D1–D10,
  Q1–Q2) in `HealthConsentTests`. Also 20's pure files, so the gate is
  tested on Linux: `HealthMetric` ids with `isWritable` and the new
  `HealthMapping` (20 §9's table as data), `HealthSyncID`, `Intervals`,
  `MoodMapping`, `HealthDayValue`. After K2.9, and after K2.4a and K2.1b,
  whose `privateFieldKeys`, `routeVisibility`, `orderedColumns`,
  `storedSportOf` and `countWords` the new vectors read.

### Phase 3 · Network, services, store

- [ ] **K3.1** Net: transport, encoding, `BFFClient`, the `AuthSession`
  state machine, the repo agent, the PostgREST AppView client, public
  Bluesky, the identity resolver (its errors keep the HTTP status, C-107),
  `CallbackQuery` (03 §3), with fake-HTTP tests (03 §5). Since #166 and
  P9.1 also:
  - write access: `WriteAccess` and its value types first, then
    `BFFClient`'s `grants`, `hasWriteAccess` and `requestAccess`, the
    `SCOPE_MISSING` tagging (C-130), then `AuthSession`'s (03 §5.2 rows 22
    to 31, §5.17's `WriteAccessTests`); since P10 with `allowedFor` and
    the list form of `hasWriteAccess` (03 §3.4), and the caller is 14's
    book and film sheets (C-132);
  - several accounts (03 §2.2a): `AccountList` (§5.2a, if K2.7 hasn't
    brought it), the token store's per-account members, `BFFClient`'s
    accounts (§5.2 rows 32 to 34), `AuthSession`'s accounts over a fake
    coordinator (row 35), and the calls `as did` and `agent(as:)` (row 36;
    a write goes out as its own account, C-128);
  - `WebAuthenticator.authenticate(url:callback:)` with `NativeCallback`
    (C-135), and `resolveAuthURL`'s failure keeping its code, so S0.5's
    `NATIVE_CONSENT_UNSUPPORTED` reaches the words (C-137);
  - since P10, `AppConfig`'s `bookhiveURL` and `wikidataSparqlURL` (03
    §3.2; the Info.plist keys `TrackerBookhiveURL` and
    `TrackerWikidataSparqlURL`).
- [ ] **K3.2** Services and `LiveStoreServices` (03 §3): every social read
  takes `onError:` and `localOutgoing:`, and block reads fail closed (C-99).
  Also `SpaceService.loadSpaceBundle`'s parts (§5.6) and
  `FeedService.enrichEntries`' Phase 8 keys (§5.10), after K2.8's
  `FeedItem`; `IdentityService` (§5.13a, the sign-in lookup) after K2.9's
  `SignInIdentity`; and `LiveStoreServices`' writes through
  `client.agent(as: did)` (C-128), which K3.6 needs. Since P10 also 14's
  `CatalogService`, `LibraryService` and `LibraryWriteWords` (14 §4's L5,
  §3.7, §3.8), with `CatalogServiceTests` and `LibraryServiceTests` (14
  §5.2, §5.3) over fake HTTP, after K2.4b and K3.1's `RepoAgent`,
  `HTTPTransport`, `AppConfig` and errors.
- [ ] **K3.3** Store foundations: leaf stores (with `ToastCenter`'s
  `actionTTL` and `hold`, `SyncStatus.waited`, `CelebrationCenter.retract`),
  the outbox and its JSONL log, snapshots, the pure store logic including
  `LeakRule` (02 §4 steps 1–5). Since Phase 8 and P9.1 also:
  `OutboxOp.since` and `versions` and the `{"puts"}` batch line; the pure
  `DrainOrder`, `PartVersions` and `WriteLedger` with 02 §5.27 to §5.30;
  `ToastCenter`'s `leaving` and `leaveInterval` (C-125) and `clear`, and
  `ComposeRequests.clear`; and `Store/Core/StoreTypes.swift`'s plain types,
  the import's included (`ImportWorkout`, `ImportResult`, `ImportSkip`,
  `ImportSkipReason`, `ImportRoutes`, `RouteWriteState`).
- [ ] **K3.3a** The import's model (09 §3.7 and §3.8):
  `WorkoutImport.swift` and `WorkoutImportState.swift` (W3 and W4), with
  09 §5.6 and §5.7. After K2.1c, K2.4a (`routeVisibility`), K2.5
  (`TrackerForm`'s route words and `TrackerPage.dayWords`) and K3.3's
  import types.
- [ ] **K3.4** `TrackerStore` core and the entry actions (02 §4 steps 6–7),
  with the `noAccount` guard first in every mutation, refused writes and the
  one dropped-write toast, `retrying`, the early preferences publish, and
  `loadFacts`, `ownRecords` and `ownBlockRead` (00 §3.18, C-97 to C-100).
  Also, after K2.1a, `unitsViewer`, `localeChanged` and the app's locale
  glue (02 §4 step 6, §3.9) with 02 §5.34.
- [ ] **K3.5** Trackers, projects, folders, challenges, social, dashboards,
  singletons, check-ins (02 §4 steps 8–10). Also the create, update, copy
  and clone backstops (07's `cleanMeasure`, 08's `cleanFieldPrivacy`, 09's
  `cleanRoutes`), the `entryMode` lock and the workout clone, with 02
  §5.33, and `setUnits` with the singletons. Since P9.2 the copy's
  restart (`restartedGoal`, `startDate` re-stamped; 02 §4 step 8, §5.33)
  comes after K2.2's step 8 (built).
- [ ] **K3.5a** Books and films' store and sheet models (14 §4's L6 and
  L7): `Store/LibraryStore.swift` (`LibraryStatus`, `LibraryEntry`,
  `LibraryAccount`, `LibraryStoreEnvironment`; 14 §2.10, §3.9) with
  `LibraryStoreTests` (14 §5.4) over a fake environment, so the count
  (02's `syncLibraryCount`) is a fake until K3.6; then
  `CatalogSearchState`, `LibrarySheetState` and `LibraryPartsWords` (14
  §3.7, §3.10) with `CatalogSearchStateTests` and `LibrarySheetStateTests`
  (14 §5.5). After K3.2's library services, K3.3's `StoreClock` and
  `ConnectivityProvider`, K3.4's `did`, and K3.1's
  `RequestAccessOutcome` and `AccessWords`. 02 §3.10's sign-out calls the
  store's `reset()` (K3.6).
- [ ] **K3.6** Spaces, connections, auto-share, notifications (02 §4 steps
  11–13). Since P9.2 and P10: the connections take
  `syncLibraryCount` and `records:`/`capped:` (02 §2.11, §5.20; the live
  half of K3.5a's environment), and the auto-share goal latch keys on a
  goal counting from its start (02 §2.12, §5.15), after K2.2's step 8
  (built). Then, each with its tests:
  - the private parts (step 11a, 02 §5.31 and §5.32), after K2.4a's
    `FieldPrivacy` and K3.2's `loadSpaceBundle` parts;
  - the area selectors and writers (step 11b, 02 §5.35 and §5.32's area
    rows), after K2.7a;
  - the import, `importWorkouts` with `routeWriteState` and
    `heldEntryRkeys` (step 11c, 02 §5.36 and §5.32's import rows), after
    K2.1b and K3.3a;
  - several accounts (step 14a, 02 §5.37), after K3.1's accounts and
    K3.2's writes as their own account: `unsyncedChanges`,
    `deviceClock(of:)`, `forgetAccountOnDevice`, `SnapshotCache.json` and
    `remove`, `SpaceStore.forgetCache(of:)`, `NotificationStore.reset`,
    `StoreSignOut`'s switch and forget with `leaving` and `arrived` (and,
    since P10, `libraries:`, step 14b: 02 §3.10, §5.37),
    `CelebrationCenter.reset()` and the `AccountChangeHandler` protocol.
    The app's `AccountChangeHub` (C-129) is wired in A4.3; each module's
    handler joins it with that module.
- [ ] **K3.7** The widget snapshot, the intent inbox and the Health overlay
  (00 §3.17), with 25's consent half (25 §9.2, §9.5): `HealthDeviceStore`
  over an injected `HealthDeviceFile` (a read that throws holds writes until
  `reload()`, another version is moved aside, `update` says whether it
  reached disk); the gated `TrackerStore+Health` path (overlay always, outbox
  only on `.publish`); the merge rule (a stored manual day wins) and
  `glanceEntriesByTracker`, with its workout rule (C-209); the drain
  re-check of `auto` puts, the `origin: "health"` re-check and the purge
  with their part ops (C-210); *Delete them* by the ledger's `copied`;
  `Outbox.removeQueued(where:)` and the purge on stop;
  `HealthOverlay.removeAll(did:)` (C-216); `IntentInbox`'s
  `InboxRequest.did` (C-223); and the Health clean-up through the
  account-change hub (C-47). After K2.10 and K3.6's several-accounts step.
- [ ] **K3.7b** The Health workouts core (20 §7.6): `HealthWorkouts`,
  `HealthWorkoutLedger`, `HealthWorkoutLedgerStore` and
  `TrackerStore+HealthWorkouts` (the pass against a fake `HealthSource`),
  C-209's view and C-210's marked ops, with `HealthWorkoutTests` (20 §11).
  After K3.7, K2.1b, K2.1c, K3.3a and K3.6 (the import and the
  several-accounts step, for C-216).
- [ ] **K3.8** Supporters in TrackerKit (24 §6): `SupportPlans`,
  `AppStoreSubscription` and the readings, `SupportSheetModel` (with
  `isMine`), `SupportWords`; `SupporterService`'s `appAccountToken` and
  `verifyAppStore` and `SupporterInfo.sources`; `AppConfig`'s `termsURL` and
  `privacyPolicyURL`; `SupportModel`'s App Store inputs (the token also
  loads when `storeChanged` reports a tokened subscription) and its account
  change, `accountChanged(to:)` and `forgetToken(of:)` (24 §6.7). Suites:
  `SupportSheetModelTests` (24 §6.8), the new `SupportModelTests` and
  `SocialServicesTests`' cases (24 §10.1, its P9.1 rows included). After
  K3.2 and K3.5.

### Phase 4 · App shell and design system

- [ ] **A4.1** Tokens in SwiftUI: colours through a `nonisolated` dynamic
  provider (00 §6.4), type with Dynamic Type, metrics, shapes (10 §3–5).
  Also the asset half of the launch-colour check: `LaunchBackground`
  equals `NeutralTokens.page` (moved from K1.4).
- [ ] **A4.2** Every primitive, the page-structure primitives and
  `ConceptIcon`, plus a DEBUG gallery screen (10 §6–7, §9–11). Since Phase
  8 also `RouteLine` (no basemap, C-198), `.justDone`, ProgressBar's
  `.tint` tone and moving fill, TrackerRow's `details`, Tile's
  `valuePending`, AmountInput's and Stepper's `decimals` and fitted
  figure, ListRow's `density` and lit-row rules (10 §9.6), `RowIcon` 36,
  Disclosure's row alone, FeedCard's `media`, the toast's and UndoStrip's
  motion, and gallery pages matching the web gallery's sections 20 to 23.
  Since `7ad3c23` also `StarRating` (10 §9.4, with its UI test),
  `ScrollFoot` and `.scrollFoot(…)` (10 §6.5, §9.2), `.scrollEdges(_:)` (a
  drawn mask over `onScrollGeometryChange`) on `SheetScaffold`'s body (10
  §9.7), `InspectorPanel`'s (10 §9.2) and the Ledger's sideways scroller
  (10 §9.9), ProgressBar's `mark` (10 §9.8) and `SolidHero`'s
  `progress.mark` (10 §9.6), the `film` glyph asset (10 §7); ListRow's
  second initialiser, with `subtitle` and `value` as drawn views and an
  `a11yValue` (10 §9.6); DayPicker bound to TrackerKit's `DayChoice` with
  `range: PartialRangeThrough<Date>` (10 §9.4; after K2.5's
  `TrackerPageLog`, where 05 declares `DayChoice`); `ConceptTextArea`'s
  cap, a browser's `maxLength` in UTF-16 units (10 §9.5); `SheetScaffold`'s
  head with and without a leading, and the rule for a foot `Close` beside
  the ×, both kept, the foot's carrying `.cancelAction` (10 §9.7); and
  their gallery specimens (10 §11), with one each for a sheet with a
  leading and a row with drawn slots. After K2.9's `ScrollEdgeState`,
  `StarSteps` and `ProgressBarGeometry`. Check on a device what 10 §6.5
  and §12 item 16 mark unverified (23 §6.6's checks, 23 §8 item 14; Known
  risks).
- [ ] **A4.3** The app:
  - `TrackerApp` and `AppContainer` (00 §3.15, C-41).
  - The gate, the phone `TabView` and iPad `NavigationSplitView`, the router
    and deep links (00 §3.14; every received URL per C-96), toasts (C-105),
    sync status, the running-clock accessory, theme (11 §1–2).
  - Each page's own loading shape (`BootPlaces`), `LoadErrorCenter` and
    `LoadRetry`, focus back to the opener (`RouteFocus`), `RecordUriState`,
    and 10 §5.5's motion through `PageTransition` (11 §2.1, §2.16–2.18).
  - The app glue (02 §3.9, 02 §4 step 14): connectivity, foreground resync,
    boot and sign-out; and `Tracker/App/AccountChangeHub.swift`, the one
    hub for every account change (C-129), set by `AppContainer.live()`.
  - The `to.atpota.tracker.refresh` background task
    (`Platform/Background/BackgroundTasks.swift`, C-44).
  - Since `7ad3c23`: the `hardwareKeyboard` environment set at the scene
    root from `GCKeyboard.coalesced` (whatever the Keyboard shortcuts
    setting says; 10 §6.5, 11 §2.3), the `.library` overlay (11 §2.8;
    the sheet itself is A5.10a's), and `AppConfig`'s two Info.plist keys
    for the catalogue (03 §3.2).
  - A DEBUG `-fixture <variant>` launch argument that boots
    `AppContainer.preview` with a fixed clock at the fixture's moment: the
    iOS counterpart of `scripts/preview/shoot.mjs`, which every screen
    comparison uses.
- [ ] **A4.4** Sign in, create an account, the landing, not found, and the
  Keychain token store (11 §10–12; 03 §3). The sign-in is steps since P9.1
  (Welcome back, the handle, "Is this you?"); Welcome back can ship before
  the Accounts sheet (A5.17). Needs S0.5 deployed, and K3.1 and K3.2 (the
  accounts and the sign-in lookup). The landing is a board of real tiles
  since P7.5, so it also needs K2.7's `LandingModel` and A4.2's `Tile`; its
  legal links (and Settings' About rows) need 24 §9.2's `TrackerTermsURL`
  and `TrackerPrivacyPolicyURL` and a published `/privacy` page with the
  iOS facts (I-48, I-74) before the first TestFlight build that shows them.

### Phase 5 · Screens

- [ ] **A5.1** Home (11 §3).
- [ ] **A5.2** The check-in and its summary (11 §4–5), with
  `WorkoutFormView`'s rewrite and the measured amount card (after K2.1a,
  K2.4a's locks and K2.1b), and the imported-workout linking: an imported
  `auto` row answers that day's card (after K3.6's import).
- [ ] **A5.3** Check-ins, one check-in's setup, local reminders (11 §6–7).
  Reminders follow the active account: a change removes the last
  account's and plans the next one's (C-197).
- [ ] **A5.4** The log sheet and the journal composer (11 §8), with
  `WorkoutLogBody` (§8.4) and the measured inputs, after the same ports as
  A5.2's workout card.
- [ ] **A5.5** First run (11 §9).
- [ ] **A5.6** Trackers list, areas on the list, New area, board (12 §2–4,
  §3.1 and §3.2, without §4.6). Build 12 §1.5's shared cards first
  (`LoadNotice`, `MissingRecordView`). After K2.7a and K3.6's area writers
  (`setAreaMembers`, `seedArea`, `createArea`).
- [ ] **A5.7** Custom boards and charts (12 §5–6).
- [ ] **A5.8** A tracker's page, the iPad board inspector, each substrate's
  parts, someone else's tracker (12 §4.6, §7–9). Since Phase 8 also the
  metric tiles (§7.11), a workout's route head and parts (§7.12, §8.7),
  the private holds (§7.3, §8.3) and someone else's tiles (§9.1, §9.3),
  after K2.4a and K2.1b; and Import from a file (§7.13) with 09's
  `WorkoutImportViewModel` (W5), after K3.6's import, K2.1c and K3.3a, 23's
  `PickedFiles` (returning `WorkoutFileBytes`) and `WorkoutFileTypes`, 00
  §1.3's proposed edit 11 (the GPX type declaration, 23 §6.18) and 11's
  `.import` overlay. Since P9.2 the head's pace note and the bar's mark
  (§7.6) and Pace and Checkpoints with Start again and Add (§7.14), after
  K2.5's `TrackerPage` pace and A4.2's ProgressBar `mark`; Pace and
  Checkpoints (`GoalPlanView`) also read 04's `ProjectModel.goalPartsHold`
  (04 §4 step 11, wave 4), so they wait on K2.4a (K2.2's wave 3 is
  built); since P10 the
  foot pinned through `.scrollFoot` (§7.4) and a library tracker's head,
  foot and body slots (§7.3, §7.4, §7.6), whose parts are A5.10a's.
- [ ] **A5.9** Tracker settings (12 §10), with Measures, Sport, Areas, a
  column's Who can see it, the workout editor and Routes, Metrics and the
  export notes: after K2.4a's `MetricForm`, K2.7a, K2.1b, and K3.6's
  `privatePartSpace`, `ensurePersonalSpace`, `partsState` and
  `toggleFolderMember`. Since P9.2 the goal's plan, Counts, By when and
  Checkpoints with their blockers, `?add=checkpoint` (§10.6, §10.11), after
  K2.9's `GoalFormState` plan helpers; since P10 a library tracker's How
  you log it, Check-ins and From another app (§10.5, §10.7, §10.9: 14's
  `LibrarySectionView` in place of the connection's fields).
- [ ] **A5.10** New tracker: the four steps and the one page, with A
  workout and its sport, Measures, a column's Who can see it and areas
  (12 §11): after A5.9's ports. Since P9.2 the goal step's plan (§11.5);
  since P10 Books and Films after A game (§11.3, 14's
  `LibraryDraftFields`) and the steps' foot through `.scrollFoot(hint:)`.
- [ ] **A5.10a** Books and films' screens (P10, D-31; 14 §6 to §10):
  `LibrarySheetViewModel`, the book and film sheets with their search,
  `LibraryPartsView` (the shelf, the diary and the watchlist),
  `LibrarySectionView`, `CoverView` and `LibraryDraftFields`, in the
  slots A5.8, A5.9 and A5.10 leave. After K3.5a, A4.2's `SheetScaffold`,
  `ConceptSearchField`, `StarRating`, `DayPicker` and `LoadingRegion`,
  A4.3's `.library` overlay and 13's `ConfirmSheet` (C-39); the step-up
  through K3.1's `requestAccess` (C-132). Its shots are 14 §10.8's
  (F7.2).
- [ ] **A5.11** Friends, the activity page, people search, Discover (13 §2),
  with the card's route (after 12's `RouteFigureView` and K2.1b).
- [ ] **A5.12** Profiles, report and block, notifications (13 §3–5).
- [ ] **A5.13** Groups, challenges, Start something together, leaderboard
  (13 §6–9). The stopped challenge (§7.6) after K2.4a's
  `challengeCountProblem` and K2.8's `challengeProgressFor`; `ChallengeRow`
  and `UnreadRow` with `compact:`, before A5.13a. Since P9.2 the pace
  under your figure and on Home's card (§7.4), after K2.8's `paceLine`;
  since P10 a library tracker's foot on the challenge opens its sheet
  (§7.7), after A5.10a.
- [ ] **A5.13a** An area's page (12 §3.3 to §3.7; the `.area` route of
  00 §3.14): it draws A5.6's tracker rows and A5.13's `ChallengeRow`.
  After A5.6, A5.8 and A5.13. Until it lands, a folder's permalink may
  push `.notFound`, never the old redirect.
- [ ] **A5.14** You, achievements, edit profile (13 §10, §13, §15).
- [ ] **A5.15** Settings and its sheets, invites and referrals, private
  spaces, blocked accounts, Agent access (I-39) (13 §11–12, §14, §16–17),
  with the Units row and sheet (after K2.1a and K3.5's `setUnits`), Your
  data's parts hold (after K2.7's `accountPartsHold`) and the legal rows,
  which open the Safari sheet (C-206, I-74). Until N6.5 the Support
  row shows only to existing supporters, read-only (C-93); the Apple Health
  row and screen come with N6.3b.
- [ ] **A5.16** The signed-out public pages (D-22, 00 §8 I-3): the router's
  public routes, `PublicBar` and Back on a cold visit (11 §2.15, C-102), then
  the read-only variants of a tracker and its history (12 §9.4) and of a
  profile, a challenge and a check-in (13 §1.5), with 10's read-only
  primitive forms (FeedCard's figures); public pages carry no App Intents
  entity (21 §9). Reached only through a link the app
  receives, so it waits for I-7's universal links to matter; drop it if the
  owner keeps iOS sign-in-first. After A5.8, A5.12 and A5.13.
- [ ] **A5.17** Accounts on this device (P9.1, D-29): the Accounts sheet
  (11 §11.3), the `.accounts` overlay, the Accounts row in You and
  Settings, Sign out's carry-on (13 §12.10), and the in-process swap
  (C-197, C-127, C-129). After K3.6's several-accounts step, A4.4, A5.9,
  A5.14 and A5.15. Its test drives a switch with a held composer request,
  a check-in cover open, a Live Activity running and reminders planned,
  and checks none survives into the next account; that Trackers comes
  back as the list grouped by check-in, with no board or selection (12
  §1.6); and that a tracker's settings with unsaved changes asks first
  (I-79, settled).

### Phase 6 · Native only

Every item here also needs K3.6's several-accounts step: each module's
clean-up is its row of the account-change hub (C-129).

- [ ] **N6.1** Built on 21 §3–4, C-16 and C-73; decisions I-21 and I-22.
  Owners follow 00 §4.4.
  - Widgets: Today (21 §10.1), Next check-in (11 §3.9), Challenge standing
    (13 §18).
  - The three controls: timer and mark done (21 §10.2), start a check-in
    (11 §14).
  - The Live Activity for the running timer (21 §11), following 21 §11.2's
    account rule.

  Every figure a widget prints follows 21 §10.3. Needs K3.7's `IntentInbox`
  with `InboxRequest.did` (C-223).
- [ ] **N6.2** App Intents and entities, App Shortcuts and Siri phrases,
  Spotlight, onscreen awareness, the focus filter (21 §5–9, §12–15),
  including signed out (C-97, I-53) and the account-change clean-up (C-103,
  C-222, C-223). Since Phase 8 also `IntentUnit` and the unit on
  `LogValueIntent`, `WorkoutTrackerEntity` and `LogWorkoutIntent`, areas in
  `FolderQuery`, the Focus filter's and the Today widget's configuration,
  and the export's parts wait (21 §3.6, §6.3, §7.1, §7.12, §12, §13). After
  the K2 ports of 05 (`ExportData`), 07, 08 and 09; TrackerKit's
  `IntentLogging` and its Linux suite (§7.1, §7.12 vectors) can land with
  those K2 items.
- [ ] **N6.3a** The HealthKit engine behind `HealthGate`: authorization,
  Health to tracker, tracker to Health, the sync engine and background
  delivery (20 §2–9, §11), reading only on `.read`, saving only on `.save`,
  publishing only on `.publish` (C-84); plus `Platform/Health/`
  `HealthAccessProbe` and `HealthDeviceFileStore` (25 §9.7). Decisions
  I-12 (decided) to I-16. Not 20 §10: I-13 and C-8 keep the off-lexicon
  `health` key (+ `publishFrom`). After K3.7.
- [ ] **N6.3b** The Apple Health opt-in screens (25 §2–§8): the link sheet
  (choose, stop, copy confirmation, the one-button explainer, Apple's sheet,
  the outcome); a tracker's Apple Health section; the Apple Health review
  screen with *Stop everything* and its Settings and You rows; New tracker's
  *From Apple Health* kind with the sensitive-preset rules and step 4's
  *Where its figures go*; the first-run step; the challenge Join consent
  box; and 25 §7's other surfaces. Since Phase 8 also the workout presets,
  the copy confirmation's workout lines, origin `.scope` and its Save hook,
  and the `widened` and `otherReader` states. Both themes, iPhone and iPad,
  VoiceOver per 25 §8; log 25 §12's device checks here (items 1 to 11),
  and with two accounts signed in, that a switch keeps both accounts'
  links, that Apple's sheet doesn't ask the second account again for a
  type the first allowed, and that signing one out leaves the other's
  observers running. After A5.5, A5.9, A5.10, A5.13, A5.15 and N6.3a.
- [ ] **N6.3c** HealthKit workout import (20 §7.6): `HealthSync+Workouts`,
  `HealthWorkoutLedgerFileStore`, the workouts and route observers and the
  per-column read requests; a workout tracker's link sheet and words come
  with N6.3b. Log 20 §12 items 16 to 19, checked on a device. After N6.3a
  and K3.7b.
- [ ] **N6.4** Foundation Models: the availability gate and service
  (22 §10.2, §12). Then only I-17's default set:
  - idea shaping in New tracker and first run (22 §11.2), following C-225
    (Phase 8's measures, workouts, metrics, columns and areas);
  - the check-in question `Suggest` button (11 §7, `CheckinQuestion`), with
    the reader's unit and a workout's sport (22 §11.4).

  English only, hidden when the model is unavailable (22 §11.0, §13–16;
  decisions I-17 to I-20). Log in words, the weekly reflection, note
  starters, chart readings and alt text wait for I-17. Needs the K2 ports
  of 05 and 07.
- [ ] **N6.5** Support the app with StoreKit (24 §7–§8):
  `Platform/Store/AppStoreSupport.swift` and `StoreKitMapping.swift`, the
  rewritten `Screens/Settings/SupportSheet.swift` (every state's copy, 24
  §8.3), `AppContainer` wiring (`support`, `appStore`, `start()` at launch),
  `SupportModel`'s row of the account-change hub (24 §6.7: C-229),
  `Config/Tracker.storekit` made in Xcode and the scheme (00 §1.3 edit 10,
  24 §9.3, §9.6), the `PurchaseHistory` entry in `PrivacyInfo.xcprivacy`
  (24 §9.5), `TrackerTests/Store/AppStoreSupportTests.swift` (24 §10.3) and
  the DEBUG `-support-state` shots (24 §8.7). After A5.15 and K3.8; S0.7
  deployed for a purchase end to end.

### Phase 7 · Finish

- [ ] **F7.1** Accessibility: a VoiceOver pass, the largest Dynamic Type
  sizes, `performAccessibilityAudit` on every screen, reduced motion, and the
  web's P7.3 rules as 10 §8 maps them (names start with their visible words,
  nothing drawn over a focused control, focus after sheets and steps)
  (10 §8, §11).
- [ ] **F7.2** Shots of every screen on iPhone and iPad in light and dark,
  compared with the artboards. Also the offline, "coming online" (AppView
  dark) and spaces states, and the Phase 8 screens with no artboard,
  against the web harness's variants (C-200). Since `7ad3c23` also P9.2's
  pace and the goal plan against `--variant pace` (C-200, C-203), and
  Books and Films against `--variant library` (14 §10.8; never run with
  `pace`, whose Books and Films share the names).
- [ ] **F7.3** App Store readiness: privacy manifests (the app's
  `NSPrivacyCollectedDataTypes` of 25 §10.4 and 24 §9.5, 00 §2), the purpose
  strings of 25 §10.6 (its new one included), an entitlements review, a
  check that the owner's privacy policy page (I-48) has its Apple Health
  section (25 §10.5, a web change with `POLICY_DATE` moved on) and
  supporter lines (24 §9.5) and is set as `TRACKER_PRIVACY_POLICY_URL` (the
  web's `/privacy` exists now),
  Precise Location on the label and in the manifest once a build can write
  a route (A5.8's Import from a file or N6.3c's copying; I-106), App
  Review notes for HealthKit (25 §10.3, replacing
  20 §8's, with the workout paragraph) and supporters (24 §3.4), a
  TestFlight build. Since P10 also: Search History on the label and in the
  manifest once the owner confirms I-12's third item (default: declare it,
  not linked; C-80, 14 §2.8, 25 §10.4), and the policy's Books and films
  lines (the searches go to Bookhive and Wikidata; I-48). F7.3 settles
  I-12's label confirmations with the owner; with no answer by then, the
  dictionaries waiting on I-12 in 25 §10.4's XML comment go in on their
  defaults (C-80).
- [ ] **F7.4** In-App Purchase in App Store Connect and the sandbox
  run-through (24 §9.1, §10.4): the Paid Apps agreement, the `Supporter`
  group and both products (plan B's created, not submitted, I-47), Billing
  Grace Period, both server notification URLs (Version 2), the In-App
  Purchase key, sandbox testers, the review screenshot and notes, App
  Privacy; then Request a Test Notification against the deployed endpoint
  and 24 §10.4's eight sandbox steps, logged here. After F7.3; needs S0.7
  deployed and N6.5.

## Decisions for the owner

`00-conventions.md` §8 lists 109 (I-1 to I-109), each with options and the
default the build uses until you answer; I-6 and I-12 were decided on
2026-10-20, the owner's web decisions of the same day settled I-1 (D-8),
I-3 (D-22), I-4 (D-23) and I-34, and five of those raised since are settled
(I-58, I-60, I-76, I-77, I-79). The `7ad3c23` round raised one, I-109 (a
goal's spec text round trip; default: the web's behaviour), added a
third confirmation to I-12 (Search History on the label), and left other
open points unnumbered (Books and films, the hint arrow); all are listed
with their defaults in
[Next session](#next-session-start-here), step 5. These change the most:

- **I-12 (decided 2026-10-20) Apple Health: a clear opt-in flow (25).**
  Figures from Apple Health stay on the device unless you copy a tracker's
  figures into your account, confirmed for that tracker on that device;
  copied figures are written Off your profile; sensitive types (reproductive
  health, state of mind, heart and blood pressure, alcohol) are read-only
  and never leave the device; stopping keeps your data unless you delete it.
  I-13's default follows: the `health` key on the record for everyday types,
  on the device for sensitive ones. Still open: I-42 (which types are
  sensitive) to I-46 (a sensitive tracker's public shape), and three
  confirmations inside I-12 (declare the user-content types on the privacy
  label from the first release, beside Health and Fitness, which C-80
  declares then; the App Review fallback; declare Search History for the
  book and film searches, not linked), each with its default; F7.3 settles
  the two label confirmations with the owner, and with no answer by then
  both go in on their defaults (C-80).
- **I-6 (decided 2026-10-20) Supporting the app on iOS: in-app
  subscriptions through StoreKit (24).** Monthly and yearly, the badge only,
  no Stripe, Patreon or web link on iOS. Still open: I-47 (plan B if App
  Review rejects), I-48 (Terms and Privacy policy), I-49 (a US-only web
  link).
- **I-17 Which Apple Intelligence features ship.** Default: only opt-in
  suggestions, nothing that needs a new artboard.
- **I-2 The app name** (D-14), still open on the web too. The web names the
  app in one file (`src/constants/app.js`); the port mirrors it in
  `AppInfo`.
- **I-3 Signed-out public pages** (D-22). The owner chose read-only public
  pages for the web; the port follows (A5.16) unless you want iOS to stay
  sign-in-first.
- **I-39 Agent access on iOS.** The web's Settings has it now, so the
  default changed to building it in v1 (Settings only).
- **I-50 to I-53**, raised by the 2026-11-22 update: the launch screen's
  colour, the web's two taglines, which tapped fields take focus, and the
  iOS-only signed-out words for Siri.
- **I-61 and I-100 The https sign-in callback** (S0.5). Its address
  (default: a path on the web app's own host, such as
  `https://<frontend>/oauth/native`, never an `applinks` path), its
  `apple-app-site-association` file and Team ID, and the associated domain
  in the project. Until it is set, every build signs in through the scheme
  fallback with its forced consent page.
- **I-74 and I-75 The legal pages on iOS.** Default: the web's `/privacy`,
  `/terms` and `/contact` in an in-app Safari sheet, and Apple's standard
  EULA as the Terms until `TRACKER_TERMS_URL` is set. Before submission
  the web policy must say what the iOS app keeps and where (I-48).
- **I-54 to I-109**, raised by the 2026-12-16 and 2026-12-17 updates
  (Phase 8, P9.1, P9.2 and what the build found), by heading in 00 §8:
  - Apple Health and workouts: I-81 to I-86 and I-101 to I-106 (heart
    rate, a copied workout's visibility and route, what a consent covers,
    Precise Location on the label); with several accounts, I-107 and
    I-108.
  - The store on the device (I-55 to I-59), workout files (I-70, I-97 to
    I-99), Siri and Shortcuts
    after Phase 8 (I-87 to I-93), Foundation Models (I-94 to I-96), iOS's
    Measurement System setting (I-66), the share card (I-63) and the done
    check (I-73).
  - Seven are the web's questions too (I-54, I-64, I-68, I-71, I-78,
    I-80, I-109): an answer other than the default changes both apps
    together.
  - I-79 is settled: an account change over a tracker's settings with
    unsaved changes asks first. I-60 is settled by P10: the book and film
    sheets ask for write access to Bookhive's and Popfeed's records
    (C-132). I-62 was withdrawn; I-65, I-67, I-69 and I-72 name no
    question.
- **I-25 The tab bar.** Default: the native iOS 27 glass tab bar and
  toolbars, with Concept D's flat look for the content.

## Web faults for the owner

Found while carrying the web at `7ad3c23` into the specs (S0.9, S0.10)
and while building TrackerKit against it (K2.2), one line each: where on
main, what is wrong, whether a bench fails (the lines cited hold at
`d56a583`: #179 changed none of them). The port's own choice, where it
differs, is in the spec named; nothing here blocks a build step. Fixing
them is a web change; carry it into the spec that quotes the behaviour.
A note that changes nothing anyone can see stays in its spec's log (03
§2.2 "Step-up": `useWriteAccess`'s `ask()` sends a repeated collection
as given, and the backend's step-up folds it).

- `lexicons/to.atpota.tracker.number.json` L281 and L293 (and `list`
  L225/L237, `dataset` L394/L406, `time` L245/L257, `game` L424/L436):
  `#checkpoint` says its date is "local midnight of the day" and "only
  with the goal's deadline"; the form writes noon UTC (`dayStamp`) and
  keeps a dated checkpoint with no deadline. No bench fails.
- `number.json` L225: `#goal.startDate` says it is stamped when the first
  deadline or checkpoint is set, leaving out `countFrom: 'start'`, which
  stamps one too. No bench fails.
- `number.json` L242: `#goal.checkpoints` says a dated one bends the line
  "between startDate and the deadline"; with no deadline the last dated
  checkpoint ends it (check-goal-pace L730). No bench fails.
- `src/utils/goalText.js` L54 and L281 to L282: `goalSpan` takes a `now`,
  but its callers pass none (`goalText.js` L190, `trackerForm.js` L1502),
  and `goalWords` takes none and calls `dayText` without one (L281,
  L282), so the goal's words read the real clock. **Benches fail from 1
  January 2027**: check-goal-pace L383, L385, L386 (`goalSpan`) and
  check-tracker-models L866 (`goalWords`) (04 and 05 pass the clock).
- `src/utils/spec.js` L406: `parseSpec` writes a `by` date with
  `dateToIso` (local midnight), not `dayStamp`; `dates.js` L114 to L115
  still call that the goal's form; check-goal-pace's `iso()` fixtures are
  local midnights too, so they test the fallback. No bench fails.
- `src/utils/goalText.js` L110 (`goalLine`) writes `overall` but never
  `current`, `countFrom`, `startDate` or `checkpoints`, so a spec text
  round trip turns a total over a period (`scope: 'current'`, what the
  goal form writes) into one counting every entry, and a goal counting
  from its start into one counting everything; `spec.js` L40's grammar
  lists only `[overall]` (its parser reads `current`, L435 to L437), and
  its header (L24) names neither as lossy. No web screen parses spec
  text; latent; no bench fails. Owner question I-109 (05 §2.8.4).
- `src/utils/goalText.js` L258 and L265 (`goalWords`) over
  `src/utils/trackerSettings.js` L130 (`goalMeasure`): a reach goal with
  `basis: 'count'` on a measured number tracker prints its count in the
  reader's distance unit, "Reach 20 km" ("Reach 20 mi" in imperial),
  since `goalMeasure` gives a number tracker its unit whatever the goal's
  basis. The goal form never writes a basis on a number tracker
  (`goalForm.js` L221), so only a record written elsewhere carries one.
  The port prints the same (04 §2.10.5, `GoalTextTests`). No bench covers
  it.
- `src/utils/goals.js` L161 (`PERIOD_LABEL`), `goalText.js` L173 to L195,
  L212 and L271 to L279 (the word tables of `goalClause`, `specLine` and
  `goalWords`) and `goalForm.js` L618 (`goalFormPace`'s `PER_DAY`) look a
  record's key up in a plain object, so a key named like a prototype
  member reads the member: a streak whose `cadence.frequency` is
  `toString` reads "5 function toString() { [native code] } streak" ("5
  [object Object] streak" for `__proto__`) and "goal every function
  toString() { [native code] }", and a sum over a `period` of `toString`
  gives `goalFormPace` '' where any other unknown period gives "That is
  20 a day.". Only a record written elsewhere carries such a key. #175
  fixed the same fault in `routeParse.js` and `workoutImport.js`; the
  port reads own keys ("5 day streak", "goal every day", C-179). No
  bench covers it.
- `src/utils/challengeView.js` L109 to L124: `paceLine`'s comment says
  "On pace." early in a challenge (the code, spec.md and the bench give
  ''), leaves `now` and `withTarget` out of its `@param`s and closes an
  unopened parenthesis. No bench fails.
- `src/utils/goalPace.js` L759: `paceRows` upper-cases `whenText` with no
  guard, so a met plan whose `reachedOn` is a malformed day (`'junk'`)
  throws a TypeError on the page's Pace section (the port gives `[]`,
  C-237). No bench fails.
- `goalPace.js` L47 and L52: `daysFrom` and `addDays` on an unreadable day
  key print "NaN months" ("Behind the pace, 250 km in NaN months gets you
  there.") (the port says nothing, C-237); `src/utils/shareLog.js` L106
  prints "since " for an impossible `startDate` (lexicon-invalid input
  only; the port keeps it). No bench fails.
- `src/utils/trackerForm.js` L1457 (`goalLineFor`) and
  `src/utils/trackerPage.js` L173 (`goalRowWords`) disagree for a goal
  counting from its start with no `startDate`: "24 books in all by Dec
  31" against "24 books from Jun 1, 2025 to Dec 31". 05 keeps both. No
  bench fails.
- `src/screens/tracker/TrackerBody.jsx` L183: Start again calls
  `startAgainGoal(tracker, new Date())` and its toast's `goalRowWords`
  reads the default clock, not the page's `now`; `trackerStore.js` L4240
  restarts a copy at `new Date()` too (the port uses the page's or the
  store's clock, 12 §7.14). No bench fails.
- `src/screens/tracker/TrackerSettings.jsx` L106 to L108:
  `?add=checkpoint`'s once-only guard is component state, so going back
  to that address can add a second checkpoint (read, not run; the port
  consumes the seed). No bench covers it.
- `src/utils/connection.js` L60 to L66: `unitFor` makes Films' unit
  singular never ("1 films today", Popfeed's `many` is `entries`), while
  Books reads "1 book"; a free-text unit is never singular in the pace
  words either ("1 books to go"). No bench fails.
- `src/hooks/useConnectionEditor.js` L232 to L248: connecting a free
  amount at another scale moves its goal and value metrics' targets but
  not its quick picks or entry bounds, and writes a target that isn't a
  number as 0 (`Number(t) || 0`); its comment at L66 to L70 says
  otherwise (07 fact 23 states the code). No bench covers it.
- `src/ui/gallery/sections/20-Data.jsx` L414: the caption "A mark past
  the fill, on a panel" sits over a mark (0.7) inside the fill (19/24).
  No bench fails.
- `src/state/libraryStore.js` L68 to L69: a forced load joins a read
  already in flight, so `saveLibrary`'s reread (L107) can be one begun
  before the write. No bench covers it.
- `libraryStore.js` L121 to L125 with L92: `resetLibraries` leaves a
  running read that writes its account's records back when it lands, and
  its `finally` deletes a newer read for the same key (moot on the web,
  which reloads on sign-out; the port guards it, 14 §2.10). No bench
  covers it.
- `libraryStore.js` L7: the header names an `online` field `useLibrary`
  never returns (it returns `loadedAt` and `refreshing`; data-map §2.24
  leaves out `refreshing`). No bench fails.
- `src/screens/library/LibraryParts.jsx` L57 and L66: offline the shelf
  says "Your Bookhive shelf didn’t load" and "It loads once you’re back
  online." where spec §6 says "Your shelf loads once you’re back online.",
  and nothing reads it again on reconnect; L60's "Loading again" is never
  seen. No bench covers it.
- `src/screens/library/BookSheet.jsx` L143 and `FilmSheet.jsx` L143: the
  edit's loading and gone states are titled "Add a book" and "Log a film".
  No bench covers it.
- `BookSheet.jsx` L170, L173 and L212, `FilmSheet.jsx` L172, L178 and
  L223: spec §6 has the sheet's foot disabled offline, but its primary
  button (`Add to your shelf`, `Log it`, `Add to your watchlist`, `Save`)
  stays pressable and only refuses (`save()` returns on `blocked`, whose
  words show); `Take it off your watchlist` (`FilmSheet.jsx` L219) and the
  access button are disabled (14 §9.5 follows the web). No bench covers
  it.
- `src/utils/library.js` L91 and L102: `LIBRARY_WORDS.*.empty` are never
  read; `LibraryParts.jsx` L106 and L165 write their own, with no full
  stop. No bench fails.
- `library.js` L685: `filmForm` takes `onWatchlist` (check-library L229
  asserts it), but `FilmSheet.jsx` L82, L89 and L166 never pass it and
  always start at "watched". No bench fails.
- `src/ui/StarRating.jsx` L5 (`starText`) and `library.js` L161
  (`starWords`) are two copies of the stars' words ("No stars" against
  '', different clamps). No bench fails.
- `library.js` L633 to L638: `reviewFor` runs one find with an OR, not
  "by `reviewUri`, else one naming the log" as its comment says, so with
  two reviews naming one log a save repoints the log and orphans the
  other. No bench covers it.
- `BookSheet.jsx` L47 to L50: `onShelfWords` throws on a status that isn't
  a string, and a bare `reading` (no `#`) reads "On your shelf". No bench
  covers it.
- `src/screens/challenge/Challenge.jsx` L209 to L217: the foot has no
  library case, so a Books or Films tracker counting a challenge opens the
  log sheet, which refuses (the port opens the library sheet, 13 §7.7,
  §19.1 item 28). No bench covers it.
- `src/utils/trackerPageLog.js` L92 and L97 (`refusalFor`) and the `+ Log`
  picker's words call Books and Films self-logging, though each is added
  by hand in its sheet. No bench fails.
- `TrackerSettings.jsx` L221: the comment says From another app explains
  the missing Check-ins section, but `LibrarySection` says nothing. No
  bench fails.
- `src/screens/create/NewTracker.jsx` L122: the deferred-import toast has a
  straight apostrophe ("you're") and other words than the button "Count
  the books you’ve already finished". No bench fails.
- `trackerForm.js` L271 to L286: `pickLibrary` keeps the amount's quick
  picks, which `buildFields` writes into a record nothing logs by hand. No
  bench fails.
- `trackerForm.js` L187 to L191 (`kindOf`) over `library.js` L126 to L146
  (`libraryOfConnection`, `libraryOf`): a From another app connection
  built by hand that counts `buzz.bookhive.book` with the finished
  condition, or `social.popfeed.feed.log` with `creativeWorkType` `movie`,
  becomes a Books or Films tracker with no flag: New tracker's details
  step turns into the library's (`Steps.jsx` L152), a draft in a private
  space is refused (`createBlocker`, L798), and settings draw
  `LibrarySection`, which offers no Disconnect (`TrackerSettings.jsx`
  L239 to L241). The port follows the web (Next session's step 5; 14
  §11 item 3, 12 §12.4). check-library L62 asserts the rule; no bench
  covers the flip.
- `src/ui/icons.jsx` L13 to L15: the header's glyph list leaves out `film`
  and `trophy`. No bench fails.
- `ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/preset-fields-london-2026-10-18T2020.json`:
  #176 changed `trackerGlyph.js`, an exporter input, without rerunning the
  exporter, so `film-log` and `film-count` read `form` and `amount`, not
  `film` (check-glyphs L383). Fixed: rerun and committed with K2.2's
  wave 1 (`cbf4c1d3`, S0.10).

## Known risks (check these first in Xcode)

Things the research could not confirm without Xcode. Each spec's
"uncertain" or "[unverified]" notes have the full list.

- **App Intents from a Swift package.** If Xcode 27 doesn't extract intent
  metadata from the `TrackerIntents` package target, move the same sources
  into an Xcode framework target (00 §7 C-40; 21 §17). S0.6 checks this
  first.
- **The https sign-in callback's associated domain.** Which service an
  `.https` callback needs comes from Apple's error text, not its docs
  (`webcredentials:`, the backend's O4). S0.6 checks that one reaches the
  app before the entitlement is added (23 §8 item 7, I-100); until then
  the scheme fallback signs in.
- **Picking workout files.** Whether `.fit` files can be picked with no
  FIT-declaring app installed, and whether `.gpx` files are greyed out when
  another app declares the type differently (23 §8 items 10 and 11; I-97,
  I-98).
- **`HKStatisticsCollectionQueryDescriptor` on iOS 27.** There is a forum
  report of empty day buckets. 20 §1 and §5 give a per-day
  `HKStatisticsQueryDescriptor` as the fallback.
- **The on-device model's context size** is 4,096 tokens in the docs but
  8,192 in a WWDC26 code sample. Read `contextSize` at runtime and design
  every prompt for 4,096 (22 §2).
- **Swift 6.4 isolation pitfalls**, reproduced on Linux:
  - A closure written in `MainActor`-default code crashes if a framework
    calls it off the main thread (`UIColor(dynamicProvider:)`, font
    registration).
  - A `Codable` type in a `MainActor`-default module can't be decoded off the
    main actor (23 §5.3; 00 §6.4 items 15–16).
- **`@State` is a macro in Xcode 27**, which breaks some patterns that used
  to compile (23 §2.3, §6.1; 00 §6.4 item 19).
- **The scroll edges and the stars** (`7ad3c23`; 10 §6.5, §9.4, §12 item
  16; 11 §2.3): `onScrollGeometryChange` driving a drawn mask,
  `scrollIndicatorsFlash` in place of the flow's arrow, a mask over a
  focus effect, the system's scroll edge effect beside a safe-area inset
  bar, `GCKeyboard.coalesced` at the scene root, `StarRating`'s
  `.onContinuousHover` preview, and whether a VoiceOver double-tap would
  press the middle of its row. The APIs' declarations are in 23 §6.6,
  from Apple's docs; how they behave is unverified, and 23 §6.6 lists the
  device checks (23 §8 item 14); the double-tap is 10 §9.4's. A4.2 and
  A4.3 check them on a device.
- **App Review and HealthKit on a public data store.** Apple's rule that
  HealthKit data may go only to third parties that provide a health or
  fitness service, and the HIG's "additional screens" rule (25 §10.2). The
  fallback is one flag, `FeatureFlags.healthCopying = false`, which removes
  copying everywhere.
- **App Review 3.1.2(a) for a badge-only subscription** (24 §3.4). Plan B,
  a non-renewing year, is ready but unsubmitted (I-47).
- **StoreKit code unseen by a compiler.** 24 §7's app-target Swift (no
  StoreKit on Linux): `for await` over `Transaction.updates` in a main-actor
  `Task`, and presenting `manageSubscriptionsSheet` over an open sheet, are
  the first things N6.5 confirms.

## Session log

- 2026-10-20 (Linux cloud session, no Xcode available):
  - Wrote the 14 port specs from the web app's source and research of the
    iOS 27 SDK.
  - Verified each against the source and Apple's docs: about 5,600 claims,
    about 250 corrections.
  - Reconciled them into `00-conventions.md`: two critics, 42 findings
    applied.
  - Checked that the font steps, XcodeGen and the `project.yml` sample run on
    Linux.
  - Wrote this plan and revised it after a cold-start critique (27 fixes).
  - No Swift code yet.
- 2026-10-20 (Linux cloud session, no Xcode), the owner's two decisions:
  - I-6: supporters subscribe in the app through StoreKit. I-12: Apple
    Health gets a clear opt-in flow.
  - Wrote `port/24-supporters-storekit.md` and `port/25-health-opt-in.md`,
    each with an author's pass and an adversarial pass (254 claims checked
    in the second passes, 79 corrections). 24's TrackerKit Swift ran 16
    tests on Swift 6.4.1; its backend code passed 84 checks; `sql/025` was
    applied twice in PGlite.
  - Folded both into `00-conventions.md` (I-6 and I-12 decided, I-42 to
    I-49, C-83 to C-95, pitfalls 41 and 42, §4.7 for the backend, SQL and
    web files) and into this plan (S0.7, K2.10, K3.7, K3.8, N6.3a, N6.3b,
    N6.5, F7.3, F7.4).
- 2026-11-22 (Linux cloud session, no Xcode), the specs brought up to the
  web at `71efad6`:
  - The web had moved 73 commits since `80b1978` (PRs #158 to #164: P6.18's
    states, P6.19's signed-out public pages and sign-in nonce, P7.1 to P7.5,
    the boot shapes, the landing as a board, the launch update gate).
    Lexicons and SQL had not changed.
  - Every spec was diffed against the web files it cites and updated in
    place, copy verbatim; changed vectors were recomputed with Node 22
    against `71efad6`, and new ones added for the new pure functions. Each
    spec's update log lists what it checked and what it could not (no Swift
    was compiled; no screen was shot).
  - Folded into `00-conventions.md`: §3.12, §3.14, a new §3.18, §4's new
    files and suites, §5's renames, C-96 to C-108, and §8 (I-1, I-3, I-4,
    I-34 to I-37 settled by the owner's web decisions; I-39's default
    changed; I-50 to I-53 raised). This plan gained A5.16 and the scope
    notes above.
  - Not ported, by design: the service-worker update gate, the View
    Transitions API (its kinds are mapped to native navigation), the
    iOS-PWA viewport fix, the preview harness's axe tooling.
  - No Swift code in `ios/` yet.
- 2026-12-16 and 2026-12-17 (Linux cloud session, no Xcode), PR #174: the
  specs to the web at `2ac5180`, the two backend changes, and TrackerKit
  begun:
  - The specs were brought to `ddecb23` (PRs #163 and #166 to #169: Phase
    8, write access, motion, the legal pages), with three new specs, 07,
    08 and 09, then to `2ac5180` (#173's P9.1, several accounts, and #172),
    with verification and reconcile passes and what the build found
    carried back in. Each spec's update logs say what was read and checked.
  - Built, not deployed: S0.5, the native sign-in redirect (the https kind
    and the scheme fallback; 262 checks), and S0.7, App Store supporters
    (`sql/027`; 184 checks, the web's check-referrals 21).
  - TrackerKit on Swift 6.4.1 (Linux): S0.2's package half, S0.4's data
    half, and K1.1 to K1.4 with their follow-ups (01's import dates,
    C-115 and C-116; `HealthLink`'s aggregations; the `.none` lint,
    C-117): 259 tests in 30 suites, no warnings; the three exporters
    write nothing on a second run.
  - Folded every spec's "For 00 and the README" list: 00 gained C-109 to
    C-236 and I-54 to I-108 (I-58, I-76, I-77 and I-79 settled, I-62
    withdrawn), and this file its status, the specs table, the backend
    changes as built, TrackerKit on Linux and the plan's new items (S0.8,
    K2.1a to K2.1c, K2.4a, K2.7a, K3.3a, K3.7b, A5.13a, A5.17, N6.3c).
  - No app code yet, and nothing has run on a Mac.
- 2026-12-17 (Linux cloud session, no Xcode): TrackerKit's routes fixtures
  and Phase 2's first items:
  - Built on Swift 6.4.1 (Linux): S0.8, the export tool's routes part (69
    workout files and three JSONs; a second run writes nothing); K2.1
    (`Dates`, `DurationText`, `NumMath`, `Schemes`; 53 tests); K2.1a
    (07's units and figures; 43 tests); K2.1b (09's `Workout` and
    `WorkoutRoute`; 66 tests); and K2.1c (the GPX and FIT readers and
    `WorkoutFileReader`; 57 tests). With `PackageTests`' 2 new: 480 tests
    in 45 suites, no warnings.
  - Each item was built, then checked by a second agent against the JS
    with Node 22 (differential runs: 501,691 cases for K2.1a, 59,085 for
    K2.1b, fuzzed GPX and FIT files for K2.1c), which fixed what it found
    in code and tests; then a critic pass and a fix pass.
  - What the build found went back into 01, 04, 05, 07 and 09 (each has a
    dated Build log) and into 00 (§1.1, §4.6, the tools table, pitfalls
    43 and 55, C-149, C-158, C-178 and C-180 amended; no new C or I).
    Notable: `TrackerJSON.decode` reads the large fixtures, the
    `decoder` being some 15 times slower under `swift test`; the GPX
    tokenizer is linear where the web's is quadratic on unmatched `<`;
    and K2.1's range in this plan was wrong (wave 1 ends with K2.2).
  - Left: 07's `GoalStatus` overloads (K2.2), 09 §5.5.8's "With 07" rows
    (K2.4a), and two K1.1 gaps (`DateWords` before 1582, `JSEpoch.localMs`
    clamping at ±10⁸; 04 §3.2). Still no app code, and nothing has run on a
    Mac.
- 2026-12-17 (Linux cloud session, no Xcode): main merged into this branch
  at `42a9fe7`:
  - #177 (P9.2 and P9.3, D-30: a goal's plan, its checkpoints and the
    pace) had edited 01, 04, 05 and 06, which conflicted; each was
    resolved, keeping this branch's text and carrying #177's into it, and
    checked by a second agent against main's JS with Node 22.
  - TrackerKit took #177's `#goal` (`startDate`, `countFrom`,
    `checkpoints`, `Checkpoint`) and 04's `Dates.dayStamp` and `stampDay`:
    487 tests in 45 suites, no warnings; the exporters write nothing.
  - #175's three web fixes are on main: the logout no longer logs part of
    a token, the import's tables read own keys (C-179 stays the port's
    rule; the web now gives the port's results), and `check-tokens.mjs`
    passes. 03, 09 and 10 now say so; 00 has the merge's review note.
  - Left: the rest of #177, listed as S0.9, before K2.2's wave 3; two web
    faults for the owner (S0.9's last lines). No new C or I. Still no app
    code, and nothing has run on a Mac.
- 2026-12-17 (Linux cloud session, no Xcode): the specs to the web at
  `7ad3c23`:
  - S0.9 carried the rest of #177 (P9.2 and P9.3, D-30) into 01, 02, 04,
    05, 06, 07, 10, 11, 12, 13 and 22; S0.10 carried #176 (P10, D-31:
    Books and Films in Bookhive's and Popfeed's records, and the scroll
    edges) into a new spec, 14 (Books and films), and into 01, 02, 03,
    05, 10, 11, 12, 13, 20, 21, 22, 23, 24 and 25. Each spec's dated
    update log says what it read and which vectors it computed (Node 22,
    at `7ad3c23`); a verification pass per spec, then a reconcile pass.
  - 00 gained one ruling, C-237 (an unreadable day key in `GoalPace` says
    nothing), and one owner question, I-109 (a goal's spec text round
    trip, 05 §2.8.4; default: the web's behaviour); I-60 is settled by
    P10's book and film sheets (C-132).
  - The data exporter's rerun rewrites one fixture, the presets' (Films'
    two glyphs), committed with K2.2's wave 1 (`cbf4c1d3`); the tokens
    and collation exporters write nothing.
  - This file: the status; the specs table (14); the architecture's Books
    and Films; Mac setup's catalogue keys; S0.9 and S0.10 ticked; K2.2's
    wave 3 and the check-in flow's place (04 §4, wave 4); P9.2's and P10's
    parts in K2.4a to K2.9, K3.1 to K3.6, A4.2, A4.3, A5.8 to A5.13, F7.2
    and F7.3; the new K2.4b, K3.5a and A5.10a (14 §4); the owner's open
    points in Next session's step 5, I-109 among them; Web faults for the
    owner (the spec text round trip's line restated, I-109); the scroll
    edges' risks, whose APIs 23 §6.6 now declares; and the backend
    changes' line now says they are deployed, as the status and S0.7's
    paragraph do. From the reconcile: A4.2 gained ListRow's drawn slots,
    DayPicker over `DayChoice`, `ConceptTextArea`'s cap, `SheetScaffold`'s
    head and the foot `Close` rule (10 §9.4 to §9.7), and cites
    `SheetScaffold` at 10 §9.7 and the Ledger at §9.9; A5.8's Pace and
    Checkpoints wait on K2.4a's `ProjectModel.goalPartsHold`; Next
    session's step 1 gives 00's reading as about 2,300 lines.
  - No K item changed state in this round's docs. Still no app code, and
    nothing has run on a Mac.
- 2026-12-18 (Linux cloud session, no Xcode): TrackerKit K2.2's waves 1
  and 3, and what each found folded into the specs:
  - Built on Swift 6.4.1 (Linux), `cbf4c1d3`: 04 §4 steps 5 to 7,
    `Metrics` (39 tests), `Rollup` (21), `Analytics` (42) and
    `GameAnalytics` (14): 603 tests in 49 suites, no warnings. With it,
    the presets fixture rerun for #176 (S0.10); a second run of each
    exporter writes nothing.
  - Each item was built, then checked by a second agent against the JS
    with Node 22 in many zones (2,040,000 checks for `Metrics` alone),
    which fixed what it found; then a critic pass (over two million more
    probes): no mismatch outside the differences 04 records.
  - Folded with the `7ad3c23` reconcile: into 04 (what was built, where
    it reads as the JS does and where it can't) and 00: C-238 (a
    `habitStreak` target below 1 reads as 1; the JS walk never ends),
    C-239 (a day key V8's legacy parser still reads past the added time
    reads as no day, beside C-180) and a §6.4 pitfall (an `indirect enum`
    tree's depth is capped, `Rollup.maxDepth` 512). This file: the
    status, the counts, Next session, K2.2, K1.1's Left (`DateWords`
    traps on Linux for a backward-link zone id) and the zone data note
    in TrackerKit on Linux. The next free numbers are 240 for a ruling
    and 110 for an owner question.
  - Critic (2026-12-18): this file after the round's critics. Search
    History is I-12's third confirmation, not an unnumbered point (Next
    session's step 5, Decisions for the owner, F7.3): declared once the
    owner confirms (default: declare it, not linked), its manifest
    dictionary meanwhile in 25 §10.4's XML comment. S0.9 and this log name
    01 among #177's specs, S0.10 and this log 22 and 23 among #176's.
    K1.1's Left gives the `gregorianStartDate` that matched V8
    (`Date.distantPast` is not early enough; Linux probe, Swift 6.4.1) and
    adds the `hi-IN` and `ru-RU` labels and `JSCalendar`'s clamp. The zone
    data note's Dublin runs 1925-09-20 to 1925-10-04 (Node 22's tzdata
    2026e against Foundation's 2025b, hour by hour), and the note takes
    00 §4.6's whole list from an hourly sweep of the 443 zone ids
    (`El_Aaiun`, `Chisinau`, `Bogota`, `Tijuana`, the links). Phase 2's
    intro puts K2.2's steps 5 to 7 after K2.1a and K2.1b, whose internal
    helpers they read (04 §4 wave 1). Web faults: the
    `goalText.js` entry names `goalWords` (L281, L282) as the reader of
    the clock that fails check-tracker-models L866 from 2027 (both benches
    rerun with the clock at 2027-01-05: 3 of 405 and 1 of 1631 fail); the
    sheets' offline foot is its own entry (`BookSheet.jsx`,
    `FilmSheet.jsx`), not `LibraryParts.jsx`'s; a hand-built connection
    that matches a library's has an entry; `icons.jsx`'s range is L13 to
    L15; the lead says a note no one can see stays in its spec's log.
  - Critic (2026-12-18), the second pass: Next session's step 5 (Search
    History) and F7.3 say that F7.3 settles I-12's label confirmations
    with the owner, and with no answer by then the commented dictionaries
    go in on their defaults (C-80), as every open question follows its
    default. Web faults' lead cites 03 §2.2 "Step-up" for `ask()`'s
    repeated collection, as 03 cites that block. Phase 2's intro says
    step 7 (`Analytics`, `GameAnalytics`) alone reads 07's and 09's
    internal helpers; steps 5 and 6 read nothing from 07, 08 or 09 (04 §4
    wave 1).
  - Critic (2026-12-18), the third pass: F7.3 puts Precise Location on
    the label and in the manifest once a build can write a route (A5.8's
    Import from a file, which ships first, or N6.3c's copying; I-106), as
    00 §2's privacy manifests row, C-80 and 25 §10.4 say; F7.3's fallback
    for I-12 does not cover it. Next session's step 5 says, as F7.3 does,
    that with no answer by F7.3 the dictionaries waiting on I-12 in 25
    §10.4's XML comment go in on their defaults (C-80), so Precise
    Location's, which waits there too, is not among them. This log's
    first-pass bullet gives that pass's Phase 2 intro, the second-pass
    bullet its own change to it.
  - Critic (2026-12-18), the fourth pass: 25 §10.4's manifest writes out,
    in its XML comments, every dictionary that waits: I-12's first item's
    four, Search History's, Precise Location's (once a build can write a
    route, on I-106's default) and Purchase History's (from N6.5, with 24
    §9.5's values; the lead-in names 24 §9.5 for its label row); its For
    00 and the README list gives Search History's F7.3 fallback (C-80) and
    Precise Location's trigger. 07 §3.2 declares
    `MeasureDimension.named(_:)`, `MeasureUnit.named(_:)` and
    `MeasureUnit.family`, Swift internal, with their readers, and §2.1.1
    resolves a unit id through `MeasureUnit.named(_:)`. 03's log row for
    the §2.2a move names the README's and 14's cites by their blocks, not
    line numbers, and three sentences in §2.2 and §2.2a state what is,
    with no was/now. 02 §3.8's `ToastCenter` declares `public init()`, as
    00 §3.12 does. 12 §10.6's checkpoint Remove toast is
    `ToastAction(label: "Undo", perform:)`. This file: Decisions for the
    owner's I-12 bullet gives I-12's first confirmation as the
    user-content types beside Health and Fitness, which C-80 declares
    from the first release, as 00 I-12 and 25 §12 say, and says that F7.3
    settles the two label confirmations, with no answer by then both
    going in on their defaults (C-80).
  - Critic (2026-12-18), the fifth pass: Search History's dictionary
    waits in an XML comment of its own in 25 §10.4's manifest, as the
    fragment has it, and step 5, 14 §0 fact 7 and 25's table row say so;
    25's log says §10.4 gives the app's whole `NSPrivacyCollectedDataTypes`
    (00 §2's row the manifest's other keys); 03 states the step-up's
    native return as what is in §1.1, §2.4.1, §2.4.13, §3.4 and §6, with
    no "since S0.5".
  - K2.2's wave 3, built on Swift 6.4.1 (Linux), `8075ecc8`: 04 §4 steps
    8 to 10, `GoalEngine` with `goalSeriesDays` (25 tests), `GoalPace`
    with `GoalFigureFormatter` (32), `Pace` (7), `GoalText` (31) and
    `GoalForm` (38), and 07 §3.4's two `statusFigureOpts` overloads over
    `GoalStatus` (one more `FigureHelpersTests` test): 134 tests and 5
    suites, so 737 tests in 54 suites, no warnings; a second run of each
    exporter writes nothing.
  - Each item was built, then checked by a verifier against the JS with
    Node 22 in many zones, which fixed what it found (`clamp01`'s -0;
    `reachAggOf` on an `aggregation` that isn't a string; a today's key
    `goalPlan` can't read, under C-237; `specLine`'s lowercasing, which
    follows JS `toLowerCase()`'s Final_Sigma through
    `GoalText.jsLowerCase`); then a critic pass.
    `GoalEngine`'s differential run: 35,000 random cases in 7 zones and
    6,000 realistic ones in each of 5 zones, 0 mismatches; the critic's
    own run across 9 zones (about 9,300 cases in the five 2026-heavy
    zones, some 55,000 compared fields in London alone, and 5,700 to
    7,000 in each of the other four), 0 mismatches outside the
    differences 04 and 00 record.
  - Folded on 2026-12-18 into the specs each correction belongs to (01
    §4.2; 04, with its "Update (2026-12-18: K2.2 wave 3 built)" log; 05;
    06; 07's §1.3, §3.4, §4 and §5.3; 09 §3.2's codec note; 12) and 00
    (its "The 2026-12-18 build (TrackerKit K2.2 wave 3)" paragraph,
    §3.16, §4.1, §4.6, §6.4 and §7): C-237 read as built (a plan whose
    origin, end or today's key doesn't parse draws no line and has no
    pace at all, `met` and `past` included), C-179's goal tables,
    pitfall 12's `en_GB` "Sept", pitfall 60's powers of ten and pitfall
    81 (Final_Sigma). This file: the status, the counts, Next session's
    step 2, the TrackerKit on Linux command, Phase 2's intro, K1.1's
    Left (`en_GB`'s "Sep" against "Sept"; the Julian `DateWords`'
    readers in `GoalPace` and `GoalText`), K2.1a's overloads, K2.2 ticked
    with its Left list, the later items' waits on it, and one web fault
    (a count goal on a measured number tracker reads "Reach 20 km"). No
    new ruling or owner question: the next free numbers stay 240 and 110.
  - Critic (2026-12-18, wave 3 fold): Web faults for the owner gains the
    goal code's prototype reads (`goals.js` L161, `goalText.js`'s word
    tables, `goalForm.js` L618; recomputed with Node 22), which 00's
    C-179 records and #175 fixed in the import; K2.2's Left says each
    entry is for the item that ports it (04 §4, 05, 06, 12) and calls
    the Final_Sigma audit a check, not an item.
  - Done at the fold, under `ios/` (not committed with `8075ecc8`): two
    pins and a comment. `GoalPaceTests.aTodayThatDoesNotParse` also
    expects `!GoalPace.canStartAgain(p)` (no pace, so no `past`: Start
    again is not offered, where the JS's `past` offers it; C-237, 04
    §2.21.6), still 32 tests; `OrderedJSONTests.negativeZeroReadsAsZero`
    is new (`-0`, `-0.0` and `-0e5` read as `.int(0)` through
    `TrackerJSON.decode` and `TrackerJSON.decoder`, `{"min":-0}` as
    `["min": .int(0)]`, and `encode(.double(-0.0))` writes `0`), so
    `OrderedJSONTests` holds 15; and `JSONCoding.swift`'s header names
    the negative zero (01 §4.2). The package passes 738 tests in 54
    suites (737 at `8075ecc8`), no warnings.
  - Update (2026-12-18, K2.2 wave 3): this file after the fold's pins.
    The status, Phase 2's intro and the TrackerKit on Linux command give
    738 tests in 54 suites (737 stays where it is the figure at
    `8075ecc8`); K1.2 names `OrderedJSONTests.negativeZeroReadsAsZero`
    and K2.2's C-237 the Start again pin; this entry's fold bullet lists
    every spec the corrections went to, as 00's wave 3 paragraph does,
    with 09 §3.2's codec note and 00's own sections. Next session's
    step 2, Phase 2's intro, K2.4 and K2.4a give 04 §4's steps and order:
    K2.3 (steps 18, 19 and 21) first, then K2.4 (steps 13 to 17, wave 3's
    13 and 15 among them), then K2.4a (wave 4: steps 11, 12 and 20 with
    `FieldPrivacy` and `TrackerMetrics`). No pin was in a Left list.
  - Left: K2.3, then K2.4, K2.4a, K2.4b and on through Phase 2; the
    Final_Sigma audit of TrackerKit's other `lowercased()` calls (00 §6.4
    pitfall 81). Still no app code, and nothing has run on a Mac.
- 2026-12-18 (Linux cloud session, no Xcode): main merged into this branch
  at `d56a583` (`88e10b91`):
  - #179 ("Read GPX in linear time: a scanner in place of parseGpx's
    expression", `d56a583`) changed only `src/utils/routeParse.js` (a
    module-private scanner, `gpxTokenizer`, that finds the matches of
    the old expression, which stays in its comment, and a TEST-ONLY
    export, `gpxTokensForTest(text)`), `scripts/check-routes.mjs` (995
    checks, 843 at `7ad3c23`: two new groups, the tokenizer's matches
    against the expression's and its linear time) and
    `docs/design/data-map.md` (`gpxTokensForTest` noted). Only 09 cites
    the parts that changed (`parseGpx`'s tokenizer, `gpxTokensForTest`,
    the two groups and §4.10's routes row); the other specs cite these
    files for other parts, which are as at `7ad3c23`. 05, 11, 12 and 13,
    which called `7ad3c23` main, name `d56a583` in a one-line merge block
    each.
  - Carried into 09 (its front matter, §1.2's `gpxTokensForTest` and
    §2.2.2's cost, the web's scanner linear as the port's, logged in its
    2026-12-18 Merge block for `d56a583`) and 00 (its "The 2026-12-18
    merge (main d56a583, #179)" paragraph and the front matter's web
    baseline). The port's reader and the web's agree on cost and on a
    tag whose attributes run to millions of characters, where the old
    expression threw a `RangeError` (answered as a damaged file) and
    the scanner, like the port's, reads on.
  - Checked on the merged tree with Node 22: check-routes 995 of 995,
    check-workout-import 172 of 172, and the three exporters write
    nothing (`export-trackerkit-data.mjs`: 86 files, 0 written; the
    copied check-routes blocks still match). No Swift changes.
  - This file: the status and the specs' history (`d56a583`), Next
    session's steps 2 and 3 (`git diff d56a583 main`), S0.8's exporter
    at `d56a583`, K2.1c's tokenizer line (linear, as the web's is), and
    Web faults for the owner's lead (the lines it cites hold on main at
    `d56a583`: #179 changed none of them; it has no GPX entry to mark
    fixed). No new C or I: the next free numbers stay 240 and 110.
    Still no app code, and nothing has run on a Mac.
  - Critic (2026-12-18, wave 3 fold): Next session's step 2 says which
    specs name `d56a583` (00 and 09) and that the others name `7ad3c23`,
    #179 changing nothing they read (00's Web baseline). The 2026-12-17
    entry's "the web's is quadratic on unmatched `<`" stays as written:
    it held at `7ad3c23` (Node 22, the old expression over 5,000 to
    40,000 unmatched `<a `: about four times as long each time the input
    doubles), and K2.1c's line in the build plan gives the cost at
    `d56a583`.
