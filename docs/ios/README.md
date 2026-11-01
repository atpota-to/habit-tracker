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

**Status (2026-11-01): specs only. No Swift code has been written yet.** The
specs were written from the web app's source in full (at 80b1978,
2026-10-19), then each one was checked against that source (and against
Apple's documentation for the research files) and corrected in place: about
5,600 claims checked and about 250 corrections. 24 and 25, written the same
day for the owner's two decisions (I-6, I-12), each had a second, adversarial
pass: 254 more claims checked, 79 corrections. Since then the specs have been
refreshed against the web twice, with parity with the web as the goal:

1. **Pass 1 (2026-10-31)**, against `origin/main` (efc5032): P6.18's states,
   P6.19's signed-out public pages and sign-in nonce, P7.1 to P7.5, and the
   web owner's decisions D-8, D-22 and D-23. The spaces layer was left for
   pass 2.
2. **Pass 2 (2026-11-01)**, against this branch: spaces and groups on the
   October 29 2026 spaces alpha, with Open Social groups beside the app's
   own (D-24; D-25 has every web change that an iOS spec describes update
   that spec), and the branch's other web changes (00 C-96). See
   [What pass 2 changed](#what-pass-2-changed).

Every spec ends with its own verification log.

## Next session: start here

1. Read `port/00-conventions.md` §0 to §3 and §5 to §7 (about 1,700 lines).
   It is **binding**: where any other spec disagrees, it wins. It fixes the
   repository layout, the targets and identifiers, the core types, the
   renames (§5), the concurrency rules (§6) and 96 cross-spec rulings (§7;
   C-96 makes the spaces alpha and the groups as built binding wherever an
   older line survives).
   Keep §4 (every file's path and owner, plus the backend, SQL and web files
   in §4.7) and §8 (owner decisions) open as lookups.
2. Read this file's [Mac setup](#mac-setup) and do Phase 0.
3. Take the first unchecked item in the [build plan](#build-plan). Each item
   names the spec sections it builds from; read those sections and the JS they
   cite before writing Swift. The JS is the ground truth for behaviour, except
   where 00 §7 or §8 records a deliberate deviation (for example C-12, C-43,
   C-45, C-60, I-41(a)); the artboards (`docs/design/artboards/png/`) are the
   ground truth for looks.
4. Never block on an open owner question: `00-conventions.md` §8 (I-1 to I-50)
   gives each one a default the build proceeds on. I-6 and I-12 are decided
   (24 and 25 specify them). I-1, I-3 and I-4 carry the web's decisions D-8,
   D-22 and D-23, and the defaults the web has since built differently follow
   the web (each dated 2026-10-31). Two that pass 2 left open are listed
   under [Decisions for the owner](#decisions-for-the-owner): I-10 (a nonce
   on the native redirect) and I-30 (44pt ledger rows against the web's
   37pt); I-50 is the group and space copy waiting for sign-off.

### Reading order

The specs depend on each other in this order; read the ones an item names,
in this order, and keep 00 open beside them:

1. `00-conventions.md` (binding): §0 to §3, §5 to §7; §4 and §8 as lookups.
2. The core, bottom up: `01-model.md` (records, URIs including the space
   form, the three space types), `02-store.md` (the store, the outbox and
   its space lane), `03-services.md` (the BFF client, every service,
   `/spaces/read` and `/groups/host`).
3. The pure utils, in dependency order across the three (04 §4, 05 §4.1,
   06 §4): `04-utils-core.md`, `05-utils-trackers.md`,
   `06-utils-social.md` (groups, `SpacesView`, the closed and held words).
4. `10-design-system.md`, then the screens: `11-screens-home-checkin.md`,
   `12-screens-trackers.md`, `13-screens-social-you.md`.
5. The native-only features, each when its item comes up:
   `20-healthkit.md` then `25-health-opt-in.md` (25 owns what the person
   sees and every consent rule), `21-appintents-siri.md`,
   `22-foundation-models.md`, `24-supporters-storekit.md`.
6. `23-swiftui-xcode27.md` whenever a toolchain, project or SwiftUI API
   question comes up (Phase 0 first).

## The specs

| File | What it covers |
|---|---|
| `port/00-conventions.md` | **Binding.** Layout, targets, entitlements, core types, file ownership, renames, concurrency rules, cross-spec rulings, owner decisions |
| `port/01-model.md` | Every lexicon as raw-JSON records with typed lens views; rkeys, TIDs, SHA-256/base32, scale, local days, spaces URIs, JS number and date semantics; the app's name and tagline |
| `port/02-store.md` | `trackerStore.js` and the other stores: state, every action, the outbox and its space lane, snapshots, load and flush, the running clock, spaces and groups (held and closed), connections, auto-share |
| `port/03-services.md` | The BFF client and sign-in state machine, every service, the space calls (`/oauth/proxy`, `/spaces/read`, `/groups/host`), PostgREST queries, public Bluesky calls, the native-redirect backend change, local reminders |
| `port/04-utils-core.md` | Check-ins (schedules, seeded random moments, flow, merge), goals, metrics, analytics, rollups, leveling, time, datasets, projects, games, journal |
| `port/05-utils-trackers.md` | Tracker drafts and forms, settings, the spec parser, presets, glyphs, Home model, boards and tiles, charts, connections, export, first run, You |
| `port/06-utils-social.md` | Feed, friends, groups, spaces, challenges, engagement, moderation, notifications, profile, referrals, rich text facets, share text, OG links, permalinks |
| `port/10-design-system.md` | Tokens in light and dark, the seven labels, type, shape, motion, layout, icons, accessibility, every primitive as a SwiftUI view |
| `port/11-screens-home-checkin.md` | Shell, gate and router; Home; the check-in and its summary; check-ins and reminders; the log sheet; first run; landing; sign in |
| `port/12-screens-trackers.md` | Trackers list and board, folders, custom boards, a tracker's page and each substrate's parts, settings, New tracker |
| `port/13-screens-social-you.md` | Friends, profiles, moderation, notifications, groups and challenges, leaderboard, achievements, You, Settings and its sheets |
| `port/20-healthkit.md` | HealthKit on iOS 27, the two-way sync engine (echo-proof), the type mapping, privacy and App Review |
| `port/21-appintents-siri.md` | App Intents on iOS 27, entities, the intent set, App Shortcuts and Siri phrases, Spotlight, widgets, controls, the Live Activity |
| `port/22-foundation-models.md` | Foundation Models on iOS 27, the features, schemas and tools, errors, fallbacks when the model is unavailable |
| `port/23-swiftui-xcode27.md` | Xcode 27.1 / Swift 6.4 facts, the XcodeGen `project.yml` (validated with XcodeGen 2.46.0), Swift 6 pitfalls, the SwiftUI APIs the port uses |
| `port/24-supporters-storekit.md` | I-6 decided: supporting the app through StoreKit 2 subscriptions; App Review 3.1.x; the backend, `sql/026` and App Store Server Notifications V2; the TrackerKit halves and the Support sheet's exact copy; App Store Connect and the sandbox run-through |
| `port/25-health-opt-in.md` | I-12 decided: the Apple Health opt-in flow; where figures go, sensitive types, every entry point and its exact copy, the consent gate (`HealthGate`) and device file, App Review, privacy label and manifest |

Each screen spec quotes every user-visible string verbatim and lists the
store actions and utils a screen calls.

**Test vectors** (computed by running the JS) are in 01 §6, 02 §5, 03 §5,
04 §5, 05 §5 (fixtures in §5.0), 06 §5 (environment in §5.0) and 10 §3.7;
24 §6.8 and §10 and 25 §9.6 have their own (24 §6's Swift and its 16 tests
were compiled and run on Linux while the spec was written; pass 2 rewrote
one of them without a compiler; nothing is in `ios/` yet).
Test suites and their folders are listed in 00 §4.6. JSON fixtures come only
from `ios/Tools/export-trackerkit-data.mjs`, written into
`Tests/TrackerKitTests/Fixtures/` (C-57). Every suite pins `Europe/London`
and `en_US` unless a vector names another (00 §4.6). `LexiconFixtureTests`
reads `<repo>/lexicons/` in place (C-51, which overrides 01 §6.14's copy).

## What pass 2 changed

Against this branch on 2026-11-01. Each spec's verification log has its own
entry, with the web files and lines it was checked against; the binding
summary is 00 C-96.

- **Spaces and groups** (D-24, D-25): three space types (your private
  space, a group this app made, and the app's space in an Open Social group,
  `hostedGroup`), policy objects instead of `com.atproto.simplespace.*`,
  space credentials held only by the backend, `/spaces/read` and
  `/groups/host` (00, 01, 03); the store's space lane, held records and
  closed groups, the Join record and the record-link confirm (02); the
  groups, spaces and closed-lock words from `SPACE_COPY` and
  `utils/spacesView.js` (06); Groups, a group's page for both kinds, Private
  spaces, New tracker's Which space and a member's tracker (12, 13). No
  word the app shows calls a group a space.
- **The branch's other web changes**: the store hardening (the drain, the
  snapshot bound, the head-gated resync, the clock's read-compare, posts
  kept for later), connections, leveling's counting rules, feeds, images and
  copy (02 to 06, 10 to 13).
- **The native-only specs**: App Intents and the Foundation Models log
  catalog leave out a tracker in a group closed to you, as the web's log
  picker does (21, 22); Apple Health copies nothing into a group closed to
  you and words each kind of group (20, 25); the toolchain spec no longer
  offers registering the callback scheme (23 §6.9, C-15); StoreKit's
  migration is now `sql/026_supporters_apple.sql`, after
  `sql/025_review_fixes.sql`, and follows the web's one paying subscription
  per account and its not-loaded support sheet (24).
- **Still open**: I-10 and I-30, and the copy in I-50
  ([below](#decisions-for-the-owner)). No
  Swift was compiled in either pass; vectors changed in pass 2 are written,
  not run.

## Architecture in one page

Fixed in `00-conventions.md` §0 (A1 to A6):

```
ios/
  project.yml                 XcodeGen spec (source of truth) -> Tracker.xcodeproj (committed)
  Config/                     xcconfigs (backend URL, Supabase URL + anon key, web origin, terms and privacy URLs),
                              plists, entitlements, the StoreKit test configuration
  Tools/                      Node generators: tokens, icons, presets/emoji JSON, test fixtures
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
  `GET /oauth/login?handle=…&redirect_uri=to.atpota.tracker://oauth/callback`
  with `Accept: application/json` to get the `authUrl`, so errors show in the
  app. `ASWebAuthenticationSession` then opens that `authUrl`. The BFF
  callback ends at `to.atpota.tracker://oauth/callback?session=…&did=…`
  (03 §2.5, §3.4). Only the URL that the app's own authentication session
  hands back completes a sign-in, and only once; a callback-shaped URL that
  reaches the app any other way (a link, a notification, a widget) is dropped
  unread (00 §7 C-15). This is the native form of the web's one-time
  `?signin=` nonce, which stops a shared link carrying someone's session from
  signing its visitor in. The session token is kept in the Keychain under the
  App Group access group, so intents and widgets can call the API. The app
  never holds OAuth tokens.
- **Spaces and groups go through the same BFF** (00 C-96): your own records
  in a space through `/oauth/proxy` (`com.atproto.space.*`,
  `com.atproto.memberspace.*`), another member's through `/spaces/read`,
  an Open Social group host only through `/groups/host`. The app never holds
  a space credential, as it never holds an OAuth token (03 §2.4). This is
  authored on the web and off until the owner deploys it: the space
  lexicons published and their `_lexicon` DNS record, then
  `ENABLE_SPACES=true` on the backend (`docs/SETUP.md` §9; `GROUP_HOSTS`
  defaults to opensocial.fyi). Until then the app, like the web, says
  private spaces don't work here.
- **Two server changes, nothing else.** The lexicons, the AppView tables
  and every endpoint are reused as they are, except the native redirect and
  App Store supporters (below; every file is in 00 §4.7). Apple Health needs
  no server change.
- Bundle id `to.atpota.tracker`, widgets `to.atpota.tracker.widgets`, App
  Group `group.to.atpota.tracker`. The display name reads
  `$(TRACKER_DISPLAY_NAME)` (default "Tracker") until the app has a name
  (I-2, D-14). Everything the app shows or posts names it as the web does,
  from `AppWords` ("[App name]" and the tagline, the web's
  `src/constants/app.js`; 01 §3.16).

### The two backend changes

**The native redirect (S0.5).** Custom-scheme URLs have the origin `"null"`,
so the current `isAllowedFrontend` origin check can't be extended to the
app. 03 §2.5 specifies `NATIVE_REDIRECT_URIS`, an exact-match allowlist with
an opaque-origin guard, and the callback change. 03 §5.15 has the Node tests
to add (`backend/scripts/check-native-auth.mjs`), both with the scheme
`to.atpota.tracker://` (C-15). On this branch sign-in was rewritten for
spaces: `login.js` plans
through the pure `loginPlan`, and `callback.js` reads the app state on an
error too and sends every failure to the trip's own return address through
the exported `callbackFailureRedirect` (or retries once without spaces). So
S0.5 is `config.js`'s native allowlist plus one line in each handler (the
`isAllowedFrontend` they pass becomes `config.isAllowedRedirect`), and
§5.15's vectors run on `callbackFailureRedirect` (03 §2.5, 00 §4.7). Deploy
with `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback` before
sign-in is tested from the app (A4.4).

**App Store supporters (S0.7).** 24 §5: `sql/026_supporters_apple.sql`
(026, since `sql/025_review_fixes.sql` is taken and goes in first) turns
`trackerapp_supporters` into a public view over private entitlements, so
Stripe and the App Store can both light the badge; the view keeps 025's
rule (`did` and `status`, of the DIDs that support the app now), and the
last Checkout Session of each account moves to a private
`trackerapp_stripe_checkouts`. Three `/api/appstore/*` endpoints verify
purchases and take App Store Server Notifications V2; the Stripe webhook,
checkout, status and portal move onto the same table, and checkout refuses
an account that already pays through Stripe or the App Store. With 025
applied, deploy the backend first, then apply 026 the same day (24 §5.11).
It is independent of the Swift work and needed before N6.5's sandbox run.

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

In an xcconfig, `//` starts a comment, so write URLs as `https:/$()/host`
(00 §1.4).

**TrackerKit on Linux.** The core package also builds and tests on Linux with
the Swift 6.4.1 toolchain. From the Mac, run it in Docker:

```sh
docker run --rm -v "$PWD":/w -w /w swift:6.4.1 swift test --package-path ios/Packages/TrackerKit --scratch-path /tmp/tk
```

Data-layer work can also run in a cloud session alongside UI work on the
Mac. To give cloud sessions the toolchain, add this to the cloud
environment's setup script:

```sh
curl -fsSL https://download.swift.org/swift-6.4.1-release/ubuntu2404/swift-6.4.1-RELEASE/swift-6.4.1-RELEASE-ubuntu24.04.tar.gz | tar xz -C /opt
ln -sf /opt/swift-6.4.1-RELEASE-ubuntu24.04/usr/bin/* /usr/local/bin/
```

XcodeGen 2.46.0 also builds and runs on Linux (`swift build -c release` in a
clone; set `USER`), so `project.yml` can be regenerated there too.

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
# TrackerKit tests: macOS 27 host (on Tahoe 26.x use the simulator line below), and Linux via Docker (above)
swift test --package-path ios/Packages/TrackerKit
(cd ios/Packages/TrackerKit && xcodebuild -scheme TrackerKit-Package -destination 'platform=iOS Simulator,name=<from xcrun simctl list devices available>' test)

# file names are unique per target: prints nothing
for d in ios/Packages/TrackerKit/Sources/{TrackerKit,TrackerIntents,TrackerIntelligence} ios/Packages/TrackerKit/Tests/TrackerKitTests ios/Tracker ios/TrackerWidgets ios/TrackerTests ios/TrackerUITests; do
  find "$d" -name '*.swift' -exec basename {} \; | sort | uniq -d; done

# no app or widget type shadows a public TrackerKit type (C-25): prints nothing
comm -12 \
  <(grep -rhoE 'public (final )?(struct|enum|class|actor|protocol|typealias) [A-Za-z_]+' ios/Packages/TrackerKit/Sources/TrackerKit | awk '{print $NF}' | sort -u) \
  <(grep -rhoE '(struct|enum|class|actor|protocol|typealias) [A-Za-z_]+' ios/Tracker ios/TrackerWidgets | awk '{print $NF}' | sort -u)

# the app builds without warnings: prints nothing
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E ' (warning|error): '

# app tests
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination 'platform=iOS Simulator,name=<from xcrun simctl list devices available>' test
```

## Build plan

Order: the core first (it is testable without a simulator), then the shell,
then screens, then the native-only features. Phase 4 can run alongside
Phases 2 and 3: A4.1 after K1.4; A4.2's gallery and `#Preview`s after K3.4;
A4.3 after K3.1 and K3.4; A4.4 after K3.1. S0.7 (the supporters backend)
needs no Swift and can land in any session, in any order.

### Phase 0 · Setup

- [ ] **S0.1** Mac setup above; confirm `xcrun swift --version` is 6.4.
- [ ] **S0.2** Scaffold `ios/` as 00 §1 describes:
  - `Package.swift` (§1.2), `project.yml` (23 §4.3 with §1.3's edits 1–9;
    edit 10, the StoreKit configuration, waits for N6.5), `Config/` (§1.4)
    and the `.gitignore` additions. `xcodegen generate` writes the plists
    and entitlements (§2); never hand-edit them.
  - One stub file per target, because SwiftPM rejects empty targets and git
    keeps no empty folders: `Sources/TrackerKit/TrackerKit.swift`, one
    guarded file each in `TrackerIntents` and `TrackerIntelligence`, one
    `@Test` in `TrackerKitTests`, `Tracker/App/TrackerApp.swift` (`@main`),
    `TrackerWidgets/TrackerWidgetsBundle.swift`, and one file each in
    `TrackerTests/` and `TrackerUITests/`.
  - Both asset catalogs: the app's `AppIcon` (a placeholder), `AccentColor`
    and `LaunchBackground`; the widget's `WidgetBackground`, `AccentColor`
    and `Paper` (00 §4.3–4.4).
  - Run `ios/Tools/export-trackerkit-data.mjs` (S0.4) before the first build,
    because the package declares resource folders that must exist (§1.2).
  - Then `cd ios && xcodegen generate`, build, and commit the generated
    project.
- [ ] **S0.3** Fonts and licences (above), and the DEBUG launch check of the
  PostScript names and `tnum` (10 §4.1, C-62). `UIAppFonts` is already in
  `project.yml` (00 §1.3 edit 7).
- [ ] **S0.4** `ios/Tools/`: `export-trackerkit-data.mjs` (05 §4.2 step 0,
  C-57; needed before S0.2's first build) and `export-icons.mjs` (10 §7),
  with their committed outputs. `export-tokens.mjs` waits for K1.4.
- [ ] **S0.5** Backend: `NATIVE_REDIRECT_URIS` and its tests (03 §2.5,
  §5.15; `env.example`:
  `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback`, C-15),
  on this branch's `login.js#loginPlan` and `callback.js#callbackFailureRedirect`
  (one line in each handler, 00 §4.7).
  Check with `cd backend && npm install && node scripts/check-native-auth.mjs`.
  The owner deploys it (a Vercel environment variable); it is needed only
  before A4.4.
- [ ] **S0.6** First-Mac-build checks, each result logged here:
  - Whether the Simulator build needs `CODE_SIGNING_ALLOWED=NO` (00 §1.2).
  - That a Release archive holds no `fixture-snapshot.json` (00 §1.3 edit 8).
  - That a throwaway `AppIntent` and `AppShortcutsProvider` in
    `TrackerIntents` shows up in Shortcuts. If it doesn't, apply C-40's
    framework-target fallback now, before anything depends on the layout.
- [ ] **S0.7** Backend: App Store supporters (24 §5; files in 00 §4.7):
  `sql/026_supporters_apple.sql` (after `sql/025_review_fixes.sql`),
  `backend/lib/{supporters,appstore,appstore-db,apple-roots}.js`,
  `backend/api/appstore/{account-token,verify,notifications}.js`, Stripe's
  webhook, checkout, status and portal moved onto entitlements and
  `trackerapp_stripe_checkouts`, `/api/stripe/status` with `sources` and
  `appStoreConfigured`, and `check-stripe.mjs` ported (§5.8), the web's App
  Store supporter line and its `scripts/check-referrals.mjs` case (§5.9,
  applied to `SettingsRows.jsx` as it is on this branch), `package.json` and
  `env.example` (§5.1–§5.2), and `docs/SUPPORTERS.md`, `docs/SETUP.md`,
  `backend/README.md` and `docs/design/data-map.md` §3.11 (§11.3). Check
  with `cd backend && npm install && node scripts/check-appstore.mjs` (84
  checks) and `npm run check`, and the web's `node
  scripts/check-referrals.mjs`. Independent of the Swift work. With 025
  applied, the owner deploys the backend first, then applies 026 the same
  day (§5.11: the other order leaves Manage and checkout broken until the
  backend lands), before N6.5's sandbox run.

### Phase 1 · TrackerKit foundation

- [ ] **K1.1** `Util/Core`, the JS-semantics helpers: `JSCalendar`,
  `JSDate`/`LocalDay`/`ISOTime`, `jsRound`, `jsToFixed`, `jsNumberString`,
  `JSText`, `URIComponent`/`FormURLEncoding`, `jsLocaleCompare`
  (00 §3.10; 01 §3.6, §4.11, §4.13–4.14; 04 §2.0, §3.2; 06 §3.2; vectors
  01 §6.5–6.6, §6.10, 04 §5.1, 06 §5.1).
- [ ] **K1.2** Model: `JSONValue`, lenses, `RepoRecord`, `RecordPatch`,
  enums, defs, records, kinds, spaces, collections, `AppWords`, and
  `Util/Core/JSCoercion.swift`, which needs `JSONValue` (00 §3.1–3.4; 01 §4).
  Add lexicon round-trip tests (01 §6, C-51).
- [ ] **K1.3** Ids and scale: SHA-256, base32, TID, deterministic rkeys,
  `Scale`, and `SpaceURI` (the URI functions only) (01 §3.3–3.5,
  §4.10–4.12; vectors 01 §6.1–6.4, §6.7). The leak-rule helpers are
  `Store/Pure/LeakRule.swift` (C-28), in K3.3.
- [ ] **K1.4** `TrackerLabel` (`Util/Labels.swift`, 04 §3.3, C-23), `RGBA`,
  `ThemedColor`, `Contrast`; then run `ios/Tools/export-tokens.mjs`
  (10 §3.2–3.3) and port the contrast tests (10 §3.7, §13).

### Phase 2 · TrackerKit utils

Pure ports, each with its spec's test vectors. Port in dependency order
across the three specs, not spec by spec (04 §4 "Depends on (other specs)",
05 §4.1, 06 §4). For example, Readings waits for 05's `Kept` and
`Connections` and 06's `FeedItem`; Project and CheckinSetup need 05's
`TrackerPage` helpers.

- [ ] **K2.1** Dates, durations, number formats (04).
- [ ] **K2.2** Goals, metrics, analytics, the rollup parser, readings (04).
- [ ] **K2.3** The check-in model, flow, merge, setup, and the reminder
  planner (04; 03's local reminders).
- [ ] **K2.4** Leveling, time and clock, datasets, projects, games, journal (04).
- [ ] **K2.5** Tracker drafts, forms, settings, the spec parser, presets,
  glyphs (05).
- [ ] **K2.6** The Home model, boards, tiles, charts, dashboards, one-tap,
  quick log, guardrails (05).
- [ ] **K2.7** Connections, export, folders, images, emoji search, first run,
  landing, You (05).
- [ ] **K2.8** Social: feed, friends, groups, spaces, challenges, engagement,
  moderation, notifications, profile, referrals, rich text, share, OG,
  permalinks (06).
- [ ] **K2.9** The screen specs' TrackerKit halves (10 §13, 11 §16, 12 §13,
  13 §20): `GatePhase`, `SyncWords`, `Paths`/`RouteParser`, `OverlayQueue`,
  `KeyboardRules`, `Theme`, `CheckinFlowEngine`, `ChartGeometry`,
  `A11yText`, `StepValue` and the rest, at 00 §4.1's paths with 00 §4.6's
  suites. The store-backed models (`LevelingModel`, `Store/Social/*`) come
  after K3.5.
- [ ] **K2.10** The Health opt-in core (25 §2, §9.4, §9.6; 20 §4, §9, §11):
  `HealthPolicy`, `HealthConsent`, `HealthGate`, `HealthAccess`,
  `HealthLinkFlow`, `HealthJoinConsent`, `HealthReview`, `HealthWords`, with
  25 §9.6's vectors (P1–P22, S1–S8, R1–R5, T1–T9, F1–F12, W1–W13 and W2b, D1–D6,
  Q1–Q2) in `HealthConsentTests`. Also 20's pure files, so the gate is
  tested on Linux: `HealthMetric` ids with `isWritable` and the new
  `HealthMapping` (20 §9's table as data), `HealthSyncID`, `Intervals`,
  `MoodMapping`, `HealthDayValue`. After K2.9.

### Phase 3 · Network, services, store

- [ ] **K3.1** Net: transport, encoding, `BFFClient`, the `AuthSession`
  state machine, the repo agent, the PostgREST AppView client, public
  Bluesky, the identity resolver (03 §3), with fake-HTTP tests (03 §5).
- [ ] **K3.2** Services and `LiveStoreServices` (03 §3).
- [ ] **K3.3** Store foundations: leaf stores, the outbox and its JSONL log,
  snapshots, the pure store logic including `LeakRule` (02 §4 steps 1–5).
- [ ] **K3.4** `TrackerStore` core and the entry actions (02 §4 steps 6–7),
  including the web's refusal of every mutation with no account (I-3), the
  memory of a tracker write refused for good, and a load run again after a
  failed first load (02).
- [ ] **K3.5** Trackers, projects, folders, challenges, social, dashboards,
  singletons, check-ins (02 §4 steps 8–10).
- [ ] **K3.6** Spaces and groups on the October 29 alpha (`SpaceStore`,
  `mergeSpaceData`, the space lane, held and closed groups, the record-link
  confirm; 00 C-96), connections, auto-share, notifications (02 §4 steps
  11–13).
- [ ] **K3.7** The widget snapshot, the intent inbox and the Health overlay
  (00 §3.17), with 25's consent half (25 §9.2, §9.5): `HealthDeviceStore`
  over an injected `HealthDeviceFile` (a read that throws holds writes until
  `reload()`, another version is moved aside, `update` says whether it
  reached disk); the gated `TrackerStore+Health` path (overlay always, outbox
  only on `.publish`); the merge rule (a stored manual day wins) and
  `glanceEntriesByTracker`; the drain re-check of `auto` puts;
  `Outbox.removeQueued(where:)` and the purge on stop; `StoreSignOut`'s
  Health clean-up (C-47). After K2.10.
- [ ] **K3.8** Supporters in TrackerKit (24 §6): `SupportPlans`,
  `AppStoreSubscription` and the readings, `SupportSheetModel` (with
  `isMine`), `SupportWords`; `SupporterService`'s `appAccountToken` and
  `verifyAppStore` and `SupporterInfo.sources`; `AppConfig`'s `termsURL` and
  `privacyPolicyURL`; `SupportModel`'s App Store inputs (the token also
  loads when `storeChanged` reports a tokened subscription). Suites:
  `SupportSheetModelTests` (24 §6.8), the new `SupportModelTests` and
  `SocialServicesTests`' cases (24 §10.1). After K3.2 and K3.5.

### Phase 4 · App shell and design system

- [ ] **A4.1** Tokens in SwiftUI: colours through a `nonisolated` dynamic
  provider (00 §6.4), type with Dynamic Type, metrics, shapes (10 §3–5).
- [ ] **A4.2** Every primitive, the page-structure primitives and
  `ConceptIcon`, plus a DEBUG gallery screen (10 §6–7, §9–11).
- [ ] **A4.3** The app:
  - `TrackerApp` and `AppContainer` (00 §3.15, C-41).
  - The gate, the phone `TabView` and iPad `NavigationSplitView`, the router
    and deep links (00 §3.14), toasts, sync status, the running-clock
    accessory, theme (11 §1–2).
  - The app glue (02 §3.9, 02 §4 step 14): connectivity, foreground resync,
    boot and sign-out.
  - The `to.atpota.tracker.refresh` background task
    (`Platform/Background/BackgroundTasks.swift`, C-44).
  - A DEBUG `-fixture <variant>` launch argument that boots
    `AppContainer.preview` with a fixed clock at the fixture's moment: the
    iOS counterpart of `scripts/preview/shoot.mjs`, which every screen
    comparison uses.
- [ ] **A4.4** Sign in, create an account, the landing (the web's board since
  P7.5), not found, and the Keychain token store (11 §10–12; 03 §3), with
  C-15's rule that only the app's own authentication session completes a
  sign-in. Needs S0.5 deployed.

### Phase 5 · Screens

- [ ] **A5.1** Home (11 §3).
- [ ] **A5.2** The check-in and its summary (11 §4–5).
- [ ] **A5.3** Check-ins, one check-in's setup, local reminders (11 §6–7).
- [ ] **A5.4** The log sheet and the journal composer (11 §8).
- [ ] **A5.5** First run (11 §9).
- [ ] **A5.6** Trackers list, folders, board (12 §2–4, without §4.6).
- [ ] **A5.7** Custom boards and charts (12 §5–6).
- [ ] **A5.8** A tracker's page, the iPad board inspector, each substrate's
  parts, someone else's tracker (12 §4.6, §7–9).
- [ ] **A5.9** Tracker settings (12 §10).
- [ ] **A5.10** New tracker: the four steps and the one page (12 §11).
- [ ] **A5.11** Friends, the activity page, people search, Discover (13 §2).
- [ ] **A5.12** Profiles, report and block, notifications (13 §3–5).
- [ ] **A5.13** Groups of both kinds (the app's own and Open Social groups,
  D-24), challenges, Start something together, leaderboard (13 §6–9).
- [ ] **A5.14** You, achievements, edit profile (13 §10, §13, §15).
- [ ] **A5.15** Settings and its sheets, Agent access (I-39), invites and
  referrals, private spaces, blocked accounts (13 §11–12, §14, §16–17). Until
  N6.5 the Support row shows only to existing supporters, read-only (C-93);
  the Apple Health row and screen come with N6.3b.
- [ ] **A5.16** The signed-out public pages (I-3, the web's D-22 and P6.19): a
  profile and its tabs, a tracker and its history, a challenge and a check-in
  (the activity page), read only from the owner's PDS and the public AppView,
  under one bar with Create an account and Sign in that return to the page;
  the gate's signed-out branch (`signedOutView`), nothing that writes, and
  Back to the owner's profile or the landing. Built from the signed-out parts
  of 11, 12 and 13 and the web's `docs/design/data-map.md` §5.7. After A5.8,
  A5.11, A5.12 and A5.13.

### Phase 6 · Native only

- [ ] **N6.1** Built on 21 §3–4, C-16 and C-73; decisions I-21 and I-22.
  Owners follow 00 §4.4.
  - Widgets: Today (21 §10.1), Next check-in (11 §3.9), Challenge standing
    (13 §18).
  - The three controls: timer and mark done (21 §10.2), start a check-in
    (11 §14).
  - The Live Activity for the running timer (21 §11).
- [ ] **N6.2** App Intents and entities, App Shortcuts and Siri phrases,
  Spotlight, onscreen awareness, the focus filter (21 §5–9, §12–15).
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
  box; and 25 §7's other surfaces. Both themes, iPhone and iPad, VoiceOver
  per 25 §8; log 25 §12's eight device checks here. After A5.5, A5.9, A5.10,
  A5.13, A5.15 and N6.3a.
- [ ] **N6.4** Foundation Models: the availability gate and service
  (22 §10.2, §12). Then only I-17's default set:
  - idea shaping in New tracker and first run (22 §11.2);
  - the check-in question `Suggest` button (11 §7, `CheckinQuestion`).

  English only, hidden when the model is unavailable (22 §11.0, §13–16;
  decisions I-17 to I-20). Log in words, the weekly reflection, note
  starters, chart readings and alt text wait for I-17.
- [ ] **N6.5** Support the app with StoreKit (24 §7–§8):
  `Platform/Store/AppStoreSupport.swift` and `StoreKitMapping.swift`, the
  rewritten `Screens/Settings/SupportSheet.swift` (every state's copy, 24
  §8.3), `AppContainer` wiring (`support`, `appStore`, `start()` at launch),
  `Config/Tracker.storekit` made in Xcode and the scheme (00 §1.3 edit 10,
  24 §9.3, §9.6), the `PurchaseHistory` entry in `PrivacyInfo.xcprivacy`
  (24 §9.5), `TrackerTests/Store/AppStoreSupportTests.swift` (24 §10.3) and
  the DEBUG `-support-state` shots (24 §8.7). After A5.15 and K3.8; S0.7
  deployed for a purchase end to end.

### Phase 7 · Finish

- [ ] **F7.1** Accessibility: a VoiceOver pass, the largest Dynamic Type
  sizes, `performAccessibilityAudit` on every screen, reduced motion
  (10 §8, §11).
- [ ] **F7.2** Shots of every screen on iPhone and iPad in light and dark,
  compared with the artboards. Also the offline, "coming online" (AppView
  dark), spaces and signed-out public page states.
- [ ] **F7.3** App Store readiness: privacy manifests (the app's
  `NSPrivacyCollectedDataTypes` of 25 §10.4 and 24 §9.5, 00 §2), the purpose
  strings of 25 §10.6, an entitlements review, a check that the owner's
  privacy policy page (I-48) has its Apple Health section (25 §10.5) and
  supporter lines (24 §9.5) and is set as `TRACKER_PRIVACY_POLICY_URL`, App
  Review notes for HealthKit (25 §10.3, replacing 20 §8's) and supporters
  (24 §3.4), a TestFlight build.
- [ ] **F7.4** In-App Purchase in App Store Connect and the sandbox
  run-through (24 §9.1, §10.4): the Paid Apps agreement, the `Supporter`
  group and both products (plan B's created, not submitted, I-47), Billing
  Grace Period, both server notification URLs (Version 2), the In-App
  Purchase key, sandbox testers, the review screenshot and notes, App
  Privacy; then Request a Test Notification against the deployed endpoint
  and 24 §10.4's eight sandbox steps, logged here. After F7.3; needs S0.7
  deployed and N6.5.

## Decisions for the owner

`00-conventions.md` §8 lists 50 (I-1 to I-50), each with options and the
default the build uses until you answer; I-6 and I-12 were decided on
2026-10-20. On 2026-10-31, I-1, I-3 and I-4 took the web's decisions (D-8,
D-22, D-23), and I-2, I-34, I-35, I-36 and I-39 took what the web built.
On 2026-11-01 (pass 2) the spaces and groups followed the web's D-24 and
D-25 (00 C-96), and I-50 was added for their copy. These change the most:

- **I-12 (decided 2026-10-20) Apple Health: a clear opt-in flow (25).**
  Figures from Apple Health stay on the device unless you copy a tracker's
  figures into your account, confirmed for that tracker on that device;
  copied figures are written Off your profile; sensitive types (reproductive
  health, state of mind, heart and blood pressure, alcohol) are read-only
  and never leave the device; stopping keeps your data unless you delete it.
  I-13's default follows: the `health` key on the record for everyday types,
  on the device for sensitive ones. Still open: I-42 (which types are
  sensitive) to I-46 (a sensitive tracker's public shape), and two
  confirmations inside I-12 (declare Health and Fitness and the user-content
  types on the privacy label now; the App Review fallback).
- **I-6 (decided 2026-10-20) Supporting the app on iOS: in-app
  subscriptions through StoreKit (24).** Monthly and yearly, the badge only,
  no Stripe, Patreon or web link on iOS. Still open: I-47 (plan B if App
  Review rejects), I-48 (Terms and Privacy policy), I-49 (a US-only web
  link).
- **I-17 Which Apple Intelligence features ship.** Default: only opt-in
  suggestions, nothing that needs a new artboard.
- **I-2 The app name** (D-14), still deferred on the web. Until it is
  decided the app says "[App name]" where the web does, and its home-screen
  and Siri name is "Tracker".
- **I-3 Signed-out visitors on a shared link** (D-22, decided on the web):
  read-only public pages (A5.16). **I-1 the not-encrypted sentence** (D-8) and
  **I-4 referral rewards** (D-23) are decided on the web too, and the specs
  follow them.
- **I-25 The tab bar.** Default: the native iOS 27 glass tab bar and
  toolbars, with Concept D's flat look for the content.

Two questions pass 2 could not settle from the code, both still open:

- **I-10 A nonce on the native redirect.** The web now takes a sign-in only
  with the one-time `?signin=` nonce its own sign-in stored. On iOS only
  the URL the app's own authentication session hands back completes a
  sign-in, once (C-15), which covers everything but a page inside the
  sheet redirecting to the callback itself. A nonce on the native redirect
  closes that too, but needs a backend change beyond S0.5
  (`isAllowedNativeRedirect` would admit exactly `?signin=<32 hex>`).
  **Default: v1 ships without it; 03 recommends adding it.**
- **I-30 Ledger rows at 44pt or the web's 37pt.** The web's owner kept its
  ledger row names at 37px (a desktop list read with a pointer). 00's
  default keeps 44pt rows on iOS, where the ledger is touched (11 follows
  it), but 10 §12 item 3 says iOS follows the web's 37pt "for parity", and
  10 §9.9 writes the 44pt pitch as 32pt cells plus 12pt between rows, a
  geometry the owner hasn't seen. **Default: 44pt (00 binds until you
  answer); the answer changes 10 or 11, not both.**

And one list to agree:

- **I-50 The group and space copy.** The specs quote the web's new lines
  (`SPACE_COPY`'s six new leads, the held-change sync lines, the
  closed-group and leak toasts, the group pages' words) as its source has
  them; the web lists the flagged ones under "Copy waiting for sign-off" in
  `docs/design/plan.md`. The port adds one line of its own, the not-durable
  outbox toast "[App name] can’t keep changes on this device right now. Keep
  it open until they’ve synced." (02 §3.5), since the web's names a browser.
  **Default: the web's words, and that line.**

## Known risks (check these first in Xcode)

Things the research could not confirm without Xcode. Each spec's
"uncertain" or "[unverified]" notes have the full list.

- **App Intents from a Swift package.** If Xcode 27 doesn't extract intent
  metadata from the `TrackerIntents` package target, move the same sources
  into an Xcode framework target (00 §7 C-40; 21 §17). S0.6 checks this
  first.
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
- **App Review and HealthKit on a public data store.** Apple's rule that
  HealthKit data may go only to third parties that provide a health or
  fitness service, and the HIG's "additional screens" rule (25 §10.2). The
  fallback is one flag, `FeatureFlags.healthCopying = false`, which removes
  copying everywhere.
- **App Review 3.1.2(a) for a badge-only subscription** (24 §3.4). Plan B,
  a non-renewing year, is ready but unsubmitted (I-47).
- **The spaces protocol is an alpha.** The app's spaces and groups follow
  the October 29 2026 alpha and opensocial.fyi as the web built them (00
  C-96). A change there lands in the web first and the specs follow (D-25);
  until then nothing in the iOS app calls a space API the web doesn't.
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
    tests on Swift 6.4.1; its backend code passed 84 checks; its migration
    (then numbered `sql/025`, now `sql/026`) was applied twice in PGlite.
  - Folded both into `00-conventions.md` (I-6 and I-12 decided, I-42 to
    I-49, C-83 to C-95, pitfalls 41 and 42, §4.7 for the backend, SQL and
    web files) and into this plan (S0.7, K2.10, K3.7, K3.8, N6.3a, N6.3b,
    N6.5, F7.3, F7.4).
  - No Swift code in `ios/` yet.
- 2026-10-31 (Linux cloud session, no Xcode), refreshed against the web:
  - The web moved from 80b1978 to `origin/main` (efc5032): P6.18's states,
    P6.19's signed-out public pages and sign-in nonce, P7.1 to P7.5. No
    lexicon or SQL changed.
  - The owner asked for parity with the web. `00-conventions.md` §8 now
    follows the web's decisions D-8, D-22 and D-23 (I-1, I-3, I-4) and what
    the web built since (I-2, I-34, I-35, I-36, I-39), each dated; C-15 and
    C-41 require that only the app's own authentication session completes a
    sign-in (the native form of the web's nonce).
  - This plan gained A5.16 (the public pages) and Agent access in A5.15;
    S0.5 and S0.7 are to be built on the web files as they are on
    `origin/main` (`withError`, the changed `SettingsRows.jsx`).
  - The spaces and groups sections were left for a later pass: the web is
    rewriting that layer for a newer protocol alpha and Open Social groups.
  - Verification pass (same day): this file's changes re-read against
    `origin/main` and the specs as they now stand (the D-8, D-22 and D-23
    entries, plan.md's "Next session" items 2 and 3, data-map §5.7,
    `callback.js#withError`, the sign-in nonce, `nav.js#publicPageOf` and
    `usePublicBack`, 03 §2.5 and §3.4, 00 C-15 and C-41). Corrected: "The
    two backend changes" said 03 §2.5's callback edit was still written on
    the old `?error=` lines and asked for §5.15's vectors to be re-derived;
    03 now has both on `withError`, so it says that. 00 and 01 log their
    own corrections.
  - No Swift code in `ios/` yet.
- 2026-11-01 (Linux cloud session, no Xcode), pass 2 against this branch:
  - The web moved spaces and groups to the October 29 2026 alpha with Open
    Social groups beside its own (D-24), and D-25 now has a web change
    update the iOS spec that describes it. Every spec section that encoded
    the old spaces layer (`simplespace`, the DPoP-bound credential, two
    space types) was rewritten from this branch's code; 00 C-96 makes the
    built shape binding wherever an older line survives.
  - The branch's other web changes (store hardening, connections,
    leveling, feeds, images, copy) went into 02 to 13.
  - 20 to 25: closed groups in the intents, the log catalog and Apple
    Health copying; group words in 25; 23 §6.9's scheme note; 24's
    migration renumbered to 026 and re-derived against
    `sql/025_review_fixes.sql` (re-run in PGlite, 28 checks), with the
    web's checkout record per account and its not-loaded sheet.
  - This file: the status, [What pass 2 changed](#what-pass-2-changed), the
    reading order, S0.5 on this branch's sign-in, S0.7 with 026, K3.6 and
    A5.13, I-10 and I-30 as open owner questions.
  - Final cross-check (same day) of 00 to 03 and this file against each
    other and the code, after the last code round: 00 now holds every
    shared type, file and rename the other three use (`RepoRecord.held`,
    the store's refusals and its new files, the head gate's two calls, the
    spaces store's seam on 03's types, `NewTrackerStart` for the removed
    `TrackerDestination`), 02 follows the store's place words and its
    refusal of a new tracker in a group a host doesn't offer, and §8 gains
    I-50 (the copy waiting for sign-off). This file: I-50, the
    authored-but-off state of spaces, and the scheme notes, which no longer
    apply (03 writes `to.atpota.tracker://` throughout).
  - Final sweep (same day), after the last web fixes (S1 to S8 over
    `a1a2ca3`): the new-tracker refusal family and its reasons where groups
    don't work here (06, 02, 12, 13), an Open Social group worded `a group`
    in the remote-record lines and Home's privacy note (05, 06, 11 to 13),
    the store's `spacesBehind` wait for your challenges (02, 05, 13), the
    lock note's `1 entry already uses it` (05, 12), Counted with's `Open to
    anyone` (13), and the cross-file names in 00 §5. The pass-2 logs that
    cite line numbers now name the commit they were read at.
  - No Swift code in `ios/` yet.
