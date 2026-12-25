# 23 · Xcode 27, Swift 6.4 and SwiftUI on iOS 26/27: the toolchain and UI-API reference for the port

Research date: **2026-10-20**. Scope: what Xcode and Swift the port targets, how to
keep an iOS app project buildable when nobody runs Xcode in this container, and
which SwiftUI APIs (with exact signatures, availability and Swift 6 concurrency
notes) the screens in `11-*`, `12-*` and `13-*` should use. Data-layer, HealthKit and App
Intents details live in `01-model.md`, `02-store.md`, `03-services.md`,
`20-healthkit.md` and `21-appintents-siri.md`. This file only touches them where the
project structure has to serve them (targets, entitlements, Info.plist keys, package
layout). It follows the web at `7ad3c23` (main after #177, P9.2 and P9.3, and #176,
P10 Books and Films and the scroll edges); the update logs at the end say what each
web change needed here.

## 0. Verification legend

Every API claim carries one tag.

| Tag | Meaning |
|---|---|
| **[V27]** | Verified in Apple's current DocC data (`developer.apple.com/tutorials/data/documentation/...json`, fetched 2026-10-20, i.e. the Xcode 27.2 RC docs). Introduced in iOS 27.0. |
| **[V27.1]** | Verified, introduced in iOS **27.1**. With a 27.0 deployment target it needs `if #available(iOS 27.1, *)`. |
| **[V26]** | Introduced in iOS 26. Verified as still current and not deprecated in the 27.2 docs. |
| **[Vold]** | iOS 18 or earlier. Verified as current. |
| **[RN]** | Stated in Apple's Xcode 27 / iOS 27 release notes (primary source), but not checked symbol by symbol. |
| **[L]** | Compiled, and where it says so run, **here on Linux with Swift 6.4.1** (only possible for non-UI Swift). |
| **[X]** | The project file was produced or parsed by a real tool here (XcodeGen, tuist/XcodeProj, apple/xcode-project-format). |
| **[?]** | Not verified. Inferred, or taken from a secondary source. Check it on a Mac. |

Deprecation dates: where the docs show "deprecated 27.2", that is the SDK in the
current Xcode 27.2 RC. Most of those APIs were soft-deprecated before.

---

## 1. Decisions (read this first)

1. **Toolchain.** Build with **Xcode 27.1 (27A9275)**, released 2026-10-15, or Xcode 27.2
   when it leaves RC. Both ship **Swift 6.4** and need **macOS Tahoe 26.6+ on Apple silicon**.
   Language mode is **Swift 6** (`SWIFT_VERSION = 6.0`). The deployment target is
   **iOS 27.0**. The iPhone Duo / vertical-bar APIs are **27.1**, so they go behind
   `#available` (see §6.17).
