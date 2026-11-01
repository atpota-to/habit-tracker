# iOS port 00 · Conventions (binding)

**Precedence.** Where any port spec (`01-model.md` … `23-swiftui-xcode27.md`,
`24-supporters-storekit.md`, `25-health-opt-in.md`) disagrees with this file,
**this file wins**. Where this file is silent, the **owning spec** wins (§4
names the owner of every file and type). The coordinator's architecture
decisions A1–A6 (restated in §0) bind this file too. The specs are not
rewritten to match: builders apply this file's paths (§4), names (§5) and
rulings (§7) while they port, and treat every spec-local name listed in §5 as
an alias for the canonical one.

Owner questions are in §8 (I-1 … I-50). I-6 and I-12 were decided by the
owner on 2026-10-20 (24 and 25 specify them); I-42 to I-49 are the questions
those two specs raised. On 2026-10-31 the specs were refreshed against the web
at `origin/main` (efc5032; they were written from 80b1978): parity with the
web is the goal, so I-1, I-3 and I-4 now carry the web's decisions D-8, D-22
and D-23, and every default the web has since decided or built differently
follows the web (each entry dates its change). On 2026-11-01 (pass 2) the
specs followed this branch's spaces and groups (the October 29 2026 spaces
alpha and Open Social groups, D-24; D-25 has a web change update the iOS spec
that describes it) and its other web changes (C-96). The build proceeds on
each open one's RECOMMENDED default until the owner answers; never block on
them, and never "decide" one differently in code.

Contents: 0 decisions recap · 1 repository layout · 2 targets, identifiers,
entitlements, Info.plist · 3 canonical core types · 4 module ownership (every
file, plus the backend, SQL and web files outside `ios/`) · 5 rename table ·
6 concurrency and platform rules · 7 cross-spec conflicts resolved · 8 owner
decisions (two decided for iOS, several settled by the web, the rest still
open) · Review notes (critic findings rejected or applied with a correction,
and the 2026-10-31 refresh).

---

## 0. The architecture decisions this file builds on (A1–A6, restated)

- **A1 Layout.** `ios/project.yml` (XcodeGen 2.46) is the source of truth and
  generates a committed `ios/Tracker.xcodeproj` (objectVersion 77,
  synchronized folders). `ios/Packages/TrackerKit` is ONE SwiftPM package
  (`swift-tools-version: 6.4`, `.iOS(.v27)`, `.macOS(.v27)`) with targets
  `TrackerKit` (Linux-safe core: Foundation, FoundationNetworking, Observation
  only; builds and tests on Linux with Swift 6.4.1. **Amended by C-78:** plus
  Synchronization, for `Mutex`), `TrackerIntents` (App Intents, entities,
  snippets, Live Activity attributes; every file in `#if canImport(AppIntents)`;
  declares an `AppIntentsPackage`), `TrackerIntelligence` (Foundation Models
  `@Generable` types, tools, sessions; every file in
  `#if canImport(FoundationModels)`) and `TrackerKitTests`. Fallback if Xcode
  rejects App Intents metadata from a package: an Xcode framework target with
  the same sources (§7 C-40). App target `ios/Tracker/` (one synchronized
  root folder), widget extension `ios/TrackerWidgets/`. Bundle id
  `to.atpota.tracker`, widgets `to.atpota.tracker.widgets`, App Group
  `group.to.atpota.tracker`, OAuth callback `to.atpota.tracker://oauth/callback`.
- **A2 Records.** One stored envelope (`RepoRecord`: uri, rkey, cid?,
  collection, space?, `value` as raw `JSONObject`) with typed lenient lens
  views (01's `LexiconObject` structs) over the raw JSON; one patch type
  (`RecordPatch` with explicit removals); `JSONValue` numbers are `.int(Int)`
  and `.double(Double)`.
- **A3 Store.** `@MainActor @Observable final class TrackerStore` with the web
  action names; synchronous for local-only optimistic actions, `async` only
  where the network is awaited; outbox ordering on the main actor over an
  append-only JSONL log. TrackerKit is nonisolated by default except the store
  and the other UI-facing observables. App and widget targets use
  `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and
  `SWIFT_APPROACHABLE_CONCURRENCY = YES`; Hashable route enums are declared
  `nonisolated`.
- **A4 Auth** through the existing BFF: `ASWebAuthenticationSession` on the
  custom scheme; the backend gains `NATIVE_REDIRECT_URIS` (exact-match
  allowlist, opaque-origin guard, 03 §2.5). The session token lives in the
  Keychain under the App Group access group so intents and widgets can read it.
- **A5 Reminders** are on-device local notifications (`UNUserNotificationCenter`)
  planned from the check-in schedule. No APNs, no schedule upload.
- **A6 JS semantics helpers** (JSCalendar local-time maths, `jsRound`,
  `toFixed`, `Number#toString`, JS text length units, form URL encoding,
  ICU-ish compare, JS coercions) live once, in `TrackerKit/Util/Core/`, and
  every other module uses them. Every function that reads the clock takes
  `now:` and a `JSCalendar`.

---

## 1. Repository layout

### 1.1 The tree (folder level; §4 lists every file)

```
ios/
├── project.yml                         XcodeGen 2.46 spec, source of truth (edits: §1.3)
├── Tracker.xcodeproj/                  generated by `xcodegen generate`, committed (objectVersion 77)
│   ├── project.pbxproj
│   ├── project.xcworkspace/contents.xcworkspacedata   generated, committed (23 §3)
│   └── xcshareddata/xcschemes/Tracker.xcscheme
├── Tools/                              committed Node generators; outputs are committed, never hand-edited
│   ├── README.md                       run each tool after changing the JS modules it lists; commit the outputs
│   ├── export-trackerkit-data.mjs      owner 05: Resources/*.json, Tests/TrackerKitTests/Fixtures/*.json,
│   │                                   Tracker/Resources/Preview/fixture-snapshot.json (C-57)
│   ├── models-fixture.mjs              owner 05: verbatim copy of check-tracker-models' module-local fixture (C-57)
│   ├── export-icons.mjs                owner 10: icons.jsx → Assets.xcassets/Icons/Icon-<name>.imageset (10 §7)
│   └── export-tokens.mjs               owner 10: src/ui/tokens.css → DesignTokens/NeutralTokens.swift, LabelTokens.swift
│                                       (10 §3.2–3.3 "Generated from tokens.css")
├── Config/                             OUTSIDE every synchronized folder (23 §4.10: an Info.plist or
│   │                                   .entitlements inside a synced folder becomes a resource)
│   ├── Base.xcconfig                   every TRACKER_* value with its default (§1.4)
│   ├── Debug.xcconfig                  #include "Base.xcconfig" then #include? "Local.xcconfig"
│   ├── Release.xcconfig                #include "Base.xcconfig" then #include? "Local.xcconfig"
│   ├── Local.xcconfig.example          template; the real Local.xcconfig is gitignored
│   ├── Tracker-Info.plist              keys with no INFOPLIST_KEY_ setting (merged; XcodeGen writes it)
│   ├── Tracker.entitlements
│   ├── Tracker.storekit                StoreKit Testing configuration (24 §9.6; in no target, made in N6.5)
│   ├── TrackerWidgets-Info.plist       NSExtension
│   └── TrackerWidgets.entitlements
├── Packages/TrackerKit/
│   ├── Package.swift                   §1.2
│   ├── Sources/
│   │   ├── TrackerKit/                 Linux-safe core (A1)
│   │   │   ├── Model/                  JSON/ Lens/ Defs/ Records/ + top-level model files (01)
│   │   │   ├── Util/                   pure models; Core/ holds every JS-semantics helper (A6)
│   │   │   │   ├── Core/  Analytics/  Goals/  Leveling/  Time/  Project/  Games/  Checkin/
│   │   │   │   ├── Trackers/  Forms/  Home/  Boards/  Connections/  Export/  Emoji/  FirstRun/
│   │   │   │   ├── Landing/  You/  Agent/  Platform/  Routing/  Shell/  Auth/  Health/
│   │   │   │   └── Social/  Feed/ Friends/ Challenges/ Groups/ Spaces/ Share/
│   │   │   ├── DesignTokens/           raw token values, contrast, chart geometry, a11y text (10)
│   │   │   ├── Store/                  Core/ Outbox/ Persistence/ Pure/ Social/ + TrackerStore*.swift (02)
│   │   │   ├── Net/                    BFF/ AppView/ Public/ + transport, config, errors (03)
│   │   │   ├── Services/               the JS services, LiveStoreServices (03)
│   │   │   ├── Intents/                Linux-safe intent facade + widget snapshot (21)
│   │   │   ├── Intelligence/           Linux-safe halves of the Foundation Models features (22)
│   │   │   └── Resources/              emojis.json, onboarding-presets.json (05; generated by Tools/, never hand-typed)
│   │   ├── TrackerIntents/             Entities/ Queries/ Intents/ Snippets/ LiveActivity/ Focus/ Spotlight/ Shared/
│   │   └── TrackerIntelligence/        Generable/ Logging/ Reflection/ + gate, service, failures, prompts
│   └── Tests/TrackerKitTests/          Model/ Util/(mirrors Sources/Util) Store/ Net/ Services/ Design/
│                                       Intents/ Intelligence/ Health/ Support/ Fixtures/
├── Tracker/                            app target: ONE synchronized root folder
│   ├── App/                            Effects/ Overlays/ Toasts/ Keyboard/ Intents/ Preview/ + shell files
│   ├── DesignSystem/                   Tokens/ Icons/ Foundations/ Layout/ Actions/ Choosing/ Fields/ Lists/
│   │                                   Overlays/ Charts/ Data/ Social/ Checkin/ Shell/ Gallery/ (10)
│   ├── Screens/                        Home/ Checkin/ Checkins/ Log/ Onboarding/ Landing/ Auth/ Shared/
│   │                                   Trackers/ Boards/ Tracker/{Time,Journal,Project,Game}/ TrackerSettings/
│   │                                   Create/ Friends/ Profile/ Groups/ Challenge/ Leaderboard/
│   │                                   Notifications/ Moderation/ Achievements/ You/ Settings/ Health/ (25)
│   ├── Platform/                       Auth/ Health/ Notifications/ Background/ Store/ (24) + Haptics,
│   │                                   ImagePrep, NetworkMonitor, DeviceTraits
│   └── Resources/                      Assets.xcassets/ Fonts/ Licenses/ Preview/ (DEBUG only) Localizable.xcstrings
│                                       PrivacyInfo.xcprivacy (C-80); no AppShortcuts.xcstrings in v1 (C-82)
├── TrackerWidgets/                     widget extension, synchronized: Widgets/ Controls/ LiveActivity/
│                                       + bundle, AppIntentsPackage, Assets.xcassets, PrivacyInfo.xcprivacy
├── TrackerTests/                       app-hosted unit tests (Xcode only): IntentsTests/ IntelligenceEvals/ ViewModels/ Store/
└── TrackerUITests/                     XCUITest: accessibility audits per gallery page and screen (10 §11)
```

Rules that follow from the tree:

- The app folder names above are fixed (A1 asked to fix them once). 23's
  `UI/` is `DesignSystem/` (10, 11, 12 all use it). Nothing under
  `DesignSystem/` imports `TrackerStore`, services, `App/` or `Screens/`
  (10 §1).
- **File names are unique per target** (23 §4.10: two files with one name in
  one synchronized target collide; swiftc refuses it too, "filename used
  twice"). This file's §4 keeps them unique (05's
  `Util/Connections/Connection.swift` is `Connections.swift`, §5); a builder
  adding a file checks. The check is mechanical and part of §1.2's Linux
  check: for each of `Sources/TrackerKit`, `Sources/TrackerIntents`,
  `Sources/TrackerIntelligence`, `Tests/TrackerKitTests`, `ios/Tracker`,
  `ios/TrackerWidgets`, `ios/TrackerTests`, `ios/TrackerUITests`,
  `find <dir> -name '*.swift' -exec basename {} \; | sort | uniq -d` prints
  nothing.
- **`ios/Tools/`** holds the committed generators (05 §4.2 step 0, 10 §7,
  10 §3.2–3.3). Their outputs are committed; re-run a tool when a JS module it
  reads changes, and commit the outputs with that change. `scripts/` is not
  changed by the Swift port. The two backend items (S0.5, S0.7) are web-side
  changes and keep the web's own checks current like any web change:
  `backend/scripts/check-native-auth.mjs` and `check-appstore.mjs`, and
  S0.7's `sources` case in the root `scripts/check-referrals.mjs` (24 §5.9;
  §4.7).
- `.gitignore` additions: `ios/**/xcuserdata/`, `ios/**/*.xcuserstate`,
  `ios/Packages/*/.build/`, `ios/Packages/*/.swiftpm/`, `DerivedData/`,
  `ios/Config/Local.xcconfig`.

### 1.2 `ios/Packages/TrackerKit/Package.swift` (canonical; replaces 01 §4.1, 21 §3.1, 22 §10.1, 23 §4.8)

```swift
// swift-tools-version: 6.4
import PackageDescription

// Every target is nonisolated by default (§6.1). No target sets .defaultIsolation(MainActor.self).
let strict: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "TrackerKit",
    platforms: [.iOS(.v27), .macOS(.v27)],                 // .v27 needs tools 6.4 (23 §2.1)
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"]),
        .library(name: "TrackerIntents", targets: ["TrackerIntents"]),
        .library(name: "TrackerIntelligence", targets: ["TrackerIntelligence"]),
    ],
    targets: [
        .target(name: "TrackerKit", resources: [.process("Resources")], swiftSettings: strict),
        .target(name: "TrackerIntents", dependencies: ["TrackerKit"], swiftSettings: strict),        // files: #if canImport(AppIntents)
        .target(name: "TrackerIntelligence", dependencies: ["TrackerKit"], swiftSettings: strict),   // files: #if canImport(FoundationModels)
        .testTarget(name: "TrackerKitTests", dependencies: ["TrackerKit"],
                    resources: [.copy("Fixtures")], swiftSettings: strict),
    ],
    swiftLanguageModes: [.v6]
)
```

- No manifest-level `#if !os(Linux)` (21 §3.1 used one): the per-file guards
  make the two Apple-only targets compile to empty modules on Linux, which
  23 §4.8 verified under `swift test`.
- No package test target for Foundation Models evals (22 §10.1 proposed
  `TrackerIntelligenceEvals`): evals need a device and live in the Xcode
  target `TrackerTests/IntelligenceEvals/`.
- No `resources:` on `TrackerIntelligence`: prompts are versioned Swift string
  constants in `Prompts.swift` (22 §10.1 proposed a `.xcstrings`; English only
  in v1, I-17, and string-catalog processing on Linux is unverified).
- **The skeleton commits both resource folders before any port work:**
  `Sources/TrackerKit/Resources/` with the generated `emojis.json` and
  `onboarding-presets.json` (run `ios/Tools/export-trackerkit-data.mjs`
  first), and `Tests/TrackerKitTests/Fixtures/` with its generated JSON plus
  a `README.md` naming the generator. A declared `.process`/`.copy` folder
  that does not exist fails the build ("Invalid Resource … File not found"),
  and git keeps no empty folder.
- Linux check: `swift test --package-path ios/Packages/TrackerKit`
  (Swift 6.4.1), plus §1.1's duplicate-basename check over every target.
  Mac check: the same, plus
  `xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`
  (an empty `DEVELOPMENT_TEAM` with HealthKit and App Group entitlements is
  unverified for Simulator builds; first-Mac-build task: confirm whether the
  flag is needed and keep it in CI either way), plus a name-collision check:
  the public type names TrackerKit exports (from
  `swift package dump-symbol-graph` or a `grep` of `public (struct|enum|class|actor|protocol|typealias)`)
  intersected with the type names declared in `ios/Tracker` and
  `ios/TrackerWidgets` must be empty (C-25).

### 1.3 Edits to the `project.yml` in 23 §4.3 (apply exactly)

1. **Config files.** Add at the top level:
   ```yaml
   configFiles:
     Debug: Config/Debug.xcconfig
     Release: Config/Release.xcconfig
   ```
2. **Team.** Delete `DEVELOPMENT_TEAM: ""` from `settings.base` (a project
   setting overrides the project-level xcconfig, so it would hide
   `Local.xcconfig`'s team). It moves to `Base.xcconfig` (empty) and
   `Local.xcconfig`.
3. **App products.** `targets.Tracker.dependencies[0].products` becomes
   `[TrackerKit, TrackerIntents, TrackerIntelligence]`. The widget keeps
   `[TrackerKit, TrackerIntents]`.
4. **App Info.plist file keys** (`targets.Tracker.info.properties`), add:
   ```yaml
   TrackerBackendURL: $(TRACKER_BACKEND_URL)
   TrackerSupabaseURL: $(TRACKER_SUPABASE_URL)
   TrackerSupabaseAnonKey: $(TRACKER_SUPABASE_ANON_KEY)
   TrackerWebAppURL: $(TRACKER_WEB_APP_URL)
   TrackerTermsURL: $(TRACKER_TERMS_URL)                     # 24 §9.2 (was TrackerPatreonURL)
   TrackerPrivacyPolicyURL: $(TRACKER_PRIVACY_POLICY_URL)    # 24 §9.2, I-48
   TrackerOAuthCallbackURL: $(TRACKER_OAUTH_CALLBACK_URL)
   TrackerCommit: $(TRACKER_COMMIT)
   TrackerBuildTimestamp: $(TRACKER_BUILD_TIMESTAMP)
   ```
   and the launch screen as a file key (the generated one is an empty dict;
   no `INFOPLIST_KEY_` setting writes `UIColorName`):
   ```yaml
   UILaunchScreen:
     UIColorName: LaunchBackground
   ```
   and change two existing keys:
   ```yaml
   NSUserActivityTypes: [to.atpota.tracker.viewTracker, to.atpota.tracker.checkin]   # was …checkIn (C-48)
   BGTaskSchedulerPermittedIdentifiers: [to.atpota.tracker.refresh, to.atpota.tracker.health-refresh]
   ```
5. **App build settings** (`targets.Tracker.settings.base`):
   `INFOPLIST_KEY_CFBundleDisplayName: $(TRACKER_DISPLAY_NAME)` (was the
   literal `Tracker`; I-2); **delete** `INFOPLIST_KEY_UILaunchScreen_Generation`
   (the file key of edit 4 replaces it, so no generated-vs-file merge of one
   key arises; 23 marks that order [?]); and the Health strings become 25
   §10.6's exact copy (it replaces 20 §2's: the app can publish, and mood is
   no longer saved in v1):
   ```yaml
   INFOPLIST_KEY_NSHealthShareUsageDescription: "Reads the Apple Health data you link to a tracker, such as steps or sleep, so that tracker fills in on its own. What it reads stays on this device unless you choose to publish it."
   INFOPLIST_KEY_NSHealthUpdateUsageDescription: "Saves what you log in a linked tracker, such as water or weight, to Apple Health."
   ```
6. **UI test target.** Add:
   ```yaml
   TrackerUITests:
     type: bundle.ui-testing
     platform: iOS
     sources:
       - path: TrackerUITests
         type: syncedFolder
     dependencies:
       - target: Tracker
     settings:
       base:
         PRODUCT_BUNDLE_IDENTIFIER: to.atpota.tracker.uitests
         GENERATE_INFOPLIST_FILE: YES
         TEST_TARGET_NAME: Tracker
   ```
   and `schemes.Tracker.test.targets: [TrackerTests, TrackerUITests]`.
7. **Unchanged and confirmed:** `projectFormat: xcode16_0`, synchronized
   folders, `SWIFT_VERSION: "6.0"`, `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`,
   `SWIFT_APPROACHABLE_CONCURRENCY: YES`,
   `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY: YES`, the seven
   `UIAppFonts`, `UIBackgroundModes: [fetch]` (no `processing`: no
   `BGProcessingTask` exists), `NSSupportsLiveActivities: YES`, both
   entitlement files' contents, the widget target, `TrackerTests`.
8. **Release checks and DEBUG-only files** (`targets.Tracker`), add:
   ```yaml
   preBuildScripts:
     - name: Check web origin
       basedOnDependencyAnalysis: false
       script: '[ "$CONFIGURATION" != Release ] || [ -n "$TRACKER_WEB_APP_URL" ] || { echo "error: TRACKER_WEB_APP_URL is empty"; exit 1; }'
     - name: Check privacy policy                              # 24 §9.2, I-48
       basedOnDependencyAnalysis: false
       script: '[ "$CONFIGURATION" != Release ] || [ -n "$TRACKER_PRIVACY_POLICY_URL" ] || { echo "error: TRACKER_PRIVACY_POLICY_URL is empty"; exit 1; }'
   settings:
     configs:
       Release:
         EXCLUDED_SOURCE_FILE_NAMES: fixture-snapshot.json   # Resources/Preview/ stays out of Release (§4.3)
   ```
   Both scripts read only build-setting environment variables, so they work
   with `ENABLE_USER_SCRIPT_SANDBOXING: YES` (C-35). First-Mac-build task:
   confirm a Release archive contains no `fixture-snapshot.json`.
9. **Not added (deliberately):** `CFBundleURLTypes` (C-15),
   `com.apple.developer.associated-domains` (until I-7 is answered; then add
   `applinks:$(TRACKER_WEB_HOST)` to `Tracker.entitlements`),
   `keychain-access-groups` (C-17), `aps-environment` (A5),
   `com.apple.developer.siri` (21 §3.2), `UIRequiredDeviceCapabilities:
   healthkit` (20 §2), `NSPhotoLibraryUsageDescription` (PhotosPicker is out
   of process), `UIDesignRequiresCompatibility` (ignored by the 27 SDK), any
   In-App Purchase or `storekit` entitlement key (none exists for IAP on iOS,
   24 §9.4), `NSHealthClinicalHealthRecordsShareUsageDescription` (clinical
   records are out of scope, 25 §1).
10. **StoreKit configuration** (24 §9.3), applied in N6.5 together with the
    file it names (24 §9.6; Xcode makes it): add at the top level
    ```yaml
    fileGroups:
      - Config/Tracker.storekit          # in the navigator, in no target
    ```
    and under the existing `schemes.Tracker.run` (beside `config: Debug`)
    `storeKitConfiguration: Config/Tracker.storekit`. XcodeGen 2.46 writes it
    as the launch action's `StoreKitConfigurationFileReference`. First-Mac-build
    check in N6.5: the Tracker scheme's Run → Options shows `Tracker.storekit`
    **[unverified]**.

Regenerate on Linux: `USER=dev xcodegen generate --spec ios/project.yml --project ios`
and commit `ios/Tracker.xcodeproj` with the spec in the same change.

### 1.4 `Config/*.xcconfig`

`Base.xcconfig` declares every value with its default; `Local.xcconfig`
(gitignored, optional through `#include?`) overrides per developer; CI writes
its own `Local.xcconfig`. **`//` starts a comment in an xcconfig**, so URLs
are written with the `$()` break: `https:/$()/backend.example.com`.

```
TRACKER_DISPLAY_NAME = Tracker
TRACKER_BACKEND_URL =
TRACKER_SUPABASE_URL =
TRACKER_SUPABASE_ANON_KEY =
TRACKER_WEB_APP_URL =
TRACKER_WEB_HOST =
TRACKER_TERMS_URL = https:/$()/www.apple.com/legal/internet-services/itunes/dev/stdeula/
TRACKER_PRIVACY_POLICY_URL =
TRACKER_OAUTH_CALLBACK_URL = to.atpota.tracker:/$()/oauth/callback
TRACKER_COMMIT = dev
TRACKER_BUILD_TIMESTAMP = 0
DEVELOPMENT_TEAM =
```

`AppConfig` (03 §3.2) reads the Info.plist keys; an empty string reads as
`nil` (backend unset → "not configured" paths; Supabase unset → the dark
AppView). A Release build with an empty `TRACKER_WEB_APP_URL` fails the
"Check web origin" pre-build script (§1.3 edit 8, C-35), and one with an
empty `TRACKER_PRIVACY_POLICY_URL` fails the "Check privacy policy" script
(24 §9.2; the page is I-48's). `TRACKER_TERMS_URL` defaults to Apple's
standard EULA (I-48). There is no `TRACKER_PATREON_URL`: iOS shows no
Patreon or web link (C-91).

---

## 2. Targets, identifiers, entitlements, Info.plist keys, capabilities

One table; "App" is `Tracker`, "Widget" is `TrackerWidgets`.

| Key or identifier | Value | Where | Required by |
|---|---|---|---|
| App product | `type: application`, iOS 27.0, iPhone + iPad (`TARGETED_DEVICE_FAMILY 1,2`) | project.yml | 23 |
| App bundle id | `to.atpota.tracker` | App `PRODUCT_BUNDLE_IDENTIFIER` | A1 |
| Widget product | `type: app-extension`, `NSExtensionPointIdentifier = com.apple.widgetkit-extension`, embedded in PlugIns | project.yml, `TrackerWidgets-Info.plist` | 21, 23 |
| Widget bundle id | `to.atpota.tracker.widgets` | Widget | A1 |
| Unit tests | `TrackerTests`, `to.atpota.tracker.tests`, hosted by the app | project.yml | 21, 22, 23 |
| UI tests | `TrackerUITests`, `to.atpota.tracker.uitests` | project.yml (§1.3 edit 6) | 10 §11 |
| Package products | App: `TrackerKit`, `TrackerIntents`, `TrackerIntelligence`; Widget: `TrackerKit`, `TrackerIntents` | project.yml | A1, 21, 22 |
| Swift settings | `SWIFT_VERSION 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY YES` | project base (all Xcode targets) | A3, 23 §5.1 |
| `com.apple.developer.healthkit` | `true` | App entitlements | 20 §2 |
| `com.apple.developer.healthkit.access` | `[]` (no clinical records; out of scope, 25 §1) | App entitlements | 20 §2 |
| `com.apple.developer.healthkit.background-delivery` | `true` | App entitlements | 20 §2 |
| `com.apple.security.application-groups` | `[group.to.atpota.tracker]` | App and Widget entitlements | A1, 21 §3.2 |
| Keychain access group | `group.to.atpota.tracker` (an App Group is a keychain access group; no `keychain-access-groups` entitlement) | `KeychainTokenStore` `kSecAttrAccessGroup` | A4, C-17 |
| Keychain item | `kSecClassGenericPassword`, service `to.atpota.tracker.bff-session`, account = DID, active DID under account `active`, `kSecAttrAccessibleAfterFirstUnlock` | `Platform/Auth/KeychainTokenStore.swift` | 03 §3.4 |
| OAuth callback | `to.atpota.tracker://oauth/callback` (`callbackScheme` `to.atpota.tracker`); backend env `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback` | `TrackerOAuthCallbackURL`, backend | A1, A4, 03 §2.5 |
| `CFBundleDisplayName` | `$(TRACKER_DISPLAY_NAME)` = `Tracker` until D-14 (I-2) | `INFOPLIST_KEY_CFBundleDisplayName` | 21 §3.2, 23 |
| `UILaunchScreen` | `{ UIColorName: LaunchBackground }` (the `LaunchBackground` color set); no `INFOPLIST_KEY_UILaunchScreen_Generation` | Info.plist file (§1.3 edits 4–5) | 23 §2.3 (27 SDK rejects apps without) |
| `UIApplicationSceneManifest` | generated | App settings | 23 §2.3 |
| Orientations | iPhone portrait + landscape L/R; iPad all four | App settings | 23 §4.3 |
| `NSHealthShareUsageDescription` | "Reads the Apple Health data you link to a tracker, such as steps or sleep, so that tracker fills in on its own. What it reads stays on this device unless you choose to publish it." | `INFOPLIST_KEY_*` | 25 §10.6 (replaces 20 §2) |
| `NSHealthUpdateUsageDescription` | "Saves what you log in a linked tracker, such as water or weight, to Apple Health." | `INFOPLIST_KEY_*` | 25 §10.6 (replaces 20 §2) |
| `NSSupportsLiveActivities` | `YES` (the running-timer Live Activity) | `INFOPLIST_KEY_*` | 21 §3.2 |
| `NSUserActivityTypes` | `to.atpota.tracker.viewTracker`, `to.atpota.tracker.checkin` | Info.plist file | 21 §3.2 |
| `UIAppFonts` | `Gabarito-Bold.ttf`, `Gabarito-ExtraBold.ttf`, `RethinkSans-Regular.ttf`, `RethinkSans-Medium.ttf`, `RethinkSans-SemiBold.ttf`, `RethinkSans-Bold.ttf`, `RethinkSans-ExtraBold.ttf` | Info.plist file | 10 §4.1 |
| `UIBackgroundModes` | `[fetch]` | Info.plist file | 20 §5.5, 02, 13 |
| `BGTaskSchedulerPermittedIdentifiers` | `to.atpota.tracker.refresh` (outbox flush, reminder re-plan, notifications + badge, widget snapshot), `to.atpota.tracker.health-refresh` (7-day Health reconcile) | Info.plist file; registered only by `.backgroundTask(.appRefresh(id))` in `App/TrackerApp.swift`, scheduled (requests submitted) by `Platform/Background/BackgroundTasks.swift` (C-41) | 02 §3.9, 11 §7.4, 13 §18, 20 §5.5 |
| `ITSAppUsesNonExemptEncryption` | `NO` | Info.plist file | 23 |
| `Tracker*` config keys | `TrackerBackendURL`, `TrackerSupabaseURL`, `TrackerSupabaseAnonKey`, `TrackerWebAppURL`, `TrackerTermsURL`, `TrackerPrivacyPolicyURL`, `TrackerOAuthCallbackURL`, `TrackerCommit`, `TrackerBuildTimestamp` (from §1.4; no `TrackerPatreonURL`) | Info.plist file | 03 §3.2, §3.10, 24 §9.2 |
| In-App Purchase | on by default for the explicit App ID; no entitlement key; nothing added to `Tracker.entitlements` | App ID / App Store Connect | 24 §9.4 |
| App Store products | group `Supporter`; auto-renewable `to.atpota.tracker.supporter.monthly` and `to.atpota.tracker.supporter.yearly`, both level 1, Family Sharing off, Billing Grace Period 16 days; plan B non-renewing `to.atpota.tracker.supporter.oneyear` configured, not submitted (I-47) | App Store Connect (F7.4); ids are constants in `Util/Social/SupportPlans.swift` and the backend's `PRODUCT_TIERS`, never xcconfig keys | 24 §3.1, §3.4, §9.1 |
| App Store Server Notifications | Version 2; Production and Sandbox URLs both `https://<backend-domain>/api/appstore/notifications` | App Store Connect (F7.4) | 24 §5.7, §9.1 |
| StoreKit configuration | `Config/Tracker.storekit`, the Tracker scheme's Run option | project.yml (§1.3 edit 10) | 24 §9.3, §9.6 |
| `CFBundleURLTypes` | none | not set | C-15 |
| Associated domains | none until I-7; then `applinks:$(TRACKER_WEB_HOST)` | App entitlements | 06 Q5, 03 Q6 |
| Siri entitlement | none (App Intents only) | not set | 21 §3.2 |
| Push / APNs | none | not set | A5 |
| Notification category | `CHECKIN`, actions `Start` (foreground, opens `/check-in/{id}`) and `Later` (dismiss) | `ReminderCenter.registerCategories()` | 11 §7.4 |
| Notification request id / thread | `checkin.{id}.{date}.{n}` / `checkin-{id}`; `userInfo["url"] = "/check-in/{id}"` | `ReminderCenter` | 03 §2.9, C-12 |
| Widget kinds | `to.atpota.tracker.widget.today`, `to.atpota.tracker.widget.nextCheckin`, `to.atpota.tracker.widget.challenge` | Widget | 21 §10, 11 §3.9, 13 §18 |
| Control kinds | `to.atpota.tracker.control.timer`, `to.atpota.tracker.control.markDone`, `to.atpota.tracker.control.startCheckin` | Widget; constants in `TrackerIntents/Shared/WidgetKinds.swift` | 21 §10.2, 11 §14 |
| Spotlight index | `to.atpota.tracker.trackers` | `TrackerIntents/Spotlight/TrackerSpotlight.swift` | 21 §6 |
| Darwin notification | `to.atpota.tracker.intent-inbox` (a non-app process appended to the intent inbox) | posted and observed by `TrackerIntents/Shared/InboxSignal.swift`; the app's observer drains `IntentInbox` | C-16 |
| App Group files | `<group>/Library/Application Support/TrackerStore/` holds `snapshots/<did>.json`, `outbox/outbox.jsonl`, `inbox/intents.jsonl`, `widgets/widget-snapshot.json`; excluded from backup | `SharedContainer`, `SnapshotCache`, `OutboxLog`, `CoordinatedInboxFile`, `WidgetSnapshotWriter`/`WidgetSnapshotReader` | 02 §3.6, 21 §3.3, §3.17 |
| App Group defaults | `UserDefaults(suiteName: "group.to.atpota.tracker")`: every JS localStorage key (02 §3.6), `runningClock` mirror, `focus-filter` (`FocusMirror`: `{ folderURI, quietSocial }`), theme cache `ui-theme` | `UserDefaultsKeyValueStore`; `SharedClockMirror`, `FocusMirror` (TrackerIntents) | 02, 21 |
| App sandbox defaults (Health only) | none: the Health device state is `Application Support/health-device.json` (C-88); no Health key in any `UserDefaults` (they are backed up) | not set | 25 §9.1 |
| Health metadata | sync id prefix `to.atpota.tracker:`; custom keys `to.atpota.tracker.tracker`, `to.atpota.tracker.entry` | `Platform/Health/HealthMetadata.swift` | 20 §6.1 |
| Health files | app sandbox `Application Support/`: `health-anchors.plist`, `health-hashes.plist` (sync id → content hash + last version, I-14 default, 20 §6.1), `health-overlay.json` (the overlay cache, C-81), `health-device.json` (per tracker URI: `syncHere`, the link's mirrored `metric`, consent receipts, `limitedFrom`, sensitive links; moved aside to `health-device.unreadable.json` when it can't be decoded, C-88); all excluded from backup, `.completeFileProtectionUntilFirstUserAuthentication` | `Platform/Health/AnchorStore.swift`; `Store/HealthOverlay.swift` (URL injected by the app); `Platform/Health/HealthDeviceFileStore.swift` behind `Store/HealthDeviceStore.swift` | 20 §5.4, §6.1, §8, 25 §9.1–§9.2, C-18 |
| Privacy manifests | `Tracker/Resources/PrivacyInfo.xcprivacy`, `TrackerWidgets/PrivacyInfo.xcprivacy`: `NSPrivacyTracking` false; `NSPrivacyAccessedAPITypes` = `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`, `1C8F.1`) and, wherever a file's modification date or attributes are read (`SnapshotCache`, `OutboxLog`, `AnchorStore`; not `health-device.json`), `NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1`). `NSPrivacyCollectedDataTypes`: the widget's stays empty; the app's lists `NSPrivacyCollectedDataTypeHealth` and `NSPrivacyCollectedDataTypeFitness` from the first release (25 §10.4), `NSPrivacyCollectedDataTypePurchaseHistory` from N6.5 (24 §9.5), and `NSPrivacyCollectedDataTypeUserID`, `…Name`, `…PhotosorVideos`, `…OtherUserContent` once the owner confirms (I-12); each Linked true, Tracking false, purpose `NSPrivacyCollectedDataTypePurposeAppFunctionality`, matching the App Store Connect answers | both bundles (synchronized folders bundle them) | C-80, App Store (ITMS-91053) |
| Logging subsystem | `to.atpota.tracker` (app `os.Logger`; TrackerKit logs through `LogSink`) | `App/AppContainer.swift` | §3.11 |
| Foundation Models | no entitlement, capability or key; no PCC entitlement in v1 (I-19) | not set | 22 §10.3 |
| Capabilities | HealthKit (+ Background Delivery), App Groups, Background Modes (Background fetch), In-App Purchase (the App ID default, no key), from the `entitlements.properties` and Info.plist keys in project.yml only; automatic signing registers them on the App ID. Never use Xcode's Signing & Capabilities editor (it rewrites the generated `project.pbxproj`, lost on the next `xcodegen generate`, and enabling HealthKit adds `UIRequiredDeviceCapabilities: healthkit`, which 20 §2 and §1.3 edit 9 forbid); if someone does, remove that key and regenerate | App; App Groups on Widget | 20, 21, 23 |

---

## 3. Canonical core types (one owner each)

Declarations are binding for names, shapes and labels; bodies follow the
owning spec. Every public type declares `Sendable` explicitly (public types
get no implicit `Sendable` across the module boundary, 10 §3.1) and **every
public struct, class and actor that another module constructs has an explicit
`public init`** (memberwise inits and a class's implicit `init()` are
internal, 01 correction 15, 21 §3.5; reproduced: `ToastCenter()` from the app
fails with "initializer is inaccessible due to 'internal' protection level").
The classes this covers include `ToastCenter`, `SyncStatus`, `SpaceStore`,
`CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `NotificationStore`,
`OnboardingState`, `ComposeRequests`, `AppViewTrust`, `SocialCaches`,
`StoreSignOut`, `HealthOverlay`, `HealthDeviceStore`, `LevelingModel`,
`ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`,
`GroupBoardModel`, `SupportModel`.

### 3.1 JSON (owner 01)

```swift
// Model/JSON/JSONValue.swift
public typealias JSONObject = [String: JSONValue]        // unordered; order-sensitive paths use OrderedJSON (§3.1b)
public enum JSONValue: Sendable, Hashable, Codable {
    case null, bool(Bool), int(Int), double(Double), string(String), array([JSONValue]), object(JSONObject)
}
// Decode order: nil, Bool, Int, Double, String, array, object (01 §4.2). A foreign 1.0 reads as .int(1).
extension JSONValue: ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
                     ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {}
// NOT ExpressibleByNilLiteral: in a patch or JSONObject literal `nil` would silently become .null. Write `.null`.
public extension JSONValue {
    var stringValue: String? { get }; var boolValue: Bool? { get }; var intValue: Int? { get }
    var doubleValue: Double? { get }; var arrayValue: [JSONValue]? { get }; var objectValue: JSONObject? { get }
    var isNull: Bool { get }
}
// Model/JSON/JSONCoding.swift
public enum TrackerJSON {                                 // absorbs 03's Net/JSONBody.swift
    public static var encoder: JSONEncoder { get }        // [.withoutEscapingSlashes]; tests add .sortedKeys
    public static var decoder: JSONDecoder { get }
    public static func encode(_ value: JSONValue) throws -> Data
    public static func decode(_ data: Data) throws -> JSONValue
}
```

**3.1b `OrderedJSON`** (owner 01, added by this file): the three places where
the JS depends on object key order (05 OQ8 `flattenPaths` over a sample
record; 05 §2.23 `exportDocument` and 12 §13 the tracker JSON export, written
with `JSON.stringify(v, null, 2)`).

```swift
// Model/JSON/OrderedJSON.swift
public enum OrderedJSON: Sendable, Hashable {
    case null, bool(Bool), int(Int), double(Double), string(String), array([OrderedJSON]), object([Member])
    public struct Member: Sendable, Hashable { public var key: String; public var value: OrderedJSON
        public init(_ key: String, _ value: OrderedJSON) }
    public static func parse(_ data: Data) throws -> OrderedJSON   // RFC 8259, members in JS order (below)
    public init(_ value: JSONValue)                                 // array-index keys ascending, then code-unit order
    public var json: JSONValue { get }                              // drops order
    public func stringify(indent: Int = 0) -> String                // JSON.stringify(v, null, indent): numbers via
                                                                    // jsNumberString, "/" unescaped, non-ASCII raw
}
```

Member order is the JS `OrdinaryOwnPropertyKeys` order that `JSON.parse`,
`Object.entries` and `JSON.stringify` produce, not source order: **array-index
keys** (canonical non-negative integers `"0"`…`"4294967294"`, no leading zero,
so `"01"` is not one) come first in ascending numeric order, then every other
key in first-occurrence order; a duplicate key keeps its first position and
takes the last value. `parse` stores members already in that order with no
duplicates. Vector (`OrderedJSONTests`, from node):
`{"b":1,"2":2,"a":3,"1":4,"01":5,"b":6}` → `1, 2, b, a, 01` with `b` = 6.

### 3.2 Lenses (owner 01)

01 §4.3 verbatim, with two changes: **`LexEnum` refines `Codable`** (a
`String` raw enum declared `Codable` gets the conformance synthesized), so a
`Codable` struct can store a lexicon enum (04 correction 13 had to fall back
to a raw `String` only because `LexEnum` was not `Codable`); and **the
`Codable` pass-through lives in the `LexiconObject` protocol extension**, not
in each of the ~40 lens structs. A lens that forgot its hand-written pair
would silently get `Codable` synthesized over `raw` (encoding
`{"raw":{…}}`, decoding real JSON as `keyNotFound "raw"`); the extension's
implementations take precedence over synthesis (reproduced with Swift 6.4.1),
so no lens writes them.

```swift
// Model/Lens/JSONConvertible.swift
public protocol JSONConvertible: Sendable { init?(json: JSONValue); var json: JSONValue { get } }
public protocol LexEnum: RawRepresentable, CaseIterable, Hashable, Sendable, Codable, JSONConvertible
    where RawValue == String {}
