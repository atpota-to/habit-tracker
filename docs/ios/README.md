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

**Status (2026-11-22): the build has begun.** Ticked boxes in the build plan
below say what is done; the session log at the foot says how each was
checked. Everything so far was built in Linux cloud sessions, where only the
TrackerKit package compiles: **the app, widget and Xcode test targets have
never been built**, and S0.6 lists what the first Mac build must confirm. The
specs follow the web app at `71efad6` (main after PR #164, 2026-11-02). They
were first written from the source at `80b1978` (2026-10-19) and brought up
to `71efad6` on 2026-11-22: every spec ends with an update log saying what
changed, which web files it now follows, and which vectors were recomputed.
The first pass: the specs were written from the web app's source in full, then each one was
checked against that source (and against Apple's documentation for the
research files) and corrected in place: about 5,600 claims checked and about
250 corrections. 24 and 25, written the same day for the owner's two
decisions (I-6, I-12), each had a second, adversarial pass: 254 more claims
checked, 79 corrections. Every spec ends with its own verification log.

## Next session: start here

1. Read `port/00-conventions.md` §0 to §3 and §5 to §7 (about 1,650 lines).
   It is **binding**: where any other spec disagrees, it wins. It fixes the
   repository layout, the targets and identifiers, the core types, the
   renames (§5), the concurrency rules (§6) and 95 cross-spec rulings (§7).
   Keep §4 (every file's path and owner, plus the backend, SQL and web files
   in §4.7) and §8 (owner decisions) open as lookups.
2. Read this file's [Mac setup](#mac-setup) and do Phase 0.
3. Take the first unchecked item in the [build plan](#build-plan). Each item
   names the spec sections it builds from; read those sections and the JS they
   cite before writing Swift. The JS is the ground truth for behaviour (at `71efad6`; if main
   has moved on, run `git diff 71efad6 main -- <the files the section
   cites>` first and carry any change into the spec, as the 2026-11-22
   update did), except
   where 00 §7 or §8 records a deliberate deviation (for example C-12, C-43,
   C-45, C-60, I-41(a)); the artboards (`docs/design/artboards/png/`) are the
   ground truth for looks.
4. Never block on an open owner question: `00-conventions.md` §8 (I-1 to I-53)
   gives each one a default the build proceeds on. I-6 and I-12 are decided
   (24 and 25 specify them).

## The specs

| File | What it covers |
|---|---|
| `port/00-conventions.md` | **Binding.** Layout, targets, entitlements, core types, file ownership, renames, concurrency rules, cross-spec rulings, owner decisions |
| `port/01-model.md` | Every lexicon as raw-JSON records with typed lens views; rkeys, TIDs, SHA-256/base32, scale, local days, spaces URIs, JS number and date semantics |
| `port/02-store.md` | `trackerStore.js` and the other stores: state, every action, the outbox, snapshots, load and flush, the running clock, spaces, connections, auto-share |
| `port/03-services.md` | The BFF client and sign-in state machine, every service, PostgREST queries, public Bluesky calls, the native-redirect backend change, local reminders |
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
| `port/24-supporters-storekit.md` | I-6 decided: supporting the app through StoreKit 2 subscriptions; App Review 3.1.x; the backend, `sql/025` and App Store Server Notifications V2; the TrackerKit halves and the Support sheet's exact copy; App Store Connect and the sandbox run-through |
| `port/25-health-opt-in.md` | I-12 decided: the Apple Health opt-in flow; where figures go, sensitive types, every entry point and its exact copy, the consent gate (`HealthGate`) and device file, App Review, privacy label and manifest |

Each screen spec quotes every user-visible string verbatim and lists the
store actions and utils a screen calls.

**Test vectors** (computed by running the JS) are in 01 §6, 02 §5, 03 §5,
04 §5, 05 §5 (fixtures in §5.0), 06 §5 (environment in §5.0) and 10 §3.7;
24 §6.8 and §10 and 25 §9.6 have their own (24 §6's Swift and its 16 tests
were compiled and run on Linux while the spec was written; nothing is in
`ios/` yet).
Test suites and their folders are listed in 00 §4.6. JSON fixtures come only
from `ios/Tools/export-trackerkit-data.mjs`, written into
`Tests/TrackerKitTests/Fixtures/` (C-57). Every suite pins `Europe/London`
and `en_US` unless a vector names another (00 §4.6). `LexiconFixtureTests`
reads `<repo>/lexicons/` in place (C-51, which overrides 01 §6.14's copy).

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
  (03 §2.5, §3.4). The session token is kept in the Keychain under the App
  Group access group, so intents and widgets can call the API. The app never
  holds OAuth tokens.
- **Two server changes, nothing else.** The lexicons, the AppView tables
  and every endpoint are reused as they are, except the native redirect and
  App Store supporters (below; every file is in 00 §4.7). Apple Health needs
  no server change.
- Bundle id `to.atpota.tracker`, widgets `to.atpota.tracker.widgets`, App
  Group `group.to.atpota.tracker`. The display name reads
  `$(TRACKER_DISPLAY_NAME)` (default "Tracker") until the app has a name
  (I-2, D-14).

### The two backend changes

**The native redirect (S0.5).** Custom-scheme URLs have the origin `"null"`,
so the current `isAllowedFrontend` origin check can't be extended to the
app. 03 §2.5 specifies `NATIVE_REDIRECT_URIS`, an exact-match allowlist with
an opaque-origin guard, and the callback change. 03 §5.15 has the Node tests
to add (`backend/scripts/check-native-auth.mjs`). Those two sections write
the scheme as `tracker://`; read it as `to.atpota.tracker://` throughout
(C-15). It is built (S0.5) and **must not be switched on yet**: the review
found that a custom-scheme address belongs to no one on iOS, so with
`NATIVE_REDIRECT_URIS` set, another installed app could start a sign-in on
the app's address and receive the session once the person agrees at their
host (03 §2.5 "Who can receive a native redirect"). The variable stays
unset on every deployed backend until the owner rules on I-10 (below); a
claimed https callback is the fix that closes it. It is needed only before
sign-in is tested from the app (A4.4).

**App Store supporters (S0.7).** 24 §5: `sql/025` turns
`trackerapp_supporters` into a public view (`did`, `status`) over private
entitlements, so Stripe and the App Store can both light the badge (it also
stops anon reading Stripe customer ids); three `/api/appstore/*` endpoints
verify purchases and take App Store Server Notifications V2; the Stripe
webhook moves onto the same table. Deploy the backend first, then apply
`025` the same day (24 §5.11). It is independent of the Swift work and
needed before N6.5's sandbox run.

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

# generated files are current: each exits 0
node ios/Tools/export-trackerkit-data.mjs --check && node ios/Tools/export-icons.mjs --check && node ios/Tools/export-tokens.mjs --check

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
- [x] **S0.2** Scaffold `ios/` as 00 §1 describes. Done 2026-11-22 on
  Linux: the package builds and tests with no warnings, `xcodegen generate`
  is deterministic and its project is committed, and both privacy manifests
  exist (00 §2, C-80). The app, widget and Xcode test targets have not been
  compiled: that is S0.6.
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
  - Both asset catalogs: the app's `AppIcon` (rendered at 1024 from the
    web's `scripts/icons/icon-apple.svg`, 10 §3.6), `AccentColor` and
    `LaunchBackground` (the page colour per appearance, I-50); the widget's
    `WidgetBackground`, `AccentColor` and `Paper` (00 §4.3–4.4).
  - Run `ios/Tools/export-trackerkit-data.mjs` (S0.4) before the first build,
    because the package declares resource folders that must exist (§1.2).
  - Then `cd ios && xcodegen generate`, build, and commit the generated
    project.
- [x] **S0.3** Fonts and licences (above), and the DEBUG launch check of the
  PostScript names and `tnum` (10 §4.1, C-62). `UIAppFonts` is already in
  `project.yml` (00 §1.3 edit 7). Done 2026-11-22: the seven fonts and two
  licences are committed (use them as they are: fonttools stamps the save
  time, so a re-run gives different bytes). The launch check is
  `ConceptFont.assertRegistered()` in `DesignSystem/Tokens/Typography.swift`,
  written on Linux and not yet compiled or run (S0.6). Measured: Gabarito
  has `tnum`; Rethink Sans has none and its digits are already fixed-width.
- [x] **S0.4** `ios/Tools/`: `export-trackerkit-data.mjs` (05 §4.2 step 0,
  C-57; needed before S0.2's first build) and `export-icons.mjs` (10 §7),
  with their committed outputs. `export-tokens.mjs` waits for K1.4. Done
  2026-11-22: the data tool's exporters are one module per area under
  `ios/Tools/trackerkit-data/` (a later item adds a fixture there), and both
  tools take `--check` (below).
- [x] **S0.5** Backend: `NATIVE_REDIRECT_URIS` and its tests (03 §2.5,
  §5.15), reading every `tracker://` there as `to.atpota.tracker://` (C-15;
  `env.example`: `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback`).
  `callback.js`'s error redirects build on the `withError` it has had since
  P6.19; `check-native-auth.mjs` includes the `?signin=` and form-encoded
  Location rows (03 §5.15).
  Check with `cd backend && npm install && node scripts/check-native-auth.mjs`.
  Done 2026-11-22: built as specified and verified (580 checks; the web's
  sign-in answers are unchanged). **Do not deploy the variable yet:** who
  can receive a custom-scheme redirect is an open owner decision (I-10),
  so `env.example` carries it commented out. A native sign-in passes none
  of the caller's parameters to the host and asks it for
  `prompt=consent`, which removes the silent case only. It is needed only
  before A4.4.
- [ ] **S0.6** First-Mac-build checks, each result logged here:
  - That the app, the widget extension and both Xcode test targets compile
    at all, without warnings: they were scaffolded on Linux and no compiler
    has seen them (`TrackerApp.swift`, `Typography.swift`,
    `TrackerWidgetsBundle.swift` with its empty `WidgetBundle` body,
    `InfoPlistConfigTests.swift`, `LaunchTests.swift`). If the zero-warning
    check prints `appintentsmetadataprocessor ... Metadata extraction
    skipped`, filter that one line in the check here and in 00 §1.2.
  - That a Debug launch passes `ConceptFont.assertRegistered()` (S0.3's font
    check): the seven fonts register from `UIAppFonts` before `App.init`.
  - That the 20 `Icon-<name>` assets compile without asset-catalog warnings
    and draw as the web's glyphs at 22pt (mood's eyes, the rounded
    rectangles of weight and form); if not, apply 10 §7's fallback.
  - Whether the Simulator build needs `CODE_SIGNING_ALLOWED=NO` (00 §1.2).
  - That a Release archive holds no `fixture-*.json` (00 §1.3 edit 8).
  - That `swift test` for TrackerKit passes on the Mac as it does on Linux.
    Phase 1 was checked on Linux only, and four things can differ on Apple
    platforms: (a) `JSONValueTests`' deep-nesting test runs every reader on a
    512 KB thread, the size of an iPhone's; if arm64 frames are larger it
    ends the test process, and the answer is a lower
    `TrackerJSON.maxDepth`; (b) `JSONValueTests.jsonDecoderReadsNoKindAsAnother`
    is what `JSONValue`'s decode order rests on; (c) a zone-data warning
    from the date suites means the OS's tz database differs from the
    fixtures' (2026e), not a code fault, and a few locale wordings can
    differ by CLDR version; (d) `DateWords` rewrites the localized pattern
    for an unpadded hour, and with `Locale.current` on a device it follows
    the person's 12/24-hour setting, which nothing on Linux can exercise.
    Phase 2 adds: (e) `DateWords` sets every formatter's
    `gregorianStartDate` so a day before 15 October 1582 is worded in the
    Gregorian calendar, as JS words it; that Darwin's `DateFormatter`
    honours the setting as Linux's does is expected (both go through ICU)
    but unmeasured, and `JSFormatTests.dateWordsAreGregorianInEveryYear` and
    `aDayBeforeOctober1582IsAGregorianDay` say (the first holds one th_TH
    row that also depends on CLDR's Thai name for February); (f)
    `JSText.lowercased` reads the standard library's Unicode tables, so on
    an OS whose tables are another Unicode version
    `theFinalSigmaTakesEveryCodePointAsJSDoes` can fail on newly assigned
    letters; (g) `TrackerLabels.labelOf` and `colorIdOf` use
    `@_disfavoredOverload` so a bare `nil` compiles
    (`LabelsTests.aBareNilIsNoTracker`): confirm Xcode's toolchain takes it
    without a warning.
    From Phase 3: (k) the `UserDefaultsKeyValueStore` cases for keys that
    are canonically equal but spelled apart (16 pairs) and two more run on
    Apple platforms only, so the first Mac run is the first time they
    assert anything; (l) `URL(string: "?")` and `URL(string: "//")` parse
    there as on Linux (two `CallbackQueryTests` expectations rest on it),
    and the redirect delegate's completion handler is `@Sendable` as
    written (a mismatch would be a warning).
    Also from Phase 2: (h) the suites that read a bundled resource
    (`PackageResourcesTests`, `EmojiSearchTests`, `OnboardingPresetsTests`,
    `FirstRunIdeasTests`) prove `Bundle.module` finds `emojis.json` and
    `onboarding-presets.json` on a Mac, and a Debug app or widget run now
    stops on first use if either is missing; (i) `MetricsTests`'
    skipped-day cases need the OS's zone data to have the four days Apia,
    Fakaofo, Kiritimati and Kwajalein skipped; (j) A4.3's `ShortcutLayer`:
    check that Escape arrives as U+001B or `UIKeyInputEscape`, the left
    arrow as U+F702 or `UIKeyInputLeftArrow`, and that `UIKeyInputDelete`
    is the backward delete, which is what `KeyboardRules.keyName(native:)`
    assumes.
  - That a throwaway `AppIntent` and `AppShortcutsProvider` in
    `TrackerIntents` shows up in Shortcuts. If it doesn't, apply C-40's
    framework-target fallback now, before anything depends on the layout.
- [x] **S0.7** Backend: App Store supporters (24 §5; files in 00 §4.7):
  `sql/025_supporters_apple.sql`,
  `backend/lib/{supporters,appstore,appstore-db,apple-roots}.js`,
  `backend/api/appstore/{account-token,verify,notifications}.js`, Stripe
  moved onto entitlements and `/api/stripe/status` with `sources` and
  `appStoreConfigured` (§5.8), the web's App Store supporter line and its
  `scripts/check-referrals.mjs` case (§5.9), `package.json` and
  `env.example` (§5.1–§5.2), and `docs/SUPPORTERS.md`, `backend/README.md`
  and `docs/design/data-map.md` §3.11 (§11.3). Check with
  `cd backend && npm install && node scripts/check-appstore.mjs` (195
  checks: the spec's 84 and those the review added) and the web's
  `node scripts/check-referrals.mjs`. Independent of the Swift work. Done
  2026-11-22: built, reviewed and verified, **not deployed**. The review
  also closed gaps in the Stripe path that was already live, so deploying
  this changes it: the webhook refuses unsigned events
  (`STRIPE_WEBHOOK_SECRET` must be set first), checkout is bound to the
  signed-in session, and only the supporter plans' subscriptions are
  written. The owner deploys the backend and the web together, then applies
  025 the same day, following `docs/SUPPORTERS.md` "Deploying sql/025" (its
  pre-flight query first; the other order loses Stripe events), before
  N6.5's sandbox run.

### Phase 1 · TrackerKit foundation

- [x] **K1.1** `Util/Core`, the JS-semantics helpers: `JSCalendar`,
  `JSDate`/`LocalDay`/`ISOTime`, `jsRound`, `jsToFixed`, `jsNumberString`,
  `JSText`, `URIComponent`/`FormURLEncoding`, `jsLocaleCompare`
  (00 §3.10; 01 §3.6, §4.11, §4.13–4.14; 04 §2.0, §3.2; 06 §3.2; vectors
  01 §6.5–6.6, §6.10, 04 §5.1, 06 §5.1).
  Done 2026-11-22 on Linux: 75 tests pass with no build warnings; all 9
  suites ran and the 12 `js-core-*.json` fixtures are current.
- [x] **K1.2** Model: `JSONValue`, lenses, `RepoRecord`, `RecordPatch`,
  enums, defs, records, kinds, spaces, collections, and
  `Util/Core/JSCoercion.swift`, which needs `JSONValue`, and `AppInfo`
  (00 §3.1–3.4; 01 §4, §4.17).
  Add lexicon round-trip tests (01 §6, C-51).
  Done 2026-11-22 on Linux: 339 tests pass with no build warnings; the
  eight generated `js-model-*` and `js-json` fixtures of this item are
  current, and all 31 suites ran with nothing failed or skipped.
- [x] **K1.3** Ids and scale: SHA-256, base32, TID, deterministic rkeys,
  `Scale`, and `SpaceURI` (the URI functions only) (01 §3.3–3.5,
  §4.10–4.12; vectors 01 §6.1–6.4, §6.7). The leak-rule helpers are
  `Store/Pure/LeakRule.swift` (C-28), in K3.3.
  Done 2026-11-22 on Linux: 135 tests pass with no build warnings; the
  five generated `js-ids-*` fixtures (hash, keys, TID, scale, space) are
  current against the web's own `tid.js`, `scale.js` and `spaceUri.js`.
- [x] **K1.4** `TrackerLabel` (`Util/Labels.swift`, 04 §3.3, C-23), `RGBA`,
  `ThemedColor`, `Contrast`; then run `ios/Tools/export-tokens.mjs`
  (10 §3.2–3.3) and port the contrast tests (10 §3.7, §13). Done
  2026-11-22 on Linux: 34 tests pass with no build warnings; the 520
  contrast checks match the web's `check-tokens.mjs` line for line, and
  every token equals what Chromium computes from `tokens.css`. Owed once
  K1.2 is in the same tree: the tracker overloads of `labelOf` and
  `colorIdOf` (04 §3.3).

### Phase 2 · TrackerKit utils

Pure ports, each with its spec's test vectors. Port in dependency order
across the three specs, not spec by spec (04 §4 "Depends on (other specs)",
05 §4.1, 06 §4). For example, Readings waits for 05's `Kept` and
`Connections` and 06's `FeedItem`; Project and CheckinSetup need 05's
`TrackerPage` helpers.

- [x] **K2.1** Dates, durations, number formats (04).
  Done 2026-11-23: built as unit 2a, below.
- [x] **K2.2** Goals, metrics, analytics, the rollup parser, readings (04).
  Done 2026-11-24 on Linux: built as units 2b, 2g, 2g2 and 2w, below.
- [ ] **K2.3** The check-in model, flow, merge, setup, and the reminder
  planner (04; 03's local reminders).
- [x] **K2.4** Leveling, time and clock, datasets, projects, games, journal (04).
  Done 2026-11-24 on Linux: built as units 2c, 2g, 2h and 2w, below.
- [ ] **K2.5** Tracker drafts, forms, settings, the spec parser, presets,
  glyphs; `TrackerPage`'s `missingState` and `remoteReadFailure` and
  `OwnRecords` (05 §2.5.8, §2.36), which K2.8 needs.
- [ ] **K2.6** The Home model, boards, tiles, charts, dashboards, one-tap,
  quick log, guardrails (05). `HomeModel.rankLine` needs 06's
  `Groups.gapWords` (C-108): port `Groups` from K2.8 first.
- [ ] **K2.7** Connections, export, folders, images, emoji search, first run,
  the landing (now the board's tiles only), You, Agent instructions (space
  trackers left out) (05).
- [ ] **K2.8** Social: feed, friends, groups, spaces, challenges, engagement,
  moderation, notifications, profile, referrals, rich text, share, OG and
  `AppLinks.shareDestination`, permalinks (06). `FriendsFeed` and
  `Engagement` read 05's `OwnRecordsState`.
- [ ] **K2.9** The screen specs' TrackerKit halves (10 §13, 11 §16, 12 §13,
  13 §20): `GatePhase`, `SyncWords`, `Paths`/`RouteParser`, `OverlayQueue`,
  `KeyboardRules`, `Theme`, `CheckinFlowEngine`, `ChartGeometry`,
  `A11yText`, `StepValue`, `PageTransition`, `publicPageOf`, `LoadNotice`
  and the rest, at 00 §4.1's paths with 00 §4.6's
  suites. The store-backed models (`LevelingModel`, `Store/Social/*`) come
  after K3.5.
- [x] **K2.10** The Health opt-in core (25 §2, §9.4, §9.6; 20 §4, §9, §11):
  `HealthPolicy`, `HealthConsent`, `HealthGate`, `HealthAccess`,
  `HealthLinkFlow`, `HealthJoinConsent`, `HealthReview`, `HealthWords`, with
  25 §9.6's vectors (P1–P20, S1–S8, R1–R5, T1–T9, F1–F12, W1–W13, D1–D6,
  Q1–Q2) in `HealthConsentTests`. Also 20's pure files, so the gate is
  tested on Linux: `HealthMetric` ids with `isWritable` and the new
  `HealthMapping` (20 §9's table as data), `HealthSyncID`, `Intervals`,
  `MoodMapping`, `HealthDayValue`, and `Model/Defs/HealthLink.swift`. Built
  as K2.10a and K2.10b, below; it does not wait for K2.9.
  Done 2026-11-24 on Linux: built as units K2.10a and K2.10b, below.

**The order K2.1 to K2.8 are built in.** The items above group the work by
subject; the specs' own port orders (04 §4, 05 §4.2, 06 §4) cut across
them. Each unit below is one cycle of build, three reviews, fix and verify,
ticked when it lands. An item above is ticked when every unit that names it
is. A unit can start once every unit its "After" names has landed, and
units that do not wait for each other run side by side.

- [x] **2a** (K2.1) 04 steps 1 to 4: `DayValue`, `DurationText`, `NumMath`,
  `ColorSchemes`, `Dates`, and the tracker overloads of `labelOf` and
  `colorIdOf` that K1.4 owes.
  Done 2026-11-23 on Linux: 611 tests pass with no build warnings; every
  fixture row was compared strictly, no target repeats a file name and the
  generated files are current.
- [x] **2b** (K2.2) 04 steps 5 to 10: `Metrics`, `Rollup`, `Analytics`,
  `GameAnalytics`, `GoalEngine`, `Pace`, `GoalText`, `GoalForm`.
  Done 2026-11-23 on Linux: 916 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.
- [x] **2c** (K2.4) 04 steps 13 and 15 to 17: `Leveling`, `LevelText`,
  `Dataset`, `Journal`, `Cricket`, `Game`, `GameScorecard`, `GamePresets`.
  Done 2026-11-23 on Linux: 1466 tests pass with no build warnings; no target
  repeats a file name and the generated files are current, the unit's
  leveling, dataset, journal and games fixtures among them.
- [x] **2d** (K2.8) 06 steps 2 to 4: `RichText`, `AppLinks`, `Permalinks`,
  `Moderation`, `Notifications`, `EffectiveProfile` (`Engagement` waits for
  05's `OwnRecordsState`).
  Done 2026-11-23 on Linux: 622 tests pass with no build warnings; no target
  repeats a file name and the generated files are current. IDNA is not
  ported (06 §2.15): a host that is not ASCII is kept as written.
- [x] **2e** (K2.5 to K2.7) 05 §4.2 steps 1 and 2: the leaves and the
  catalogues (`Connections`, `TrackerList`, `EntryGuardrails`, `QuickLog`,
  `EntryActions`, `FolderMembers`, `OnboardingPresets`, `EmojiSearch`,
  `PresetShape`, `TrackerGlyph`, `FirstRunIdeas` and the rest). After 2a.
  Done 2026-11-23 on Linux: 1064 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.
  Left for the units that own what it reads: `Connections.logsItself`
  (C-8) needs `HealthLink`, so K2.10a adds it and K2.10b switches the
  callers; `TrackerGlyph.draftAsTracker` takes the five things it reads of
  a draft until 2j adds the `TrackerDraft` form; `HistoryItem` sits in
  `EntryActions.swift` under a `MOVE(2k2)` note; `probeBskyProfile` is 3e's.
- [x] **2f** (K2.3) 04 steps 18 and 19: `CheckinModel`, `CheckinQueue`,
  `CheckinStreak`, `CheckinFlowMerge`. After 2e (`Connections`).
  Done 2026-11-24 on Linux: 1504 tests pass with no build warnings; the
  three check-in suites pass (the clock-change days in all six zones) and
  the generated files are current.
- [x] **2g** (K2.2, K2.4, K2.5, K2.8) the knot, where three specs lean on
  each other function by function. Built in the one order that has no
  cycle: 04's `Project` and `Completions` (with `ProjectContext` and the two
  number voices in a first `Readings.swift`), 05's `Kept`, `OwnRecords` and
  the head of `TrackerPage` (`goalRowWords`, `sourceName`, `missingState`
  and the words beside them), 04's `ProjectSteps`, then 06's `FeedItem`.
  After 2b, 2c, 2e and 2w.
  Done 2026-11-24 on Linux: 1973 tests pass with no build warnings; the
  unit's eight suites pass, no target repeats a file name and the generated
  files are current.
- [x] **2g2** (K2.2) 04 step 12: `Readings`. After 2g.
  Done 2026-11-24 on Linux: 2500 tests pass with no build warnings; all 29
  `ReadingsTests` functions pass, no target repeats a file name and the
  generated files are current.
- [x] **2h** (K2.3, K2.4) 04 steps 14 and 21: `ClockMemory`,
  `TimeTracking`, `TimeEntry`, `CheckinSetup`, `Reminders`.
  After 2f, 2g (`TrackerPage.sourceName`), 2j (`DraftLimits`) and 2w.
  Done 2026-11-24 on Linux: 2566 tests pass with no build warnings; the
  unit's five suites pass, `PushScheduleParityTests` among them, and no
  target repeats a file name.
- [x] **2h2** (K2.3) 04 step 20: `CheckinFlow`. After 2c, 2f and 2g.
  Done 2026-11-24 on Linux: 2306 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.
- [ ] **2x** (K2.3) 03's `LocalReminderPlanner` (00 §4.1 puts it in
  `Util/Checkin/`). After 2h.
- [x] **2i** (K2.5 to K2.7) 05 step 3, the readers that need only the
  leaves: `AgentInstructions`, `ConnectionForm`, `Spec`, `OneTap`,
  `ChartModels`. After 2b, 2e and 2w.
  Done 2026-11-24 on Linux: 1743 tests pass with no build warnings; the
  unit's five suites pass, no target repeats a file name and the generated
  files are current, the eight `js-readers-*` fixtures among them.
- [x] **2i2** (K2.5 to K2.7) the readers that read a project or an
  occurrence: `TrackerSettings`, `ExportData`, `HomeLetGo`. After 2c, 2f
  and 2g.
  Done 2026-11-24 on Linux: 2280 tests pass with no build warnings; no target
  repeats a file name and the generated files, the readers-late fixtures among
  them, are current.
- [x] **2j** (K2.5) 05 step 4, the draft: `TrackerDraft` with `Drafts` and
  `DraftLimits`. After 2c and 2i.
  Done 2026-11-24 on Linux: 1870 tests pass with no build warnings; the 38
  `TrackerDraftTests` pass, no target repeats a file name and the generated
  files are current.
- [x] **2j2** (K2.5) the form: `TrackerForm`. After 2g, 2h2, 2i2 and 2j.
  Done 2026-11-24 on Linux: 2434 tests pass with no build warnings; the 34
  `TrackerFormTests` pass, no target repeats a file name and the generated
  files are current.
- [x] **2k** (K2.6) 05 step 5, the boards: `BoardGroups`, `Dashboard`.
  After 2f and 2i.
  Done 2026-11-24 on Linux: 2139 tests pass with no build warnings; the
  `BoardGroupsTests` and `DashboardTests` suites pass (the 1,095-day timing
  guard among them), no target repeats a file name and the generated files
  are current.
- [ ] **2k2** (K2.5, K2.6) the pages: the rest of `TrackerPage`,
  `TrackerPageLog`, `BoardTiles`. After 2g2 and 2h2.
- [x] **2l** (K2.8) 06 step 3's `Engagement` and steps 6 and 7: `Challenge`,
  `ChallengeReadings`, `Groups`, `GroupsJoin`, `GroupsDraft`,
  `ChallengeEdit`, `GroupsNotes`. After 2g (`OwnRecordsState`), 2j
  (`TrackerDraft`) and 2w.
  Done 2026-11-24 on Linux: 2400 tests pass with no build warnings; the
  unit's 93 tests in the `EngagementTests`, `ChallengeTests`,
  `ChallengeReadingsTests`, `ChallengeEditTests` and `GroupsTests` suites
  pass, no target repeats a file name and the generated files are current.
- [ ] **2m** (K2.8) 06 steps 9 and 10: `FriendsProfile`, `FriendsGroups`,
  `FriendsBluesky`, `SpacesCreate`, `SpacesView`. After 2f, 2l and 2w.
- [ ] **2m2** (K2.8) 06 step 8: `FriendsOccurrences`, `FriendsFeed`. After
  2f, 2g and 2l.
- [ ] **2n** (K2.6, K2.7) 05 step 6, the parts that do not read Home:
  `Onboarding`, `LandingModel`, `YouSettings`. After 2j2, 2k2 and 2l.
- [x] **2n2** (K2.6, K2.7) `HomeModel`, then `FirstRun`. After 2g2, 2h,
  2i2, 2j2 and 2l (`Groups.gapWords`). Done 2026-11-24 on Linux: 2882 tests
  pass with no build warnings; HomeModelTests' 43 tests and FirstRunTests'
  13 pass and the generated files are current.
- [x] **2o** (K2.8) 06 step 11: `ShareText`, `ShareCompose`,
  `ShareTriggers`, `ShareLog`. After 2l and 2w.
  Done 2026-11-24 on Linux: 2813 tests pass with no build warnings; the
  unit's four suites pass (`ShareTextTests`, `ShareComposeTests`,
  `ShareTriggersTests` and `ShareLogTests`), no target repeats a file name
  and the generated files are current.
- [ ] **2o2** (K2.8) 06 step 12: `ShareBoard`, `Referrals`, `AppViewState`.
  After 2k, 2n and 2o.

**Re-cut on 2026-11-23**, once 2a, 2d and 2p had landed. A read of every
remaining file's imports against the specs' port orders showed the first
cut was too coarse and wrong in places, so 2g to 2o above are cut again
(a second half is the same letter with a 2) and each says what it waits
for. What changed and why:

- The specs' utils name value types that 02 and 03 own (`RunningClock`,
  `CounterOp`, `LoadStatus`, `KeyValueStore`, `ActorSummary`,
  `DiscoveryRow`, `OpenChallenge`, `Relationship`, `Mention`, the referral
  tiers, `ToastKind`), and no Phase 2 item built them.
  Unit 2w declares them now, each in the file 00 §4.1 gives it; Phase 3
  adds the stores and services around them.
- `OwnRecords` moved from 2k into 2g: it is 28 lines, needs only
  `missingState`, and 06's `Engagement` and `FriendsFeed` read its state.
- `Readings` needs no function of 06, only the `FeedItem` type.
- 2h and 2j leaned on each other (`TimeTracking` reads the draft's
  category limits; `TrackerForm` reads `CheckinFlow.questionFor`), so each
  is cut in two.
- `LocalReminderPlanner`, which K2.3 names, was in no unit: it is 2x.
- K2.10 does not wait for K2.9. Its model and gate need only Phase 1, and
  13's `SettingsRows` (K2.9) reads `HealthReview.settingsValue`, so the
  order runs the other way.

- [x] **2w** (K2.2 to K2.9) the value types of 02 and 03 that the utils
  name, declared in their own files (`Store/Core/StoreTypes.swift`,
  `Store/Persistence/KeyValueStore.swift`, `Store/ToastCenter.swift`, the
  files of `Services/`, `Util/AppVersion.swift`), with nothing else of
  those files yet. Needs only Phase 1.
  Done 2026-11-23 on Linux: 669 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.
  It also declared `Store/Persistence/StoreSnapshot.swift` (the value
  only: K3.3 adds its coding) and `Net/XRPCError.swift` (`XRPCError`,
  `HTTPStatusError`, `isRecordNotFound`, `isTransientStatus`: K3.1 adds
  the rest), which 05's signatures name. `ConnectionPreview` and
  `SampleFields` name 2e's types, so they are declared in
  `Services/ConnectionService.swift` when 2e lands.

K2.9's first unit needed none of 2a to 2o. 2q needs 2d's `Permalinks`,
and three of its rows read later units (`GatePhase` reads 05's
`Onboarding`, the paths read 06's `FriendsProfile` tabs and 05's
`FormStep`); what 2q could not build for that reason is in its Done line.
The rest of K2.9 is the state machines the screens drive, which have no
view code and are tested on Linux:

- [ ] **2r** (K2.9, K2.3) 11 §16: `CheckinSetupState`,
  `CheckinFlowEngine`. After 2h, 2h2, 2i and 2w.
- [ ] **2s** (K2.9) 12 §13, the forms: `GoalFormState`,
  `ConnectionEditorState`, `ConnectionFormState`, `TrackerSettingsDraft`,
  `CreateTrackerState`. After 2i2, 2j2 and 2l.
- [x] **2t** (K2.9) 12 §13, a game's and a photo's state: `GameMatchState`,
  `CricketTurn`, `PhotoViewerState`, `ClockWords`. After 2c.
  Done 2026-11-24 on Linux: 1793 tests pass with no build warnings; no target
  repeats a file name and the generated files, its four fixtures among them,
  are current.
- [ ] **2t2** (K2.9) 12 §13, the editors: `ProjectStepsEditor`,
  `CategoryListEditor`. After 2g and 2h.
- [ ] **2u** (K2.9) 12 §13, the list, the board and a chart's sheet:
  `TrackersViewState`, `FolderSheetDraft`, `ChartSheetState`, `LoadNotice`.
  After 2k, 2k2 and 2o2.
- [ ] **2v** (K2.9) 13 §20's pure rows and 11's `NextCheckin`: `ThreadGate`,
  `SettingsRows`, `NextCheckin`. After 2k2, 2l, 2m, 2n, 2q and K2.10b.

Four of 13 §20's files read a service or a store cache (`BlockSet`,
`ActorSearch`, `ChallengeBoards`, `SupportStatus`), so they are not Phase 2
work: they are built with K3.5's `Store/Social` and after K3.8.

K2.10 is two units:

- [x] **K2.10a** the Health model and gate: `Model/Defs/HealthLink.swift`
  (which K1.2 left to 20), `HealthMetric` with `HealthMapping`,
  `HealthSyncID`, `Intervals`, `MoodMapping`, `HealthDayValue`,
  `HealthPolicy`, `HealthConsent`, `HealthGate`, `HealthAccess`. Needs only
  Phase 1.
  Done 2026-11-23 on Linux: 1153 tests pass with no build warnings; the four
  Health suites' 87 tests pass, no target repeats a file name and the
  generated files are current.
  It also added `Connections.logsItself(_:device:)` (C-8), which 2e could
  not build: `device` has no default, because a sensitive link lives only
  on the device. `HealthFlags.shipping` reads K2.10b's words, so K2.10b
  declares it.
- [x] **K2.10b** the Health words and flows: `HealthWords`,
  `HealthLinkFlow`, `HealthJoinConsent`, `HealthReview`. After K2.10a and
  2e (`HapticIntent`).
  Done 2026-11-24 on Linux: 2236 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.

- [x] **2p** (K2.9) 10 §13, the design system's pure half:
  `DesignMetrics`, `StepValue`, `ChartGeometry`, `A11yText`, and the label
  composites.
  Done 2026-11-23 on Linux: 616 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.
- [x] **2q** (K2.9) the shell logic of 11 §16 that stands alone: `Paths`,
  `RouteParser`, `PageTransition`, `GatePhase`, `SyncWords`,
  `OverlayQueue`, `StateToastRule`, `KeyboardRules`, `Theme`, `LevelClaim`,
  `AuthWords`, `PDSHosts`. After 2d.
  Done 2026-11-23 on Linux: 751 tests pass with no build warnings; no target
  repeats a file name and the generated files are current.
  Left for the units that own what it reads: `NewTrackerStep.formStep`
  (2j2 adds it to `Paths.swift` once `FormStep` exists); the profile tab
  names sit in `Paths.swift` under a `MOVE(2m)` note until `FriendsProfile`
  is built; `GatePhase` takes 05's `Onboarding.looksFirstRun` as a plain
  input, so nothing of it waits for 2n.

### Phase 3 · Network, services, store

- [x] **K3.1** Net: transport, encoding, `BFFClient`, the `AuthSession`
  state machine, the repo agent, the PostgREST AppView client, public
  Bluesky, the identity resolver (its errors keep the HTTP status, C-107),
  `CallbackQuery` (03 §3), with fake-HTTP tests (03 §5).
  Done 2026-11-24 on Linux: built as units 3a, 3b and 3c, below.
- [ ] **K3.2** Services and `LiveStoreServices` (03 §3): every social read
  takes `onError:` and `localOutgoing:`, and block reads fail closed (C-99).
- [x] **K3.3** Store foundations: leaf stores (with `ToastCenter`'s
  `actionTTL` and `hold`, `SyncStatus.waited`, `CelebrationCenter.retract`),
  the outbox and its JSONL log, snapshots, the pure store logic including
  `LeakRule` (02 §4 steps 1–5).
  Done 2026-11-24 on Linux: built as units 3h, 3i and 3j, below.
- [x] **K3.4** `TrackerStore` core and the entry actions (02 §4 steps 6–7),
  with the `noAccount` guard first in every mutation, refused writes and the
  one dropped-write toast, `retrying`, the early preferences publish, and
  `loadFacts`, `ownRecords` and `ownBlockRead` (00 §3.18, C-97 to C-100).
  Done 2026-11-24 on Linux: built as units 3k and 3l, below.
- [ ] **K3.5** Trackers, projects, folders, challenges, social, dashboards,
  singletons, check-ins (02 §4 steps 8–10).
- [ ] **K3.6** Spaces, connections, auto-share, notifications (02 §4 steps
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

**The order K3.1 to K3.8 are built in.** Scoped on 2026-11-23 from the
specs' file tables and the JS's imports, the way Phase 2 was re-cut. The
items above group the work by subject; the units below are what is built,
each one cycle of build, three reviews, fix and verify, ticked when it
lands. An item above is ticked when every unit that names it is. Three
chains run side by side: the network and services (3a to 3g, 3r), the
store (3h to 3q), and what is left of Phase 2, which the later store units
wait for.

- [x] **3a** (K3.1) the net primitives and the BFF client: `AppConfig`,
  the rest of `HTTPTransport` and `XRPCError`, `CallbackQuery`,
  `BFFModels`, `SessionTokenStore`, `BFFClient`, `RepoAgent`, `XRPCAgent`,
  `AtprotoOutputs`, and the test doubles `MockTransport` and
  `FakeRepoAgent`. After 2w.
  Done 2026-11-23 on Linux: 1332 tests pass with no build warnings; the
  `BFFClientTests` and `CallbackQueryTests` suites passed, and the three
  known issues are the test doubles' own self-tests.
- [x] **3b** (K3.1) the `AuthSession` state machine over the
  `WebAuthenticator` protocol. After 3a.
  Done 2026-11-24 on Linux: 1832 tests pass with no build warnings; the
  `AuthSessionTests` suite passed, and the three known issues are 3a's test
  doubles' own self-tests.
- [x] **3c** (K3.1) the public hosts and the AppView client: `HostSettings`,
  `PublicAppView`, `IdentityResolver`, `PostgRESTQuery`, `AppViewClient`.
  After 3a.
  Done 2026-11-24 on Linux: 1584 tests pass with no build warnings; the
  identity and AppView suites passed, the `js-identity` and `js-postgrest`
  fixtures are current, and the three known issues are 3a's test doubles'
  own self-tests.
- [x] **3d** (K3.2) the services the store writes through: `TrackerService`
  with `ProjectWriteChain`, `ConnectionService`, `PostService`. After 3a,
  3c, 3h (the clock and ids) and 2e.
  Done 2026-11-24 on Linux: 2119 tests pass with no build warnings; the
  `TrackerServiceTests`, `ConnectionServiceTests` and `PostServiceTests`
  suites passed (76 tests), and the three known issues are 3a's test
  doubles' own self-tests.
- [x] **3e** (K3.2) `SpaceService`, 05's `ImageService` and `ProfileProbe`,
  and `LiveStoreServices`. After 3d, 3i and 3k (`StoreServices`).
  Done 2026-11-24 on Linux: 2826 tests pass with no build warnings; the
  unit's 63 cases (`SpaceServiceTests` with its differential,
  `ImageServiceTests`, `TrackerServiceTests`' live cases) pass run alone.
- [x] **3f** (K3.2) the social reads that need only the network layer:
  `BskyService`, `FriendsService`, `LevelingService` with `UserLevelCache`,
  `DiscoveryService`, `ReferralService`, `ReportService`,
  `SupporterService`. After 3a and 3c.
  Done 2026-11-24 on Linux: 2700 tests pass with no build warnings; the
  `BskyFriendsServiceTests` and `SocialServicesTests` suites passed with no
  known issue from this unit and the generated files are current.
- [ ] **3g** (K3.2) `FeedService` (blocks fail closed), `NotificationService`,
  `ChallengeService`. After 3f, 2g (`FeedItem`) and 2l.
- [x] **3h** (K3.3) the leaf stores that need nothing of Phase 2: the store
  environment (clock, ids, connectivity, `StoreFiles`), `LogSink`,
  `ToastCenter`, `SyncStatus`, `CelebrationCenter`, `OnboardingState`,
  `ShareLedger`, the state half of `SpaceStore`, and the `UserDefaults`
  key-value store. After 2w.
  Done 2026-11-23 on Linux: 1217 tests pass with no build warnings; the
  leaf-store suites (`SmallStoresTests` with its real-time suite,
  `SharingStoreTests`, `SpaceStoreTests`, `StoreEnvironmentTests`,
  `LogSinkTests`) passed and the `js-store-leaf-*` fixtures are current.
- [x] **3i** (K3.3) the outbox (op, queue, the JSONL log with replay and
  compaction), the load journal, the snapshot's coding and `SnapshotCache`,
  `retryable`, the slice maps, the rest of `StoreTypes`, and the two value
  types `StoreServices` names from `PostService`. After 2w.
  Done 2026-11-24 on Linux: 1603 tests pass with no build warnings; the
  outbox, log, load-journal, retryable, snapshot and store-type suites
  pass with no known issue and the generated files are current.
- [x] **3j** (K3.3) the pure load and leak logic (`LeakRule`,
  `LocalOverlay`, `ClockResolution`, `SpaceMerge`, `AutoEntryDiff`) and the
  device stores that read Phase 2 types: `CheckinDeviceStore`,
  `CheckinSetupNormalize`, `ComposeRequests` (with 06's `SharePayload`
  declared ahead of 2o). After 3h, 3i and 2f. Done 2026-11-24 on Linux: 2047
  tests pass with no build warnings; no target repeats a file name and every
  generated fixture, this unit's `js-store-pure-*` among them, is current.
- [x] **3k** (K3.4) the `TrackerStore` core: state, `init`, `reset`,
  persist, enqueue, flush and the drain with refused writes and the one
  dropped-write toast, load with `retrying`, the early preferences publish,
  the clock, and the `StoreServices` protocol. After 3j, 2b and 2e.
  Done 2026-11-24 on Linux: 2475 tests pass with no build warnings;
  `DrainLoadTests` and `RunningClockStoreTests` pass, no target repeats a
  file name and every generated fixture is current.
- [x] **3l** (K3.4) the entry actions (number, counter, toggle, list,
  dataset, game, restore, visibility) with `GameScoring`, the selectors
  (`loadFacts`, `ownRecords`, `ownBlockRead`) and `MilestoneOps`. After 3k,
  2c and 2g.
  Done 2026-11-24 on Linux: 2763 tests pass with no build warnings;
  `EntryWriterTests`, `MilestoneOpsTests` and `DrainLoadTests` pass, no
  target repeats a file name and every generated fixture is current.
- [ ] **3m** (K3.5) singletons, identity (profile, progress, referral,
  onboarding), check-in setup, and the tracker, folder and dashboard
  actions. After 3l, 2f and 2n2 (`SeedItem`, `FolderDef`).
- [ ] **3n** (K3.5) project milestones, challenges and participations,
  comments, the social graph, and check-in occurrences with the drain's
  and the load's occurrence merge. After 3m, 2g and 2l.
- [ ] **3o** (K3.6) `SpaceStore`'s network half and the store's space merge,
  `NotificationStore`, connected-tracker sync, and auto-share with its
  calls in every writer. After 3n, 3d, 3e, 3g, 2m and 2o.
  Its connection tests hold 02 §5.20's last two rows (a tracker deleted
  while its source is read, and a tracker that is not a number, each
  `{ ok: false }` with no ops), which 3j could not test.
- [ ] **3p** (K3.7) Apple Health's store half: `HealthSource`,
  `HealthDeviceStore`, `HealthOverlay`, the gated `TrackerStore+Health`
  path, the drain re-check, `Outbox.removeQueued(where:)`, `StoreSignOut`.
  After 3o and K2.10a.
- [ ] **3q** (K3.7) the intent inbox, `SharedContainer`, the intent
  facade's snapshot types, and the widget snapshot. After 3p and 2v.
- [ ] **3r** (K3.8) supporters. After 3a, 3f and 3h (not K3.5, as the item
  above says: nothing in 24 §6 reads it).
- [ ] **3s** (K3.5) the store-backed social models Phase 2 left
  (`AppViewTrust`, `SocialCaches` with `BlockSet` and `ActorSearch`,
  `LevelingModel`, `ChallengeBoards`, the challenge and group models).
  After 3o, 3f, 3g, 2m and 2o2.

3o, 3p and 3q each change the entry writers and the drain that 3k and 3l
write, so they land one after another, never side by side. Where the
web's drain and load call into code a later unit owns (the occurrence
merge, auto-share, connected-tracker sync), the earlier unit leaves the
call out and says so; the later unit adds it and runs the earlier unit's
vectors again. Nothing is stubbed.