2. **Project file.** `ios/project.yml` (XcodeGen) is the source of truth. The generated
   `ios/Tracker.xcodeproj` is **committed**, so a Mac user can open it without installing
   XcodeGen. App code lives in **synchronized folders** (`PBXFileSystemSynchronizedRootGroup`,
   objectVersion 77), so adding, moving or deleting `.swift` files never touches the project
   file. XcodeGen builds and runs **on Linux here** **[X]**. Regenerating is deterministic:
   XcodeGen 2.46.0 and master produced a byte-identical `project.pbxproj` (the shared scheme
   differs only by master's `buildArchitectures = "Automatic"`) **[X]**.
3. **Fallbacks.** If XcodeGen is ever unwanted, §4.4 has a complete hand-written
   `project.pbxproj` that tuist/XcodeProj 9.14.0 parses and re-serializes byte-for-byte **[X]**.
   §4.6 has an abridged version of it in Xcode 27.2's new JSON `project.xcproj` format, validated
   with Apple's own `xcode-project-format` 0.1.0 library **[X]**. That format is an option
   for later, not now (reasons in §4.6).
4. **Package shape.** One local package, `ios/Packages/TrackerKit`, with the Linux-safe
   `TrackerKit` library plus iOS-only targets (`TrackerIntents` per doc 21, `TrackerIntelligence`
   per doc 22; 00 §1.2 is the manifest as built). Every iOS-only
   source file is wrapped in `#if canImport(<framework>)`. Without that guard, `swift test`
   on Linux fails, because SwiftPM 6.4 (Swift Build) builds every target **[L]** (§4.8).
5. **Concurrency defaults.** App and widget targets use `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`
   plus `SWIFT_APPROACHABLE_CONCURRENCY = YES`. Every package target (`TrackerKit`,
   `TrackerIntents`, `TrackerIntelligence`) keeps the default (nonisolated) isolation
   and turns on `NonisolatedNonsendingByDefault` and `InferIsolatedConformances` in
   its manifest (00 §1.2, §6.1). Two pitfalls were verified on Linux and
   must be designed around (§5.3). (a) `Codable` models declared in a MainActor-default
   module cannot be decoded in `@concurrent` code. (b) Closures created in MainActor-default
   code and handed to callback APIs **crash** if the API calls them off the main thread.
6. **UI.** The four places (Home · Trackers · Friends · You) are a `TabView` with the
   iOS 18+ `Tab` API and `.tabViewStyle(.sidebarAdaptable)`, with a `NavigationStack`
   per tab driven by an `@Observable` router. System bars and sheets get Liquid Glass
   automatically. **Building with the iOS 27 SDK ignores `UIDesignRequiresCompatibility`**
   **[V27 doc]**, so the Concept D "paper" look must coexist with glass chrome; it cannot
   opt out.

---

## 2. Toolchain facts

### 2.1 Xcode versions (primary: Apple release notes, the Xcode support table, the developer releases feed)

| Xcode | Build | Date | Swift | SDKs | Runs on |
|---|---|---|---|---|---|
| Xcode 27 | 27A266a | 2026-09-14 | 6.4 | iOS/iPadOS/tvOS/watchOS/macOS/visionOS 27 | macOS Tahoe 26.6+, Apple silicon only |
| Xcode 27.1 beta | 27A9269 | 2026-09-18 | 6.4 | iOS 27.1 | same |
| **Xcode 27.1** | **27A9275** | **2026-10-15** | **6.4** | **iOS 27.1**, others 27 | same |
| Xcode 27.2 RC | 27B48 | 2026-10-19 | 6.4 | all 27.2 | same |

All three Xcode 27 rows of Apple's support table give: deployment targets iOS 15–27;
on-device debugging and Simulator need iOS 17 or later; compiler Swift 6.4; language
modes 6, 5, 4.2 and 4. Xcode 27 is the first Xcode that runs **only on Apple silicon**
**[RN]**.

**Swift 6.4.1 on Linux vs Xcode.** The open-source tag `swift-6.4.1-RELEASE` was cut
on 2026-10-07 (verified with `git ls-remote` / `git fetch` of `swiftlang/swift`). Apple
labels every Xcode 27.x compiler "Swift 6.4" without a patch number. The closest match
to the Linux 6.4.1 toolchain is **Xcode 27.1 or 27.2**. Whether 27.1 embeds exactly
6.4.1 is **[?]**: check with `xcrun swift --version` on the Mac. Patch releases
normally only fix bugs, so code that compiles here in Swift 6 mode is expected to compile
there; that diagnostics are identical across 6.4.x is **[unverified]**.

`swift-tools-version`: `.iOS(.v27)` / `.macOS(.v27)` need **`// swift-tools-version: 6.4`**.
At 6.2 or 6.3 the compiler says `'v27' is unavailable` **[L]**. With an older tools
version, use the string form `.iOS("27.0")` **[L]** (checked at 6.2). `.defaultIsolation(MainActor.self)`
and `.treatWarning(_:as:)` need tools-version ≥ 6.2 (at 6.1 the manifest fails with
"'defaultIsolation' is unavailable") **[L]**; `.enableUpcomingFeature(...)` already works at
tools-version 5.8 **[L]**.

### 2.2 Installing Xcode 27 (this cannot happen here)

Xcode needs macOS on Apple silicon. This container is x86_64 Linux. The Apple SDK
licence also confines the SDKs to Apple-branded hardware, so there is no supported way
to compile SwiftUI or iOS code here. What runs here: XcodeGen, `swift build/test` of
the Linux-safe package, and the project-file validators in §4.9.

On the Mac (any of these):

```bash
# 1. Install: Mac App Store, or download the .xip from https://developer.apple.com/download/all/
#    (or the xcodes CLI: `brew install xcodes && xcodes install 27.1`)  [the xcodes route is ?: tool name/flags not re-verified]
sudo xcode-select --switch /Applications/Xcode.app      # or Xcode-27.1.app
sudo xcodebuild -license accept
xcodebuild -runFirstLaunch                               # installs system components
xcodebuild -downloadPlatform iOS                         # iOS 27.x Simulator runtime
xcodebuild -version                                      # expect: Xcode 27.1 / Build version 27A9275
xcrun swift --version                                    # expect: Apple Swift version 6.4.x
brew install xcodegen                                    # 2.48.0 as built (only if you edit project.yml)
```

Build and test from the command line. The Simulator needs no team: Xcode signs ad hoc. Never
pass `CODE_SIGNING_ALLOWED=NO` to a build that will run (checked 2026-12-22): it launches, but
without entitlements, so the App Group (the snapshot, the widgets) and HealthKit fail:

```bash
cd ios
xcodegen generate                       # only if project.yml changed (the result is committed anyway)
xcodebuild -project Tracker.xcodeproj -scheme Tracker \
  -destination 'generic/platform=iOS Simulator' build
xcrun simctl list devices available     # pick one, then:
xcodebuild -project Tracker.xcodeproj -scheme Tracker \
  -destination 'platform=iOS Simulator,name=<device name from the list>' test
# Device build without signing (CI smoke test):
xcodebuild -project Tracker.xcodeproj -scheme Tracker -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
# The `.none` lint over the app targets (01 4.5, C-117; the package's half is
# TrackerKit's SourceLintTests, which reads every target under Packages/TrackerKit/Sources):
! grep -rnE '[!=]= \.none|case \.none?' --include='*.swift' Tracker TrackerWidgets TrackerGlance TrackerTests \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//'
```

CI: GitHub's `actions/runner-images` publishes `xcode-27` / `xcode-27-arm64` images. The
newest release notes found (August 2026) still listed 27.0 betas, so whether there is a
GA 27.1 image today is **[?]**.

### 2.3 Xcode 27 changes that affect a new project (primary: Xcode 27 / iOS 27 release notes)

| Change | Effect on the port |
|---|---|
| **`@State` is a macro** when you build with Xcode 27. A class stored in `@State` is created **once** per view lifetime. This back-deploys to iOS 17 **[RN][V27 doc `State()`]** | Good: `@State private var store = Store()` is now safe. Source breaks: (1) a `@State` that has a default value **and** is assigned in `init` no longer compiles, so drop the default; (2) when every stored member is `private`, the synthesized private memberwise init that `@State` used to allow is gone; (3) you cannot compose `@State` with other wrappers or macros. See §6.1. |
| **`ContentBuilder`** = `typealias ContentBuilder = ViewBuilder`. It unifies the builders and type-checks faster with Xcode 27, for any deployment target **[V27 doc]** | Write `@ContentBuilder` (or keep `@ViewBuilder`; it is the same type). |
| **`PreviewProvider` deprecated** in 27.0 ("Use `Preview(_:body:)` instead") **[V27 doc]** | Use `#Preview` only. `#Preview` bodies now run on the main actor **[RN]**. |
| **ld64 removed.** `-ld_classic` / `-ld64` are no longer supported **[RN]** | Never add these to `OTHER_LDFLAGS`. |
| **SE-0508 source break.** A computed property with an `init` accessor and an array or dictionary literal initial value fails to compile if the getter comes first **[RN]** | Declare `init` accessors before `get`. |
| **The dependency scanner needs unique Clang module names** **[RN]** | Don't vendor a `module.modulemap` that redeclares an SDK module. |
| **Launch screen required.** iOS 27 SDK apps must include `UILaunchScreen` / `UILaunchStoryboardName` (or the plural forms). Apps without one are rejected **[RN]** | `INFOPLIST_KEY_UILaunchScreen_Generation = YES` covers it. |
| **Scene life cycle required.** Apps without it fail to launch **[RN]** | A SwiftUI `App` already has one (`INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES`). |
| **`UIDesignRequiresCompatibility` is ignored** when you build for iOS 27+ **[V27 doc]** | Liquid Glass chrome is unconditional. |
| **`canOpenURL:` deprecated** **[RN]** | Open the URL and handle the failure. |
| **`TabView` enforces that its selection is a visible tab.** It may crash if the selection points at a hidden tab **[RN]** | The router must never select a tab that a size class or setting hides. |
| **iPhone apps are resizable** (iPhone Mirroring on Mac, iPhone apps on iPad). Supported orientations become a preference **[WWDC26-278]** | Lay out by size class and available size, never by `userInterfaceIdiom`, orientation or `UIScreen.main` (§6.17). |
| **Selectable `Text`** (`.textSelection(.enabled)`) now uses system selection UI and gestures **[RN]** | Add `.highPriorityGesture` to custom gestures on selectable text. |
| **Control environment values** (`controlSize`, `buttonSizing`, `ButtonBorderShape`, …) **reset inside sheets and popovers** **[RN]** | Re-apply styling inside the sheet root. |
| **`@Entry` warns** when an environment default is a class instance or a closure **[RN]** | Use value types or `Optional` defaults for `@Entry`. |
| **Xcode 27.2: JSON project format** (`project.xcproj`). New projects default to it. Projects in it open in every Xcode 27 **[RN][V doc]** | §4.6. |
| **Agents in Xcode 27**: the "SwiftUI Specialist" and "What's New in SwiftUI" skills ship with Xcode; export them with `xcrun agent skills export` **[WWDC26-269]**; the `xcrun mcp-server` preview **[RN]** | Useful on the Mac side; nothing to do here. |

---

## 3. Repository layout for the iOS project

This matches the paths the sibling docs already use (`ios/Packages/TrackerKit`,
`ios/Tracker/...`, `TrackerWidgets.appex`, the App Group `group.to.atpota.tracker`):

```
ios/
  project.yml                        XcodeGen spec (source of truth)
  Tracker.xcodeproj/                 generated, committed
    project.pbxproj                  objectVersion 77, synchronized root groups
    project.xcworkspace/contents.xcworkspacedata
    xcshareddata/xcschemes/Tracker.xcscheme
  Config/                            NOT inside any synchronized folder (see §4.10)
    Tracker-Info.plist               keys that have no INFOPLIST_KEY_ setting (UIAppFonts, UIBackgroundModes, …)
    Tracker.entitlements
    TrackerWidgets-Info.plist        NSExtension (widget extension point)
    TrackerWidgets.entitlements
  Tracker/                           app target, synchronized folder (App/, Screens/, UI/, Platform/, Resources/)
    Resources/Assets.xcassets        AppIcon, AccentColor, Icons/, (optional) color sets
    Resources/Fonts/*.ttf            Gabarito, Rethink Sans (10-design-system §4.1)
    Resources/Localizable.xcstrings
  TrackerWidgets/                    widget extension, synchronized folder
  TrackerTests/                      Swift Testing unit tests hosted by the app
  Packages/TrackerKit/               local SwiftPM package (TrackerKit [Linux], TrackerIntents [iOS], …)
```

`.gitignore` additions: `ios/**/xcuserdata/`, `ios/**/*.xcuserstate`,
`ios/Packages/*/.build/`, `ios/Packages/*/.swiftpm/`, `DerivedData/`.

---

## 4. Making the project buildable without running Xcode

### 4.1 Options compared

| | A. XcodeGen spec (recommended) | B. Hand-written `project.pbxproj` | C. JSON `project.xcproj` (Xcode 27.2) |
|---|---|---|---|
| Edited by | `project.yml` (YAML) | the old-style plist with 24-hex IDs | JSON5 (trailing commas) |
| Opens in | Xcode 16 → 27.x (objectVersion 77) | same | **Xcode 27.0+ only** **[V doc]** |
| Validated here | XcodeGen 2.46.0 and master build on Linux and generate **[X]** | parsed and round-tripped by tuist/XcodeProj 9.14.0 **[X]** | decoded and re-encoded canonically by apple/xcode-project-format 0.1.0 **[X]** |
| Generates Info.plist / entitlements / schemes | yes | by hand | by hand (schemes are separate XML in every format) |
| Risk | low; widely used | ID bookkeeping errors | the format is 6 weeks old, no production samples, generators don't emit it yet |

With synchronized folders, the project file changes **only** when a target, a build
setting, a package or a capability changes. That happens rarely enough that any of the
three is workable. A gives one readable spec plus deterministic regeneration.

### 4.2 XcodeGen facts (verified)

- The latest **release** is **2.46.0** (tag dated 2026-07-16). Master at `783a19e`
  (2026-10-13) adds `projectFormat: xcode26_3` (objectVersion 100) and `xcode27_0`
  (objectVersion **110**), plus a `buildArchitectures` scheme option, and makes 16.0 the
  default `xcodeVersion`; none of this is released yet **[X: source and CHANGELOG]**.
  `projectFormat` values in 2.46.0: `xcode16_3` (objectVersion 90), **`xcode16_0` (77,
  the default)**, `xcode15_3`, `xcode15_0`, `xcode14_0`.
- **Use `projectFormat: xcode16_0` (objectVersion 77).** It is the first format with
  synchronized folders, every Xcode from 16 to 27 opens it, and it is XcodeGen's default.
  Formats 90, 100 and 110 add nothing this project needs. The only difference between 77
  and 110 output is the two version numbers (`objectVersion`, `preferredProjectObjectVersion`) **[X: diffed]**.
- **Building XcodeGen on Linux works** with Swift 6.4.1 (`swift build -c release --product xcodegen`,
  about 110 s, both 2.46.0 and master) **[X]**. XcodeProj needs a user name: run it with
  `USER=<anything>` set, or it aborts with "Couldn't find current username" **[X]**.
  A master build also prints `Version: 2.46.0` (the version string is bumped only at release),
  so tell the two apart with `git describe --tags` in the checkout, or by the scheme's
  `buildArchitectures` attribute **[X]**.
- **The output is deterministic**: 2.46.0 and master produced a byte-identical
  `project.pbxproj` from the same spec, and regenerating twice gives no diff **[X]**.
  The only difference was that master's scheme adds `buildArchitectures = "Automatic"`.
- Synchronized folders: `type: syncedFolder` per source, or
  `options.defaultSourceDirectoryType: syncedFolder`. XcodeGen excludes an `Info.plist`
  inside a synced folder automatically and supports `excludes:` globs and
  `explicitFolders:` (CHANGELOG 2.45.0).

Linux bootstrap (for agents working in this repo):

```bash
git clone --depth 1 --branch 2.46.0 https://github.com/yonaskolb/XcodeGen.git "$SCRATCH/xcodegen"
swift build -c release --package-path "$SCRATCH/xcodegen" --product xcodegen
USER=dev "$SCRATCH/xcodegen/.build/release/xcodegen" generate --spec ios/project.yml --project ios
```

### 4.3 `ios/project.yml` (generated and validated here [X])

```yaml
# ios/project.yml  (XcodeGen 2.46.0+; regenerate with `xcodegen generate` from ios/)
name: Tracker

options:
  bundleIdPrefix: to.atpota
  deploymentTarget:
    iOS: "27.0"
  xcodeVersion: "27.0"            # LastUpgradeCheck / LastUpgradeVersion = 2700
  projectFormat: xcode16_0        # objectVersion 77; opens in Xcode 16 → 27.x
  defaultSourceDirectoryType: syncedFolder
  developmentLanguage: en
  createIntermediateGroups: true
  groupSortPosition: top

settings:
  base:
    SWIFT_VERSION: "6.0"                      # Swift 6 language mode (the compiler is Swift 6.4)
    SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor  # SE-0466
    SWIFT_APPROACHABLE_CONCURRENCY: YES       # SE-0461 / SE-0470 / ...
    SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY: YES
    SWIFT_EMIT_LOC_STRINGS: YES
    LOCALIZATION_PREFERS_STRING_CATALOGS: YES
    STRING_CATALOG_GENERATE_SYMBOLS: YES
    ENABLE_USER_SCRIPT_SANDBOXING: YES
    CODE_SIGN_STYLE: Automatic
    DEVELOPMENT_TEAM: ""                      # set locally or via xcconfig, never commit a team you do not own
    TARGETED_DEVICE_FAMILY: "1,2"
    MARKETING_VERSION: "1.0"
    CURRENT_PROJECT_VERSION: "1"

packages:
  TrackerKit:
    path: Packages/TrackerKit

targets:
  Tracker:
    type: application
    platform: iOS
    sources:
      - path: Tracker
        type: syncedFolder
    dependencies:
      - package: TrackerKit
        products: [TrackerKit, TrackerIntents]   # TrackerIntents: doc 21 §3 (AppIntentsPackage)
      - target: TrackerWidgets          # embedded into PlugIns/ ("Embed Foundation Extensions")
    info:
      path: Config/Tracker-Info.plist   # XcodeGen writes it; Xcode merges it with INFOPLIST_KEY_* below
      properties:
        CFBundleShortVersionString: $(MARKETING_VERSION)   # otherwise XcodeGen hard-codes "1.0"
        CFBundleVersion: $(CURRENT_PROJECT_VERSION)
        UIAppFonts:                     # every file in Resources/Fonts (10-design-system §4.1)
          - Gabarito-Bold.ttf
          - Gabarito-ExtraBold.ttf
          - RethinkSans-Regular.ttf
          - RethinkSans-Medium.ttf
          - RethinkSans-SemiBold.ttf
          - RethinkSans-Bold.ttf
          - RethinkSans-ExtraBold.ttf
        UIBackgroundModes: [fetch]      # BGAppRefreshTask (20-healthkit §5.5); add `processing` only with a BGProcessingTask
        NSUserActivityTypes: [to.atpota.tracker.viewTracker, to.atpota.tracker.checkIn]   # doc 21 §3.2
        BGTaskSchedulerPermittedIdentifiers: [to.atpota.tracker.health-refresh]
        ITSAppUsesNonExemptEncryption: false
    entitlements:
      path: Config/Tracker.entitlements
      properties:
        com.apple.developer.healthkit: true
        com.apple.developer.healthkit.access: []
        com.apple.developer.healthkit.background-delivery: true
        com.apple.security.application-groups: [group.to.atpota.tracker]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: to.atpota.tracker
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_CFBundleDisplayName: Tracker
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
        INFOPLIST_KEY_UIApplicationSceneManifest_Generation: YES
        INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone: "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"
        INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad: "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"
        INFOPLIST_KEY_NSHealthShareUsageDescription: "Reads the Apple Health data you link to a tracker so it fills in on its own."
        INFOPLIST_KEY_NSHealthUpdateUsageDescription: "Saves what you log in a linked tracker to Apple Health."
        INFOPLIST_KEY_NSSupportsLiveActivities: YES      # the timer Live Activity (doc 21 §3.2)
        ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
        ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: AccentColor
        ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS: YES
        ENABLE_PREVIEWS: YES

  TrackerWidgets:
    type: app-extension
    platform: iOS
    sources:
      - path: TrackerWidgets
        type: syncedFolder
    dependencies:
      - package: TrackerKit
        products: [TrackerKit, TrackerIntents]   # the widget's AppIntentsPackage includes TrackerIntentsPackage (doc 21 §3)
    info:
      path: Config/TrackerWidgets-Info.plist
      properties:
        CFBundleShortVersionString: $(MARKETING_VERSION)
        CFBundleVersion: $(CURRENT_PROJECT_VERSION)
        NSExtension:
          NSExtensionPointIdentifier: com.apple.widgetkit-extension
    entitlements:
      path: Config/TrackerWidgets.entitlements
      properties:
        com.apple.security.application-groups: [group.to.atpota.tracker]
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: to.atpota.tracker.widgets
        GENERATE_INFOPLIST_FILE: YES
        INFOPLIST_KEY_CFBundleDisplayName: Tracker Widgets
        ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME: WidgetBackground
        SKIP_INSTALL: YES

  TrackerTests:
    type: bundle.unit-test
    platform: iOS
    sources:
      - path: TrackerTests
        type: syncedFolder
    dependencies:
      - target: Tracker
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: to.atpota.tracker.tests
        GENERATE_INFOPLIST_FILE: YES

schemes:
  Tracker:
    build:
      targets:
        Tracker: all
    run:
      config: Debug
    test:
      config: Debug
      targets: [TrackerTests]
    profile:
      config: Release
    archive:
      config: Release
```

What XcodeGen produced from this here, checked with tuist/XcodeProj **[X]**:
objectVersion 77; three native targets, each with a synchronized group (`Tracker`,
`TrackerWidgets`, `TrackerTests`); the `TrackerKit` and `TrackerIntents` products linked into
the app and the widget through `XCLocalSwiftPackageReference "Packages/TrackerKit"` (XcodeGen
does not check that the package declares those products; §4.8's manifest does); the app depends on the extension and has an "Embed Foundation
Extensions" copy phase (`dstSubfolderSpec = 13` = PlugIns, `dstPath = ""`); the tests get
`TEST_HOST = $(BUILT_PRODUCTS_DIR)/Tracker.app/Tracker` and `BUNDLE_LOADER = $(TEST_HOST)`;
there is one shared `Tracker.xcscheme`; and the four `Config/*` plists all parse with
Python's `plistlib`. Re-checked 2026-10-20 with the 2.46.0 tag and master `783a19e`: both
generate, the two `project.pbxproj` files are byte-identical, and a second run gives no diff **[X]**.

Notes on the spec:

- `GENERATE_INFOPLIST_FILE = YES` together with `INFOPLIST_FILE` is the documented
  "merge" mode: "The build system merges the values you specify in this file with other
  values it generates … When `GENERATE_INFOPLIST_FILE` is enabled, the build system also
  includes content from build settings in the merge process" (build-settings reference
  **[V doc]**). Keys with an `INFOPLIST_KEY_*` setting go in build settings. Keys without
  one go in the file: **`UIAppFonts`, `UIBackgroundModes`, `BGTaskSchedulerPermittedIdentifiers`,
  `NSExtension`, `CFBundleURLTypes`, `NSUserActivityTypes`** (none of these appear among the
  `INFOPLIST_KEY_*` settings in the reference **[V doc]**).
- XcodeGen writes literal `CFBundleShortVersionString = 1.0` / `CFBundleVersion = 1` into a
  generated Info.plist unless you pass them yourself. Since the file is merged, that literal
  would shadow `MARKETING_VERSION`, so the spec sets them to `$(MARKETING_VERSION)` /
  `$(CURRENT_PROJECT_VERSION)` **[X: generated output]**. Whether file values beat generated
  values when both exist is **[?]**; this way the question never arises.
- HealthKit entitlements follow `20-healthkit.md` §2: an empty `healthkit.access` array, and
  `background-delivery`. Leave `healthkit` out of `UIRequiredDeviceCapabilities`.
- Do **not** set `INFOPLIST_KEY_NSPhotoLibraryUsageDescription`: `PhotosPicker` runs out of
  process and needs no permission.
- A widget-debugging scheme (with `_XCWidgetKind`/`_XCWidgetFamily` environment variables)
  is something Xcode creates when you run the extension. Don't hand-write it.

### 4.4 Option B: a hand-written `project.pbxproj` (app + widget extension + local package)

This file was written by hand, then parsed by tuist/XcodeProj 9.14.0. XcodeProj
resolved every reference: targets, synchronized groups, package products, the
dependency, and the copy phase holding the `.appex`. Re-serializing it gave a
**byte-identical** file **[X]**. It expects this layout: `ios/Tracker/`,
`ios/TrackerWidgets/`, `ios/Config/{Tracker-Info.plist,Tracker.entitlements,TrackerWidgets-Info.plist,TrackerWidgets.entitlements}`,
`ios/Packages/TrackerKit/Package.swift`.

Rules for editing it by hand:

- Object IDs are 24 uppercase hex characters and must be unique. The readable scheme here
  is `<2-hex kind><22-hex serial>`, which keeps diffs easy to review. Xcode keeps whatever
  IDs it finds.
- Keys inside an object are **sorted**, and so are objects within each `/* Begin X section */`.
  Sorting is cosmetic, but an unsorted file churns the first time Xcode saves it.
- `PBXCopyFilesBuildPhase` **must carry `dstPath = "";`**. Xcode 27.2's converter rejects copy
  phases that lack it ("A copy build phase is missing a required value for destination
  path", XcodeGen fix #1654 **[PR description]**).
- A synchronized folder needs `PBXFileSystemSynchronizedRootGroup` (objectVersion ≥ 77) and
  must be listed in the target's `fileSystemSynchronizedGroups`. Its Sources and
  Resources phases stay **empty**, because the folder fills them when the project loads.
- A local package needs three pieces: an `XCLocalSwiftPackageReference` (in `packageReferences`),
  an `XCSwiftPackageProductDependency` for each consuming target (in `packageProductDependencies`),
  and a `PBXBuildFile` with `productRef =` in that target's Frameworks phase. The
  `PBXFileReference` to the package folder only makes it show in the navigator.
- Embedding an app extension needs four pieces: a `PBXContainerItemProxy` plus a
  `PBXTargetDependency`, a `PBXBuildFile` for the `.appex` with
  `ATTRIBUTES = (RemoveHeadersOnCopy, )`, and a copy phase with `dstSubfolderSpec = 13`
  (PlugIns) named "Embed Foundation Extensions".

```
// !$*UTF8*$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 77;
	objects = {

/* Begin PBXBuildFile section */
		0D0000000000000000000001 /* TrackerWidgets.appex in Embed Foundation Extensions */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000002 /* TrackerWidgets.appex */; settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; };
		0D0000000000000000000002 /* TrackerKit in Frameworks */ = {isa = PBXBuildFile; productRef = 150000000000000000000001 /* TrackerKit */; };
		0D0000000000000000000003 /* TrackerKit in Frameworks */ = {isa = PBXBuildFile; productRef = 150000000000000000000002 /* TrackerKit */; };
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		100000000000000000000001 /* PBXContainerItemProxy */ = {
			isa = PBXContainerItemProxy;
			containerPortal = 0A0000000000000000000001 /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = 0F0000000000000000000002;
			remoteInfo = TrackerWidgets;
		};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
		0E0000000000000000000004 /* Embed Foundation Extensions */ = {
			isa = PBXCopyFilesBuildPhase;
			buildActionMask = 2147483647;
			dstPath = "";
			dstSubfolderSpec = 13;
			files = (
				0D0000000000000000000001 /* TrackerWidgets.appex in Embed Foundation Extensions */,
			);
			name = "Embed Foundation Extensions";
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
		0C0000000000000000000001 /* Tracker.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Tracker.app; sourceTree = BUILT_PRODUCTS_DIR; };
		0C0000000000000000000002 /* TrackerWidgets.appex */ = {isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = TrackerWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; };
		160000000000000000000001 /* TrackerKit */ = {isa = PBXFileReference; lastKnownFileType = folder; name = TrackerKit; path = Packages/TrackerKit; sourceTree = SOURCE_ROOT; };
		160000000000000000000002 /* Config */ = {isa = PBXFileReference; lastKnownFileType = folder; path = Config; sourceTree = "<group>"; };
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		0B0000000000000000000001 /* Tracker */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = Tracker;
			sourceTree = "<group>";
		};
		0B0000000000000000000002 /* TrackerWidgets */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = TrackerWidgets;
			sourceTree = "<group>";
		};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		0E0000000000000000000002 /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				0D0000000000000000000002 /* TrackerKit in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
		0E0000000000000000000006 /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				0D0000000000000000000003 /* TrackerKit in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		0A0000000000000000000002 = {
			isa = PBXGroup;
			children = (
				0B0000000000000000000001 /* Tracker */,
				0B0000000000000000000002 /* TrackerWidgets */,
				160000000000000000000002 /* Config */,
				160000000000000000000001 /* TrackerKit */,
				0A0000000000000000000003 /* Products */,
			);
			sourceTree = "<group>";
		};
		0A0000000000000000000003 /* Products */ = {
			isa = PBXGroup;
			children = (
				0C0000000000000000000001 /* Tracker.app */,
				0C0000000000000000000002 /* TrackerWidgets.appex */,
			);
			name = Products;
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		0F0000000000000000000001 /* Tracker */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 120000000000000000000002 /* Build configuration list for PBXNativeTarget "Tracker" */;
			buildPhases = (
				0E0000000000000000000001 /* Sources */,
				0E0000000000000000000002 /* Frameworks */,
				0E0000000000000000000003 /* Resources */,
				0E0000000000000000000004 /* Embed Foundation Extensions */,
			);
			buildRules = (
			);
			dependencies = (
				110000000000000000000001 /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				0B0000000000000000000001 /* Tracker */,
			);
			name = Tracker;
			packageProductDependencies = (
				150000000000000000000001 /* TrackerKit */,
			);
			productName = Tracker;
			productReference = 0C0000000000000000000001 /* Tracker.app */;
			productType = "com.apple.product-type.application";
		};
		0F0000000000000000000002 /* TrackerWidgets */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 120000000000000000000003 /* Build configuration list for PBXNativeTarget "TrackerWidgets" */;
			buildPhases = (
				0E0000000000000000000005 /* Sources */,
				0E0000000000000000000006 /* Frameworks */,
				0E0000000000000000000007 /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				0B0000000000000000000002 /* TrackerWidgets */,
			);
			name = TrackerWidgets;
			packageProductDependencies = (
				150000000000000000000002 /* TrackerKit */,
			);
			productName = TrackerWidgets;
			productReference = 0C0000000000000000000002 /* TrackerWidgets.appex */;
			productType = "com.apple.product-type.app-extension";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		0A0000000000000000000001 /* Project object */ = {
			isa = PBXProject;
			attributes = {
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2700;
				LastUpgradeCheck = 2700;
				TargetAttributes = {
					0F0000000000000000000001 = {
						CreatedOnToolsVersion = 27.0;
					};
					0F0000000000000000000002 = {
						CreatedOnToolsVersion = 27.0;
					};
				};
			};
			buildConfigurationList = 120000000000000000000001 /* Build configuration list for PBXProject "Tracker" */;
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = 0A0000000000000000000002;
			minimizedProjectReferenceProxies = 1;
			packageReferences = (
				140000000000000000000001 /* XCLocalSwiftPackageReference "Packages/TrackerKit" */,
			);
			preferredProjectObjectVersion = 77;
			productRefGroup = 0A0000000000000000000003 /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				0F0000000000000000000001 /* Tracker */,
				0F0000000000000000000002 /* TrackerWidgets */,
			);
		};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		0E0000000000000000000003 /* Resources */ = {
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
		0E0000000000000000000007 /* Resources */ = {
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		0E0000000000000000000001 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
		0E0000000000000000000005 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		110000000000000000000001 /* PBXTargetDependency */ = {
			isa = PBXTargetDependency;
			target = 0F0000000000000000000002 /* TrackerWidgets */;
			targetProxy = 100000000000000000000001 /* PBXContainerItemProxy */;
		};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		130000000000000000000001 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CODE_SIGN_STYLE = Automatic;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				DEVELOPMENT_TEAM = "";
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				IPHONEOS_DEPLOYMENT_TARGET = 27.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				STRING_CATALOG_GENERATE_SYMBOLS = YES;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_APPROACHABLE_CONCURRENCY = YES;
				SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor;
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES;
				SWIFT_VERSION = 6.0;
			};
			name = Debug;
		};
		130000000000000000000002 /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CODE_SIGN_STYLE = Automatic;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				DEVELOPMENT_TEAM = "";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 27.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_ENABLE_DEBUG_INFO = NO;
				SDKROOT = iphoneos;
				STRING_CATALOG_GENERATE_SYMBOLS = YES;
				SWIFT_APPROACHABLE_CONCURRENCY = YES;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor;
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES;
				SWIFT_VERSION = 6.0;
				VALIDATE_PRODUCT = YES;
			};
			name = Release;
		};
		130000000000000000000003 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_ENTITLEMENTS = Config/Tracker.entitlements;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = "Config/Tracker-Info.plist";
				INFOPLIST_KEY_CFBundleDisplayName = Tracker;
				INFOPLIST_KEY_NSHealthShareUsageDescription = "Reads the Apple Health data you link to a tracker so it fills in on its own.";
				INFOPLIST_KEY_NSHealthUpdateUsageDescription = "Saves what you log in a linked tracker to Apple Health.";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = to.atpota.tracker;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			};
			name = Debug;
		};
		130000000000000000000004 /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_ENTITLEMENTS = Config/Tracker.entitlements;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = "Config/Tracker-Info.plist";
				INFOPLIST_KEY_CFBundleDisplayName = Tracker;
				INFOPLIST_KEY_NSHealthShareUsageDescription = "Reads the Apple Health data you link to a tracker so it fills in on its own.";
				INFOPLIST_KEY_NSHealthUpdateUsageDescription = "Saves what you log in a linked tracker to Apple Health.";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = to.atpota.tracker;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			};
			name = Release;
		};
		130000000000000000000005 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME = WidgetBackground;
				CODE_SIGN_ENTITLEMENTS = Config/TrackerWidgets.entitlements;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = "Config/TrackerWidgets-Info.plist";
				INFOPLIST_KEY_CFBundleDisplayName = "Tracker Widgets";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = to.atpota.tracker.widgets;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			};
			name = Debug;
		};
		130000000000000000000006 /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME = WidgetBackground;
				CODE_SIGN_ENTITLEMENTS = Config/TrackerWidgets.entitlements;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = "Config/TrackerWidgets-Info.plist";
				INFOPLIST_KEY_CFBundleDisplayName = "Tracker Widgets";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = to.atpota.tracker.widgets;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = "1,2";
			};
			name = Release;
		};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		120000000000000000000001 /* Build configuration list for PBXProject "Tracker" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				130000000000000000000001 /* Debug */,
				130000000000000000000002 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		120000000000000000000002 /* Build configuration list for PBXNativeTarget "Tracker" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				130000000000000000000003 /* Debug */,
				130000000000000000000004 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		120000000000000000000003 /* Build configuration list for PBXNativeTarget "TrackerWidgets" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				130000000000000000000005 /* Debug */,
				130000000000000000000006 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
/* End XCConfigurationList section */

/* Begin XCLocalSwiftPackageReference section */
		140000000000000000000001 /* XCLocalSwiftPackageReference "Packages/TrackerKit" */ = {
			isa = XCLocalSwiftPackageReference;
			relativePath = Packages/TrackerKit;
		};
/* End XCLocalSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
		150000000000000000000001 /* TrackerKit */ = {
			isa = XCSwiftPackageProductDependency;
			productName = TrackerKit;
		};
		150000000000000000000002 /* TrackerKit */ = {
			isa = XCSwiftPackageProductDependency;
			productName = TrackerKit;
		};
/* End XCSwiftPackageProductDependency section */
	};
	rootObject = 0A0000000000000000000001 /* Project object */;
}
```

This hand-written file is deliberately smaller than the §4.3 spec: it has no `TrackerTests`
target, links only the `TrackerKit` product, and leaves out `INFOPLIST_KEY_NSSupportsLiveActivities`.
Add those before using it as the real project.

Adding a second product from the same package (for example `TrackerIntents` in the app)
means three new objects: another `XCSwiftPackageProductDependency` (`productName =
TrackerIntents;`), a `PBXBuildFile` with `productRef =` pointing at it, and entries in the
target's `packageProductDependencies` and Frameworks phase.

Synchronized-folder **exceptions**: when a file in a synced folder must not be in the
folder's own target, add a `PBXFileSystemSynchronizedBuildFileExceptionSet` whose
`target` is that target and whose `membershipExceptions = ( Path/Relative/To/Folder.swift, );`.
Reference it from the root group's `exceptions = ( … );`. That shape (an exclusion from
the folder's own target) is what XcodeGen emits for its fixture **[X]**. The same set
naming **another** target is how Xcode adds a single file to a second target **[?]**.
Prefer moving shared code into the package.

### 4.5 The shared scheme: `Tracker.xcodeproj/xcshareddata/xcschemes/Tracker.xcscheme`

The XML parses, and XcodeProj reads it (one build entry) **[X]**. The
`BlueprintIdentifier` values are the target IDs from §4.4. With the XcodeGen route the
file is generated, and the IDs are XcodeGen's.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2700"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "0F0000000000000000000001"
               BuildableName = "Tracker.app"
               BlueprintName = "Tracker"
               ReferencedContainer = "container:Tracker.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "0F0000000000000000000001"
            BuildableName = "Tracker.app"
            BlueprintName = "Tracker"
            ReferencedContainer = "container:Tracker.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "0F0000000000000000000001"
            BuildableName = "Tracker.app"
            BlueprintName = "Tracker"
            ReferencedContainer = "container:Tracker.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
```

Also commit `Tracker.xcodeproj/project.xcworkspace/contents.xcworkspacedata`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
```

`shouldAutocreateTestPlan = "YES"` lets Xcode create its default test plan. With the
XcodeGen route the generated scheme lists `TrackerTests` under `<Testables>` instead.
Xcode 26+ schemes can also carry `buildArchitectures = "Automatic"` ("Match Run
Destination"). Leaving it out means the default, and Xcode adds it when it saves
(XcodeGen master writes it; 2.46.0 doesn't) **[X]**.

### 4.6 Option C: the Xcode 27.2 JSON project format (`project.xcproj`)

Facts **[V doc "Updating your Xcode project configuration file format"][RN 27.2]**:

- In Xcode 27.2 and later, the default project configuration file inside `.xcodeproj` is
  **`project.xcproj`**: "a smaller, hierarchical, self-describing JSON file". Xcode 27
  and later reads both formats. Projects in the new format "also open in earlier
  versions of Xcode 27", **not** in Xcode 26.
- To switch: Project navigator → select the project → File inspector → **Project Format: JSON**.
  To undo: discard the new file and restore `project.pbxproj`.
- Apple open-sourced the model as **`apple/xcode-project-format`**, a Swift package whose
  `XcodeProjectFormat` library puts every type under the `XCSchema` namespace (the JSON5
  codec, `XCJSON`, is `package`-internal), plus an `xcprojformatter` CLI. Version 0.1.0
  needs swift-tools 6.1 and **builds on Linux** **[X: built here with 6.4.1]**. Its DocC
  article "File format goals" says the package "is used to implement Xcode's native coding
  and decoding of project files".
- Design: files declare their own `target-membership` (the reverse of pbxproj); names are
  used instead of IDs where unique; defaults are omitted; the file is JSON5;
  `required-capabilities` gates newer features.

This sample is an **abridged** §4.4 project expressed in the model: the same targets,
phases and package, but only a subset of the build settings (no accent colour, previews,
orientations, `NSHealthUpdateUsageDescription`, `CFBundleDisplayName`, …), and the target
`id`s are XcodeGen's rather than §4.4's. Fill the settings in from §4.3 before relying on it.
It was generated through `XCSchema.Project` → `jsonRepresentation()`. Decoding it and
re-encoding it is lossless, and re-printing it gives identical output, so it is canonical
(re-checked 2026-10-20) **[X]**:

```json5
{
  "default-configuration": "Release",
  "configurations": [
    "Debug",
    "Release",
  ],
  "localizations": {
    "development": "en",
    "supported": [
      "Base",
    ],
  },
  "packages": [
    {
      "kind": "local",
      "path": "Packages/TrackerKit",
    },
  ],
  "files": [
    { "kind": "folder", "path": "Tracker", "target-membership": [ "Tracker" ] },
    { "kind": "folder", "path": "TrackerWidgets", "target-membership": [ "TrackerWidgets" ] },
    {
      "kind": "group",
      "name": "Products",
      "children": [
        { "path": "<PRODUCTS>/Tracker.app", "index": false },
        { "path": "<PRODUCTS>/TrackerWidgets.appex", "index": false, "target-membership": [ { "build-phase": "Tracker/copy/Embed Foundation Extensions", "header-preservation": "remove-on-copy" } ] },
      ],
    },
  ],
  "targets": [
    {
      "name": "Tracker",
      "id": "C92AA6AEF198F2FABCDCB8EF",
      "product": "Products/Tracker.app",
      "product-type": "application",
      "dependencies": [
        "TrackerWidgets",
      ],
      "build-phases": [
        "compile-sources",
        "frameworks",
        "resources",
        {
          "kind": "copy",
          "name": "Embed Foundation Extensions",
          "bundle-base-path": "plugins-directory",
        },
      ],
      "package-product-members": [
        {
          "product-name": "TrackerKit",
          "build-phase": { "build-phase": "frameworks" },
        },
      ],
      "build-settings": {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "CODE_SIGN_ENTITLEMENTS": "Config/Tracker.entitlements",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "GENERATE_INFOPLIST_FILE": "YES",
        "INFOPLIST_FILE": "Config/Tracker-Info.plist",
        "INFOPLIST_KEY_NSHealthShareUsageDescription": "Reads the Apple Health data you link to a tracker so it fills in on its own.",
        "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
        "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
        "LD_RUNPATH_SEARCH_PATHS": [
          "$(inherited)",
          "@executable_path/Frameworks",
        ],
        "MARKETING_VERSION": "1.0",
        "PRODUCT_BUNDLE_IDENTIFIER": "to.atpota.tracker",
        "TARGETED_DEVICE_FAMILY": "1,2",
      },
    }, {
      "name": "TrackerWidgets",
      "id": "713EF3A5F7D4C8DC6B89269E",
      "product": "Products/TrackerWidgets.appex",
      "product-type": "app-extension",
      "build-phases": [
        "compile-sources",
        "frameworks",
        "resources",
      ],
      "package-product-members": [
        {
          "product-name": "TrackerKit",
          "build-phase": { "build-phase": "frameworks" },
        },
      ],
      "build-settings": {
        "CODE_SIGN_ENTITLEMENTS": "Config/TrackerWidgets.entitlements",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "GENERATE_INFOPLIST_FILE": "YES",
        "INFOPLIST_FILE": "Config/TrackerWidgets-Info.plist",
        "LD_RUNPATH_SEARCH_PATHS": [
          "$(inherited)",
          "@executable_path/Frameworks",
          "@executable_path/../../Frameworks",
        ],
        "MARKETING_VERSION": "1.0",
        "PRODUCT_BUNDLE_IDENTIFIER": "to.atpota.tracker.widgets",
        "SKIP_INSTALL": "YES",
        "TARGETED_DEVICE_FAMILY": "1,2",
      },
    },
  ],
  "build-settings": {
    "IPHONEOS_DEPLOYMENT_TARGET": "27.0",
    "ONLY_ACTIVE_ARCH[config=Debug]": "YES",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "iphoneos",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS[config=Debug]": "DEBUG",
    "SWIFT_APPROACHABLE_CONCURRENCY": "YES",
    "SWIFT_DEFAULT_ACTOR_ISOLATION": "MainActor",
    "SWIFT_OPTIMIZATION_LEVEL[config=Debug]": "-Onone",
    "SWIFT_OPTIMIZATION_LEVEL[config=Release]": "-O",
    "SWIFT_VERSION": "6.0",
  },
  "last-upgrade": "27.0",
  "last-swift-update": "27.0",
}
```

Why it is not the choice today:

- The format was introduced in a **beta** (27.2) and is RC as of 2026-10-19. No
  Xcode-written sample was available to compare against. In the library's model,
  configurations carry only a name and an optional xcconfig, so per-configuration
  settings appear to be written as `KEY[config=Debug]` conditionals. That is
  **[?]**; I infer it from the model. Check by converting the generated pbxproj in
  Xcode 27.2 and diffing.
- XcodeGen emits only pbxproj, and the library is the only documentation (Michael Tsai's
  roundup reports a moved file dropping its target exclusions in a folder-based project).
- **Plan**: once a Mac with Xcode 27.2 is available, convert the generated project once
  (File inspector), commit `project.xcproj`, and keep `project.yml` only if XcodeGen gains
  JSON output. Until then the pbxproj route has no downside.

Validating a hand-edited `project.xcproj` on Linux (a wrapper package depends on
`apple/xcode-project-format`; build it from its own directory, never from inside the clone):

```swift
// Sources/xcprojcheck/main.swift
import Foundation
import XcodeProjectFormat
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let project = try XCSchema.Project(jsonRepresentation: data)      // throws on an unknown "required-capabilities" entry
FileHandle.standardOutput.write(try project.jsonRepresentation()) // canonical form; diff against input
// Unknown keys do NOT throw: they are silently dropped on decode, so only the diff catches a typo [X].
```

### 4.7 Config files

`Config/TrackerWidgets-Info.plist`, trimmed. XcodeGen's own output **[X]** also writes
`CFBundleDevelopmentRegion`, `CFBundleExecutable`, `CFBundleIdentifier`,
`CFBundleInfoDictionaryVersion`, `CFBundleName` and `CFBundlePackageType` (`XPC!`; `APPL` in
the app's file), all as `$(…)` build-setting references. With `GENERATE_INFOPLIST_FILE = YES`
those are generated anyway, so for a hand-written file only `NSExtension` needs to be in it:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleShortVersionString</key>
	<string>$(MARKETING_VERSION)</string>
	<key>CFBundleVersion</key>
	<string>$(CURRENT_PROJECT_VERSION)</string>
	<key>NSExtension</key>
	<dict>
		<key>NSExtensionPointIdentifier</key>
		<string>com.apple.widgetkit-extension</string>
	</dict>
</dict>
</plist>
```

`Config/Tracker.entitlements` **[X]**:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.developer.healthkit</key>
	<true/>
	<key>com.apple.developer.healthkit.access</key>
	<array/>
	<key>com.apple.developer.healthkit.background-delivery</key>
	<true/>
	<key>com.apple.security.application-groups</key>
	<array>
		<string>group.to.atpota.tracker</string>
	</array>
</dict>
</plist>
```

No `com.apple.developer.associated-domains` yet: the https OAuth callback
adds `webcredentials:<host>` only once S0.6 confirms the service (§6.9,
I-100), and I-7 later adds `applinks:` for its own paths, never the
callback's. No `keychain-access-groups`: the App Group is the Keychain
access group, which holds a token per account (C-17, P9.1).

Info.plist keys this app needs, and where each lives:

| Key | How | Note |
|---|---|---|
| `CFBundleDisplayName` | `INFOPLIST_KEY_CFBundleDisplayName` | |
| `UILaunchScreen` | `INFOPLIST_KEY_UILaunchScreen_Generation = YES` | required with the 27 SDK **[RN]**. Use `UILaunchScreen` → `UIColorName` (a color set name) for a branded background. |
| `UIApplicationSceneManifest` | `INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES` | |
| `NSHealthShareUsageDescription` / `NSHealthUpdateUsageDescription` | `INFOPLIST_KEY_*` | copy per `20-healthkit.md` |
| `UIAppFonts` | **file** | array of file names *with extension*, bundle-relative **[V doc]**; all seven `.ttf` files of 10-design-system §4.1 |
| `UIBackgroundModes`, `BGTaskSchedulerPermittedIdentifiers` | **file** | `20-healthkit.md` §5.5: `fetch` only (a `BGAppRefreshTask`) |
| `NSSupportsLiveActivities` | `INFOPLIST_KEY_NSSupportsLiveActivities = YES` **[V doc]** | doc 21 §3.2 (the timer Live Activity); set in §4.3 |
| `NSUserActivityTypes` | **file** | doc 21 §3.2: `to.atpota.tracker.viewTracker`, `to.atpota.tracker.checkIn`; set in §4.3 |
| `ITSAppUsesNonExemptEncryption` | `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` **[V doc]**, or the file (§4.3 uses the file) | |
| `NSExtension` (widget) | **file** | |
| `UTImportedTypeDeclarations` | **file** | P8.6: `com.topografix.gpx` for the workout import (§6.18; 00 §1.3 edit 11); FIT is not declared |
| `CFBundleDocumentTypes`, `LSSupportsOpeningDocumentsInPlace` | do not add | the app opens no file from Files or the share sheet (§6.18, I-99) |
| `UIDesignRequiresCompatibility` | do not add | ignored with the iOS 27 SDK **[V doc]** |
| `CFBundleURLTypes` | do not add | the OAuth fallback scheme is never registered (§6.9, C-15); whether the session needs it is §8 item 7 (believed not) |

### 4.8 The local package and the Linux build

**As built.** 00 §1.2's manifest replaces the one below and is what
`ios/Packages/TrackerKit/Package.swift` holds: every target nonisolated by
default with the same four upcoming features (no `.defaultIsolation(MainActor.self)`
on `TrackerIntents`, 00 §6.1, 21 §4.3), a third library `TrackerIntelligence`
(22), `resources: [.process("Resources")]` on `TrackerKit` and
`resources: [.copy("Fixtures")]` on the test target. The package builds and
its tests pass **on Linux** with Swift 6.4.1 and no Xcode: `swift test
--package-path ios/Packages/TrackerKit` ran 259 tests in 30 suites, all
passing (2026-12-17), 480 in 45 once S0.8 and K2.1 to K2.1c were built
the same day, and 487 in 45 after the merge of main (`42a9fe7`: #177's
goal plan in the model and `Dates.dayStamp`/`stampDay`) **[L]**, and the
two Apple-only targets compile to
empty modules there through their per-file guards. A Mac is needed only for
the app, widget and Xcode test targets (§4.9). The manifest below is kept as
the record of the guard check.

Verified **[L]**: the exact manifest below was copied out of this file into a scratch
package. With a `TrackerIntents` target that holds one `#if canImport(AppIntents)` file and
one plain MainActor-default class, `swift test` passed on Linux with Swift 6.4.1. With
the guard removed, `swift test` **failed on Linux** (`no such module 'AppIntents'`):
SwiftPM 6.4's default build system builds every target, not only the ones the tests
need. The fixes, in order of preference:

1. Wrap each iOS-only file in `#if canImport(AppIntents) … #endif` (or `canImport(SwiftUI)`,
   `canImport(WidgetKit)`). Verified: with the guard, `swift test` passes **[L]**.
2. Or build just the core: `swift build --target TrackerKit` **[L]**. `swift test` still
   builds everything, so it is not a fix for tests.

```swift
// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TrackerKit",
    platforms: [.iOS(.v27), .macOS(.v27)],          // .v27 needs tools-version 6.4 [L]
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"]),
        .library(name: "TrackerIntents", targets: ["TrackerIntents"]),
    ],
    targets: [
        .target(
            name: "TrackerKit",                      // Linux-safe: Foundation only
            swiftSettings: [
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("MemberImportVisibility"),
                .enableUpcomingFeature("ExistentialAny"),
            ]
        ),
        .target(
            name: "TrackerIntents",                  // iOS-only sources, each file under #if canImport(AppIntents)
            dependencies: ["TrackerKit"],
            swiftSettings: [
                .defaultIsolation(MainActor.self),   // = SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
            ]
        ),
        .testTarget(name: "TrackerKitTests", dependencies: ["TrackerKit"]),
    ],
    swiftLanguageModes: [.v6]
)
```

### 4.9 What an agent can verify here, and what needs the Mac

| Check | Here (Linux) | Mac |
|---|---|---|
| `TrackerKit` compiles and its tests pass | `swift test --package-path ios/Packages/TrackerKit` **[L]** (487 tests in 45 suites, Swift 6.4.1, 2026-12-17) | same on a macOS 27 host (the package declares `.macOS(.v27)`); on Tahoe 26.6+, on an iOS simulator (README "Mac setup") **[?]** |
| Project regenerates with no diff | `USER=dev xcodegen generate --spec ios/project.yml --project ios && git diff --exit-code ios/Tracker.xcodeproj` **[X]** | same |
| pbxproj is well-formed, references resolve | a tiny tool on `tuist/XcodeProj` 9.14.0: `try XcodeProj(path:)`, walk `pbxproj.nativeTargets`, `write(path:)` round trip **[X]** | Xcode opens it |
| Plists / entitlements parse | `python3 -c "import plistlib,sys; plistlib.load(open(sys.argv[1],'rb'))" FILE` **[X]** | `plutil -lint` |
| Scheme XML parses | `python3 -c "import xml.dom.minidom,sys; xml.dom.minidom.parse(sys.argv[1])" FILE` **[X]** | |
| SwiftUI / UIKit / HealthKit / App Intents code compiles | **impossible** (no Apple SDKs) | `xcodebuild … build` (§2.2) |
| Snapshot / UI behaviour | no | Xcode Previews, Simulator, Device Hub |

Because SwiftUI code cannot be type-checked here, keep the app target thin. Put logic
in `TrackerKit` (tested here), and make views read from small, already-tested view
models.

### 4.10 Synchronized-folder gotchas

- An **`Info.plist` inside a synced folder** becomes a resource, and the build fails with
  "Multiple commands produce …/Info.plist". Keep plists and `.entitlements` under `Config/`,
  outside every synced folder (XcodeGen auto-excludes Info.plist; a hand-written project
  needs an exception set).
- Synced folders copy resources **flat** into the bundle root (like groups), so `UIAppFonts`
  lists bare file names (`Gabarito-ExtraBold.ttf`). Use XcodeGen `explicitFolders:` / pbxproj
  `explicitFolders = (…)` only for a directory that must keep its structure.
- Two files with the same name in different subfolders of one synced target collide at
  build time (resources) or in the module (Swift types). Name files uniquely.
- Moving a file **between** synced folders changes target membership implicitly. That is
  the whole point, and also the trap Michael Tsai reports.

---

## 5. Swift 6.x for this project

### 5.1 Build settings (Xcode build-settings reference [V doc])

| Setting | Value | What it does |
|---|---|---|
| `SWIFT_VERSION` | `6.0` | Swift 6 language mode: complete strict concurrency, data-race errors |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | `MainActor` (app, widget) | "When set to 'MainActor', `@MainActor` isolation will be inferred by default". Values: `MainActor`, `nonisolated` (SE-0466). Package form: `.defaultIsolation(MainActor.self)` |
| `SWIFT_APPROACHABLE_CONCURRENCY` | `YES` | "Enables upcoming features … DisableOutwardActorInference, GlobalActorIsolatedTypesUsability, InferIsolatedConformances, InferSendableFromCaptures, and NonisolatedNonsendingByDefault". In Swift 6 mode the first, second and fourth are already on, so the setting adds **InferIsolatedConformances** (SE-0470) and **NonisolatedNonsendingByDefault** (SE-0461) |
| `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY` | `YES` | members visible only from directly imported modules |
| `SWIFT_UPCOMING_FEATURE_EXISTENTIAL_ANY` | optional | require `any P` |
| `SWIFT_STRICT_CONCURRENCY` | (leave unset) | "always 'complete' when in the Swift 6 language mode" |
| `SWIFT_WARNINGS_AS_ERRORS_GROUPS` | optional | promote diagnostic groups, e.g. `DeprecatedDeclaration` |
| `STRING_CATALOG_GENERATE_SYMBOLS` | `YES` | typed symbols for manually managed strings |
| `ENABLE_DEBUG_DYLIB` | default YES | needed for Previews; leave it on |

A **new** Xcode 26/27 app template sets MainActor default isolation and approachable
concurrency; existing projects keep `nonisolated` (secondary source, Donny Wals). This
project sets both explicitly, so nothing depends on template defaults.

### 5.2 Isolation plan per module

| Module | Default isolation | Why |
|---|---|---|
| `Tracker` (app), `TrackerWidgets` | `MainActor` | UI code is sequential; fewest annotations |
| `TrackerIntents` | `nonisolated` (00 §6.1, 21 §4.3) | intent and entity types are inferred nonisolated anyway; the helpers that touch the MainActor store are marked `@MainActor` |
| `TrackerIntelligence` | `nonisolated` (00 §6.1, 22 §9.1) | `@Generable` extension conformances fail in a MainActor-default module |
| `TrackerKit` | `nonisolated` (default) + NonisolatedNonsendingByDefault + InferIsolatedConformances | the store's outbox, network and codec code must run off the main actor; types are `Sendable` value types and `actor`s |

With `NonisolatedNonsendingByDefault`, a plain `nonisolated async func` in TrackerKit
runs **on the caller's actor**. Mark CPU-heavy or blocking work (JSON decoding of big
pages, image downscaling, CAR/CBOR parsing) **`@concurrent`** so it leaves the main
actor. Verified on Linux **[L]**:

```swift
public struct Flusher: Sendable {
    public init() {}
    // Runs on the caller's actor (NonisolatedNonsendingByDefault).
    public func describe(_ outbox: Outbox) async -> String { "\(await outbox.count) ops" }
    // Explicitly hops to the global concurrent executor.
    @concurrent public func hash(_ data: [UInt8]) async -> Int { data.reduce(0) { $0 &* 31 &+ Int($1) } }
}
```

### 5.3 Two pitfalls verified on Linux (design around them)

**Pitfall 1: isolated conformances.** In a MainActor-default module, a `struct X: Codable`
is `@MainActor`, and so is its `Codable` conformance. Using that conformance from
`@concurrent` or any nonisolated code fails to compile **[L]**:

```swift
struct RecordA: Codable { var name: String }            // implicitly @MainActor (default isolation)
nonisolated struct RecordB: Codable { var name: String } // opted out

enum Decode {
    @concurrent static func a(_ d: Data) async throws -> RecordA { try JSONDecoder().decode(RecordA.self, from: d) }
    //  error: main actor-isolated conformance of 'RecordA' to 'Decodable' cannot be used in @concurrent context [#IsolatedConformances]
    @concurrent static func b(_ d: Data) async throws -> RecordB { try JSONDecoder().decode(RecordB.self, from: d) }  // OK
}
```

Rule: every model, record and DTO lives in **TrackerKit** (nonisolated by default), or
carries **`nonisolated`** on the type declaration (allowed on types since Swift 6.2).

**Pitfall 2: closure isolation crashes at runtime.** A closure written in MainActor-default
code and passed to a callback parameter that is not `@Sendable` (typical of Objective-C and
Swift-5-mode APIs) is inferred as `@MainActor`, and Swift 6 inserts a **runtime executor
check**. If the API calls it on another thread, the process traps in
`dispatch_assert_queue` / `swift_task_isCurrentExecutorWithFlags`. Reproduced here: a
Swift-5-mode library stored a closure and called it from a `Thread`; the closure built in
a `-default-isolation MainActor` module crashed, and the same closure built in a
`nonisolated func` returned normally **[L]**.

Where this bites in the port: only APIs whose closure parameter is **not** `@Sendable` in the
SDK. Checked against the DocC declarations **[V doc]**: `UIColor(dynamicProvider: @escaping (UITraitCollection) -> UIColor)`
(theme tokens, §6.13), `CTFontManagerRegisterFontURLs`' `((CFArray, Bool) -> Bool)?`
registration handler (§6.12) and `BGTaskScheduler.register(forTaskWithIdentifier:using:launchHandler: @escaping (BGTask) -> Void)`
with `using: nil` have that shape. Whether each really calls the closure off the main thread is **[?]**.
**Not** this shape, because the SDK already declares the closure `@Sendable` (a closure literal
passed there is nonisolated, so touching MainActor state is a compile error instead of a crash)
**[V doc]**: the `HKObserverQuery` and `HKAnchoredObjectQuery` update handlers (`20-healthkit.md`),
`NWPathMonitor.pathUpdateHandler`, and `URLSession`'s completion handlers. Delegate callbacks
(`UNUserNotificationCenterDelegate`, `URLSessionDelegate`) are a related but different shape: a
MainActor-default delegate class gets MainActor methods, and an Objective-C caller on another
queue then trips the dynamic isolation check (SE-0423) **[?]**; make such delegates
`nonisolated` classes (or use the async delegate variants).
Fix: create these closures inside a **`nonisolated`** function or type, and hop to the
main actor explicitly (`Task { @MainActor in … }`) when you need UI state.

### 5.4 Swift 6.2 → 6.4 features worth using (Swift Evolution status checked in `swiftlang/swift-evolution`)

| Feature | Version | Use in the port | Status |
|---|---|---|---|
| Default MainActor isolation (SE-0466) | 6.2 | app targets | **[L]** |
| `nonisolated(nonsending)` by default + `@concurrent` (SE-0461) | 6.2 | TrackerKit | **[L]** |
| Isolated conformances (SE-0470) | 6.2 | `extension Model: Equatable` on MainActor types | **[L]** |
| `InlineArray` + sugar `[7 of Int]` (SE-0453, SE-0483) | 6.2 | week buckets, the hour ruler | **[L]** `public var seconds: [7 of Int] = .init(repeating: 0)` |
| `Span` / `MutableSpan` (SE-0447, SE-0467) | 6.2 | CBOR/CAR parsing in TrackerKit | from the proposals |
| `Observations` async sequence (SE-0475) | 6.2 | non-UI observers of `@Observable` state (`Element: Sendable`) | from the proposals |
| `Task.immediate` (SE-0472) | 6.2 | start optimistic writes synchronously from a button | from the proposals |
| Task names (SE-0469), raw identifiers (SE-0451), default interpolation values (SE-0477) | 6.2 | debugging | from the proposals |
| `weak let` (SE-0481) | 6.3 | `Sendable` final classes with weak back-references | from the proposals |
| Module selectors `Module::Name` (SE-0491) | 6.3 | disambiguation | **[L]** `Swift::print` |
| `@c` (SE-0495), `@inline(always)` (SE-0496), `@specialized` (SE-0460) | 6.3 | unlikely to be needed | from the proposals |
| `await` inside `defer` (SE-0493) | 6.4 | outbox flush cleanup | **[L]** |
| `withTaskCancellationShield` (SE-0504) | 6.4 | finish writing an outbox op after cancellation | **[L]** |
| `~Sendable` (SE-0518) | 6.4 | mark audited non-Sendable classes | **[L]** |
| `some P?` without parentheses (SE-0521) | 6.4 | | **[L]** |
| `@diagnose(Group, as: ignored/warning/error, reason:)` (SE-0522) | 6.4 | silence one deprecated call site | **[L]** suppressed `DeprecatedDeclaration` in one function, warned in another |
| Advanced observation tracking (`withObservationTracking(options:)`, `withContinuousObservationTracking`) (SE-0506) | 6.4 | bridging the store to non-SwiftUI consumers | from the proposals |
| Memberwise init excludes private initialized properties (SE-0502) | 6.4 | interacts with the `@State` macro note | from the proposals |
| Discardable-result warning for throwing `Task {}` (SE-0520) | 6.4 | catch ignored errors in `Task { try … }` | from the proposals |
| `anyAppleOS` availability (`@available(anyAppleOS 27, *)`, `#if os(anyAppleOS)`) | 6.4 | not needed for an iOS-only target; versions start at 26.0 | **[L]** compiles |
| `UniqueBox`, `UniqueArray`, `Iterable`, `Ref`/`MutableRef`, borrow/mutate accessors | 6.4 | not needed | from the proposals |

The `@diagnose` syntax, verified **[L]**:

```swift
@diagnose(DeprecatedDeclaration, as: ignored, reason: "migration shim")
func useLegacy() -> Int { legacy() }
```

The `defer` + shield combination, verified **[L]**:

```swift
public func flush(_ outbox: Outbox, send: @Sendable (String) async throws -> Void) async throws {
    defer {
        await withTaskCancellationShield {
            await outbox.enqueue("flush-finished")
        }
    }
    try await send("ops")
}
```

---

## 6. SwiftUI for the port: verified APIs and patterns

The snippets use only signatures confirmed in the DocC data. They have **not** been
compiled (SwiftUI isn't available on Linux). Treat them as API-accurate sketches.
Type names (`AppStore`, `Router`, `Palette`, `TrackerLabel`) follow `02-store.md` and
`10-design-system.md`.

### 6.1 App skeleton, `@Observable`, `@Environment`, `@Bindable`, the `@State` macro

```swift
import SwiftUI
import TrackerKit

@main
struct TrackerApp: App {
    // Xcode 27 @State macro: the initial value expression runs once per view lifetime. [RN][V27 doc State()]
    @State private var store = AppStore.live()
    @State private var router = Router()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)          // @Observable class → Environment(_:) init [Vold]
                .environment(router)
                .task { await store.start() }
        }
    }
}

// `nonisolated`: without it, MainActor default isolation makes these conformances
// (Hashable, Identifiable, CaseIterable) MainActor-isolated, so they cannot be used from
// nonisolated code or for a Sendable-constrained generic parameter (§5.3 pitfall 1) [L].
nonisolated enum Place: String, Hashable, CaseIterable, Sendable { case home, trackers, friends, you }

nonisolated enum Route: Hashable, Sendable {
    case tracker(uri: String)
    case checkin(id: String)
    case profile(did: String)
    case settings
}

nonisolated enum SheetRoute: Identifiable, Hashable, Sendable {
    case newTracker
    case quickLog(trackerURI: String)
    var id: Self { self }
}

@Observable
final class Router {        // @MainActor by SWIFT_DEFAULT_ACTOR_ISOLATION, hence Sendable
    var place: Place = .home
    var homePath: [Route] = []
    var trackersPath: [Route] = []
    var friendsPath: [Route] = []
    var youPath: [Route] = []
    var sheet: SheetRoute?
}

struct TrackerNameField: View {
    @Bindable var draft: TrackerDraft            // an @Observable class owned elsewhere
    var body: some View {
        TextField("Name", text: $draft.name)
            .textFieldStyle(.bordered)           // [V27]; .roundedBorder/.squareBorder are soft-deprecated [RN]
    }
}
```

Rules:

- **Names are illustrative.** `11-screens-home-checkin.md` §1.2 is binding for the shell:
  `AppRouter` with `selectedTab: Place`, `AppRoute`, a `FlowRoute` presented as a
  `fullScreenCover`, and on iPad the sidebar beside the same tab view (`AppShell`, C-14)
  instead of `.sidebarAdaptable` or a `NavigationSplitView`. If you keep doc 11's `paths: [Place: NavigationPath]`, note that
  `$router.paths[.home, default: NavigationPath()]` does **not** compile (a key-path subscript
  index must be `Hashable`, and the `default:` autoclosure is not) **[L]**; bind it with
  `Binding(get:set:)` or keep one stored path per tab as here.
- **The composition root, and several accounts (P9.1).** `AppStore.live()` above is 00
  §3.15's `AppContainer` (02 wires it, 23 owns the App): built once by
  `AppContainer.live()`, its observable members put in the environment, and kept for the
  life of the process. An account switch never replaces it or any of its `let`s (02's
  C-127). A switch (`AuthSession.switchAccount`), an account added at sign-in and a
  sign-out that carries on all end in `StoreSignOut.switchStores(to:)`, which rebinds the
  same stores to the next DID in process: no reload, no new scene, no `.id(did)` on the
  root view (that would rebuild the view tree the rebind keeps). The shell then starts over
  by 11's C-197 (overlays closed, paths emptied, Home). `AppContainer.live()` sets
  `signOut.leaving` (02 §3.10), the one sink through which 21 and 25 (with 20) act on the
  account left. Tokens are one Keychain item per DID plus the active pointer
  (`KeychainTokenStore`, 03 §3.4; 00 §2's row), in the App Group's access group with only
  the application-groups entitlement (00 C-17), which the extensions share. The widget and
  the intents act as the active account only (21's C-222: in the app they read the
  store's `did`, outside it the widget snapshot's, which only ever holds the active
  account); the accounts list (public fields only) is in the app's `KeyValueStore` under
  `tracker-accounts` (03 §2.2a). Nothing in `project.yml` changes for it.
- `@Environment(Router.self) private var router` reads an `@Observable` object
  (`init(_ objectType:)`, iOS 17 **[Vold]**). To get bindings from it, declare a local
  `@Bindable var router = router` inside `body`, before the views that need `$router.…`.
- **`@State` macro (Xcode 27).** Either give a default **or** assign it in `init`, never both.
  The release-notes example that no longer compiles:
  ```swift
  struct StickerPageView: View {
      @State private var page = StickerPage()
      let title: String
      init(title: String) {
          self.page = StickerPage(title: title)   // error with the @State macro
          self.title = title
      }
  }
  // Fix: `@State private var page: StickerPage` (no initial value), then assign in init.
  ```
  When every stored member is `private`, assign them explicitly in your own `init` (the
  synthesized private memberwise init is gone). Never stack `@State` with another wrapper.
- `@Observable` classes in **TrackerKit** (nonisolated module) are **not** `Sendable`.
  Either mark them `@MainActor` (the store facade the UI observes) or keep the mutable
  state in an `actor` and publish snapshots to a MainActor `@Observable`.
- `@Entry` environment keys: give them value-type or `nil` defaults. Since 27 the macro
  warns about class instances and closures as defaults **[RN]**.

### 6.2 `TabView` with `Tab` (four places)

```swift
struct RootView: View {
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.place) {
            Tab("Home", systemImage: "sun.horizon", value: Place.home) {
                NavigationStack(path: $router.homePath) { HomeScreen().withRoutes() }
            }
            Tab("Trackers", systemImage: "square.grid.2x2", value: Place.trackers) {
                NavigationStack(path: $router.trackersPath) { TrackersScreen().withRoutes() }
            }
            Tab("Friends", systemImage: "person.2", value: Place.friends) {
                NavigationStack(path: $router.friendsPath) { FriendsScreen().withRoutes() }
            }
            Tab("You", systemImage: "person.crop.circle", value: Place.you) {
                NavigationStack(path: $router.youPath) { YouScreen().withRoutes() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)        // tab bar on iPhone, sidebar-capable on iPad [Vold]
        .tabBarMinimizeBehavior(.onScrollDown)  // [V26]; values .automatic/.never/.onScrollDown/.onScrollUp; iPhone only
        .sheet(item: $router.sheet) { SheetHost(sheet: $0) }
    }
}
```

Verified API surface:

- `Tab` initializers **[Vold]**: `init(_:systemImage:value:content:)`,
  `init(_:systemImage:value:role:content:)`, `init(_:image:value:content:)`,
  `init(value:role:content:label:)`, and others.
- `TabRole.search` **[Vold, iOS 18]**: the search tab replaces the tab bar with a search field.
  `TabRole.prominent` **[V27]**: the SwiftUI updates page says it places the tab "in a
  separate, trailing position of the tab bar"; the symbol page says "only one tab can receive
  the prominent treatment", and that without an explicit `.prominent` tab a `.search` tab
  "may receive the prominent visual treatment by default". Concept D has no prominent or
  search tab, so neither role is needed.
- `tabViewBottomAccessory(content:)` **[V26]** and `tabViewBottomAccessory(isEnabled:content:)`
  (iOS **26.1**, fine with a 27.0 target) **[V doc]**, plus `TabViewBottomAccessoryPlacement`
  **[V26]**. This could host the running-clock strip above the tab bar (the web's
  `app/RunningClock.jsx`, which sits there on a phone).
- **27 pitfall:** never set `place` to a tab that is not currently in the `TabView`. It may
  crash **[RN]**.
- Concept D's spec (§4) switches to a sidebar at 1000 pt. `.sidebarAdaptable` follows the
  size class, not a fixed width. If the spec's breakpoint is binding, switch layout
  explicitly from the available width (`onGeometryChange`) instead. That is a design
  decision for `10-design-system.md`.

### 6.3 `NavigationStack` and `navigationDestination`

```swift
extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in        // destination is @ContentBuilder [V27 decl]
            switch route {
            case .tracker(let uri): TrackerScreen(uri: uri)
            case .checkin(let id):  CheckinFlow(id: id)
            case .profile(let did): ProfileScreen(did: did)
            case .settings:         SettingsScreen()
            }
        }
    }
}
```

- `navigationDestination(for:destination:)` and `navigationDestination(item:destination:)`
  (`Binding<D?>`, `D: Hashable`) **[Vold]**. Declare destinations on the stack root, not inside lazy containers.
- **How screens move** is now fixed by the web (spec §3.5 since P7.4,
  `app/pageTransition.js#transitionFor`, drawn with the View Transitions API, which is not
  ported): a page further in is a `NavigationStack` push and Back its pop, a flow rises from
  the bottom and falls away (the `fullScreenCover`'s own presentation), another place is the
  `TabView`'s switch and never a slide, and the same screen doesn't move. 10 §5.5 maps every
  kind and owns the step slide. So no zoom transition from a card into the check-in: the
  zoom APIs (`.matchedTransitionSource(id:in:)` on the source,
  `.navigationTransition(.zoom(sourceID:in:))` on the destination **[Vold, iOS 18]**) would
  draw a second motion for what the web draws as a rise.
- `NavigationView` and `navigationBarTitle(_:)` are deprecated (27.2 SDK). Use
  `NavigationStack` / `NavigationSplitView` and `navigationTitle(_:)` **[V doc]**.

### 6.4 Toolbars (iOS 26 glass toolbars, iOS 27 priorities)

```swift
TrackerScreen(uri: uri)
    .navigationTitle(tracker.name)
    .toolbar {
        ToolbarItem(placement: .topBarPinnedTrailing) {          // [V27] stays put; overflows only when search is active
            ShareLink(item: tracker.shareURL)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Edit", systemImage: "pencil") { router.sheet = .newTracker }
        }
        .visibilityPriority(.high)                               // [V27] ToolbarContent modifier; .automatic/.low/.high
        ToolbarSpacer(.fixed, placement: .topBarTrailing)        // [V26] init(_:placement:), SpacerSizing .fixed/.flexible
        ToolbarOverflowMenu {                                    // [V27] always in the overflow menu
            Button("Archive", systemImage: "archivebox") { /* … */ }
            Button("Delete", systemImage: "trash", role: .destructive) { /* … */ }
        }
    }
    .toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)   // [V27]
```

- `toolbarMinimizationBehavior(_:for:)` **[V27]** takes `ToolbarMinimizationBehavior`
  (`.automatic` / `.never` / `.onScrollDown` / `.onScrollUp`). "The supported placement is
  `navigationBar`". It **replaced** the beta-only `toolbarMinimizeBehavior`, which no longer
  exists in the SDK docs **[RN: "This modifier replaces toolbarMinimizeBehavior"]**. Also
  available: `toolbarMinimizationRestoration(_:for:)` (`.automatic` / `.atScrollEdge`) and
  `toolbarMinimizationSafeAreaAdjustment(_:for:)` (`.automatic` / `.enabled` / `.disabled`)
  **[V27]**.
- `toolbarOverflowMenu(content:)` **[V27]** is the same thing as a `View` modifier (its
  `content` is also a `@ContentBuilder`), for use outside a `.toolbar { }` block.
- Status bar: `.toolbarColorScheme(.dark, for: .statusBar)` and
  `.toolbarVisibility(.hidden, for: .statusBar)` work from iOS 27 **[RN]**. The modifiers are
  older (iOS 16 / 18); what is new is the `ToolbarPlacement.statusBar` placement **[V27]**. The dark
  check-in hero (10-design-system §3.1) can set the status bar this way instead of forcing
  a color scheme.
- 27.1 "vertical bar" (iPhone Duo): `toolbarVerticalBehavior(_:)` (`.automatic` / `.disabled`),
  `\.toolbarVerticalEdge`, `axisBehavior(_:)` with `ToolbarItemAxisBehavior`
  (`.automatic` / `.horizontalOnly` / `.verticalPreferred`), and
  `toolbarVerticalCompressionBehavior(_:)` **[V27.1]**.

### 6.5 Sheets, dialogs and alerts

```swift
struct SheetHost: View {
    let sheet: SheetRoute
    var body: some View {
        switch sheet {
        case .quickLog(let uri):
            QuickLogSheet(trackerURI: uri)
                .presentationDetents([.height(280), .medium, .large])          // [Vold]
                .presentationDragIndicator(.visible)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
        case .newTracker:
            NewTrackerFlow()
                .presentationSizing(.page)                                     // [Vold, iOS 18]
                .interactiveDismissDisabled(true)
        }
    }
}
```

- The `.newTracker` case only illustrates `.presentationSizing(.page)`. New tracker is a flow:
  11 §1.2 presents it as a `FlowRoute` in a `fullScreenCover`, which is the rise and fall
  spec §3.5 gives every flow (10 §5.5).
- `PresentationDetent`: `.medium`, `.large`, `.fraction(_:)`, `.height(_:)`, `.custom(_:)`;
  `presentationDetents(_:selection:)` takes a `Binding<PresentationDetent>` **[Vold]**.
- iOS 26 sheets render as Liquid Glass at partial detents. Don't set
  `presentationBackground` unless the design requires an opaque paper sheet; doing so
  removes the glass.
- **iOS 27 cross-fade sheet:** add `.navigationTransition(.crossFade)` to the sheet's
  content (`CrossFadeNavigationTransition`) **[V27]**.
- **Remember (27):** control-styling environment values reset inside sheets **[RN]**.

Item-driven dialogs and alerts. They are new in the iOS 27 SDK but back-deploy to iOS 15
because they are `@export(implementation)`, so any deployment target can use them
**[V27 decl][RN]**:

```swift
struct TrackerMoreMenu: View {
    @Environment(AppStore.self) private var store
    @State private var pendingDelete: TrackerSummary?
    @State private var failure: StoreFailure?            // struct StoreFailure: LocalizedError
    let tracker: TrackerSummary

    var body: some View {
        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = tracker }
            // confirmationDialog(_ title: Text, item: Binding<T?>, titleVisibility:, actions: (T) -> A)
            .confirmationDialog(Text("Delete tracker?"), item: $pendingDelete, titleVisibility: .visible) { t in
                Button("Delete \(t.name) and its \(t.entryCount) entries", role: .destructive) {
                    Task { failure = await store.delete(t.uri) }          // returns StoreFailure?
                }
            }
            // alert(error: Binding<E?>, actions: () -> A) where E: LocalizedError — title = errorDescription
            .alert(error: $failure) {
                Button("OK", role: .cancel) {}
            }
    }
}
```

Also verified: `alert(_ title: Text, item:actions:)`, `alert(_ titleKey: LocalizedStringKey, item:actions:message:)`,
`alert(error:actions:message:)` (actions and message receive `E`), and
`confirmationDialog(_:item:titleVisibility:actions:message:)`. `actionSheet` and
`alert(isPresented:content:)` (the old `Alert` type) are deprecated in the 27.2 SDK **[V doc]**.

### 6.6 Liquid Glass (iOS 26 APIs; the iOS 27 "refreshed look" is automatic)

Verified declarations **[V26]**:

```swift
nonisolated func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View
@MainActor @preconcurrency struct GlassEffectContainer<Content: View>   // init(spacing:content:)
struct Glass { static var regular, clear, identity; func tint(_:) -> Glass; func interactive(_ isEnabled: Bool = true) -> Glass }
nonisolated func glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View
@MainActor func glassEffectUnion(id: (some Hashable & Sendable)?, namespace: Namespace.ID) -> some View
@MainActor func glassEffectTransition(_ transition: GlassEffectTransition) -> some View   // .matchedGeometry / .materialize / .identity
PrimitiveButtonStyle: .glass (nonisolated), .glassProminent (@MainActor), .glass(_ glass: Glass)   // GlassButtonStyle(_:) is iOS 26.1
nonisolated func scrollEdgeEffectStyle(_ style: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View  // .automatic/.hard/.soft
@MainActor func backgroundExtensionEffect() -> some View
```

Check-in controls as a morphing glass group:

```swift
struct CheckinControls: View {
    @Namespace private var glassNS
    @State private var showNote = false
    let onSkip: () -> Void, onDone: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 16) {
                Button("Skip", systemImage: "forward", action: onSkip)
                    .buttonStyle(.glass)
                if showNote {
                    Label("Note", systemImage: "square.and.pencil")
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .glassEffectID("note", in: glassNS)              // id must be Hashable & Sendable
                }
                Button("Done", systemImage: "checkmark", action: onDone)
                    .buttonStyle(.glassProminent)
            }
        }
        .animation(.smooth, value: showNote)
    }
}
```

Guidance:

- Glass belongs to the **controls and navigation layer** that floats over content (bars,
  the check-in action row, the clock strip). Never use it on content such as cards, rows
  or charts; Concept D's paper surfaces stay opaque tokens.
- The system already gives `TabView`, `NavigationStack` bars, toolbars, sheets, menus and
  `.glass` buttons the look. Build with the 27 SDK to get the 2027 refresh; no code changes
  are needed **[WWDC26-269]**. Custom glass elements marked `.interactive()` (`Glass.interactive(_:)`,
  iOS 26 **[V26]**) respond to touch; WWDC26-269 adds that on macOS 27 they now respond to
  clicks "like on iOS".
- Group nearby glass views in **one** `GlassEffectContainer`. Glass can't sample other
  glass, and the container is also the performance path.
- Tint (`.tint(_:)`) only to convey meaning, such as the tracker's label colour on a
  prominent action. Status is never a colour (CLAUDE.md conventions).
- Reduce Transparency / Increase Contrast are handled by the system material. Test them
  with the canvas's new "Color Scheme Contrast" override (Xcode 27 Previews **[RN]**).
- `ConcentricRectangle` **[V26]** and `GeometryProxy.concentricCornerRadii` **[V27]** match
  corner radii to the container (sheet, device corners).

**Scroll edges: what 10 §6.5 rests on, to check on the Mac** (web `7ad3c23`, #176). 10
draws its own fades: `.scrollEdges(_:)`, a mask on a box that scrolls inside a page, and
`ScrollFoot`'s fade above a bar placed with `.scrollFoot(…)`. Both are measured with
`onScrollGeometryChange`. Neither sets nor wraps `scrollEdgeEffectStyle(_:for:)`, which
stays at `.automatic` for the native chrome (the tab bar and its bottom accessory,
navigation bars, toolbars). The declarations, from Apple's DocC JSON fetched 2026-12-18
(none deprecated):

```swift
nonisolated func onScrollGeometryChange<T>(for type: T.Type, of transform: @escaping (ScrollGeometry) -> T,
    action: @escaping (T, T) -> Void) -> some View where T : Equatable              // [Vold] iOS 18
struct ScrollGeometry   // Equatable, Sendable; contentOffset: CGPoint, contentSize: CGSize,
                        // contentInsets: EdgeInsets, containerSize: CGSize, visibleRect and bounds: CGRect   [Vold] iOS 18
nonisolated func scrollIndicatorsFlash(onAppear: Bool) -> some View                 // [Vold] iOS 17
nonisolated func scrollIndicatorsFlash(trigger value: some Equatable) -> some View  // [Vold] iOS 17
nonisolated func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol = .local,
    perform action: @escaping (HoverPhase) -> Void) -> some View                     // [Vold] iOS 17
@frozen enum HoverPhase   // .active(CGPoint), .ended                                   [Vold] iOS 16
nonisolated func safeAreaInset<V>(edge: VerticalEdge, alignment: HorizontalAlignment = .center,
    spacing: CGFloat? = nil, @ContentBuilder content: () -> V) -> some View where V : View   // [Vold] iOS 15
nonisolated func safeAreaBar(edge: VerticalEdge, alignment: HorizontalAlignment = .center,
    spacing: CGFloat? = nil, @ContentBuilder content: () -> some View) -> some View  // [V26] not used
nonisolated func scrollEdgeEffectHidden(_ hidden: Bool = true, for edges: Edge.Set = .all) -> some View   // [V26] not used
nonisolated func mask<Mask>(alignment: Alignment = .center, @ContentBuilder _ mask: () -> Mask) -> some View
    where Mask : View                                                               // [Vold] iOS 15
class var coalesced: GCKeyboard? { get }   // GameController [Vold] iOS 14; GCKeyboardDidConnect and
                                           // GCKeyboardDidDisconnect post on the main thread
```

What the docs say that 10 leans on. `onScrollGeometryChange` runs its action only when the
transformed value changes (the web's "writes only when the answer changes", 10 §6.5), and neither
closure is `@Sendable`. With several scroll views below the modifier, only the first calls
back and a runtime issue is logged. `contentOffset` "may extend before zero or beyond the
content size when the content insets of the scroll view are non-zero or when rubber
banding"; `contentInsets` added to `contentSize` give the whole scrollable space;
`containerSize` is the scroll view's own size. Only indicators configured to be visible
flash, so a page that flashes keeps its indicators (`.scrollIndicators(.hidden)` leaves
nothing to flash), and `trigger:` flashes every scroll view inside the modified view.
`safeAreaBar` "extends the edge effect of any scroll views affected by the inset safe
area"; `safeAreaInset`'s page says only that it adjusts the safe area.

Check on a device with the 27 SDK, each **[?]**:

1. **Offsets.** 10 reads a box's position as `contentOffset + contentInsets.top`
   (`.leading` sideways), its length as `contentSize` plus both insets, and a foot's bar
   top as `contentOffset.y + containerSize.height − contentInsets.bottom`. So it assumes
   UIKit's origin (`contentOffset.y == −contentInsets.top` at rest at the top), insets that
   hold the safe area and a `.safeAreaInset` bar's height, and a `containerSize` that runs
   on under that bar. Check that a sheet's body (10 §9.7) and the Ledger (10 §9.9) at rest
   at their start show no start fade, and at their end no end fade; and that a page with a
   foot shows its fade only while rows run on under the bar, and none at its end. Check a
   bounce too: `ScrollEdgeState.box` holds the position to the scroll range (10 §6.5), so
   a pull past a box's top shows no start fade while it bounces, and a box whose content
   fits shows none; check that the offsets do run before zero there, as DocC says.
2. **A `List` or a `Form`**, a scroll view the system builds: the modifier reads its
   geometry with the same origin (11 §7.1's check-in setup, "a `Form`/scroll of
   sections", with its Save bar).
3. **Nested scroll views.** `.scrollFoot` on a page's `ScrollView` that holds a sideways
   one with its own `.scrollEdges(.horizontal)` (12's game tracker page: its foot, 12
   §7.4, and the scorecard, 12 §8.4): each modifier reads its own scroll view, and no
   runtime issue is logged.
4. **`scrollIndicatorsFlash`** stands in for the web's flow arrow: `.scrollFoot(hint:)`
   flashes on appear when there is a hint and again when the hint changes (the steps of
   New tracker, first run and Start something together). Check that the indicator
   flashes when a step opens with content under the foot, and what it does when the step
   fits (the web's arrow needs more than 16 px hidden). A step holding a sideways
   scroller would flash that one too.
5. **`onContinuousHover`** (10 §9.4, `StarRating`): an iPad pointer gives
   `.active(location)` in `.local` space, the space of the row's
   `.onTapGesture(coordinateSpace: .local)`, and `.ended` when it leaves; touch never
   fires it. Check too whether an Apple Pencil hovering over the row fires it: the web
   previews for a mouse only (`pointerType === 'mouse'`, `StarRating.jsx`).
6. **The system's edge effect beside 10's bars.** Concept D's foots are
   `.safeAreaInset(edge: .bottom, spacing: 0)`, not `safeAreaBar`, so 10 assumes the
   system draws no edge effect at a foot's top edge and the drawn 32 pt fade is the only
   one. Check it on a page whose tab bar is hidden (the tracker page's foot, 11 §2.3).
   Then with the tab bar showing: 11 §7.1's and 12 §10.3's Save bars sit above it as
   `.safeAreaInset` bars. Check where the tab bar's edge effect is drawn: at the tab
   bar's top, under the opaque Save, or at the top of the bottom safe area, beside the
   drawn fade. 11 §2.3's default is to accept what the system draws there; if it doubles
   the fade, `scrollEdgeEffectHidden(_:for:)` exists, and using it is 10 §6.5's call.
7. **A mask over the focus effect.** 10 lifts every fade and mask while a hardware
   keyboard is connected (11 reads `GCKeyboard.coalesced`), on the grounds that a
   `.mask` would dim the system's focus effect, drawn in the view's own layer, and that
   SwiftUI gives a container no reading of focus inside it. Check whether a mask dims
   the focus effect.

### 6.7 Lists, reordering and swipe actions (iOS 27)

```swift
List {
    ForEach(store.trackers) { t in TrackerRow(t) }
        .reorderable()                                   // DynamicViewContent.reorderable() [V27]
}
.reorderContainer(for: TrackerSummary.self) { difference in   // requires Item: Identifiable, Item.ID: Sendable [V27]
    store.applyOrder(difference)
}

// ScrollView + LazyVStack rows get List-like swipe coordination.
// (`dimmed` is a @State Bool of the enclosing view; `store.delete` is the same async call as §6.5.)
ScrollView {
    LazyVStack {
        ForEach(entries) { e in
            EntryLine(e)
                .swipeActions(edge: .trailing) {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { _ = await store.delete(e.uri) }
                    }
                } onPresentationChanged: { revealed in dimmed = revealed }   // [V27] new overload
        }
    }
}
.swipeActionsContainer()                                 // [V27] one open row at a time, scroll dismisses
```

`ReorderDifference<ItemID, CollectionID>` **[V27]** has `sources: [ItemID]` (the order of
the array is not documented **[unverified]**) and `destination.position`, a `@frozen enum
Position` with cases `.before(ItemID)` and `.end`; `destination` also carries
`collectionID`. A generic apply that tolerates concurrent sync changes (the doc's stated
intent; compiled and run on Linux against a stub of these types **[L]**):

```swift
extension Array where Element: Identifiable {
    mutating func apply(_ d: ReorderDifference<Element.ID, ReorderableSingleCollectionIdentifier>) {
        let moving = Set(d.sources)
        let moved = d.sources.compactMap { id in first { $0.id == id } }
        removeAll { moving.contains($0.id) }
        switch d.destination.position {
        case .before(let anchor): insert(contentsOf: moved, at: firstIndex { $0.id == anchor } ?? endIndex)
        case .end:                append(contentsOf: moved)
        }
    }
}
```

For the folder and nav-order editors in Settings, this replaces the web's drag handles.
Multi-collection reordering (moving trackers between folders) uses
`reorderable(collectionID:)` plus `reorderContainer(for:in:isEnabled:move:)` **[V27]**.

### 6.8 Swift Charts (no new Charts APIs in iOS 27; Chart3D was iOS 26)

Apple's "Swift Charts updates" page lists nothing after June 2025 (Chart3D, SurfacePlot)
**[V doc]**. Marks are `@MainActor @preconcurrency struct`s with `nonisolated init`s **[V doc]**.
One iOS 27 detail from the release notes: `_ConditionalContent`'s `ChartContent` conformance
(an `if` inside `Chart { }`, as in `DailyBars`) is "only available in 27.0 or newer"; with
this project's 27.0 deployment target that is fine **[RN]**.

```swift
import Charts

struct DailyBars: View {                         // number/time trackers: one bar per local day
    struct Day: Identifiable { let id: Date; let value: Double }
    let days: [Day]
    let goal: Double?

    var body: some View {
        Chart {
            ForEach(days) { d in
                BarMark(x: .value("Day", d.id, unit: .day), y: .value("Total", d.value))
                    .foregroundStyle(Palette.ink)
                    .cornerRadius(3)
            }
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Palette.ink)
                    .annotation(position: .top, alignment: .leading) {
                        Text("Goal \(goal, format: .number)").font(.caption2)
                    }
            }
        }
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
        .chartYAxis(.hidden)
        .frame(height: 120)
    }
}

struct TrendLine: View {                         // reach/mean goals, dataset field series
    let points: [(date: Date, value: Double, series: String)]
    var body: some View {
        Chart(points, id: \.date) { p in
            LineMark(x: .value("Date", p.date), y: .value("Value", p.value), series: .value("Series", p.series))
                .interpolationMethod(.monotone)
                .symbol(.circle)
        }
    }
}

struct ChoiceDistribution: View {                // list "choice" distribution (analytics.distributionByChoice)
    let slices: [(label: String, count: Int)]
    var body: some View {
        Chart(slices, id: \.label) { s in
            SectorMark(angle: .value("Count", s.count), innerRadius: .ratio(0.62), angularInset: 1.5)  // [Vold] iOS 17
                .foregroundStyle(by: .value("Choice", s.label))
                .cornerRadius(3)
        }
        .chartLegend(position: .bottom)
    }
}
```

Verified initializers: `SectorMark(angle:innerRadius:outerRadius:angularInset:)` (iOS 17),
`LineMark(x:y:series:)`, and `BarMark(x:y:width:height:stacking:)`, which takes a date with
`unit:` through `PlottableValue.value(_:_:unit:calendar:)` (`calendar` defaults to `nil`) **[Vold]**.
`AxisMarks(values:)` has both a `content: () -> Content` and a `(AxisValue) -> Content`
overload, so the parameterless closure in `DailyBars` is valid **[Vold]**. For tracker label colours,
map labels with `.chartForegroundStyleScale(...)` and keep the series in the label
palette (10-design-system). Add `.accessibilityLabel` / `.accessibilityValue` to marks, or
an `AXChartDescriptorRepresentable` through `.accessibilityChartDescriptor(_:)` (VoiceOver
audio graphs).

### 6.9 Sign-in: `WebAuthenticationSession` (SwiftUI environment) for the BFF OAuth flow

The flow is specified in `03-services.md` §2.5 (as built, S0.5): `GET
/oauth/login?handle=…&redirect_uri=<TrackerOAuthCallbackURL>` returns `authUrl`, the app
presents it, and the BFF 307s to that address with `?session=&did=`. The address is one of
two kinds, each listed exactly on the backend: a claimed https address in
`NATIVE_HTTPS_REDIRECTS` (e.g. `https://<frontend>/oauth/native`), the one to use, or the
scheme `to.atpota.tracker://oauth/callback` in `NATIVE_REDIRECT_URIS`, the fallback, for
which the backend forces the account's consent page (`prompt=consent`) and refuses an
account whose server can't show one (400 `NATIVE_CONSENT_UNSUPPORTED`). 03 §3.2's
`AppConfig.nativeCallback` reads `TrackerOAuthCallbackURL` as `.https(host:path:)` or
`.customScheme("to.atpota.tracker")` (C-135). Until the owner picks the https address
(03's I-61), every build uses the scheme default (00 §1.4).

The store side is fixed by `03-services.md` §3.4: `@MainActor @Observable final class
AuthSession` with `login(_ handle: String, redirectPath: String? = nil) async`
(resolveAuthURL → `web.authenticate` → `client.completeSignIn`; a cancel sets
`authError = "access_denied"`, which is `private(set)`; a trip that comes back as another
account adds it and swaps the stores to it), built with `init(client:web: any
WebAuthenticator, kv:coordinator:)`. The view only calls `login`; the web sheet hides behind
doc 03's `WebAuthenticator` protocol (`@MainActor func authenticate(url: URL, callback:
NativeCallback) async throws -> URL`, cancel → `WebAuthError.cancelled`). Doc 03 implements
it with `ASWebAuthenticationSession` (`ASWebAuthenticator`, both kinds). The SwiftUI
environment value below is an alternative implementation, but it only exists inside a view,
so `AuthSession` would have to receive it after launch; keep doc 03's choice unless that
changes.

```swift
import AuthenticationServices
import SwiftUI
import TrackerKit

struct SignInButton: View {
    @Environment(AuthSession.self) private var auth                 // however 02-store injects it
    let handle: String

    var body: some View {
        Button("Sign in") {
            Task { await auth.login(handle) }                        // MainActor (default isolation); never throws
        }
    }
}

// Alternative WebAuthenticator over SwiftUI's environment value (WebAuthenticationSession is
// a @MainActor, Sendable struct [V doc], so this struct satisfies WebAuthenticator: Sendable).
struct SwiftUIWebAuthenticator: WebAuthenticator {
    let session: WebAuthenticationSession                            // @Environment(\.webAuthenticationSession), iOS 16.4
    @MainActor func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
        let cb: ASWebAuthenticationSession.Callback = switch callback {   // [iOS 17.4]
        case .https(let host, let path): .https(host: host, path: path)   // the host an associated domain (below)
        case .customScheme(let scheme): .customScheme(scheme)             // the fallback, "to.atpota.tracker"
        }
        do {
            return try await session.authenticate(
                using: url,
                callback: cb,
                preferredBrowserSession: .shared,                    // reuse PDS cookies; .ephemeral to isolate
                additionalHeaderFields: [:])
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            throw WebAuthError.cancelled                             // that the SwiftUI value throws this error type is [unverified]
        }
    }
}
```

- Signature **[V decl]**: `@MainActor func authenticate(using url: URL, callback: ASWebAuthenticationSession.Callback, preferredBrowserSession: WebAuthenticationSession.BrowserSession? = nil, additionalHeaderFields: [String: String]) async throws -> URL`
  (iOS 17.4). **The older `authenticate(using:callbackURLScheme:preferredBrowserSession:)` is deprecated in the 27.2 SDK**
  ("Use `authenticate(using:callback:preferredBrowserSession:additionalHeaderFields:)`") **[V doc]**.
- `Callback.customScheme(_:)` or `Callback.https(host:path:)`. For `https`, "the host must
  be a member of a domain associated with the app" (Associated Domains entitlement) **[V doc]**.
  An https callback avoids the custom-scheme hijack risk (any app can claim a scheme, which
  is why the backend forces the consent page for one), so it is the one to use (S0.5). It
  needs `com.apple.developer.associated-domains` plus an `apple-app-site-association` file
  on that host naming the Team ID and the bundle id. The backend's notes say the service is
  `webcredentials:<host>`; that comes from Apple's error text, not its docs, and is
  **[unverified]** (backend O4). S0.6's first Mac build checks it: an `.https` callback
  reaches the app with the domain and file I-61 names; until then this spec states
  no service and `project.yml` adds no Associated Domains entitlement (00 §1.3 edit 9;
  I-100).
- **Never under `applinks`.** The callback's path is never an `applinks` path in the AASA,
  so a session that someone else's sign-in sends there opens in the person's own browser,
  not the app (backend O1). When I-7 adds `applinks:$(TRACKER_WEB_HOST)`, it claims only
  I-7's paths (`/s`, `/profile/*`, `/space/*`), never the callback's. On the web app's own
  host only the exact address is native: a variant still passes as a web redirect, which is
  harmless only while that path is never `applinks` and the web page there never takes
  `?session=` without its nonce (03 §2.5).
- The host, the path, the AASA file and the Team ID are the owner's (03's I-61,
  default a path on the web app's own host); the release xcconfig then sets
  `TRACKER_OAUTH_CALLBACK_URL` to that address, character for character the backend's
  entry (no query, no trailing `/` it lacks: the backend never normalises it).
- A custom callback scheme used only by `ASWebAuthenticationSession` does not need
  `CFBundleURLTypes` **[?]**. Don't register it (00 C-15, for the fallback and for
  development builds): with no URL type, only the
  `ASWebAuthenticationSession` that started the sign-in receives the callback, which is
  the native form of the protection the web added in P6.19 (it takes a returned
  `?session=&did=` only with the one-time `?signin=` nonce it wrote before leaving,
  `oauth-client-backend.js#claimPendingSignIn`), and every other URL the app receives (a
  universal link, a user activity) has `session`, `did`, `signin` and `error` stripped
  unread, as the web's `CALLBACK_PARAMS` (00 I-10, 03 §2.5). Deep links come through
  universal links (I-7), not the custom scheme.
- Concurrency: `WebAuthenticationSession` is a `@MainActor` struct. Call it from a MainActor
  `Task`; don't pass it into `@concurrent` code.

### 6.10 `PhotosPicker` (list composer, up to 4 images; profile avatar and banner)

```swift
import PhotosUI

struct ComposerImages: View {
    @State private var picks: [PhotosPickerItem] = []
    @Binding var attachments: [PreparedImage]       // TrackerKit value type (Sendable)

    var body: some View {
        PhotosPicker(selection: $picks, maxSelectionCount: 4, matching: .images,
                     preferredItemEncoding: .compatible) {
            Label("Add photos", systemImage: "photo.on.rectangle")        // label closure is @Sendable: keep it static
        }
        .onChange(of: picks) { _, items in
            Task { attachments = await ImagePrep.prepare(items) }
        }
    }
}

enum ImagePrep {
    // loadTransferable returns `sending T?`, so the Data can cross into @concurrent work.
    static func prepare(_ items: [PhotosPickerItem]) async -> [PreparedImage] {
        var out: [PreparedImage] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            if let img = await downscale(data) { out.append(img) }       // ≤2048 px JPEG, ≤1 MB (CLAUDE.md "images")
        }
        return out
    }
    @concurrent nonisolated static func downscale(_ data: Data) async -> PreparedImage? {
        nil   // ImageIO thumbnail (CGImageSourceCreateThumbnailAtIndex) → JPEG; returns nil on failure
    }
}
```

Verified **[Vold]**: `PhotosPicker.init(selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, label: @Sendable () -> Label)`;
`func loadTransferable<T: Transferable>(type: T.Type) async throws -> sending T?`;
the modifier form `photosPicker(isPresented:selection:matching:preferredItemEncoding:)`. No
photo-library permission or usage string is needed. PhotoKit 27 deprecates
`PHAssetResource.originalFilename` in favour of the nullable `filename`, which only
matters if you go below `PhotosPicker` **[RN]**.

### 6.11 Haptics: `sensoryFeedback`

```swift
CheckinCard(…)
    .sensoryFeedback(.success, trigger: session.answeredCount)          // sensoryFeedback(_:trigger:) [Vold]
CountInput(value: $count)
    .sensoryFeedback(trigger: count) { count == goal ? .success : .increase }   // sensoryFeedback(trigger:_:) [Vold]
```

`02-store.md` gates haptics on `preferences.haptics` and Reduce Motion. Return `nil`
from the closure form to stay silent.

### 6.12 Custom fonts and Dynamic Type

1. Put the `.ttf` files in `ios/Tracker/Resources/Fonts/` (a synced folder, so they are
   copied flat into the bundle) and list them under **`UIAppFonts`** in `Config/Tracker-Info.plist`
   (file names with extension **[V doc]**). There is no `INFOPLIST_KEY_UIAppFonts`, so the file is required.
2. Use PostScript names with the scaling initializer **[Vold, iOS 14]**:

```swift
static func custom(_ name: String, size: CGFloat, relativeTo textStyle: Font.TextStyle) -> Font
```

```swift
extension Font {
    static func display(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("Gabarito-ExtraBold", size: size, relativeTo: style)
    }
    static func text(_ weight: RethinkWeight, _ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("RethinkSans-\(weight.rawValue)", size: size, relativeTo: style)
    }
}

Text("6 to go").font(.display(62, .largeTitle)).monospacedDigit()
@ScaledMetric(relativeTo: .body) private var rowPadding: CGFloat = 12      // spacing that scales with the text
```

3. **Never** use `Font.custom(_:size:)` for UI text: it scales relative to `.body` only.
   `Font.custom(_:fixedSize:)` opts out of Dynamic Type, so keep it for decorative glyphs.
   Clamp extreme layouts with `.dynamicTypeSize(...DynamicTypeSize.accessibility3)` on
   specific containers only.
4. DEBUG check at launch (10-design-system §4.1): `precondition(UIFont(name: "Gabarito-ExtraBold", size: 12) != nil)`.
5. If fonts ever move into a package (`Bundle.module`), `UIAppFonts` can't see them.
   Register them with `CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)`
   (synchronous) rather than `CTFontManagerRegisterFontURLs(_:_:_:_:)`, whose handler
   closure is exactly the §5.3 pitfall 2 shape.
6. iOS 27 **[RN]**: `LabeledContent` inside `Menu` maps its value to the item subtitle; the
   iPadOS 27 menu bar (and macOS 27 menus) hides most menu-item symbol images by default.
   Use `.labelStyle(.titleAndIcon)` where an icon carries meaning.

### 6.13 Colours: asset catalog vs `UIColor(dynamicProvider:)`

`10-design-system.md` §3.1 picks **code-defined dynamic colours** generated from
`tokens.css`, which gives one source of truth with TrackerKit's contrast test. The Swift 6
detail: build the provider closure in a `nonisolated` context (§5.3 pitfall 2):

```swift
import SwiftUI
import UIKit
import TrackerKit

extension Color {
    // nonisolated: the closure must not inherit @MainActor from the target's default isolation.
    nonisolated init(_ t: ThemedColor) {             // ThemedColor: Sendable { light: RGBA, dark: RGBA, highContrast…? }
        self.init(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? t.dark : t.light
            return UIColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: c.a)
        })
    }
}
```

`UIColor.init(dynamicProvider: @escaping (UITraitCollection) -> UIColor)` and
`Color.init(uiColor:)` are **[Vold]**. To support Increase Contrast, also branch on
`traits.accessibilityContrast == .high`.

Asset catalog colour sets are still **required** for values the system reads outside
your code: `AccentColor` (`ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME`),
`WidgetBackground` (`ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME`), and a launch
background (`UILaunchScreen` → `UIColorName`). The format of a colour set with dark and
high-contrast variants (`Assets.xcassets/AccentColor.colorset/Contents.json`):

```json
{
  "colors" : [
    { "idiom" : "universal",
      "color" : { "color-space" : "srgb", "components" : { "red" : "0.090", "green" : "0.086", "blue" : "0.114", "alpha" : "1.000" } } },
    { "idiom" : "universal",
      "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "color" : { "color-space" : "srgb", "components" : { "red" : "0.949", "green" : "0.941", "blue" : "0.922", "alpha" : "1.000" } } },
    { "idiom" : "universal",
      "appearances" : [ { "appearance" : "contrast", "value" : "high" } ],
      "color" : { "color-space" : "srgb", "components" : { "red" : "0.000", "green" : "0.000", "blue" : "0.000", "alpha" : "1.000" } } }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
```

(The `Contents.json` schema above is from memory of the long-stable asset catalog format
**[?]**; any colour set Xcode writes is the reference.) With
`ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES`, Xcode generates a
`ColorResource` per colour set, so a set named `BrickInk` is usable as `Color(.brickInk)`.
The exact name mangling, for example whether a trailing "Color" is dropped, is **[?]**.
`foregroundColor(_:)` is deprecated in the 27.2 SDK; use `foregroundStyle(_:)` **[V doc]**.
`cornerRadius(_:antialiased:)` is deprecated too; use `clipShape(_:style:)` **[V doc]**.

### 6.14 `AsyncImage` with HTTP caching (avatars, entry images over `getBlob`)

**As built, a stranger's picture never goes through `AsyncImage`:** `RemoteImage` reads it over
`ImageSession` with a cap on its bytes and draws it no larger than it is shown (C-240). What
follows is what the API does.

```swift
enum ImageSession {
    static let shared: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
        return URLSession(configuration: config)
    }()
}

RootView().asyncImageURLSession(ImageSession.shared)          // [V27] applies to every AsyncImage below

AsyncImage(request: URLRequest(url: blobURL, cachePolicy: .returnCacheDataElseLoad)) { image in   // [V27]
    image.resizable().scaledToFill()
} placeholder: {
    Circle().fill(Palette.fill2)
}
```

As of iOS 27, `AsyncImage` caches by default according to server headers **[RN]**.
`com.atproto.sync.getBlob` responses are content-addressed (by CID), so
`.returnCacheDataElseLoad` is safe for them even when the PDS sends weak cache headers.
The new initializers are `init(request:scale:)`, `init(request:scale:content:placeholder:)`
and `init(request:scale:transaction:content:)` **[V27]**.

### 6.15 Previews

```swift
#Preview("Row") { TrackerRow(.fixture) }

#Preview("Labels", arguments: TrackerLabel.allCases) { label in       // grid of previews, one per argument
    Chip("Water").trackerLabel(label)
}

#Preview("Editing") {
    @Previewable @State var draft = TrackerDraft.fixture
    TrackerNameField(draft: draft)
}
```

- `Preview(_:traits:arguments:body:)`: `macro Preview<T>(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>..., arguments: [T], @ContentBuilder body: @escaping @MainActor (T) -> any View)`,
  availability iOS 26.0 / macOS 27.0, with the argument grid shown by the Xcode 27 canvas **[V doc][RN]**. `PreviewProvider` is deprecated **[V27]**.
- `@Previewable @State` still appears in the current `Previewable()` symbol page, so the
  "no composing `@State` with other macros" rule of the `@State` macro does not appear to
  cover it **[V doc]**; confirm on the first Mac build **[unverified]**.
- New in Xcode 27 previews **[RN]**: Resizable Canvas (test iPhone resizing), localization
  override, Color Scheme Contrast, Control Borders, per-tab pinning; in 27.1, a Display
  override (the iPhone Duo outer display).

### 6.16 Other iOS 27 controls worth knowing

- `TextInputBorderShape` + `textInputBorderShape(_:)`, and the `.bordered` text field style
  **[V27]**. `.roundedBorder` and `.squareBorder` are soft-deprecated **[RN]**.
- `TabsPickerStyle`, for segmented pickers that switch content ("tabs" to VoiceOver) **[V27]**.
  Concept D's `Segmented` primitive should use it where it switches content (Friends:
  Feed/Following/Discover).
- `GestureInputKinds` (`.directTouch`, `.indirectTouch`, `.pencil`, `.pointer`, `.all`) on
  `TapGesture`, `DragGesture`, `LongPressGesture` and others **[V27]**.
- `sceneAccessory` with `ExternalNonInteractiveAccessory` (external displays) **[RN]**. Not needed.
- Document APIs (`ReadableDocument`, `WritableDocument`, `Document`, `DocumentGroup` additions)
  **[V27]**; `FileDocument` / `ReferenceFileDocument` are deprecated (27.2). Not used:
  exports go through `fileExporter` / `ShareLink` with `Transferable`.

### 6.17 Resizable iPhone apps and iPhone Duo (iOS 27 / 27.1)

- iPhone apps resize continuously in iPhone Mirroring and on iPad, and supported
  orientations become a preference **[WWDC26-278][RN]**. Lay out from available size and
  size classes (`@Environment(\.horizontalSizeClass)`, `onGeometryChange`, `ViewThatFits`,
  `Layout`), never from `UIDevice.userInterfaceIdiom`, interface orientation or
  `UIScreen.main`. In UIKit code, use `window.windowScene.screen` and
  `traitCollection.displayScale`.
- iOS 27.1 adds iPhone Duo APIs **[V27.1]**:
  `ArrangementView { primary } secondary: { secondary }` with `.arrangementViewStyle(.split / .overlay)`,
  `splitArrangementLayoutRatio`/`Size`, `ReservedRegion` via
  `GeometryProxy.reservedRegions(kind:options:layoutDirectionBehavior:)` (`.occlusion`, `.division`),
  `onHingeChange(isEnabled:_:)` / `DeviceHinge`, `CameraCaptureAccessory`, and the vertical
  toolbar APIs (§6.4). Candidate use: the tracker solo view (chart on one half, log on the
  other) inside `if #available(iOS 27.1, *)`. The symbol page says to avoid putting an
  `ArrangementView` inside a scroll view, navigation split view, grid "or other container
  view that lays out other views", and to avoid putting a navigation split view or tab view
  inside one **[V27.1]**. The solo view sits in a `NavigationStack` inside the `TabView`, so
  whether that counts is **[unverified]**: test it in the iPhone Duo Simulator.

### 6.18 Importing GPX and FIT files (P8.6)

The web's Import sheet (12 §7.13, over 09's reader) takes several GPX and
FIT files at once through `<input type="file" multiple
accept=".gpx,.fit,application/gpx+xml,application/vnd.ant.fit">` (09
`WorkoutRoute.importAccept`), reads them in a Web Worker
(`services/routeParse.worker.js`) and gets back previews only: never a
point, a time or a name from the file. The native counterparts are below.
Format detection, parsing and the previews are 09's (TrackerKit,
Linux-safe, `Data` in); this section is the Apple half.

**The picker** **[Vold]**, presented by 12's `ImportSheet`:

```swift
// Tracker/Screens/Tracker/Workout/ImportSheet.swift (12), the picker only
.fileImporter(isPresented: $choosing,
              allowedContentTypes: WorkoutFileTypes.allowed,
              allowsMultipleSelection: true) { result in
    if case .success(let urls) = result { model.choose(urls) }   // 09's view model: hand over and return
}
```

- `nonisolated func fileImporter(isPresented: Binding<Bool>,
  allowedContentTypes: [UTType], allowsMultipleSelection: Bool,
  onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View`,
  iOS 14; an `onCancellation: @escaping () -> Void` variant is iOS 17
  **[V doc]**. "When the operation is finished, `isPresented` will be set to
  `false` before `onCompletion` is called. If the user cancels the
  operation, `isPresented` will be set to `false` and `onCompletion` will
  not be called." Changing `allowedContentTypes` while it is presented
  applies only the next time **[V doc]**.
- `onCompletion` is not `@Sendable`, so in the MainActor-default app target
  the closure is inferred `@MainActor` (§5.3 pitfall 2). That SwiftUI calls
  it on the main thread is **[?]**; keep the closure to handing the URLs to
  the model, which starts the read in a `Task`.
- "This dialog provides security-scoped URLs. Call the
  `startAccessingSecurityScopedResource` method to access or bookmark the
  URLs, and the `stopAccessingSecurityScopedResource` method to release
  the access." **[V doc]**. `func startAccessingSecurityScopedResource() ->
  Bool` (iOS 8): each `true` must be balanced by a stop; an unreleased one
  "leaks kernel resources", and enough of them stop the app adding
  locations to its sandbox until it is relaunched **[V doc]**. swift-corelibs-foundation has no such member (`value
  of type 'URL' has no member 'startAccessingSecurityScopedResource'`
  **[L]**), so the read lives in the app target, not in TrackerKit.
- No `CFBundleDocumentTypes`, no `LSSupportsOpeningDocumentsInPlace`: those
  make the app an opener of GPX and FIT files from Files and the share
  sheet, and the web has no such door (import starts on the tracker's page).
  I-99.

**The types.** UniformTypeIdentifiers has no GPX or FIT constant (the
`UTType` page lists `geoJSON` and `xml`, nothing for either) **[V doc]**.

- **GPX** is another organisation's format, so the app declares it as an
  *imported* type: "Define an imported type if your app uses a type that
  another app defines, or if it’s a proprietary file format the system
  doesn’t declare. When importing a type from another app, don’t declare
  your own identifier; instead, use the same type identifier as the
  original." Conform to `public.data` so the Files app can represent it;
  if an exported and an imported declaration of one identifier both exist,
  the exported one wins **[V doc]** ("Defining file and data types for your
  app"). The declaration below is the one a developer-forums post quotes
  as given by Apple DTS in 2019 (`com.topografix.gpx`, reference URL
  `https://www.topografix.com/gpx.asp`, `public.data`, extension `gpx`;
  a MIME type "would not affect the comparison of the two types")
  **[?: secondary]**.
- **Declarations collide.** In that thread (iOS 17.5.1) GPX files were
  greyed out in the picker on an iPhone but not on an iPad; the reply
  guesses that another installed app declared GPX slightly differently,
  and the poster's change to the DTS shape didn't help
  **[?: secondary]**. So `allowed` also carries the type the system
  resolves for each extension, whichever declaration won.
- **FIT** has no identifier this research found published (a web search
  on 2026-12-16 found none; Garmin's protocol pages render by script and
  were not read), and Apple says not to invent one for another party's
  format. So it gets no declaration: `UTType(filenameExtension:
  "fit")`, which is failable and, when no declaration matches, "may
  provide a dynamic type" **[V doc]**. That a dynamic type lets a `.fit`
  file be picked was tried on the simulator (2026-12-23): it does (I-97).
- **The type never decides the format.** 09's sniff reads the bytes
  (`routeFiles.sniffFormat`, 09's `WorkoutFileReader.sniffFormat`: `.FIT`
  at offset 8, `<?xml` or `<gpx` after a
  BOM or whitespace, else the extension; never the MIME type), so a
  wrongly typed file still reads, or gets 09's `Couldn’t read {file}: it
  isn’t a GPX or FIT file.` If the first Mac check finds files greyed out,
  `allowed` becomes `[.data]` and the sniff refuses the rest (I-98).

```swift
// Tracker/Platform/WorkoutFileTypes.swift (app target; owner 23)
import UniformTypeIdentifiers

enum WorkoutFileTypes {
    /// Declared in Info.plist's UTImportedTypeDeclarations (00 §1.3 edit 11).
    static let gpx = UTType(importedAs: "com.topografix.gpx")      // init(importedAs:conformingTo:) iOS 14 [V doc]
    /// The declared GPX type, then whatever the system resolves for each
    /// extension: another app's declaration, or a dynamic type.
    static let allowed: [UTType] = {
        var types = [gpx]
        for ext in ["gpx", "fit"] {
            if let t = UTType(filenameExtension: ext), !types.contains(t) { types.append(t) }
        }
        return types
    }()
}
```

The Info.plist declaration is a file key (no `INFOPLIST_KEY_` setting
writes it), so it goes in `targets.Tracker.info.properties` (00 §1.3 edit
11; keys from the `UTImportedTypeDeclarations` page and its
`UTTypeIdentifier`, `UTTypeConformsTo` (array of strings) and
`UTTypeTagSpecification` (dictionary) subpages **[V doc]**):

```yaml
UTImportedTypeDeclarations:            # 23 §6.18: GPX as Apple DTS gave it, plus the MIME type
  - UTTypeIdentifier: com.topografix.gpx
    UTTypeReferenceURL: https://www.topografix.com/gpx.asp
    UTTypeConformsTo: [public.data]
    UTTypeTagSpecification:
      public.filename-extension: [gpx]
      public.mime-type: [application/gpx+xml]
```

XcodeGen 2.46.0 (built here from its tag) wrote it into
`Config/Tracker-Info.plist` as an array holding one dictionary with
exactly those keys, and the app target's `INFOPLIST_FILE` names that file
**[X]**. No `INFOPLIST_KEY_` setting generates the key, so §8 item 4's
merge question doesn't arise for it.

**Reading off the main actor** **[L]**. One `@concurrent` function reads
every picked file into memory under its security scope, then 09's parser
(TrackerKit) turns the bytes into previews; nothing from a file outlives
the sheet, and nothing is written to disk, the snapshot, the outbox or a
URL (09's rule: the full track lives only in memory while it is read).

```swift
// Tracker/Platform/PickedFiles.swift (app target; owner 23): the Apple-only half of 09's reader
import Foundation
import TrackerKit                         // WorkoutFileBytes (09 §3.5): { name, bytes: Data? }, Sendable

nonisolated enum PickedFiles {
    @concurrent static func read(_ urls: [URL]) async -> [WorkoutFileBytes] {
        var out: [WorkoutFileBytes] = []
        for url in urls {
            if Task.isCancelled { break }     // the sheet closed
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            // bytes nil: it couldn't be read (09's unreadable line)
            out.append(WorkoutFileBytes(name: url.lastPathComponent, bytes: try? Data(contentsOf: url)))
        }
        return out
    }
}
```

Compiled and run here with the app target's flags (`-default-isolation
MainActor`, `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`;
the scope calls commented out): an `@Observable` model's `picked(_:)`
starting `Task { files = await PickedFiles.read(urls) }` read on a thread
other than the main one and set its state back on the main actor **[L]**.
Run again at the reconcile (2026-12-17, Swift 6.4.1) with
`WorkoutFileBytes` in a separate module standing in for TrackerKit: the
same, the read off the main thread, `MainActor.preconditionIsolated()`
passing after the `await` **[L]**. The view model is 09's
`WorkoutImportViewModel` (app target); its `choose(_ urls:)` starts that
`Task` and hands the bytes to TrackerKit's `@concurrent`
`WorkoutFileReader.read` (09 §3.5), which turns them into previews.

- The bytes are read whole, without `.mappedIfSafe`: whether a mapped file
  stays readable after its scope is released is **[?]**, and a plain read
  avoids the question.
- The web's `MAIN_THREAD_MAX_BYTES` (6 MB for GPX, 1 MB for FIT) applies
  only where a browser has no Web Worker. Natively the read never runs on
  the main actor, so there is no size cap and no "too big" line (09's
  C-177, which settles 12's I-77 at its default). A very large
  file is held in memory while it is parsed; how large a file an iPhone
  takes is **[?]** (09's I-70, default no limit).
- 12's `I-76` (how the types are declared) is answered here, and
  not with 12's first default (types resolved from the extensions at run
  time with a `.data` fallback). This section is that plus the imported
  GPX declaration in the app target's Info.plist
  (`WorkoutFileTypes.gpx`), with `.data` kept as I-98's fallback
  if a Mac check finds files greyed out. 12 §7.13 now points here and
  marks I-76 answered.

### 6.19 Drawing a route without a map (P8.6)

D-28: a route is a line in the tracker's colour, a ring at the start and a
dot at the end, with no basemap, no tiles and nothing fetched. So no
MapKit (a `Map` loads tiles), only SwiftUI's own drawing. 10 owns
`RouteLine` (`Tracker/DesignSystem/Charts/`) and 12 `RouteFigureView`;
these are the API facts they stand on.

- **`Shape`** **[V doc]**: `nonisolated protocol Shape : Sendable,
  Animatable, View`, requirement `nonisolated func path(in rect: CGRect)
  -> Path` (iOS 13). A route shape holds the points 09
  `WorkoutRoute.projectRoute` placed in its `width` × `height` viewBox
  (`RouteProjection.points`, C-188; its
  `viewBox`, `0 0 width height`; not its `box`, which is the drawing's own
  bounds inside that) and maps them into `rect` with one aspect-fit scale,
  centred (the web's `preserveAspectRatio="xMidYMid meet"`; trailing for
  `align: .end`, the web's `xMaxYMid`). The fit and the marks' sizes are
  10's `RouteLineLayout` (TrackerKit); the sketch below only shows the
  shape.
  `Path.addLines(_ lines: [CGPoint])` and `Path(ellipseIn:)` are iOS 13
  **[V doc]**.
- **The stroke stays the same width at every size.** The path is built in
  the view's own points, then `.stroke(_:style:)` with `StrokeStyle(lineWidth:
  …, lineCap: .round, lineJoin: .round)` draws it at that width, which is
  what the web's `vector-effect: non-scaling-stroke` gives. Scaling a path
  built in box units with `.scaleEffect` would scale its stroke too **[?]**.
- **`Canvas`** (iOS 15) is the other way: "A canvas doesn’t offer
  interactivity or accessibility for individual elements" **[V doc]**. A
  route is one image to VoiceOver either way, and at most 500 points (09's
  cap) is light work, so a `Shape` is enough: it strokes and fills like
  any shape, and its `path(in:)` is nonisolated. A Sendable-protocol stub
  with a nonisolated `path(in:)` requirement, conformed to by a plain
  struct in a `-default-isolation MainActor` module, was called from
  `Task.detached` and returned the right path, with and without
  `nonisolated` on the struct **[L]** (a stub, not SwiftUI).
- **One image to VoiceOver** **[V doc]**: `.accessibilityElement(children:
  .ignore)` (iOS 13), `.accessibilityAddTraits(.isImage)` (iOS 14;
  `AccessibilityTraits.isImage` iOS 13) and `.accessibilityLabel(_:)`,
  the web's `role="img"` with its `aria-label` (`Route of the run on
  Saturday, 10.2 km`, 12 §7.12).

```swift
// The shape of 10's RouteLine path (Tracker/DesignSystem/Charts/RouteLine.swift; 10 owns the file)
import SwiftUI

nonisolated struct RoutePath: Shape {
    let points: [CGPoint]                 // 09 `RouteProjection.points`, in its viewBox (y down)
    let viewBox: CGSize                   // the projection's `width` × `height` (10's `viewBox:`), NOT its `box`
    var alignEnd = false

    func path(in rect: CGRect) -> Path {
        guard points.count > 1, viewBox.width > 0, viewBox.height > 0 else { return Path() }
        let s = min(rect.width / viewBox.width, rect.height / viewBox.height)      // aspect fit ("meet")
        let dx = alignEnd ? rect.maxX - viewBox.width * s : rect.midX - viewBox.width * s / 2
        let dy = rect.midY - viewBox.height * s / 2
        var p = Path()
        p.addLines(points.map { CGPoint(x: dx + $0.x * s, y: dy + $0.y * s) })
        return p
    }
}

// RoutePath(points: pts, viewBox: CGSize(width: proj.width, height: proj.height))
//     .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))   // .md
//     .overlay { /* start ring, end dot: Path(ellipseIn:) at the same mapping */ }
//     .frame(height: 88)            // 10's sizes and strokes: .sm 48 (2), .md 88 (2.5), .lg 180 (3)
//     .accessibilityElement(children: .ignore)
//     .accessibilityAddTraits(.isImage)
//     .accessibilityLabel(label)
```

---

## 7. Catalogue: SwiftUI changes in the iOS 27 SDK a new app should know

From Apple's "SwiftUI updates" page (June and September 2026 sections), the iOS 27 release
notes, and symbol pages. Availability is iOS.

| API | iOS | Port use |
|---|---|---|
| `State()` macro (Xcode 27; back-deploys to iOS 17) | build-time | every `@State` |
| `ContentBuilder` (`typealias` of `ViewBuilder`) | build-time | optional rename |
| `DynamicViewContent.reorderable()`, `reorderable(collectionID:)`, `reorderContainer(for:isEnabled:move:)`, `reorderContainer(for:in:isEnabled:move:)`, `ReorderDifference` | 27.0 | folder and order editors |
| `swipeActionsContainer()`, `swipeActions(edge:allowsFullSwipe:content:onPresentationChanged:)` | 27.0 | entry lines in `LazyVStack` |
| `alert(_:item:actions:)`, `alert(_:item:actions:message:)`, `alert(error:actions:)`, `alert(error:actions:message:)`, `confirmationDialog(_:item:titleVisibility:actions:)`, `…:message:)` | back-deploy to 15 | delete and confirm flows |
| `NavigationTransition.crossFade` | 27.0 | quick sheets |
| `AsyncImage(request:…)`, `asyncImageURLSession(_:)`, default HTTP caching | 27.0 | avatars, blobs |
| `visibilityPriority(_:)` / `ToolbarItemVisibilityPriority` | 27.0 | toolbars |
| `ToolbarOverflowMenu`, `toolbarOverflowMenu(content:)` | 27.0 | More menus (replaces the web `⋯`) |
| `ToolbarItemPlacement.topBarPinnedTrailing` | 27.0 | share |
| `toolbarMinimizationBehavior(_:for:)`, `toolbarMinimizationRestoration(_:for:)`, `toolbarMinimizationSafeAreaAdjustment(_:for:)` | 27.0 | long feeds |
| `TabRole.prominent` | 27.0 | not used |
| `ToolbarPlacement.statusBar` (with the older `toolbarColorScheme(_:for:)` / `toolbarVisibility(_:for:)`) | 27.0 | check-in hero |
| `TextInputBorderShape`, `textInputBorderShape(_:)`, `.bordered` text field style | 27.0 | fields |
| `TabsPickerStyle` | 27.0 | segmented content switchers |
| `GestureInputKinds` on gesture initializers | 27.0 | maybe pencil and pointer |
| `GeometryProxy.concentricCornerRadii` | 27.0 | custom glass shapes |
| `ReadableDocument` / `WritableDocument` / `Document`, `DocumentReader`/`DocumentWriter` (`@concurrent` requirements) | 27.0 | not used |
| `fileExporter(isPresented:documents:contentTypes:onCompletion:onCancellation:)` | 27.0 | maybe the data export |
| `sceneAccessory` / `ExternalNonInteractiveAccessory` | 27.0 | not used |
| `ArrangementView`, `ReservedRegion`, `onHingeChange`, `DeviceHinge`, `CameraCaptureAccessory` | **27.1** | iPhone Duo |
| `toolbarVerticalBehavior(_:)`, `\.toolbarVerticalEdge`, `axisBehavior(_:)`, `toolbarVerticalCompressionBehavior(_:)` | **27.1** | iPhone Duo |
| Behaviour: system text selection on selectable `Text`; control env values reset in sheets; `TabView` selection must be visible; `@Entry` default warnings; menus hide images | 27.0 | see §2.3 |

Deprecations in the 27.x SDK that a fresh codebase should simply never use
(from the symbol pages **[V doc]**): `PreviewProvider` (27.0) → `#Preview`;
`FileDocument` / `ReferenceFileDocument` (27.2) → `Document`/`ReadableDocument`;
`NavigationView` → `NavigationStack`/`NavigationSplitView`; `navigationBarTitle` →
`navigationTitle`; `tabItem(_:)` → `Tab`; `foregroundColor` → `foregroundStyle`;
`cornerRadius` → `clipShape`; `actionSheet` → `confirmationDialog`;
`alert(isPresented:content:)` → `alert(_:isPresented:actions:message:)`;
`onChange(of:perform:)` (17.0) → the zero- or two-parameter `onChange`;
`WebAuthenticationSession.authenticate(using:callbackURLScheme:preferredBrowserSession:)` (27.2) → `callback:` form;
`.roundedBorder` / `.squareBorder` text field styles (soft) → `.bordered`.
Outside SwiftUI: `UIApplication` status-bar accessors (deprecated earlier; with the 27 SDK they
may return NaN), `canOpenURL:` (deprecated), `NSBundleResourceRequest` / On-Demand Resources
(deprecated), and the `MXMetricManager` family, which the notes call "no longer recommended
for new adoption" rather than deprecated (use the Swift `MetricManager`, iOS 27) **[RN][V doc]**.

---

## 8. Open items and unverified points

1. Whether Xcode 27.1 embeds Swift **6.4.1** exactly. Run `xcrun swift --version`.
2. How `project.xcproj` encodes per-configuration build settings (`KEY[config=…]` is my
   inference from the library model). Check against an Xcode 27.2 conversion.
3. Using a `PBXFileSystemSynchronizedBuildFileExceptionSet` that names a second target to
   *add* a file to that target. Untested; avoid it by putting shared code in the package.
4. Whether values in a merged `INFOPLIST_FILE` override `INFOPLIST_KEY_*` / generated values.
   Sidestepped by not duplicating keys.
5. Which UIKit, HealthKit and Network callbacks actually run off the main thread (§5.3
   pitfall 2). The crash mechanism is verified; which APIs trigger it is not. Default to
   `nonisolated` factories.
6. Whether a GitHub-hosted `xcode-27` runner with 27.1 GA exists today.
**Answered by the build (2026-12-22 to 24, Xcode 27.2, iOS 27.2 simulators):** item 9 (it
compiles, with the differences in the log), item 10 with no FIT-declaring app installed, item
11 likewise (GPX and FIT can be picked, a JSON is greyed out, three at once), and §6.6's scroll
edge checks 1 to 4 and 6 in part; 7, the mask over a focus effect, wasn't checked. `https`
callbacks (item 7) wait for the owner's host.

7. Whether the custom callback scheme for `ASWebAuthenticationSession` needs `CFBundleURLTypes`
   (believed not), and which associated-domain service an `https` callback needs: the
   backend's notes say `webcredentials:<host>`, from Apple's error text (backend O4). S0.6
   checks that an `.https(host:path:)` callback reaches the app with the domain and AASA file
   I-61 names, before this spec states the service (§6.9, I-100).
8. The `Contents.json` colour-set schema in §6.13 is from memory. Copy one Xcode writes.
9. All SwiftUI snippets are signature-checked against DocC, but not compiled. The first
   Mac build is the real check. Snippets that use `.capsule` / `.ratio(_:)` / chart
   modifiers are standard, but were not re-fetched one by one.
10. Whether `UTType(filenameExtension: "fit")`'s dynamic type lets a `.fit` file be
    picked in `.fileImporter` on an iPhone with no FIT-declaring app installed, and with
    one (Garmin Connect, say) installed (§6.18, I-97).
11. Whether `.gpx` files are greyed out on an iPhone that has another app declaring
    `com.topografix.gpx` differently, as a 2024 forum thread reports, and whether the
    extension-resolved type in `WorkoutFileTypes.allowed` avoids it; else `[.data]`
    (I-98).
12. On which thread SwiftUI calls `.fileImporter`'s `onCompletion` (§6.18; §5.3
    pitfall 2), and whether a `Data(contentsOf:options: .mappedIfSafe)` read stays valid
    after `stopAccessingSecurityScopedResource()` (§6.18 avoids mapping).
13. The largest GPX and FIT files an iPhone reads in memory without trouble (§6.18: no
    cap, as the web's worker has none).
14. The scroll edges' SwiftUI on the 27 SDK (§6.6, "Scroll edges: what 10 §6.5 rests on"):
    the offsets `onScrollGeometryChange` reads, on a `List` and with nested scroll views;
    `scrollIndicatorsFlash`; `onContinuousHover` under a pointer and a Pencil; the
    system's edge effect beside a `.safeAreaInset` bar, with and without the tab bar; a
    mask over the focus effect.

---

## 9. Sources

Primary (Apple, fetched as DocC JSON or HTML on 2026-10-20):
- Xcode 27 / 27.1 / 27.2 RC release notes: https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes, …/xcode-27_1-release-notes, …/xcode-27_2-release-notes
- iOS & iPadOS 27 / 27.2 RC release notes: https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes, …/ios-ipados-27_2-release-notes
- Xcode support table (Swift 6.4 for all 27.x): https://developer.apple.com/support/xcode/
- Developer releases feed (build numbers and dates): https://developer.apple.com/news/releases/
- Updating your Xcode project configuration file format: https://developer.apple.com/documentation/xcode/updating-your-xcode-project-configuration-file-format
- Build settings reference: https://developer.apple.com/documentation/xcode/build-settings-reference
- SwiftUI updates: https://developer.apple.com/documentation/updates/swiftui ; Swift Charts updates: https://developer.apple.com/documentation/updates/swiftcharts
- WWDC26 "What's new in SwiftUI" (269): https://developer.apple.com/videos/play/wwdc2026/269/ ; SwiftUI guide: https://developer.apple.com/wwdc26/guides/swiftui/
- WWDC26 "What's new in Swift" (262): https://developer.apple.com/videos/play/wwdc2026/262 ; "Modernize your UIKit app" (278): https://developer.apple.com/videos/play/wwdc2026/278/ ; "Dive into lazy stacks and scrolling" (321): https://developer.apple.com/videos/play/wwdc2026/321/ ; iOS guide: https://developer.apple.com/wwdc26/guides/ios/
- Symbol pages (all under https://developer.apple.com/documentation/): `swiftui/state()`, `swiftui/contentbuilder`, `swiftui/view/glasseffect(_:in:)`, `swiftui/glasseffectcontainer`, `swiftui/glass`, `swiftui/glasseffecttransition`, `swiftui/primitivebuttonstyle/glass(_:)`, `swiftui/view/tabbarminimizebehavior(_:)`, `swiftui/tabrole/prominent`, `swiftui/toolbars`, `swiftui/view/toolbarminimizationbehavior(_:for:)`, `swiftui/toolbarcontent/visibilitypriority(_:)`, `swiftui/toolbaroverflowmenu`, `swiftui/toolbaritemplacement/topbarpinnedtrailing`, `swiftui/view/toolbarverticalbehavior(_:)`, `swiftui/dynamicviewcontent/reorderable()`, `swiftui/view/reordercontainer(for:isenabled:move:)`, `swiftui/reorderdifference`, `swiftui/reordering-items-in-lists-stacks-grids-and-custom-layouts`, `swiftui/view/swipeactionscontainer()`, `swiftui/view/alert(error:actions:)`, `swiftui/view/confirmationdialog(_:item:titlevisibility:actions:)`, `swiftui/navigationtransition/crossfade`, `swiftui/view/asyncimageurlsession(_:)`, `swiftui/arrangementview`, `swiftui/preview(_:traits:arguments:body:)`, `swiftui/tab`, `swiftui/presentationdetent`, `photosui/photospicker`, `authenticationservices/webauthenticationsession`, `authenticationservices/aswebauthenticationsession/callback`, `bundleresources/information-property-list/uidesignrequirescompatibility`, `bundleresources/information-property-list/uiappfonts`, `packagedescription/swiftsetting/defaultisolation(_:_:)`
- Added 2026-12-16 for §6.18 and §6.19 (DocC JSON under https://developer.apple.com/tutorials/data/documentation/): `swiftui/view/fileimporter(ispresented:allowedcontenttypes:allowsmultipleselection:oncompletion:)`, `…:oncompletion:oncancellation:)`, `foundation/url/startaccessingsecurityscopedresource()`, `uniformtypeidentifiers/uttype-swift.struct`, `…/init(importedas:conformingto:)`, `…/init(exportedas:conformingto:)`, `…/init(filenameextension:conformingto:)`, `…/xml`, `uniformtypeidentifiers/defining-file-and-data-types-for-your-app`, `bundleresources/information-property-list/utimportedtypedeclarations` (and its `uttypeidentifier`, `uttypeconformsto`, `uttypetagspecification` subpages), `…/cfbundledocumenttypes`, `…/lssupportsopeningdocumentsinplace`, `swiftui/shape`, `swiftui/shape/path(in:)`, `swiftui/path`, `swiftui/path/addlines(_:)`, `swiftui/path/init(ellipsein:)`, `swiftui/strokestyle`, `swiftui/canvas`, `swiftui/view/accessibilityelement(children:)`, `swiftui/view/accessibilityaddtraits(_:)`, `swiftui/accessibilitytraits/isimage`
- Added 2026-12-18 for §6.6's scroll edges (DocC JSON under https://developer.apple.com/tutorials/data/documentation/): `swiftui/view/onscrollgeometrychange(for:of:action:)`, `swiftui/scrollgeometry` (and its `contentoffset`, `contentinsets`, `containersize`, `contentsize`, `visiblerect`, `bounds` subpages), `swiftui/view/scrollindicatorsflash(onappear:)`, `swiftui/view/scrollindicatorsflash(trigger:)`, `swiftui/view/oncontinuoushover(coordinatespace:perform:)`, `swiftui/hoverphase`, `swiftui/view/safeareainset(edge:alignment:spacing:content:)-4s51l`, `swiftui/view/safeareabar(edge:alignment:spacing:content:)-9hwgb`, `swiftui/view/scrolledgeeffectstyle(_:for:)`, `swiftui/view/scrolledgeeffecthidden(_:for:)`, `swiftui/scrolledgeeffectstyle`, `swiftui/view/mask(alignment:_:)`, `gamecontroller/gckeyboard/coalesced`, `gamecontroller/gckeyboarddidconnectnotification`, `gamecontroller/gckeyboarddiddisconnectnotification`
- apple/xcode-project-format (0.1.0): https://github.com/apple/xcode-project-format , docs: https://swiftpackageindex.com/apple/xcode-project-format/0.1.0/documentation/xcodeprojectformat

Swift project:
- Swift 6.4 released (2026-09-15): https://www.swift.org/blog/swift-6.4-released/
- Swift Evolution proposals (statuses read from the repo): https://github.com/swiftlang/swift-evolution/tree/main/proposals
- Introducing anyAppleOS: https://forums.swift.org/t/introducing-anyappleos/85728
- `swift-6.4.1-RELEASE` tag: https://github.com/swiftlang/swift/releases/tag/swift-6.4.1-RELEASE

Tools:
- XcodeGen (2.46.0 tag; master 783a19e; `Docs/ProjectSpec.md`, `CHANGELOG.md`, `Sources/ProjectSpec/ProjectFormat.swift`): https://github.com/yonaskolb/XcodeGen
- tuist/XcodeProj 9.14.0 (used to validate the pbxproj): https://github.com/tuist/XcodeProj

Secondary (used only where marked):
- Blake Crosley, "Xcode 27 Is Out": https://blakecrosley.com/blog/xcode-27-release
- Michael Tsai, "Xcode's new .xcproj files are JSON": https://mjtsai.com/blog/2026/09/17/xcodes-new-xcproj-files-are-json ; "Swift 6.4": https://mjtsai.com/blog/2026/06/24/swift-6-4/
- Donny Wals, "Setting default actor isolation in Xcode 26": https://www.donnywals.com/setting-default-actor-isolation-in-xcode-26/
- Apple Developer Forums on UIDesignRequiresCompatibility removal: https://developer.apple.com/forums/thread/832543
- Apple Developer Forums, "Import GPX File Works on iPad but not on iPhone" (Aug 2024; the DTS-supplied GPX declaration is quoted by a forum user, not Apple staff): https://developer.apple.com/forums/thread/761431
- GitHub runner images (xcode-27 image notes): https://newreleases.io/project/github/actions/runner-images/release/xcode-27-arm64%2F20260805.0079

---

## Verification log

Adversarial pass on 2026-10-20 (Swift 6.4.1 on Linux, XcodeGen 2.46.0 tag `8445e77` and
master `783a19e`, tuist/XcodeProj 9.14.0 via a small checker, apple/xcode-project-format,
Apple DocC JSON, the Xcode 27 / 27.1 / 27.2 RC and iOS 27 / 27.2 RC release notes, the
Xcode support table, the developer releases RSS feed, WWDC26 sessions 269 and 278, and a
`swiftlang/swift-evolution` checkout).

**Counts.** About 190 concrete claims checked: ~130 symbol names, signatures, availabilities
and deprecations against DocC; ~35 release-note, support-table, feed and WWDC statements;
26 Swift Evolution statuses; and the tool runs below. 26 were wrong or misleading and are
corrected in place; the rest held.

**Tool runs.**
- §4.3 `project.yml` was copied out of this file and run through XcodeGen 2.46.0 (tag) and
  master with `USER=dev`, both in-directory and with `--spec ios/project.yml --project ios`
  from the parent. It generated before and after the edits below. The two `project.pbxproj`
  files are byte-identical, a second run gives no diff, master's scheme only adds
  `buildArchitectures = "Automatic"`, and switching to `projectFormat: xcode27_0` changes
  only `objectVersion` / `preferredProjectObjectVersion` (77 → 110). XcodeProj resolves all
  three targets, the synced groups, both package products in app and widget, the
  dependency and the embed phase, and round-trips the file; every generated plist parses.
- §4.4 hand-written `project.pbxproj` + §4.5 scheme + workspace: parsed by XcodeProj,
  references resolve, the re-serialized pbxproj is byte-identical; the XML parses.
- §4.6 JSON5 sample: decodes and re-encodes byte-identically with xcode-project-format.
- §4.8 manifest: `swift package dump-package` and `swift test` pass; removing the
  `#if canImport(AppIntents)` guard fails with `no such module 'AppIntents'`; at tools 6.3
  `.v27` is unavailable; `.iOS("27.0")` works at 6.2.
- Compiled (`swiftc -swift-version 6`, with `-default-isolation MainActor` where the
  snippet lives in the app): §5.2 `Flusher`, §5.4 `defer` + `withTaskCancellationShield`,
  `@diagnose`, `[7 of Int]`, `anyAppleOS`, `some P?`, `Swift::print`, `~Sendable`, the SE-0520
  warning; §5.3 pitfall 1 (exact diagnostic reproduced); §6.7 `Array.apply` against a stub
  of `ReorderDifference` (compiled and run); §6.1 `Router` (Sendable under default isolation)
  and the route enums; §6.10 `ImagePrep` shape; §6.9 `WebAuthenticator` adapter against
  stubs of doc 03's protocol and a `@MainActor` Sendable session struct.

**Corrections (old → new).**
1. §1 / §4.2: "two XcodeGen versions produced byte-identical output" → the `project.pbxproj`
   is byte-identical; the scheme differs by master's `buildArchitectures`.
2. §2.1: `.enableUpcomingFeature(...)` "needs tools-version ≥ 6.2" → works from 5.8 (only
   `.defaultIsolation` and `.treatWarning` need 6.2) [L].
3. §2.1: "diagnostics are identical across 6.4.x" → expected, **[unverified]**.
4. §4.3 `UIAppFonts: [Gabarito-ExtraBold.ttf]` → all seven files of 10-design-system §4.1;
   with one file, every `RethinkSans-*` and `Gabarito-Bold` lookup falls back to the system font.
5. §4.3 `UIBackgroundModes: [fetch, processing]` → `[fetch]`, matching 20-healthkit §5.5's
   `BGAppRefreshTask` (no `BGProcessingTask` exists in the port).
6. §4.3: app and widget linked only `TrackerKit` → also `TrackerIntents` (doc 21 §3: both
   declare an `AppIntentsPackage` that includes `TrackerIntentsPackage`).
7. §4.3 / §4.7 table: `NSSupportsLiveActivities` and `NSUserActivityTypes` were "if needed" →
   set, since doc 21 §3.2 requires both.
8. §4.6: "the §4.4 project expressed in the model" → an abridged version (subset of
   settings, XcodeGen's target ids).
9. §4.6: package "(`XcodeProjectFormat`, `XCSchema`, `XCJSON`)" and "its README says Xcode
   itself uses this code" → one library with the `XCSchema` namespace, `XCJSON` is
   `package`-internal; the quote is from the DocC article "File format goals", not the README.
10. §4.6 checker comment "throws on unknown keys/capabilities" → only an unknown
    `required-capabilities` entry throws; unknown keys are silently dropped [X].
11. §4.7: `TrackerWidgets-Info.plist` "written by XcodeGen" → trimmed; XcodeGen also writes
    six `CFBundle*` keys.
12. §5.3 pitfall 2 list: `HKObserverQuery` / `HKAnchoredObjectQuery` handlers,
    `NWPathMonitor.pathUpdateHandler` and `URLSession` completion handlers are `@Sendable`
    in the SDK, so they are not the crash shape → removed from it; delegates reclassified as
    an SE-0423 dynamic-isolation case **[?]**; `UIColor(dynamicProvider:)`,
    `CTFontManagerRegisterFontURLs` and `BGTaskScheduler.register(...launchHandler:)` stay.
13. §6.1: `enum Place/Route/SheetRoute` in the MainActor-default app module get
    MainActor-isolated `Hashable`/`Identifiable` conformances (verified) → `nonisolated enum`,
    per this file's own §5.3 rule.
14. §6.2: `TabRole.search` **[V26]** → iOS 18 **[Vold]**.
15. §6.2: `tabViewBottomAccessory(isEnabled:content:)` **[V26]** → iOS 26.1.
16. §6.4: `toolbarOverflowMenu(content:)` "is the non-builder form" → the `View`-modifier
    form; its `content` is also a `@ContentBuilder`.
17. §6.4 / §7: "`toolbarColorScheme(_:for: .statusBar)` / `toolbarVisibility` are new in
    iOS 27" → the modifiers are iOS 16 / 18; `ToolbarPlacement.statusBar` is the iOS 27 part.
18. §6.4 / §6.10: `{ … }` bodies (not valid Swift) → comments / a stub body.
19. §6.6: "On iOS and macOS 27, custom glass elements can be marked `.interactive()`" →
    `Glass.interactive(_:)` is iOS 26; WWDC26 adds the macOS 27 click behaviour.
20. §6.7: `store.delete(e)` (sync, a different signature from §6.5's
    `await store.delete(uri) -> StoreFailure?`) → `Task { _ = await store.delete(e.uri) }`;
    "sources (in selection order)" → order undocumented **[unverified]**.
21. §6.8: `PlottableValue.value(_:_:unit:)` → `value(_:_:unit:calendar:)`.
22. §6.9: the snippet called a non-existent `store.auth.beginLogin`, a throwing
    `completeSignIn`, and assigned `authError` (which doc 03 makes `private(set)`) →
    rewritten against doc 03 §3.4 (`AuthSession.login(handle:)`), with the SwiftUI value
    shown as an alternative `WebAuthenticator`.
23. §6.12: "menus hide most symbol images by default on iPadOS" → the iPadOS 27 menu bar and
    macOS 27 menus.
24. §6.15: `Preview(_:traits:arguments:body:)` signature lacked `@ContentBuilder` on `body`;
    availability is iOS 26.0 / macOS 27.0.
25. §6.17: "Don't nest `ArrangementView` in scroll, split or tab containers" → the symbol
    page's actual guidance (no scroll view / split view / grid / layout container around it;
    no split view or tab view inside it).
26. §7: "`MXMetricManager` family" listed as deprecated → "no longer recommended for new
    adoption" per the iOS 27 notes; `UIApplication` status-bar accessors were deprecated earlier.

Minor wording fixes, not counted: the #1654 source is the PR description, not a commit
message; `TabRole.prominent`'s quote is from the SwiftUI updates page, with the symbol page's
wording added; `AxisMarks` has a parameterless-closure overload (the `DailyBars` code is valid);
the Charts `_ConditionalContent` 27.0 note; the Simulator-signing fallback.

**Residual concerns.**
- Nothing here type-checks SwiftUI, UIKit, HealthKit or App Intents code; every §6 snippet is
  checked against DocC declarations only. The first `xcodebuild` on a Mac is the real test.
- Whether an empty `DEVELOPMENT_TEAM` blocks a Simulator build of targets that carry
  HealthKit / App Group entitlements **[unverified]**.
- Whether the SwiftUI `WebAuthenticationSession` throws `ASWebAuthenticationSessionError`
  on cancel **[unverified]**.
- Whether `@Previewable @State` still compiles with the Xcode 27 `@State` macro (DocC still
  shows it) **[unverified]**.
- Whether an `ArrangementView` inside the `TabView` → `NavigationStack` hierarchy counts as a
  disallowed container **[unverified]**.
- Which callback APIs (`UIColor(dynamicProvider:)`, `BGTaskScheduler` with `using: nil`,
  ObjC delegates) actually call back off the main thread **[?]** (§8 item 5).
- The order of `ReorderDifference.sources` is undocumented.
- XcodeGen does not check that a referenced package product exists; a missing
  `TrackerIntents` product would only fail in Xcode's package resolution.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against the web at `71efad6` (PRs #158 to #164). This file is a
toolchain and API reference, so only the places where it leans on the web
were checked; no Apple API was re-researched and no tag changed.

**Changed.**

- §6.2: the running clock is the web's `app/RunningClock.jsx`; the
  CLAUDE.md name "ClockStrip" it cited is gone from CLAUDE.md (P7.1).
- §6.3: the zoom transition into the check-in is withdrawn. Since P7.4 the
  web gives every route change a kind (spec §3.5,
  `app/pageTransition.js#transitionFor`): a push, its pop, a flow rising
  and falling, a crossfade between places, no motion on the same screen.
  The native presentations draw those as they are, and 10 §5.5 maps each
  kind; the View Transitions API itself is not ported.
- §6.5: New tracker is a flow (11 §1.2's `FlowRoute` cover), so the
  `.page`-sized sheet in the example only illustrates the modifier.
- §6.9: the custom callback scheme is never registered (00 C-15), the
  native counterpart of the web's one-time `?signin=` nonce (P6.19,
  `oauth-client-backend.js#claimPendingSignIn`, `CALLBACK_PARAMS`); deep
  links are universal links (I-7).

**Checked and unchanged.** `src/ui/tokens.css` (§6.13's source for 10's
generated colours) changed only by adding `--shadow-page` (light `.12`,
dark `.45`) and the motion tokens (`--dur-rise`, `--dur-sink`,
`--dur-push`, `--dur-step`, `--dur-tab`, `--ease-settle`, and new words
for `--dur-sheet`); no colour token changed, so §6.13 and the contrast test
it feeds stand, and the new tokens are 10 §5.5's. spec §4's 1000px sidebar
breakpoint (§6.2) is unchanged. CLAUDE.md still says status is never a
colour (§6.6) and that images are downscaled to a JPEG of at most 2048px
and 1 MB (§6.10). The web's launch update gate and "Updating the app"
(#164) and the iOS-PWA viewport fix (#160) are web mechanisms with no
counterpart here (the App Store updates the app; the native tab bar is
system chrome). Nothing in this file quotes app copy, `notEncrypted` or
the app's name.

## Update log (2026-12-16: web 71efad6 → ddecb23)

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180` (#173, P9.1 and the Atmosphere
wording; #172, the boot screen's reveal) on every file this spec cites,
against 00, 02 §3.10, 03 §2.2a, §2.5, §3.2, §3.4, 09, 10, 11, 12 and 21 as
they stand, and against the build reports (TrackerKit K1.1 to K1.4,
backend S0.5, 09's verify). Changes by section:

- §1 decisions 4 and 5: the package's third library `TrackerIntelligence`
  (22), and every package target nonisolated (00 §1.2, §6.1).
- §4.7: a note that no associated domain is added until S0.6 and
  I-100, and none for the Keychain (C-17); a `CFBundleURLTypes` row
  (do not add, C-15; whether it is needed stays §8 item 7).
- §4.8: "As built": 00 §1.2's manifest is the one in the tree; TrackerKit
  builds and its tests pass on Linux with no Xcode (`swift test`, 251
  tests in 29 suites, Swift 6.4.1) **[L]**; only the app, widget and Xcode
  test targets need the Mac.
- §4.9: the test count; the Mac column follows the README (a macOS 27
  host, else a simulator).
- §5.2: `TrackerIntents` nonisolated (it said MainActor; 00 §6.1, 21
  §4.3); a `TrackerIntelligence` row (22 §9.1).
- §6.1: a rule for the composition root with several accounts (P9.1): 00
  §3.15's `AppContainer` is kept for the process and a switch rebinds its
  stores in process (02's C-127), never a reload or a rebuilt view
  tree; the shell's start-over is 11's C-197; `AppContainer.live()`
  sets `StoreSignOut.leaving`; one Keychain item per DID plus the active
  pointer in the App Group's access group (C-17); the widget and the
  intents act as the active account only (21's C-222: the store's
  `did` in the app, the widget snapshot's outside it); the accounts list
  under `tracker-accounts`; nothing in `project.yml` changes.
- §6.9: the two callback kinds as S0.5 built them (a claimed https address
  in `NATIVE_HTTPS_REDIRECTS`, the one to use; the scheme in
  `NATIVE_REDIRECT_URIS`, the fallback, with the forced consent page and
  `NATIVE_CONSENT_UNSUPPORTED`); 307, not 302; 03's
  `login(_:redirectPath:)` and `authenticate(url:callback: NativeCallback)`,
  so the `SwiftUIWebAuthenticator` sketch switches on `NativeCallback`; the
  `webcredentials:` service unverified (backend O4) and no entitlement
  until S0.6 checks it (I-100); the callback path never under
  `applinks` (O1), I-7's paths excepted from it; the owner's part is 03's
  I-61; C-15 kept for the fallback and development builds.
- §6.18: 23's `PickedFile` is TrackerKit's `WorkoutFileBytes` (09 §3.5),
  which `PickedFiles.read` returns; `route.IMPORT_ACCEPT` →
  `WorkoutRoute.importAccept`; the picker's closure hands the URLs to 09's
  `WorkoutImportViewModel.choose(_:)`; the read pattern re-run with the
  type in a separate module **[L]**; 09's `WorkoutFileReader.sniffFormat`
  named beside the JS; the size cap cites 09's C-177 and I-70;
  12's I-76 now points here (12 §7.13).
- §6.19: the points are 09's `RouteProjection.points` (10's C-188),
  from `WorkoutRoute.projectRoute`.
- §8 item 7: the service the backend's notes name, unverified (O4), and
  S0.6's check.

**What the build found, and how it was settled.**

| Report item | Settled | Ground |
|---|---|---|
| 09: `PickedFile` → `WorkoutFileBytes`, `Route.IMPORT_ACCEPT` → `WorkoutRoute.importAccept` | applied (§6.18) | 09 §3.5, its renames for 00 §5; the stub re-run |
| 09: 23 owns `WorkoutFileTypes.swift` and `PickedFiles.swift`; C-177 (no cap, a `@concurrent` TrackerKit read) | already true; cited | §6.18 |
| backend decision 1, O1, O4: the https callback, the fallback scheme, the associated domain unverified, never `applinks` | applied (§6.9, §8 item 7, I-100) | `backend-results.txt`; 03 §2.5 |
| TrackerKit builds and tests on Linux with Swift 6.4.1 | applied (§4.8, §4.9); no statement here said it needs a Mac | `swift test` run 2026-12-17 |
| r-tk-verify: `project.yml`, `Config/`, the asset catalogs and the app stubs are left for the Mac | already true: §4.3 with 00 §1.3's edits is the Mac's step | S0.2 |

**P9.1 and #172.** P9.1 adds nothing to `project.yml`, the entitlements or
Info.plist: the Keychain items share the App Group's access group already
(C-17), and the accounts list is in the app's defaults. #172's reveal
(`useBootReveal.js`, `--dur-reveal`, `html[data-vt='reveal']` in
`base.css`) rests on the web's launch update gate, which has no
counterpart here (the 2026-11-22 update log above; 11 §2.1 agrees: no update
gate on iOS, the boot view gives way at once). `tokens.css` gained only
`--dur-reveal`, a motion token, so §6.13's colours stand.

**Checked and unchanged.** `oauth-client-backend.js` still has
`claimPendingSignIn` and `CALLBACK_PARAMS` (`session`, `did`, `signin`,
`error`), which §6.9 cites; D-29 (decisions.md) changes the sign-in's
steps (11 §11.1's), not the web sheet underneath; nothing here quotes app
copy, `notEncrypted`, the Atmosphere wording or the app's name.

**Not verified.** The `webcredentials:` service and the AASA file for an
`.https` callback (S0.6); whether `ASWebAuthenticationSession.Callback`'s
`.https` matches a path with or without a trailing `/`; the SwiftUI
sketches are still not compiled (no SDK here).

### For 00 and the README

**`project.yml`, 00 §1.3 edit 11 (new).** App Info.plist file key
(`targets.Tracker.info.properties`), add:

```yaml
UTImportedTypeDeclarations:            # 23 §6.18: GPX as Apple DTS gave it, plus the MIME type
  - UTTypeIdentifier: com.topografix.gpx
    UTTypeReferenceURL: https://www.topografix.com/gpx.asp
    UTTypeConformsTo: [public.data]
    UTTypeTagSpecification:
      public.filename-extension: [gpx]
      public.mime-type: [application/gpx+xml]
```

XcodeGen 2.46.0 writes it into `Config/Tracker-Info.plist` as given
**[X]**. Add to edit 9 (not added, deliberately): a FIT declaration (no
published identifier; I-97), `CFBundleDocumentTypes` and
`LSSupportsOpeningDocumentsInPlace` (the app opens no file from Files or
the share sheet; I-99).

**New Swift files for 00 §4** (app target, synchronized folder):

| Path | Contents | Owner | Check |
|---|---|---|---|
| `Tracker/Platform/WorkoutFileTypes.swift` | `WorkoutFileTypes` (`gpx`, `allowed`) | 23 | first Mac build: §8 items 10 and 11 |
| `Tracker/Platform/PickedFiles.swift` | `PickedFile`, `PickedFiles.read(_:)` (`@concurrent`; the security-scoped read, Apple-only) | 23 (12's import sheet and 09's model call it) | the §6.18 pattern **[L]**; on device, a picked iCloud Drive file reads |

10's `RouteLine` (`Tracker/DesignSystem/Charts/RouteLine.swift`) draws
through a `Shape` as §6.19 sketches; the file and its name stay 10's.
The sketch's frame is `viewBox` (09 `route.projectRoute`'s `width` ×
`height`, 10's `RouteLine(…viewBox:…)`), not projectRoute's `box`, and
its stroke follows 10's sizes (2, 2.5, 3).

**Reconcile with 12:** 12's I-76 defaults to (a), types resolved
from the extensions at run time with a `.data` fallback. §6.18 answers
it with (a) plus (b)'s imported GPX declaration (edit 11). With both in
the tree, 12's default should become "as 23 §6.18" and drop the
competing (a), so 00 §1.3 edit 11 has one owner and one reason.

**Renames for 00 §5:** none.

**Proposed rulings:**

- **C-227.** The picked file's type never decides its format: the
  picker's allowed types only filter what can be chosen, and 09's byte
  sniff (`routeFiles.sniffFormat`) reads every file. A file's bytes are
  read off the main actor (`@concurrent`), each URL under a balanced
  security scope, held only in memory while 09 parses them, and never
  written anywhere (09's rule on the full track).
- **C-228.** No MapKit for a route: a route is drawn with SwiftUI's
  `Shape` and `Path` from 09's projection, with no basemap and nothing
  fetched (D-28); it is one image element to VoiceOver.

**Owner questions:**

- **I-97. FIT's type.** (a) No declaration; `UTType(filenameExtension:
  "fit")` (a dynamic type when nothing declares FIT). (b) An imported
  declaration under an identifier some other app may use (none was found
  published). Default (a): Apple says to use the original identifier, and
  there is none to use.
- **I-98. If files are greyed out in the picker.** (a) Keep the
  declared and extension-resolved types. (b) Accept any file (`.data`)
  and let 09's sniff refuse the rest with its `isn’t a GPX or FIT file`
  line. Default (a), switching to (b) if the first Mac check (§8 items 10
  and 11) fails. This answers 12's I-76 from this side.
- **I-99. Opening a GPX or FIT file from Files or the share sheet.**
  (a) No: import starts on a workout's page, as on the web. (b) Register
  the types (`CFBundleDocumentTypes`) and route an opened file to a
  workout picker, then the import sheet. Default (a).

**Build plan (README):** the P8.6 import item (12's import sheet, 09's
reader) needs 00 §1.3 edit 11 and the two `Platform/` files above; the
first Mac build checks §8 items 10 to 13.

**Added by the reconcile:**

- **00 §4 (files):** the `Tracker/Platform/PickedFiles.swift` row's
  contents become `PickedFiles.read(_:) -> [WorkoutFileBytes]`
  (`@concurrent`; the security-scoped read, Apple-only), with
  `WorkoutFileBytes` TrackerKit's (09, `Services/WorkoutFileReader.swift`);
  there is no `PickedFile`. No new file.
- **00 §5 (renames):** 23's `PickedFile` → `WorkoutFileBytes` (09's
  TrackerKit type); 23's `route.IMPORT_ACCEPT` → `WorkoutRoute.importAccept`;
  §6.19's `route.projectRoute` points → `RouteProjection.points`
  (`WorkoutRoute.projectRoute`, C-188); §6.9's
  `authenticate(url:callbackScheme:)` → `authenticate(url:callback:
  NativeCallback)` and `login(handle:)` → `login(_:redirectPath:)` (03's).
- **00 §6.4 (pitfall):** an account switch never rebuilds the view tree
  (no `.id(did)` on the root, no new scene content): the container stays
  and its stores are rebound in process (C-127), and the shell starts
  over by C-197.
- **00 §1.2, §6.1:** 23 §4.8 and §5.2 now agree with them (every package
  target nonisolated; `TrackerIntelligence`); 00 §1.2's note that 23 §4.8
  verified the guards still holds.
- **00 §1.3 edit 9 and §2's "Associated domains" row:** the https callback
  (03's I-61) needs an associated domain before I-7 does:
  `com.apple.developer.associated-domains: [webcredentials:<host>]` in
  `Tracker.entitlements`, added only after S0.6 confirms the service (O4)
  and I-100 names the host; when I-7 adds `applinks:`, its AASA lists
  only I-7's paths, never the callback's (O1). Until then the row stays
  "none". §2's "OAuth callback" row is 03's (`nativeCallback`, both
  kinds).
- **C-117's app-target half** (settled by the fold): §2.2's CI lines
  run 01 4.5's `.none` grep over `Tracker/`, `TrackerWidgets/` and
  `TrackerTests/` (a hit outside a `//` comment fails the step); the
  package's targets are TrackerKit's `SourceLintTests`.
- **New owner question:** I-100 (below). No new C-new: the rules this
  update follows are 02's C-127, 03's C-135, 09's C-177,
  10's C-188, 11's C-197 and 21's C-222.
- **I-100 The callback's associated domain in the project** (§6.9;
  follows 03's I-61). (a) The callback on the web app's own host:
  `webcredentials:$(TRACKER_WEB_HOST)` (00 §1.4 already has the setting),
  its AASA file served by the web project; (b) another host: a new
  `TRACKER_OAUTH_CALLBACK_HOST` setting and `webcredentials:` on it, its
  AASA there. Either way added only once S0.6's Mac check confirms the
  service, with `TRACKER_OAUTH_CALLBACK_URL` in the release xcconfig the
  https address, character for character the backend's entry. Default
  (a), with I-61's default. Touches 00 §1.3, §1.4, §2; 03.
- **README build plan:** S0.6 (first Mac build) checks §8 item 7 with 03's
  check (an `.https(host:path:)` callback reaches the app with the domain
  and file I-61 names) before the entitlement is added; S0.2's
  package half is done and builds and tests on Linux (251 tests); A5.8's
  import needs `PickedFiles` returning `WorkoutFileBytes` (09's placement).

Read against the web at `ddecb23` (PRs #163, #166 to #169) where this file
leans on it: `src/services/routeFiles.js` (`sniffFormat`,
`MAIN_THREAD_MAX_BYTES`, `readWorkoutFiles`), `routeParse.worker.js`,
`src/utils/route.js` (`IMPORT_ACCEPT`, `projectRoute`),
`src/ui/charts/RouteLine.jsx`, `src/screens/shared/RouteFigure.jsx`,
`src/screens/tracker/workout/ImportSheet.jsx`, and D-28 in
`docs/design/decisions.md`. Apple's APIs for the new sections were
fetched as DocC JSON on 2026-12-16 (§9's added line); the GPX declaration
is from a forum post (secondary, marked). XcodeGen 2.46.0 was built here
from its tag to render edit 11 **[X]**; the read pattern and the `Shape`
isolation stub were compiled with Swift 6.4.1 **[L]** (scratch
`/tmp/claude-0/s/917178381920/scratchpad/spec21-23-write/swift/picked/`,
`swift/shape/`, `swift/scoped/`, `xg/`).

| Section | Change | Source |
|---|---|---|
| §4.7 | `UTImportedTypeDeclarations` (file key); document types not added | §6.18 |
| §6.18 (new) | `.fileImporter`, security-scoped URLs (not in corelibs Foundation), the GPX imported type, no FIT declaration, the allowed types, reading off the main actor, no size cap | DocC; forum 761431; `routeFiles.js`, `route.js#IMPORT_ACCEPT` |
| §6.19 (new) | a route with `Shape` and `Path`, a constant stroke, `Canvas` compared, one image to VoiceOver, no MapKit | DocC; `RouteLine.jsx`, `route.js#projectRoute`; D-28 |
| §8 | items 10 to 13 | — |
| §9 | the symbol pages and the forum thread | — |

**Checked and unchanged.** No Apple API this file already cites was
re-researched, and no tag changed. Phase 8's other web changes (units,
metrics, private columns, areas, workouts) are data and screens, none of
which needs a project, toolchain or Info.plist change: no new target,
entitlement, capability or background mode. `src/ui/tokens.css` did not
change. #166 (granular OAuth scopes) is the BFF's, #168's
legal pages are web pages (24 carries the native links), and #167 (motion)
is 10's. Nothing here quotes app copy, `notEncrypted` or the app's name.

**Verification (adversarial), 2026-12-16.** A second agent checked 21
claims against the web at `HEAD` (`ddecb23`, read with `git show`) and
against Apple's DocC JSON, which it fetched again itself and parsed with
`python3 -I`.

What passed:

- `IMPORT_ACCEPT` verbatim.
- `sniffFormat`'s order: `.FIT` at offset 8, a BOM, whitespace, `<?xml`
  or `<gpx`, then the extension.
- `MAIN_THREAD_MAX_BYTES`: GPX 6 MB, FIT 1 MB.
- `FILE_PROBLEMS`' `isn’t a GPX or FIT file`.
- RouteLine's `xMidYMid`/`xMaxYMid meet`, `non-scaling-stroke`,
  `role="img"`, and its heights of 48, 88 and 180.
- `projectRoute`'s return.
- `fileImporter`'s declaration and both quotes;
  `startAccessingSecurityScopedResource` (iOS 8, "leaks kernel
  resources").
- `UTType(importedAs:conformingTo:)` (iOS 14), and
  `UTType(filenameExtension:conformingTo:)`'s "may provide a dynamic
  type".
- `Shape`'s `nonisolated protocol Shape : Sendable, Animatable, View`
  (iOS 13); `isImage` (iOS 13); `accessibilityAddTraits` (iOS 14).
- 00 §1.3's numbering (edit 10 exists, edit 9 is "Not added").
- 12's route and import-sheet sections as cited.
- `tokens.css` unchanged since `71efad6`.

The diff covers every in-scope web change that touches this file.

Corrections made:

- §6.19's `RoutePath` framed its points by a `box`, the name of
  `projectRoute`'s drawn bounds. The points live in its `width` ×
  `height` viewBox, so a caller passing `box` would misplace the line. It
  is now `viewBox`, matching 10's `RouteLine(…viewBox:…)`, and the fit
  is named as 10's `RouteLineLayout`. The corrected `path(in:)` was
  compiled as a stub (`swiftc` 6.4.1, `-default-isolation MainActor`,
  Foundation's `CGRect`; `spec21-23-verify/swift/route/`). It places a
  0 0 100 100 viewBox in a 300 × 88 rect at x 106 to 194 centred and at
  212 to 300 aligned to the end, as SVG's `meet` does **[L]**.
- The sketch stroked a `.md` (88 pt) route at 2. RouteLine's CSS gives
  `.sm` 2, `.md` 2.5 and `.lg` 3, and the comment now lists all three.
- Two references named 09 by a Swift type (`Route.IMPORT_ACCEPT`,
  `Route.projectRoute`). They now use JS names, as the brief requires (09
  is being written at the same time).
- "12's I-76 is answered here" hid that 23's answer is not 12's
  default (a). The text now says so, and "For 00" asks reconcile to
  point 12 here.

Still unverified: the writer's [X] (XcodeGen 2.46.0) and [L] runs, not
repeated. Also: the GPX declaration (a secondary forum source); whether
a dynamic FIT type can be picked; which thread runs `onCompletion`; and
whether a `.scaleEffect` scales a stroke.

### Build (2026-12-17: TrackerKit S0.8 and K2.1 to K2.1c)

The package grew with S0.8's fixtures and Phase 2's first items (04's
dates and durations, 07's units and figures, 09's workouts, routes and
file readers), all built and tested on Linux; nothing in this file's
Apple-only half changed. Changes by section:

- §4.8: Build (2026-12-17): the Linux run's count, 480 tests in 45 suites
  after S0.8 and K2.1 to K2.1c **[L]**.
- §4.9: Build (2026-12-17): the test count in the package row (480 in 45).

### Merge (2026-12-17: main `42a9fe7`, #177 and #175)

The merge of main brought #177's goal plan into 01's model and 04's
`Dates.dayStamp` and `stampDay` into the package: 7 more tests, none of
them in this file's Apple-only half. Changes by section:

- §4.8: Merge (2026-12-17): the Linux run's count, 487 tests in 45
  suites after the merge **[L]**.
- §4.9: Merge (2026-12-17): the test count in the package row (487 in 45).

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Read against `git diff 2ac5180 9c1794f` (#177) and `git diff 3ecea517 7ad3c23e` (#176) on
every web file this spec cites, and against 10 §6.5, §9.4 and §12 item 16, 11 §2.3 and
§7.1, 12 §7.4, §8.4 and §10.3, 13 §15.1 and 14 §6.6 as they stand. The new declarations
were read from Apple's DocC JSON on 2026-12-18 (§9). Changes by section:

- Front matter: Update (2026-12-17, web `7ad3c23`): the spec follows the web at
  `7ad3c23`.
- §6.6: Update (2026-12-17, web `7ad3c23`): "Scroll edges: what 10 §6.5 rests on, to
  check on the Mac". The declarations of `onScrollGeometryChange(for:of:action:)` and
  `ScrollGeometry` (iOS 18), `scrollIndicatorsFlash(onAppear:)` and `(trigger:)`,
  `onContinuousHover(coordinateSpace:perform:)` (iOS 17), `HoverPhase`,
  `safeAreaInset(edge:…)`, `safeAreaBar(edge:…)` and `scrollEdgeEffectHidden(_:for:)`
  (iOS 26, neither used), `mask(alignment:_:)` and `GCKeyboard.coalesced`, each
  **[Vold]** or **[V26]**, none deprecated; what their pages say that 10 leans on; and
  seven device checks, each **[?]**, with what 10 assumes of it: the offsets and a
  bounce, a `List` or `Form`, nested scroll views, the indicator flash, the hover under a
  pointer and a Pencil, the system's edge effect beside a `.safeAreaInset` bar with and
  without the tab bar (11's and 12's Save bars above it), and a mask over the focus
  effect. The reconcile's packet (from 10, 11 and 13's verifier) asked for it.
- §8: Update (2026-12-17, web `7ad3c23`): item 14 points to §6.6's checks.
- §6.6: Reconcile: device check 1's bounce follows 10 §6.5's decision (`box` holds the
  position to `0...max(room, 0)`; the web's `Math.abs` is for a right-to-left `scrollLeft`),
  so a pull past a box's top shows no start fade; it checks that the offsets run before zero.
- §9: Update (2026-12-17, web `7ad3c23`): the symbol pages read for §6.6, fetched
  2026-12-18.

**Checked and unchanged.** #177 changed none of the web files this spec cites
(`tokens.css`, `base.css`, `RunningClock.jsx`, `useBootReveal.js`, `route.js`,
`routeParse.js`, `RouteLine.jsx`, `RouteFigure.jsx`, `routeFiles.js`,
`routeParse.worker.js`, `ImportSheet.jsx`, `oauth-client-backend.js`); its pace toward a
goal is data and screens (04, 05, 12). #176 changed two of them: `tokens.css` gained
`--fade-edge` and `--fade-foot`, two lengths and no colour, so §6.13's colours and the
contrast test stand; `base.css` gained the scroll-edge mask, which is 10 §6.5's, and its
#172 lines that the 2026-12-17 reconcile cites are unchanged. Books and Films add no
target, entitlement, capability, Info.plist key or background mode: the catalogue
(`https://bookhive.buzz`, `https://query.wikidata.org/sparql`) and the partners' records
are HTTPS calls (14's `CatalogService` and `LibraryService`), so App Transport Security
needs nothing, and 14's covers use §6.14's `AsyncImage`. CLAUDE.md still says status is never a colour (§6.6) and
that images are downscaled to a JPEG of at most 2048px (§6.10); spec §4's 1000px
breakpoint (§6.2) is unchanged. No Apple API this file already cited was re-researched,
and no tag changed. Nothing here quotes app copy, `notEncrypted` or the app's name.

### For 00 and the README

- No new Swift file, suite, ruling or owner question from 23, and no build-plan change.
- README, Known risks ("The scroll edges and the stars") and A4.2: the APIs they name as
  "not in 23's verified list" now have their declarations in 23 §6.6 (DocC, 2026-12-18);
  their behaviour stays unverified, and §6.6 lists the device checks (§8 item 14).
  `GCKeyboard.coalesced`'s declaration is there too. The VoiceOver double-tap on
  `StarRating` is 10's and not listed here.

## Update log (2026-12-25: as built)

Built (README S0.1, S0.3, S0.6, A4.3) with Xcode 27.2 (27B52), Swift 6.4.2, the iOS
27.2 simulators and XcodeGen 2.48.0, which adds `buildArchitectures = "Automatic"` to
the scheme and is identical on a second run. Corrected in place: §4.1, §6.1's rules,
§6.14, §6.18, §8. The rest, where this spec and the files differ:

| Section | As built |
|---|---|
| §4.3 | the scene manifest is written out with multiple scenes false, since the generated one says true (00 §2); the widgets' target sets `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME` itself; a fifth source folder, `TrackerGlance/`, holds the widgets' faces and is compiled into the extension and, in Debug, the app |
| §6.1 | an optional `@State private var x: T?` given a value in `init` as `x = …` compiles and the value is lost: write `_x = State(initialValue:)` |
| §6.6 | a scroll view's box is its `visibleRect`: `containerSize` includes the insets |
| §6.7 | an empty `.swipeActions` still lets a row slide, so it is put on only where there is an action; rows in a scroll view are dragged with `.reorderable()` in a `.reorderContainer`; `contextMenu(preview:)` gets none of the app's environment |
| §6.9 | the callback's exact address is checked and the server is asked whose session it is before it is kept |
| §6.10 | `ImagePrep.prepare(_ item:) async throws`, one picture at a time, so one that can't be read is said |
| §6.18 | a picked file is read through `NSFileCoordinator` (one still in iCloud is fetched first), up to 100 MB; I-97 and I-98 stay on their defaults, the `.data` fallback not needed |