// Model/Lens/LexiconObject.swift
public protocol LexiconObject: JSONConvertible, Codable, Hashable, Sendable {
    var raw: JSONObject { get set }
    init(raw: JSONObject)
}
public extension LexiconObject {
    init(from decoder: any Decoder) throws { self.init(raw: try JSONObject(from: decoder)) }   // the one pass-through
    func encode(to encoder: any Encoder) throws { try raw.encode(to: encoder) }
    func read<T: JSONConvertible>(_ key: String, as: T.Type = T.self) -> T?
    mutating func write<T: JSONConvertible>(_ key: String, _ value: T?)   // nil removes; never writes .null
    func has(_ key: String) -> Bool
    mutating func remove(_ key: String)
    func merged(with patch: RecordPatch) -> Self                          // JS { ...raw, ...patch }
}
public protocol LexiconRecord: LexiconObject { static var collection: TrackerCollection { get } }
```

Rules: lens property names equal JSON keys except `description →
descriptionText`, `entry → entryConfig`, `$type → lexType`, `presetId →
legacyPresetId` (01 §4.3). Datetimes are `String?`, parsed on demand with
`JSDate.parse`. Code that needs JS presence semantics or an unknown enum value
reads `raw` (01 §4.3 list; 04 verification: goal `type`, `direction`, milestone
`order`).

### 3.3 The record envelope `RepoRecord` (owner 01; replaces 01's `RecordRef<V>`/`TrackerRef` and 02's `RepoRecord`)

```swift
// Model/RepoRecord.swift
public struct RepoRecord: Sendable, Hashable, Identifiable, Codable {
    public var uri: String            // ALWAYS set, optimistic records included: buildAtUri or SpaceURI.buildRecord
    public var rkey: String
    public var cid: String?           // nil until a load replaces the optimistic copy
    public var collection: String     // NSID; a tracker's is its substrate collection
    public var space: String?         // bare space URI for a record in a permissioned repo
    public var held: String?          // 01 §1.4's held code (HeldCode raw value), space records only; never in `value`
    public var value: JSONObject      // the raw record: the ONLY storage
    public var id: String { uri }
    public init(uri: String, rkey: String, cid: String? = nil, collection: String, space: String? = nil,
                held: String? = nil, value: JSONObject)
}

public extension RepoRecord {
    var substrate: Substrate? { get }                 // Substrate(collection:); nil for non-tracker records
    var trackerCollection: TrackerCollection? { get }
    var spaceURI: String? { get }                     // JS spaceOf(record): space || SpaceURI.spaceOf(uri) ("" = nil)
    func lens<V: LexiconObject>(_ type: V.Type = V.self) -> V                     // V(raw: value)
    mutating func modify<V: LexiconObject, R>(_ type: V.Type, _ body: (inout V) throws -> R) rethrows -> R
    // Named lenses (get/set over `value`); use the one matching `collection`:
    var tracker: TrackerValue { get set };            var entry: EntryValue { get set }
    var folder: FolderValue { get set };              var challenge: ChallengeValue { get set }
    var participant: ChallengeParticipantValue { get set }
    var comment: CommentValue { get set };            var follow: FollowValue { get set }
    var like: LikeValue { get set };                  var block: BlockValue { get set }
    var dashboard: DashboardValue { get set };        var widget: DashboardWidgetValue { get set }
    var occurrence: CheckinOccurrenceValue { get set }
    var checkins: CheckinsValue { get set };          var preferences: PreferencesValue { get set }
    var progress: ProgressValue { get set };          var referral: ReferralValue { get set }
    var profile: ProfileValue { get set };            var timer: TimerValue { get set }
}

// Documentation aliases: the kind of record a parameter expects. They are the SAME type.
public typealias TrackerRef = RepoRecord;   public typealias EntryRef = RepoRecord
public typealias FolderRef = RepoRecord;    public typealias ChallengeRef = RepoRecord
public typealias ParticipantRef = RepoRecord; public typealias FollowRef = RepoRecord
public typealias LikeRef = RepoRecord;      public typealias BlockRef = RepoRecord
public typealias DashboardRef = RepoRecord; public typealias WidgetRef = RepoRecord
public typealias OccurrenceRef = RepoRecord; public typealias CheckinsRef = RepoRecord
public typealias PreferencesRef = RepoRecord; public typealias ProgressRef = RepoRecord
public typealias ReferralRef = RepoRecord;  public typealias ProfileRef = RepoRecord
public typealias TimerRef = RepoRecord
```

- **Porting rule:** where 01/04/05/06 write `ref.value.<prop>` on a typed ref,
  write `ref.tracker.<prop>`, `ref.entry.<prop>` (or `ref.lens(X.self)`).
  `ref.value` is now the raw object, so every unported site fails to compile:
  that is intended.
- **Codable** (the snapshot, 02 §3.6): keys `uri`, `cid` (omitted when nil),
  `rkey`, `collection`, `space`, `held` (written only when set, read when
  present), `value`; a tracker also encodes `substrate` (the JS shape).
  `held` is the store's mark (02 §2.10 "Held marks"): a tracker, folder,
  challenge or participation in a space carries it, an entry never does, and
  no write ever sends it (the drain puts `value` only). Plain `init(from:)` requires `collection` (or
  `substrate`/legacy `kind`, `value["$type"]`, the URI's collection).
  **The JS `persist()` shape** (entries and folders with no `collection` and
  possibly no `$type` or `uri`) is decoded per slice, because
  `Decoder.userInfo` is get-only and one `JSONDecoder` gives the whole tree
  one `userInfo`, so no per-slice default can ride it:
  ```swift
  public init(persisted: JSONObject, defaultCollection: String, did: String?) throws
  // collection: persisted["collection"], else substrate/kind, else value["$type"], else the URI's
  // collection, else defaultCollection; a missing uri (a JS optimistic entry) is rebuilt with
  // buildAtUri(did, collection, rkey) and throws when did is nil.
  ```
  `StoreSnapshot.init(from:)` decodes each slice as `[JSONObject]`
  (`[String: [JSONObject]]` for `entriesByTracker`) and maps it through that
  init with the slice's collection; only `decoder.userInfo[.trackerDid]`
  (uniform for the file) remains. There is no `.trackerDefaultCollection` key.

### 3.4 `RecordPatch` (owner 01; replaces 02's `typealias RecordPatch = [String: PatchValue]`)

```swift
// Model/Lens/RecordPatch.swift
public enum PatchValue: Sendable, Hashable { case set(JSONValue), remove }     // .remove == JS `undefined`/`delete`
public struct RecordPatch: Sendable, Hashable, ExpressibleByDictionaryLiteral {
    public private(set) var changes: [String: PatchValue]
    public init()
    public init(_ values: JSONObject, removing: Set<String> = [])
    public init(dictionaryLiteral elements: (String, PatchValue)...)          // 02's ["goal": .remove] still compiles
    public var values: JSONObject { get }                                     // the .set entries
    public var removed: Set<String> { get }
    public subscript(key: String) -> PatchValue? { get set }
    public mutating func set<T: JSONConvertible>(_ key: String, _ value: T?)  // nil → .remove
    public mutating func setJSON(_ key: String, _ value: JSONValue?)          // nil → .remove; .null is kept as null
    public mutating func remove(_ key: String)
    public func touches(_ key: String) -> Bool                                // JS `key in fields`
    public var isEmpty: Bool { get }
    public func applied(to raw: JSONObject) -> JSONObject                     // JS { ...raw, ...fields }, shallow
}
```

### 3.5 Errors (owner 03)

```swift
// Net/XRPCError.swift
public struct XRPCError: Error, Sendable, Hashable, CustomStringConvertible {
    public var status: Int?          // nil = no HTTP response, a timeout, or "Not authenticated"
    public var code: String?         // the backend's / XRPC error name verbatim (01's `errorName`)
    public var message: String
    public var refused: String?      // a refusal's code: "SpaceRefused" / "GroupRefused" at status 200 (03 §2.3)
    public var bodyless: Bool        // no JSON answer of the backend's own (03 §2.3)
    public init(status: Int?, code: String?, message: String, refused: String? = nil, bodyless: Bool = false)
    public static let notAuthenticated: XRPCError
    public static let timeout: XRPCError         // status nil, code "TIMEOUT", "The server didn’t answer in time." (03 §2.3)
    public var isRecordNotFound: Bool        // code == "RecordNotFound" || status == 404 || message ~ /could not locate record/i
    public var description: String { message }
}
public func isRecordNotFound(_ error: any Error) -> Bool   // XRPCError.isRecordNotFound, HTTPStatusError 404, else false
public func isTransientStatus(_ status: Int) -> Bool       // >= 500 || 408 || 429
public struct HTTPStatusError: Error, Sendable, Hashable { public var status: Int?; public var message: String }   // Public/ hosts
public struct PostgRESTError: Error, Sendable, Hashable { public var code: String; public var message: String; public var details: String?; public var hint: String? }
public enum WebAuthError: Error, Sendable, Hashable { case cancelled, failed(String) }
```

Domain errors stay with their owners (`RollupParseError` 04,
`ReminderInputError` is dropped with `ReminderMath`, C-11). The store's
`retryable(_:online:)` (02) reads `XRPCError.status` and `code` (the three
session codes keep an op queued, 03 §2.3), and its space lane's hold reads
`code`, `status` and `message` (03 §2.3, 02).

### 3.6 Network client protocols (owner 03)

```swift
// Net/HTTPTransport.swift  (absorbs QueryValue/QueryItems from 03's Net/JSEncoding.swift)
public enum HTTPMethod: String, Sendable { case GET, POST, HEAD }
public struct HTTPRequest: Sendable { /* method, url, headers, body, timeout, followRedirects (03 §3.3) */ }
public struct HTTPResponse: Sendable { /* status, lowercased headers, body; header(_:) */ }
public protocol HTTPTransport: Sendable { func send(_ request: HTTPRequest) async throws -> HTTPResponse }  // throws only without a response
public final class URLSessionTransport: HTTPTransport, @unchecked Sendable
public enum QueryValue: Sendable, Hashable { case string(String), int(Int), bool(Bool), list([String]) }
public typealias QueryItems = [(String, QueryValue?)]                     // ordered; nil value = pair dropped (JS v != null)

// Net/BFF/RepoAgent.swift: the ONE repo protocol (01's RepoClient is removed)
public protocol RepoAgent: Sendable {
    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue
    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON   // added: sample records (C-33)
    func procedure(_ nsid: String, input: JSONObject, timeout: TimeInterval?) async throws -> JSONValue  // nil = 30 s
    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue
}
// + `procedure(_:input:)` (timeout nil) in an extension, and 03 §3.5's typed extensions (repo / space /
//   memberspace / bsky; the October 29 alpha, never simplespace or a credential method) returning
//   GetRecordOutput, WriteOutput, ListRecordsOutput(ListedRecord), SpaceListRecordsOutput, SpaceMember.
public struct XRPCAgent: RepoAgent { /* over BFFClient */ }

public actor BFFClient { /* 03 §3.4 verbatim: initialize, beginSignIn, abandonSignIn and
                            completeSignIn(callbackURL:attempt:) (all three internal; C-15), restoreEarly (internal),
                            revalidate, loginURL, resolveAuthURL, signOut, proxyCall(…, timeout:),
                            readSpace(space:collections:dids:record:), groupHost(_:params:), uploadBlob,
                            statusUpdates, agent, capabilities: BFFCapabilities, authErrorDescription */
    // ADDED (C-33): the raw /oauth/proxy body, so key order survives for OrderedJSON. proxyCall
    // decodes the same bytes; status and error handling are shared, not duplicated.
    public func proxyCallData(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                              atprotoProxy: String? = nil) async throws -> Data
}
// XRPCAgent.queryOrdered = OrderedJSON.parse(proxyCallData(.GET, nsid, …)), then its `data` member
// exactly where proxyCall unwraps it.
public struct AppViewClient: Sendable { public init?(config: AppConfig, transport: any HTTPTransport)
    public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse }        // nil client = dark AppView
public struct PublicAppView: Sendable { /* 03 §3.7 */ }
public actor IdentityResolver { /* 03 §3.7; also replaces 05's DidResolver */ }
```

### 3.7 `StoreServices` (owner 02 for the shape, 03 implements `LiveStoreServices`)

Reconciled signature (C-6). Lens in, lens out where a 01 lens exists (C-7).

```swift
// Store/Core/StoreEnvironment.swift
public protocol StoreServices: Sendable {
    // trackerService.js
    func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]            // paged; byNewest
    func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]               // byEntryTime per tracker
    func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord]
        // sorted exactly as the JS loader of THAT collection sorts (byNewest; `checkin` byOccurrence)
    func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord?   // nil = absent (isRecordNotFound)
    func loadBskyProfileRecord(did: String) async -> JSONObject?
    // raw repo I/O for the drain and confirmSingleton
    func getRecord(did: String, collection: String, rkey: String) async throws -> JSONObject?    // nil = not found
    func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws
    func deleteRecord(did: String, collection: String, rkey: String) async throws
    func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws
    func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws
    // the head gate (02 §2.5): describeRepo's DID document → the account's PDS origin, then that
    // PDS's public com.atproto.sync.getLatestCommit (3 s)
    func repoPds(did: String) async throws -> String?            // throws: the call failed, ask on the next load;
                                                                 // nil: the document names no http(s) PDS
    func latestCommitRev(pds: String, did: String) async -> String?   // nil on any failure or after 3 s
    // connectionService.js
    func listForeignRecords(did: String, collection: String, maxPages: Int, stopBefore: Date?) async throws -> ForeignRecordsPage
        // records, capped (only when the cap stopped a read that still needed records), oldest (03 §2.8.3)
    func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview
    func listRepoCollections(did: String) async -> [String]?
    func fetchSampleFields(did: String, collection: String) async -> SampleFields
    // spaceService.js (never throws; failed = ordered, de-duplicated collections; 03 §2.8.2)
    func loadSpaceBundle(did: String, space: String) async -> SpaceBundle
    // postService.js
    func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult
    // didResolver.js
    func resolveHandleToDid(_ handle: String) async throws -> String?
}
public struct SpaceBundle: Sendable, Hashable { public var space: String; public var trackers: [RepoRecord]
    public var entriesByTracker: [String: [RepoRecord]]; public var folders: [RepoRecord]; public var challenges: [RepoRecord]
    public var participations: [RepoRecord]; public var failed: [String]
    public var failedWhy: [String: SpaceReadFailureKind]   // per failed NSID: .definite | .transient (03 §2.8.2)
    public var failedCode: [String: String]                // per definite failure that named its closed code
    public var truncated: [String] }                       // NSIDs whose listing stopped before its end
    // owner 02 (StoreTypes.swift); SpaceReadFailureKind is 03's (Services/SpaceService.swift)
// Services/ConnectionService.swift (owner 03)
public struct ForeignRecordsPage: Sendable, Equatable { public var records: [JSONValue]; public var capped: Bool; public var oldest: ForeignOldest? }
public struct ForeignOldest: Sendable, Equatable { public var at: Date?; public var value: JSONValue }
// Services/PostService.swift (owner 03)
public struct Mention: Sendable, Hashable, Codable { public var did: String; public var handle: String }   // Hashable added (06)
public struct ComposedPost: Sendable, Hashable { public var message: String; public var mentions: [Mention]
    public var embed: JSONObject?; public var ogImageUrl: URL?; public var langs: [String]? }
public struct PostResult: Sendable, Hashable { public var uri: String; public var cid: String?; public var rkey: String }
// Services/ConnectionService.swift (owner 03)
public struct ConnectionPreview: Sendable, Hashable { public var records: Int; public var entries: [SyntheticEntry]; public var capped: Bool }
public struct SampleFields: Sendable, Hashable { public var sample: OrderedJSON?; public var fields: [SamplePath]; public var count: Int? }
```

### 3.8 Clock, ids, connectivity, locale (owner 02)

```swift
// Store/Core/StoreEnvironment.swift
public protocol StoreClock: Sendable {
    func now() -> Date
    var cal: JSCalendar { get }        // the device zone at the time of the call
    var locale: Locale { get }         // the device locale (formatting only; copy is English, I-29)
}
public struct SystemStoreClock: StoreClock { public init() }                       // reads Date(), TimeZone.current, Locale.current
public struct FixedStoreClock: StoreClock { public init(now: Date, timeZone: TimeZone, locale: Locale) }   // tests, previews
public protocol IDSource: Sendable { func tid() -> String; func opId() -> String }
public struct SystemIDSource: IDSource { public init() }                           // TIDGenerator.shared (01 §4.12)
@MainActor public protocol ConnectivityProvider: AnyObject { var isOnline: Bool { get } }   // true until known otherwise
```

- `SystemStoreClock`, `SystemIDSource` and `TIDGenerator.shared` are the ONLY
  TrackerKit code allowed to call `Date()`, `TimeZone.current`,
  `Locale.current` or a random source. Every other TrackerKit function takes
  `now: Date` and `cal: JSCalendar` (and `locale: Locale` when it formats)
  as **parameters without default values** (C-31). Parameter labels are
  exactly `now:`, `cal:`, `locale:`.
- App views get the same values from the environment: `@Entry var
  storeClock: any StoreClock` set by `AppRootView`, and a minute tick from
  `TimelineView(.everyMinute)` (`MinuteClock`, 13 §1.3) passed as `now`.

### 3.9 `KeyValueStore` (owner 02)

```swift
// Store/Persistence/KeyValueStore.swift
public protocol KeyValueStore: Sendable {
    func string(forKey key: String) -> String?
    func setString(_ value: String?, forKey key: String)     // nil removes
    func data(forKey key: String) -> Data?
    func setData(_ value: Data?, forKey key: String)         // nil removes
    func removeAll(withPrefix prefix: String)                // per-DID cleanup on sign-out
}
public final class UserDefaultsKeyValueStore: KeyValueStore, @unchecked Sendable { public init(suiteName: String?) }  // App Group suite
public final class MemoryKeyValueStore: KeyValueStore { public init() }   // Mutex-backed; tests and previews
```

Keys are the web's localStorage keys verbatim (02 §3.6, 03 `HostSettings`,
04 `ClockMemory` `tracker-last-clock`, 11 `ui-theme`, `tracker-keyboard-shortcuts`,
03 `tracker-had-session`, `tracker-spaces-support`, `tracker-pending-ref`).
Native-only App Group keys: `runningClock` (`SharedClockMirror`, 21 §3.3) and
`focus-filter` (`FocusMirror`, 21 §12: `{ folderURI, quietSocial }`, written by
`TrackerFocusFilter.perform`, read by Home and the Today widget). Health keys
are neither `KeyValueStore` keys nor `UserDefaults`: they live in
`health-device.json` in the app sandbox (C-88), which replaces 20's
`health.linkedMetrics` (20 §5.4) and C-66's `health.syncHere`.

### 3.10 `JSCalendar` and the JS helpers (A6; `Util/Core/`)

```swift
// Util/Core/JSCalendar.swift (owner 04; 04 §3.2 verbatim plus the two marked additions)
public struct JSDateParts: Sendable, Hashable { /* year, month0, day, hour, minute, second, millisecond, weekday0 */ }
public struct JSCalendar: Sendable, Hashable {
    public let timeZone: TimeZone
    public init(timeZone: TimeZone)                          // no default (C-31)
    public static var current: JSCalendar { get }            // app target and SystemStoreClock only
    public func make(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ms: Int = 0) -> Date
    public func parts(of date: Date) -> JSDateParts
    public func startOfDay(_ date: Date) -> Date
    public func addingDays(_ n: Int, to date: Date) -> Date
    public func addingMonths(_ n: Int, to date: Date) -> Date
    public func addingYears(_ n: Int, to date: Date) -> Date
    public func startOfWeek(_ date: Date) -> Date            // Monday 00:00 (D-18)
    public func dayKey(_ date: Date) -> String               // `${y}-${MM}-${dd}`, year unpadded (= todayLocalDate)
    public func parseLocal(day key: String, hour: Int = 0, minute: Int = 0) -> Date?
    public var gregorian: Calendar { get }                   // ADDED: Calendar(identifier: .gregorian) in timeZone, for
                                                             // HealthKit intervals and UNCalendarNotificationTrigger only
}

// Util/Core/JSDate.swift (owner 01; was 01 Util/LocalDay.swift, 02 Util/ISOTime.swift)
public enum LocalDay { public static func string(from date: Date, cal: JSCalendar) -> String   // = cal.dayKey
                       public static func isValid(_ s: String) -> Bool }                        // ASCII ^\d{4}-\d{2}-\d{2}$
public enum ISOTime { public static func string(_ date: Date) -> String }                       // Date#toISOString
public enum JSDate { public static func parse(_ s: String?, cal: JSCalendar) -> Date? }         // Date.parse subset, nil = NaN

// Util/Core/JSNumber.swift (owner 01; was Util/JSNumber.swift)
public func jsRound(_ x: Double) -> Double                   // Math.round: ties toward +∞
public func jsNumberString(_ x: Double) -> String            // Number#toString
public func jsToFixed(_ x: Double, _ digits: Int) -> String  // Number#toFixed on the exact binary value

// Util/Core/JSCoercion.swift (owner 01; was Model/JSON/JSONCoercion.swift)
public func jsTruthy(_ v: JSONValue?) -> Bool
public func jsNumber(_ v: JSONValue?) -> Double              // JS Number(x); NaN for undefined
public func jsString(_ v: JSONValue?) -> String              // JS String(x) (06's JSText.string)

// Util/Core/JSText.swift (owner 06; absorbs 01 Util/JSString.swift and 05 Drafts.clampText)
public enum JSText {
    public static func isWhitespace(_ s: Unicode.Scalar) -> Bool   // ECMAScript WhiteSpace+LineTerminator; not U+0085, not U+200B
    public static func trim(_ s: String) -> String                 // String#trim (02/03 `jsTrim`)
    public static func trimEnd(_ s: String) -> String
    public static func collapseWS(_ s: String) -> String           // replace(/\s+/g, ' ')
    public static func removeAllWhitespace(_ s: String) -> String
    public static func utf16Count(_ s: String) -> Int              // JS .length (maxLength, slice, charAt)
    public static func utf16Prefix(_ s: String, _ n: Int) -> String   // slice(0, n); a cut pair drops the high surrogate
    public static func utf16LastIndex(of needle: Character, in s: String) -> Int
    public static func scalars(_ s: String) -> [Unicode.Scalar]    // Array.from(s)
    public static func scalarPrefix(_ s: String, _ n: Int) -> String   // Array.from(s).slice(0, n).join('') (01 clampCodePoints)
    public static func utf8Count(_ s: String) -> Int
    public static func clampText(_ s: String, graphemes: Int, bytes: Int = .max) -> String   // trackerDraft.clampText (05)
    public static func utf8Equal(_ a: String, _ b: String) -> Bool // JS === on strings (code units), for dedupe/identity
}

// Util/Core/JSCollation.swift (owner 01)
public func jsLocaleCompare(_ a: String, _ b: String) -> Int      // String#localeCompare (ICU root, 01 §4.14): -1, 0, 1

// Util/Core/FormURLEncoding.swift (owner 06; absorbs 03 JSEncoding and 11's jsURIComponent)
public enum URIComponent { public static func encode(_ s: String) -> String      // encodeURIComponent
                           public static func decode(_ s: String) -> String? }   // nil where JS throws URIError
public enum FormURLEncoding {
    public static func encode(_ s: String) -> String                              // URLSearchParams serializer
    public static func query(items: QueryItems) -> String                         // drops nil; list comma-joined; bool true/false (XRPC)
    public static func queryDroppingEmpty(_ pairs: [(String, String?)]) -> String // og.js#qs / appLink.js: drops nil AND ""
    public static func decodeForm(_ query: String) -> [(String, String)]          // "+" → space, then percent-decode (callback URL)
}

// Util/Core/JSFormat.swift (owner 04; 04 §3.2, with cal: replacing timeZone:)
public enum JSFormat { /* formatNum(_:locale:), formatCompact(_:locale:), formatReading(_:unit:dash:locale:),
                          pluralize, relativeTime(_:now:locale:cal:), timeLabel(_:locale:cal:), dayLabel(_:now:cal:locale:) */ }
// Util/Core/JSLocaleNumber.swift (owner 06)
public enum JSLocaleNumber { public static func fixed(_ n: Double, digits: Int, locale: Locale) -> String }
    // `plain` removed: use JSFormat.formatNum. `enGB(_:)` removed 2026-10-31: referrals.countWords
    // now formats in the device locale with formatNum (06 owns the file)
// Util/Core/DateWords.swift (owner 04)
public struct DateWords: Sendable { public init(locale: Locale, cal: JSCalendar)
                                    public func string(_ date: Date, _ template: DateTemplate) -> String }
// Util/Core/DayValue.swift (owner 04)
public struct DayValue: Sendable, Hashable { public var date: String?; public var value: Double? }
```

### 3.11 Logging (owner: this file)

```swift
// Util/Core/LogSink.swift
public enum LogLevel: String, Sendable { case debug, info, warning, error }
public struct LogSink: Sendable { public init(_ write: @escaping @Sendable (LogLevel, String) -> Void)
                                  public static let silent: LogSink; public func callAsFunction(_ l: LogLevel, _ m: String) }
```

TrackerKit never imports `os`; types that log (04 `project.missingLinkCtx`, the
drain) take a `LogSink`. The app passes one backed by
`Logger(subsystem: "to.atpota.tracker", category: …)`.

### 3.12 `ToastCenter` (owner 02; drawn by 11's `ToastHost` with 10's `ToastView`)

```swift
// Store/ToastCenter.swift
public enum ToastKind: String, Sendable { case info, success, error }
public struct ToastAction: Sendable { public let label: String; public let perform: @MainActor @Sendable () -> Void
                                      public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) }
@MainActor @Observable public final class ToastCenter {
    public struct Toast: Identifiable, Sendable { public let id: Int; public let message: String; public let kind: ToastKind
                                                  public let action: ToastAction?; public let dismissible: Bool }
    public private(set) var toasts: [Toast] = []
    public static let actionTTL: Duration = .milliseconds(8000)          // ACTION_TTL
    public init()                                                         // the app constructs it (§3 preamble)
    @discardableResult
    public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                     action: ToastAction? = nil, dismissible: Bool = true) -> Int
        // nil or .zero ttl: stays; a timed toast with an action lives max(ttl, actionTTL)
    public func dismiss(_ id: Int)
    public func hold(_ id: Int, _ held: Bool)   // holdToast: held, its clock stops; let go, it runs on with what was left
    public func isShowing(_ id: Int) -> Bool    // toastShowing
}
```

`hold` and `actionTTL` follow the web's `src/state/toastStore.js` on
`origin/main` (added 2026-10-31; WCAG 2.2.1): the web holds a toast while
focus or the pointer is inside it, and the app holds it while VoiceOver
focus, keyboard focus or an iPad pointer is inside it (10 §9.7). A toast with
no timer is unaffected.

11's `push(message, type:, ttl: 3.5s, action: (label, handler)?)` and 12's
`tone:`/seconds are this call: `toasts.push(text, .success, ttl: .milliseconds(2500))`.

### 3.13 Haptics intent (owner 05; app mapping 10 §5.7)

```swift
// Util/Platform/HapticIntent.swift (TrackerKit)
public enum HapticIntent: String, Sendable, CaseIterable { case select, light, medium, heavy, success, warning, celebrate }
public enum HapticsGate { public static func shouldFire(enabled: Bool?, reduceMotion: Bool) -> Bool }   // enabled != false && !reduceMotion
// Platform/Haptics.swift (app)
@MainActor enum Haptics { static func fire(_ intent: HapticIntent) }   // UIKit feedback generators, gated by HapticsGate
extension HapticIntent { var feedback: SensoryFeedback { get } }        // 10 §5.7 table; celebrate = .success then .impact(weight: .light)
```

The store's closure is `haptic: @escaping @MainActor (HapticIntent) -> Void`
(02's `HapticKind.light/.medium` are `HapticIntent.light/.medium`). Views use
`.sensoryFeedback(intent.feedback, trigger:)` gated the same way.

### 3.14 Router names (owner 11; route payload rule from 13)

```swift
// Util/Routing/Paths.swift (TrackerKit; owner 11)
public enum Place: String, Sendable, Hashable, Codable, CaseIterable { case home, trackers, friends, you }
public enum TrackerSuffix: String, Sendable, Hashable, Codable { case history, log }
public enum TrackerSettingsSection: String, Sendable, Hashable, Codable, CaseIterable {
    case details, input, goal, checkins, sharing, connection, health, more }   // health: native only (25 §3.3)
public enum NewTrackerStep: String, Sendable, Hashable, Codable, CaseIterable {   // /trackers/new[/details|goal|who|all]
    case kind, details, goal, who, all                                            // 05's FormStep + ONE_PAGE ("all")
    public var formStep: FormStep? { get }                                        // nil for .all (the one-page form)
}
public enum NewTrackerStart: String, Sendable, Hashable, Codable { case personal }  // ?in=personal (NewTracker.jsx:53): Private
                                                                                   // spaces' Just you; was 01's TrackerDestination,
                                                                                   // which left with the alpha (2026-11-01)
public enum Paths { /* path builders */ }
public enum RouteParser { /* recordTarget, tabForPath -> Place, isMe, recordKind, publicPageOf (I-3), flowOf,
                               the CALLBACK_PARAMS strip and the oauth/callback discard (C-15), legacy redirects (nav.js) */ }
// Util/Shell/GatePhase.swift also ports gate.js#signedOutView (landing | createAccount | public | signIn, I-3),
// flowBootShape and bootChrome (11 §2.1)

// App/AppRoute.swift (app; nonisolated per A3)
nonisolated enum AppRoute: Hashable, Codable, Sendable {
    case checkins, checkinSetup(id: String)                       // "new" creates
    case tracker(uri: String, suffix: TrackerSuffix?)
    case trackerSettings(uri: String, section: TrackerSettingsSection?)
    case profile(actor: String, tab: ProfileTab?)
    case activity(uri: String)                                    // was 11's .activity(did:rkey:)
    case challenge(uri: String), group(uri: String), groups
    case notifications, achievements, leaderboard, settings, blockedAccounts, spaces, invites, editProfile
    case acknowledgements                                         // native only, no web path (C-79)
    case appleHealth                                              // native only, no web path: 25 §6's review screen
    case notFound(path: String)
}
nonisolated enum FlowRoute: Hashable, Codable, Sendable, Identifiable {     // presented as fullScreenCover
    case checkin(id: String), checkinDone(id: String, rkey: String?)
    case newTracker(step: NewTrackerStep, kind: KindID?, startIn: NewTrackerStart?)      // 12's superset; .all = one page
    case newChallenge, newGroup
    var id: Self { self }
}
// App/AppRouter.swift
@MainActor @Observable final class AppRouter {
    var selectedTab: Place = .home                 // never a tab the TabView hides (27 SDK may crash, 23 §2.3)
    var homePath: [AppRoute] = []                  // one stored path per tab: [Place: NavigationPath]
    var trackersPath: [AppRoute] = []              // cannot be bound with a default subscript (23 §6.1)
    var friendsPath: [AppRoute] = []
    var youPath: [AppRoute] = []
    var flow: FlowRoute?
    let hints = RouteHints()
    // movers: the web names of 11 §1.2 with 13 §1.2's signatures; each returns Bool (false before launch)
}
// App/RouteHints.swift
@MainActor final class RouteHints { /* one-shot seeds keyed by URI/DID/check-in id: CheckinStart, CarriedUndo,
    NewChallengeHint, GroupHandoff, profile/activity/challenge hints (13 §1.2) */ }
struct CheckinStart: Sendable, Hashable { var rkey: String?; var card: String?; var fromSummary: Bool; var undo: UndoPlan? }  // 11 §1.2 location.state
struct CarriedUndo: Sendable, Hashable { var plan: UndoPlan; var text: String; var name: String; var reopen: Bool }
    // .checkinDone's `last`: 11 §4.7 `{ ...plan, text, name, reopen }` (11 may refine the types)
struct NewChallengeHint: Sendable, Hashable { var group: String?; var invitees: [PersonRef] }   // 13 §8.1
struct GroupHandoff: Sendable, Hashable { var add: [PersonRef]; var name: String? }            // 13 §6.6: people to add, name when unnamed

// Util/Checkin/CheckinFlowEngine.swift (TrackerKit; owner 11)
public struct UndoPlan: Sendable, Hashable {
    // exactly 11 §4.7's fields: uri, before { answered, skipped, entries }, added, edited, removed,
    // number, clock, stopped, milestone; field types as 11 §4.7 ports them
    public init(…)
}
```

Route cases carry only identifiers and small value enums; everything else
(records, people, undo plans, hints) rides `RouteHints`, consumed once on
appear, so routes stay `Codable` for state restoration. **Every type in an
`AppRoute`/`FlowRoute` payload is a TrackerKit (nonisolated) type that is
`Codable, Hashable, Sendable`, and declares `Codable` in its own file** (a raw
`String` enum gets no `Codable` unless declared; an app-side extension would
be a retroactive conformance). So 06's `ProfileTab` and 05's `KindID` add
`Codable` where they are declared, as `NewTrackerStart` above does (reproduced: without
it, `FlowRoute`/`AppRoute` fail with "does not conform to protocol
'Decodable'"). `FormStep` no longer rides a route (`NewTrackerStep` does).

**Native-only routes from 25:** `TrackerSettingsSection.health` (`RouteParser`
accepts `…/edit/health` in the app only; the web has no such section, so a
web link never names it), `AppRoute.appleHealth` (pushed from the Settings
and You rows, no web path, like `acknowledgements`), and 05's `KindID` gains
`case health` (`?kind=health`, New tracker's *From Apple Health* card, shown
only where Apple Health is available).

### 3.15 Composition root (owner 02 for wiring, 23 for the App)

```swift
// App/AppContainer.swift (was 02's StoreBootstrap, 23's AppStore, 21's AppStore.shared)
@MainActor final class AppContainer {
    static let shared: AppContainer                 // built once by AppContainer.live() on first access
    let config: AppConfig; let auth: AuthSession; let store: TrackerStore; let spaces: SpaceStore
    let sync: SyncStatus; let toasts: ToastCenter; let device: CheckinDeviceStore; let notifications: NotificationStore
    let onboarding: OnboardingState; let compose: ComposeRequests; let celebrations: CelebrationCenter
    let appView: AppViewTrust; let social: SocialCaches; let intelligence: IntelligenceService
    let reminders: ReminderCenter; let router: AppRouter
    let signOut: StoreSignOut                       // the SignOutCoordinator; built before `auth` (AuthSession.init takes it)
    let healthOverlay: HealthOverlay; let leveling: LevelingModel
    let healthDevice: HealthDeviceStore             // 25 §9.4; built before `store`, which takes `healthDevice:` beside `health:`
    let support: SupportModel                       // 13 file, 24 §6.7 behaviour
    let appStore: AppStoreSupport                   // added in N6.5: app `Platform/Store/` (24 §7.3); live() calls appStore.start()
    var intentService: any TrackerIntentService { get }   // 21 §3.5 adapter over the store
    static func live() -> AppContainer
    static func preview(_ fixture: PreviewFixture) -> AppContainer   // DEBUG; PreviewStoreServices + fixture-snapshot.json
}
```

`AppContainer.live()` calls `appStore.start()` so `Transaction.updates` is
observed before launch finishes, the same moment C-41 sets the notification
delegate (24 §7.1); `support` and `appStore` go into the environment in
`AppRootView`. Until N6.5 attaches StoreKit, `support.offers` stays
`.unavailable` (24 §0).

Preview pieces visible to the app (not only to tests): TrackerKit
`Store/Preview/PreviewStoreServices.swift` and `PreviewHealthSource.swift`
(whole files under `#if DEBUG`; Xcode builds the local package in the app's
configuration, so Release has neither), and the generated
`Tracker/Resources/Preview/fixture-snapshot.json` (`fixture.mjs`'s
`buildFixture().snapshot`, written by `ios/Tools/export-trackerkit-data.mjs`,
excluded from Release by §1.3 edit 8). `PreviewFixture` (app) loads that JSON
into `StoreSnapshot`; `Tests/TrackerKitTests/Support/FakeStoreServices` is
built on `PreviewStoreServices`. DesignGallery and every `#Preview` use
`AppContainer.preview`.

### 3.16 Other single-owner types every module meets