### Phase 4 · App shell and design system

- [ ] **A4.1** Tokens in SwiftUI: colours through a `nonisolated` dynamic
  provider (00 §6.4), type with Dynamic Type, metrics, shapes (10 §3–5).
- [ ] **A4.2** Every primitive, the page-structure primitives and
  `ConceptIcon`, plus a DEBUG gallery screen (10 §6–7, §9–11).
- [ ] **A4.3** The app:
  - `TrackerApp` and `AppContainer` (00 §3.15, C-41).
  - The gate, the phone `TabView` and iPad `NavigationSplitView`, the router
    and deep links (00 §3.14; every received URL per C-96), toasts (C-105),
    sync status, the running-clock accessory, theme (11 §1–2).
  - Each page's own loading shape (`BootPlaces`), `LoadErrorCenter` and
    `LoadRetry`, focus back to the opener (`RouteFocus`), `RecordUriState`,
    and 10 §5.5's motion through `PageTransition` (11 §2.1, §2.16–2.18).
  - The app glue (02 §3.9, 02 §4 step 14): connectivity, foreground resync,
    boot and sign-out.
  - The `to.atpota.tracker.refresh` background task
    (`Platform/Background/BackgroundTasks.swift`, C-44).
  - A DEBUG `-fixture <variant>` launch argument that boots
    `AppContainer.preview` with a fixed clock at the fixture's moment: the
    iOS counterpart of `scripts/preview/shoot.mjs`, which every screen
    comparison uses.
