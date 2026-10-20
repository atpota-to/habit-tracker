# The iOS app (SwiftUI, iOS 27)

A complete native port of the web app (Concept D) to iPhone and iPad, plus
four things only the native app has:

- **Apple Health**, synced both ways with trackers (20-healthkit.md).
- **App Intents**: Shortcuts, Siri phrases, Spotlight, a Control Center
  control, home-screen widgets and a Live Activity for the running timer
  (21-appintents-siri.md).
- **Apple Intelligence** through the on-device Foundation Models framework:
  log in words, a tracker from a sentence, weekly reflections and the like,
  always as suggestions you confirm (22-foundation-models.md).
- **Check-in reminders** as local notifications, so check-in times never
  leave the device (decision A5).

**Status (2026-10-20): specs only. No Swift code has been written yet.** The
specs were written from the web app's source in full, then each one was
checked against that source (and against Apple's documentation for the
research files) and corrected in place: about 5,600 claims checked and about
250 corrections. Every spec ends with its own verification log.

## Next session: start here

1. Read `port/00-conventions.md` §0 to §3 (about 1,000 lines). It is
   **binding**: where any other spec disagrees, it wins. It fixes the
   repository layout, the targets and identifiers, the core types, which spec
   owns every file (§4), the renames (§5), the concurrency rules (§6) and 82
   cross-spec rulings (§7).