| Type | Owner, file | Shape (binding parts) |
|---|---|---|
| `Substrate`, `InputMethod`, `TrackerVisibility` (01's `Visibility`, renamed: SwiftUI exports `Visibility`, C-25), `Engagement`, `GoalType`, … every lexicon enum | 01, `Model/Enums.swift` | 01 §4.5; `LexEnum` (now `Codable`); there is no `TrackerDestination` (01 §4.5: a destination is a space URI or nil; New tracker's start is §3.14's `NewTrackerStart`) |
| `TrackerCollection`, `trackerNS`, `singletonRkey` | 01, `Model/Collections.swift` | 01 §4.8; the one registry |
| `RunningClock` | 02, `Store/Core/StoreTypes.swift` | `{ trackerUri: String, startedAt: String, category: String?, note: String? }`, Codable |
| `SessionConflict` | 04, `Util/Analytics/Analytics.swift` | `{ trackerUri, startedAt, sessions: [Stop] }`, `Stop { rkey, endedAt, seconds }`, Sendable, Hashable, Codable |
| `TrackerLabel`, `TrackerLabels` | 04, `Util/Labels.swift` | §7 C-23 |
| `GlyphName`, `TrackerGlyph` | 05, `Util/Trackers/TrackerGlyph.swift` | 20 cases in `TRACKER_GLYPHS` order; app `ConceptIcon(rawValue:)` maps them |
| `GoalStatus`, `GoalEngine` | 04, `Util/Goals/GoalEngine.swift` | 04 §3.5 |
| `CheckinDevice`, `CheckinWindow` | 04, `Util/Checkin/CheckinModel.swift` | 04 §3.11 (also the device store's value type) |
| `ReminderSchedule` | 04, `Util/Checkin/Reminders.swift` | 04 §3.11 (`kind: String` raw kept) |
| `CheckinPRNG.seed(id:date:)`, `CheckinPRNG.LCG` | 04, `Util/Checkin/CheckinModel.swift` | the only LCG |
| `FeedItem`, `FeedDay`, `FeedWords` | 06, `Util/Social/Feed/FeedItem.swift` | 06 §3.3 typed struct, hand-written `init(from:)` |
| `EngagementCounts` | 03, `Services/FeedService.swift` | `{ likeCount, likedByMe, comments: [ThreadComment] }` (was 03's `Engagement` struct) |
| `BFFCapabilities` | 03, `Net/BFF/BFFModels.swift` | 03 §3.4: `spaces`, `spaceTypes { personal, group, hostedGroup }`, `spacesEnv`, `spacesRefused`, `groups`, `spacesWildcard`, `groupHosts`, `scopeUnknown`; `normalized(_:)` is the web's `normalizeCapabilities`; read by 02's `SpaceStore` and 06's gate words (added 2026-11-01) |
| `SpaceReadResult`, `SpaceReadRecord`, `SpaceReadFailure`, `SpaceRecordKey` | 03, `Net/BFF/BFFModels.swift` | 03 §3.4: `/spaces/read`'s answer (`writers`, `partial`, `truncated`, `writersTruncated`, `failures [{ did?, code?, collections? }]`); `members` is gone (added 2026-11-01) |
| `SpaceProbe`, `SpaceProbeReason`, `SpaceSupportAnswer`, `SpaceReadFailureKind`, `SpaceRecord`, `SpaceRecordPage`, `GroupMember`, `GroupMembersRead`, `HostedAccess`, `HostedDetail`, `HostedGroupPart`, `HostedGroupsRead`, `SpaceChallengeField` | 03, `Services/SpaceService.swift` (`GroupHostMethod` beside `SpaceRecordKey` in `BFFModels.swift`) | 03 §3.8; `HostedGroupPart.isPrivate`/`isOpen` are the JS `private`/`open` (§5); `GroupMember.joined` is `Bool?` (nil = not known) (added 2026-11-01) |
| `ReportSubject`, `ReportType` | 06, `Util/Social/Moderation.swift` | 06 §3.9; `ReportService.submitReport` takes it |
| `PersonRef` | 06, `Util/Social/Moderation.swift` | `{ did: String?, handle: String?, name: String?, avatar: String? }` (13 needs did/avatar) |
| `AppViewState` | 06, `Util/Social/AppViewState.swift` | `case dark, unknown, live, offline` (offline: profile screens only) |
| `SharePayload` | 06, `Util/Social/Share/ShareText.swift` | the composer payload; `ComposeRequests.open(_: SharePayload)` (02's `ComposePayload`) |
| `ImageService`, `PreparedImage`, `EntryImageDraft` | 05, `Services/ImageService.swift` | `actor ImageService { init(agent: any RepoAgent, identity: IdentityResolver) }` |
| `PreparedJPEG`, `ImagePrep` | 05, app `Platform/ImagePrep.swift` | `PreparedJPEG: PreparedImage`; strips ALL metadata (C-56) |
| `StoreRefusal`, `OkResult` | 02, `Store/Core/StoreTypes.swift` | `OkResult { ok, rkey?, refusal: StoreRefusal? }`; `CounterResult` and `ConnectionSyncResult` carry `refusal` too (02 §3.2); `public enum StoreRefusal: Sendable, Hashable { case archived, connected, guardrail(String), linkedMilestone, clockOrphaned, clockNotLoaded, clockArchived, leak(LeakRefusal, LeakPlace), notLoaded(NotLoadedRefusal), checkinCap, space(String), closedGroup(String), dayNotLoaded; public var message: String }`, `message` = the exact 02 §2.21 text (`guardrail` carries `checkGuardrail(...).message`; `space` the spaces store's fixed toast, which no longer appends `e.message`; `closedGroup` the closed code, its message `closedWords(code)`, the JS `{ ok: false, refused: 'closed' }`; `dayNotLoaded` "That day hasn’t loaded yet. Try again in a moment.", the JS `refused: 'not-loaded'`); `LeakRefusal: String` raw `folder widget milestone challenge like comment checkin drained` (the old `checkinSpaceTracker` is `.leak(.checkin, place)`); `LeakPlace: Sendable, Hashable { place: String; noun: String }` is the JS `privatePlace(uris)`: `place` from 06's `Groups.placesWords(_:me:)` over the spaces the URIs name (your own space "your private space", someone else's "a private space", an app-made group "a private group", an Open Social group "a group"; a space and a group joined with " or ", groups of both kinds "a group"; "a private space" when none is named), `noun` `space`, `group` or `space or group`; `LeakRule.place(of:me:)` builds it over the URIs the refusal names (02 §1.1), and the message is `LeakRule.words(kind, place)`, 02's `LEAK_REFUSED` verbatim (a group is never called a space); `NotLoadedRefusal: String` raw `preferences profile checkins`, `message` = 02's `NOT_LOADED` text (a raw-value enum cannot hold a dynamic message; added 2026-11-01: `closedGroup`, `dayNotLoaded`, `LeakPlace`, `checkin`, `drained`) |
| `AutoEntryDiff` | 02, `Store/Pure/AutoEntryDiff.swift` | §7 C-9 |
| `HealthLink` | 20, `Model/Defs/HealthLink.swift` | §7 C-8 (+ `publishFrom`, 25 §9.3) |
| `HealthPolicy`, `HealthPresets`, `HealthTier`, `HealthFlags` | 25, `Util/Health/HealthPolicy.swift` | 25 §9.4; the allow-list of everyday metrics decides the tier (C-83) |
| `HealthGate` (+ `HealthLinkState`, `HoldReason`, the decisions) | 25, `Util/Health/HealthGate.swift` | 25 §9.4 with its hold order; runs before every read, save and publish (C-84) |
| `HealthLinkFlow` | 25, `Util/Health/HealthLinkFlow.swift` | 25 §9.4; the link sheet's state machine (value type, effects out) |
| `HealthDeviceStore`, `HealthDeviceFile` | 25, `Store/HealthDeviceStore.swift` | `@MainActor @Observable public final class HealthDeviceStore { public init(file: (any HealthDeviceFile)?, log: LogSink) }` over 25 §9.4's `HealthDeviceState` (C-88) |
| `TrackerIntentService`, `TrackerSnapshot`, `CheckinSnapshot`, `RunningClockSnapshot`, … | 21, `Intents/IntentFacade.swift` | 21 §3.5 with `Checkin` spelling, typed `Substrate`/`TrackerLabel`; every snapshot struct `Codable` (they go in the widget file); members added in §3.17; `TrackerSnapshot` also carries `groupOpen` (a group host's admins opened its group to anyone) and `closedLine` (`SpacesView.closedLockOf(t)?.line`, 06, from the record's `held`), and `WidgetSnapshot.build` fills `closedLine` from each record and sets `groupOpen` false (21 §3.5; added 2026-11-01) |
| `WidgetSnapshot`, `WidgetSnapshotReader` | 21, `Intents/WidgetSnapshot.swift` | §3.17; the only file widgets read (§7 C-16) |
| `IntentInbox`, `InboxRequest`, `InboxFile` | 02 (21 for the Apple halves), `Store/IntentInbox.swift` | §3.17, §7 C-16 |
| `HealthSource`, `HealthOverlay` | 20 (behaviour), `Util/Health/HealthSource.swift`, `Store/HealthOverlay.swift` | §3.17, §7 C-81 |
| `SharedContainer` | 21, `Store/Persistence/SharedContainer.swift` | `groupID`, `url() -> URL?` (nil on Linux / missing group); no `defaults` member (Apple-only code builds `UserDefaults(suiteName: SharedContainer.groupID)`, §5) |
| `SpaceStoreServices`, `SpaceStore.GroupRow`, `HostedPart` | 02, `Store/SpaceStore.swift` | 02 §3.8: the spaces store's seam (iOS-only, so it can be faked), its value types 03's (`SpaceProbe`, `SpaceProbeReason`, `GroupMember`, `GroupMembersRead`, `HostedGroupPart`, `HostedGroupsRead`); 03's `LiveSpaceStoreServices` (`Services/LiveStoreServices.swift`) implements it over `SpaceService` and `BFFClient`; `HostedPart` is a hosted row's own fields (`isPrivate`, `isOpen`, `stuck`, `known`, `hostRefused`, …), built from the cached `HostedGroupPart` (added 2026-11-01) |
| `StoreSignOut` | 02, `Store/StoreSignOut.swift` | `@MainActor public final class StoreSignOut: SignOutCoordinator { public init(store:spaces:device:) }`, the implementer of 03's protocol (C-47), including the early sign-in's `holdLoadsUntilAnswered()` and `resetAfterEarlySignIn()` (03 §3.4, added 2026-11-01) |

### 3.17 Widget snapshot, intent inbox and Health overlay (owners 21, 02, 20; added by this file)

21 never defines the widget file and 13/11 each assumed their own "App Group
snapshot", so the shapes are fixed here. Bodies follow the named owners.

```swift
// Intents/IntentFacade.swift (TrackerKit, owner 21): 21 §3.5 plus these members and types
public struct ChallengeSnapshot: Sendable, Hashable, Codable { public var id: String; public var name: String; public var ruleLine: String }
public struct ChallengeStandingSnapshot: Sendable, Hashable, Codable {   // owner 13 (§18 words)
    public var challenge: ChallengeSnapshot; public var rank: Int?; public var of: Int?
    public var figure: String; public var gapLine: String?; public var startsLine: String?; public var endsAt: Date? }
public protocol TrackerIntentService: Sendable {
    // … 21 §3.5's members (Checkin spelling) …
    func challenges() async throws -> [ChallengeSnapshot]                            // ChallengeEntity/Query (13 §18)
    func challengeStanding(id: String, now: Date) async throws -> ChallengeStandingSnapshot?   // ChallengeStandingIntent
    func inviteLink(challengeID: String) async throws -> URL?                        // ShareInviteLinkIntent
    func exportAll(now: Date) async throws -> Data                                   // ExportDataIntent (ExportData.exportAllFile)
    // func addRow(trackerID: String, values: String) async throws   (only if LogRowIntent ships, phase 2, 21 §7.9)
}

// Intents/WidgetSnapshot.swift (TrackerKit, owner 21)
public struct WidgetSnapshot: Sendable, Hashable, Codable {
    public static let currentVersion = 1
    public var version: Int; public var did: String?; public var writtenAt: String        // ISO
    public var trackers: [TrackerSnapshot]; public var folders: [FolderSnapshot]; public var checkins: [CheckinSnapshot]
    public var doneToday: [String]                       // tracker URIs done today (Today widget, MarkDone control)
    public var nextCheckin: NextCheckinSnapshot?         // NextCheckin.summary (11): name, line, upcoming slot dates
    public var today: DayProgressSnapshot
    public var challenge: ChallengeStandingSnapshot?     // the one ending soonest (13 §18 widget)
    public init(…)
    public static func build(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], folders: [FolderRef],
                             checkins: CheckinsRef?, device: [String: CheckinDevice], running: RunningClock?,
                             challenge: ChallengeStandingSnapshot?, did: String?, now: Date, cal: JSCalendar) -> WidgetSnapshot
}
public struct NextCheckinSnapshot: Sendable, Hashable, Codable { public var id: String; public var name: String
    public var line: String; public var slots: [Date] }                                   // owner 11
public struct WidgetSnapshotReader: Sendable {          // a plain reader; NOT a TrackerIntentService
    public init(url: URL?)                              // SharedContainer.url()/widgets/widget-snapshot.json
    public func read() -> WidgetSnapshot?               // nil: missing, undecodable, or version ≠ currentVersion
}

// Store/IntentInbox.swift (TrackerKit, owner 02): Linux-safe half
public struct InboxRequest: Sendable, Hashable, Codable {
    public enum Kind: Sendable, Hashable, Codable {     // exactly the mutating TrackerIntentService methods
        case logNumber(trackerID: String, value: Double), setDone(trackerID: String, done: Bool), clearDay(trackerID: String)
        case startClock(trackerID: String, category: String?), stopClock
        case addListEntry(trackerID: String, text: String, title: String?, choice: String?)
    }
    public var id: String; public var at: String; public var day: String; public var kind: Kind   // at = ISO, day = local day key
}
public protocol InboxFile: Sendable {                  // implemented by TrackerIntents' CoordinatedInboxFile
    func append(_ line: Data) throws
    func drainAll() throws -> [Data]                     // read + truncate as one coordinated operation
}
@MainActor public final class IntentInbox {
    public init(file: any InboxFile, store: TrackerStore, log: LogSink)
    public func drain()                                  // replays each request through the store action, in order, with its `at`/`day`
}
// Store actions the replay needs (02 adds the time parameter; nil = clock.now(), so screens are unchanged):
//   startClock(_:category:note:at:), stopClock(at:), tapToggle(_:entries:note:date:at:), untapToggle(_:entries:date:),
//   logNumber(…, date:) and clearDay(_:date:) (exist), addListEntry(…, date:, at:)

// Util/Health/HealthSource.swift (TrackerKit, owner 20): the TrackerKit ↔ HealthKit seam (20 §11 asks for it)
public protocol HealthSource: Sendable {
    func dailyValues(_ link: HealthLink, days: [String], cal: JSCalendar) async throws -> [HealthDayValue]
    func events(_ link: HealthLink, since: Date, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]   // per-sample links
    func save(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink, editedAt: Date) async throws    // write links
    func delete(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink) async throws
}
// app Platform/Health/HealthSync.swift implements it; TrackerStore takes `health: (any HealthSource)?` (nil on Linux,
// in tests without Health, and on a device without Health access) and `healthDevice: HealthDeviceStore` (25)

// Util/Health/HealthAccess.swift (TrackerKit, owner 25): the seam to HealthKit's status calls. Metric ids in,
// never HealthKit types; the app's `nonisolated struct HealthAccessProbe` implements it (25 §9.7)
public protocol HealthAccess: Sendable {
    func isAvailable() -> Bool
    func requestStatus(read: Set<String>, save: Set<String>) async -> HealthRequestStatus   // a throw → .unknown
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String]     // metric id → first whole known day
}

// Store/HealthOverlay.swift (TrackerKit; owner 02 file, 20 behaviour, 25 merge rule)
@MainActor @Observable public final class HealthOverlay {
    public init(cacheURL: URL?)                          // app sandbox Application Support/health-overlay.json (§2)
    public private(set) var entriesByTracker: [String: [EntryRef]]   // synthesized `auto` entries, deterministic rkeys
    public private(set) var knownFrom: [String: String]  // tracker URI → the first whole day Apple Health shares (25 §9.7)
    public func replace(trackerURI: String, entries: [EntryRef], knownFrom: String?)
    public func forget(trackerURI: String); public func removeAll()   // unlink, sign-out
}
// TrackerStore+Selectors (owner 02)
public extension TrackerStore {
    var effectiveEntriesByTracker: [String: [EntryRef]] { get }   // 25 §9.5 step 3 (below), each list byEntryTime
    var glanceEntriesByTracker: [String: [EntryRef]] { get }      // effective minus the overlay entries of links where
                                                                  // HealthGate.onGlanceSurfaces is false (C-85)
    func readEntries(for trackerURI: String) -> [EntryRef]
}
```

Overlay rules: overlay entries are never enqueued, never written to
`StoreSnapshot` or the outbox, and never reach the PDS. **The merge (25 §9.5
step 3, replacing the old "overlay only while `health.publish != true`"):**
for a tracker this device reads (`HealthGate.read` says `.read`), its stored
entries with each stored `auto` entry replaced by the overlay entry of the
same rkey, plus the overlay entries that match no stored entry; an overlay
entry whose rkey matches a stored **manual** entry is dropped. Every other
tracker: stored entries only. So copied days are never counted twice, held
days still show, and a hand-logged day wins. Every display and derivation
reader on the app's own screens (Home, the tracker page, goal-engine call
sites, the check-in queue, insights, 22's on-device features) reads
`effectiveEntriesByTracker` / `readEntries(for:)`; the glance surfaces
(`WidgetSnapshot.build`, every intent, Spotlight, the Live Activity) read
`glanceEntriesByTracker` (C-85); leveling (XP keeps SQL parity),
persistence, the drain, the outbox and export read the stored
`entriesByTracker` (C-87).

---

## 4. Module ownership: every Swift file any spec proposes (and the files outside `ios/`, §4.7)

"Proposed as" lists other specs' paths or names for the same file; a file
listed there under another path does not exist. Owner = the spec whose
behaviour the file ports; it also owns that file's tests. Paths are relative
to `ios/Packages/TrackerKit/Sources/TrackerKit/` in §4.1, to the package
`Sources/` in §4.2, to `ios/` in §4.3–§4.6, and to the repo root in §4.7
(the backend, SQL and web files the port needs).

### 4.1 `TrackerKit`

**Model/** (owner 01 unless noted)

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Model/JSON/JSONValue.swift` | `JSONValue`, `JSONObject`, literals, accessors | 01 | 02 `Model/JSONValue.swift` |
| `Model/JSON/JSONCoding.swift` | `TrackerJSON` | 01 | 03 `Net/JSONBody.swift` |
| `Model/JSON/OrderedJSON.swift` | `OrderedJSON` | 01 (§3.1b) | |
| `Model/Lens/JSONConvertible.swift` | `JSONConvertible`, `LexEnum` (+ `Codable`) | 01 | |
| `Model/Lens/LexiconObject.swift` | `LexiconObject`, `LexiconRecord` | 01 | |
| `Model/Lens/RecordPatch.swift` | `RecordPatch`, `PatchValue` | 01 | 02 `Store/Core/StoreTypes.swift` (`PatchValue`, typealias) |
| `Model/RepoRecord.swift` | `RepoRecord`, lenses, `*Ref` aliases | 01 | 01 `Model/Lens/RecordRef.swift`; 02 `Model/RepoRecord.swift` |
| `Model/Collections.swift` | `trackerNS`, `TrackerCollection`, `Substrate` extensions, `singletonRkey` | 01 | 03 `Services/TrackerCollections.swift` |
| `Model/Enums.swift` | every lexicon enum incl. `Substrate`, `Engagement`, `GoalScope` | 01 | 02 `Substrate` |
| `Model/Defs/Goal.swift`, `TrackerDefs.swift`, `Connection.swift`, `SchemaDefs.swift`, `Milestone.swift`, `EntryDefs.swift` | shared def lenses | 01 | |
| `Model/Defs/HealthLink.swift` | `HealthLink` (+ `publishFrom`, 25 §9.3), `HealthLinkDirection`, `HealthAggregation`, `HealthCategoryMap` | 20 | 20 §10 proposal |
| `Model/Records/TrackerValue.swift` | `TrackerValue` (+ `health: HealthLink?`) | 01 | |
| `Model/Records/EntryValue.swift`, `SocialRecords.swift`, `ReportRecords.swift`, `Singletons.swift`, `Checkins.swift` | record lenses | 01 | |
| `Model/Kinds.swift` | `kinds.js`: `SubstrateMeta`, `PresetTile`, `Kinds` | 01 | 05 lists it too (reader only) |
| `Model/Spaces.swift` | `constants/spaces.js` on the October 29 alpha, 01 §4.10's names: `SpaceType` (`personal`, `group`, `hostedGroup`; `nsid`, `keyRule`, `displayName`, `collections` = `SPACE_COLLECTIONS`, `isGroup` = `GROUP_SPACE_TYPES`), `GroupKind` (`own`, `hosted`: `groupKindOf`'s answer), `personalSkey`/`hostedSkey` (`self`), `memberCollection` (`com.atproto.memberspace.member`), `groupHostDefault`, `spaceAcceptsCollection`, `isGroupSpaceType`, `isAppSpaceType`, `SpacePolicy` (`personal`, `group` with `publishMembers: true`), `SpaceRefusal` (the backend's refusal codes plus the client's own `closedToMembers`; `backendCodes` = `REFUSAL_CODES`, `goneCodes` = `GONE_REFUSALS`, `closedCodes` = `CLOSED_SPACE_CODES`, `closesGroup`), `HeldCode` (01 §1.4's held codes; raw values shared with `SpaceRefusal`, so a refusal noted on a read becomes the record's mark as is), `SpaceCopy` (`notEncrypted`, `alpha`, `ownGroupLead`, `hostedLead`, `hostedLookUp`, `hostedOpen`, `inviteSend`, `openUnknown`). `AppAccess`, `policyLabel` and `TrackerDestination` are gone (2026-11-01) | 01 | |
| `Model/Features.swift` | `FeatureFlags` (+ `healthCopying = true`, the App Review fallback of 25 §10.2) | 01 | |
| `Model/AppWords.swift` | `AppWords` (`name`, `tagline`, `description`: the web's `src/constants/app.js`, 01 §3.16, §4.17; I-2) | 01 | 06 `ShareText.appName`/`.tagline` (they now return `AppWords.name`/`.tagline`) |
| `Model/RecordOrder.swift` | `byEntryTime`, `byOccurrence`, `byNewest`, `Array.stableSorted(by:)` | 01 | 03 `TrackerSort` in `TrackerService.swift` |
| `Model/RecordBuilders.swift` | `RecordBuilders` (record shapes, `stripLinkedDone`, `toggledMilestones`, `projectPercent`, `entryTrackerUri`, `entryForStore`) | 01 | 03 free `stripLinkedDone`/`projectPercent`/`entryTrackerUri`/`entryForStore` |
| `Model/Schemes.swift` | `ColorSchemeDef`, `ColorSchemes` | 04 | |
| `Model/GamePresets.swift` | `GameTemplate`, `GamePresets` | 04 | |
| `Model/OnboardingPresets.swift` | `OnboardingPreset`, `Persona`, `OnboardingPresets` | 05 | |

**Util/Core/** (A6)

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Util/Core/JSCalendar.swift` | `JSCalendar`, `JSDateParts` | 04 | |
| `Util/Core/JSDate.swift` | `LocalDay`, `ISOTime`, `JSDate` | 01 | 01 `Util/LocalDay.swift`; 02 `Util/ISOTime.swift`; 20 `LocalDay` |
| `Util/Core/JSNumber.swift` | `jsRound`, `jsNumberString`, `jsToFixed` | 01 | 01 `Util/JSNumber.swift` |
| `Util/Core/JSCoercion.swift` | `jsTruthy`, `jsNumber`, `jsString` | 01 | 01 `Model/JSON/JSONCoercion.swift`; 06 `JSText.string` |
| `Util/Core/JSText.swift` | `JSText` | 06 | 01 `Util/JSString.swift`; 02/03 `jsTrim`; 05 `Drafts.clampText` |
| `Util/Core/JSCollation.swift` | `jsLocaleCompare` | 01 | 01 `Util/JSCollation.swift`; 03 `compare(_:locale:)` |
| `Util/Core/FormURLEncoding.swift` | `URIComponent`, `FormURLEncoding` | 06 | 03 `Net/JSEncoding.swift`; 11 `jsURIComponent` |
| `Util/Core/JSFormat.swift` | `JSFormat` | 04 | 05 "Format" |
| `Util/Core/JSLocaleNumber.swift` | `JSLocaleNumber` | 06 | |
| `Util/Core/DateWords.swift` | `DateTemplate`, `DateWords` | 04 | |
| `Util/Core/DayValue.swift` | `DayValue`, `EntryRef.dayValue` | 04 | 20 `DayValue` (→ `HealthDayValue`) |
| `Util/Core/LogSink.swift` | `LogSink`, `LogLevel` | 00 | |

**Util/** (pure models)

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Util/Scale.swift` | `Scale`, `toStored`, `fromStored`, `formatStored` | 01 | |
| `Util/SHA256.swift`, `Util/Base32.swift`, `Util/TID.swift` | hashing, base32, `TID`, `TIDGenerator`, `generateTid` | 01 | |
| `Util/RecordKeys.swift` | `deterministicEntryRkey`, `deterministicRkey`, follow/like/block/participant rkeys, `occurrenceRkey(checkinId:date:n:)`, `isValidCheckinId` | 01 | 04 `CheckinModel.occurrenceRkey/isValidCheckinId`; 03 `ReminderMath.occurrenceRkey` |
| `Util/AtURI.swift` | `buildAtUri`, `collectionOfPublicUri` | 01 | 03 `TrackerCollections.swift` |
| `Util/SpaceURI.swift` | `SpaceURI`, `ParsedSpaceURI` (URI functions only, 01 §4.10: `build`, `buildRecord`, `isSpace`, `parse`, `spaceOf`, `rkeyOf`, `shortLabel`, `groupKind` (the JS `groupKindOf`: `.own`/`.hosted`/nil), `hostedSpace(groupDid:)` (`hostedSpaceUri`), `didToRecordKey`/`recordKeyToDid`, `sameRepo`, which `LeakRule.canReference` builds on) | 01 | |
| `Util/Labels.swift` | `TrackerLabel`, `TrackerLabels` | 04 | 10 `TrackerKit/Labels/TrackerLabel.swift` |
| `Util/Dates.swift` | `Dates`, `WeekWindow`, `WeekColumn`, `DayBlock` | 04 | |
| `Util/Duration.swift` | `DurationText` | 04 | 05 "Duration" |
| `Util/NumMath.swift` | `NumMath` | 04 | |
| `Util/Metrics.swift` | `Metrics`, period types | 04 | |
| `Util/Readings.swift` | `Readings`, `ProjectContext`, … | 04 | |
| `Util/Pace.swift` | `Pace` | 04 | 12 `Pace.swift` |
| `Util/Completions.swift` | `Completions`, `CompletionSnapshot` | 04 | |
| `Util/Dataset.swift` | `DatasetSchema`, draft rows | 04 | 12 `Datasets/Dataset.swift` |
| `Util/Journal.swift` | `Journal`, `JournalItem`, `JournalDay`, `JournalPage` | 04 | 12 `Lists/Journal.swift` |
| `Util/AppVersion.swift` | `AppVersion` | 03 | |
| `Util/Analytics/Analytics.swift` | `Analytics`, `SessionConflict`, buckets | 04 | 02 `SessionConflict` |
| `Util/Analytics/Rollup.swift` | `RollupAST`, `Rollup` | 04 | 12 `Datasets/Rollup.swift` |
| `Util/Analytics/GameAnalytics.swift` | `GameAnalytics` | 04 | |
| `Util/Goals/GoalEngine.swift`, `GoalForm.swift`, `GoalText.swift` | goal engine, form, words | 04 | 12 `Forms/GoalForm.swift`; 05 "Goals" |
| `Util/Goals/GoalFormState.swift` | `GoalFormState` (useGoalForm reducer) | 12 | 12 §13 |
| `Util/Leveling/Leveling.swift`, `LevelText.swift` | leveling (+ `LevelingCache`, a `@MainActor` final class the `LevelingModel` owns (§6.1), `LevelingRevisions`, `LevelSource`, `LevelShown`: `cachedDeriveLeveling` and `useLeveling#levelShown`, 04 §2.14.5; added 2026-11-01), `LevelWords` | 04 | |
| `Util/Time/ClockMemory.swift` | `ClockMemory`, `Clocks` (incl. `armedClockTracker`) | 04 | 12 `Time/Clock.swift`, `LastClockStore`, `ArmedClock` |
| `Util/Time/TimeTracking.swift`, `TimeEntry.swift` | time tracking, time entry form | 04 | 12 `Time/TimeTracking.swift` |
| `Util/Time/ClockWords.swift` | `ClockWords.stopped/startedOver` (clock toast words) | 12 | 12 §13 |
| `Util/Time/CategoryListEditor.swift` | `CategoryListEditor` | 12 | |
| `Util/Project/Project.swift`, `ProjectSteps.swift` | projects, steps | 04 | 12 `Projects/*` |
| `Util/Project/ProjectStepsEditor.swift` | `ProjectStepsEditor` | 12 | |
| `Util/Games/Cricket.swift`, `Game.swift`, `GameScorecard.swift` | games | 04 | 12 `Games/*` |
| `Util/Games/CricketTurn.swift`, `GameMatchState.swift` | `CricketTurn`, `GameMatchState` | 12 | 12 `Games/CricketTurn.swift` |
| `Util/Checkin/CheckinModel.swift`, `CheckinQueue.swift`, `CheckinStreak.swift`, `CheckinFlow.swift`, `CheckinFlowMerge.swift`, `CheckinSetup.swift`, `Reminders.swift` | the check-in model | 04 | 11 §16 (usage map) |
| `Util/Checkin/LocalReminderPlanner.swift` | `LocalReminderPlanner`, `PlannedReminder` (built on `CheckinModel`) | 03 | 03 `Util/Reminders/LocalReminderPlanner.swift` |
| `Util/Checkin/NextCheckin.swift` | `NextCheckin.summary` | 11 | |
| `Util/Checkin/CheckinFlowEngine.swift` | `CheckinFlowEngine`, `CheckinFlowEffects`, `UndoPlan` (§3.14) | 11 | |
| `Util/Checkin/CheckinSetupState.swift` | useCheckinSetup status logic | 11 | 11 `CheckinSetupDraft` |
| `Util/Trackers/BoardGroups.swift`, `BoardTiles.swift`, `TrackerPage.swift`, `TrackerPageLog.swift`, `TrackerGlyph.swift`, `OneTap.swift`, `Kept.swift`, `EntryActions.swift`, `EntryGuardrails.swift`, `QuickLog.swift`, `FolderMembers.swift`, `PresetShape.swift`, `OwnRecords.swift` | trackers' pure models (`TrackerPage.swift` also holds the enums `MissingState` and `RemoteReadFailure` and the struct `LoadNotice`; `OwnRecords.swift` ports `ownRecords.js`: `OwnRecords.state(_:online:spaces:)` → `OwnRecordsState`, 05 §2.5.8) | 05 | 12 `Trackers/*` |
| `Util/Trackers/TrackersViewState.swift`, `FolderSheetDraft.swift`, `PhotoViewerState.swift` | value-type screen state | 12 | 12 `Screens/Trackers/TrackersViewState.swift` (@Observable) |
| `Util/Forms/TrackerDraft.swift`, `TrackerForm.swift`, `TrackerSettings.swift`, `Spec.swift` | forms | 05 | 12 `Forms/*` |
| `Util/Forms/PreviewReadings.swift` | `PreviewReadings` (`make`, `noted`: the web's `screens/tracker/settings/previewReadings.js`, `previewReadings` and `previewNoted`, the settings preview's tile, subtitle and connection note; added 2026-11-01) | 05 | |
| `Util/Forms/TrackerSettingsDraft.swift`, `CreateTrackerState.swift` | settings and create reducers | 12 | |
| `Util/Home/HomeModel.swift`, `HomeLetGo.swift` | Home | 05 | |
| `Util/Boards/ChartModels.swift` | `ChartModels` namespace, `WidgetModel`, chart enums | 05 | 05/12 `Boards/Charts.swift` (`Charts`) |
| `Util/Boards/Dashboard.swift` | `Dashboard` namespace, `ChartDraft`, `WidgetTile` | 05 | 12 `Boards/Dashboard.swift` |
| `Util/Boards/ChartSheetState.swift` | `ChartSheetState` | 12 | 12 `ChartDraft` state machine |
| `Util/Connections/Connections.swift` | `Connections` (+ `logsItself`, `tidTime`, `startOfLocalDay`, `datedByKey`, `partialReadFloor`), `KnownSource`, `SamplePath`, `SyntheticEntry`, `ConnectionNoteWords` (the web's `screens/tracker/settings/connectionNote.js`; added 2026-11-01) | 05 | 05 `Util/Connections/Connection.swift` (renamed: `Model/Defs/Connection.swift` exists in this target); 12 `Connections/*` |
| `Util/Connections/ConnectionForm.swift` | `ConnectionForm` | 05 | |
| `Util/Connections/ConnectionEditorState.swift`, `ConnectionFormState.swift` | editor and form state | 12 | |
| `Util/Export/ExportData.swift` | `ExportData`, `ExportFile` | 05 | 12 `Export/ExportData.swift` |
| `Util/Media/ImageBytes.swift` | `ImageBytes`, `GifClean` (`images.js`'s pure byte checks: `pngHasMetadata`, `gifWithoutMetadata`, `keepsOriginal`; tested on Linux; app `Platform/ImagePrep.swift` calls them first; added 2026-11-01) | 05 | |
| `Util/Emoji/EmojiSearch.swift`, `EmojiCatalog.swift` | emoji | 05 | 12 `Emoji/EmojiSearch.swift` |
| `Util/FirstRun/FirstRun.swift`, `FirstRunIdeas.swift`, `FirstRunProfile.swift`, `Onboarding.swift` | first run | 05 | |
| `Util/Landing/Landing.swift` | `LandingSample`, `LandingModel` | 05 | |
| `Util/You/YouSettings.swift`, `YouNotifications.swift` | You (`YouSettings.supportOfferState(…) -> SupportOfferState`, 05's `SupportOffer`, renamed, §5) | 05 | |
| `Util/You/SettingsRows.swift` | `SettingsRows.rows(...)` (+ the `appleHealth` row, which takes the Health link count, 25 §3.4; the `support` row's visibility is `SupportSheetModel.rowShown`, 24 §8.1) | 13 | 13 TrackerKit `SettingsRowsModel` |
| `Util/Agent/AgentInstructions.swift` | `AgentInstructions` | 05 | |
| `Util/Platform/HapticIntent.swift` | `HapticIntent`, `HapticsGate` | 05 | 02 `HapticKind` |
| `Util/Social/Feed/FeedItem.swift`, `FriendsFeed.swift`, `FriendsOccurrences.swift` | feed | 06 | 03 `FeedItem` placeholder in `FeedService.swift` |
| `Util/Social/Friends/FriendsProfile.swift`, `FriendsGroups.swift`, `FriendsBluesky.swift` | friends | 06 | |
| `Util/Social/Challenges/Challenge.swift`, `ChallengeEdit.swift`, `ChallengeReadings.swift` | challenges | 06 | 13 `ChallengeView` |
| `Util/Social/Challenges/ChallengeBoards.swift` | `ChallengeStandings`, `ChallengePeople`, `ChallengeDiscovery`, `GroupBoard` | 13 | 13 §20 board readers |
| `Util/Social/Groups/Groups.swift`, `GroupsJoin.swift`, `GroupsDraft.swift`, `GroupsNotes.swift` | groups | 06 | |
| `Util/Social/Spaces/SpacesView.swift`, `SpacesCreate.swift` | spaces (`SpacesView` and its value types, `SpaceGateInput`, `GroupRowView`: an iOS-only flattened group row, built from `SpaceStore.GroupRow` and its `HostedPart`, 06 §3.8; added 2026-11-01) | 06 | 12 `Spaces/SpacesView.swift` |
| `Util/Social/Engagement.swift` | `extension Engagement` (gate), `LikeCount` | 06 | 12 `Social/Engagement.swift`; 13 `Engagement` namespace |
| `Util/Social/Moderation.swift` | `Moderation`, `ReportType`, `ReportTarget`, `ReportSubject`, `ReportFailure`, `PersonRef` | 06 | 12 `Moderation/Moderation.swift`; 13 `PersonWords` |
| `Util/Social/Notifications.swift` | `Notifications` | 06 | |
| `Util/Social/EffectiveProfile.swift` | `EffectiveProfile` | 06 | 13 `Profile.effective` |
| `Util/Social/Referrals.swift` | `Referrals`, `InvitesModel` | 06 | |
| `Util/Social/AppViewState.swift` | `AppViewState` | 06 | 06 inside `Referrals.swift`; 13 `AppViewTrust.state` |
| `Util/Social/ThreadGate.swift`, `BlockSet.swift`, `ActorSearch.swift`, `SupportStatus.swift` | 13 §20 pure logic (`SupportStatus.isSupporter` reads `SupportSheetModel.isSupporter`, 24 §6.1) | 13 | |
| `Util/Social/SupportPlans.swift`, `AppStoreSubscription.swift`, `SupportSheetModel.swift`, `SupportWords.swift` | `SupportPlan`, `SupportPlans`; `AppStoreSubscription`, `AppStoreReading`, `SupportOffer`, `SupportOffersReading`, `SupportActivity`, `SupportTokenReading`; `SupportServerReading`, `SupportStatusRead` (the sheet's own status read, 24 §6.4), `SupportInputs`, `SupportSheetState`, `SupportAction`, `SupportSheetContent`, `SupportSheetModel` (the pure merge, `isMine`); `SupportWords` (every iOS support string) | 24 | 24 §6.1–§6.5 |
| `Util/Social/Share/RichText.swift`, `ShareText.swift`, `ShareCompose.swift`, `ShareBoard.swift`, `ShareLog.swift`, `ShareTriggers.swift`, `OG.swift` | sharing, `AppLinks`, `OGKind` | 06 | 12 `Boards/ShareBoard.swift`, `Sharing/*`; 13 `OG.shareUrl` |
| `Util/Routing/Permalinks.swift` | `Permalinks`, `RecordRoute`, `SplitURI` | 06 | |
| `Util/Routing/Paths.swift` | `Place`, `TrackerSuffix`, `TrackerSettingsSection`, `NewTrackerStep`, `Paths`, `RouteParser` | 11 | 12 `FlowRoute.newTracker(step: FormStep)` with `.all` |
| `Util/Shell/GatePhase.swift`, `SyncWords.swift`, `OverlayQueue.swift`, `StateToastRule.swift`, `KeyboardRules.swift`, `Theme.swift`, `LevelClaim.swift` | shell logic | 11 | 11 §16 |
| `Util/Auth/AuthWords.swift`, `PDSHosts.swift` | auth copy, PDS hosts | 11 | |
| `Util/Health/HealthMetric.swift` | `HealthMetric` ids, default aggregation and direction rules (no HealthKit), `isWritable` (non-empty share types, for `HealthPolicy.maySave`), `HealthMapping` (20 §9's table as data: substrate, input, aggregation, unit choices and scale per preset; new, 25 §11.2) | 20 | 20 §4 (split, C-8) |
| `Util/Health/HealthSyncID.swift`, `Intervals.swift`, `MoodMapping.swift`, `HealthDayValue.swift` | pure Health logic | 20 | 20 `DayValue` |
| `Util/Health/HealthSource.swift` | `HealthSource` protocol (§3.17) | 20 | 20 §11 "put HealthSync behind a small protocol" |
| `Util/Health/HealthPolicy.swift` | `HealthTier`, `HealthFlags`, `HealthPresetGroup`, `HealthPreset`, `HealthPolicy`, `HealthPresets` | 25 | 25 §9.4 |
| `Util/Health/HealthConsent.swift` | `HealthWhere`, `HealthRepo`, `ConsentOrigin`, `HealthChoice`, `CopyConsent`, `HealthReceipt`, `HealthDeviceEntry`, `HealthDeviceState` | 25 | 25 §9.4 |
| `Util/Health/HealthGate.swift` | `HealthLinkSource`, `DeviceWord`, `HealthRequestStatus`, `HealthSaveStatus`, `HealthTrackerFacts`, `HealthDeviceFacts`, `HoldReason`, `PublishMode`, `ReadDecision`, `SaveDecision`, `PublishDecision`, `FiguresWhere`, `SavingState`, `HealthLinkSummary`, `HealthActiveLink`, `HealthOffer` (`noOffer`, not `none`), `HealthLinkState`, `HealthGate` | 25 | 25 §9.4 |
| `Util/Health/HealthAccess.swift` | `HealthAccess` protocol (§3.17) | 25 | 25 §9.4 |
| `Util/Health/HealthLinkFlow.swift` | `HealthLinkFlow`, `HealthFlowEvent`, `HealthSystemResult`, `HealthOutcome`, `HealthApply`, `HealthFlowEffect` | 25 | 25 §9.4 |
| `Util/Health/HealthJoinConsent.swift`, `HealthReview.swift`, `HealthWords.swift` | `CheckboxWords`, `HealthJoinConsent`; `HealthReview`; `HealthWords` (every string of 25) | 25 | 25 §9.4 |

**DesignTokens/** (owner 10)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `DesignTokens/RGBA.swift`, `ThemedColor.swift`, `NeutralTokens.swift`, `LabelTokens.swift` | raw tokens | 10 `ios/TrackerKit/Sources/TrackerKit/DesignTokens/*` |
| `DesignTokens/Contrast.swift` | luminance, ratio, `ContrastPairs`, composites | same |
| `DesignTokens/DesignMetrics.swift` | radii, space, sizes, durations | same |
| `DesignTokens/ChartGeometry.swift` | MiniBars/MiniLine/TrendLine/Ring geometry, `MonthGridModel`, `HBarModel`, `ProgressSegments`, `BoardColumns`, `DayBoxesCounts` | same |
| `DesignTokens/A11yText.swift` | composed text (`initials(of:)` = Avatar's `initialsOf`, `formatElapsed`, `spokenDuration`, badge, MonthGrid words …) | same |
| `DesignTokens/StepValue.swift` | `StepValue` (decimals, JS rounding, `parseDecimal`) | 10 §13 (no file named) |

**Store/** (owner 02 unless noted)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Store/Core/StoreTypes.swift` | `LoadStatus`, `SingletonSlice`, `RunningClock`, `PendingReferrer`, result structs, `OkResult`, `StoreRefusal`, `SpaceBundle`, `ReferralReason`, `CounterOp`, `MilestoneStatus`, `ProjectPercent`, `ConnectionNote` (`uncounted`, `undated`), `ClockRef` (a timer op's `clocks` item) | 01 `RunningClock`; 02 `RecordPatch`, `SessionConflict`, `ToastKind`, `HapticKind` (moved out) |
| `Store/Core/StoreEnvironment.swift` | `StoreClock`, `SystemStoreClock`, `FixedStoreClock`, `IDSource`, `ConnectivityProvider`, `StoreServices`, `StoreFiles` | |
| `Store/Core/StoreCollections.swift` | slice maps keyed by `TrackerCollection` | |
| `Store/Outbox/OutboxOp.swift`, `Outbox.swift`, `OutboxLog.swift` | outbox; `OutboxOp.key(did:collection:rkey:space:)`; `Outbox.add` never throws (an op the log won't take stays in memory and `isDurable` turns false, 02 §3.5; added 2026-11-01); `Outbox.removeQueued(where:) throws` beside `delete(key:)` (one `{"del": key}` log line per op; the Health purge on stop, 25 §9.5 step 5) | 01 `opKey` |
| `Store/Persistence/StoreSnapshot.swift`, `SnapshotCache.swift`, `KeyValueStore.swift` | persistence | |
| `Store/Persistence/SharedContainer.swift` | App Group id and URL | 21 §3.3 (owner 21) |
| `Store/Pure/LeakRule.swift` | `LeakRule.canReference/namesSpace/spaceUrisIn/inferSpace/spaceOf/parentURIFields`, `LeakPlace` and `LeakRule.place(of:me:)` (the JS `privatePlace`, over 06's `Groups.placesWords`), `LeakRule.words(_:_:)` (`leakWords`, the `LEAK_REFUSED` strings) | 01 `Util/SpaceURI.swift` helpers |
| `Store/Pure/LoadJournal.swift`, `LocalOverlay.swift`, `ClockResolution.swift`, `Retryable.swift`, `MilestoneOps.swift`, `CheckinSetupNormalize.swift`, `GameScoring.swift`, `SpaceMerge.swift` | pure store logic | |
| `Store/Pure/HeldMarks.swift`, `SnapshotTrim.swift`, `TimerPlan.swift` | pure store logic added 2026-11-01 (02 §3.1): `markHeld` over a slice from `heldCodeFor`'s inputs; the snapshot's horizon loop and `trimmedDay`; `clockRef`, the `clocks` merge, `timerPlan`'s decision and `trackerReadWhole` | |
| `Store/Pure/AutoEntryDiff.swift` | `AutoEntryDiff` | 02 `ConnectionDiff.swift`; 20 `reconcile`, `DerivedEntry`, `EntryOp` |
| `Store/TrackerStore.swift` and `TrackerStore+Lifecycle`, `+Load`, `+Drain`, `+Spaces` (the spaces observer, held ops and marks, closed groups, `forgetSpaceRecords`; added 2026-11-01), `+Connections`, `+AutoShare`, `+Number`, `+Time`, `+List`, `+Dataset`, `+Game`, `+Entries`, `+Projects`, `+Trackers`, `+Folders`, `+Challenges`, `+Social`, `+Dashboards`, `+Singletons`, `+Checkins`, `+Occurrences`, `+Identity`, `+Selectors` | the store | |
| `Store/TrackerStore+Health.swift` | Health-derived entries: always into `HealthOverlay`; to the outbox through `AutoEntryDiff` only for the days `HealthGate.publish` passes, stamped `auto: true`, `backfill` from the decision, `visibility: "unlisted"`; the drain re-check of `auto` puts at flush; the purge of queued puts on stop; the `both`-input save path; consent order (receipt first, then the record patch) (02 file, 20 engine, 25 §9.5 gate) | |
| `Store/HealthOverlay.swift` | `HealthOverlay` (§3.17; owner 02 file, 20 behaviour, 25 merge rule) | |
| `Store/HealthDeviceStore.swift` | `HealthDeviceFile`, `HealthDeviceStore` (§3.16; 02's small-store pattern; reads throw for an unreadable file and hold writes until `reload()`) | 25 §9.2, §9.4 (owner 25) |
| `Store/StoreSignOut.swift` | `StoreSignOut: SignOutCoordinator` (C-47) | 03 names the protocol only |
| `Store/IntentInbox.swift` | `IntentInbox`, `InboxRequest`, `InboxFile` (§3.17; no `NSFileCoordinator`, no Darwin notifications: both are Apple-only and live in `TrackerIntents/Shared/`) | 21 §3.4 "shared outbox + Darwin notification" |
| `Store/SyncStatus.swift`, `SpaceStore.swift` (+ the `SpaceStoreServices` protocol, `SpaceStore.GroupRow`, `HostedPart`, 02 §3.8), `CheckinDeviceStore.swift`, `ShareLedger.swift`, `ToastCenter.swift`, `CelebrationCenter.swift`, `LoadErrorCards.swift`, `NotificationStore.swift`, `OnboardingState.swift`, `ComposeRequests.swift` | small stores (`LoadErrorCards`: the web's `loadErrorStore`, `count`, `shown`, `show() -> release`, 02 §3.8) | 10 `DesignSystem/Overlays/ToastCenter.swift`; 11 `SyncState`, `OnboardingStore` |
| `Store/LevelingModel.swift` | `LevelingModel` (port of `useLeveling`; read by 11's `LevelWatcher`, the You and Achievements screens) | 13 §10.2 (owner 13); 11 §2.11 "TrackerKit `LevelingModel`" |
| `Store/Social/AppViewTrust.swift`, `SocialCaches.swift` | `@MainActor @Observable` social state | 13 §1.3 (owner 13) |
| `Store/Social/ChallengeListModel.swift`, `ChallengeBoardModel.swift`, `GroupRowsModel.swift` (+ `GroupBoardModel`), `SupportModel.swift` | `ChallengeListModel`; `ChallengeBoardModel` (shared by Groups rows, Friends cards, the Home rail, `ChallengeStandingIntent` and the widget writer); `GroupRowsModel`, `GroupBoardModel`; `SupportModel` (all `@MainActor @Observable`, owner 13; `SupportModel` keeps 13 §12.7's server rules and gains 24 §6.7's App Store inputs, token and verify calls, `SupportVerifyOutcome`) | 13 §6.2, §7.3, §12.7 (app view models there) |
| `Store/Preview/PreviewStoreServices.swift`, `PreviewHealthSource.swift` | DEBUG-only fakes over the fixture (§3.15); tests build on them | 02 `Tests/Support/FakeStoreServices`; 20 §11 |

**Net/** (owner 03)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Net/AppConfig.swift` | `AppConfig` (`webAppURL`, `oauthCallbackURL` default `to.atpota.tracker://oauth/callback`, `termsURL: URL` default Apple's standard EULA, `privacyPolicyURL: URL?`; no `patreonURL`, 24 §6.6) | 06 `AppConfig.webAppOrigin` |
| `Net/HTTPTransport.swift` | transport, `QueryValue`, `QueryItems`, `URLSessionTransport` | 03 `Net/JSEncoding.swift` (QueryItems) |
| `Net/XRPCError.swift` | §3.5 | 01 `XRPCErrorInfo` |
| `Net/BFF/BFFClient.swift`, `BFFModels.swift`, `SessionTokenStore.swift`, `WebAuthenticator.swift`, `AuthSession.swift`, `RepoAgent.swift`, `XRPCAgent.swift`, `AtprotoOutputs.swift` | BFF and auth | 01 `RepoClient`, `FetchedRecord`, `PutRecordResult`, `ListRecordsPage`; 11 `AuthModel` |
| `Net/AppView/PostgRESTQuery.swift`, `AppViewClient.swift` | PostgREST | |
| `Net/Public/HostSettings.swift`, `PublicAppView.swift`, `IdentityResolver.swift` | public hosts, identity | 05 `DidResolver` |
| (removed) `Net/JSEncoding.swift`, `Net/JSONBody.swift`, `Net/MockTransport.swift` | → `Util/Core/FormURLEncoding.swift` + `Net/HTTPTransport.swift`; `Model/JSON/JSONCoding.swift`; `Tests/TrackerKitTests/Support/MockTransport.swift` | |

**Services/** (owner 03 unless noted)

| Canonical path | Proposed as |
|---|---|
| `Services/TrackerService.swift` | 01 `Services/TrackerService.swift` (merged here) |
| `Services/ProjectWriteChain.swift` | 01 `Services/ProjectWriteQueue.swift` |
| `Services/SpaceService.swift`, `ConnectionService.swift`, `PostService.swift`, `BskyService.swift`, `FriendsService.swift`, `FeedService.swift` (no `FeedItem`), `UserLevelCache.swift`, `ChallengeService.swift`, `DiscoveryService.swift`, `LevelingService.swift`, `NotificationService.swift`, `ReferralService.swift`, `ReportService.swift`, `LiveStoreServices.swift` (`LiveStoreServices` and `LiveSpaceStoreServices`, 03 §3.8) | |
| `Services/SupporterService.swift` (owner 03, behaviour 24 §6.6: `SupporterInfo.sources` decoded leniently, `appAccountToken(token:)`, `verifyAppStore(token:signedTransaction:signedRenewalInfo:)`, `SupportVerifyAnswer`) | 03 §3.8's `checkoutURL`, `portalURL`, `patreonURL`, `stripeEnabled` (removed, C-93) |
| `Services/ImageService.swift` (owner 05) | 12 `ImageService.resolveImageUrl`; 13 `Images.uploadBlobImage` |
| `Services/ProfileProbe.swift` (owner 05) | |
| (removed) `Services/TrackerCollections.swift`; `Util/Reminders/ReminderMath.swift` | → `Model/Collections.swift`; → `CheckinModel`, `CheckinPRNG`, `Reminders`, `JSCalendar` (C-11) |

**Intents/** (owner 21), **Intelligence/** (owner 22)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Intents/IntentFacade.swift` | `TrackerIntentService` (+ §3.17 members), `TrackerSnapshot`, `CheckinSnapshot`, `FolderSnapshot`, `RunningClockSnapshot`, `SessionSnapshot`, `ClockChange`, `DayProgressSnapshot`, `ChallengeSnapshot`, `ChallengeStandingSnapshot` (13) | 21 `TrackerKit/IntentFacade.swift` |
| `Intents/WidgetSnapshot.swift` | `WidgetSnapshot`, `WidgetSnapshot.build(...)`, `NextCheckinSnapshot` (11), `WidgetSnapshotReader` (a reader only) | 21 `SharedStoreReader` (its service half is `InboxIntentService`, §4.2); 11/13 "App Group snapshot" |
| `Intelligence/LogCatalog.swift`, `ProposedLog.swift`, `LogValidation.swift`, `QuickParse.swift`, `IdeaSpec.swift` (`IdeaShape`), `WeekFacts.swift`, `ChartFacts.swift`, `CopyStyle.swift` | Linux-safe halves | 22 `TrackerKit/Intelligence/*` |

**Resources/** (owner 05): `Resources/emojis.json`, `Resources/onboarding-presets.json`.

### 4.2 `TrackerIntents` and `TrackerIntelligence` (package `Sources/`)

Every file's whole content, imports included, sits inside `#if
canImport(AppIntents)` (TrackerIntents) or `#if canImport(FoundationModels)`
(TrackerIntelligence), plus `#if os(iOS)` around iOS-only symbols (§6.3).

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `TrackerIntents/TrackerIntentsPackage.swift` | `public struct TrackerIntentsPackage: AppIntentsPackage` | 21 | |
| `TrackerIntents/TrackerBackend.swift` | `TrackerBackend` (the `@Dependency`) | 21 | |
| `TrackerIntents/Shared/SharedClockMirror.swift` | running-clock mirror + control/widget reloads | 21 | |
| `TrackerIntents/Shared/WidgetKinds.swift` | widget and control kind constants (§2) | 21 | 21 `TimerControl.kind` |
| `TrackerIntents/Shared/CoordinatedInboxFile.swift` | `CoordinatedInboxFile: InboxFile` over `inbox/intents.jsonl` with `NSFileCoordinator` | 21 | C-16 |
| `TrackerIntents/Shared/InboxSignal.swift` | Darwin post/observe of `to.atpota.tracker.intent-inbox` (the C callback built in a `nonisolated` context, §6.4 pitfall 16) | 21 | C-16 |
| `TrackerIntents/Shared/InboxIntentService.swift` | `InboxIntentService: TrackerIntentService` for a non-app process: reads `WidgetSnapshotReader`, appends `InboxRequest`s, writes `SharedClockMirror` optimistically, posts `InboxSignal` | 21 | 21 `SharedStoreReader.service` |
| `TrackerIntents/Entities/TrackerEntity.swift`, `NumberTrackerEntity.swift`, `HabitEntity.swift`, `TimeTrackerEntity.swift`, `ListTrackerEntity.swift`, `FolderEntity.swift`, `CheckinEntity.swift`, `DayProgressEntity.swift`, `ChallengeEntity.swift`, `AppEnums.swift` (`SubstrateKind`, `MoodLevel`) | entities, enums (21 §6.1); `DatasetTrackerEntity.swift` only when `LogRowIntent` ships | 21 (`ChallengeEntity` from 13 §18) | 21 `CheckInEntity` |
| `TrackerIntents/Queries/TrackerEntityQuery.swift`, `NumberTrackerQuery.swift`, `HabitQuery.swift`, `TimeTrackerQuery.swift`, `ListTrackerQuery.swift`, `FolderQuery.swift`, `CheckinQuery.swift`, `ChallengeQuery.swift`, `TimeCategoryOptions.swift`, `ListChoiceOptions.swift` | queries, option providers | 21 | 21 `CheckInQuery` |
| `TrackerIntents/Intents/LogValueIntent.swift`, `MarkHabitDoneIntent.swift`, `StartTimerIntent.swift`, `StopTimerIntent.swift`, `ToggleTimerIntent.swift`, `AddNoteIntent.swift`, `RateMoodIntent.swift`, `GetStreakIntent.swift`, `GetTodayProgressIntent.swift`, `StartCheckinIntent.swift`, `OpenTrackerIntent.swift`, `SearchTrackersIntent.swift`, `ExportDataIntent.swift`, `SelectTimerControlIntent.swift` (`TimeTrackerEntity?`), `SelectHabitControlIntent.swift` (MarkDoneControl's `HabitEntity?`), `TodayWidgetConfigIntent.swift` (`@Parameter var folder: FolderEntity?`), `SeedFixtureIntent.swift` (DEBUG), `IntentFailure.swift` | the intent set | 21 | 11 `StartCheckinIntent`, `LogTrackerIntent`, `StopClockIntent`, `OpenHomeIntent` (both dropped, §5); 21 `StartCheckInIntent`, "config intents" (#16) |
| `TrackerIntents/Intents/LogRowIntent.swift` | phase 2, not v1 (21 §7.9); with `DatasetTrackerEntity` | 21 | |
| `TrackerIntents/Intents/ChallengeStandingIntent.swift`, `OpenChallengeIntent.swift`, `OpenFriendsIntent.swift`, `OpenNotificationsIntent.swift`, `ShareInviteLinkIntent.swift` | 13 §18 proposals, adopted by 21 | 21 | 13 §18 |
| `TrackerIntents/Snippets/TodaySnippetIntent.swift`, `TodaySnippetView.swift`, `ElapsedText.swift` | snippets | 21 | |
| `TrackerIntents/LiveActivity/TimerActivityAttributes.swift`, `TimerActivityController.swift` | Live Activity attributes and its `@MainActor` controller: `show(_ clock: RunningClockSnapshot, accountDID: String)`, `end()`, `reconcile(with:accountDID:)` (the caller passes the DID; this package cannot see the app's `AppContainer`, C-73) | 21 | 21 `AccountState.currentDID` |
| `TrackerIntents/Focus/TrackerFocusFilter.swift`, `FocusMirror.swift` | Focus filter; `FocusMirror` (App Group key `focus-filter`, §3.9) | 21 | |
| `TrackerIntents/Spotlight/TrackerSpotlight.swift` | indexing | 21 | |
| `TrackerIntelligence/ModelGate.swift`, `IntelligenceService.swift`, `Failure.swift`, `Prompts.swift` | gate, façade, failures, prompts | 22 | 22 `Prompts.xcstrings` (dropped) |
| `TrackerIntelligence/Generable/TrackerIdea.swift`, `WeeklyReflection.swift`, `NoteStarters.swift`, `ChartReading.swift`, `AltText.swift` | `@Generable` types | 22 | 11 `IdeaShape` (@Generable) |
| `TrackerIntelligence/Logging/LogSchema.swift`, `LogDecoder.swift`, `FindTrackersTool.swift`, `LogInWords.swift` | Log in words | 22 | |
| `TrackerIntelligence/Reflection/WeeklyReflectionViewModel.swift` | weekly reflection | 22 | 22 `WeeklyReflectionModel` |

`LogInWordsIntent` (22 §11.9) is not in v1: Log in words waits for an
artboard (I-17). If it ships it lives in the app target as
`Tracker/App/Intents/LogInWordsIntent.swift` (the only module that sees both
AppIntents and FoundationModels; neither package target may import the
other's framework), with `allowedExecutionTargets = .main`, and it does not
take the 10th App Shortcut.

### 4.3 App target `ios/Tracker/`

**App/** (owner 11 unless noted)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Tracker/App/TrackerApp.swift` | `@main`: `@UIApplicationDelegateAdaptor`, `AppDependencyManager` registration, `updateAppShortcutParameters`, `onOpenURL`, `onContinueUserActivity`, `scenePhase`, `.backgroundTask` | 11 `TrackerApp.swift`; 20, 21, 23 sketches |
| `Tracker/App/AppDelegate.swift` | starts Health observers at launch (owner 20) | 20 §5.4 |
| `Tracker/App/AppContainer.swift` | composition root (owner 02/23) | 02 `App/StoreBootstrap.swift`; 23 `AppStore`; 21 `AppStore.shared` |
| `Tracker/App/AppRootView.swift` | the gate + always-mounted hosts | 10 `App/RootView.swift`; 20/21/23 `RootView` |
| `Tracker/App/AppRouter.swift`, `AppRoute.swift`, `RouteHints.swift` (13) | navigation | 02 `App/Router.swift`; 23 `Router`, `Route`, `SheetRoute` |
| `Tracker/App/PhoneShell.swift`, `PadShell.swift`, `AppSidebar.swift` | shells | 10 `App/RootView.swift`, `App/AppSidebar.swift` |
| `Tracker/App/ScreenScaffold.swift`, `FocusScreen.swift`, `SyncStatusView.swift`, `RunningClockStrip.swift`, `BootView.swift`, `BootPlaces.swift`, `PublicShell.swift`, `PublicBar.swift`, `LoadRetry.swift`, `ScreenErrorView.swift`, `ThemeController.swift` | shell views (`BootPlaces`: each place's loading shape, 11 §2.1; `PublicShell` and `PublicBar`: a public page signed out, with `PublicBack`, 11 §2.15; `LoadRetry`: Try again on a screen's own failed-load card, the web's `useLoadRetry`, 11 §2.10) | 10 `App/ThemeController.swift` |
| `Tracker/App/BackWithSyncRow.swift` | `BackWithSyncRow` (10 §9.6 "BackWithSyncRow", the web's `app/Screen.jsx#BackWithSync`: a sub-page's back link with the phone's sync words beside it, the back slot of `PageHeader` and `SolidHero` on a phone; app target because it reads `SyncStatus`; owner 10; added 2026-11-01) | |
| `Tracker/App/AppConfig+InfoPlist.swift`, `AppVersion+Bundle.swift` | config readers (owner 03) | |
| `Tracker/App/MinuteClock.swift` (13), `ClockReader.swift`, `ClockActions.swift` (12), `ShareActions.swift` (13) | app-wide helpers | |
| `Tracker/App/Overlays/OverlayCenter.swift`, `OverlayHost.swift`, `ComposerSheet.swift`, `ComposerViewModel.swift` | overlays | 11 `ComposerModel.swift` |
| `Tracker/App/Toasts/ToastHost.swift`, `StateToast.swift` | toasts | |
| `Tracker/App/Effects/AppEffects.swift`, `LevelWatcher.swift`, `GoalWatcher.swift`, `ReconcileTimerWatcher.swift`, `CelebrationEffect.swift`, `SignInPrompt.swift`, `LoadErrorPrompt.swift` | effects (`AppEffects` also observes `InboxSignal` → `IntentInbox.drain()`, and `store.runningTimer` → `TimerActivityController.reconcile`, C-73) | |
| `Tracker/App/Effects/WidgetSnapshotWriter.swift` | writes `widgets/widget-snapshot.json` from `WidgetSnapshot.build` (debounced after store changes and after each `ChallengeBoardModel` read), then `WidgetCenter.shared.reloadTimelines(ofKind:)` (owner 21) | 21 §10, 11 §3.9, 13 §18 |
| `Tracker/App/Keyboard/ShortcutLayer.swift` | hardware keyboard | |
| `Tracker/App/Intents/TrackerShortcuts.swift`, `TrackerAppIntentsPackage.swift`, `IntentServiceAdapter.swift` | the one `AppShortcutsProvider`, the app's `AppIntentsPackage`, the `TrackerIntentService` adapter (owner 21) | 21 §3 |
| `Tracker/App/Preview/PreviewContainer.swift`, `PreviewFixture.swift` | DEBUG previews over `Resources/Preview/fixture-snapshot.json` with TrackerKit's `PreviewStoreServices`/`PreviewHealthSource` (§3.15; owner 23) | 20 §11 harness |

**DesignSystem/** (owner 10; file names as 10 §2, `ToastCenter.swift` removed, `ConfirmSheet.swift` added)

| Folder | Files |
|---|---|
| `Tracker/DesignSystem/Tokens/` | `Color+Tokens.swift`, `Environment+Design.swift`, `Typography.swift`, `Metrics.swift`, `Shapes.swift` |
| `Tracker/DesignSystem/Icons/` | `ConceptIcon.swift` |
| `Tracker/DesignSystem/Foundations/` | `ActionLink.swift`, `KbdHint.swift` |
| `Tracker/DesignSystem/Layout/` | `PageBody.swift`, `PageColumns.swift`, `Card.swift`, `Board.swift`, `Inspector.swift` |
| `Tracker/DesignSystem/Actions/` | `ConceptButtonStyle.swift`, `IconButton.swift`, `Pick.swift`, `PickGroup.swift` |
| `Tracker/DesignSystem/Choosing/` | `Segmented.swift`, `ChoiceCard.swift`, `ChoiceGroup.swift`, `CheckboxToggleStyle.swift`, `Swatches.swift`, `ChipToggle.swift`, `SelectMenu.swift`, `ChipRadio.swift`, `DayPicker.swift`, `Stepper.swift` |
| `Tracker/DesignSystem/Fields/` | `Field.swift`, `TextArea.swift`, `CharCount.swift`, `SearchField.swift` |
| `Tracker/DesignSystem/Lists/` | `Avatar.swift`, `Chip.swift`, `ListRow.swift`, `RowIcon.swift`, `SectionBlock.swift`, `Disclosure.swift`, `PageHeader.swift`, `SolidHero.swift`, `BackLink.swift`, `EmptyState.swift`, `Skeleton.swift`, `PrivacyNote.swift` |
| `Tracker/DesignSystem/Overlays/` | `ToastView.swift`, `SheetScaffold.swift`, `MoreMenu.swift`, `ConfirmSheet.swift` (spec'd by 13 §1.4, used by 11/12/13) |
| `Tracker/DesignSystem/Charts/` | `MiniBars.swift`, `MiniLine.swift`, `DayBoxes.swift`, `Ring.swift`, `TrendLine.swift`, `MonthGrid.swift`, `HBar.swift`, `ProgressBar.swift`, `ChartAX.swift` |
| `Tracker/DesignSystem/Data/` | `Tile.swift`, `TileSession.swift`, `TileQuote.swift`, `Ledger.swift`, `TrackerRow.swift` |
| `Tracker/DesignSystem/Social/` | `FeedCard.swift`, `FeedReplies.swift`, `Standings.swift`, `LevelCard.swift` |
| `Tracker/DesignSystem/Checkin/` | `SegmentedProgress.swift`, `CheckinHero.swift`, `CheckinCatchUp.swift`, `CheckinCard.swift`, `RatingInput.swift`, `AmountInput.swift`, `RepeatForm.swift`, `YesNoInput.swift`, `CountInput.swift`, `NoteInput.swift`, `ClockFace.swift`, `UndoStrip.swift`, `CheckinQueue.swift`, `CheckinPanel.swift` |
| `Tracker/DesignSystem/Shell/` | `Destinations.swift`, `SidebarColumn.swift` (presentational; `AppSidebar` fills it), `FocusBar.swift`, `StepList.swift` |
| `Tracker/DesignSystem/Gallery/` | `DesignGallery.swift` (DEBUG) |

**Screens/** (owner = the spec named; app `@Observable` view models end in `ViewModel`, C-25)

| Folder | Files | Owner |
|---|---|---|
| `Tracker/Screens/Home/` | `HomeView.swift`, `HomeHeader.swift`, `HomeEmptyStates.swift`, `HomeCheckinsSection.swift`, `CatchUpCard.swift`, `HomeTodaySections.swift`, `HomeFriends.swift`, `HomeChallengeCard.swift`, `WeekLedgerCard.swift`, `HomeViewModel.swift` | 11 |
| `Tracker/Screens/Checkin/` | `CheckinFlowView.swift`, `CheckinNotAskingView.swift`, `CheckinCardInput.swift`, one input per `CardKind` (`RatingCardInput.swift`, `AmountCardInput.swift`, `CountCardInput.swift`, `YesNoCardInput.swift`, `NoteCardInput.swift`, `ChoiceCardInput.swift`, `TimeCardInput.swift`, `GameCardInput.swift`, `ProjectCardInput.swift`), `WorkoutFormView.swift`, `CheckinContextColumn.swift`, `NoteSheet.swift`, `CheckinSummaryView.swift`, `CheckinSessionViewModel.swift` | 11 |
| `Tracker/Screens/Checkins/` | `CheckinsListView.swift`, `PauseAllSection.swift`, `CheckinSetupView.swift`, `CheckinSetupSections.swift`, `CheckinSetupViewModel.swift` (11 `CheckinSetupModel`), `RemindersSection.swift` | 11 |
| `Tracker/Screens/Log/` | `LogSheet.swift`, `LogTrackerPicker.swift`, `LogBodies.swift`, `JournalBody.swift`, `JournalPhotos.swift` | 11 |
| `Tracker/Screens/Onboarding/` | `FirstRunView.swift`, `IdeasStepView.swift`, `ProfileStepView.swift`, `SetupStepView.swift`, `FirstRunViewModel.swift`; `HealthStepView.swift` (the conditional first-run step, owner 25 §3.1) | 11 (Health step 25) |
| `Tracker/Screens/Landing/` | `LandingView.swift`, `SampleTile.swift` (the P7.5 board landing, 11 §10; was `SampleMoodCard.swift`), `DataLevelsView.swift` | 11 |
| `Tracker/Screens/Auth/` | `AuthFrame.swift`, `BrandMark.swift`, `SignInView.swift`, `CreateAccountView.swift`, `HandleField.swift` | 11 |
| `Tracker/Screens/Shared/` | `TrackerGlyphView.swift` (was 11 `TrackerGlyph`), `NotFoundView.swift` (11); `MissingRecordView.swift`, `LoadNoticeView.swift`, `TryAgainButton.swift`, `MadeToasts.swift` (12 §7.10); `HeldLines.swift` (12: `HeldRowNote`, a held tracker's few words in a row, the web's `spacesView#heldRowOf` drawn by `TrackerListRow` and Home's today rows; `ClosedLockLine`, `closedLockOf`'s one line on a tracker page, its foot and the log sheet, with `CLOSED_STOP_WORDS` beside a live Stop; added 2026-11-01); `SpaceLinkConfirmView.swift` (13: the web's `screens/shared/SpaceLinkConfirm.jsx`, `SpaceLinkConfirmView` and its `StatePage`, the ask before a group that isn't yours is read, `SPACE_COPY.openUnknown`; used by 12's `RemoteTrackerView` and 13's `GroupPageView`, `ActivityView` and `ChallengeView`; added 2026-11-01) | 11, 12, 13 |
| `Tracker/Screens/Trackers/` | `TrackersScreen.swift`, `TrackersHeader.swift`, `TrackersListView.swift`, `TrackerListRow.swift`, `TrackersStateViews.swift`, `GroupSelect.swift`, `FolderSheet.swift`, `FolderMenu.swift`, `BoardView.swift`, `BoardTileView.swift`, `BoardInspector.swift`, `TrackersListViewModel.swift`, `BoardViewModel.swift` (12's `TrackersViewState.swift` → TrackerKit) | 12 |
| `Tracker/Screens/Boards/` | `BoardControls.swift`, `BoardControlsViewModel.swift`, `BoardNameSheet.swift`, `DeleteBoardSheet.swift`, `DashboardView.swift`, `DashboardViewModel.swift`, `WidgetTileView.swift`, `ChartPicture.swift`, `ArrangeList.swift`, `ChartSheet.swift`, `ChartSheetViewModel.swift`, `BoardUndo.swift` | 12 |
| `Tracker/Screens/Tracker/` | `TrackerRouteView.swift`, `TrackerPageView.swift`, `TrackerPageViewModel.swift`, `TrackerBodyView.swift`, `TrackerFigure.swift`, `MonthSection.swift`, `AboutRows.swift`, `TrackerFootView.swift`, `HistorySection.swift`, `EntryImagesView.swift`, `RemoteTrackerView.swift`, `TrackerSkeleton.swift` (12 §7.1, added 2026-10-31), `OwnSpaceRecordView.swift` (`OwnSpaceRecordView` and its `OwnSpaceStateViewModel`: the web's `screens/tracker/OwnSpaceRecord.jsx`, one of your trackers at a space-form link this session doesn't read, "This tracker can’t be opened here" or didn't load with Try again, never gone; added 2026-11-01) | 12 |
| `Tracker/Screens/Tracker/Time/` | `TimeTopView.swift`, `TimeConflicts.swift`, `ReconcileCard.swift`, `TimePartsView.swift`, `TimeFootView.swift`, `TimeTrackerViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Journal/` | `JournalView.swift`, `JournalEntryRow.swift`, `PhotoViewerSheet.swift`, `DeletePhotosSheet.swift`, `JournalViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Project/` | `ProjectStepsView.swift`, `StepEditRow.swift`, `AddStepField.swift`, `LinkStepSheet.swift`, `ProjectStepsViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Game/` | `GameTopView.swift`, `GamePartsView.swift`, `GameFootView.swift`, `ScorecardView.swift`, `CricketBoardView.swift`, `MatchSheet.swift`, `GameMatchViewModel.swift`, `CricketTurnViewModel.swift` | 12 |
| `Tracker/Screens/TrackerSettings/` | `TrackerSettingsView.swift`, `TrackerSettingsViewModel.swift`, `SettingsSections.swift`, `DetailsFields.swift`, `InputFields.swift`, `GoalFields.swift`, `GoalFormViewModel.swift`, `WhoFields.swift`, `SharingSection.swift`, `ConnectionSection.swift`, `ConnectionFields.swift`, `ConnectionEditorViewModel.swift`, `ConnectionFormViewModel.swift`, `MoreSection.swift`, `CategoryEditor.swift`, `WordsEditor.swift`, `PicksEditor.swift`, `StepsEditor.swift`, `FieldsEditor.swift`, `GameEditor.swift`, `SettingsPreviewViewModel.swift`, `HealthSection.swift` (the Apple Health section of 25 §5, owner 25; 20's `LinkHealthButton.swift` is removed) | 12 (`HealthSection` 25) |
| `Tracker/Screens/Create/` | `NewTrackerFlow.swift`, `TrackerDraftViewModel.swift`, `KindStepView.swift`, `DetailsStepView.swift`, `GoalStepView.swift`, `WhoStepView.swift`, `OnePageView.swift`, `CreateStepList.swift`, `TrackerPreview.swift` (`DetailsStepView` uses 25's `HealthPresetPicker`, `WhoStepView` its `HealthDestinationChoice`) | 12 |
| `Tracker/Screens/Health/` | `HealthLinkSheet.swift`, `HealthLinkViewModel.swift`, `HealthChooseStep.swift`, `HealthStopStep.swift`, `HealthCopyStep.swift`, `HealthExplainerView.swift` (owns `.healthDataAccessRequest`, imports HealthKitUI), `HealthOutcomeView.swift`, `HealthPresetPicker.swift`, `HealthDestinationChoice.swift`, `AppleHealthView.swift`, `AppleHealthViewModel.swift` | 25 |
| `Tracker/Screens/Friends/` | `FriendsView.swift`, `FriendsFeedViewModel.swift`, `FriendsFeedSection.swift`, `FeedEmptyState.swift`, `FriendCardView.swift`, `FeedThreadView.swift`, `ThreadViewModel.swift`, `ActivityView.swift`, `ActivityViewModel.swift`, `PeopleSearchRow.swift`, `FindPeopleSection.swift`, `DiscoverSection.swift`, `DiscoverViewModel.swift`, `ChallengeDiscoveryViewModel.swift` (13 `ChallengeDiscoveryModel`), `GroupsCarousel.swift`, `GroupsRailCard.swift`, `FeaturedChallengeCard.swift`, `FriendsGroupsViewModel.swift`, `BlueskySuggestionsCard.swift`, `InviteMenu.swift`, `TrackThisToo.swift`, `FeedSkeleton.swift`, `ReadFailedLine.swift`, `ShowOlder.swift`, `UnresolvedLinkView.swift`, `Unliked.swift` (13 §1.1, added 2026-10-31) | 13 |
| `Tracker/Screens/Profile/` | `ProfileView.swift`, `ProfileViewModel.swift`, `ProfileHeader.swift`, `ProfileTrackersTab.swift`, `ProfileCheckinsTab.swift`, `ProfileBadgesTab.swift`, `PeopleListView.swift`, `FollowButton.swift`, `PublicTilesGrid.swift`, `ModerationController.swift` | 13 |
| `Tracker/Screens/Groups/` | `GroupsView.swift`, `GroupPageView.swift`, `GroupPageViewModel.swift` (13 `GroupPageModel`), `NewGroupFlow.swift`, `NewGroupViewModel.swift`, `NewChallengeFlow.swift`, `NewChallengeViewModel.swift`, `NewChallengeSteps.swift` (WhatStep, RulesStep, WhoStep, ChallengePreview), `PeoplePicker.swift`, `ChallengeIcon.swift`, `ChallengeLine.swift`, `OwnUnknownView.swift` (13 §1.1, added 2026-10-31), `HeardFromView.swift` (the web's `screens/groups/HeardFrom.jsx`: a group board some members' servers didn't answer for, the members heard from with no rank, then the one partial line with Try again; shared by the group page and a challenge's; added 2026-11-01) | 13 |
| `Tracker/Screens/Challenge/` | `ChallengeView.swift`, `ChallengePageViewModel.swift`, `ChallengeStandingsSection.swift`, `ChallengeFoot.swift`, `JoinChallengeSheet.swift`, `InviteChallengeSheet.swift`, `EditChallengeSheet.swift`, `ChallengeNotesSection.swift`, `ChallengeNotesViewModel.swift`, `ChallengeUnavailableView.swift`; `HealthJoinConsentView.swift` (the card part of 25 §3.5, used by `JoinChallengeSheet`, owner 25) | 13 (`HealthJoinConsentView` 25) |
| `Tracker/Screens/Leaderboard/` | `LeaderboardView.swift`, `LeaderboardViewModel.swift` | 13 |
| `Tracker/Screens/Notifications/` | `NotificationsView.swift` | 13 |
| `Tracker/Screens/Moderation/` | `ReportSheet.swift`, `ReportItems.swift`, `BlockWithUndo.swift` | 13 |
| `Tracker/Screens/Achievements/` | `AchievementsView.swift` | 13 |
| `Tracker/Screens/You/` | `YouView.swift`, `EditProfileView.swift`, `ProfileDraftViewModel.swift`, `BadgeIcon.swift`, `SupporterBadge.swift`, `LoadFailedCard.swift`, `YouFollowsViewModel.swift` (13 `YouFollowsModel`; both 13 §1.1, added 2026-10-31) | 13 |
| `Tracker/Screens/Settings/` | `SettingsView.swift`, `SettingsRowsView.swift` (was `SettingsRows.swift`), `SettingsRowsViewModel.swift`, `ChoiceSheet.swift`, `PauseCheckinsSheet.swift`, `SupportSheet.swift` (rewritten per 24 §8: plan buttons, `manageSubscriptionsSheet`, Terms · Privacy · Restore), `YourDataSheet.swift`, `SignOutSection.swift`, `BlockedAccountsView.swift`, `PrivateSpacesView.swift`, `SpaceSettingsViewModel.swift`, `InvitesView.swift`, `ReferralStatsViewModel.swift`, `ReferralSheet.swift` (+ `ReferralPromptCard`), `ReferralInviteViewModel.swift`, `AcknowledgementsView.swift` (C-79), `AgentAccessSheet.swift` (I-39), `NotLoadedNote.swift` (13 §1.1, added 2026-10-31) | 13 |

**Platform/**

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Tracker/Platform/Haptics.swift` | §3.13 | 05 (mapping 10 §5.7) | 02 same path |
| `Tracker/Platform/ImagePrep.swift` | `ImagePrep`, `PreparedJPEG` | 05 | 23 §6.10 sketch; 11 lists it as TrackerKit |
| `Tracker/Platform/DeviceTraits.swift` | reduce motion, idiom-free traits | 05 | |
| `Tracker/Platform/NetworkMonitor.swift` | `NWPathMonitor` → `store.connectivityChanged` | 02 | |
| `Tracker/Platform/Store/AppStoreSupport.swift`, `StoreKitMapping.swift` | `@MainActor @Observable final class AppStoreSupport` (the one StoreKit owner: `Transaction.updates` from launch, products, purchase through `PurchaseAction`, verify, finish, restore); `nonisolated enum StoreKitMapping` | 24 §7 | 03 `Platform/SupportLinks.swift` (deleted: no Stripe link-out, C-91) |
| `Tracker/Platform/Auth/ASWebAuthenticator.swift`, `KeychainTokenStore.swift` | auth glue | 03 | 23 `SwiftUIWebAuthenticator` (not used, C-15) |
| `Tracker/Platform/Notifications/ReminderCenter.swift` | `@MainActor final class ReminderCenter` (scheduler) + `nonisolated final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate`, held strongly by `ReminderCenter` and assigned in its `init` (C-41) | 03 (UI states and copy 11 §7.4) | 02/03 `Platform/ReminderCenter.swift`; 11 `ReminderScheduler` |
| `Tracker/Platform/ImageSession.swift` | `enum ImageSession { static let shared: URLSession }` (URLCache 32 MB / 256 MB), applied once in `AppRootView` with `.asyncImageURLSession(ImageSession.shared)` for avatars and `getBlob` images | 23 | 23 §6.14 |
| `Tracker/Platform/Notifications/AppBadge.swift` | `setBadgeCount(unread)` | 13 | 13 §18 |
| `Tracker/Platform/Background/BackgroundTasks.swift` | `nonisolated enum BackgroundTasks { static let refreshID = "to.atpota.tracker.refresh"; static let healthRefreshID = "to.atpota.tracker.health-refresh"; static func scheduleRefresh(); static func scheduleHealthRefresh() }` (each submits a `BGAppRefreshTaskRequest`) plus the two async handler bodies; it never registers (C-41) | 00 (duties: 02, 03, 13, 20) | 20 `HealthRefresh` scheduling |
| `Tracker/Platform/Health/HealthSync.swift`, `HealthMetric+HealthKit.swift`, `HealthReads.swift`, `HealthWrites.swift`, `HealthMetadata.swift`, `AnchorStore.swift`, `HealthLinkRegistry.swift`, `ObserverAck.swift`, `HealthRefresh.swift` | HealthKit glue (`nonisolated` types); every read, save and publish passes `HealthGate` (C-84); `HealthLinkRegistry` reads `HealthDeviceState.linkedMetrics()` from the device file synchronously, no `UserDefaults` (25 §9.7) | 20 | 20 §4–§6 |
| `Tracker/Platform/Health/HealthAccessProbe.swift`, `HealthDeviceFileStore.swift` | `nonisolated struct HealthAccessProbe: HealthAccess`; `nonisolated struct HealthDeviceFileStore: HealthDeviceFile` over `Application Support/health-device.json` (atomic, protected, excluded from backup after each write) | 25 | 25 §9.7 |

**Resources/**: `Tracker/Resources/Assets.xcassets/` (AppIcon, AccentColor,
LaunchBackground, Icons/ = the 20 tracker glyphs from `ios/Tools/export-icons.mjs`),
`Tracker/Resources/Fonts/` (the seven TTFs),
`Tracker/Resources/Licenses/OFL-Gabarito.txt`, `OFL-RethinkSans.txt` (shown by
`AcknowledgementsView`, C-79), `Tracker/Resources/Localizable.xcstrings`,
`Tracker/Resources/PrivacyInfo.xcprivacy` (owner 00, §2, C-80),
`Tracker/Resources/Preview/fixture-snapshot.json` (DEBUG only, generated,
excluded from Release, §3.15). No `AppShortcuts.xcstrings` in v1 (C-82).

**23 §6's views are idiom examples, not files.** `CheckinControls`,
`DailyBars`, `TrendLine`, `ChoiceDistribution`, `ComposerImages`,
`SignInButton`, `StickerPageView`, `TrackerMoreMenu`, `TrackerNameField`,
`RootView` and `SheetHost` show an API's shape; the real views are the files
above (charts are 10's primitives and 12's `ChartPicture`, never a second
Swift Charts set). Only `ImageSession` (§6.14) is real infrastructure and has
its own file.

### 4.4 Widget extension `ios/TrackerWidgets/` (owner 21 unless noted)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `TrackerWidgets/TrackerWidgetsBundle.swift` | `@main struct TrackerWidgets: WidgetBundle` + dependency registration | 21 §3.5 |
| `TrackerWidgets/TrackerWidgetsIntentsPackage.swift` | `nonisolated struct TrackerWidgetsIntentsPackage: AppIntentsPackage` | |
| `TrackerWidgets/Widgets/TodayHabitsWidget.swift` | Today widget + `TodayProvider` | |
| `TrackerWidgets/Widgets/NextCheckinWidget.swift` | owner 11 | 11 §3.9 |
| `TrackerWidgets/Widgets/ChallengeStandingWidget.swift` | owner 13 | 13 §18 |
| `TrackerWidgets/Controls/TimerControl.swift`, `MarkDoneControl.swift` | controls + `nonisolated` providers/state | |
| `TrackerWidgets/Controls/StartCheckinControl.swift` | owner 11 | 11 §14 |
| `TrackerWidgets/LiveActivity/TimerLiveActivity.swift` | `ActivityConfiguration` UI | |
| `TrackerWidgets/Assets.xcassets/` | `WidgetBackground`, `Paper`, `AccentColor` colour sets (`AccentColor` = ink, light `#17161D`, dark `#F2F1F6`, as the app's; the generated widget target sets `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor`, 23 §4.3) | 21 §10.1 |
| `TrackerWidgets/PrivacyInfo.xcprivacy` | the widget's privacy manifest (§2; owner 00) | C-80 |

### 4.5 Xcode test targets

| Canonical path | Owner |
|---|---|
| `TrackerTests/IntentsTests/TrackerIntentsTests.swift` (App Intents Testing) | 21 |
| `TrackerTests/IntelligenceEvals/*.swift` (on-device evals) | 22 |
| `TrackerTests/ViewModels/*Tests.swift` (view-model smoke tests) | the screen's spec |
| `TrackerTests/Store/AppStoreSupportTests.swift` (StoreKit Testing with `SKTestSession` over `Config/Tracker.storekit`, `.serialized`) | 24 §10.3 |
| `TrackerUITests/AccessibilityAuditTests.swift`, `GalleryAuditTests.swift` | 10 |

### 4.6 `TrackerKitTests` (Swift Testing; folders mirror `Sources/`)

| Folder | Suites | Owner |
|---|---|---|
| `Tests/TrackerKitTests/Model/` | `JSONValueTests`, `OrderedJSONTests`, `LensRoundTripTests`, `CollectionsTests`, `KindsTests`, `SpacesTests`, `AppWordsTests`, `RecordOrderTests`, `RecordBuilderTests`, `LexiconFixtureTests` (C-51: from `URL(fileURLWithPath: #filePath).deletingLastPathComponent()` walk up until a directory holds both `lexicons/` and `ios/`, i.e. six levels, `<repo>/lexicons`; skips only when no ancestor contains `ios/` (outside a repo checkout); records an `Issue` when one contains `ios/` but no ancestor holds `lexicons/`) | 01 |
| `Tests/TrackerKitTests/Util/Core/` | `JSCalendarTests`, `JSFormatTests` (04); `JSNumberTests`, `JSDateTests` (was `LocalDayTests`), `JSCollationTests` (01); `JSTextTests`, `JSLocaleNumberTests`, `FormURLEncodingTests` (06; absorbs 03 `JSEncodingTests`) | 04, 01, 06 |
| `Tests/TrackerKitTests/Util/` | 01: `ScaleTests`, `SHA256Tests`, `Base32Tests`, `TIDTests`, `RecordKeyTests`, `SpaceURITests`; 04: `DatesTests`, `DurationTests`, `NumMathTests`, `LabelsTests`, `MetricsTests`, `AnalyticsTests`, `RollupTests`, `GameAnalyticsTests`, `GoalEngineTests`, `GoalFormTests`, `GoalTextTests`, `ReadingsTests`, `LevelingTests`, `LevelTextTests`, `SchemesTests`, `PaceTests`, `TimeTrackingTests`, `TimeEntryTests`, `DatasetTests`, `ProjectTests`, `ProjectStepsTests`, `CompletionsTests`, `CricketTests`, `GameTests`, `GameScorecardTests`, `JournalTests`, `CheckinModelTests`, `CheckinStreakTests`, `CheckinFlowTests`, `CheckinFlowMergeTests`, `CheckinSetupTests`, `RemindersTests`, `PushScheduleParityTests`; 05: every suite of 05 §3.1 with `ChartsTests` → `ChartModelsTests`; 06: every suite of 06 §5; 11: `GatePhaseTests`, `SyncWordsTests`, `PathsTests`, `OverlayQueueTests`, `StateToastRuleTests`, `KeyboardRulesTests`, `ThemeTests`, `LevelClaimTests`, `NextCheckinTests`, `CheckinFlowEngineTests`, `CheckinSetupStateTests`, `AuthWordsTests`; 12: `TrackersViewStateTests`, `FolderSheetDraftTests`, `ChartSheetStateTests`, `TrackerSettingsDraftTests`, `CreateTrackerStateTests`, `GoalFormStateTests`, `ConnectionEditorStateTests`, `ConnectionFormStateTests`, `ProjectStepsEditorTests`, `CategoryListEditorTests`, `GameMatchStateTests`, `CricketTurnTests`, `PhotoViewerStateTests`, `ClockWordsTests`; 13: `SettingsRowsTests`, `ThreadGateTests`, `BlockSetTests`, `ActorSearchTests`, `SupportStatusTests`, `ChallengeBoardsTests`; 24: `SupportSheetModelTests` (in `Util/Social/`, 24 §6.8) (each in the subfolder of its source file) | per owner |
| `Tests/TrackerKitTests/Store/` | `OutboxTests`, `OutboxLogTests`, `RetryableTests` (absorbs 03 §5.3), `LoadJournalTests`, `LocalOverlayTests`, `ClockResolutionTests`, `LeakRuleTests`, `MilestoneOpsTests`, `CheckinSetupNormalizeTests`, `AutoEntryDiffTests`, `SnapshotTests`, `EntryWriterTests`, `RunningClockStoreTests`, `DrainLoadTests`, `SingletonTests`, `CheckinDeviceStoreTests`, `ComposeRequestsTests`, `SpaceStoreTests`, `ReferralStoreTests`, `SharingStoreTests`, `SmallStoresTests`, `HeldMarksTests`, `SnapshotTrimTests`, `TimerPlanTests`, `StoreHardeningTests` (02 §5.18b: `check-store.mjs`'s groups by name, the web-only two-tab ones left out; added 2026-11-01), `IntentInboxTests`, `HealthOverlayTests` (overlay entries never enqueued or persisted; 25 §9.5 step 3's merge: copied days never counted twice, a manual day wins, held days still show), `StoreSignOutTests`; `EntryWriterTests` includes the case "an edit keeps `createdAt` and never writes `updatedAt`" (01 correction 10); 13: `AppViewTrustTests`, `SocialCachesTests`, `ChallengeListModelTests`, `ChallengeBoardModelTests`, `GroupRowsModelTests`, `LevelingModelTests`; 24: `SupportModelTests` (new, 24 §10.1); 25: `HealthDeviceStoreTests` (25 §9.6 D6: a failed read holds writes until `reload()`) | 02, 13, 24, 25 |
| `Tests/TrackerKitTests/Net/` | `BFFClientTests`, `PostgRESTQueryTests`, `AppViewClientTests`, `IdentityTests` | 03 |
| `Tests/TrackerKitTests/Services/` | `TrackerServiceTests` (absorbs 01 §6.15), `SpaceServiceTests`, `ConnectionServiceTests`, `PostServiceTests`, `BskyFriendsServiceTests`, `FeedServiceTests`, `ChallengeServiceTests`, `SocialServicesTests` (+ 24 §10.1's `SupporterService` cases: `appAccountToken`, `verifyAppStore`, `sources`), `ReminderPlannerTests` (was `ReminderMathTests`), `ImageServiceTests` (05) | 03 |
| `Tests/TrackerKitTests/Design/` | `ContrastTests`, `ChartGeometryTests`, `A11yTextTests`, `StepValueTests` | 10 |
| `Tests/TrackerKitTests/Health/` | `HealthLogicTests` (20); `HealthConsentTests.swift` with the suites `HealthPolicyTests`, `HealthGateTests`, `HealthLinkFlowTests`, `HealthWordsTests`, `HealthDeviceStateTests`, `HealthReviewTests`, `HealthJoinConsentTests` (25 §9.6's vectors) | 20, 25 |
| `Tests/TrackerKitTests/Intents/` | `IntentFacadeTests`, `WidgetSnapshotTests` | 21 |
| `Tests/TrackerKitTests/Intelligence/` | `LogValidationTests`, `QuickParseTests`, `IdeaSpecTests`, `WeekFactsTests`, `ChartFactsTests`, `CopyStyleTests` | 22 |
| `Tests/TrackerKitTests/Support/` | `MockTransport.swift`, `FakeRepoAgent.swift`, `FakeStoreServices.swift` (built on TrackerKit's `PreviewStoreServices`), `MemoryOutboxLog.swift`, `MemoryInboxFile.swift`, `SequenceIDSource.swift`, `Fixtures.swift` (helpers; not suites) | 03, 02 |
| `Tests/TrackerKitTests/Fixtures/` | JSON fixtures written by `ios/Tools/export-trackerkit-data.mjs` from `scripts/preview/fixture.mjs` and the check-script fixtures (05 §4.2 step 0, OQ17; committed JSON, never hand-typed) plus `README.md` (§1.2) | 02, 05 |

Test environment (04 §3.1, 05 §3.1): every suite pins
`JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)` and
`Locale(identifier: "en_US")` unless a vector names another zone or locale;
date-word assertions keep the benches' tolerant patterns (Linux and Darwin ICU
differ in punctuation).

### 4.7 Outside `ios/`: backend, SQL, web and docs (paths from the repo root)

The port changes the server in two places only: the native redirect (S0.5)
and App Store supporters (S0.7). The lexicons, the AppView tables other than
the supporters', the consumer and every other endpoint are reused unchanged.
Health needs no server change (25 has no SQL: copied figures are ordinary
`auto` entries).

| Path | New or changed | Contents | Owner | Item |
|---|---|---|---|---|
| `backend/lib/config.js` | changed | `allowedNativeRedirects`, `isAllowedNativeRedirect`, the opaque-origin guard in `isAllowedFrontend`, `isAllowedRedirect` | 03 §2.5 | S0.5 |
| `backend/api/oauth/login.js`, `callback.js` | changed | one line each: the `isAllowedFrontend` function they hand `loginPlan` and `callbackFailureRedirect` (and the callback's success and replay checks) becomes `config.isAllowedRedirect` (03 §2.5, re-derived 2026-11-01: this branch's callback already reads the app state on an error and sends every failure to the trip's return address; `lib/oauth-client.js` needs no change) | 03 §2.5 | S0.5 |
| `backend/scripts/check-native-auth.mjs` | new | 03 §5.15's checks | 03 | S0.5 |
| `backend/env.example` | changed | `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback` (S0.5, C-15); the `APPSTORE_*` block of 24 §5.2 (S0.7) | 03, 24 | S0.5, S0.7 |
| `sql/026_supporters_apple.sql` | new | private `trackerapp_supporter_entitlements` (Stripe, App Store and Patreon rows), `trackerapp_appstore_accounts`, `trackerapp_appstore_notifications`; `trackerapp_supporters` becomes a public view (`did`, `status`) listing only the DIDs that support the app now (025's rule), and 016's table is kept as `trackerapp_supporters_016`; 025's `stripe_checkout_session` moves to a private `trackerapp_stripe_checkouts`; the one ordered write path `trackerapp_apply_entitlement(...)` (service role only). Number: 026, since `sql/025_review_fixes.sql` now exists (renumbered 2026-11-01); the next free one if another lands first | 24 §5.3 | S0.7 |
| `backend/lib/supporters.js`, `appstore.js`, `appstore-db.js`, `apple-roots.js` | new | the union rule and ordered merge; Apple config, verifiers (Production falls back to Sandbox on `INVALID_ENVIRONMENT`, and for a notification also on `INVALID_APP_IDENTIFIER`), claim and owner rules; the two App Store tables; Apple Root CA - G3 embedded | 24 §5.4–§5.6 | S0.7 |
| `backend/api/appstore/account-token.js`, `verify.js`, `notifications.js` | new | the three endpoints (BFF session for the first two; App Store Server Notifications V2, de-duplicated by `notificationUUID`) | 24 §5.7 | S0.7 |
| `backend/lib/stripe.js`, `backend/api/stripe/webhooks.js`, `create-checkout-session.js`, `status.js`, `create-portal-session.js` | changed | Stripe onto entitlements and `trackerapp_stripe_checkouts`; checkout's one-paying-subscription refusal reads every provider; `status` gains `sources` and `appStoreConfigured` | 24 §5.8 | S0.7 |
| `backend/scripts/check-stripe.mjs` | changed | its in-memory Supabase models the entitlements, the checkouts table and `trackerapp_apply_entitlement` in place of the `trackerapp_supporters` row (`npm run check` runs it) | 24 §5.8 | S0.7 |
| `backend/scripts/check-appstore.mjs`, `backend/package.json` | new, changed | 84 checks; `@apple/app-store-server-library` `^3.1.0` and `"check:appstore"` | 24 §5.10, §5.1 | S0.7 |
| `src/hooks/useSupportInfo.js`, `src/screens/settings/SettingsRows.jsx`, `scripts/check-referrals.mjs` | changed | the web's App Store supporter line (no `Manage your support` for an App Store-only supporter) and its `sources` check case | 24 §5.9 | S0.7 |
| `docs/SUPPORTERS.md`, `docs/SETUP.md` (the SQL order gains 026), `backend/README.md`, `docs/design/data-map.md` §3.11 | changed | the App Store section (`origin/main`'s Notes already promise the badge only); `fetchSupportInfo`'s `sources` | 24 §11.3 | S0.7 |

Deploy order for S0.7 (24 §5.11): `sql/025_review_fixes.sql` first (026
moves what 025 added, the badge-only grants and the checkout column, and
assumes its policy names; 24 §5.3 is derived against the table as 025
leaves it), then the backend, then `sql/026` the same day. The other order
leaves the old backend reading a view with no Stripe columns, so Manage
says "This account has no Stripe billing to manage." and checkout can't
record its session. Between the backend and 026, the new backend's Stripe
and App Store writes fail with 500 (Stripe and Apple retry), its checkout
and `/api/stripe/status` answer 503.

**Re-derive the web-side patches from this branch (2026-10-31, again
2026-11-01).** 03 §2.5 and 24 §5.9 were written against 80b1978, and the web
has since changed files in this table twice. On 2026-10-31 (`origin/main`,
efc5032) `callback.js` built both error redirects with `withError`. This
branch then rewrote sign-in for spaces: `login.js` reads only its own params
through the pure `loginPlan` and falls back to the base scope on PAR's
`invalid_scope`; `callback.js` runs the library on an error too, so the app
state comes back on its `OAuthCallbackError`, and `callbackFailureRedirect`
sends every failure to the trip's own return address with `error` a code and
`error_description` beside it, or retries without spaces. So S0.5 is now the
one-line change in each handler 03 §2.5 shows, plus `config.js`'s native
allowlist, and 03 §5.15's vectors are computed with the exported
`callbackFailureRedirect`. `SettingsRows.jsx` changed 84 lines on
`origin/main` (the `opens()` dialog rows, the `agent` row, `NotLoadedNote`,
`useLoadRetry`, `handleInHead`); this branch's Stripe endpoints take the
session token and answer a form with 303s (03 §2.4.10), and `sql/025`
re-grants `trackerapp_supporters` (only `did` and `status` of active rows to
anon and authenticated) and adds `stripe_checkout_session`.
`docs/SUPPORTERS.md` and `docs/design/data-map.md` changed too. Apply 24 §5.9
and §11.3 to the files as they are on this branch.

---

## 5. Rename table (spec-local name → canonical)

Apply mechanically; a name not listed keeps its spec's spelling.

| Spec | Local name | Canonical |
|---|---|---|
| all | `XModel` app-target `@Observable` view model (12, 13, 11, 22) | `XViewModel` (C-25); TrackerKit `…Model` value types and the shared TrackerKit observables of §4.1 `Store/` (`LevelingModel`, `ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `SupportModel`) keep their names |
| all | `CheckIn…` in type and member names (21: `CheckInEntity`, `CheckInQuery`, `CheckInSnapshot`, `StartCheckInIntent`, `checkIns()`, `nextCheckIn(now:)`) | `Checkin…` (`CheckinEntity`, `CheckinQuery`, `CheckinSnapshot`, `StartCheckinIntent`, `checkins()`, `nextCheckin(now:)`) |
| all | `now: Date = Date()`, `cal: JSCalendar = .current`, `calendar: JSCalendar = .current`, `locale: Locale = .current` defaults in TrackerKit | parameters without defaults, labels `now:`, `cal:`, `locale:` (C-31) |
| all | `timeZone:` parameter beside a calendar | `cal:` (the `JSCalendar` carries the zone) |
| all | `Int64` record numbers (`logNumber(value:)`, `editDay(value:)`, `stepCounter(delta:)`, `CounterResult.value`, `ReminderMoment.at`) | `Int` |
| all | `visibility: String`, `mode: String?`, `result: String?`, `substrate: String` on write APIs | the 01 enum (`TrackerVisibility`, `Engagement?`, `GameResult?`, `Substrate`) (C-7) |
| all | `JSONObject` parameters/results where a 01 lens exists (goal, share config, connection, schedule, check-in def, milestone, field values, round, images) | the lens (`Goal`, `ShareConfig`, `ConnectionConfig`, `CheckinSchedule`, `CheckinDef`, `Milestone`, `[FieldValue]`, `GameRound`, `[EntryImage]`) (C-7) |
| 01 | `RecordRef<V>`, `TrackerRef` struct, `.value` lens | `RepoRecord` (aliases kept), `.tracker` / `.entry` / `.lens(V.self)` |
| 01 | `HasRecordValue` | removed (comparators take `RepoRecord`) |
| 01 | `Visibility` (lexicon enum `public`/`unlisted`) | `TrackerVisibility` (SwiftUI exports `Visibility`; C-25) |
| 05, 06 | `KindID` (05), `ProfileTab` (06) without `Codable` | declare `Codable` in the declaring file (route payloads, §3.14) |
| 01, 11, 12 | `TrackerDestination` (01, gone with the alpha), `startIn: TrackerDestination?` | `startIn: NewTrackerStart?` (§3.14; `.personal` only, the web's `?in=personal`) |
| 01 | `RepoClient` | `RepoAgent` |
| 01 | `FetchedRecord`, `PutRecordResult`, `ListRecordsPage` | `GetRecordOutput`, `WriteOutput`, `ListRecordsOutput` (+ `ListedRecord`) |
| 01 | `XRPCErrorInfo`, `errorName` | `XRPCError`, `code` |
| 01 | `TrackerServiceError.unknownSubstrate` | removed (unreachable with a closed `Substrate`) |
| 01 | `TrackerService(client:clock:)`, `fields: RecordPatch` on create | 03's `TrackerService(agent:ids:clock:)`; create takes `fields: JSONObject`, update takes `patch: RecordPatch` |
| 01 | `ProjectWriteQueue` | `ProjectWriteChain` |
| 01 | `opKey(did:collection:rkey:space:)` | `OutboxOp.key(did:collection:rkey:space:)` |
| 01 | `canReference`, `namesSpace`, `inferSpace`, `parentURIFields` (in `SpaceURI.swift`) | `LeakRule.canReference`, `.namesSpace`, `.inferSpace`, `.parentURIFields` |
| 01 | `TrackerRef.spaceURI` | `RepoRecord.spaceURI` |
| 01 | `LocalDay.string(from:timeZone:)`, `JSDate.parse(_:timeZone:)` | `LocalDay.string(from:cal:)`, `JSDate.parse(_:cal:)` |
| 01 | `clampCodePoints`, `jsSlice`, `utf8Equal` (`JSString.swift`) | `JSText.scalarPrefix`, `JSText.utf16Prefix`, `JSText.utf8Equal` |
| 02 | `JSONValue.int(Int64)` | `.int(Int)` |
| 02 | `RepoRecord.uri: String?`, stored `substrate` | `uri: String` (always set), `collection` stored, `substrate` computed |
| 02 | `typealias RecordPatch = [String: PatchValue]` | `struct RecordPatch` (dictionary-literal compatible) |
| 02 | `SessionConflict.Session` | `SessionConflict.Stop` (04) |
| 02 | `HapticKind` | `HapticIntent` |
| 02 | `StoreClock.calendar: Calendar` | `StoreClock.cal: JSCalendar` (+ `locale`) |
| 02 | `CheckinDeviceStore.Settings`, `.Window` | `CheckinDevice`, `CheckinWindow` (04) |
| 02 | `ComposePayload` | `SharePayload` (06) |
| 02 | `ConnectionDiff` (`Store/Pure/ConnectionDiff.swift`) | `AutoEntryDiff` (`Store/Pure/AutoEntryDiff.swift`) |
| 02 | `quickLog() -> QuickLogLayout`, `saveQuickLog(_: QuickLogLayout)` | `-> QuickLogState`, `(_: QuickLogState)` (05) |
| 02 | `seedOnboarding(items:groups: [SeedGroup])` | `seedOnboarding(items: [SeedItem], groups: [FolderDef])` (05) |
| 02 | `StoreBootstrap` | `AppContainer` |
| 02 | `ios/Tracker/App/Router.swift` | `App/AppRouter.swift` |
| 02, 03 | `jsTrim`, `jsTrimEnd`, `collapseWS` | `JSText.trim`, `JSText.trimEnd`, `JSText.collapseWS` |
| 03 | `TrackerNS.ns`, `TrackerCollections.<name>`, `TrackerCollections.collection(for:)`, `TrackerCollections.substrates` | `trackerNS`, `TrackerCollection.<case>.nsid`, `substrate.collection.nsid`, `Substrate.order` |
| 03 | `todayLocalDate(_:calendar:)` | `cal.dayKey(_:)` |
| 03 | `TrackerSort.byNewest/byEntryTime/byOccurrence/stableSorted` | free `byNewest`, `byEntryTime`, `byOccurrence`, `Array.stableSorted(by:)` (01) |
| 03 | free `stripLinkedDone`, `projectPercent`, `entryTrackerUri`, `entryForStore` | `RecordBuilders.stripLinkedDone`, `.projectPercent`, `.entryTrackerUri`, `.entryForStore` (01 §4.15; 03's loaders and 02's space merge call the one) |
| 03 | `mutateProject(… (JSONObject) -> JSONObject?)` | `mutateProject(… @escaping @Sendable (inout TrackerValue) -> Void)` |
| 03 | `Engagement` (struct, `loadEngagement`) | `EngagementCounts` |
| 03 | `FeedItem` placeholder | 06's `FeedItem` |
| 03 | `SampleFields.fields: [FieldPath]`, `sample: JSONValue?` | `[SamplePath]` (05), `OrderedJSON?` |
| 03 | `ReportSubject`, `ReportSubjectType` | 06's `ReportSubject`, `ReportType` |
| 03 | `ReminderMath.*`, `ReminderMath.LCG`, `ReminderKind`, `ClockWindow`, 03's `ReminderSchedule`, `ReminderMoment`, `ReminderInputError` | `CheckinModel`, `CheckinPRNG.LCG`, `String` kind, `CheckinWindow`, 04's `ReminderSchedule`, `CheckinSlot.at`, dropped (C-11) |
| 03 | `reminderText(_:)` | `Reminders.notificationTitle(_:)` (04) |
| 03 | `JSEncoding.encodeURIComponent`, `.formComponent`, `.formQuery(_:)`, `.formQuery(pairs:)` | `URIComponent.encode`, `FormURLEncoding.encode`, `FormURLEncoding.query(items:)`, `FormURLEncoding.query(items:)` with `.string` values |
| 03 | `AppConfig.oauthCallbackURL` default `tracker://oauth/callback` | `to.atpota.tracker://oauth/callback` |
| 03 | `Platform/ReminderCenter.swift` | `Platform/Notifications/ReminderCenter.swift` |
| 03 | `ReminderMathTests`, `JSEncodingTests` | `ReminderPlannerTests`, `FormURLEncodingTests` |
| 03 | `SupporterService.checkoutURL`, `.portalURL`, `.patreonURL`, `.stripeEnabled`; `AppConfig.patreonURL`; `Platform/SupportLinks.swift`; `TrackerPatreonURL` / `TRACKER_PATREON_URL` | removed (24 §6.6; C-91, C-93) |
| 04 | `LabelID` | `TrackerLabel` |
| 04 | `CheckinLCG` (04 §3.11 body) | `CheckinPRNG.LCG` (the one LCG, §3.16) |
| 04 | `FeedItem` (the `Readings` placeholder struct) | 06's `FeedItem` |
| 04 | `TrackerLabels.colorIdOf(_:) -> String` | `TrackerLabels.colorIdOf(_:) -> TrackerLabel` |
| 04 | `CheckinModel.occurrenceRkey`, `CheckinModel.isValidCheckinId` | free `occurrenceRkey(checkinId:date:n:)`, `isValidCheckinId(_:)` (01) |
| 04 | `JSFormat.relativeTime(_:now:locale:timeZone:)`, `timeLabel(_:locale:timeZone:)`, `DateWords(locale:timeZone:)` | `…cal:` forms |
| 04 | `JSCalendar.init(timeZone: TimeZone = .current)` | no default |
| 05 | `CatalogPreset` | `PresetTile` (01) |
| 05 | `Util/Connections/Connection.swift` | `Util/Connections/Connections.swift` (file name taken by `Model/Defs/Connection.swift`) |
| 05 | `CatchUpCard` (HomeModel) | `CatchUpCardModel` (the app's `Screens/Home/CatchUpCard` is the view) |
| 05 | `TrackerContext` | `ProjectContext` (04) |
| 05 | `FilterOp` | `ConnectionFilterOp` (01) |
| 05 | `TrackerGlyph.colorId(of:)`, `ColorSource` | `TrackerLabels.colorIdOf(_:)` (removed from `TrackerGlyph`) |
| 05 | `Drafts.clampText(_:graphemes:bytes:)` | `JSText.clampText(_:graphemes:bytes:)` |
| 05 | `GoalScope` (TrackerPage `day week month`) | `PageGoalScope` (01 owns `GoalScope` `current overall`) |
| 05 | `LevelCard` (YouSettings model) | `LevelCardModel` (10's `LevelCard` is the view) |
| 05 | `Charts` namespace, `Util/Boards/Charts.swift` | `ChartModels`, `Util/Boards/ChartModels.swift` (`Charts` is Apple's module name) |
| 05 | `TrackerIdea` (firstRunIdeas row) | `FirstRunIdea` (22's `@Generable TrackerIdea` keeps the name) |
| 05 | `Format`, `Duration`, `Goals` (dependency names) | `JSFormat`, `DurationText`, `GoalEngine` |
| 05 | `ImageService.init(repo:resolver:)`, `DidResolver` | `init(agent:identity:)`, `IdentityResolver` |
| 05 | `ExportData.trackerJson`, `filename(for:)` | `ExportData.trackerJsonFile(_:_:now:)` (names built inside the `*File` functions) |
| 05 | `ConnectionPreviewResult` | `ConnectionPreview` (03) |
| 05 | `PrivacySentence` (TrackerPageLog) | `PrivacySentence` (04, one type) |
| 05 | EntryActions toast closure `(String, ToastKind, Double?, ToastAction?)` | `(String, ToastKind, Duration?, ToastAction?)`; `EntryDeleteActions` is `@MainActor` |
| 05 | `TrackerDraftModel` (OQ14) | `TrackerDraftViewModel` (app) holding a `TrackerDraft` value |
| 06 | `FeedCard` (FriendsFeed model) | `FeedCardModel` (10's `FeedCard` is the view) |
| 06 | `NoteInput` (GroupsNotes) | `ChallengeNoteInput` (10's `NoteInput` is the view) |
| 06 | `TileQuote` (FriendsProfile model) | `TileQuoteModel` (10's `TileQuote` is the view) |
| 06 | `Rollup.rollupAstsFor`, `Rollup.astVars`, static `DatasetSchema.fieldDisplay` | `DatasetSchema.rollupAsts`, `Rollup.vars`, instance `fieldDisplay` (04) |
| 06 | `TrackerDraft.clampText`, `TrackerDraft.buildFields` (`-> JSONObject?`) | `JSText.clampText`, `Drafts.buildFields(_:now:) -> JSONObject` |
| 06 | `SpaceGateInput.init(_ store: SpaceStoreSnapshot)` | `SpaceStore.gateInput: SpaceGateInput` (02 adds it; `SpaceGateInput` gets a public memberwise-style init) |
| 06 | `ShareBoard(dashboard: Dashboard …)` instances | `ShareBoard` static functions taking `dashboard: DashboardRef?` (the web's `boardSharePayload({ dashboard, … })` name; 06 §3.10 and 12 already use it; was `board:` here until 2026-11-01), `widgets: [WidgetRef]`, `now:`, `cal:`, `locale:` (05's `Dashboard` is a namespace) |
| 06 | `JSLocaleNumber.plain` | `JSFormat.formatNum` (the web's `utils/format.js#formatNum`; 06 drops `plain`, and its §5.1 vectors move to `JSFormatTests`) |
| 02, 06, 13 | the group row's and the hosted part's `private`, `open`; every JS `open` of 06's group words (13's `Groups.eyebrowFor(space:open:visibility:count:)`, `GroupTileWords.open`, `joinSentence(_:open:hosted:)`) | `isPrivate`, `isOpen` (`private` is a Swift keyword; the JS names stay in comments): `Groups.eyebrowFor(space:isOpen:visibility:count:)`, `GroupTileWords.isOpen`, `joinSentence(_:isOpen:hosted:words:cal:)` (06 §3.8) |
| 02, 03, 06, 12, 13 | `SpaceReadResult.members`, `SpaceChallengeField.members`, `readSpace(…) -> { members }` | `writers` (this branch's `/spaces/read` answer) |
| 02, 03 | `SpaceProbeReason.backend`, `probeSupport` → `{ reason: 'backend' }` | `SpaceProbeReason.envOff` / `.notGranted` / `.refused` (`capabilityReason`), `.pds`, `.scope` (03 §2.8.2) |
| 02, 03, 12, 13 | `createSpace(type:skey:readPolicy:writePolicy:appAccess:)`, `updateSpace(_:readPolicy:writePolicy:appAccess:)`, `createGroupSpace(did:name:description:members:)`, `listSpaces(type:)`, any `com.atproto.simplespace.*` call | `createSpace(spaceType:skey:policy:)`, `updateSpace(_:policy:)`, `createGroupSpace(did:skey:)` (02's `createGroupSteps` adds the name and the people), `listSpaces(spaceType:did:)`, the `com.atproto.space.*` / `com.atproto.memberspace.*` calls of 03 §3.5 |
| 01, 02, 06 | `AppAccess`, `policyLabel`, `SpaceType` with two cases | removed; `SpaceType` has `hostedGroup` (§4.1 `Model/Spaces.swift`) |
| 05 | `SupportOffer` (`offer`, `checking`, `failed`: `YouSettings.supportOfferState`'s answer) | `SupportOfferState` (24 owns `SupportOffer`, a plan's App Store offer, 24 §6.2; one module can't hold both) |
| 02 | `listForeignRecords(…) -> (records:capped:oldest:)`, `SpaceStore.Member`, `SpaceStore.Reason`, `HostedPart` as the service answer | `-> ForeignRecordsPage` (§3.7); 03's `GroupMember`, `SpaceProbeReason`, `HostedGroupPart` (02 §3.8 now aliases them; its `HostedPart` is only a row's own fields) |
| 02, 06, 11, 12, 13 | the JS group words `groups.js#placesWords(wheres, { me })`, `newTrackerGroupCode(row, { gate, covered })`, `newTrackerGroupWords(row, { gate, covered, copy })` (cited by §3.16's `LeakPlace`, 02 §1.1, §1.5, §2.21) | `Groups.placesWords(_:me:)`, `Groups.newTrackerGroupCode(_:gate:covered:) -> String`, `Groups.newTrackerGroupWords(_:gate:covered:copy:) -> String` over 06's `GroupRowView` and `SpaceGate` (06 §2.8, §3.7; the code and `copy` added by the final sweep, 2026-11-01) |
| 02, 06, 12, 13 | `spacesView.js#copyLockOf(tracker, group, { writable, gate, covered })`, `joinCopyLockOf(challenge, { group, writable, closed, gate, covered })`, `challengesGroupsWait({ status, listing })`, `OPEN_GROUP_COPY` | `SpacesView.copyLockOf(_:group:writable:gate:covered:)`, `SpacesView.joinCopyLockOf(_:group:writable:closed:gate:covered:)`, `SpacesView.challengesGroupsWait(status:listing:)`, `SpacesView.openGroupCopy` (06 §2.27, §3.8) |
| 02, 12, 13 | `spaceStore.js#groupOfferWhy(uri, s)` → `{ gate, covered }` | `SpaceStore.groupOfferWhy(_:) -> (gate: SpaceGate, covered: Bool)` (02 §3.8) |
| 05, 12 | `MoreSection.jsx#duplicateLockOf(tracker, sp)` | app `Screens/TrackerSettings/MoreSection.swift`'s `duplicateLockOf(_ t: TrackerRef, spaces: SpaceStore) -> ClosedLock?`, read by `MoreSection` and by `TrackerSettingsViewModel` for the lock note's `canCopy` (12 §10.5, §10.10) |
| 05, 06, 12, 13 | `ownRecords.js#ownRecordsState(store, online, { spaces })`, `useOwnRecords({ spaces })` | `OwnRecords.state(_:online:spaces:)` (`spaces` false by default), `TrackerStore.ownRecordsState` / `.ownSpaceRecordsState` (02 §3.4; `spaces` and the store's `spacesBehind` added by the final sweep) |
| 06, 12, 13 | `remoteSpaceWhy`'s, `unreadSpaceWords`', `activityFailWords`' `group` (a Bool before the final sweep), `homeModel.js#spaceSentence`'s items `{ name, group, open }` | the group's kind: `group: GroupKind?` (06 §3.8); `SpaceSentenceItem(name:kind:isOpen:)` with `kind: GroupKind?` (05) |
| 06 | `JSText.string` | `jsString` |
| 06 | `AppViewState { dark, unknown, live }` | `+ offline` |
| 06 | `PersonRef { handle, name }` | `+ did, avatar` |
| 10 | `ios/TrackerKit/…` | `ios/Packages/TrackerKit/Sources/TrackerKit/…` |
| 10 | `QueueItem(id:name:color:state:reading:onSelect:selectLabel:)` (the `CheckinQueue` row) | `CheckinQueue.Row` (04's TrackerKit `QueueItem` keeps the name) |
| 10 | `labelOf(_:) -> TrackerLabel` (grey fallback), `TrackerKit/Labels/TrackerLabel.swift` | `TrackerLabels.colorIdOf(_:)`, `Util/Labels.swift` |
| 10 | `glyphNameFor(tracker:kind:) -> ConceptIconName`, `ConceptIconName`, `colorIdOf(tracker:)` | `TrackerGlyph.name(for:kind:) -> GlyphName`, `GlyphName`, `TrackerLabels.colorIdOf(_:)` |
| 10 | `DesignSystem/Overlays/ToastCenter.swift` (app-side) | TrackerKit `Store/ToastCenter.swift` |
| 10 | `App/RootView.swift` | `App/AppRootView.swift` + `PhoneShell`/`PadShell` |
| 10 | `.navigationSplitViewColumnWidth(232)` | `(min: 220, ideal: 232, max: 260)` (11) |
| 11 | `AuthModel` | `AuthSession` (03) |
| 11 | `SyncState` | `SyncStatus` (02) |
| 11 | `CheckinDevice` used as the store | `CheckinDeviceStore` (02) |
| 11 | `OnboardingStore.open()` | `OnboardingState.show()` (02) |
| 11 | `TrackerStore.setBskyComposeHandler` | `ComposeRequests.setHandler` |
| 11 | `ToastCenter.push(message, type:, ttl:, action: (label, handler)?, dismissible:)` | `push(_:_:ttl:action:dismissible:)` (§3.12) |
| 11 | `ReminderScheduler` | `ReminderCenter` + `LocalReminderPlanner` |
| 11 | `userInfo["path"]` | `userInfo["url"]` |
| 11 | `IdeaShape` (`@Generable`, app target) | 22's `TrackerIdea` (TrackerIntelligence); TrackerKit `IdeaShape` is 22's plain mirror |
| 11 | `AppRoute.activity(did:rkey:)` | `.activity(uri:)` |
| 11 | `FlowRoute.newTracker(step:)`, `.checkin(id:start:)`, `.checkinDone(id:rkey:last:)`, `.newChallenge(hint:)` | `.newTracker(step:kind:startIn:)`, `.checkin(id:)`, `.checkinDone(id:rkey:)`, `.newChallenge` (seeds in `RouteHints`) |
| 11 | `paths: [Place: NavigationPath]` | `homePath`, `trackersPath`, `friendsPath`, `youPath: [AppRoute]` |
| 11 | `store.initTrackers(agent:did:handle:)` | `store.initialize(did:handle:)` |
| 11 | `Screens/Shared/TrackerGlyph` (view) | `TrackerGlyphView` |
| 11 | `TrackersView` (route table) | `TrackersScreen` (12) |
| 11 | `ClockWords` (elapsed and duration formatters) | `Clocks.elapsedSeconds`, `A11yText.formatElapsed`, `DurationText.formatDuration`, `.formatDurationPadded` (`ClockWords` is 12's toast words) |
| 11 | `OneTap.action(for:entries:running:)` | `OneTap.action(for:entries:running:now:cal:)` |
| 11 | `Labels.colorId(of:)` | `TrackerLabels.colorIdOf(_:)` |
| 11 | `ImagePrep` (TrackerKit) | app `Platform/ImagePrep.swift` |
| 11 | `Haptics.tap()` | `Haptics.fire(.light)` |
| 11 | `ComposerModel`, `FirstRunModel`, `CheckinSession` | `ComposerViewModel`, `FirstRunViewModel`, `CheckinSessionViewModel` |
| 11 | `StartCheckinIntent`, `LogTrackerIntent`, `StopClockIntent`, `OpenHomeIntent` | `StartCheckinIntent`; `LogTrackerIntent` dropped (spoken values go through the typed `LogValueIntent`, `MarkHabitDoneIntent`, `AddNoteIntent`, `StartTimerIntent`; `OpenTrackerIntent` opens the page, `.tracker(uri:, suffix: nil)`; no intent opens the log sheet); `StopTimerIntent`; `OpenHomeIntent` dropped (launching the app opens Home) |
| 11 | `CheckinSetupModel` | `CheckinSetupViewModel` (`Screens/Checkins/`) |
| 11 | `Progress` (primitive name) | `SegmentedProgress` (10) |
| 12 | TrackerKit `Trackers/`, `Forms/`, `Boards/`, `Lists/`, `Datasets/`, `Projects/`, `Games/`, `Time/`, `Sharing/`, `Social/`, `Spaces/`, `Moderation/`, `Export/`, `Emoji/`, `Connections/` paths | `Util/…` paths of §4.1 |
| 12 | `Time/Clock.swift`, `LastClockStore`, `ArmedClock`, `armedClockTracker` | `Util/Time/ClockMemory.swift`: `ClockMemory`, `Clocks.armedClockTracker` |
| 12 | `OneTap.oneTapFor(tracker, entries, running)` | `OneTap.action(for:entries:running:now:cal:)` |
| 12 | `ToastCenter.push(message, tone:, ttl: seconds, action:)` | §3.12 |
| 12 | `OnboardingCenter.open()` | `OnboardingState.show()` |
| 12 | app `TrackersViewState.swift` (`@Observable`) | TrackerKit `TrackersViewState` (value) held by `TrackersListViewModel` |
| 12 | `ChartDraft` (sheet state machine) | `ChartSheetState` (05 owns `ChartDraft`, the draft value) |
| 12 | `ChartDraftModel` | `ChartSheetViewModel` (not `ChartDraftViewModel`) |
| 12 | `FlowRoute.newTracker(step: FormStep)` with `step: .all` | `.newTracker(step: NewTrackerStep, kind:, startIn:)` (§3.14) |
| 12 | `PreviewModel` (useTrackerSettingsPreview) | `SettingsPreviewViewModel` |
| 12 | `GoalFormModel` (useGoalForm, app) | `GoalFormViewModel` (04 owns TrackerKit `GoalFormModel`) |
| 12 | `PublicRecordService.getRecordFromPds`, `SpaceService.readMemberRecord` | `IdentityResolver.getRecordFromPds`, `SpaceService.readAcrossMembers` (a whole collection of one member: `dids: [did]`; one record, as Activity reads an entry: `record: SpaceRecordKey`) |
| 12 | §12.2's proposed `Read from Health` / `Save to Health` | `Fill it in from Apple Health` / `Save what you log here to Apple Health` (25 §2.1, `HealthWords`) |
| 13 | `ChallengeView` (TrackerKit) | `ChallengeReadings` (the app screen keeps `ChallengeView`) |
| 13 | `Profile.effective` | `EffectiveProfile.resolve` |
| 13 | `PersonWords.person(_:)` | `Moderation.personWords(_:)` |
| 13 | `Engagement` namespace | `extension Engagement` (06) |
| 13 | `FeedItem` namespace | 06's `FeedItem` statics |
| 13 | `SyncState` | `SyncStatus` |
| 13 | `store.getDefaultVisibility()` | `store.defaultVisibility` |
| 13 | `OG.shareUrl(kind:title:handle:ref:to:)`, `ogImageUrl` | `AppLinks.shareURL(_:ref:)`, `AppLinks.ogImageURL(_:)` (+ `ShareText` builders) |
| 13 | `Images.uploadBlobImage` | `ImageService.uploadBlobImage` |
| 13 | `ExportData.allJson(store)` | `ExportData.exportAllFile(_:now:)` |
| 13 | `EntryActions.delete` | `EntryActions.deleteEntry` |
| 13 | `AppViewTrust.state` cases | `AppViewState` |
| 13 | `SettingsRowsModel.rows(...)` (TrackerKit), `Settings/SettingsRows.swift` (view) | `SettingsRows.rows(...)`, `Settings/SettingsRowsView.swift` |
| 13 | `.group(uri:handoff:)`, `openNewChallenge(group:invite:)` hint payloads | `.group(uri:)`, `.newChallenge`; seeds in `RouteHints` |
| 13 | every app-screen `…Model` view model (`GroupPageModel`, `ChallengeDiscoveryModel`, …) | `…ViewModel`; the shared observables `ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `LevelingModel`, `SupportModel` are TrackerKit (§4.1 `Store/`) and keep their names |
| 13 | `ChallengeReads` (`.read(uri)`) | `SocialCaches.remoteChallenges` (`readChallenge`, `readState`, `cachedChallenge`) |
| 13 | `GroupChallenges.load(space)` | `SocialCaches.groupChallenges.load(space)` |
| 13 | `recheckAfterCheckout` (`SupportModel`, 3/8/15 s) | `recheckAfterPurchase` (24 §6.7) |
| 13 | §7.9's proposed `Publish my daily {km} from Apple Health to my public record so it counts.` | 25 §3.5's consent box (`Copy my {steps} into {Steps}` and its description, `HealthJoinConsent`) |
| 20 | `LocalDay.key(_:calendar:)` | `cal.dayKey(_:)`; HealthKit queries use `cal.gregorian` |
| 20 | `DayValue { day, value }` | `HealthDayValue` |
| 20 | `reconcile(derived:existingAuto:deletableDays:)`, `DerivedEntry`, `EntryOp` | `AutoEntryDiff.diff`, `AutoEntryDiff.Derived`, `AutoEntryDiff.Op` |
| 20 | `HealthSync.Direction` | `HealthLinkDirection` |
| 20 | `DailyAggregation` | `HealthAggregation` (TrackerKit) + app `.statisticsOptions` |
| 20 | `TrackerApp`, `RootView` | `App/TrackerApp.swift`, `AppRootView` |
| 20 | `LinkHealthButton` (§4 sketch) | `HealthLinkSheet` + `HealthExplainerView` (25 §4; `Screens/Health/`) |
| 20 | `HealthLinkRegistry`'s `UserDefaults.standard` keys `health.linkedMetrics`, `health.syncHere` | `HealthDeviceState.linkedMetrics()`, `HealthDeviceEntry.syncHere` in `health-device.json` (C-88) |
| 21 | package `TrackerPackages`, tools 6.2, `.iOS("27.0")`, manifest `#if !os(Linux)` | `TrackerKit`, 6.4, `.iOS(.v27)`, per-file guards |
| 21 | `AppStore.shared.intentService` | `AppContainer.shared.intentService` |
| 21 | `TimerActivityController.show(_:)` reading `AccountState.currentDID` | `show(_:accountDID:)`, `reconcile(with:accountDID:)`; callers pass the signed-in DID (C-73) |
| 21 | `SharedStoreReader.service` (widget-process service) | `InboxIntentService` (TrackerIntents/Shared) reading `WidgetSnapshotReader` (TrackerKit) |
| 21 | `SharedContainer.url` (non-optional, `preconditionFailure`), `SharedContainer.defaults` | `SharedContainer.url()` (`URL?`, nil on Linux or a missing group); `UserDefaults(suiteName: SharedContainer.groupID)` in Apple-only code (`SharedClockMirror`, `FocusMirror`) |
| 21 | snapshot structs without `Codable` (`TrackerSnapshot`, `CheckInSnapshot`, `FolderSnapshot`, `SessionSnapshot`, `DayProgressSnapshot`) | `Codable` added (§3.17) |
| 21 | `keychain-access-groups $(AppIdentifierPrefix)to.atpota.tracker.shared` | App Group access group (C-17) |
| 21 | `TrackerSnapshot.substrate: String`, `.labelID: String?` | `Substrate`, `TrackerLabel?` |
| 21 | user activity `to.atpota.tracker.checkIn` | `to.atpota.tracker.checkin` |
| 22 | `TrackerIntelligenceEvals` (package test target) | `TrackerTests/IntelligenceEvals/` |
| 22 | `Prompts.xcstrings` | `Prompts.swift` constants |
| 22 | `WeeklyReflectionModel` | `WeeklyReflectionViewModel` |
| 23 | `AppStore.live()`, `Router`, `Route`, `SheetRoute`, `place` | `AppContainer.live()`, `AppRouter`, `AppRoute`, `FlowRoute`, `selectedTab` |
| 23 | `SheetHost`, `router.sheet`, `.sheet(item: $router.sheet)` | `OverlayHost` (`App/Overlays/`) + `FlowRoute` covers |
| 23 | `TrackerSummary` | `TrackerRef` (`RepoRecord`) |
| 23 | `StoreFailure` (`await store.delete(uri) -> StoreFailure?`) | 02's `deleteTracker(_:) async` (no result; the store toasts failures) |
| 23 | `TrackerDraft` (`@Observable` class) | `TrackerDraftViewModel` with a `TrackerDraft` value |
| 23 | synchronized `UI/` folder | `DesignSystem/` |
| 23 | `.defaultIsolation(MainActor.self)` on `TrackerIntents` | removed (§6.1) |
| 23 | `SwiftUIWebAuthenticator` | not used (C-15) |

---

## 6. Concurrency and platform rules

### 6.1 Isolation

| Module | Default isolation | Explicitly `@MainActor` | Actors |
|---|---|---|---|
| `TrackerKit` | nonisolated (+ `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`) | `TrackerStore`, `Outbox`, `SyncStatus`, `ToastCenter`, `SpaceStore`, `CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `LoadErrorCards`, `NotificationStore`, `OnboardingState`, `ComposeRequests`, `AuthSession`, `AppViewTrust`, `SocialCaches`, `IntentInbox` drain, `StoreSignOut`, `HealthOverlay`, `HealthDeviceStore`, `LevelingModel`, `LevelingCache` (04's cache, used only by `LevelingModel`; declared `@MainActor` so it is `Sendable` as §6.2 asks, added 2026-11-01), `ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `SupportModel` | `BFFClient`, `IdentityResolver`, `UserLevelCache`, `SpaceSupportCache`, `SpaceReadNotes`, `ParticipantReadShare`, `ImageService`, `ProjectWriteChain`, `SnapshotWriter` |
| `TrackerIntents` | nonisolated (21 §4.3; intent/entity types are inferred nonisolated anyway) | `TimerActivityController`, `SharedClockMirror.write`, helpers that touch the store | none |
| `TrackerIntelligence` | nonisolated (22 §9.1: `@Generable` extension conformances fail in a MainActor-default module) | `IntelligenceService`, `WeeklyReflectionViewModel` | none |
| App, widget, Xcode tests | `MainActor` (A3) | default | none |

- `@Observable` classes in TrackerKit are always `@MainActor` (an
  `@Observable` class in a nonisolated module is not `Sendable`, 23 §6.1).
- `nonisolated async` functions in TrackerKit run on the caller's actor
  (`NonisolatedNonsendingByDefault`). Mark CPU-heavy work `@concurrent`:
  decoding large list pages, `OrderedJSON.parse` of samples, image
  downscaling, SHA-256 batches, export serialization (23 §5.2).
- In the app and widget targets declare `nonisolated` on: route enums
  (`AppRoute`, `FlowRoute`), every `Codable`/`Hashable` DTO the app defines,
  `AppIntentsPackage` conformers, `TimelineProvider`s, **`TimelineEntry`
  types**, control value providers and their value/state structs, and any
  value a nonisolated provider builds (as `nonisolated struct`: a plain
  struct in the MainActor-default widget target gets a MainActor-isolated
  memberwise init the provider cannot call; 21 §10.1 "and its entry type"),
  HealthKit glue types (`HealthAccessProbe`, `HealthDeviceFileStore`
  included, 25 §9.7), `StoreKitMapping` (24 §7.2), notification and
  URLSession delegates, and any factory that builds a closure for a
  non-`@Sendable` callback (23 §5.3 pitfalls 1 and 2; 21 §4.3).
- **App and widget types that conform to a TrackerKit protocol get
  nonisolated witnesses, whatever the type's own annotation.** Under the
  package's `NonisolatedNonsendingByDefault`, a TrackerKit requirement such
  as `TrackerIntentService.trackers() async throws` is
  `nonisolated(nonsending)`, and a `@MainActor final class` adapter's
  witness, on the primary declaration or in an extension, is inferred
  nonisolated: a synchronous read of the `@MainActor` store inside it fails
  ("main actor-isolated property … cannot be accessed from outside of the
  actor"; reproduced with Swift 6.4.1 and the §1.2 flags). Write each async
  witness as `@MainActor func …` (allowed for an async requirement), or
  `await` the store inside a nonisolated witness. A TrackerKit protocol that
  a main-actor app object implements with **synchronous** requirements
  declares them `@MainActor`, as `WebAuthenticator` and `SignOutCoordinator`
  already do.
- `@Generable` types and `Tool`s live only in `TrackerIntelligence` (22 §9.1).
- ActivityKit calls stay inside `TimerActivityController`; an `Activity` is
  never stored outside it or returned (21 §4.5).

### 6.2 Sendable and state

- Every public type declares `Sendable`; value types by default. Allowed
  `@unchecked Sendable`, and only these: `OutboxLog` (main-actor confined),
  `URLSessionTransport`, `UserDefaultsKeyValueStore`, `ObserverAck` (20).
  `nonisolated(unsafe)` is banned.
- No global mutable state: `static let` of `Sendable` values only (metadata
  in App Intents must be `static let` literals, 21 §4.2). Module state from
  the JS becomes instance state (02 §3.7) or a `Mutex` (01 `TIDGenerator`, 04
  warn-once set).
- Closures stored on the main actor are `@MainActor`; closures crossing into
  services are `@Sendable`; mutators captured by a chain are
  `@escaping @Sendable` (01 correction 14, 03 correction 7).
- An `actor` does not serialize async work across `await`: serialize with the
  tail-`Task` chain of 03 §3.8 (`ProjectWriteChain`).
- Every async store path captures `sessionGen` (and `loadSeq`, `timerEpoch`
  where the JS does) before each `await` and re-checks after (02 §3.7).

### 6.3 What compiles where

- `TrackerKit` imports only Foundation, FoundationNetworking (`#if
  canImport(FoundationNetworking) import FoundationNetworking #endif` in every
  file that uses `URLSession`/`URLRequest`), Observation (A1), and
  Synchronization (C-78: `Mutex` in `TIDGenerator`, `MemoryKeyValueStore`,
  the `DateWords` cache; builds on Linux 6.4.1 and the 27 SDKs). Never: SwiftUI, UIKit, Combine, os, CryptoKit, Security,
  AuthenticationServices, UserNotifications, HealthKit, HealthKitUI, Network,
  WidgetKit, AppIntents, FoundationModels, StoreKit. Darwin-only Foundation
  API (App Group `containerURL`) sits behind `#if !os(Linux)` with a Linux
  fallback.
- **StoreKit** is imported only by `Tracker/Platform/Store/` (the one
  StoreKit owner, `AppStoreSupport`, and `StoreKitMapping`), by
  `Screens/Settings/SupportSheet.swift` (`@Environment(\.purchase)`,
  `manageSubscriptionsSheet`) and by `TrackerTests/Store/`. TrackerKit sees
  only the `Sendable` mirrors of 24 §6.3 (`AppStoreSubscription`,
  `SupportOffer`), which `StoreKitMapping` builds. Nothing outside
  the app reads support state: no App Group, widget or intent change (24
  §9.4). **HealthKitUI** is imported only by
  `Screens/Health/HealthExplainerView.swift` (`healthDataAccessRequest`
  needs SwiftUI and HealthKitUI together, 25 §9.7); no extension reads
  HealthKit (25 §3.6).
- `TrackerIntents` / `TrackerIntelligence`: the whole file inside `#if
  canImport(AppIntents)` / `#if canImport(FoundationModels)`; a file that also
  imports ActivityKit or WidgetKit adds `canImport` for it, and iOS-only
  symbols sit under `#if os(iOS)` so `swift test` on macOS still builds.
- App-target code may not be type-checked on Linux; keep it thin and put the
  logic in TrackerKit (23 §4.9).
- **App and widget code never imports CryptoKit.** TrackerKit exports its own
  `public enum SHA256` (01 §4.12), and a file importing both modules could
  not name either unqualified; SHA-256 always comes from TrackerKit. The same
  rule shape covers SwiftUI's `Visibility`, which is why the lexicon enum is
  `TrackerVisibility` (C-25).

### 6.4 Swift 6.4 pitfalls collected from the specs (all reproduced by a spec)

1. `@Observable`: one stored property per `var` declaration (02 §3.8).
2. An enum case named `none` inside an Optional compares as `nil`
   (`ReferralReason.noPending`, `GoalChoice.none`, `GameResultMode.none`,
   `InviteAnswer.none`): compare non-optionals or spell the type (01 §4.5, 02, 06).
3. `public static let a, b: String` without initializers does not compile (01).
4. Public structs need an explicit `public init`, and so do public classes and
   actors another module constructs: a class's implicit `init()` is internal
   (01, 21; §3 preamble).
5. Synthesized `Decodable` ignores `var` defaults and throws `keyNotFound`;
   hand-write `init(from:)` with `decodeIfPresent ?? default` (06 `FeedItem`).
6. Tuples are not `Equatable`/`Hashable`: use small structs in stored
   properties of `Hashable` types (03 `QueryParam`, 04 `RatingBounds`,
   `ConflictOption`).
7. Swift `Regex` `\d` matches every Unicode digit; JS `\d` is ASCII: use
   `[0-9]` or byte checks (01 §4.16).
8. `CharacterSet.whitespacesAndNewlines` and `Unicode.Scalar.Properties.isWhitespace`
   differ from the JS trim set (U+0085, U+200B, U+FEFF): always `JSText` (02, 06).
9. `Double.rounded()` ties away from zero; JS `Math.round` ties toward +∞:
   always `jsRound` (01, 10).
10. `NumberFormatter` defaults round half-even on the binary value:
    `JSFormat.formatNum` rounds the shortest decimal (04 §2.0.2).
11. `DateFormatter` is not `Sendable`: per call or cached per (locale, zone)
    behind a `Mutex` (04 `DateWords`).
12. Linux and Darwin ICU differ in date punctuation: tolerant assertions (04).
13. Foundation's `.urlPathAllowed` differs between Darwin and corelibs: use
    `URIComponent.encode` (11 §2.2).
14. `URLComponents.queryItems` leaves `+` undecoded: `FormURLEncoding.decodeForm`
    (03 §2.5).
15. A MainActor-default module's `Codable` conformance cannot be used in
    `@concurrent` code (23 §5.3 pitfall 1).
16. A closure built in MainActor-default code and handed to a non-`@Sendable`
    callback traps if called off the main thread (`UIColor(dynamicProvider:)`,
    `CTFontManagerRegisterFontURLs`, the Darwin-notification callback of
    `InboxSignal`): build it in a `nonisolated` context (23 §5.3 pitfall 2,
    §6.13). (No `BGTaskScheduler.register` exists in this app, C-41.)
17. `HKObserverQueryCompletionHandler` is not `Sendable`: box it in
    `ObserverAck` (20 §3); region-isolation errors show only in a full build
    or `-emit-sil`, not `-typecheck` (20).
18. `AppDependencyManager.add(dependency:)` takes a `@Sendable` autoclosure:
    build the dependency in a local `let` first (21 §3.5).
19. `@State` is a macro in Xcode 27: a default value OR an `init` assignment,
    never both; never stacked with another wrapper (23 §2.3, §6.1).
20. `$router.paths[.home, default: NavigationPath()]` does not compile: one
    stored path per tab (23 §6.1).
21. `TabView` may crash if the selection names a hidden tab (23 §2.3).
22. `SensoryFeedback.impact` needs labels: `.impact(weight: .light)` (10).
23. A ternary over two `Transition` types does not type-check: `AnyTransition` (10).
24. `swift test` builds every target: the per-file `canImport` guards (23 §4.8).
25. `.v27` platforms need tools 6.4 (23 §2.1); XcodeGen on Linux needs `USER` set (23 §4.2).
26. An `Info.plist` inside a synchronized folder breaks the build; same-named
    files in one target collide (23 §4.10).
27. `JSONDecoder` reads `1.0` as `Int` (verified on Linux; the Darwin run of
    01 §6.13 test 7 must pass too).
28. `swift-foundation` `String ==` uses canonical equivalence; JS compares code
    units: `JSText.utf8Equal` in dedupe and identity spots (01 Q4).
29. FoundationModels enums need `@unknown default`; `Variant`,
    `ToolCallingMode`, `Capability` are structs compared with `==` (22 §9.8).
30. A `ResponseStream` is not `Sendable`: iterate it where it was created (22).
31. Swift's `sort`/`sorted(by:)` is documented stable in 6.4.1 (03
    correction 1); keep `stableSorted(by:)` as the one spelling, with strict
    comparators.
32. A `String` raw enum is not `Codable` unless it says so; a `Codable` enum
    whose payload carries one fails synthesis (route payloads, §3.14).
33. `Decoder.userInfo` is get-only and one `JSONDecoder` has one `userInfo`
    for the whole tree: per-slice context goes through an explicit init
    (§3.3) or `DecodableWithConfiguration`.
34. A struct conforming through a `Codable`-refining protocol silently gets
    `Codable` synthesized over its stored properties unless the protocol
    extension supplies `init(from:)`/`encode(to:)` (§3.2; the extension wins).
35. Two imported modules exporting one type name make it ambiguous in a file
    importing both (`Visibility` with SwiftUI, `SHA256` with CryptoKit); an
    app type with a TrackerKit type's name shadows it silently (C-25).
36. A main-actor app type's witness for a `nonisolated(nonsending)` package
    requirement is nonisolated (§6.1).
37. Registering one BG task identifier twice (`.backgroundTask` and
    `BGTaskScheduler.shared.register`) raises `NSInternalInconsistencyException`
    at launch (C-41).
38. SwiftPM fails the build when a declared resource folder is missing, and
    git keeps no empty folder (§1.2).
39. `UNUserNotificationCenter.delegate` is weak and must be set before launch
    finishes, or a cold-launch tap is lost (C-41).
40. `NSFileCoordinator` and `CFNotificationCenterGetDarwinNotifyCenter` do not
    exist in swift-corelibs-foundation: Apple-only code (C-16).
41. `PurchaseAction` is `@MainActor` and exists only in a view's environment:
    read it with `@Environment(\.purchase)` and pass it per call, never store
    it (24 §2.4).
42. StoreKit's `RenewalState`, `OwnershipType`, `RevocationType` and
    `AppStore.Environment` are `RawRepresentable` structs: a `switch` on them
    needs `default:` (24 §2.4).

---

## 7. Cross-spec behavioural conflicts and how each is resolved

| # | Conflict | Resolution | Reason |
|---|---|---|---|
| C-1 | Envelope: 01 `RecordRef<V>`/`TrackerRef` (typed value, non-optional uri) vs 02/03 `RepoRecord` (raw value, optional uri, optional substrate) | `RepoRecord` (§3.3): raw `value`, non-optional `uri`, stored `collection`, computed `substrate`, named lenses | A2; one stored shape; the lens keeps 01's typed access; a raw value round-trips unknown keys |
| C-2 | `JSONValue.int(Int)` (01) vs `.int(Int64)` (02, 03) | `.int(Int)` everywhere; every `Int64` record number is `Int` | A2; 64-bit on every target |
| C-3 | Patch: 01 struct vs 02 `[String: PatchValue]` | 01's struct, made dictionary-literal compatible with `PatchValue` | A2; 02 call sites keep compiling; `touches` and removals explicit |
| C-4 | Errors: 01 `XRPCErrorInfo` + free `isRecordNotFound` vs 03 `XRPCError` | 03's `XRPCError` (`code` = 01's `errorName`) plus a free `isRecordNotFound(_:)` | the store's `retryable` needs `status`; the JS reads `e.code` (01 correction 20) |
| C-5 | Repo protocol: 01 `RepoClient` vs 03 `RepoAgent`/`XRPCAgent` vs 02 `StoreServices` | `RepoAgent` is the transport protocol (services use it); `StoreServices` is the store-facing facade (02 shape, 03 implements) | two layers with distinct jobs; 01's protocol duplicated 03's |
| C-6 | `StoreServices` details: `loadSpaceBundle` throws + `Set` (02) vs never throws + ordered `[String]` (03); `loadOwnCollection` sorted (02) vs unsorted (03); `sendComposedPost` shapes; `listForeignRecords` `[JSONObject]` vs `[JSONValue]` + `maxPages`; `fetchSampleFields` tuple vs `SampleFields`; `getRecord`/`putRecord` returns | §3.7: never throws, ordered `failed` (plus `failedWhy`, `failedCode` and `truncated` since 2026-11-01, 03 §2.8.2); `StoreServices.loadOwnCollection` sorts as the JS loader of that collection does while `TrackerService.loadOwnCollection` stays unsorted; `sendComposedPost(did:post:) -> PostResult` with `ComposedPost`; `[JSONValue]` + `maxPages`; `SampleFields`; raw `getRecord -> JSONObject?`, `putRecord` Void | JS `loadSpaceBundle` never rejects (02 §2.10), so the `'*'` streak only covers a throw Swift cannot raise; the JS sorts inside the named loaders; foreign records can be any JSON; the drain needs only success |
| C-7 | Typing at API boundaries: 02 takes `JSONObject`/`String` for lens-shaped values and lexicon enums | lens in, lens out where a 01 lens exists; write APIs take the 01 enum; raw `JSONObject` only for whole records (`buildFields` output, copies, folders) and AppView rows | the lens wraps the same raw object, so nothing is lost; writers only ever emit known values |
| C-8 | **HealthKit provenance**: 01 documents `auto` as number-only and proposes tracker-level config; 20 writes `auto` on time sessions and proposes `#healthLink`; 02/05/12 ask whether to reuse `connection` | Tracker-level off-lexicon key **`health`** (`HealthLink` lens: `metric`, `direction`, `aggregation`, `unit`, `publish`, `categoryMap`, `linkedAt`, `backfilledAt`), never a pseudo-`connection`. Health-derived entries carry `auto: true` on **any** substrate (`backfill: true` for history), with deterministic rkeys (`deterministicEntryRkey` per day for number; `deterministicRkey("\(trackerUri)\|hk\|\(uuid)")` per sample for events). `hasConnection` keeps its JS meaning (a `connection.collection` exists; drives `listForeignRecords`); a new `Connections.logsItself(_:)` = `hasConnection` OR `health.direction ∈ {read, both}` drives every "logs itself" surface (manual-write refusals, check-in exclusion, `· automatic`). Values reach the PDS only when `health.publish == true` (I-12); otherwise they are an on-device overlay (`HealthOverlay`, read through `effectiveEntriesByTracker`, C-81). A second device without Health access never deletes `auto` entries it did not derive (it runs no Health diff). `HKMetadataKeySyncVersion` is the save time in ms (no entry `updatedAt`; I-14). **Amended by 25 (I-12 decided):** the lens gains `publishFrom` (the consent day of the device that last turned copying on, 25 §9.3); values reach the PDS only through `HealthGate` (C-84), which also needs a consent receipt on this device; copied entries are written `visibility: "unlisted"` (I-44) and `backfill: true` before the consent day; sensitive links never go in the record (device-local, 25 §9.3, C-83); `Connections.logsItself` reads the effective link (record or device); a `both` input on the syncing device with saving allowed goes to `HealthSource.save` and the day is re-derived instead of being refused (25 §9.5 step 8) | a tracker-level key survives every web spread merge (01 Q2) while entry keys do not; `connection.collection` must stay an NSID the web can `listRecords` (02 Q5, 05 Q19); `auto` already means "derived, not hand-logged" to the web and the AppView |
| C-9 | Reconcile: 02 `ConnectionDiff` vs 20 `reconcile(derived:existingAuto:deletableDays:)` | one pure `AutoEntryDiff.diff(derived:existing:mode:compareKeys:) -> [Op]`: only `auto == true` entries are ever put over or deleted; for day-rkey substrates a date with a manual entry is skipped; modes `.forward(connectedDay:)` (deletes only auto days ≥ that day), `.history(capped:)` (additive when capped), `.health(deletableDays:)` (deletes only inside the window Health vouches for); `compareKeys` = `["value"]` for connections (JS parity), the record's derived keys for Health; ops ordered deletes then puts, each by date then rkey | 20's version could overwrite a manual number day (same deterministic rkey); one diff keeps both paths honest |
| C-10 | Package manifest: 01 tools 6.0 + iOS 18/macOS 15; 21 tools 6.2 + `.iOS("27.0")` + manifest guard; 23 tools 6.4 + `.v27` + per-file guards; 23 `defaultIsolation(MainActor)` on TrackerIntents vs 21 "do not" | §1.2: tools 6.4, `.v27`, per-file guards, no default MainActor isolation in any package target, `TrackerIntelligence` added | A1; 21 and 22 own the reasons for nonisolated defaults |
| C-11 | Reminder maths: 03 `ReminderMath` (push-schedule.js port) vs 04 `CheckinModel` (checkin.js) | one implementation: 04's `CheckinPRNG` + `CheckinModel.occurrencesFor`/`randomMinutes` + `JSCalendar.make`; `ReminderMath` and `ReminderInputError` are dropped (server-side validation has no iOS caller) | A5/A6; `check-reminders.mjs` asserts the two JS copies agree, so one Swift copy loses nothing |
| C-12 | Reminder scheduling: 03 one-shot triggers, earliest 60 in 7 days, `userInfo["url"]`, title from `reminderText`, `.ephemeral` granted vs 11 repeating per time × weekday, "under 64", `userInfo["path"]`, hero-words body | One-shot `UNCalendarNotificationTrigger` (from `cal.gregorian` components) for every moment, `times` and `random` alike; horizon 7 days; cap 60 pending; skip paused and finished occurrences at plan time; identifier `checkin.{id}.{date}.{n}`, thread `checkin-{id}`, `userInfo` = the web payload with `url`; title `Reminders.notificationTitle(name)`, body per I-5; category `CHECKIN` (Start, Later); permission `.authorized/.provisional/.ephemeral` → granted; `remindsHere` = switch on ∧ granted ∧ eligibility ok ∧ requests pending (11); re-plan on launch, foreground, `to.atpota.tracker.refresh`, check-in save, pause, finish, time-zone change, permission change; sign-out removes all `checkin.*` pending and delivered. **Accepted deviation:** native reminders have no fire-time veto (the server's `freshVeto`/`isPausedAt`), so a pause set on another device takes effect here at this device's next `load()`/re-plan; until then an already-planned reminder still fires | repeating triggers cannot express pauses, finished occurrences or per-day `days`; 03 §5.14 has vectors for exactly this plan; payload parity with the web push keeps one router path |
| C-13 | Toast API: 02 vs 11 vs 12; ToastCenter app-side (10) vs TrackerKit (02, 11) | §3.12 in TrackerKit; drawn by `App/Toasts/ToastHost.swift` with `DesignSystem/Overlays/ToastView.swift` | the store pushes toasts and must not import the app |
| C-14 | Shell: 11 `PhoneShell` + `PadShell` (NavigationSplitView, custom sidebar) vs 23 `.sidebarAdaptable`; 10 `RootView`; breakpoint 1000px vs size class | `AppRootView` → `PhoneShell` (compact width: `TabView`, four `Tab`s, clock in `tabViewBottomAccessory`) or `PadShell` (regular width: `NavigationSplitView`, `AppSidebar` filling 10's `SidebarColumn`, column width min 220 / ideal 232 / max 260); decided by `horizontalSizeClass`, never idiom or width (I-26 confirms iPad portrait) | 23 defers to 11; Concept D's sidebar carries the check-in Start, which `.sidebarAdaptable` cannot draw |
| C-15 | Sign-in: 03 `ASWebAuthenticator` vs 23 SwiftUI `WebAuthenticationSession`; callback `tracker://` (03, 11, 13) vs A1 | 03's `ASWebAuthenticator` (`@MainActor`, `prefersEphemeralWebBrowserSession = false`) behind `WebAuthenticator`; callback `to.atpota.tracker://oauth/callback`; no `CFBundleURLTypes` registration (the session intercepts its own scheme; registering would open a hijack surface for other apps' links). **Only the app's own sign-in completes one (2026-10-31, the web's sign-in nonce):** 03 §3.4's `BFFClient.beginSignIn() -> SignInAttempt`, `abandonSignIn(_:)` and `completeSignIn(callbackURL:attempt:)` are all internal to TrackerKit, their only caller is `AuthSession.login(_:returnTo:)`, and nothing public takes a callback URL. `completeSignIn` accepts only the URL returned by the completion handler of the `ASWebAuthenticationSession` that `login` started, at most once, and only while that call is waiting (its attempt is the one in flight, held in memory only, so no stored pending sign-in exists for an opened URL to complete); a URL reaching the app any other way (`onOpenURL`, `onContinueUserActivity`, a universal link once I-7 adds them, a notification's `userInfo["url"]`, a widget, control, intent or Shortcut URL) never reaches it, and one shaped `to.atpota.tracker://oauth/callback?session=…&did=…` is dropped unread (never parsed for `session` or `did`, never stored, never logged): `RouteParser` discards the `oauth/callback` path before any other parsing (23 §6.9), and removes `session`, `did`, `signin`, `error` and `error_description` (the web's `CALLBACK_PARAMS` and `CALLBACK_EXTRA_PARAMS`; `error_description` added 2026-11-01) from any other address before routing it, as `returnPathFor` and `/s` do on the web | `AuthSession` is built at launch, the SwiftUI value exists only inside a view (23 §6.9); A1/A4 fix the scheme. Until P6.19's review the web took a session from any address carrying `?session=&did=`, so a shared link could sign its visitor into someone else's account (D-22's note); it now takes one only with the one-time `?signin=` nonce its own `signIn()` stored (`oauth-client-backend.js#claimPendingSignIn`). The auth session's own completion is the native equivalent: 03 §2.5's `isAllowedNativeRedirect` refuses a query on the native redirect, so a nonce there would need a backend change (I-10 asks the owner whether to make it) |
| C-16 | Processes: 21 §3.4 needs the store to accept writes from the widget process (controls may run there); 02's outbox has one writer (the app) | Mutating intents declare `allowedExecutionTargets = .main`. When an intent nevertheless runs outside the app process, its `@Dependency` is `InboxIntentService` (TrackerIntents/Shared, §4.2), which never touches the outbox: it appends an `InboxRequest` (§3.17: `id`, `at` ISO, `day`, and one kind per mutating `TrackerIntentService` method: logNumber, setDone(true/false), clearDay, startClock, stopClock, addListEntry) to `inbox/intents.jsonl` through `CoordinatedInboxFile` (`NSFileCoordinator`), updates `SharedClockMirror` optimistically, and posts `InboxSignal`. The app's `IntentInbox` (TrackerKit, Linux-safe over the injected `InboxFile`) drains on launch, foreground and the signal, replaying each request in order through the normal store actions **with the request's `at`/`day`** (02 adds the time parameters listed in §3.17), so a replay hours later records the moment the person acted. Widgets read only `widgets/widget-snapshot.json` (`WidgetSnapshotReader`; written by `App/Effects/WidgetSnapshotWriter.swift` after store changes, debounced, and after each challenge-board read) and the clock and Focus mirrors, never the store snapshot **Amended 2026-11-01:** because the app is the outbox's only writer, the port leaves out the web's cross-tab rules (the drain and share Web Locks, the journal's stored/complete marks for another tab, `foreignQueuedClock`/`foreignQueuedStop` and the "stopped in another tab" toast, 02's opening note); should any other process ever queue an op, they come back (02 §6 Q11). | one writer keeps the JSONL outbox's ordering and coalescing guarantees (02 §3.5); replaying through store actions keeps leak checks, guardrails and toasts in one place; the full snapshot is too large for widget memory; TrackerKit must build on Linux, where neither `NSFileCoordinator` nor Darwin notifications exist; a suspended app runs no handler, so the stamp must travel with the request |
| C-17 | Keychain group: 21 `keychain-access-groups $(AppIdentifierPrefix)to.atpota.tracker.shared` vs A4 App Group | `kSecAttrAccessGroup = "group.to.atpota.tracker"` with only the application-groups entitlement | A4; one group for files, defaults and Keychain |
| C-18 | Store root: 02 App Group container; 20 Health caches out of iCloud | store files under the App Group's `Library/Application Support/TrackerStore/`, excluded from backup; Health anchors, any Health overlay cache and the Health device file (C-88) in the app sandbox's Application Support, excluded from backup; no CloudKit or `NSUbiquitousKeyValueStore` anywhere | 20 §8.5 (App Review 5.1.3(ii)); the PDS is the source of truth, like the web's IndexedDB |
| C-19 | Ordering: 01 comparators use `jsLocaleCompare`; 02 once said `<`; 06 `buildFeed` uses `<`; 03 sorts sample paths with `compare(_:locale: "en")`; `findSessionConflicts` order (02 vs 04); `buildFeed` iteration order; `loadAllTrackers` order | every JS `localeCompare` is `jsLocaleCompare` (comparators, `buildFeed`, sample paths, names); sorts via `stableSorted(by:)`; `findSessionConflicts`: trackers by URI, first-seen `startedAt` within a tracker (04); `buildFeed` walks `trackers` order (06); `loadAllTrackers` reassembles in substrate order then `byNewest` (01) | one comparator, platform-independent (Foundation ICU differs Linux/Darwin); Swift dictionaries have no insertion order, so the URI/trackers orders are the deterministic stand-ins (04 Q5, 06 Q7) |
| C-20 | `SessionConflict` twice (02 `Session`, 04 `Stop`) | 04's type (§3.16), `Codable` added; `timerConflicts` is recomputed, never stored | 04 owns the function |
| C-21 | `RunningClock` twice (01, 02) | 02's, in `Store/Core/StoreTypes.swift`; 21's `RunningClockSnapshot` stays a separate widget/intent type built from it (adds name, label, `Date`) | the store owns the running clock |
| C-22 | `Substrate` twice (01 `LexEnum`, 02 `Codable`) | 01's, now `Codable` through `LexEnum` | one enum, one owner |
| C-23 | Labels: 10 `TrackerLabel` (7 cases, `labelOf → TrackerLabel` grey fallback) vs 04 `LabelID` (6 cases, `labelOf → LabelID?`) vs 05 `colorId(of:) → LabelID` "incl. grey" | `enum TrackerLabel { brick, slate, mustard, moss, plum, kraft, grey }`; `TrackerLabels.labels` = the six with names and hues (picker order); `labelOf(_:) -> TrackerLabel?` = JS `labelOf` (nil = no label; never `.grey`); `colorIdOf(_:) -> TrackerLabel` = `labelOf ?? .grey`; `labelName(nil)` = "None"; `TrackerLabel.displayName` = capitalized raw ("Grey") | mirrors `utils/labels.js` exactly while giving views a total type |
| C-24 | Glyphs: 10 `glyphNameFor`/`ConceptIconName` vs 05 `TrackerGlyph.name(for:kind:)`/`GlyphName`; 11's view named `TrackerGlyph` | 05's API; app view `TrackerGlyphView`; a test asserts every `GlyphName` has a `ConceptIcon` | 05 owns `trackerGlyph.js`; a same-named app type would shadow the TrackerKit enum |
| C-25 | Name collisions between app views/view models and TrackerKit types (`FeedCard`, `TileQuote`, `LevelCard`, `TrackerGlyph`, `GoalFormModel`, `PreviewModel`, `SettingsRowsModel`, `Charts` vs Apple's `Charts` module, `GoalScope`, `TrackerIdea`, `ChartDraft`, `QueueItem`, `NoteInput`, `CatchUpCard`), and between TrackerKit and Apple frameworks (`Visibility` vs SwiftUI, `SHA256` vs CryptoKit) | TrackerKit models that collide take the renames of §5 (`CatchUpCardModel`, `ChallengeNoteInput`, `TrackerVisibility`; the app's queue row is `CheckinQueue.Row`); every app-target `@Observable` screen class ends in `ViewModel`; app code never imports CryptoKit (§6.3); §1.2's Mac check keeps the TrackerKit/app type-name intersection empty | an app type shadows a TrackerKit type silently inside the app module; two imported modules with one name make it ambiguous (a compile error at every use) |
| C-26 | Router shapes (11 vs 13 vs 23) | §3.14 | 23 defers to 11; 13's restorability rule keeps routes small |
| C-27 | `ArmedClock`: 12 ports it; 11 says dead code | port the pure choice only, as 04's `Clocks.armedClockTracker` + `ClockMemory` (key `tracker-last-clock`), used by `StartTimerIntent`, `TimerControl` and the toggle control; no screen uses it | 21 needs "the timer to start" without a named tracker |
| C-28 | Leak-rule helpers in 01 `SpaceURI.swift` and 02 `LeakRule.swift`; two `namesSpace` | `Store/Pure/LeakRule.swift` owns `canReference`, `namesSpace` (deep JSON scan, depth > 16 false), `spaceUrisIn` (the same walk, collecting the URIs), `inferSpace`, `spaceOf`, `parentURIFields`, and the refusal words worded by place (`LeakPlace`, `place(of:me:)`, `words(_:_:)`: the JS `privatePlace` and `leakWords`; amended 2026-11-01); `ShareCompose.namesSpace(payload)` (06) is the different, payload-level JS function and keeps its name | two JS functions, two homes |
| C-29 | `TrackerService` in 01 and 03; mutator shapes; `ProjectWriteQueue` vs `ProjectWriteChain` | 03 owns `Services/TrackerService.swift` and `ProjectWriteChain` (tail-`Task` chain); mutator `(inout TrackerValue) -> Void` (JS `mutator(value) \|\| value`); pure halves stay in 01's `RecordBuilders` | 03's chain is the verified serializer; the lens mutator covers both JS return styles |
| C-30 | `TrackerDraft`: 05 value struct, 23 `@Observable` class, 02 `updateTracker(_:mutate: (inout TrackerDraft))` | `TrackerDraft` is 05's `Sendable` value; the screen holds it in `TrackerDraftViewModel`; the store's typed convenience is `updateTracker(_:mutate: (inout TrackerValue) -> Void)` reducing to a `RecordPatch` | values test on Linux; the store patches records, not drafts |
| C-31 | `now`/calendar/locale defaults (`= Date()`, `= .current`) in 05, 06, 04's `JSCalendar.init` | no defaults in TrackerKit; only `SystemStoreClock`, `SystemIDSource`, `TIDGenerator` read the system | A6; a hidden clock read is a compile error, not a flaky test |
| C-32 | 04's "Swift passes `now` everywhere" vs JS real-clock reads (`soloFigure`, `completionSnapshot`, `goalPeriods`, `oneTapFor`) | pass `now` to both readers | identical whenever `now` is the present (04 Q4, 05 Q5) |
| C-33 | Key order: 06 claims `JSONObject` preserves insertion order; 05 needs JS order for `exportDocument` and `flattenPaths` | `JSONObject` is unordered; `OrderedJSON` for the export writers and for sample records (`RepoAgent.queryOrdered`); `goalForWin` and every other JSON comparison in tests is semantic (`JSONValue ==`) | Swift dictionaries have no order; only three outputs depend on it |
| C-34 | `FeedItem` placeholder (03, JSONValue fields) vs typed (06) | 06's typed struct with a hand-written `init(from:)`; `FeedService.enrichEntries` fills it | 06 verified the decoding trap |
| C-35 | Missing web origin: share links would be relative (06 Q6) | `AppLinks` with an empty origin is a configuration error: a DEBUG assertion, the Release "Check web origin" pre-build script on `TRACKER_WEB_APP_URL` (§1.3 edit 8), and share/invite actions hidden (no new copy) if it is still empty at runtime | the JS has no such case; a relative link outside the web app is useless |
| C-36 | Space trackers' clocks and projects; widgets of space trackers | keep both store guards (12 §12.3 items 4–5): a space clock stays device-local (`isLocalClock`); charts of space trackers are refused; `WidgetSnapshot` and Spotlight follow I-22 | the timer singleton and dashboards are public records |
| C-37 | `CheckinDevice` three ways (02 store's `Settings`, 11 using it as the store, 04 value) | 04's `CheckinDevice` is the per-check-in value; `CheckinDeviceStore` (02) is the store and returns it | one value type for model and store |
| C-38 | `UserLevelCache` (03 actor) vs 13's `SocialCaches.userLevels` | `UserLevelCache` stays the one level cache (services use it for feed enrichment); `SocialCaches` (a `@MainActor @Observable` class, 13's first option) reads levels through it and exposes version counters for views | an actor cannot be observed; the services need the cache off the main actor |
| C-39 | `ConfirmSheet` defined by 13, absent from 10 | lives in `DesignSystem/Overlays/ConfirmSheet.swift` (13's spec), used by 11/12/13; 12's `DeletePhotosSheet` builds on it | one confirm primitive |
| C-40 | App Intents in a package vs a framework target (21 unverified) | start with the package (`TrackerIntentsPackage` + app/widget packages including it). If Xcode 27's extractor misses package types (intents absent from Shortcuts), move `Sources/TrackerIntents/` unchanged into an Xcode framework target `TrackerIntents` in project.yml and drop the package product; nothing else moves | A1 fallback |
| C-41 | One `TrackerApp` (11, 20, 21, 23 each sketch one) | one `App/TrackerApp.swift`: `init` builds `AppContainer.shared`, registers `TrackerBackend`, calls `TrackerShortcuts.updateAppShortcutParameters()`; `@UIApplicationDelegateAdaptor(AppDelegate.self)` (Health observers at launch); `WindowGroup { AppRootView() }` with `onOpenURL` (a URL on the `oauth/callback` path is dropped unread before any other parsing, even the `?ref=` capture; else capture `?ref=` first, then `RouteParser`; never `completeSignIn`, C-15; the same holds for `onContinueUserActivity`, widget, notification and Shortcut URLs), `onContinueUserActivity`, `scenePhase` (foreground resync 30 s floor, notifications refresh ≤ 1/min, `persistNow` on background), `.backgroundTask(.appRefresh(BackgroundTasks.refreshID))` and `(…healthRefreshID)`, **the only registration of either identifier**: nothing calls `BGTaskScheduler.shared.register` (registering one id twice raises at launch); `BackgroundTasks.scheduleRefresh()`/`scheduleHealthRefresh()` only submit requests. **Notification delegate:** `AppContainer.live()` (run from `TrackerApp.init`) builds `ReminderCenter`, whose `init` assigns `UNUserNotificationCenter.current().delegate` to its strongly held `nonisolated ReminderDelegate` (it hops to `@MainActor` to route `userInfo["url"]`) and calls `registerCategories()`; `AppDelegate.application(_:didFinishLaunchingWithOptions:)` touches `AppContainer.shared` too, so both happen before launch finishes. From N6.5, `AppContainer.live()` also calls `appStore.start()`, so `Transaction.updates` is observed from that same moment (24 §7.1) | Apple requires the delegate before launch finishes (a cold-launch tap is lost otherwise) and the property is weak |
| C-42 | Store API names used by screens (11 `initTrackers`, 13 `getDefaultVisibility()`) | 02's names (`initialize(did:handle:)`, `defaultVisibility`) | 02 owns the API |
| C-43 | 02 Q3 cold-start overlay | on `initialize`, lay queued outbox ops over the painted snapshot with `LocalOverlay` (amended 2026-11-01: the web now does the same, `trackerStore.js#layQueueOverSnapshot`, so this is parity, not a deviation) | a lost debounced snapshot write can no longer show pre-edit data offline |
| C-44 | 02 Q6 background drain | `to.atpota.tracker.refresh` flushes the outbox (inside `beginBackgroundTask`), re-plans reminders, refreshes notifications and the badge, rewrites the widget snapshot; no retry loop beyond the JS's own (amended 2026-11-01: the JS now retries each drain lane on its own wait, 5 s doubling to 5 min, and the port keeps that, 02 §2.4) | the JS triggers and retries plus iOS's own scheduling cover it |
| C-45 | 02 Q7 `markAllRead` with an unparsable date | unparsable dates are ignored by the max; `lastSeen` stays finite | NaN in memory has no meaning; harmless deviation |
| C-46 | 02 Q8 keyboard-shortcuts flag | kept (D-17, per device, key `tracker-keyboard-shortcuts`); row visibility per I-31 | D-17 is decided |
| C-47 | 02 Q9 / 03: who removes reminders on sign-out; who implements 03's `SignOutCoordinator` | TrackerKit `Store/StoreSignOut.swift`: `@MainActor final class StoreSignOut: SignOutCoordinator` over the store, `SpaceStore` and `CheckinDeviceStore`, built by `AppContainer.live()` before `AuthSession` (whose `init` takes it); `resetAfterSignOut` → `CheckinDeviceStore.settleSignOut` → `ReminderCenter.removeAll()` (through 02's reminder sink). **Amended by 25:** it also removes this account's Health device entries (`HealthDeviceStore.removeAll(did:)`, matched by each key's record DID through `SpaceURI`, so a group-space tracker is handled), forgets its overlay, and calls the app's Health stop through a sink the app sets, as for reminders (observers and background delivery; anchors and hashes only when no account on the device still has a link, 25 §6, §7). **Amended 2026-11-01:** it also serves the early sign-in (03 §3.4 `start()`): `holdLoadsUntilAnswered()` makes the session's answer a `Task<Bool, Never>`, hands it to 02's `TrackerStore.holdLoads(until:)` (the web's `holdLoadsUntil`, which holds `SpaceStore.hold(until:)` too) and returns the closure that settles it (no load reads or writes until then), `resetAfterEarlySignIn()` is `resetTrackers()` + `resetSpaces()` with the caches kept | the coordinator already sequences sign-out; a separate object breaks the AppContainer ⇄ AuthSession init cycle and tests on Linux |
| C-48 | User activity spelling `checkIn` | `to.atpota.tracker.checkin` | §5 spelling rule; nothing shipped yet |
| C-49 | 03 Q8 PostgREST `or=` quoting | quote a value with PostgREST double quotes only when it contains `,`, `(`, `)` or `"` (the rule 03 already applies to `in`); a `did:plc` request is byte-identical to the web's | parity where it matters, safety for exotic `did:web` |
| C-50 | 01 Q3 `1.0 → 1`; Q4 utf8 equality; Q5 optimistic uri | accept all three | semantically identical in atproto; JS `===` is code-unit equality; no JS path reads a missing uri |
| C-51 | 01 Q7 lexicon fixtures | `LexiconFixtureTests` reads `<repo>/lexicons/` by walking up from `#filePath` (six levels from `Tests/TrackerKitTests/Model/`; five would be `ios/lexicons`, which does not exist); never copied; a checkout without it fails, not skips (§4.6) | `lexicons/` is the source of truth; a silent skip would never check it |
| C-52 | 04 Q6, Q7; 05 Q1–Q4; 05 Q7 | non-number `value` reads as 0; drop the `levelWords()` undefined assertion; truncate `scale` to an `Int` 0…6; read scale through `effectiveScale` everywhere except `Challenge` (06 documents `clamp6` with `Number`); CSV time cell for an invalid `createdAt` is `"Invalid "` (byte parity); a retired `timer` input reads back as `toggle` (parity); `getByPath` supports keys, indices and `.length` only | parity wherever a vector or visible behaviour depends on it; no client writes the malformed inputs |
| C-53 | 05 Q10 failed PDS lookup cached for the session | failures cached for 5 minutes, successes for the session | a transient failure should not hide images all day |
| C-54 | 05 Q11 emoji newer than iOS fonts | catalogue and search stay byte-identical to the web (tests); the picker hides glyphs the system font cannot draw (app-side coverage check) | search parity plus no tofu |
| C-55 | 05 Q13, 13 Q9 "Check for a new version" | dropped on iOS; About shows the version line (`AppVersion`) | the App Store updates the app (03 §2.10) |
| C-56 | 05 Q9 EXIF | `ImagePrep` strips all metadata (GPS included) | the web's canvas re-encode strips everything |
| C-57 | 05 Q17 bench fixtures | the committed `ios/Tools/export-trackerkit-data.mjs` (05 §4.2 step 0) writes `Tests/TrackerKitTests/Fixtures/*.json`, `Sources/TrackerKit/Resources/*.json` and `Tracker/Resources/Preview/fixture-snapshot.json`; the module-local check-tracker-models fixture (lines 95–305 of the script) is copied verbatim into `ios/Tools/models-fixture.mjs` with its source line range in a header comment, and the tool imports that copy; `scripts/` is not changed by the port | fixtures must be exact (04 correction 10) and reproducible on every JS change |
| C-58 | 05 Q18 `EntryGuardrails` | confirmed | avoids FoundationModels' `Guardrails` |
| C-59 | 05 Q22, 10 Q7 haptics row | "Vibrate on a tap" shows where the device can vibrate (iPhone yes, iPad no), exactly as the web's rule | parity with the existing rule |
| C-60 | 06 Q3 lone surrogates; Q4 malformed escapes | drop the dangling high surrogate; `parseRecordRoute` returns nil → `NotFoundView` | Swift strings cannot hold lone surrogates; a crash is never right |
| C-61 | 06 Q10, 21, 22 social text from intents and the model | intents and Foundation Models compose and gate social text only through `ShareText`, `ShareCompose.composeBlocker`, `Engagement.canEngage`, `FeedItem.mine`'s privacy filter, `LeakRule` and `HealthGate.mayLeaveDevice` (C-87); a generated post about a space or off-profile tracker is refused by the same gates | one set of privacy gates |
| C-62 | 10 Q8, Q9 fonts and line height | verification tasks on the first Mac build (DEBUG launch assertion on PostScript names and `tnum`); keep `lineSpacing` + padding unless the 27 SDK offers a line-height modifier | not decisions |
| C-63 | 11 status bar on the check-in cover; sidebar next-check-in text | light status-bar content in both themes (`toolbarColorScheme(.dark, for: .navigationBar)`); the sidebar derives its text from the Home hero model (`SOON_MINUTES` included) | the hero is dark in both themes; p618 finding 14 |
| C-64 | 12 iPad List/Board switch; phone tile long-press | keep Concept D's `Segmented` in the header; a tile tap opens the page and the context menu offers the preview | 12's recommendations; no copy or data change |
| C-65 | 13 Q10 pull to refresh | `.refreshable` on Home, Check-ins, Trackers, Friends, profiles, notifications, leaderboard; not on You or Achievements (store-only reads) | refresh where a network read exists |
| C-66 | 20 per-device sync; 18:00 sleep window | "Sync Apple Health on this iPhone" is device-local, on for the device that linked; **amended by 25:** it is `HealthDeviceEntry.syncHere` in `health-device.json` (C-88), not a `UserDefaults.standard` key, and a second device takes over through the link sheet (25 §3.7); sleep uses the 18:00 → 18:00 window ending on the wake day | 20's recommendations; device state never goes in a record |
| C-67 | 21 single `AppShortcutsProvider`; 10-shortcut limit | one provider in `App/Intents/TrackerShortcuts.swift`; 21 picks the ≤ 10 shortcuts from its own set plus 11's and 13's proposals | Apple's limits; 21 owns the intent layer |
| C-68 | 11 `StateToast`, `SignInPrompt` copy keyed by `AuthSession` | as 11 §2.10 with `AuthSession` | rename only |
| C-69 | 13 Mention needs `Hashable` (06) | `Mention: Sendable, Hashable, Codable` (03 file) | synthesis must be in the declaring file |
| C-70 | 06 `PersonRef` lacks did; `AppViewState` lacks offline | §3.16 | 13's needs |
| C-71 | Day key year padding (20 `%04d` vs JS unpadded) | `JSCalendar.dayKey` (unpadded, JS parity) | identical for every year the app sees |
| C-72 | Logging inside pure code (04 `missingLinkCtx`) | `LogSink` (§3.11) | no `os` on Linux |
| C-73 | Live Activity ownership | attributes and controller in `TrackerIntents/LiveActivity/`; UI in `TrackerWidgets/LiveActivity/TimerLiveActivity.swift`; ActivityKit is called only inside `TimerActivityController`, and the controller is called by exactly three things: (1) `App/ClockActions.swift` after each store clock action (screens are foreground); (2) the clock intents' `perform()`, awaited inside it, so a background start counts as coming from the `LiveActivityIntent`; (3) one `AppEffects` observer of `store.runningTimer` calling `reconcile(with:accountDID:)` for clocks changed by `load()` or another device. Callers pass `AppContainer.shared.auth.session?.did` (no activity without one). The store never calls ActivityKit | A1: TrackerKit cannot import TrackerIntents, and 02's `TrackerStore.init` has no clock hook |
| C-74 | `OkResult` refusals for intents (02 §3.4) | `OkResult.refusal: StoreRefusal?` (the enum of §3.16, with associated values for the dynamic texts); intents speak `refusal.message`, the exact toast text | one source of words; a guardrail or spaceStore message is not a compile-time literal |
| C-75 | 11 Q1: mixed web and iOS use of one account; which device reminds (A5 only says reminders are on-device) | Reminders are per device: a device reminds only when its own `CheckinDevice.remind` switch is on and notification permission is granted (`remindsHere`, C-12). iOS never registers, reads or removes a web push subscription; a browser and the phone with both switches on both remind (accepted) | the switch is already device-local on the web (`checkinDevice.js`); A5 rules out a server-side arbiter |
| C-76 | 11 residual: Home's one-tap Stop uses `stopClock` + its own toast while the strip uses `stopClockWithToast` | both call `ClockActions.stop()` (12 §1.4, `App/ClockActions.swift`, the port of `stopClockWithToast`): `stopClock()` plus the `ClockWords.stopped` toast, then the Live Activity update (C-73) | same words, one path |
| C-77 | 03 residual: upload-blob maps any error whose message contains "invalid" to 401 `SESSION_EXPIRED` | `ImageService` upload failures show the upload-failure toast of the owning screen and never `SignInPrompt` copy; `needsSignIn` is unchanged (03 already never raises it here) | a PDS validation error is not a sign-out |
| C-78 | A1's TrackerKit import list (Foundation, FoundationNetworking, Observation only) vs the specs' `Mutex` (01 `TIDGenerator`, 02 `MemoryKeyValueStore`, 04 `DateWords` cache) | **Amendment to A1:** TrackerKit may also import Synchronization, for `Mutex` only | builds on Linux 6.4.1 and every 27 SDK; the alternative is `@unchecked Sendable` locks, which §6.2 bans |
| C-79 | 10 §4.1 asks for an Acknowledgements row (OFL 1.1: the licence must be viewable); 13 has none | `Screens/Settings/AcknowledgementsView.swift` (owner 13) reads `OFL-Gabarito.txt` and `OFL-RethinkSans.txt` from `Bundle.main`; reached from an `Acknowledgements` row under About in `SettingsRows.rows(...)` (after the version line), pushed as `AppRoute.acknowledgements`; no `Settings.bundle` | one licence surface inside the app, in the Settings grammar |
| C-80 | No spec plans a privacy manifest (22 §10.3 assumes one) | `PrivacyInfo.xcprivacy` in both bundles (§2 row). **Amended by 24 and 25:** the app's collected-data list declares Health and Fitness from the first release, not only once copying ships (what people type into health trackers is already "user provided health data" the AppView indexes, 25 §10.4), Purchase History from N6.5 (24 §9.5), and User ID, Name, Photos or Videos and Other User Content once the owner confirms (I-12); the widget's list stays empty; the App Store Connect answers match | App Group `UserDefaults` is a required-reason API; uploads without declared reasons are rejected (ITMS-91053); the label describes the app, not one setting |
| C-81 | The default Health path (I-12 overlay) had no type, file or merge point; TrackerKit cannot import HealthKit | `HealthSource` (TrackerKit protocol, app `HealthSync` implements it, `TrackerStore` takes `health: (any HealthSource)?`), `HealthOverlay` (TrackerKit `@MainActor @Observable`, cache `health-overlay.json` in the app sandbox) and the one selector `effectiveEntriesByTracker`/`readEntries(for:)`, with §3.17's reader rule; overlay entries are synthesized with the same deterministic rkeys as published ones, so a day the gate later publishes moves to the outbox unchanged. **Amended by 25:** the reader rule is 25 §9.5 step 3 (§3.17: per tracker this device reads, overlay replaces stored `auto` entries by rkey, never a manual one), the overlay always receives derived figures, and the glance surfaces read `glanceEntriesByTracker` (C-85) | one merge point keeps Health values out of the outbox and the PDS by default while every screen shows them; the protocol lets previews and Linux tests run without HealthKit (20 §11); with consent per device and per day one tracker can hold copied and held days at once, which the old "overlay only while `publish != true`" rule hid |
| C-82 | 21 §8 puts App Shortcut phrases in `AppShortcuts.xcstrings` | English-only v1 (I-29): phrases stay in code (`TrackerShortcuts.swift`); no `AppShortcuts.xcstrings` until a second language ships | a catalog with one language adds an extraction step and nothing else |
| C-83 | Sensitive Health types: I-12's and 20 §8's lists vs a fail-safe tier | `HealthPolicy`'s allow-list of 14 everyday metrics decides (25 §2.3); every other metric id, including any added later, is sensitive: read-only, its figures only on this device, never copied, never saved to Apple Health in v1, its link kept in `health-device.json` (never the record); New tracker seeds no name for a sensitive preset, starts it Off your profile and says its name and set-up are public data (25 §3.2; I-42, I-46) | a public record naming `menstrualFlow` tells everyone the person tracks it; an allow-list fails safe |
| C-84 | Consent in copy only vs in code | `HealthGate` (TrackerKit, pure) runs before every read, every save and every publish, in 25 §9.4's hold order; publishing needs the record's `health.publish`, a consent receipt on this device no older than the record's `publishFrom` (else `staleConsent`), an everyday type, a matching repo and a day on or after this device's consent day (earlier days only in `.copyPast` within `pastFrom`, as `backfill: true`); the drain re-checks `auto` entry puts at flush and drops held ones with a log line; stopping purges queued puts (`Outbox.removeQueued(where:)`); `apply` writes the receipt first and turns nothing on if it did not reach disk | Apple's express-permission rule and 5.1.2(i); a consent that would be gone after a relaunch never backs a publish |
| C-85 | Glance surfaces (21, 11 §3.9, 13 §18) vs device-only sensitive figures | widgets, controls, the Live Activity, Spotlight and every intent read `glanceEntriesByTracker` (§3.17), which drops the overlay entries of sensitive or device-held links; an intent's dialog for such a tracker is `{name} shows its figures only in the app.`; everyday device-only figures show like any figure (I-22's reasoning); no extension reads HealthKit or asks Apple Health | lock-screen and Siri surfaces can be read without unlocking |
| C-86 | Copies of a linked tracker | `copyTracker`, `TrackThisToo.copy` (13) and Discover saves strip `health` and never copy a local link; challenge templates cannot carry it (`TEMPLATE_KEYS` in `src/utils/challenge.js` is a whitelist, pinned by a test); onboarding presets carry none of their own, only first run's Health step adds a link; duplicating toasts `Made {Steps copy}. The copy doesn’t use Apple Health.` | a copy would otherwise read Apple Health on a device that never agreed |
| C-87 | Paths off the device (posts, board and chart shares, exports) | each consults `HealthGate.mayLeaveDevice` (true only for no link, a save-only link, or an everyday record-held link with `publish == true`); a device-only Health tracker offers no share action; export and *Your data* read stored entries only, with 25 §7's export note | 5.1.2(i); one gate for every way out |
| C-88 | Health device state in `UserDefaults.standard` (20 §5.4, C-66) vs backups | one file, app sandbox `Application Support/health-device.json` (25 §9.2): per tracker URI `syncHere`, the effective link's `metric` (so `linkedMetrics()` works at `didFinishLaunching` with no store), consent receipts, `limitedFrom`, sensitive links; atomic writes, excluded from backup, `.completeFileProtectionUntilFirstUserAuthentication`; a file that exists but can't be read holds every write until a later `reload()`, and one that reads but doesn't decode (or has another version) is moved aside before the first write | `UserDefaults` is backed up (5.1.3(ii), read conservatively as C-18 does); a failed read must never erase sensitive links or receipts |
| C-89 | Supporter status on iOS (13 §12.7 server-only vs StoreKit) | the backend's union (any provider), or this device's own entitling App Store subscription for this DID; never a subscription carrying another DID's token, nor a tokened one before this DID's token has loaded (`SupportSheetModel.isMine`) | the badge shows at once after a purchase, and on Sandbox for App Review |
| C-90 | Offering a plan | never while the backend's answer is unknown or failed, nor to anyone it calls a supporter through any provider | nobody pays twice (3.1.2(b)) |
| C-91 | Stripe, Patreon and web links on iOS (03 §2.11, 13 §12.7) | none in any storefront; Stripe and Patreon supporters see a read-only line and are never offered a second payment | 3.1.1(a) and 3.1.3 outside the US; one code path (I-49) |
| C-92 | Finishing App Store transactions | after the backend answered verify (200, 409, 400, 422), or at once in the Xcode environment; never on an unverified result or an unreachable backend | the badge is delivered by the backend; StoreKit re-offers unfinished transactions at launch |
| C-93 | Supporters in 03 and 13 vs 24: 03 §2.11 (Stripe link-out), §3.2 `AppConfig.patreonURL`, §3.8's `checkoutURL`/`portalURL`/`patreonURL`/`stripeEnabled`; 13 §11.2's `support` row ("Shown"), §12.7's "iOS: App Review" paragraph and its Monthly/Yearly/Patreon buttons, §12.8 (Stripe's return), §19.2 question 1; §4.3's old `SupportLinks.swift` | 24 owns supporters on iOS: `SupporterService` and `AppConfig` as 24 §6.6, `SupportModel` as 24 §6.7 (13's server rules kept: one read in flight, the 3 s re-read, a failed read keeps what this DID knew, another account's reading never shows, sign-out clears it), the row and sheet as 24 §8 (row shown per `SupportSheetModel.rowShown`, exact copy per §8.3), no Stripe return on iOS. Until N6.5 attaches StoreKit, `offers` stays `.unavailable`, so A5.15 builds 13's Settings with the row shown only to existing supporters, read-only (I-6's old default) | the owner decided I-6 (2026-10-20); one spec per feature, and A5.15 never waits for StoreKit |
| C-94 | Apple Health in 20 vs 25: 20 §0 item 6, §2's purpose strings, §4's "Rules that shape the UX" and the `LinkHealthButton` sketch, §5.4's `UserDefaults` registry, §7's publish path, §8 (incl. the §8.2 consent sentence), §9's sensitive rows, §10's proposal | 25 owns everything the person sees and every consent rule; 20 keeps the HealthKit engine (queries, writes, sync ids, anchors, reconcile, background delivery) and runs it behind `HealthGate`; 20 §9's sensitive rows are direction R only; forward copies start at each device's consent day, the copy-past job is `.copyPast` with `backfill: true`; unlink and delete offer 25 §4.3's choices (keep copied entries, remove saved samples opt-in); per-device take-over per 25 §3.7; `HealthMetric` gains `isWritable` and `HealthMapping` (20 §9's table as data); 20 §8's quotes stay as background | the owner decided I-12 (2026-10-20); 25's precedence line gives it the UX and consent rules |
| C-95 | Health on the screen specs vs 25: 12 §10 (settings sections, *How it's logged*, unit locks, posting, export, delete, duplicate), §11 (New tracker), §7.3.2 (about rows), §12.2 and §12.4's Health bullets; 13 §7.9 (Join), §11.2 (rows), §12.10 (sign out), §18's HealthKit row; 11 §9 (first run), §9.3 (`joinSentence`), §14 (the `From Health` pick); 10 (`PrivacyNote`, `ConceptIcon`) | the screens follow 25 §3–§8 with `HealthWords`' exact copy: the `health` settings section after *From another app* (25 §5); New tracker's *From Apple Health* kind and step-4 *Where its figures go* (25 §3.2); the `appleHealth` row and review screen (25 §3.4, §6); the Join card's consent box, off, Join disabled until ticked, no Apple Health request there, consent written before `joinChallenge` (25 §3.5); the conditional first-run step with every box off (25 §3.1); 11 §14's `From Health: {71.4 kg}` pick is dropped (it would publish a Health figure as a hand entry); 10 gains `PrivacyNote(kind: .device)` and `ConceptIcon.health` | one consent flow and one set of words everywhere a Health figure appears |
| C-96 | Spaces and groups in every spec written before this branch (ios-drift §16): `com.atproto.simplespace.*`, `readPolicy`/`writePolicy`/`appAccess`, the backend's DPoP-bound space credential, two space types, `members` on a space read, `probeSupport`'s `'backend'` reason, no Open Social groups; and this branch's other web changes (the store hardening, connections, leveling, feeds, images, copy) where a spec still describes `origin/main` | the October 29 2026 alpha and Open Social groups as this branch built them (D-24, D-25): three space types (`personal`, `group`, `hostedGroup`, §4.1 `Model/Spaces.swift`), policy objects, `com.atproto.space.*` + `com.atproto.memberspace.*` through the proxy for your own repo (03 §2.4.5), other members through `/spaces/read` (03 §2.4.7) and group hosts through `/groups/host` (03 §2.4.13), the service and its types as 03 §2.8.2 and §3.8, the store's space lane, held codes, closed groups and record-link confirm as 02 says them, the screens as 12 and 13 do, the copy from `SPACE_COPY` and `utils/spacesView.js` verbatim. Where a spec still carries the old shape, that text is void; where two specs disagree on a name, §5 decides, else the web's name | the web is the source of truth (brief, D-25); one wire contract for both clients, since a native app talks to the same BFF |

---

## 8. Owner decisions still open

Each item: the question, the options, the **RECOMMENDED default the build
proceeds on**, and the specs it touches. D-numbers are
`docs/design/decisions.md`. Questions that were implementation details are
answered in §7 and not repeated here.

**Decided on 2026-10-20 by the owner: I-6 (supporters, specified in
`24-supporters-storekit.md`) and I-12 (Apple Health consent, specified in
`25-health-opt-in.md`).** Both keep their numbers so every reference still
resolves; their entries now state the decision. The questions the two specs
raised are I-42 to I-46 (25) and I-47 to I-49 (24).

**Settled by the web, followed on 2026-10-31.** After 80b1978 (2026-10-19),
the web these specs were written from, the web's owner decided D-8, D-22 and
D-23 (2026-10-20), and the web built P6.18's fixes, the signed-out public pages (P6.19), Agent access and
one constant for the app's name (P7.2). The owner's direction for the refresh
is parity with the web. So I-1, I-3 and I-4 state the web's decisions, I-32
and I-37 record rulings the web's owner made, and I-2, I-34, I-35, I-36 and
I-39 take what the web built as their default; each entry says what it was.
I-30 records the one web ruling iOS keeps apart from, and why.

**Copy, identity, accounts**

- **I-1 (D-8) The not-encrypted sentence. DECIDED on the web (owner,
  2026-10-20: D-8's proposal); followed here 2026-10-31.**
  `SpaceCopy.notEncrypted` = "A space limits who can ask for the data. It
  isn’t encrypted: the server that hosts your account, and any app you sign in
  to, can still read it." (01 §3.15 verbatim: U+2019, no dash), one constant
  every surface reads. Was: the old shipped constant (01 §3.15 before
  2026-10-31: "it is not encryption", "Your PDS") until decided. Touches 01,
  10, 11, 12, 13, 20 §8, 25.
- **I-2 (D-14) App name.** Still deferred on the web. Options: a name now, or
  keep the working title. **Default (changed 2026-10-31 to follow the web's
  P7.2, one constant for the name): every name the app shows or writes reads
  `AppWords.name` (01 §3.16, §4.17), the web's `APP_NAME`, "[App name]" until
  D-14: the screens' "[App name]" ("What is [App name]?", the brand, a public
  page's title), composed posts and link cards, which also read
  `AppWords.tagline` (the web's `APP_TAGLINE`; a board's card alone keeps
  `shareBoard.js`'s own older tagline, as 06 §2.18's `ShareBoard.tagline`),
  so a post from either app names the app the same way. The bundle display
  name stays `CFBundleDisplayName` = `$(TRACKER_DISPLAY_NAME)` = "Tracker": it is the
  home-screen label and the name Siri hears in every App Shortcut phrase
  (`\(.applicationName)`), and a bracketed placeholder can't be spoken. At
  D-14 set all three: `APP_NAME` on the web (and `backend/lib/config.js`'s
  `client_name`), `AppWords`, and `TRACKER_DISPLAY_NAME`.** Was: every web
  "[App name]" read the bundle display name, and 06's posts said "tracker".
  Whether "[App name]" may appear in real posts before D-14 is an open
  question on the web too (`docs/design/plan.md`, "Next session" item 3).
  Touches 01, 06, 10, 11, 13, 21 §16.4, 23.
- **I-3 (D-22) Signed-out visitors on a shared link. DECIDED on the web
  (owner, 2026-10-20: option 2, read-only public pages, built in P6.19);
  followed here 2026-10-31.** Signed out, an address draws by
  `signedOutView` (`src/app/gate.js`): `/` the landing, `/create-account`
  Create an account, a public page (`publicPageOf`, `src/app/nav.js`: a
  profile and its tabs, a tracker's permalink and its `/history`, a challenge
  or a check-in at `/challenge/…`, `/activity/…` or the record's permalink),
  else the sign-in at that address, which returns there after signing in (the
  router keeps the target, as before). A public page reads only what is
  already public (the owner's PDS and the public AppView, with no viewer
  DID) and writes nothing: each screen drops its writing controls signed out,
  the store refuses every mutation with no account before any optimistic
  change, and the log, report and compose overlays are refused. Likes and
  replies show as figures; one bar offers Create an account and Sign in, both
  returning to the page; Back on a cold visit goes to the owner's profile (a
  tracker, a check-in) or, on a phone, to the landing ("What is [App name]?":
  a profile, a challenge). A board, a folder, a tracker's `/log` and `/edit`,
  `/profile`, `/profile/edit` and the `/space/…` form still show the sign-in.
  On iOS these pages open from any address the app receives while signed out
  (a universal link once I-7 claims these paths); `RouteParser` already
  resolves the routes, so they need no route changes. Web sources:
  `docs/design/data-map.md` §5.7 and the "Signed out" rows of §6.6, §6.9,
  §6.10, §6.11; `src/app/PublicLayout.jsx`, `PublicBar.jsx`,
  `hooks/useSignedOut.js`. Was: sign in first. Touches 02 (§0 point 10 and
  §1.3 "No account": with no DID bound every store mutation refuses silently;
  §3.9 Boot: signed out the store is never initialized), 06 (`canEngage`
  with no viewer is false), 10 (read-only figures, the text-link Back), 11
  (the gate, the bar, overlays), 12 (a tracker read signed out), 13 (a
  profile, a challenge, an activity page).
- **I-4 (D-23) What referral rewards promise. DECIDED on the web (owner,
  2026-10-20: only what exists); the default already matched, recorded
  2026-10-31.** Referral XP, the recruiter, evangelist and ambassador badges
  and the tier name; no scheme or perk rungs (the web's `referralPerks` still
  computes them and nothing shows them). Touches 03, 06, 13.
- **I-5 Reminder copy on iOS.** Options for the privacy sentence: 11's
  "Reminders are set on this device. Their times stay here." or the web's
  server sentence; for the notification: the web push copy (title "Time for
  your {name} check-in", empty body) or 11's ("{Evening check-in}" + hero
  words). **Default: 11's privacy sentence; title from
  `Reminders.notificationTitle` (web parity); empty body; actions Start and
  Later.** Touches 03, 04, 11.
- **I-6 Supporting the app on iOS. DECIDED 2026-10-20 (owner): people
  subscribe in the app through Apple's system, StoreKit
  (`24-supporters-storekit.md`).** Two auto-renewable plans in the
  `Supporter` group (monthly, yearly; level 1; Family Sharing off; Billing
  Grace Period 16 days; no offers or trials) feed `trackerapp_supporters`,
  now a public view over private entitlements (the union of Stripe, App Store
  and Patreon), through App Store Server Notifications V2 and a verify
  endpoint; a purchase is tied to the DID by an app account token the backend
  issues behind the BFF session. Supporters get the badge only. No Stripe,
  Patreon or web link on iOS (C-91); existing Stripe and Patreon supporters
  see a read-only line and are never offered a second payment (C-90). Until
  N6.5, the build behaves as the old default (status read-only, C-93). Still
  open: I-47 to I-49. Touches 03, 13, 24.
- **I-7 Production web origin and universal links.** Options: name the origin
  and claim `/s`, `/profile/*`, `/challenge/*`, `/activity/*`, `/space/*`
  with an AASA file plus `applinks:` (links open the app), or links always
  open Safari. **Default:
  origin from `TRACKER_WEB_APP_URL`; no Associated Domains until the origin and
  AASA exist; `?ref=` capture works for any link the app does receive.**
  `/challenge/*` and `/activity/*` were added to the options on 2026-10-31:
  with `/profile/*` they are the addresses I-3's public pages answer.
  Touches 03, 06, 11, 13, 23.
- **I-8 Sign-out scope.** `/oauth/logout` ends every session of the DID, web
  included. Options: keep; add a this-device-only logout. **Default: keep.**
  Touches 03, 13.
- **I-9 BFF session lifetime.** Tokens expire 30 days after creation and never
  renew. Options: keep; sliding expiry; a renew endpoint. **Default: keep; the
  existing `SignInPrompt` handles expiry.** Touches 03, 11.
- **I-10 Callback hardening.** Options: `?session=&did=` in the custom-scheme
  redirect (ASWebAuthenticationSession hands it only to the app); a one-time
  `code` exchanged at `POST /oauth/native/exchange`. **Default: `?session=`
  for v1; the exchange is a later backend change.** Either way C-15's rule
  holds and is not an option (2026-10-31, after the web's sign-in nonce): only
  the URL returned by the `ASWebAuthenticationSession` that
  `AuthSession.login` started completes a sign-in, once and only while that
  call is waiting; a `to.atpota.tracker://oauth/callback` URL that arrives
  through `onOpenURL`, a universal link, a widget, a notification or a
  Shortcut is dropped unread, and `RouteParser` discards that path before any
  other parsing (23 §6.9). **Open, added 2026-10-31: a nonce on the native
  redirect** (03 §2.5 "Optional hardening"). `login` would send
  `redirect_uri=to.atpota.tracker://oauth/callback?signin=<the attempt's 32
  hex>`, `isAllowedNativeRedirect` would admit a query that is exactly
  `?signin=<32 lowercase hex>` and nothing else (03 §5.15's `?x=1` row stays
  false), and `completeSignIn` would require that `signin` back. It closes
  the one case the web's nonce covers and the auth session alone does not: a
  page inside the sheet redirecting to the callback itself. **Default: v1
  ships without it (no backend change beyond S0.5); 03 recommends it, so ask
  the owner.** Still open on 2026-11-01. Since this branch the callback keeps
  the return address's query on every redirect, error and spaces-fallback
  retry included (03 §2.4.2), so the nonce would come back on a failed
  native sign-in too, as the web's does; the backend change is still only
  `isAllowedNativeRedirect` admitting that one param. Touches 03, 11.
- **I-11 Custom AppView and PLC overrides in iOS Settings.** Options: expose;
  keep them KV-only. **Default: not exposed (keys honoured for debugging).**
  Touches 03, 13.

**Supporters** (raised by 24, after I-6's decision)

- **I-47 Plan B if App Review rejects the badge-only subscription under
  3.1.2(a).** Options: a non-renewing `Supporter for a year`
  (`to.atpota.tracker.supporter.oneyear`, the badge for 365 days, stacking);
  consumable tips with no badge; argue the case with App Review only.
  **Default: submit the auto-renewable pair; keep the non-renewing product
  configured but unsubmitted, and switch to it if rejected (24 §3.4).**
  Touches 24.
- **I-48 Terms of use and Privacy policy.** Options: Apple's standard EULA
  and a privacy policy page on the web app's origin; the owner's own terms.
  One policy at one URL also carries 25 §10.5's Apple Health section and 24
  §9.5's supporter lines. **Default: Apple's standard EULA
  (`TRACKER_TERMS_URL`'s default); a privacy policy page the owner
  publishes, at `{TRACKER_WEB_APP_URL}/privacy` once it exists; the Release
  build fails until `TRACKER_PRIVACY_POLICY_URL` is set (§1.3 edit 8).**
  Touches 24, 25.
- **I-49 A US-only Patreon or web link.** 3.1.1(a) and 3.1.3 allow outside
  purchase links on the US storefront without an entitlement; the commission
  on them is unclear **[unverified]**. **Default: no link anywhere in v1
  (C-91).** Touches 24.

**Apple Health**

- **I-12 Publishing Health-derived values. DECIDED 2026-10-20 (owner): a
  clear opt-in flow, so people understand what is happening
  (`25-health-opt-in.md`).** Figures from Apple Health stay on the device by
  default. A tracker's figures are copied into the account only after the
  per-tracker, per-device confirmation (25 §4.4), kept as a receipt and
  enforced by `HealthGate` before every publish (C-84); copied entries are
  written Off your profile; copying earlier days is opt-in. Sensitive types
  (25 §2.3) are read-only, never copied and never saved, and their link stays
  on the device (C-83). Stopping keeps data unless the person deletes it,
  with counts. The Apple Health screen lists every link and points to
  Settings for the permission. `FeatureFlags.healthCopying` is the App Review
  fallback. The label declares Health and Fitness (25 §10.4, C-80). This
  replaces the old default (20 §8.2's sentence, sensitive types into a
  personal space, "not collected" until a tracker publishes). Two
  confirmations wait on the owner, each with a default: the privacy label
  also declares User ID, Name, Photos or Videos and Other User Content from
  the first release (**default: declare them**, ideally confirmed with
  counsel); and if App Review objects to copying under the third-party rule,
  ship with `FeatureFlags.healthCopying = false` (**default: submit with
  copying on and 25 §10.3's notes**). Follow-ups: I-42 to I-46. Touches 01,
  02, 05, 06, 10, 11, 12, 13, 20, 21, 25.
- **I-13 Where the Health link lives.** Options: the off-lexicon `health` key
  on the tracker record (reveals "fed from Apple Health"; the web would need a
  change to show the tracker read-only); a new optional `#healthLink` lexicon
  def; device-local only (the web keeps manual logging open). **Default: the
  off-lexicon `health` key (C-8) for everyday types (+ `publishFrom`),
  config only, no lexicon edit yet; device-local only for sensitive types
  (25 §9.3); the web change to honour it is a follow-up.** Touches 01, 02,
  05, 12, 20, 25.
- **I-14 An optional `updatedAt` on entries.** Options: add it (deterministic
  Health sync versions across devices); keep wall-clock versions (clock-skew
  risk). **Default: no lexicon change; wall-clock versions plus the
  device-local content-hash map.** Touches 01, 20.
- **I-15 A sample deleted in Apple Health for a `write` mirror.** Options: keep
  the tracker entry (tombstone the sample); delete the entry too. **Default:
  keep the entry.** 25 §4.3 keeps the same rule when a link stops: copied
  entries and saved samples stay unless the person picks *Delete them* or
  ticks *Also remove*. Touches 20, 25.
- **I-16 Health-read trackers in check-ins, and the type mapping.** Options:
  never asked (like connected trackers) or asked; the 20 §9 mapping table as
  proposed or trimmed. **Default: never asked (`logsItself`); 20 §9 table as
  proposed, without the R-only Apple-computed ring metrics for writing, and
  with the sensitive rows direction R only (C-94).** 11 §14's `From Health`
  check-in pick is dropped (25 §7). Touches 11, 12, 20.
- **I-42 Which Apple Health types are sensitive** (read-only, figures never
  leave the device, never copied or saved). Options: 25 §2.3's tiers
  (reproductive health, state of mind, heart and blood-pressure readings,
  alcohol, and anything not on the everyday list); only I-12's and 20 §8's
  lists (reproductive health, medications, sexual activity, state of mind,
  assessments); move heart, blood pressure or alcohol to everyday; or let
  sensitive figures be copied into a personal space only (I-12's earlier
  default, where Spaces work, with `notEncrypted` beside it). **Default: 25
  §2.3, device only, no space.** Touches 20, 25.
- **I-43 XP for copied Health figures.** Copied entries are `auto` entries,
  which score XP like connection entries in `utils/leveling.js` and
  `trackerapp_levels`; device-only figures score nothing. Options: keep
  parity; exclude Health-derived entries in both (a SQL and JS change).
  **Default: keep parity, and never mention XP, levels or badges where
  consent is asked.** Touches 04, 25.
- **I-44 Copied figures always Off your profile.** Options: write copied
  entries `unlisted` whatever the tracker's visibility; follow the tracker's
  visibility. **Default: always `unlisted`** (a Public Health tracker's
  profile tile then shows no figures). Touches 20, 25.
- **I-45 Saving state of mind to Apple Health.** Options: never in v1; allow
  a mood rating logged here to be saved as `HKStateOfMind`, knowing the
  rating is first a record in the account. **Default: never in v1.**
  Touches 20, 25.
- **I-46 A sensitive tracker's public shape.** Its link and figures stay on
  the device, but its record (name, unit, choice words, columns) is public
  data unless it is in a space, and 20 §9's shapes can name what it is.
  Options: 25 §3.2's default (no seeded name, one note, starts Off your
  profile); offer sensitive presets only as A private space where Spaces
  work; generic shapes (no words or columns in the record, the device
  supplying them). **Default: 25 §3.2's.** Touches 12, 20, 25.

**Apple Intelligence**

- **I-17 Which Foundation Models features ship in v1, and where.** Candidates:
  Log in words (Home row, Trackers search, inside the check-in), New tracker
  idea shaping, a suggested check-in question, challenge and group name
  suggestions, a week summary on a tracker's page, alt text. Languages:
  English prompts only, features shown only where `supportsLocale` is true.
  **Default: ship none that needs an artboard (Log in words waits for one);
  ship only opt-in suggestions the person taps (idea shaping in New tracker
  and first run, the check-in question suggestion), English only, hidden when
  the model is unavailable; never auto-write a record.** Touches 11, 12, 13, 22.
- **I-18 The AI disclosure line.** Options: exact words; once per surface or
  once per session. **Default: once per surface, words per 22 §14, pending
  approval.** Touches 22.
- **I-19 Private Cloud Compute and Image Playground.** **Default: neither in v1
  (both need a network and send content off the device; Image Playground runs
  on PCC in iOS 27).** Touches 22, 13.
- **I-20 Weekly reflection "Keep as a note", and journal tags.** Options: device
  only; keep as a public (or space) list entry; tags wanted or not. **Default:
  reflection is device-only; no journal tags.** Touches 22, 12.

**App Intents and Siri**

- **I-21 Space trackers in Siri and Spotlight.** Options: index and expose them
  like any tracker; keep them out (`hideInSpotlight`, excluded from suggested
  entities). **Default: expose (voice logging works); copy never says
  encrypted.** Touches 21, 06.
- **I-22 Widget and Live Activity content for space trackers.** Options: show
  like any tracker; show a neutral label; omit. **Default: follows I-21 (shown
  like any tracker; the lock screen is the owner's device).** Touches 21, 11, 13.
- **I-23 List trackers as `.notes` schema entities.** **Default: no; App
  Shortcut only.** Touches 21.
- **I-24 The public-record sentence for voice.** Options: once in each
  Shortcuts action description; also spoken. **Default: once in the action
  description, never spoken.** Touches 21.

**Native look and layout**

- **I-25 Tab bar and Liquid Glass.** Options: the native iOS 26/27 glass tab
  bar, toolbars and partial-detent sheets with flat Concept D content; redraw
  the 60×30 pill and force a flat look. **Default: native chrome, flat
  content.** Touches 10, 11, 23.
- **I-26 iPad portrait as the sidebar layout.** Options: regular width =
  sidebar (overrides spec §4's 1000px); width-based. **Default: regular width =
  sidebar.** Touches 10, 11, 12, 13.
- **I-27 Icons.** Options: custom tracker glyphs (template assets from
  `icons.jsx`) + SF Symbols for UI glyphs; all custom. **Default: the
  former.** Touches 10.
- **I-28 Number display.** Options: the web's mix exactly (locale grouping
  through `formatNum`, fixed "." from `toFixed` paths); locale decimals
  everywhere. Plus the `fmtShort` bug in "." grouping locales (de-DE: 1000 →
  "1"). **Default: the web's mix, typed input accepts "," and "."; fix the
  `fmtShort` strip to act only after the locale's decimal separator (record
  the deviation and port the fix to the web).** Touches 04, 05, 10.
- **I-29 Dates, times and English-only words.** Options: web parity (device
  locale where the JS passes `undefined`; English-only tables and hard-coded
  24-hour English on cards stay); localize clock times on cards and
  notifications (13 Q4); pin en-GB ordering for artboard parity. **Default: web
  parity; copy stays English; tests pin locales.** Touches 04, 05, 06, 11, 12, 13.
- **I-30 Accessibility gaps carried from the web.** Segmented's selected
  segment at 1.13–1.29:1; Ledger row-name targets at 37pt; Dynamic Type caps on
  the 96/84/76pt display numbers. Options: add a 2pt ink ring or underline /
  accept; 44pt rows / accept; caps at `.xxxLarge` with scale-down / uncapped.
  **Default: add the 2pt ink underline on the selected segment; 44pt Ledger
  rows; keep the caps.** Recorded 2026-10-31: the web's owner ruled that its
  ledger row names stay 37px (spec.md §10 item 12, 2026-10-20) because the web
  ledger is a desktop list read with a pointer; iOS keeps 44pt rows because
  its ledger is touched, on iPad as on iPhone, so this is not a parity gap.
  The selected-segment and current-pill contrast is still open on the web
  (spec.md §10 item 20). **Still an open owner question (2026-11-01):** 10
  §12 item 3 says iOS follows the web's 37pt ledger links "for parity" while
  this default keeps 44pt rows (11 follows the default), and 10 §9.9 writes
  the 44pt pitch as 32pt cells plus 12pt between rows, a geometry the owner
  hasn't seen. Until the owner answers, this file's default binds (44pt; 10
  §12 item 3 is overridden), and the answer changes 10 or 11, not both.
  Touches 10, 11.
- **I-31 Keyboard-shortcuts row on iPhone.** Options: hidden unless a hardware
  keyboard is attached; always shown. **Default: hidden on iPhone without a
  hardware keyboard; always shown on iPad.** Touches 11, 13.

**Copy and behaviour carried from the build**

- **I-32 Artboard vs build copy** (D6 "Log a run" vs "Log {name}", "7 runs" vs
  "7 days", Arrange on the default board, D10's "Leave both off…" line).
  **Default: the build's words.** The first is decided on the web (owner,
  2026-10-20, spec.md's `Button` entry): a tracker's main action reads "Log"
  and its name as typed ("Log Run"), recorded 2026-10-31. Touches 12.
- **I-33 Straight vs curly apostrophes** in a few build strings. **Default: as
  the web ships them (tests compare text); normalise both apps together.**
  Touches 10, 11, 12, 13.
- **I-34 Proposed copy for p618 fixes** (leaderboard failure state, older-page
  error, the unknown-joiners end-date hint, worn-badge and referral privacy
  sentences, the per-mode "Use it for all" toasts, the Achievements XP note,
  the "also counts for another challenge" leave wording, "This profile isn’t
  available"). **Default (changed 2026-10-31): the words the web shipped for
  each fix (P6.18, #158), which the screen specs quote from `origin/main`;**
  for example the leaderboard's "The social feed didn’t answer just now. Your
  own level is below.", `utils/challengeEdit.js`'s `LOCK.unknown` "Fixed
  until who has joined can be read.", `utils/youSettings.js#engagementAppliedWords`
  and `#xpDifferenceWords`, and `leaveModel`'s words. Was: ship the proposed
  words. Touches 11, 12, 13.
- **I-35 Profile field vocabulary. Settled by the web (P6.18), followed
  2026-10-31.** Edit profile and first run's profile step both say picture
  (never photo) and "About you", and both offer "Choose a picture" and
  "Choose another picture" (Edit profile also labels the field "Picture" and
  has "Remove picture", "Keep the picture" and "Your Bluesky picture shows
  instead."; first run's step has a plain "Remove"). Was:
  keep each screen's web words (then Photo/Bio and picture/About you).
  Touches 11, 13.
- **I-36 First-run "How your data works" disclosure and the DataLevels space
  card. Settled by the web (P6.18), followed 2026-10-31.** First run's setup
  step has no disclosure (its one sentence under the visibility picks says the
  same); `DataLevels` is the landing's alone and always draws all three
  cards, the space card reading "Only the people in it can ask for it. Spaces
  are new, so you may not be able to make one yet." then
  `SpaceCopy.notEncrypted`, because the landing can't know whether a
  visitor's account gets spaces (`src/screens/landing/DataLevels.jsx`). Was:
  keep the disclosure; hide the space card when `SpaceStore.supported` is
  false. Touches 11.
- **I-37 The sum-goal rule. DECIDED on the web (owner, 2026-10-20, spec.md
  §5 and "Amounts outside a check-in"); the default already matched, recorded
  2026-10-31.** The check-in amount card always writes the day's total;
  outside a check-in (the log sheet, a tracker's page and its quick picks) an
  amount adds to the day for a sum goal. **Keep both behaviours behind one
  TrackerKit function, as the web does.** Touches 04, 11.
- **I-38 Friends strip vs Groups at a day's edge.** Options: port faithfully;
  build the strip's lifecycle from `phaseOf`/`whenWords`. **Default: port
  faithfully.** Touches 06, 13.
- **I-39 Agent instructions (SKILL.md export) in iOS v1.** **Default (changed
  2026-10-31 to follow the web, which built it in P6.18): an Agent access row
  in Settings (the Settings page only, not You) opening a sheet that copies
  the instructions or saves them as `SKILL.md` (on iOS through the system's
  share or save sheet), naming the handle, DID, host and the trackers logged
  by hand (`loggableTrackers`: number, time, list and dataset; never archived,
  connected or in a space, and the sheet says how many were left out for
  being in a space).** Web sources: `src/screens/settings/AgentSheet.jsx`,
  `utils/agentInstructions.js`, `utils/youSettings.js`
  (`AGENT_ACCESS_WORDS`, `agentTrackersWords`, `agentSpaceWords`). Was: not
  in v1 (no web screen used it). Touches 05, 13.

**Lexicon and web-parity fixes (both apps, or keep)**

- **I-40 Lexicon amendments.** (a) Declare `#share` (with `trigger`) on the
  number, list and dataset lexicons, which the web already writes. (b) Game
  challenges: `isChallengeEligible(game)` is true but the challenge lexicons
  cannot carry a game. **Default: mirror the web, no lexicon edits; games stay
  out of new challenges.** Touches 01, 06, 12.
- **I-41 Parity quirks to fix in both apps or keep.** (a) The occurrence merge
  caps `entries` at 64 while the lexicon and store allow 128 (silent loss on a
  merged write). (b) `joinChallengeByClone` writes `done: false` on linked
  template milestones. (c) The descriptor folder's 3000-unit description cut
  exceeds the lexicon's 2000 bytes / 1000 graphemes. (d)
  `firstRun.checkinWrites` pushes `added: 0`. (e) Any composer post naming a
  tracker marks it shared, silencing its first-run preview. (f) The log
  sheet's session edit toasts "Saved the session" without checking the write.
  (g) The JS quirks of 06 Q9 (`dayAfter('2026-13-01')`, "a day", "of 1 steps",
  `asc` boards' 0 bars). **Default: keep parity for all, except (a), which the
  port fixes by capping `entries` at 128 in the merge (data loss), recorded as
  a deviation for the web to adopt.** Touches 01, 02, 04, 05, 06, 11.

**Copy waiting for sign-off (added 2026-11-01)**

- **I-50 The group and space copy this branch's web added.** The specs quote
  the web's new lines as its source has them: `SPACE_COPY`'s six new leads
  (`ownGroupLead`, `hostedLead`, `hostedLookUp`, `hostedOpen`, `inviteSend`,
  `openUnknown`, 01 §3.15), the held-change sync lines
  (`syncStore#heldWords`, 02 §1.17), the closed-group toasts (`closedWords`)
  and the leak toasts worded by place (`leakWords`, 02 §1.1, §2.21), and the
  group, partial-read and lock words of `utils/spacesView.js` and
  `utils/groups.js` (06) that the screens draw (11 to 13), among them the
  one family that says why a new tracker can't go in an Open Social group
  (`newTrackerGroupWords`, 06 §2.8: the store's toast and the join sheet's
  line, `This group is open to anyone, so a new tracker can’t go in it.`,
  and Duplicate's copy form, `Its group is open to anyone, so a copy can’t
  go in it.`, with its four reasons where groups don't work here or the
  sign-in doesn't cover them; final sweep S3 and S7). The web lists the
  lines its builders flagged under "Copy waiting for sign-off" in
  `docs/design/plan.md`; none is agreed yet. One line is the port's own: the
  outbox's not-durable toast, "[App name] can’t keep changes on this device
  right now. Keep it open until they’ve synced." (02 §3.5, §6 Q10), since the
  web's "This browser won’t let the app keep changes offline. Keep it open
  until they’ve synced." names a browser. **Default: the web's words, and
  the proposed iOS line; a line the owner changes on the web changes here
  too (D-25).** Touches 01, 02, 06, 11, 12, 13.

---

## Review notes

Critic pass of 2026-10-20: 42 findings, each checked against the owning
specs (and, where a finding rested on compiler behaviour, against Swift 6.4.1
here). **Rejected: none.** Four were duplicates and were merged (route
payload `Codable` ×2, privacy manifest ×2, `LexiconFixtureTests` path ×2,
`SharedContainer.url`/`.defaults` ×2). Applied with a correction, one line
each:

- `WidgetSnapshotReader` is a plain reader, not a `TrackerIntentService`: the widget-process service is `InboxIntentService` in TrackerIntents, because TrackerKit can neither write `SharedClockMirror` nor use `NSFileCoordinator`.
- The next check-in in `WidgetSnapshot` is a new `NextCheckinSnapshot` (owner 11); the finding's `NextCheckinSummary` is declared nowhere.
- `InboxRequest.Kind` leaves out `answerOccurrence`: it is not a `TrackerIntentService` method, and the only check-in intent (`StartCheckinIntent`) runs in the foreground.
- The replay time parameter also goes on `addListEntry(…, at:)`, since a late replay would misdate a note's `createdAt` the same way.
- `StoreFailure` maps to 02's `deleteTracker(_:) async`, which returns nothing, not to `OkResult.refusal`.
- `OpenHomeIntent` is dropped (launching the app opens Home), and `LogTrackerIntent` is dropped rather than mapped to `OpenTrackerIntent` + `.log`, because the `.system.open` schema intent opens the entity and should not grow a mode.
- `NewChallengeHint` and `GroupHandoff` take 13's shapes (`group`, `invitees: [PersonRef]`; `add: [PersonRef]`, `name`), and `CarriedUndo` takes 11 §4.7's (`plan`, `text`, `name`, `reopen`); the finding's `invite: [Mention]`, `uri` and `reading` do not match the specs.
- `SignOutCoordinator` is implemented by TrackerKit `StoreSignOut`, not `AppContainer`: `AuthSession.init` takes the coordinator, so it must exist before the container does.
- The device-local Health switch is `health.syncHere` (the set of tracker URIs synced here), not `health-sync-enabled`: 20's setting is per link, and 20's keys use the `health.` prefix.
- `PreviewHealthSource` sits beside `PreviewStoreServices` in TrackerKit `Store/Preview/` (DEBUG), not in `App/Preview/`, so the Linux tests can use it too.
- Tokens are generated (`ios/Tools/export-tokens.mjs`) rather than hand-ported once, matching 10's "Generated from tokens.css".
- The witness-isolation rule (§6.1) did not reproduce with default flags. It reproduces only when the protocol's module uses `NonisolatedNonsendingByDefault`, as §1.2 does, so the rule records that cause.
- 11 Q1 (which device reminds) is ruled as C-75, not as an open I-item: A5 plus the web's already device-local switch decide it.

**Owner decisions of 2026-10-20 (I-6, I-12), reconciled the same day.** The
writers and verifiers of 24 and 25 proposed edits to this file; each was
checked against the final text of 24 and 25 before it went in. Applied with
a correction, or rejected, one line each:

- Numbering follows the verifiers, not the first drafts: 25 holds I-42 to I-46 and C-83 to C-88; 24 holds I-47 to I-49, C-89 to C-92 and pitfalls 41 and 42 (24's first draft had I-46 to I-48). Neither spec needed renumbering.
- Rejected: 24's first-draft privacy row "plus Health & Fitness once a tracker may publish Health values (I-12)", which contradicts 25 §10.4; §2 and C-80 declare Health and Fitness from the first release.
- Rejected: rewriting README's F7.3 wholesale (24's first draft); 24's and 25's amendments of it are combined.
- `SupportModelTests` is a new suite: §4.6 listed none for 13's `SupportModel`.
- C-93 to C-95 are added here, not proposed as numbered rows by either spec: 24 §11.3 and 25 §11.2–§11.5 list edits to 03, 10, 11, 12, 13 and 20 that are not made in those files, so this file rules them (its precedence line) and builders of those items read the override here.
- 25's two unnumbered owner questions (the privacy label now, the App Review fallback) sit inside I-12 with their defaults, since 24 took the next numbers.
- §1.3 edit 10 is applied in N6.5, with the file it names: Xcode makes `Tracker.storekit` (24 §9.6), so S0.2's scaffold can't contain it.
- C-47's Health stop runs through a sink the app sets, as reminders do: 25 says StoreSignOut "calls the app's Health stop", and TrackerKit can't import HealthKit.
- `HealthOverlay.replace` takes `knownFrom: String?` (the per-tracker value of 25's `knownFrom` map); 25 names the label, not the type.
- §6.3's import rule for StoreKit and HealthKitUI is derived from 24 §7 ("the one StoreKit owner"), 24 §8.2 (`manageSubscriptionsSheet` on the sheet), pitfall 41 and 25 §9.7.
- The earlier note above naming `health.syncHere` as a `UserDefaults` key is superseded by C-88; 25 moved it into `health-device.json` because `UserDefaults` is backed up.
- §1.1's "`scripts/` is not changed by the port" now says Swift port: S0.7 is a web change and adds a `sources` case to `scripts/check-referrals.mjs` (24 §5.9).

**Refresh against the web at `origin/main` (2026-10-31).** These conventions
were written from the web at 80b1978 (2026-10-19); the web is now at efc5032
(71 commits: P6.18's states, P6.19's public pages and sign-in nonce, P7.1 to
P7.5). No lexicon or SQL changed. Each item was checked against the source on
`origin/main`, one line each:

- §8 I-1, I-3 and I-4 state the web's decisions D-8, D-22 and D-23 (owner,
  2026-10-20). I-3 changes the default from "sign in first" to the web's
  read-only public pages; I-1 quotes the new `SPACE_COPY.notEncrypted`.
- §8 I-2, I-34, I-35, I-36 and I-39 now default to what the web built (one
  name constant, `AppWords`, while the bundle display name stays "Tracker" for
  Siri; the shipped p618 words; picture, never photo, and "About you"; no first-run
  disclosure and an always-drawn space card; Agent access in Settings). I-32
  and I-37 record the web owner's rulings; I-30 records why iOS keeps 44pt
  ledger rows; I-7's options add `/challenge/*` and `/activity/*`; I-10 points
  at C-15.
- §7 C-15 and C-41: a sign-in completes only from the app's own
  `ASWebAuthenticationSession` answer, once; any other callback-shaped URL is
  dropped and the trip's params never reach the router. This is the native
  form of the web's `?signin=` nonce (2614341), a security fix.
- §3.12 `ToastCenter` gains `actionTTL`, `hold` and `isShowing` (the web's
  `ACTION_TTL`, `holdToast`, `toastShowing`); §3.14 names `publicPageOf` and
  `signedOutView`.
- §4.1 and §4.6 add `Model/AppWords.swift` and `AppWordsTests` (01 §3.16,
  §4.17); §4.7 says the S0.5 and S0.7 web-side patches must be re-derived
  from `origin/main` (`withError` in `callback.js`, the changed
  `SettingsRows.jsx`, `docs/SUPPORTERS.md` and `data-map.md`).
- C-32 and C-75 are unchanged: the web now does what they rule (`soloFigure`
  and `deriveStats` take the moment; `remindsHere` needs the switch and the
  permission), so they are no longer deviations.
- Cross-file pass (same day), from the other specs' editors, each checked
  against `origin/main` and both files: C-15 names 03 §3.4's internal
  `beginSignIn`, `abandonSignIn` and `completeSignIn(callbackURL:attempt:)`,
  whose only caller is `AuthSession.login(_:returnTo:)`, and says
  `RouteParser` discards the `oauth/callback` path before any other parsing
  (23 §6.9); C-41's `onOpenURL` drops such a URL before the `?ref=` capture;
  I-10 restates the rule and adds the owner question of a nonce on the
  native redirect (default: not in v1); the §3.6 `BFFClient` sketch follows.
  I-3's "Touches 02" names 02 §0 point 10, §1.3 and §3.9. §4.1 adds
  `Store/LoadErrorCards.swift` (the web's `loadErrorStore`) and §6.1 lists
  it as main-actor; §4.1 adds `Util/Trackers/OwnRecords.swift` and names
  `MissingState`, `RemoteReadFailure` and `LoadNotice` in `TrackerPage.swift`;
  §3.10 drops `JSLocaleNumber.enGB` (06 removed it); §4.3 adds
  `BootPlaces`, `PublicShell`, `PublicBar` and `LoadRetry` (11), 12 §7.10's
  four `Shared/` files, and `SampleTile.swift` in place of
  `SampleMoodCard.swift`; §4.7 says 03's `callback.js` patch and §5.15
  vectors are now rebased on `withError`, and its docs row notes that
  `origin/main`'s `docs/SUPPORTERS.md` already promises the badge only (24
  §11.3). That pass found §3.12's `ToastCenter` already carrying
  `actionTTL`, `hold` and `isShowing` from the first pass, and left it.
- Verification pass (same day): every changed hunk of this file, README.md
  and 01 re-read against `origin/main` (`git show`) and against the other
  specs as they now stand. Confirmed verbatim or as the JS does it:
  `SPACE_COPY.notEncrypted` (U+2019 once, no dash), `app.js`'s four
  constants, `callback.js#withError` (`URL.searchParams.set`, so
  `https://app.example/?error=Denied`), `CALLBACK_PARAMS`,
  `claimPendingSignIn`, `returnPathFor`'s `TRIP_PARAMS` and `/s`'s strip,
  `toastStore.js` (`ACTION_TTL` 8000, `holdToast`, `toastShowing`),
  `gate.js#signedOutView`, `nav.js#publicPageOf` and `usePublicBack`, the
  store's `noAccount()` guards, `overlays.js` closing the three overlays
  signed out, `canEngage` with no viewer, decisions.md D-8, D-22 (its note)
  and D-23, spec.md §10 items 7, 12, 20 and 24, the `Button` entry and
  "Amounts outside a check-in", plan.md "Next session" items 2 and 3, the
  quoted p618 words (`Leaderboard.jsx`, `LOCK.unknown`,
  `engagementAppliedWords`, `xpDifferenceWords`, `leaveModel`),
  `loggableTrackers` and `AGENT_ACCESS_WORDS`, `DataLevels.jsx` and the
  first-run disclosure's removal, `readings.js#soloFigure`,
  `leveling.js#deriveStats`, `homeModel.js#remindsHere`, `referralService.js`'s
  retired rungs, the 84-line `SettingsRows.jsx` change and `config.js`'s
  comment-only change. Corrected: I-35 said both screens label a field
  "Picture" (only Edit profile does; first run says "Choose a picture" and a
  plain "Remove"), so it now says what each shows; I-2 said every link card
  reads `AppWords.tagline` (a board's card keeps `shareBoard.js`'s older
  tagline, 06 §2.18), so it names the exception; §8's preamble dated the
  web decisions after "these specs were written" (they came the day after
  80b1978, the web the specs were written from), so it says that; §3.12's
  note now holds a toast for an iPad pointer too, as 10 §9.7 does; §3.14's
  `RouteParser` sketch adds `flowOf` and C-15's strip and discard, and its
  `GatePhase` line adds `flowBootShape` and `bootChrome`, as 11 §2.1 and
  §16 list them; §4.1 calls `LoadNotice` a struct (05 §2.5.8), not an enum;
  §4.3 adds the app files 12 and 13 proposed in this refresh and asked 00 to
  own: 12 §7.1's `TrackerSkeleton.swift`, and 13 §1.1's
  `FeedSkeleton`, `ReadFailedLine`, `ShowOlder`, `UnresolvedLinkView`,
  `Unliked` (Friends), `ChallengeLine`, `OwnUnknownView` (Groups),
  `LoadFailedCard`, `YouFollowsViewModel` (You; 13's `YouFollowsModel`,
  renamed by §5's `…Model` row), `AgentAccessSheet`, `NotLoadedNote`
  (Settings). No spaces-layer text was changed by any pass.
- Left for the spaces pass (unchanged on purpose): §3.3 `RepoRecord.space`,
  §3.7's space calls, the space files of §4.1, §5's space renames, C-28,
  C-36, C-61 and the space owner questions (I-21, I-22, I-42's space option,
  I-46).

**Pass 2 against this branch (2026-11-01): spaces, groups and the rest.** The
web moved to the October 29 2026 spaces alpha and Open Social groups (D-24),
and D-25 has a web change update the iOS spec that describes it. Each item was
checked against this branch's code (HEAD `cd47124`), one line each:

- §0 and the intro: pass 2 noted; C-96 makes the alpha and the groups as built
  the binding shape wherever a spec still carries `simplespace`, policy
  triples, the DPoP-bound space credential or two space types.
- §3.5 `XRPCError` gains `refused`, `bodyless` and `.timeout` (03 §2.3: a
  refusal is thrown at status 200; every call through the backend has one
  deadline over the body; a failure the platform answered has no JSON of the
  backend's own). The store's `retryable` reads `code` too, as the JS does.
- §3.6 `RepoAgent.procedure` takes a `timeout` (`clearRecords` waits 120 s),
  the typed extensions are repo, space, memberspace and bsky, and `BFFClient`
  gains `readSpace(…, record:)`, `groupHost`, `restoreEarly` and the
  capability and error-description members (03 §3.4).
- §3.7 `SpaceBundle` gains `failedWhy`, `failedCode` and `truncated`;
  `StoreServices.listForeignRecords` takes `stopBefore` and answers a
  `ForeignRecordsPage` with `oldest` (the store's forward connection sync).
- §3.16 names `BFFCapabilities`, the `/spaces/read` answer types and the
  space service's types; `StoreSignOut` gains the early sign-in's two members
  (C-47 amended).
- §4.1 `Model/Spaces.swift` and `Util/SpaceURI.swift` list the web's names
  (three types, policies, refusal and closed codes, `SpaceCopy`'s eight
  lines; `groupKindOf`, `hostedSpaceUri`, `recordKeyToDid`); `AppAccess` and
  `policyLabel` are gone.
- §4.3: pass 1's eleven app-target files (Friends `FeedSkeleton`,
  `ReadFailedLine`, `ShowOlder`, `UnresolvedLinkView`, `Unliked`; Groups
  `ChallengeLine`, `OwnUnknownView`; You `LoadFailedCard`,
  `YouFollowsViewModel`; Settings `AgentAccessSheet`, `NotLoadedNote`) were
  already listed by the 2026-10-31 cross-file pass and stay as they are. New
  for spaces: `Shared/SpaceLinkConfirmView.swift` (13), `Shared/HeldLines.swift`
  (12), `Tracker/OwnSpaceRecordView.swift` (12), `Groups/HeardFromView.swift`
  (13), each mapped to its web file.
- §4.7: S0.5's backend patch is one line in `login.js` and one in
  `callback.js` (this branch's rewrite already reads the app state on an
  error), `lib/oauth-client.js` needs no change; StoreKit's migration is
  `sql/026_supporters_apple.sql`, since `sql/025_review_fixes.sql` exists and
  goes in first.
- §5: ShareBoard's parameter is `dashboard: DashboardRef?`, the web's name,
  which 06 and 12 already use (the row said `board:`). `JSLocaleNumber.plain`
  stays mapped to `JSFormat.formatNum`, the web's `formatNum`; 06 must drop
  `plain`. New rows for the spaces renames (`isPrivate`/`isOpen`, `writers`,
  the probe reasons, the alpha's calls, the removed `AppAccess`).
- §6.1 lists `SpaceReadNotes` and `ParticipantReadShare` as actors.
- C-15 strips `error_description` too (the web's `CALLBACK_EXTRA_PARAMS`).
- §8: I-10 (the nonce on the native redirect) and I-30 (44pt ledger rows vs
  the web's 37pt) stay open owner questions; I-30 now says 10 §12 item 3 is
  overridden by the default until the owner answers. I-21, I-22, I-42's space
  option and I-46 stand as written: their questions don't depend on the
  alpha's shape.
- Not settled here, left to the specs that own them (§4): the wave 6b items
  still in flight when this was written (wave6b E1 to E10), described in 03
  as the code stood.

**Final cross-check of 00 to 03 (2026-11-01).** Against this branch's code
(`ce418d1` and the last code round's working tree), with the five writers'
cross-file asks applied where they name 00:

- §3.3 `RepoRecord` gains `held` (01 §1.4's code; encoded only when set,
  never inside `value`, never sent).
- §3.7 `StoreServices` gains the head gate's `repoPds(did:)` (throws when
  `describeRepo` fails, so the next load asks again; nil when the DID
  document names no http(s) PDS) and `latestCommitRev(pds:did:)`, both as
  02 §2.5 and 03 §3.8 now say them.
- §3.14 `FlowRoute.newTracker`'s `startIn` is `NewTrackerStart?`
  (`.personal`, the web's `?in=personal`): 01's `TrackerDestination` left with
  the alpha, so the old payload type no longer existed.
- §3.16 `StoreRefusal` gains `closedGroup(code)` and `dayNotLoaded`, and
  `leak` carries the place (`LeakPlace`: the JS `privatePlace`), with
  `LeakRefusal`'s `checkin` and `drained`; new rows for 02's
  `SpaceStoreServices`, `GroupRow` and `HostedPart`, 03's space value types,
  and `TrackerSnapshot`'s `groupOpen` and `closedLine` (21).
- §4.1: `Model/Spaces.swift` and `Util/SpaceURI.swift` now list 01 §4.10's
  names (they listed free constants 01 doesn't declare); the store's new
  pure files (`HeldMarks`, `SnapshotTrim`, `TimerPlan`) and `+Spaces`;
  `StoreTypes` gains `ConnectionNote` and `ClockRef`; `LeakRule` owns
  `spaceUrisIn` and the words by place; `Outbox.add` never throws; 04's
  `LevelingCache` family, 05's `PreviewReadings`, `ImageBytes` and
  `ConnectionNoteWords`, 06's `GroupRowView`, 24's `SupportStatusRead`;
  `RecordBuilders` owns `entryTrackerUri` and `entryForStore`.
- §4.3 adds 10's `BackWithSyncRow`; §4.6 the store's `HeldMarksTests`,
  `SnapshotTrimTests`, `TimerPlanTests` and `StoreHardeningTests`.
- §4.7: 026's row says what it does now (the active-only view, the private
  checkouts table) and drops "24 still writes 025"; the Stripe rows add
  `create-checkout-session.js` and `check-stripe.mjs`, the docs row
  `docs/SETUP.md`; the deploy-order reason is 24 §5.11's (this branch's
  webhook already answers 500 on a failed write).
- §5: 05's `SupportOffer` → `SupportOfferState` (24 owns `SupportOffer`);
  02's local space names → 03's; the `open` → `isOpen` row names 06's
  signatures; 03's free `entryForStore` → `RecordBuilders`.
- §6.1 `LevelingCache` is `@MainActor` (§6.2: every public type is
  `Sendable`). C-16, C-28, C-43, C-44 and C-47 amended as dated in each.
- §8 gains I-50 (the group and space copy waiting for sign-off, and the one
  iOS-only toast); I-10 and I-30 stay open.
- The table cells that held a dash read "not set", "none" or nothing; no
  line of this file has an em dash.

**Final sweep (2026-11-01).** Against the final code sweep's working tree over `a1a2ca3` (S1 to S8, uncommitted when read on 2026-11-01; its line numbers are cited as that tree has them):

- §5 gains the JS-to-Swift rows for `placesWords`, `newTrackerGroupCode`,
  `newTrackerGroupWords`, `copyLockOf`, `joinCopyLockOf`,
  `challengesGroupsWait`, `OPEN_GROUP_COPY`, `groupOfferWhy`,
  `duplicateLockOf`, `ownRecordsState`'s `spaces` and the group-kind
  parameters; §4.1's `OwnRecords.state` row takes `spaces:`.
- §8 I-50 names the new-tracker refusal family (S3, S7) among the copy
  waiting for sign-off.
- The cross-file items the last checkers left are applied in their own
  files: 06 declares the new group words, 04's `LevelingCache` is
  `@MainActor`, 13's `eyebrowFor` takes `isOpen`, 12 drops
  `ENGAGEMENT_SPACE_REASON`; 05 already used `SupportOfferState` and 02's
  `hostRefused` already was `String?`.