- [ ] **A4.4** Sign in, create an account, the landing, not found, and the
  Keychain token store (11 §10–12; 03 §3). Needs S0.5 deployed. The landing
  is a board of real tiles since P7.5, so it also needs K2.7's
  `LandingModel` and A4.2's `Tile`.

### Phase 5 · Screens

- [ ] **A5.1** Home (11 §3).
- [ ] **A5.2** The check-in and its summary (11 §4–5).
- [ ] **A5.3** Check-ins, one check-in's setup, local reminders (11 §6–7).
- [ ] **A5.4** The log sheet and the journal composer (11 §8).
- [ ] **A5.5** First run (11 §9).
- [ ] **A5.6** Trackers list, folders, board (12 §2–4, without §4.6). Build
  12 §1.5's shared cards first (`LoadNotice`, `MissingRecordView`).
- [ ] **A5.7** Custom boards and charts (12 §5–6).
- [ ] **A5.8** A tracker's page, the iPad board inspector, each substrate's
  parts, someone else's tracker (12 §4.6, §7–9).
- [ ] **A5.9** Tracker settings (12 §10).
- [ ] **A5.10** New tracker: the four steps and the one page (12 §11).
- [ ] **A5.11** Friends, the activity page, people search, Discover (13 §2).
- [ ] **A5.12** Profiles, report and block, notifications (13 §3–5).
- [ ] **A5.13** Groups, challenges, Start something together, leaderboard
  (13 §6–9).