2. Read this file's [Mac setup](#mac-setup) and do Phase 0.
3. Take the first unchecked item in the [build plan](#build-plan). Each item
   names the spec sections it builds from; read those sections and the JS they
   cite before writing Swift. The JS is the ground truth for behaviour, the
   artboards (`docs/design/artboards/png/`) for looks.
4. Never block on an open owner question: `00-conventions.md` §8 (I-1 to I-41)
   gives each one a default the build proceeds on.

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
| `port/10-design-system.md` | Tokens in light and dark, the seven labels, type, shape, motion, icons, accessibility, every primitive as a SwiftUI view |
| `port/11-screens-home-checkin.md` | Shell, gate and router; Home; the check-in and its summary; check-ins and reminders; the log sheet; first run; landing; sign in |
| `port/12-screens-trackers.md` | Trackers list and board, folders, custom boards, a tracker's page and each substrate's parts, settings, New tracker |
| `port/13-screens-social-you.md` | Friends, profiles, moderation, notifications, groups and challenges, leaderboard, achievements, You, Settings and its sheets |
| `port/20-healthkit.md` | HealthKit on iOS 27, the two-way sync engine (echo-proof), the type mapping, privacy and App Review |
| `port/21-appintents-siri.md` | App Intents on iOS 27, entities, the intent set, App Shortcuts and Siri phrases, Spotlight, widgets, controls, the Live Activity |
| `port/22-foundation-models.md` | Foundation Models on iOS 27, the features, schemas and tools, errors, fallbacks when the model is unavailable |
| `port/23-swiftui-xcode27.md` | Xcode 27.1 / Swift 6.4 facts, the XcodeGen `project.yml` (validated with XcodeGen 2.46.0), Swift 6 pitfalls, the SwiftUI APIs the port uses |

Each screen spec quotes every user-visible string verbatim and lists the
store actions and utils a screen calls; each data spec ends with test vectors
computed by running the JS.

## Architecture in one page

Fixed in `00-conventions.md` §0 (A1 to A6):

```
ios/
  project.yml                 XcodeGen spec (source of truth) -> Tracker.xcodeproj (committed)
  Config/                     xcconfigs (backend URL, Supabase URL + anon key, web origin), plists, entitlements
  Tools/                      Node generators: tokens, icons, presets/emoji JSON, test fixtures
  Packages/TrackerKit/        one SwiftPM package
    TrackerKit                the core: models, utils, network, services, store. Foundation +
                              Observation only, so it builds and tests on Linux too
    TrackerIntents            App Intents, entities, snippets, Live Activity attributes
    TrackerIntelligence       Foundation Models types, tools, sessions
  Tracker/                    the app: App/ DesignSystem/ Screens/ Platform/ Resources/
  TrackerWidgets/             widgets, the Control Center control, the Live Activity
```

- **Records** are stored as raw JSON with typed views over them, so fields
  the web app writes and the iOS app doesn't know survive a round trip.
- **The store** is one `@MainActor @Observable TrackerStore` with the web
  store's action names, the same outbox keys (`did::collection::rkey`), the
  same retry and drop rules, and a JSON snapshot for an instant cold launch.
  Offline works exactly as on the web.
- **Sign-in goes through the existing BFF.** `ASWebAuthenticationSession`
  opens `/oauth/login`; the callback returns to
  `to.atpota.tracker://oauth/callback` with the BFF session token, which is
  kept in the Keychain (App Group access group, so intents and widgets can
  call the API). The app never holds OAuth tokens.
- **Nothing else on the server changes.** The lexicons, the AppView tables
  and every endpoint are reused as they are, except the native redirect
  (below).
- Bundle id `to.atpota.tracker`, widgets `to.atpota.tracker.widgets`, App
  Group `group.to.atpota.tracker`. The display name reads
  `$(TRACKER_DISPLAY_NAME)` (default "Tracker") until the app has a name
  (I-2, D-14).

### The one backend change

Custom-scheme URLs have the origin `"null"`, so the current
`isAllowedFrontend` origin check can't be extended to the app. 03 §2.5
specifies `NATIVE_REDIRECT_URIS`, an exact-match allowlist with an
opaque-origin guard, the callback change, and the Node tests to add
(03 §5.15, `backend/scripts/check-native-auth.mjs`). Deploy it with
`NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback` before testing
sign-in from the app.

## Mac setup

Requirements (23 §2): **Xcode 27.1 or later** (ships Swift 6.4; Xcode 27.2
RC is out), macOS Tahoe 26.6+ on Apple silicon, the iOS 27 simulator runtime
(`xcodebuild -downloadPlatform iOS`).

```sh
xcrun swift --version            # expect Swift 6.4.x
brew install xcodegen            # 2.46.0; the project format the specs use
brew install node                # 22.x, for ios/Tools and the JS check scripts
pip3 install fonttools           # to make the static font files
```

Work in a **Claude Code Desktop local session** with this repo as the project
folder: its iOS Simulator pane lets Claude build, launch, tap through and
screenshot the app. Cloud sessions can't reach a simulator.

**Fonts.** iOS needs static TrueType files (10 §4.1). Make them from the
variable fonts in `google/fonts`:

```sh
mkdir -p ios/Tracker/Resources/Fonts ios/Tracker/Resources/Licenses && cd ios/Tracker/Resources/Fonts
base=https://raw.githubusercontent.com/google/fonts/main/ofl
curl -fsSLo Gabarito-VF.ttf "$base/gabarito/Gabarito%5Bwght%5D.ttf"
curl -fsSLo RethinkSans-VF.ttf "$base/rethinksans/RethinkSans%5Bwght%5D.ttf"
curl -fsSLo ../Licenses/Gabarito-OFL.txt "$base/gabarito/OFL.txt"
curl -fsSLo ../Licenses/RethinkSans-OFL.txt "$base/rethinksans/OFL.txt"
for w in 700:Bold 800:ExtraBold; do
  fonttools varLib.instancer Gabarito-VF.ttf wght=${w%%:*} --update-name-table -q -o Gabarito-${w##*:}.ttf; done
for w in 400:Regular 500:Medium 600:SemiBold 700:Bold 800:ExtraBold; do
  fonttools varLib.instancer RethinkSans-VF.ttf wght=${w%%:*} --update-name-table -q -o RethinkSans-${w##*:}.ttf; done
rm *-VF.ttf
```

This was run in the Linux session to check it. The PostScript names come out
as `Gabarito-Bold`, `Gabarito-ExtraBold`, `RethinkSans-Regular`,
`-Medium`, `-SemiBold`, `-Bold`, `-ExtraBold`, matching 10 §4.1. Rethink
Sans's digits are already fixed-width. Gabarito's are proportional, but the
font has `tnum`, so big numbers in Gabarito need `.monospacedDigit()`.

**Config.** Copy `ios/Config/Local.xcconfig.example` to `Local.xcconfig`
(gitignored) and fill in `TRACKER_BACKEND_URL`, `TRACKER_SUPABASE_URL`,
`TRACKER_SUPABASE_ANON_KEY` and `TRACKER_WEB_APP_URL`: the same values as the
web app's `VITE_*` settings. In an xcconfig, `//` starts a comment, so write
URLs as `https:/$()/host` (00 §1.4).

**TrackerKit on Linux.** The core package also builds and tests on Linux with
the Swift 6.4.1 toolchain, so data-layer work can run in a cloud session in
parallel with UI work on the Mac. To give cloud sessions the toolchain, add
this to the cloud environment's setup script:

```sh
curl -fsSL https://download.swift.org/swift-6.4.1-release/ubuntu2404/swift-6.4.1-RELEASE/swift-6.4.1-RELEASE-ubuntu24.04.tar.gz | tar xz -C /opt
ln -sf /opt/swift-6.4.1-RELEASE-ubuntu24.04/usr/bin/* /usr/local/bin/
```

XcodeGen 2.46.0 also builds and runs on Linux (`swift build -c release` in a
clone; set `USER`), so `project.yml` can be regenerated there too.

## How each item is built

The same method as the web build (`docs/design/plan.md`): for each item, a
builder, then two reviewers (looks and accessibility; behaviour and data),
reading the code and the simulator screenshots, then a fixer, then a
verifier. Commit and push after every item.

**Done means:**

- It builds with **no warnings** under Swift 6 strict concurrency. The app
  and widget targets default to `MainActor` isolation (00 §6).
- `swift test` passes for `TrackerKit` on macOS and on Linux, with the item's
  test vectors ported from its spec's test-vector section (the JS check
  scripts' assertions).
- A screen has been run in the simulator on an iPhone and an iPad, in light
  and dark. It has been compared with its artboard PNG, and any deliberate
  difference is noted in its spec.
- VoiceOver reads it sensibly, it holds up at the largest Dynamic Type sizes,
  and its touch targets are at least 44pt (10 §8). Offline behaviour matches
  the web.
- The box below is ticked, with the PR number and a line in the session log.

## Build plan

Order: the core first (it is testable without a simulator), then the shell,
then screens, then the native-only features. Items in Phases 1 to 3 can run
in parallel with Phase 4 once the core types exist (K1.2).

### Phase 0 · Setup

- [ ] **S0.1** Mac setup above; confirm `xcrun swift --version` is 6.4.
- [ ] **S0.2** Scaffold `ios/` exactly as `00-conventions.md` §1: the tree,
  `Package.swift` (§1.2), `project.yml` (23 §4.3 with §1.3's edits),
  `Config/` (§1.4), the plists and entitlements (§2), `.gitignore` additions.
  Empty targets build; `xcodegen generate`; commit the generated project.
- [ ] **S0.3** Fonts and licences (above), the asset catalog, a placeholder
  app icon, `UIAppFonts`, and the DEBUG launch check of the PostScript names
  (10 §4.1).
- [ ] **S0.4** `ios/Tools/` generators and their committed outputs (00 §1.1:
  tokens, icons, preset and emoji JSON, test fixtures).
- [ ] **S0.5** Backend: `NATIVE_REDIRECT_URIS` and its tests (03 §2.5,
  §5.15), deployed.

### Phase 1 · TrackerKit foundation

- [ ] **K1.1** `Util/Core`, the JS-semantics helpers: `JSCalendar`,
  `jsRound`, `toFixed`, `Number#toString`, text length units, form URL
  encoding, compare (00 §3.10; 01 §3.6; 04 §2.0; 06's `JSText`).
- [ ] **K1.2** Model: `JSONValue`, lenses, `RepoRecord`, `RecordPatch`,
  enums, defs, records, kinds, spaces, collections (00 §3.1–3.4; 01 §4). Add
  lexicon round-trip tests (01 §6).
- [ ] **K1.3** Ids: SHA-256, base32, TID, deterministic rkeys, `SpaceURI` and
  the leak-rule helpers (01 §3.3, §6).
- [ ] **K1.4** `DesignTokens` (generated) and the contrast tests ported from
  `check-tokens.mjs` (10 §3, §13).

### Phase 2 · TrackerKit utils

Pure ports, in each spec's port order (04 §4, 05 §4.2, 06 §4), each with its
spec's test vectors.

- [ ] **K2.1** Dates, durations, number formats, labels (04).
- [ ] **K2.2** Goals, metrics, analytics, the rollup parser, readings (04).
- [ ] **K2.3** The check-in model, flow, merge, setup, and the reminder
  planner (04; 03 local reminders).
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

### Phase 3 · Network, services, store

- [ ] **K3.1** Net: transport, encoding, `BFFClient`, the `AuthSession`
  state machine, the repo agent, the PostgREST AppView client, public
  Bluesky, the identity resolver (03 §3), with fake-HTTP tests (03 §5).
- [ ] **K3.2** Services and `LiveStoreServices` (03 §3).
- [ ] **K3.3** Store foundations: leaf stores, the outbox and its JSONL log,
  snapshots, the pure store logic (02 §4 steps 1–5).
- [ ] **K3.4** `TrackerStore` core and the entry actions (02 §4 steps 6–7).
- [ ] **K3.5** Trackers, projects, folders, challenges, social, dashboards,
  singletons, check-ins (02 §4 steps 8–10).
- [ ] **K3.6** Spaces, connections, auto-share, notifications (02 §4 steps
  11–13).
- [ ] **K3.7** The widget snapshot, the intent inbox and the Health overlay
  (00 §3.17).

### Phase 4 · App shell and design system

- [ ] **A4.1** Tokens in SwiftUI: colours, through a `nonisolated` dynamic
  provider (00 §6.4); type with Dynamic Type; metrics; shapes (10 §3–5).
- [ ] **A4.2** Every primitive, plus a DEBUG gallery screen (10 §9, §11).
- [ ] **A4.3** App: the composition root, the gate, the phone `TabView` and
  iPad `NavigationSplitView`, the router and deep links, toasts, sync status,
  the running-clock accessory, theme (11 §1–2).
- [ ] **A4.4** Sign in, create an account, the landing, not found, and the
  Keychain token store (11 §10–12; 03 §3).

### Phase 5 · Screens

- [ ] **A5.1** Home (11 §3).
- [ ] **A5.2** The check-in and its summary (11 §4–5).
- [ ] **A5.3** Check-ins, one check-in's setup, local reminders (11 §6–7).
- [ ] **A5.4** The log sheet and the journal composer (11 §8).
- [ ] **A5.5** First run (11 §9).
- [ ] **A5.6** Trackers list, folders, board, iPad inspector (12 §2–4).
- [ ] **A5.7** Custom boards and charts (12 §5–6).
- [ ] **A5.8** A tracker's page, each substrate's parts, someone else's
  tracker (12 §7–9).
- [ ] **A5.9** Tracker settings (12 §10).
- [ ] **A5.10** New tracker: the four steps and the one page (12 §11).
- [ ] **A5.11** Friends, the activity page, people search, Discover (13 §2).
- [ ] **A5.12** Profiles, report and block, notifications (13 §3–5).
- [ ] **A5.13** Groups, challenges, Start something together, leaderboard
  (13 §6–9).
- [ ] **A5.14** You, achievements, edit profile (13 §10, §13, §15).
- [ ] **A5.15** Settings and its sheets, invites and referrals, private
  spaces, blocked accounts (13 §11–12, §14, §16–17).

### Phase 6 · Native only

- [ ] **N6.1** Widgets, the Live Activity for the running timer, the Control
  Center control (21 §10–11).
- [ ] **N6.2** App Intents and entities, App Shortcuts and Siri phrases,
  Spotlight, onscreen awareness, the focus filter (21 §5–9, §12–15).
- [ ] **N6.3** HealthKit: authorization, Health to tracker, tracker to
  Health, the sync engine and background delivery, the settings section and
  its consent (20 §2–11; decisions I-12 to I-16).
- [ ] **N6.4** Foundation Models: the availability gate, log in words, a
  tracker from a sentence, the weekly reflection, check-in note starters,
  chart readings, photo alt text (22 §11–16; decisions I-17 to I-20).

### Phase 7 · Finish

- [ ] **F7.1** Accessibility: a VoiceOver pass, the largest Dynamic Type
  sizes, `performAccessibilityAudit` on every screen, reduced motion
  (10 §8, §11).
- [ ] **F7.2** Shots of every screen on iPhone and iPad in light and dark,
  compared with the artboards; offline, "coming online" (AppView dark) and
  spaces states.
- [ ] **F7.3** App Store readiness: privacy manifests, usage strings, an
  entitlements review, App Review notes for HealthKit (20 §8) and supporters
  (I-6), a TestFlight build.

## Decisions for the owner

`00-conventions.md` §8 lists 41 (I-1 to I-41), each with options and the
default the build uses until you answer. These change the most:

- **I-12, I-13 Apple Health and the public record.** Tracker records are
  world-readable on the PDS and the firehose, and Apple restricts disclosing
  HealthKit data. Default: Health values show on the device as an overlay,
  and are published only after you consent for that tracker. Sensitive types
  are never published. Your own entries can be written into Health freely.
- **I-6 Supporting the app on iOS.** App Review 3.1.1 rules out the Stripe
  checkout. Default: hide every purchase path, and show existing supporters'
  status read-only.
- **I-17 Which Apple Intelligence features ship.** Default: only opt-in
  suggestions, nothing that needs a new artboard.
- **I-2 The app name** (D-14) and **I-1 the not-encrypted sentence** (D-8),
  both open on the web too.
- **I-25 The tab bar.** Default: the native iOS 27 glass tab bar and
  toolbars, with Concept D's flat look for the content.

## Known risks (check these first in Xcode)

Things the research could not confirm without Xcode. Each spec's
"uncertain" or "[unverified]" notes have the full list.

- **App Intents from a Swift package.** If Xcode 27 doesn't extract intent
  metadata from the `TrackerIntents` package target, move the same sources
  into an Xcode framework target (00 §7 C-40; 21 §17).
- **`HKStatisticsCollectionQueryDescriptor` on iOS 27.** There is a forum
  report of empty day buckets. 20 §1 and §5 give a per-day
  `HKStatisticsQueryDescriptor` as the fallback.
- **The on-device model's context size** is 4,096 tokens in the docs but
  8,192 in a WWDC26 code sample. Read `contextSize` at runtime and design
  every prompt for 4,096 (22 §2).
- **Swift 6.4 isolation pitfalls** reproduced on Linux: a closure written in
  `MainActor`-default code crashes if a framework calls it off the main
  thread (`UIColor(dynamicProvider:)`, font registration); a `Codable` type in
  a `MainActor`-default module can't be decoded off the main actor; `@State`
  is now a macro (23 §5, 00 §6.4).
- **App Review and HealthKit on a public data store** (I-12).

## Session log

- 2026-10-20 (Linux cloud session, no Xcode available): wrote the 14 port
  specs from the web app's source and research of the iOS 27 SDK; verified
  each against the source and Apple's docs (about 5,600 claims, about 250
  corrections); reconciled them into `00-conventions.md` (with two critics,
  42 findings applied); checked the font steps and that XcodeGen and the
  `project.yml` sample run on Linux; wrote this plan. No Swift code yet.