- [ ] **A5.14** You, achievements, edit profile (13 §10, §13, §15).
- [ ] **A5.15** Settings and its sheets, invites and referrals, private
  spaces, blocked accounts, Agent access (I-39) (13 §11–12, §14, §16–17). Until N6.5 the Support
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

### Phase 6 · Native only

- [ ] **N6.1** Built on 21 §3–4, C-16 and C-73; decisions I-21 and I-22.
  Owners follow 00 §4.4.
  - Widgets: Today (21 §10.1), Next check-in (11 §3.9), Challenge standing
    (13 §18).
  - The three controls: timer and mark done (21 §10.2), start a check-in
    (11 §14).
  - The Live Activity for the running timer (21 §11).
- [ ] **N6.2** App Intents and entities, App Shortcuts and Siri phrases,
  Spotlight, onscreen awareness, the focus filter (21 §5–9, §12–15),
  including signed out (C-97, I-53) and the sign-out clean-up (C-103).
- [ ] **N6.3a** The HealthKit engine behind `HealthGate`: authorization,
  Health to tracker, tracker to Health, the sync engine and background
  delivery (20 §2–9, §11), reading only on `.read`, saving only on `.save`,
  publishing only on `.publish` (C-84); plus `Platform/Health/`
  `HealthAccessProbe` and `HealthDeviceFileStore` (25 §9.7). Decisions
  I-12 (decided) to I-16. Not 20 §10: I-13 and C-8 keep the off-lexicon
  `health` key (+ `publishFrom`). Build each `HKUnit` from
  `HealthMapping.unit(for:)`'s catalogued string, never from the record's
  `unit`, and check on a device that all 16 catalogued strings parse (20
  §12 item 16). After K3.7.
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
  sizes, `performAccessibilityAudit` on every screen, reduced motion, and the
  web's P7.3 rules as 10 §8 maps them (names start with their visible words,
  nothing drawn over a focused control, focus after sheets and steps)
  (10 §8, §11).
- [ ] **F7.2** Shots of every screen on iPhone and iPad in light and dark,
  compared with the artboards. Also the offline, "coming online" (AppView
  dark) and spaces states.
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

`00-conventions.md` §8 lists 53 (I-1 to I-53), each with options and the
default the build uses until you answer; I-6 and I-12 were decided on
2026-10-20, and the owner's web decisions of the same day settled I-1 (D-8),
I-3 (D-22), I-4 (D-23) and I-34; the 2026-11-22 update raised I-50 to
I-53. These change the most:

- **I-10 How the app receives its sign-in (open; blocks A4.4's deploy).**
  S0.5's security review showed that the planned callback,
  `to.atpota.tracker://oauth/callback`, is not delivered only to this app:
  iOS reserves a custom scheme for no one, so another installed app can
  start a sign-in on that address and receive a 30-day session if the
  person agrees at their host. Options: (a) a claimed https callback
  (`ASWebAuthenticationSession`'s https form with Associated Domains), which
  only this app can receive, and which needs the production web origin and
  an `apple-app-site-association` file (I-7); (b) App Attest on the native
  sign-in; (c) accept it for v1 as narrowed (the host always asks for
  consent). The reviewer's recommendation is (a). Until you decide, the
  build keeps the custom scheme and `NATIVE_REDIRECT_URIS` stays unset on
  every deployed backend.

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
- **I-25 The tab bar.** Default: the native iOS 27 glass tab bar and
  toolbars, with Concept D's flat look for the content.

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
- 2026-11-22 (Linux cloud session, no Xcode), the build begins. The method
  above ran as workflows: a builder per part, independent reviewers, a
  fixer, then a verifier that re-ran every check from a clean state.
  Toolchain: Swift 6.4.1 from swift.org and XcodeGen 2.46.0 built from
  source, as "TrackerKit on Linux" describes.
  - S0.4, S0.2, S0.3: the data and icon generators and their outputs, the
    TrackerKit package and the generated Xcode project, config, stubs,
    asset catalogs, privacy manifests, fonts and licences. Three reviewers
    (conventions, tool fidelity, first-Mac-build risk) raised nine
    findings, all real, all fixed. The verifier's nine checks passed: a
    clean package build with no warnings, tests, unique file names, both
    generators and XcodeGen reproducing the committed files byte for byte,
    every plist, JSON and SVG parsing, the fonts' PostScript names, the
    icon's size and missing alpha. Not verified: anything that needs Xcode
    (S0.6 now lists each).
  - S0.5: the backend's native sign-in redirect and
    `backend/scripts/check-native-auth.mjs`. Checked against the installed
    OAuth library, by a differential run of 105 requests against the old
    handlers (web answers unchanged), and by mutation (28 single breaks,
    each caught). A security reviewer and a correctness reviewer raised five
    findings, all real: four fixed (a `blob:` address passed as the
    frontend; three spec and doc gaps), and one not closable in code, now
    I-10: any caller can start a sign-in on the app's custom-scheme address.
    The verifier passed; the variable ships commented out.
  - S0.7: the App Store supporters backend. Three reviewers (payments
    security, SQL, web regression) raised 19 findings, two major: `sql/025`
    granted the backend's role nothing on its new tables, and the Stripe
    webhook took unsigned events when its secret was unset (older than this
    work, made worse by the ordered merge). Every real finding was fixed
    with a check row, and 27 mutations of the fixes were each caught. The
    verifier's 13 checks passed, among them `check-appstore` 195/195,
    `check-referrals` 24, the web build, and `sql/016` then `sql/025`
    applied twice in PGlite. Not checked: a real Supabase project, Stripe
    or Apple (no outside calls); Postgres 16 or 17 (PGlite is 18).
  - K1.4: `TrackerLabel`, `RGBA`, `ThemedColor`, `Contrast`, and the token
    files `ios/Tools/export-tokens.mjs` generates from `src/ui/tokens.css`.
    Three reviewers (token parity through Chromium, Swift and conventions,
    differential) raised ten findings, all real and minor, all fixed: among
    them a colour the generator could not read was dropped without a word,
    and no test pinned `labelOf`'s saturation cut-off. The verifier's checks
    passed (34 tests, no warnings, all three generators current).
  - K1.1: `Util/Core`, the helpers that make Swift answer as JavaScript does
    (dates and zones, number text, text length, collation, URL encoding,
    locale numbers, date words). Every table and rule is checked against
    Node's own answers in generated fixtures (the `js-core-*.json` files).
    Three reviewers raised 16 findings (11 distinct), all real and minor,
    all fixed: a 24-hour locale's time was padded (09:05 for 9:05), about
    200 Latin letters sorted after z, `addingDays` and its kin trapped on an
    extreme number, and comparing two plain strings was about ten times
    slower than it needed to be. Verified: 75 tests, no warnings.
    Known limits, written into 01's "Residual concerns": collation outside
    Latin is approximate (Cyrillic beyond the Russian alphabet, kana,
    Arabic, Thai), and `JSDate.parse` refuses a bare `YYYY` or `YYYY-MM`,
    which JavaScript reads.
  - K1.3: SHA-256, base32, TIDs, the record keys, `Scale` and `SpaceURI`,
    against fixtures from the web's own `tid.js`, `scale.js` and
    `spaceUri.js`. Reviewers raised four findings, all real. The major one
    was in a spec, not the code: 13 §8.5 passed two URIs to
    `SpaceURI.sameRepo`, which compares spaces, so the check would always
    have refused; 13 is corrected. The same slip is in the web at
    `src/screens/groups/NewChallenge.jsx` (`sameRepo(tracker.uri,
    challenge.uri)` is true for any two strings); it is harmless there,
    because two checks before and after it do the real work, and it is not
    changed by this build. `JSCoercion` (`jsNumber`, `jsString`,
    `jsTruthy`) was written here, ahead of K1.2, because Scale's vectors
    call it. Verified: 135 tests, no warnings.
  - K1.2: the model. The package's own JSON reader and writer
    (`TrackerJSON`, `OrderedJSON`: Foundation's coders do not read JSON as
    `JSON.parse` does), `JSONValue`, the lenses over every lexicon record
    and shared def, the enums, `RepoRecord`, `RecordPatch`, kinds, spaces,
    collections, `AppInfo`, the record orders and builders. Four builders
    in turn, then three reviewers, who raised six findings, two major: one
    object with many members took quadratic time to read (two minutes for
    1.1 MB; now 70 ms), and a deeply nested value overflowed a thread's
    stack. Both are fixed and tested; nesting now stops at 64 levels
    everywhere a text is read (`TrackerJSON.maxDepth`). Verified: 339 tests,
    no warnings, every lexicon covered by a lens.
    A tracker's Health link was read as `healthRaw` (the plain object)
    until K2.10a added `HealthLink` and `TrackerValue.health`; `healthRaw`
    still works.
  - The three Phase 1 items verified on their own but could not push: each
    merge with this branch conflicted in docs that two items had both added
    to. They were merged by hand afterwards, and the merged tree was
    rebuilt and retested from clean (371 tests in 33 suites, no warnings,
    all three generators current).
- 2026-11-23 (Linux cloud session, no Xcode), Phase 2. K2.1 to K2.8 were
  cut into the units 2a to 2o, in the order the specs' own port orders
  allow (the list under Phase 2), with 2p and 2q for the parts of K2.9 that
  stand alone. Units are built in up to three worktrees at once, each
  through the same build, three reviews, fix and verify as Phase 1, and
  each lands on this branch by merging it first and re-checking the merged
  tree.
  - **2a** (K2.1). The three reviews found one bug three times: date words
    for a day before 15 October 1582 were the Julian date (`shortDate` of
    1 March 1500 read `Feb 20`; Node says `Mar 1`). `DateWords` now moves
    every formatter's Gregorian start to -(2^53) ms, where V8 moves it. A
    bare `nil` passed to `labelOf` or `colorIdOf` did not compile (two
    overloads, ambiguous); it does now. `JSDate.parse` reads fewer shapes
    than V8 (a day key that is not `YYYY-MM-DD` reads as none): 04 §2.12.1
    says so, and no caller passes one.
  - **2p** (K2.9). `A11yText.sectionActionName` lowercased a word-final
    Greek capital sigma as `σ` where the web's `toLowerCase` gives `ς`;
    `JSText.lowercased` now applies the final-sigma rule and equals Node on
    about 8 million strings. `jsMathMax` and `jsMathMin` moved into
    `Util/Core/JSNumber.swift`. The chart fixtures carry each double as
    its bits, so no platform JSON parser stands between the web's numbers
    and the Swift.
  - **2d** (K2.8). `AppLinks` reads addresses with its own `WebURL` (the URL
    standard by hand), not Foundation's `URLComponents`, which on Linux
    answered differently from a browser on every case that matters to a
    shared link's safety (`http:example.com`, a tab between two slashes,
    `%2e%2e`, a port past 65535); every refusal has a test. IDNA is not
    ported: a host that is not ASCII is kept as written, which can only
    send a shared link to Home where the web would keep its path (06
    §2.15, §2.21). The reviews fixed `clampPostText` cutting a surrogate
    pair at a negative limit and `groupByDay` wording a day in a second
    zone. 2d also fixed the date words before 1582, its own way, the same
    day 2a did; the two met at the merge, which was done by hand: 2a's
    constant is kept and both units' tests stay (622 tests on the merged
    tree, no warnings). The builders' brief now tells a unit to look at
    this branch before it changes a file another unit owns.
  - The remaining units were re-cut the same day from a read of every
    remaining file's imports (the note under the unit list says what
    changed). Phase 3 was scoped the same way while Phase 2 ran.
  - **2w**. The value types of 02 and 03 that the utils name, ahead of
    their stores and services. The reviews found the running clock was
    written without `category` and `note` when they are nil, where the
    web's clock always has all four keys (as null); and that the in-memory
    key-value store compared keys as Swift strings, so two keys a browser's
    `localStorage` keeps apart (one precomposed, one with a combining mark)
    were one key. Keys are now compared by their bytes, and 00 §3.9 says
    so for the `UserDefaults` store K3.3 writes.
  - **2q** (K2.9). The reviews found the gate could answer what the web's
    `gate.js` cannot, because it took "needs onboarding" as an input beside
    the facts it is derived from (it derives it now); that `KeyboardRules`
    read Escape and the arrow keys of a native key press as character keys,
    which would have switched them off with the Keyboard shortcuts setting
    (A4.3's `ShortcutLayer` must name keys with `keyName(native:)` or
    `keyName(character:)`, and the first Mac session checks how Escape, the
    arrows and Delete arrive); and that `JSText.lowercased`, which this
    unit feeds link text, was quadratic (linear now). `returnPathFor`
    shares `AppLinks`' IDNA limit: for a host a browser's IDNA step
    refuses, the web answers `/` and the port answers that address's path,
    which is still a path in this app.
  - **2b** (K2.2). The reviews found that a habit streak counted the day
    after a skipped day twice in the four zones that once skipped a whole
    day (Apia, Fakaofo, Kiritimati, Kwajalein), because the walk back
    compared moments, not period keys; that the goal-words test compared a
    whole line loosely whenever it worded a date, so a wrong decimal point
    passed (only the date's own words are loose now); and that
    `goalWords(_:goal:)` read a bare `nil` as "use the stored goal" where
    the JS null means no goal. A goal status or a pace can hold NaN (a date
    that is no date), which is not equal to itself and would make SwiftUI
    see a change on every pass: `GoalStatus`, `TargetPace` and
    `ProjectPaceResult` now write their equality out with NaN equal to
    NaN, and `jsInt(saturating:)` is the reader for a figure that becomes
    an `Int` (`Int(_:)` traps on NaN and the infinities). The JS idioms
    the engine needed (`Number(x) || 0`, `>=` on strings, `===`) are in
    `Util/Core/JSIdioms.swift` for every later unit.
  - **2e** (K2.5 to K2.7). The leaves and the catalogues of 05, built
    while 2w landed beside it: the fixer merged this branch, dropped 2e's
    stand-ins for the toast types and moved `ConnectionPreview` (with
    `SampleFields`) to `Services/ConnectionService.swift`. The reviews
    found Quick Log compared tracker addresses through a `Set<String>`,
    which reads two spellings of one text as the same address where the
    web compares them exactly (and, once the fixture rows were compared as
    written, a second bug of the same kind in `moveChildTo`); and that a
    delete toast with no Undo was handed no lifetime, which `ToastCenter`
    reads as "stays". The ten name patterns that pick a tracker's glyph no
    longer go through `NSRegularExpression`: the reviewer measured ICU
    differing from JS in `(?i)`, `\s` and `\b`, and nothing on Linux can
    vouch for Apple's ICU, so they are matched by a small hand-written
    matcher that agrees with V8. 05's spec parser (2i) is told the same.
    A connected tracker's day whose sum is past `Int` is left out, where
    the JS keeps a number no PDS would take.
  - **K2.10a**. The Health model and gate, from the spec's tables (the web
    has no Health feature, so the tests are 25 §9.6's vector rows and a
    reviewer that tries to break each rule the spec states). The reviews
    found that a mindful-session or workout link whose stored
    `aggregation` the app cannot read was taken as having none, which let
    the save gate pass where the spec's fail-safe says it holds; that Water
    was offered for a whole-cups counter, a unit 25 §5.2 says cannot map;
    and that nothing turned a link's stored `unit` (record data anyone can
    write) into a catalogued one, which on a device would have handed an
    unchecked string to `HKUnit`. 25 §5.1 and §5.2 disagree about a
    tracker whose unit cannot map, so 25 §12 now holds it as an owner
    question; its default is §5.1's (no Apple Health section).
  - **3h** (K3.3), the first store unit and the first `@MainActor
    @Observable` code in TrackerKit: it builds on Linux, and a `@MainActor`
    Swift Testing suite drives it (00's Build corrections). A timer that is
    a sleeping `Task` ran up to 8 s late under a loaded test run and fired
    out of order, so the leaf stores take their timers through
    `StoreTimers`, a strict main-queue timer with no leeway (Apple's
    `asyncAfter` allows a tenth of the delay). `UserDefaults` on Linux
    cannot tell two canonically equal keys apart, so those 16 key pairs are
    asserted on Apple platforms only. The reviews found that a long
    `did:web` gave a snapshot file name the file system refuses, and that
    two DIDs differing only in case shared one file on a case-insensitive
    volume (the Mac, the Simulator): capitals are escaped now, and a name
    past 255 bytes is the DID's SHA-256.
  - **3a** (K3.1), the BFF client and the net primitives, with the test
    doubles every later service uses (`MockTransport`, `FakeRepoAgent`).
    The differential run found that the JS strips one `?` from the search
    it is handed, so an address whose query starts with a `?` of its own
    read a different DID; the port now cuts the search out of the URL's
    own text. The reviews found that a sign-in kept the previous session's
    sign-in reason and offline flag where the web's return is a fresh page;
    that sign-out cleared the client after its logout request, wiping a
    session signed in while that request was in flight (it clears first
    now); and that a request with no answer carried the platform's own
    error words, which differ by OS and language and feed the sign-in
    words' rules (fixed English words now). The test doubles' self-tests
    report three expected "known issues".
  - **2c** (K2.4). Leveling, datasets, the journal and games. `XPWeights`
    is the one XP table, key for key with `leveling.js#XP` (the SQL view
    `trackerapp_levels` mirrors the same weights, so a change to one is a
    change to three), and the badges are data (a stat and a threshold)
    that the referral ladder can read. The reviews found only gaps in the
    tests: a journal name's vector was looser than the web's own bench,
    and nothing pinned the yes/no reading of a scorecard cell (`>= 1`),
    so two changed thresholds went unnoticed until the cases were added.
  - **2f** (K2.3). The check-in model, queue, streak and the occurrence
    merge, compared against the JS in six zones (Santiago twice, around
    the two days its clocks change at midnight). The reviews found the
    streak quadratic: it walked back period by period and kept the weeks
    it had used in a list where the JS uses a `Set`, so 500 years of
    Sundays took 16.5 s (the JS 1.9 s) and the year-9999 Santiago cases
    never finished. Each period is now judged once (500 years in 0.24 s,
    the same answers). The queue still asks a tracker that Apple Health
    fills in, because `logsItself` landed after 2f began: its one call is
    marked for K2.10b, which switches it.
  - **3c** (K3.1). The public hosts and the AppView client: the host
    overrides, the public AppView, the identity resolver and the PostgREST
    query builder, compared against the JS and the installed
    `postgrest-js`. The reviews found three things. A DID document whose
    `service` was not a list read as "missing" where the web reads
    "failed". The PLC directory's list answers came back as an empty
    object. And a page nested past 64 levels became an error, though the
    web reads it. Now an unreadable document fails as the web's does,
    the directory's answer comes back as sent, and a deep page keeps the
    rows within the limit and leaves out the rest. Larger runs, not
    committed, agreed on 3,646 identity cases and 6,449 queries.
  - **3i** (K3.3). The outbox with its JSONL log, the load journal, the
    snapshot's coding and its cache. The reviews found that a batch of
    writes torn mid-append could come back part-queued after a relaunch,
    where IndexedDB's `addOps` is all or nothing: a batch is now one log
    line, replayed whole or not at all (a cut at each of 631 byte offsets
    was tried). A failed backup-exclusion mark had lost that snapshot write
    and was never tried again; the mark is now its own step, retried on
    the next launch. And two DIDs that differ only by canonical
    equivalence had shared one cache entry: entries are keyed by the
    DID's bytes now, as the file names are.
  - **2i** (K2.5 to K2.7). The readers that need only the leaves: the
    agent instructions (byte for byte with the web's template), the spec
    lines' writer and parser, the one-tap row action, the connection form
    and the chart models. The spec parser matches the JS's regular
    expressions by hand over UTF-16 code units, since
    `NSRegularExpression` differs from V8 in `(?i)`, `\s` and `\b`. The
    reviews found one major issue: the connection form drew row ids from
    a random source by default, against C-31, so its nine functions now
    take the id source as a required parameter. They also found the
    hand matcher quadratic on long runs of spaces (now linear: 30,000
    spaces read in about 1.5 s in a debug build), and that the reviewer's
    own proposed fix for powers of ten was wrong: V8's `10 ** n` is one
    ulp off the nearest double for 36 values of n up to 308, so the port
    keeps V8's table and a fixture holds n from 0 to 330 to it.
  - **2t** (K2.9). A game match's state, a Cricket turn, the photo viewer
    and the clock's words, compared step by step against the web's real
    hooks run under a small React. The reviews found that
    `lastCategoryFor` (the category a clock starts in) was ported nowhere
    and owned by no unit; it is now in `ClockWords`. They also found that
    one shared match state made the page's top, its foot and the match
    sheet wait on each other's writes, where the web gives each part its
    own busy flag and keeps the discard Undo app-wide; the two now live
    apart, and a fixture replays three real hook instances across closing
    and reopening the page. A deleted round's Undo compared rounds with
    Swift's `==`, which treats two Unicode spellings as one; it now
    compares their bytes, as the JS's string equality does.
  - **3b** (K3.1). The sign-in state machine over a `WebAuthenticator`
    protocol, which completes K3.1. The reviews found one major issue: a
    sign-in over the same signed-in account (the Sign in prompt after a
    session lapsed) asked nothing of the store or the spaces again, where
    the web's sign-in is a new page that flushes, loads and asks about
    spaces afresh. The session now tells its coordinator when the same
    account signs in again, and unit 3p's sign-out coordinator answers by
    refreshing both. A sign-in also forgets the clock refusal and its
    60-second window, as a new page does, and sign-out now clears the
    session before the device's clean-up rather than after it. Four
    places in specs 11 and 13 still described the old `login` and
    `logout` calls; they are corrected.
  - **2j** (K2.5). The tracker draft: `TrackerDraft` with `Drafts` and
    `DraftLimits`, the one place a new tracker's fields are made. The
    reviews found seven minor issues and no major one. A quick pick that
    rounds to -0 read back as "0" where the web prints "-0", because the
    Swift went through JSON, which writes -0 as 0; it now formats the
    value it kept. Two extensions sat in the wrong files and a scale
    clamp was written twice. Spec 05 had asked for a three-state link on
    a step row; a read of every JS path that makes a row found none that
    needs it, so a plain optional stays and the spec says why. A finish-by
    date that V8 rolls over (31 April) or reads in part is left out, and
    05 now records that deviation.
  - **2g** (K2.2, K2.4, K2.5, K2.8). The knot three specs lean on:
    projects and their steps, completions, the head of a tracker's page,
    own records, kept days and feed items, with the first two number
    voices of `Readings`. The reviews found one major issue: the kept-day
    readers filtered every entry again for each day they judged, so a
    ledger over 2,000 daily entries took about 390 ms in a release build.
    Entries are now grouped by day once (14 ms at the same size), and a
    test over 3,000 days holds the time down. They also found that a feed
    item dropped a `value: null` the web keeps; that matters because a
    range of 0 to 5 counts a null value as kept and a missing one as not,
    so the item now carries the difference. A second round found a helper
    2i had left for this unit in the chart models; it now lives in
    `Readings`.
  - **3j** (K3.3). The store's pure load and leak logic (the leak rule,
    the local overlay, the clock's resolution, the space merge, the
    auto-entry diff) and the device stores that read Phase 2 types; with
    3h and 3i it completes K3.3. The reviews found two major issues. The
    share request had no `firstRun` flag, so the store could not open a
    tracker's first auto-share as a preview, as the web's composer does;
    it has one now. And the overlay re-sorted a tracker's whole entry list
    for every queued write, so 2,000 queued writes over 2,000 entries took
    3.3 s in a release build; each list is now indexed once and sorted
    once (13 ms), and a fixture of drawn cases checks it still gives the
    JS's order, ties included. A check-in id spelled two Unicode ways is
    one id here where the web keeps two; the app only makes ASCII ids, so
    that is written down as a deviation rather than changed.
  - **3d** (K3.2). The services the store writes through: `TrackerService`
    with its per-project write chain, `ConnectionService` and `PostService`,
    each replayed call for call against the web's services (16,000 calls
    in the larger run). The reviews found five minor issues and no major
    one. Three of the card image's failure paths (a 404 or 500 answer, a
    fetch that throws, an empty content type) had no test; they have rows
    now. Ticking a step in a project whose steps hold a null wrote the
    project, where the web throws and writes nothing; it now throws. The
    connection preview read up to 4,000 records on the caller's actor,
    and two shared test doubles sat inside suite files. Two tracker URIs
    spelled two Unicode ways share one key in the entries map here, which
    the web keeps apart; no ASCII URI is affected, and it is written down.
  - **2k** (K2.6). The boards: the Trackers list's groups (by check-in and
    by folder) and the dashboards with their tiles. The reviews found one
    major issue: editing a chart could not clear its name, because a
    blank name was left out of the write, where the web's merge with
    `title: undefined` removes it; the chart's fields are now a patch
    that can remove a key, and a test clears "Run km" back to "Run". A
    tile's goal rate copied its history again for every period it judged;
    it now grows one list, though at 3,000 daily entries it still takes
    about 0.45 s in a release build against the web's 67 ms, since the
    goal engine reads every entry on each call. A tracker Apple Health
    fills in is listed in its check-in's group but not counted as still
    to ask (C-8).
  - **K2.10b** (K2.10). The Apple Health words and flows: `HealthWords`,
    `HealthLinkFlow`, `HealthJoinConsent` and `HealthReview`, which
    completes K2.10. The three reviews found one blocker and nine major
    issues, several of them the same issue seen twice. At a copy step
    that takes over from another device, Keep on this iPhone turned
    copying off for every device and could delete that device's copied
    entries; it now keeps the record's choice and leaves copying held
    here. A change that stopped saving and copying at once showed only
    the stop-saving step; it now has its own step, whose words are the
    builder's (25 §4.3 asks for the parts that apply but gives no
    combined title), so they want the owner's eye. The Join box named
    today for a challenge already under way, though the consent copies
    from its first day; with copying switched off it still offered the
    consent; and joining from a device where copying is held would have
    moved the other device's start. Each is fixed with a test. The
    blocker: the check-in queue now takes this device's Health state, so
    2k's board groups were changed to pass it, and 2h2's check-in flow
    must do the same when it lands.
  - **2i2** (K2.5 to K2.7). The readers that read a project or an
    occurrence: a tracker's settings summaries (`TrackerSettings`), the
    CSV and JSON exports (`ExportData`, matched byte for byte with the
    web's files) and Home's "let go" (`HomeLetGo`). The reviews found one
    blocker and three major issues. A rollup's description left a `*` or
    `/` inside a field's own label alone, where the web turns every one
    into × and ÷ ("Speed (km/h)" reads "Speed (km÷h)" there); it now does
    the same. The export wrote each record with a `collection` key and
    without `cid: null`, which is not the shape the web store holds; it
    now writes the web's shape. The export functions read the clock in
    hidden defaults (C-31); they now take the time. One web vector, the
    let-go route row of 05 §5.8, waits for 2h2's check-in flow.
  - **2h2** (K2.3). The check-in card's words and decisions
    (`CheckinFlow`): each card's kind and question, the quick picks, the
    week's figures, the order a check-in asks in, which occurrence a
    check-in opens on, and the summary. The reviews found seven minor
    issues and nothing larger. The run of kept days behind a yes/no card
    scanned a list once per day it stepped back, so a 3,000-day run took
    5.1 s in a debug build; it is one lookup per day now (0.1 s). The
    differential cases compared two readings with the dots and commas
    taken out, which hid number formatting; they compare exactly now. A
    question cut short through an emoji lost the space before it. The
    verifier sent one test back for a tolerance looser than the spec's
    exact figure. It could not land on its own: K2.10b had changed the
    check-in queue to take this device's Health state, so the coordinator
    merged the two by hand, passing that state to the queue and dropping
    the interim filter. Opening a check-in on the sample account takes
    about 30 ms in a debug build, because the check-in model reads every
    record several times; that is noted for the screens' view models.
  - **2l** (K2.8). Who can like and reply (`Engagement`), challenges
    (`Challenge`, `ChallengeReadings`), groups and their boards (`Groups`,
    `GroupsJoin`, `GroupsDraft`), a challenge's edit (`ChallengeEdit`)
    and the notes (`GroupsNotes`), built by two builders. About 1.47
    million seeded cases were compared with the web's own modules and
    none differed. The reviews found five minor issues, all fixed. The
    tests compared the copy with every comma and full stop taken out, so
    the code's own punctuation went unchecked; they now forgive only what
    ICU versions disagree on in a date (the kind of space, `Sept`, and
    en-GB's comma after a weekday). Reading a record's date the way the
    web's `new Date(x)` does had two copies; it is one shared function
    now. The notes kept on the device can now be saved and read back. A
    challenge's start and end are read in the device's time zone, as the
    web reads them, so `lifecycle` takes the calendar. One question for
    the owner when New challenge is built: the web offers a tracker that
    is linked to another app as a challenge's source, so a tracker this
    device fills from Apple Health would be offered too.
  - **3k** (K3.4). The `TrackerStore` core, built by two builders: its
    state and `init`, the outbox drain with its refused writes and the
    one dropped-write toast, the load (the seventeen reads, the
    fallbacks when one fails, the early preferences, the journal's
    overlay), connectivity and the foreground resync, the running clock
    and time sessions, and a DEBUG preview of the services. Calls into
    later units (the occurrence merge, auto-share, connected trackers,
    the pending referrer, Apple Health) are marked where they go and
    left for those units. A fixture of 47 sequences runs the web's own
    store beside the Swift step by step. The reviews found one major
    and six minor issues (two reported twice). Stopping or starting a
    clock with a time before the running clock's start threw that clock
    away; it now keeps running. A cold start ignored a queued clock
    start or stop. A resync's timestamp was set late, so a foreground
    check in the same moment started a second load. A resync whose
    drain could not clear a refused write still loaded, where the web
    stops; it now stops too, so with failing storage and no snapshot the
    boot screen waits for the next resync (the web's behaviour, kept on
    purpose). One deliberate difference from the web is recorded in 02:
    a write that lands after a sign-out changes nothing else. The second
    round fixed a test, not the store: 2k's speed check timed the wall
    clock and failed when the machine was busy; it reads CPU time now.
  - **2j2** (K2.5). The tracker form (`TrackerForm`): every export of
    the web's `trackerForm.js`, from the kinds New tracker offers through
    the settings patch, which writes only what changed and holds locked
    keys to the stored record. Three fixtures, about 5,300 rows, run the
    web's own module beside the Swift. The reviews found two major and six
    minor issues. The kind list could not be saved with the app's
    navigation state and lacked the Apple Health kind 00 requires; both
    are fixed, and the Health kind is offered by nothing yet (its card
    comes with N6.3b). Reading a stored tracker into a draft took any
    colour value as a name and treated canonically equal column keys as
    one; both now follow the JS. A project step whose stored link is not
    text reads as an unlinked step, a narrowing recorded in 05. The
    preview tile rows of check-tracker-form wait for 2k2's `BoardTiles`.
    The land stopped once: after 3k came in, the snapshot cache's tests
    failed in the full run, because their 20-second wait for a
    background write was too short on a busy machine (alone they pass
    in 3 s). The coordinator gave those waits two minutes, as the other
    suites' are, and landed the unit by hand: 2,509 tests pass.
  - **2g2** (K2.2). Every reader of the web's `readings.js` (`Readings`):
    a tracker's reading, the running total, an entry's words, not yet
    today, a solo figure, the week's number figures, the quick input and
    the picker's bounds, and what a number write stores. Four fixtures run
    the web's module beside the Swift, in London and Santiago; a larger
    run of about 99,000 comparisons matched. The reviews found five minor
    issues. An input method stored as something other than text (a list
    that spells a word) was read as that word, where the web's `===`
    reads it as none; a rating label that is truthy but spells nothing is
    now read as the web reads it; a write past what an Int64 holds no
    longer traps. One finding asked for a ruling: a `both` Apple Health
    link gets no quick input, though 25 §9.5 step 8 lets hand input
    through on the syncing device where saving is allowed. That decision
    needs Apple Health's authorization status, so unit 3p builds one
    predicate every input surface takes (recorded in 25 §9.5); until
    then no hand input, which is right while nothing can save it. The
    same input-method reading is still loose in `Kept` and `OneTap`, on
    values the lexicon does not allow; noted for 2k2. With 2g2, K2.2 is
    done.
  - **2h** (K2.3, K2.4). Time tracking and the clock's memory
    (`ClockMemory`, `TimeTracking`, `TimeEntryForm`), then a check-in's
    setup (`CheckinSetup`) and the reminders (`Reminders`), by two
    builders, with eleven fixtures from the web's own modules and a
    parity suite against the backend's push schedule. A tracker Apple
    Health fills in is never asked in a check-in and says why in its own
    words (`HealthWords.checkinSetupWhy`). The reviews found six minor
    issues, all fixed: the setup's random-walk test drew its numbers as
    exact integers where the web's generator loses digits as a double;
    04 described the reminder plan in words 00 C-12 had replaced; two
    narrowings and some file rows were not written down; and a third
    copy of the web's `new Date(x)` now uses the shared one. Two
    `SessionRow` types met on merge (2h2's and 2h's); 2h's is
    `TimeSessionRow` now. One thing for the owner, in the web app: a
    check-in window that ends at 24:00 is drawn up to midnight by
    `checkin.js`, but `reminders.js` refuses that time and sends the
    default window, so a web push can land at other moments than the
    app shows. The coordinator checked the JS: `parseClock` reads
    "24:00" as 1440 on purpose and `cleanClock` drops anything from 1440
    on. No web control writes 24:00 and the window stays on the device,
    so today only a stored value reaches it; it matters if the iOS
    window picker offers midnight as an end (11's setup screen should
    not, or the web should accept it). The port keeps both as the web
    has them, pinned by a test. With 2h, K2.4 is done.
  - 3f (the social reads) landed by its lane (a7397d1, 2,700 tests).
    Bluesky profiles and search, Friends' follow lists, levels and the
    level cache, Discover, referrals, reports and supporters, each
    replayed request by request against the real JS modules run on a
    scripted fetch. A failed level read is not cached (03 §3.8 said it
    was; the JS and 13 §5.2 do not). A report whose body has a `code`
    that is not text reads as a plain error, as the web's `===` does.
    One deliberate difference: a report note cut at 1,000 UTF-16 units
    inside an emoji drops the lone half, where the web sends it and the
    save then fails, so the iPhone saves a report the web would not.
  - 3l (the entry actions, selectors and milestone moves) landed by its
    lane (babe347, 2,763 tests), which finishes K3.4. Every number,
    counter, toggle, list, dataset and game writer refuses first when no
    one is signed in, and the steps of 6,249 random action sequences match
    the web's store. The review made the writers take the typed values
    00 C-7 binds (a `GameResult`, a `GameRound`, `[FieldValue]`,
    `TrackerVisibility`) and made a nil note or title clear the field
    rather than write the word "null". Left for later, each marked where
    it goes: auto-share (3o), the device's Apple Health state in the
    refusals and the Health selectors (3p), and the project actions that
    call the new milestone moves (3n). One kept web quirk: a toggle day
    stored as "1" or `true` reads as done when tapped (and the tap clears
    it) while the page's readers show it as not done; no writer makes
    such a day.
  - 3e (the remaining services) landed by its lane (8a385d5, 2,826
    tests): `SpaceService` with its support cache, `ImageService` (photo
    and avatar uploads, and the blob addresses), the Bluesky profile probe
    for first run, and `LiveStoreServices`, which joins the services to
    the store and sorts what they read as the web's loaders do. K3.2 now
    waits only on 3g. The space reads replay the real `spaceService.js`
    in 212 scripted cases; the one listed difference is that a
    bundle's failed reads are named in read order where the web names
    them in the order they failed, which only the network decides. The
    review found a test that waited on the wall clock and failed when a
    full run stalled for two minutes; it now waits on the requests
    arriving instead, and the shared test waits were lengthened to ten
    minutes for the same reason (a passing wait still returns at once).
  - 2o (the share text) landed by its lane (a1a062e, 2,876 tests): the
    post words for a log, a challenge invite, a chart, a report and the
    check-in summary, the composer's checks (a payload that names a space
    is refused before anything else), the share triggers and the log
    figure, each matched against the web's modules over 28,354 rows in a
    larger scratch run. The review made the log figure read one time zone
    throughout, where it had taken three calendars that could disagree.
  - 2n2 (Home, then first run) landed by its lane (1733ebb, 2,932
    tests): `HomeModel` (the check-ins ranked and described, catch-up
    cards, today's trackers, the week ledger, friends today, the
    challenge line) and `FirstRun` (the check-in plan, the seeded
    trackers and the writes). Every check-home vector passes over the
    preview account, and 1,800 drawn home states and 2,000 drawn plans
    match the web. A tracker that only this device links to Apple Health
    leaves the check-in queue and reads "automatic", as C-8 says. One
    addition no spec placed: first run keeps Apple Health picks out of
    every check-in and says so after the "stays on Trackers" line (25
    §3.1); 11 §9.3 may want to say that the setup step passes the Health
    step's picks.
  - With usage running low, three units were stopped mid-run and none of
    their work was pushed: 2k2 (built and reviewed; its fixer had begun),
    3g (its first builder was finishing) and 2m (just begun). Each starts
    again from its plan entry; nothing of theirs is in the tree.
  - Three times this day a usage limit stopped every lane mid-unit, the
    third time moving the session to another model. A stopped
    step runs again on resume; a fixer that was cut off mid-edit leaves its
    changes in the worktree, and the brief now tells the next one to read
    that diff and re-check every finding.
