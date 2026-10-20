# 21 · App Intents, App Shortcuts and Siri (iOS 27)

Status: research + design, 2026-10-20. Target: Xcode 27 (Swift 6.4), Swift 6
language mode, deployment target iOS 27.0, SwiftUI app. Nothing here is built
yet; this is the contract for the `TrackerIntents` layer of the native port.

How to read the tags used throughout:

- **[27]**: verified in the iOS 27 SDK documentation (symbol page says
  "iOS 27.0", or the June 2026 App Intents updates page / iOS 27 release notes
  say so).
- **[26]**, **[26.4]**, **[18]**, **[17]**, **[16]**: older API, verified still
  current (not deprecated) in the iOS 27 docs.
- **[deprecated]**: marked deprecated in the iOS 27 docs; do not use.
- **[unverified]**: from a WWDC26 transcript, a third-party source, or my own
  inference; check it in Xcode 27 before relying on it. The full list is in
  §17.

Method: Apple's DocC JSON (`developer.apple.com/tutorials/data/documentation/...json`)
was read directly for availability and declarations, plus the WWDC26 session
pages, the iOS 27 and Xcode 27 release notes, and the HIG. Sources are in §18.

---

## 0. The short version

1. **Siri reaches a habit tracker through App Shortcuts, not schemas.** None of
   the App Intents schema domains covers habits, health or measurements. The
   iOS 27 docs say people can use natural language with Siri if you "adopt app
   schemas … **or provide App Shortcuts**", and the HIG says App Shortcuts are
   the way to expose actions "if your app's functionality falls outside of
   these areas". So the core voice surface is **9 App Shortcuts** (the limit
   is 10), with parameterized phrases over tracker entities.
2. **The schemas we can adopt honestly** are `.system.open` [27] (open a
   tracker), `.system.searchInApp` [27] (search trackers) and, optionally, the
   `.journal` domain for list-tracker entries. `.journal` is Shortcuts-only:
   per the docs it "doesn't make your conforming types discoverable by Apple
   Intelligence and Siri". Do **not** adopt `.clock.createTimer`. It models a
   countdown timer with `duration` and `durationRemaining`, and our time
   substrate is an open-ended stopwatch session. Apple says to "only apply
   schemas for actions and content that genuinely match the domain's intended
   purpose".
3. **Siri AI's other channels still work for us without a schema:**
   - Spotlight semantic index (`IndexedEntity` [18] + `IndexedEntityQuery` [27]).
   - Onscreen awareness: an entity that conforms to `Transferable`, annotated
     with `appEntityIdentifier` [18.4].
   - Donations (`IntentDonationManager` [16]).
   - Cross-device continuation (`SyncableEntity` [27]). AT-URIs are already
     stable, so this needs no extra work.
   - Confirmation context (`OwnershipProvidingEntity` [27]). Public PDS
     trackers map to `.public` and group-space trackers to `.shared`.
4. **Project shape:**
   - Intents, entities, snippets and `ActivityAttributes` go in an iOS-only
     package target `TrackerIntents`. It depends on the Linux-safe
     `TrackerKit` and declares `public struct TrackerIntentsPackage: AppIntentsPackage {}`.
   - The app target and the widget extension each declare their own
     `AppIntentsPackage` that includes it.
   - The single `AppShortcutsProvider` lives in the **app target**.
   - Data is shared through one App Group container.
   - Writing intents set `allowedExecutionTargets` [27] to `.main`.
5. **Timer:** `StartTimerIntent` and `StopTimerIntent` adopt
   `LiveActivityIntent` [17]. That is the documented way to start a Live
   Activity while the app is in the background. The Live Activity counts up
   with `Text(timerInterval:pauseTime:countsDown:false)` and has a Stop
   `Button(intent:)`. A Control Center `ControlWidgetToggle` [18] drives the
   same intent through `SetValueIntent` [18].
6. **Swift 6:**
   - Every intent, entity, query and provider is `Sendable` (the protocols
     inherit `Sendable` and `SendableMetatype`).
   - Use `static let` for metadata, and make titles **literal constants**,
     because metadata is extracted at build time.
   - Keep the intents target on the package default, `nonisolated`, and hop to
     `@MainActor` only for UI and ActivityKit.
   - `@Dependency` values must be `Sendable`.

---

## 1. What is new in iOS 27 for this layer (verified)

From Apple's "App Intents updates", June 2026 section, cross-checked against
each symbol's availability:

| API | Avail. | What it does | Use here |
|---|---|---|---|
| `@AppIntent(schema:)` / `@AppEntity(schema:)` / `@AppEnum(schema:)` | [18], re-emphasized for 27 | Conform to an App Schema. **Replaces the deprecated `@AssistantIntent/@AssistantEntity/@AssistantEnum(schema:)`** | `.system.open`, `.system.searchInApp`, optional `.journal` |
| `.system.open`, `.system.searchInApp` schemas | [27] | Open an entity; re-run Siri's search string in-app. `searchInApp` was formerly `.system.search` | Open tracker, search trackers |
| `.notes.*` schemas (`createNote`, `updateNote`, `appendText`, entity `note`) | [27] | Siri AI-enabled notes actions | **Option only**, see §16 |
| `.clock.createTimer` etc. | [27] | Countdown timers and alarms | **Not adopted** (wrong model) |
| `SyncableEntity`, `SyncableEntityIdentifier<Local, Stable>` | [27] | Declares an entity `id` that is stable across devices, so Siri can move a conversation between devices | All entities (AT-URI ids) |
| `OwnershipProvidingEntity` + `EntityOwnership` (`.public`, `.shared`, `.unknown`, OptionSet) | [27] | System asks for confirmation, with context, when acting on shared or public entities | `TrackerEntity` |
| `IndexedEntityQuery` (`reindexEntities(for:indexDescription:)`, `reindexAllEntities(indexDescription:)`) | [27] | Spotlight can ask the query to re-donate | `TrackerEntityQuery` |
| `IntentExecutionTargets` / `static var allowedExecutionTargets` (`.main`, `.appIntentsExtension`, `.widgetKitExtension`, `.default`) on `AppIntent` **and** `EntityQuery` | [27] | Pin which process runs an intent or query (the WWDC26 session calls it `ExecutionTargets`; that is a typealias on `AppIntent`) | Writes → `.main` |
| `LongRunningIntent` + `performBackgroundTask(options:operation:onCancel:)`, `LongRunningTaskOptions` | [27] | Run past the 30 s background limit while reporting progress | Data export / backfill only |
| `CancellableIntent` + `withIntentCancellationHandler(operation:onCancel:isolation:)`, `IntentCancellationReason` (`.timeout`, `.userCancelled`) | [26.4] | Cleanup on cancel | Not needed v1 |
| `EntityCollection<Entity>` | [27] | Parameter that carries ids only, without resolving entities | Not needed v1 |
| `@UnionValue` + `AppUnionValue` / `AppUnionValueCasesProviding` metadata | macro [18], protocol [27] | One parameter of several types | Not needed v1 |
| `IntentValueRepresentation` (typealias `AppEntity.ValueRepresentation`) | [26.4] | Bridge an entity to `IntentPerson`, `PlaceDescriptor` and similar | Not needed |
| `RelevantEntities` | [27] | Media suggestions during workouts | **Media only**; not us |
| `RunSystemShortcutIntent(shortcut:)` + `SystemShortcut` | [27] | A widget `Button` that runs a user-chosen App Shortcut, custom shortcut, system action or app | Optional "launcher" widget |
| `IntentSystemContext.isVoiceOnly` | [27] | Know when there is no screen | Dialog length |
| `AppIntentError(description:)` | [27] | Localized failure text | All intents |
| `UNMutableNotificationContent.appEntityIdentifiers` | [27] | Annotate notifications with entities | Check-in reminders |
| `isDynamicIslandLimitedInWidth` (SwiftUI env) | [27] | Narrow Dynamic Island in landscape or on "iPhone Duo" | Timer Live Activity |
| **App Intents Testing** framework (`IntentDefinitions`, `AppIntentDefinition.makeIntent(...)`, `.run()`, `entities(matching:)`, `spotlightQuery(_:)`, `viewAnnotations()`) | [27] | Out-of-process intent tests in a UI-test bundle | §15 |

Still current from earlier releases and used below:

- `SnippetIntent`, `ShowsSnippetIntent`, `reload()` [26] (interactive snippets)
- `supportedModes` / `IntentModes` with `.foreground(.immediate | .dynamic | .deferred)` [26], and `systemContext.currentMode` [26]
- `UndoableIntent` [26]; `TargetContentProvidingIntent` + `.onAppIntentExecution` [26]
- `@ComputedProperty` / `@DeferredProperty` [26]
- `requestChoice(between:dialog:)` [26]
- `AppShortcutsProvider` [16]; `IndexedEntity` [18]
- `ControlWidget*` [18], `SetValueIntent` [18]; `LiveActivityIntent` [17]
- `SetFocusFilterIntent` [16]; `AppIntentsPackage` [17]. Swift packages and
  static libraries are supported since Xcode 26 (WWDC25-275).

**Deprecated (do not use):**

- `openAppWhenRun`: use `supportedModes`.
- `ForegroundContinuableIntent`: use `supportedModes` and `continueInForeground(_:alwaysConfirm:)`.
- `LiveActivityStartingIntent`: use `LiveActivityIntent`.
- `AudioStartingIntent`.
- `@AssistantIntent/@AssistantEntity/@AssistantEnum(schema:)`.
- `AppShortcut.init(intent:phrases:shortTitle:systemImageName:)` with
  *optional* title and image: use the non-optional overload.
- `IntentParameter.requestValue(_:) -> any Error`: use the `async throws -> Value` overload.
- `AppShortcutParameterPresentationTitle`.
- `Activity.request(…startDate:)`: use `start:`.
- Schema changes: `journal.search` is deprecated, and `calendar.deleteEvents`
  was renamed to `calendar.deleteEvent`.

**iOS 27 release-note items that affect us:**

- `AppEntity` instances have a **10 MB cumulative size limit** including child
  properties; exceeding it can crash the app.
- *Known issue:* "Non-SF Symbol custom images for entities might not appear in
  Siri results for third-party apps". **Use SF Symbols** in
  `DisplayRepresentation` images.
- Fixed in 27: "Siri might not resolve some entity types when your app has
  provided only an `EntityStringQuery`".
- Fixed in Xcode 27: an App Shortcut phrase with an App enum value could give
  unexpected Siri responses. We use one (`MoodLevel`).
- Shortcuts known issue: intents using `Duration` can fail with "Describe a
  change". We avoid `Duration` parameters and pass minutes as `Double`.

**SiriKit:** the SiriKit docs now say SiriKit, Intents and IntentsUI "continue
to provide legacy support … To … integrate your app with Apple Intelligence and
Siri AI, use the App Intents framework." `INIntent` is not marked deprecated in
the docs. Several third-party posts say "SiriKit deprecated"; that overstates
what the docs say. We have no SiriKit code, so this does not matter for us.

---

## 2. What Siri on iOS 27 can and cannot do with this app

"Siri AI" is Apple's name in the iOS 27 docs and HIG for the Apple
Intelligence-powered Siri ("On supported devices, Siri AI introduces a version
of Siri powered by Apple Intelligence"). It draws on four things an app
provides:

1. **App Shortcuts** (phrases): our main voice entry points. They work on every
   Siri, not only Siri AI. They also show in Spotlight, in the Shortcuts app
   and on the Action button with no setup ("available as soon as someone
   installs your app").
2. **Schemas** (intents, entities, enums): Siri AI matches them "to phrases
   people say in everyday conversation" without custom phrases. We only qualify
   for `.system.open` and `.system.searchInApp`. "Open my Water tracker" and
   "Find reading in [app]" work through these.
3. **Entities in the Spotlight semantic index** (`IndexedEntity`). Apple
   Intelligence "uses the semantic search capabilities of Spotlight to find
   your app's content, even when someone describes it vaguely". This also fills
   entity parameters. Index trackers (and folders); do not index every entry.
4. **Onscreen context.** Annotate views and `NSUserActivity` with entity ids.
   With the entity `Transferable`, Siri can refer to "this tracker". Apple
   documents this (June 2025 update) as working "without adopting an assistant
   schema". Our `Transferable` export is a plain-text summary, so "summarize
   this" or "send this to Mia" has real content to work with.

Plus **donations**: donate in-app logs as intents and Siri learns the routine
("log water ~09:00"), surfacing predictions on the Lock Screen and in Siri
Suggestions.

**What we cannot get:**

- Free-form "log 3 glasses of water" handled by Siri AI's own language model
  without an App Shortcut. There is no health, habit or measurement domain.
- Siri AI showing our snippet views. `ShowsSnippetView` docs: "When someone
  performs an action with Siri AI that invokes your app intent, the system
  might not display the `ShowsSnippetView` you return."
- Calling another app's intents directly. Siri and Shortcuts orchestrate
  (WWDC26 group lab Q&A, third-party report).

**So:**

- Every App Shortcut phrase must work as a spoken sentence.
- Every result must carry a full spoken `IntentDialog`; check
  `systemContext.isVoiceOnly` [27] and keep the result short.
- Snippets are an extra for Shortcuts and Spotlight, never the only answer.

Siri AI availability (device classes, waitlist or beta label) is reported only
by third parties [unverified]. App Shortcuts are the path that degrades
gracefully either way.

Copy rules for dialogs (HIG Siri + this repo's spec §7):

- **Omit the app name** from responses; the system attributes them already.
- One fact, short. Keep it device-independent and readable aloud with no
  screen. Never phrase status as a colour.
- Errors are specific, and a lock carries its reason. Example: "Posts is filled
  from your Bluesky posts, so it can't be logged by hand."

---

## 3. Targets, packages and process model

```
TrackerPackages/ (local SwiftPM package)
├─ TrackerKit            Foundation-only core; compiles and tests on Linux (doc 1x)
│   └─ IntentFacade.swift   protocol TrackerIntentService + Sendable snapshots
└─ TrackerIntents        iOS-only: import AppIntents, ActivityKit, CoreSpotlight, SwiftUI, WidgetKit
    ├─ TrackerIntentsPackage.swift   public struct TrackerIntentsPackage: AppIntentsPackage {}
    ├─ Entities/  Queries/  Intents/  Snippets/  LiveActivity/  Focus/
App target (Tracker.app)
    ├─ TrackerAppIntentsPackage: AppIntentsPackage (includedPackages: [TrackerIntentsPackage.self])
    ├─ TrackerShortcuts: AppShortcutsProvider   ← must be here (one provider per app)
    └─ registers AppDependencyManager dependency in App.init
Widget extension (TrackerWidgets.appex)
    ├─ TrackerWidgetsIntentsPackage: AppIntentsPackage (includes TrackerIntentsPackage)
    ├─ widgets (interactive), ControlWidgets, ActivityConfiguration (timer)
    └─ registers a dependency in the WidgetBundle init
(no App Intents extension in v1, see §3.4)
```

### 3.1 Package manifest

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TrackerPackages",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"]),
        .library(name: "TrackerIntents", targets: ["TrackerIntents"]),
    ],
    targets: [
        // Foundation only. `swift build --target TrackerKit` / `swift test` on Linux.
        .target(name: "TrackerKit"),
        // Apple-only: never built on Linux (it imports AppIntents/ActivityKit).
        .target(name: "TrackerIntents", dependencies: ["TrackerKit"]),
        .testTarget(name: "TrackerKitTests", dependencies: ["TrackerKit"]),
    ],
    swiftLanguageModes: [.v6]
)
```

Do **not** add `.defaultIsolation(MainActor.self)` to `TrackerIntents`; see §4.
The string form `.iOS("27.0")` avoids relying on a `.v27` enum case in a given
tools version.

**Is a SwiftPM package OK for intents?**

- WWDC25-275 says: "Previously … frameworks and dynamic libraries. Now you can
  put them in Swift Packages and static libraries."
- WWDC25-244 adds: "When using App Intent types across targets, you must
  provide the runtime with additional information about each target", which is
  the `AppIntentsPackage` in the package *and* in every consuming target.
- **Conflict:** the iOS 27 article "Configuring the runtime behavior of your app
  intents" still says: "If you want to distribute app intents in a Swift
  Package, configure the package as a shareable binary framework".
- **Plan:** start with the local package. If the build-time metadata
  extraction misses package types (intents absent from the Shortcuts action
  library), convert `TrackerIntents` into an Xcode **framework target**
  (dynamic). DTS's long-standing advice is to prefer framework targets.
  [unverified which one Xcode 27 needs]

```swift
// TrackerIntents/TrackerIntentsPackage.swift
import AppIntents
public struct TrackerIntentsPackage: AppIntentsPackage {}

// App target
import AppIntents
import TrackerIntents
struct TrackerAppIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TrackerIntentsPackage.self] }
}

// Widget extension: same shape, its own type name.
struct TrackerWidgetsIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TrackerIntentsPackage.self] }
}
```

The `AppShortcutsProvider` goes in the **app target**. A DTS engineer on the
forums: "you should have an AppShortcutProvider declared in your main app
target". WWDC25-244: "Your app should define a single provider".

### 3.2 Entitlements, capabilities, Info.plist

| Where | Key | Value / note |
|---|---|---|
| App + widget ext (+ intents ext if added) | `com.apple.security.application-groups` | `["group.to.atpota.tracker"]` (placeholder id; format `group.<name>`) |
| App + extensions that must call the BFF | `keychain-access-groups` | `$(AppIdentifierPrefix)to.atpota.tracker.shared`, only if an extension sends network writes (v1: no, see §3.4) |
| App Info.plist | `NSSupportsLiveActivities` | `YES` (needed to start the timer Live Activity) |
| App Info.plist | `NSSupportsLiveActivitiesFrequentUpdates` | not needed; the timer counts locally |
| App Info.plist | `NSUserActivityTypes` | `["to.atpota.tracker.viewTracker", "to.atpota.tracker.checkIn"]` for the onscreen `userActivity` types |
| App Info.plist (optional) | `CFBundleIcons › CFBundlePrimaryIcon › NSAppIconActionTintColorName`, `NSAppIconComplementingColorNames` | Colours of the App Shortcuts platter (asset-catalog colour names) |
| App Info.plist | `CFBundleDisplayName` | The spoken `\(.applicationName)`. Name is still TBD (working title) |
| Siri capability (`com.apple.developer.siri`) | **not needed** for App Intents / App Shortcuts. It belongs to SiriKit `INIntent` handlers. [unverified: no Apple page states it outright; forum DTS replies tie the entitlement to `IntentHandler`] |

Spoken alternative app names: the SiriKit-era Info.plist key
`INAlternativeAppNames` exists. Whether App Shortcut matching honours it on
iOS 27 is [unverified]. Don't rely on it while the product name is open.

### 3.3 Shared data via the App Group

One container is the source for the app, widgets, controls and the Live
Activity:

```swift
import Foundation

public enum SharedContainer {
    public static let groupID = "group.to.atpota.tracker"
    public static var url: URL {
        guard let url = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupID) else {
            preconditionFailure("App Group \(groupID) missing from entitlements")
        }
        return url
    }
    /// Small values that widgets/controls read synchronously (running clock mirror, focus).
    /// Computed, not a `static let`: no shared global state for Swift 6 to object to.
    public static var defaults: UserDefaults {
        guard let d = UserDefaults(suiteName: groupID) else { preconditionFailure("App Group missing") }
        return d
    }
}

// ── SharedClockMirror.swift (TrackerIntents) ──
import WidgetKit
import TrackerKit

/// The running-clock mirror that controls, widgets and the Live Activity read without the store.
public enum SharedClockMirror {
    static let key = "runningClock"
    public static func read() -> RunningClockSnapshot? {
        guard let data = SharedContainer.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(RunningClockSnapshot.self, from: data)
    }
    @MainActor
    public static func write(_ clock: RunningClockSnapshot?) {
        if let clock, let data = try? JSONEncoder().encode(clock) {
            SharedContainer.defaults.set(data, forKey: key)
        } else {
            SharedContainer.defaults.removeObject(forKey: key)
        }
        ControlCenter.shared.reloadControls(ofKind: "to.atpota.tracker.control.timer")   // [18]
        WidgetCenter.shared.reloadTimelines(ofKind: "to.atpota.tracker.widget.today")
    }
}
```

Put these in the group container:

- the offline snapshot and the outbox (the store's on-disk state; the iOS
  equivalent of the web app's localStorage snapshot and IndexedDB outbox);
- a tiny "running clock" mirror for the control and widget value providers;
- the active Focus configuration.

Multi-process rules:

- SQLite in WAL mode (or SwiftData pointed at the group URL) handles a reader
  in the widget while the app writes.
- If a second process ever *writes*, coordinate (`NSFileCoordinator`, or a
  Darwin notification `CFNotificationCenterPostNotification` on the darwin
  centre) so the app reloads and flushes the outbox.
- `SharedClockMirror.write` is `@MainActor`. Intents call it with `await` from
  their nonisolated `perform()`. It is also the single place that reloads the
  timer control and the Today widget.

### 3.4 Which process runs what

The rules (from "Configuring the runtime behavior of your app intents"):

- App bundle code runs in foreground or background.
- Extension code runs **background only**.
- `OpenIntent`, `ShowInAppSearchResultsIntent`, `PlayVideoIntent`,
  `StartWorkoutIntent` and `LiveActivityIntent` configure `supportedModes` to
  foreground automatically. For `LiveActivityIntent` this means it runs in the
  app process; its own docs say "the system launches your app process without
  opening the app".
- WidgetKit controls run their intent "from the extension in the background".
- iOS 27's `allowedExecutionTargets` lets an intent or query pin its process.

Decision for v1:

- **No App Intents extension.** Writes need the store, the outbox flush and the
  BFF session, and those live in the app.
- Every **mutating** intent declares
  `static var allowedExecutionTargets: IntentExecutionTargets { .main }`.
  Session 345's own example labels a write intent "needs the main app → `.main`".
- **Read-only** intents and queries keep the default (any target), so a widget
  or control can resolve entities from the shared container without waking the
  app.
- Whether `.main` overrides "controls run in the widget extension" is only
  shown in the session, not stated on a doc page [unverified]. So the store
  must also accept a write from the widget process: append to the shared outbox
  file, then post a Darwin notification. The app flushes on its next wake.
  Offline-first already makes this safe.

Add an App Intents extension later only if cold-start latency of background app
launches shows up in testing. Its principal is
`@main struct TrackerIntentsExtension: AppIntentsExtension {}` [16]. When added,
mutating intents can become `[.main, .appIntentsExtension]`.

### 3.5 The one seam: `@Dependency`

```swift
// TrackerKit/IntentFacade.swift: Foundation only, Linux-safe. Names are placeholders
// until the TrackerKit doc fixes them; the shape is what matters.
import Foundation

public struct TrackerSnapshot: Sendable, Hashable, Identifiable {
    public var id: String              // AT-URI: at://did/to.atpota.tracker.number/rkey
    public var name: String
    public var substrate: String       // number | time | list | dataset | project
    public var inputMethod: String?    // toggle | counter | value | rating | clock | note | composer | choice | form
    public var unit: String?
    public var ratingRange: ClosedRange<Int>?
    public var categories: [String]    // time
    public var vocabulary: [String]    // list choice mode
    public var summary: String?        // description
    public var labelID: String?        // brick | slate | mustard | moss | plum | kraft
    public var inSpace: Bool           // written to a permissioned repo (personal or group space)
    public var inGroupSpace: Bool
    public var isConnected: Bool       // auto-tracked: manual logs refused
    public var isArchived: Bool
    public var isMood: Bool            // the account's mood tracker (preset id), see RateMoodIntent
}

public struct CheckInSnapshot: Sendable, Hashable { public var id: String; public var name: String; public var trackerCount: Int }
public struct FolderSnapshot: Sendable, Hashable { public var id: String; public var name: String }
public struct RunningClockSnapshot: Sendable, Hashable, Codable { public var trackerID: String; public var trackerName: String; public var category: String?; public var startedAt: Date; public var labelID: String? }
public struct SessionSnapshot: Sendable, Hashable { public var trackerName: String; public var seconds: Int; public var category: String? }
public struct ClockChange: Sendable { public var started: RunningClockSnapshot; public var stoppedPrevious: SessionSnapshot? }
public struct DayProgressSnapshot: Sendable { public var done: Int; public var total: Int; public var remaining: [TrackerSnapshot] }

/// Implemented by the app's offline-first store (optimistic local write + outbox op).
/// Every method returns after the LOCAL write; network flush happens later.
public protocol TrackerIntentService: Sendable {
    func trackers() async throws -> [TrackerSnapshot]                 // not archived
    func trackers(ids: [String]) async throws -> [TrackerSnapshot]
    func folders() async throws -> [FolderSnapshot]
    func checkIns() async throws -> [CheckInSnapshot]
    func nextCheckIn(now: Date) async throws -> CheckInSnapshot?       // utils/checkin.js port
    func logNumber(trackerID: String, value: Double, day: Date) async throws -> Double
    func setDone(trackerID: String, done: Bool, day: Date) async throws
    func clearDay(trackerID: String, day: Date) async throws
    func startClock(trackerID: String, category: String?) async throws -> ClockChange
    func stopClock() async throws -> SessionSnapshot?
    func runningClock() async throws -> RunningClockSnapshot?
    func addListEntry(trackerID: String, text: String, title: String?, choice: String?) async throws
    func todayProgress(now: Date) async throws -> DayProgressSnapshot
    func streak(trackerID: String, now: Date) async throws -> Int      // goals.js deriveGoalStatus port
}
```

```swift
// TrackerIntents/TrackerBackend.swift
import AppIntents
import TrackerKit

/// What `@Dependency` resolves. A final class with only `let` Sendable storage is Sendable,
/// which `AppDependencyManager.add(key:dependency:)` requires (`Dependency: Sendable`,
/// `@autoclosure @escaping @Sendable () -> Dependency`).
public final class TrackerBackend: Sendable {
    public let service: any TrackerIntentService
    public init(service: any TrackerIntentService) { self.service = service }
}
```

Register in **every process** that can run an intent, before any intent runs:

```swift
// App target. With Xcode 27's default MainActor isolation for app targets, App.init is @MainActor: fine.
@main
struct TrackerApp: App {
    init() {
        let backend = TrackerBackend(service: AppStore.shared.intentService)  // your store's adapter
        AppDependencyManager.shared.add(dependency: backend)
        TrackerShortcuts.updateAppShortcutParameters()   // regenerate parameterized shortcuts
    }
    var body: some Scene { WindowGroup { RootView() } }
}

// Widget extension
@main
struct TrackerWidgets: WidgetBundle {
    init() {
        // Read-mostly service over the App Group store (no network).
        AppDependencyManager.shared.add(dependency: TrackerBackend(service: SharedStoreReader.service))
    }
    var body: some Widget {
        TodayHabitsWidget()
        TimerLiveActivity()
        TimerControl()
        MarkDoneControl()
    }
}
```

Call `TrackerShortcuts.updateAppShortcutParameters()` again whenever trackers
or check-ins are created, renamed, archived or deleted. That includes after
`load()` pulls changes from another device. Parameterized App Shortcuts are
generated from each parameter type's `suggestedEntities()`.

---

## 4. Swift 6 strict-concurrency rules for this layer

1. **Everything is `Sendable` by protocol.** These all inherit `Sendable`
   (and `SendableMetatype` in the 27 SDK): `AppIntent`, `AppEntity`,
   `EntityQuery`, `AppShortcutsProvider`, `DynamicOptionsProvider` (via
   `EntityQuery`) and `AppIntentsPackage`.
   - Keep entities as value types holding only Sendable values.
   - Never store a store reference or a `ModelContext` in an entity.
   - `SendableMetatype` also means **no `@MainActor`-isolated conformance**
     (SE-0470 isolated conformances can't satisfy these).
2. **Metadata must be `static let` literals.**
   - `static var title: LocalizedStringResource = "…"` is a Swift 6 error
     (non-isolated global mutable state).
   - WWDC25-244: "an intent's title must be constant. Calling out to a
     function or computed property will result in an error", because metadata
     is read from source at build time.
   - Use `static let title: LocalizedStringResource = "Log a Value"`,
     `static let description = IntentDescription("…")`,
     `static let defaultQuery = …`, `static let typeDisplayRepresentation …` and
     `static let caseDisplayRepresentations …`.
   - `parameterSummary` and `transferRepresentation` stay computed
     `static var … { }` (fine; they're get-only).
3. **Default isolation:**
   - Xcode 26+ app targets default to `MainActor` isolation (SE-0466 build
     setting). Under it, an unannotated `struct LogValueIntent: AppIntent`
     becomes `@MainActor` and its conformance turns into an isolated
     conformance. That is not allowed for `Sendable`/`SendableMetatype`
     protocols, so you get conformance errors.
   - The package target defaults to `nonisolated`, which is one reason the
     intents live there.
   - Anything App-Intents-shaped that must sit in the app target (the
     `AppShortcutsProvider`, the `AppIntentsPackage`) should be declared
     `nonisolated struct` (Swift 6.2+ allows `nonisolated` on type
     declarations). [unverified: exact diagnostics in Xcode 27]
4. **`perform()` isolation.**
   - `perform()` is a nonisolated `async` requirement. Do store work through
     the `TrackerIntentService` protocol, whose implementation is an `actor`
     or a `@MainActor` class.
   - Mark a `perform()` `@MainActor` only when it touches UI, navigation or
     ActivityKit directly. Apple's docs: "Make all interface-related changes
     from your app's main thread using a MainActor type".
   - Prefer calling a `@MainActor` helper over annotating `perform()` itself.
5. **ActivityKit.** `Activity<Attributes>` is a non-`Sendable` class (it
   conforms only to `Identifiable`). Keep every ActivityKit call inside one
   `@MainActor` controller (§11.2) and never return or store an `Activity`
   outside it. If Xcode reports "sending … risks causing data races" on
   `await activity.end(…)`, either enable SE-0461
   `.enableUpcomingFeature("NonisolatedNonsendingByDefault")` on the target or
   look the activity up by `id` inside the call. [unverified: whether Swift 6.4
   region analysis accepts the plain loop; it should, since the value comes
   from a nonisolated getter and is not used after the send]
6. **Property wrappers.** `@Parameter` (`IntentParameter`) and `@Property`
   (`EntityProperty`) are final classes that the framework vends as safe inside
   Sendable types. Don't hand them to your own background tasks. Read the value
   into a local `let` first (`let value = self.value`).
7. **Snapshots crossing into SwiftUI** (snippet views, widgets) are plain
   `Sendable` structs from `TrackerKit`. No reference types.
8. **`@Dependency` resolution** happens on intent instantiation. Register before
   the first intent can run (App/WidgetBundle `init`), or the intent fails with
   `AppDependencyManager.Error`.

---

## 5. Enums

```swift
import AppIntents

public enum SubstrateKind: String, AppEnum {
    case number, time, list, dataset, project
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tracker type"
    public static let caseDisplayRepresentations: [SubstrateKind: DisplayRepresentation] = [
        .number:  DisplayRepresentation(title: "Number",  subtitle: nil, image: .init(systemName: "number")),
        .time:    DisplayRepresentation(title: "Time",    subtitle: nil, image: .init(systemName: "stopwatch")),
        .list:    DisplayRepresentation(title: "List",    subtitle: nil, image: .init(systemName: "list.bullet")),
        .dataset: DisplayRepresentation(title: "Dataset", subtitle: nil, image: .init(systemName: "tablecells")),
        .project: DisplayRepresentation(title: "Project", subtitle: nil, image: .init(systemName: "checklist")),
    ]
}

/// Five spoken levels mapped linearly onto the mood tracker's own rating range (e.g. 1–5 or 1–10).
public enum MoodLevel: Int, AppEnum {
    case awful = 1, bad, okay, good, great
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mood"
    public static let caseDisplayRepresentations: [MoodLevel: DisplayRepresentation] = [
        .awful: DisplayRepresentation(title: "awful", subtitle: nil, image: nil, synonyms: ["terrible", "rough"]),
        .bad:   DisplayRepresentation(title: "bad",   subtitle: nil, image: nil, synonyms: ["low", "meh"]),
        .okay:  DisplayRepresentation(title: "okay",  subtitle: nil, image: nil, synonyms: ["fine", "alright"]),
        .good:  DisplayRepresentation(title: "good",  subtitle: nil, image: nil, synonyms: ["happy"]),
        .great: DisplayRepresentation(title: "great", subtitle: nil, image: nil, synonyms: ["amazing", "fantastic"]),
    ]

    /// Map to a rating within `range`: awful → lower bound, great → upper bound.
    public func rating(in range: ClosedRange<Int>) -> Int {
        let span = Double(range.upperBound - range.lowerBound)
        return range.lowerBound + Int((Double(rawValue - 1) / 4.0 * span).rounded())
    }
}
```

`AppEnum` requires `RawValue: LosslessStringConvertible`; `Int` and `String`
both qualify.

---

## 6. Entities and queries

### 6.1 Entity map

| Entity | Wraps | Query | Indexed | Used by |
|---|---|---|---|---|
| `TrackerEntity` | any tracker | `TrackerEntityQuery`: `EntityStringQuery`, `IndexedEntityQuery` | **yes** | open, streak, search, focus, onscreen, Spotlight |
| `NumberTrackerEntity` | number substrate (toggle/counter/value/rating), not connected | `NumberTrackerQuery`: `EntityStringQuery` | no | Log a value, rate |
| `HabitEntity` | number + `toggle` | `HabitQuery` | no | Mark done (Siri, widget, control) |
| `TimeTrackerEntity` | time substrate | `TimeTrackerQuery` | no | Start timer, control |
| `ListTrackerEntity` | list substrate | `ListTrackerQuery` | no | Add a note |
| `CheckInEntity` | a check-in in the `…checkins` singleton | `CheckInQuery`: `EnumerableEntityQuery` | no | Start check-in |
| `FolderEntity` | `…folder` record | `FolderQuery`: `EnumerableEntityQuery` | no | Focus filter |
| `DayProgressEntity` | today's result | `TransientAppEntity` (no query) | no | Today's progress result |

Why typed per-substrate entities and not one `TrackerEntity` with a filter:

- A parameterized App Shortcut phrase ("Start `\(\.$tracker)` in …")
  **generates one App Shortcut per value of `suggestedEntities()` of the
  parameter's type**. With a single type, "Start Water timer" would be
  generated too.
- Siri disambiguation also lists only valid candidates.

All typed entities share the AT-URI as `id`. Only `TrackerEntity` goes into
Spotlight, so there are no duplicate results.

### 6.2 `TrackerEntity`

```swift
import AppIntents
import CoreSpotlight
import CoreTransferable
import TrackerKit

public struct TrackerEntity: IndexedEntity, SyncableEntity, OwnershipProvidingEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Tracker",
        numericFormat: "\(placeholder: .int) trackers"
    )
    public static let defaultQuery = TrackerEntityQuery()

    /// The AT-URI. Identical on every device, so `SyncableEntity` needs nothing else
    /// ("If you configure entities with an identifier that's already consistent across devices,
    /// you can adopt this protocol without any additional changes").
    public let id: String

    @Property(title: "Name", indexingKey: \.displayName)
    public var name: String

    @Property(title: "Type")
    public var substrate: SubstrateKind

    @Property(title: "Unit")
    public var unit: String?

    @Property(title: "Description", indexingKey: \.contentDescription)
    public var details: String?

    // Not exposed to the system; used for display and ownership.
    public let symbolName: String
    public let inSpace: Bool
    public let inGroupSpace: Bool

    public init(snapshot s: TrackerSnapshot) {
        id = s.id
        inSpace = s.inSpace
        inGroupSpace = s.inGroupSpace
        symbolName = Self.symbol(for: s)
        name = s.name
        substrate = SubstrateKind(rawValue: s.substrate) ?? .number
        unit = s.unit
        details = s.summary
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(unit ?? substrate.rawValue.capitalized)",
            image: .init(systemName: symbolName)   // SF Symbols only (iOS 27 known issue)
        )
    }

    /// The honest mapping (CLAUDE.md Privacy):
    /// - repo records are world-readable even when visibility is 'unlisted' → .public;
    /// - a group space is shared with members → .shared;
    /// - a personal space is private to the account → [] (Siri's default "private").
    public var ownership: EntityOwnership {
        if inGroupSpace { return .shared }
        if !inSpace { return .public }
        return []
    }

    static func symbol(for s: TrackerSnapshot) -> String {
        switch (s.substrate, s.inputMethod) {
        case ("number", "toggle"): "checkmark.circle"
        case ("number", "rating"): "star"
        case ("number", _):        "number"
        case ("time", _):          "stopwatch"
        case ("list", _):          "list.bullet"
        case ("dataset", _):       "tablecells"
        default:                   "checklist"
        }
    }
}

extension TrackerEntity: Transferable {
    /// What Siri gets for "this tracker" (onscreen awareness / cross-app transfer):
    /// a short plain-text summary, never the full history (10 MB entity limit).
    public static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (entity: TrackerEntity) in entity.plainText })
    }
    var plainText: String {
        [name, details, unit.map { "Unit: \($0)" }].compactMap { $0 }.joined(separator: "\n")
    }
}
```

`@Property(title:indexingKey:)` and `@ComputedProperty(title:)` /
`@DeferredProperty` [26] exist. Expose the properties the **Shortcuts "Use
Model" action** should see (WWDC26-310: the model only knows the properties you
expose).

```swift
// Add to TrackerEntity when the store can answer cheaply; @DeferredProperty only resolves
// when a system feature (Shortcuts, Use Model) asks, but note Spotlight resolves it when indexing.
@DeferredProperty(title: "Current streak")
public var currentStreak: Int {
    get async throws {
        @Dependency var backend: TrackerBackend    // [unverified] local @Dependency in an accessor;
        return try await backend.service.streak(trackerID: id, now: .now)  // else store a value at init
    }
}
```

The local `@Dependency` in an accessor is [unverified]. The safe version
computes `streak` when the entity is built (the snapshot carries it) and
exposes it with `@Property`.

### 6.3 Queries

```swift
import AppIntents
import CoreSpotlight
import TrackerKit

public struct TrackerEntityQuery: EntityStringQuery, IndexedEntityQuery {
    @Dependency private var backend: TrackerBackend
    public init() {}

    public func entities(for identifiers: [TrackerEntity.ID]) async throws -> [TrackerEntity] {
        try await backend.service.trackers(ids: identifiers).map(TrackerEntity.init(snapshot:))
    }

    public func suggestedEntities() async throws -> [TrackerEntity] {
        try await backend.service.trackers().map(TrackerEntity.init(snapshot:))
    }

    public func entities(matching string: String) async throws -> [TrackerEntity] {
        try await backend.service.trackers()
            .filter { $0.name.localizedStandardContains(string)
                   || ($0.summary?.localizedStandardContains(string) ?? false) }
            .map(TrackerEntity.init(snapshot:))
    }

    // IndexedEntityQuery [27]: Spotlight asks us to re-donate after index trouble.
    public func reindexEntities(for identifiers: [TrackerEntity.ID],
                                indexDescription: CSSearchableIndexDescription) async throws {
        try await TrackerSpotlight.index(try await backend.service.trackers(ids: identifiers))
    }
    public func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws {
        try await TrackerSpotlight.index(try await backend.service.trackers())
    }
}
```

Typed queries follow the same shape with a filter, using a shared helper so
there is one rule per entity type. `NumberTrackerQuery` is shown in full; the
others differ only in `accepts` and the entity type:

```swift
public struct NumberTrackerEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Number tracker"
    public static let defaultQuery = NumberTrackerQuery()
    public let id: String
    @Property(title: "Name") public var name: String
    @Property(title: "Unit") public var unit: String?
    public let inputMethod: String
    public let ratingRange: ClosedRange<Int>?
    public let isMood: Bool

    static func accepts(_ s: TrackerSnapshot) -> Bool {
        s.substrate == "number" && !s.isConnected && !s.isArchived
    }
    public init(snapshot s: TrackerSnapshot) {
        id = s.id; inputMethod = s.inputMethod ?? "value"; ratingRange = s.ratingRange; isMood = s.isMood
        name = s.name; unit = s.unit
    }
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)",
                              subtitle: unit.map { LocalizedStringResource(stringLiteral: $0) },
                              image: .init(systemName: "number"))
    }
}

public struct NumberTrackerQuery: EntityStringQuery {
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func entities(for ids: [String]) async throws -> [NumberTrackerEntity] {
        try await backend.service.trackers(ids: ids).filter(NumberTrackerEntity.accepts).map(NumberTrackerEntity.init)
    }
    /// Also the source of generated App Shortcuts: keep it to the trackers people actually log
    /// (e.g. the store's "most used" order, capped) so Siri's phrase set stays small.
    public func suggestedEntities() async throws -> [NumberTrackerEntity] {
        try await backend.service.trackers().filter(NumberTrackerEntity.accepts).prefix(12).map(NumberTrackerEntity.init)
    }
    public func entities(matching string: String) async throws -> [NumberTrackerEntity] {
        try await backend.service.trackers()
            .filter { NumberTrackerEntity.accepts($0) && $0.name.localizedStandardContains(string) }
            .map(NumberTrackerEntity.init)
    }
}
```

The other three use the same shape:

- `HabitEntity.accepts`: `substrate == "number" && inputMethod == "toggle" && !isConnected`.
- `TimeTrackerEntity`: `substrate == "time"`; it carries `categories: [String]`.
- `ListTrackerEntity`: `substrate == "list"`; it carries `vocabulary: [String]`.

```swift
public struct CheckInEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Check-in"
    public static let defaultQuery = CheckInQuery()
    public let id: String                         // check-in id inside the …checkins singleton (synced)
    @Property(title: "Name") public var name: String
    public let trackerCount: Int
    public init(_ c: CheckInSnapshot) { id = c.id; trackerCount = c.trackerCount; name = c.name }
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(trackerCount) trackers",
                              image: .init(systemName: "sun.horizon"))
    }
}

/// A short list (Morning, Evening, …): EnumerableEntityQuery lets the system offer them all
/// and auto-generates a "Find Check-ins" Shortcuts action.
public struct CheckInQuery: EnumerableEntityQuery {
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func allEntities() async throws -> [CheckInEntity] {
        try await backend.service.checkIns().map(CheckInEntity.init)
    }
    public func entities(for ids: [String]) async throws -> [CheckInEntity] {
        try await allEntities().filter { ids.contains($0.id) }
    }
    public func suggestedEntities() async throws -> [CheckInEntity] { try await allEntities() }
}
```

`FolderEntity` / `FolderQuery` are identical in shape to the check-in pair.
`id` is the folder AT-URI and the query is an `EnumerableEntityQuery`.

```swift
/// Result of "today's progress": a transient entity so Shortcuts can chain its properties.
public struct DayProgressEntity: TransientAppEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Today's progress"
    @Property(title: "Done") public var done: Int
    @Property(title: "Total") public var total: Int
    @Property(title: "Still to do") public var remaining: [String]
    public init() {}
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(done) of \(total)", subtitle: nil, image: .init(systemName: "checklist"))
    }
}
```

### 6.4 Spotlight

```swift
import CoreSpotlight
import TrackerKit

public enum TrackerSpotlight {
    // Apple: "use a named CSSearchableIndex … not the default index".
    static let indexName = "to.atpota.tracker.trackers"

    public static func index(_ trackers: [TrackerSnapshot]) async throws {
        let entities = trackers.filter { !$0.isArchived }.map(TrackerEntity.init(snapshot:))
        try await CSSearchableIndex(name: indexName).indexAppEntities(entities)   // [18]; upserts by id
    }
    public static func remove(ids: [String]) async throws {
        try await CSSearchableIndex(name: indexName)
            .deleteAppEntities(identifiedBy: ids, ofType: TrackerEntity.self)    // [18]
    }
}
```

When to call it:

- after `load()` (trackers changed on any device);
- on create, rename or unarchive;
- `remove` on delete and archive.

Validate on a **physical device**. Apple: "Spotlight indexing depends on device
behavior that doesn't always match Simulator"; Settings › Developer ›
CoreSpotlight Testing resets the index. Tapping a result needs an `OpenIntent`
for the entity type (§7.10), "otherwise your app won't show up" for visual
intelligence. **Space trackers:** see §16 (open question).

---

## 7. The intent set

Parity with the MCP server's tools (`log`, `log_session`, `log_note`, `log_row`,
`get_entries`, `clear_day`). Every intent below is `struct …: AppIntent` (or a
refinement) in `TrackerIntents`.

| # | Intent | Protocols | Params | Returns | App Shortcut | Process |
|---|---|---|---|---|---|---|
| 1 | `LogValueIntent` | `AppIntent` | `tracker: NumberTrackerEntity`, `value: Double`, `date: Date?` | `ReturnsValue<Double> & ProvidesDialog` | yes | `.main` |
| 2 | `MarkHabitDoneIntent` | `SetValueIntent` (Bool), `UndoableIntent` | `habit: HabitEntity`, `value: Bool = true` | `ProvidesDialog` | yes | `.main` |
| 3 | `RateMoodIntent` | `AppIntent` | `level: MoodLevel`, `tracker: NumberTrackerEntity?` | `ReturnsValue<Int> & ProvidesDialog` | yes | `.main` |
| 4 | `StartTimerIntent` | `LiveActivityIntent` | `tracker: TimeTrackerEntity`, `category: String?` | `ProvidesDialog` | yes | `.main` |
| 5 | `StopTimerIntent` | `LiveActivityIntent` | none | `ReturnsValue<Int> & ProvidesDialog` (seconds) | yes | `.main` |
| 6 | `ToggleTimerIntent` | `SetValueIntent`, `LiveActivityIntent` | `tracker: TimeTrackerEntity?`, `value: Bool` | `IntentResult` | no (Control) | `.main` |
| 7 | `AddNoteIntent` | `AppIntent` | `tracker: ListTrackerEntity`, `text: String`, `title: String?`, `choice: String?` | `ProvidesDialog` | yes | `.main` |
| 8 | `StartCheckInIntent` | `AppIntent`, `TargetContentProvidingIntent` | `checkIn: CheckInEntity?` | `IntentResult` | yes | `.main`, foreground |
| 9 | `GetTodayProgressIntent` | `AppIntent` | none | `ReturnsValue<DayProgressEntity> & ProvidesDialog & ShowsSnippetIntent` | yes | any |
| 10 | `GetStreakIntent` | `AppIntent` | `tracker: TrackerEntity` | `ReturnsValue<Int> & ProvidesDialog` | yes | any |
| 11 | `OpenTrackerIntent` | `@AppIntent(schema: .system.open)` `OpenIntent`, `TargetContentProvidingIntent` | `target: TrackerEntity` | `IntentResult` | no (schema + Spotlight) | `.main` |
| 12 | `SearchTrackersIntent` | `@AppIntent(schema: .system.searchInApp)` `ShowInAppSearchResultsIntent` | `criteria: StringSearchCriteria` | `IntentResult` | no (schema) | `.main` |
| 13 | `LogRowIntent` | `AppIntent` | `tracker` (dataset), per-field values | `ProvidesDialog` | no (Shortcuts only) | `.main` |
| 14 | `TodaySnippetIntent` | `SnippetIntent` | none | `ShowsSnippetView` | n/a | any |
| 15 | `TrackerFocusFilter` | `SetFocusFilterIntent` | `folder: FolderEntity?`, `quietSocial: Bool` | `IntentResult` | n/a | any |
| 16 | config intents | `WidgetConfigurationIntent`, `ControlConfigurationIntent` | tracker pickers | none | n/a | any |

A shared helper for the honest failure lines:

```swift
import AppIntents

enum IntentFailure {
    static func connected(_ name: String) -> AppIntentError {          // [27] init(description:)
        AppIntentError(description: "\(name) fills itself from another app, so it can't be logged by hand.")
    }
    static func wrongKind(_ name: String, expected: String) -> AppIntentError {
        AppIntentError(description: "\(name) isn't a \(expected) tracker.")
    }
    static let noMoodTracker = AppIntentError(description: "There's no mood tracker yet.")
    static let noClock = AppIntentError(description: "No timer is running.")
}
```

### 7.1 Log a value (number: counter, value or rating)

```swift
import AppIntents
import TrackerKit

public struct LogValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Log a Value"
    public static let description = IntentDescription(
        "Records today's value for a number tracker. Re-logging the same day replaces it. Entries are public records on your PDS unless the tracker lives in a space.",
        categoryName: "Logging"
    )
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }   // [27]

    @Parameter(title: "Tracker", requestValueDialog: "Which tracker?")
    public var tracker: NumberTrackerEntity

    @Parameter(title: "Value", requestValueDialog: "How much?")
    public var value: Double

    @Parameter(title: "Date", description: "Defaults to today.", kind: .date)
    public var date: Date?

    @Dependency private var backend: TrackerBackend

    public init() {}
    public init(tracker: NumberTrackerEntity, value: Double) {
        self.tracker = tracker
        self.value = value
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$value) to \(\.$tracker)") { \.$date }
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let tracker = self.tracker
        let stored = try await backend.service.logNumber(
            trackerID: tracker.id, value: value, day: date ?? .now)
        let amount = stored.formatted(.number.precision(.fractionLength(0...2)))
        let unit = tracker.unit.map { " \($0)" } ?? ""
        return .result(value: stored, dialog: "Logged \(amount)\(unit) to \(tracker.name).")
    }
}
```

- The service throws for connected trackers (it knows from the snapshot), so
  there's one rule in one place.
- `@Parameter(title:description:kind:)` maps onto the documented
  `init(title:description:default:kind:requestValueDialog:inputConnectionBehavior:)`
  family with defaults [unverified which trailing defaults Xcode 27 synthesizes;
  fall back to the full label list if it doesn't].
- `Double` and not `Measurement`: values are scaled ints per tracker scale
  (`utils/scale.js`), so the service converts.

**Donate in-app logs** so Siri learns the routine:

```swift
// In the app's log action (main actor), after the optimistic write:
let intent = LogValueIntent(tracker: NumberTrackerEntity(snapshot: snapshot), value: value)
Task { _ = try? await intent.donate() }              // AppIntent.donate() async throws [16]
```

### 7.2 Mark a habit done (toggle): Siri, widget and Control in one type

```swift
public struct MarkHabitDoneIntent: SetValueIntent, UndoableIntent {
    public static let title: LocalizedStringResource = "Mark Habit Done"
    public static let description = IntentDescription("Marks a yes/no tracker done (or not done) for today.")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Habit", requestValueDialog: "Which habit?")
    public var habit: HabitEntity

    /// SetValueIntent's value: Controls/Toggles set it; Siri/Shortcuts default to true.
    @Parameter(title: "Done", default: true)
    public var value: Bool

    @Dependency private var backend: TrackerBackend

    public init() {}
    public init(habit: HabitEntity, value: Bool = true) { self.habit = habit; self.value = value }

    public static var parameterSummary: some ParameterSummary {
        Summary("Mark \(\.$habit) as \(\.$value)")
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let habit = self.habit, done = value, service = backend.service
        try await service.setDone(trackerID: habit.id, done: done, day: .now)
        // UndoableIntent [26]: the system hands us the most relevant UndoManager (may be nil).
        await undoManager?.registerUndo(withTarget: backend) { backend in
            Task { try? await backend.service.setDone(trackerID: habit.id, done: !done, day: .now) }
        }
        return .result(dialog: done ? "\(habit.name) is done for today." : "\(habit.name) is cleared for today.")
    }
}
```

`undoManager` is `UndoManager?`. It is main-actor-isolated in the SDK, hence
the `await` (as in Apple's WWDC25 sample). The undo closure captures only
Sendable values (`TrackerBackend`, `String`, `Bool`).

### 7.3 Rate mood

```swift
public struct RateMoodIntent: AppIntent {
    public static let title: LocalizedStringResource = "Rate Mood"
    public static let description = IntentDescription("Logs how you feel on your mood tracker's scale.")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Mood", requestValueDialog: "How are you feeling?")
    public var level: MoodLevel

    @Parameter(title: "Tracker", description: "Defaults to your mood tracker.")
    public var tracker: NumberTrackerEntity?

    @Dependency private var backend: TrackerBackend
    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Rate mood \(\.$level)") { \.$tracker }
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let target: NumberTrackerEntity
        if let tracker { target = tracker }
        else if let mood = try await backend.service.trackers().first(where: { $0.isMood }) {
            target = NumberTrackerEntity(snapshot: mood)
        } else { throw IntentFailure.noMoodTracker }
        let range = target.ratingRange ?? 1...5
        let rating = level.rating(in: range)
        _ = try await backend.service.logNumber(trackerID: target.id, value: Double(rating), day: .now)
        return .result(value: rating, dialog: "Mood \(rating) of \(range.upperBound).")
    }
}
```

### 7.4 Start / stop the timer (time substrate) with a Live Activity

The running clock is the PDS singleton `to.atpota.tracker.timer/self`. There is
**one global clock**: starting one stops and logs the previous one. Live
Activity code is in §11.

```swift
public struct StartTimerIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start Timer"
    public static let description = IntentDescription(
        "Starts the clock on a time tracker. A clock that's already running stops and is logged first.")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which timer?")
    public var tracker: TimeTrackerEntity

    @Parameter(title: "Category", optionsProvider: TimeCategoryOptions())
    public var category: String?

    @Dependency private var backend: TrackerBackend

    public init() {}
    public init(tracker: TimeTrackerEntity, category: String? = nil) {
        self.tracker = tracker
        self.category = category
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$tracker)") { \.$category }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let change = try await backend.service.startClock(trackerID: tracker.id, category: category)
        await TimerActivityController.shared.show(change.started)        // @MainActor hop
        await SharedClockMirror.write(change.started)                    // App Group + reload control
        if let prev = change.stoppedPrevious {
            return .result(dialog: "Stopped \(prev.trackerName) at \(Duration.seconds(prev.seconds).formatted(.time(pattern: .hourMinute))). \(tracker.name) is running.")
        }
        return .result(dialog: "\(tracker.name) is running.")
    }
}

/// Categories depend on the chosen tracker (IntentParameterDependency [17]).
public struct TimeCategoryOptions: DynamicOptionsProvider {
    @IntentParameterDependency<StartTimerIntent>(\.$tracker)
    var intent
    public init() {}
    public func results() async throws -> [String] {
        intent?.tracker.categories ?? []
    }
}

public struct StopTimerIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Stop Timer"
    public static let description = IntentDescription("Stops the running clock and logs the session.")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Dependency private var backend: TrackerBackend
    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        guard let session = try await backend.service.stopClock() else { throw IntentFailure.noClock }
        await TimerActivityController.shared.end()
        await SharedClockMirror.write(nil)
        let spoken = Duration.seconds(session.seconds)
            .formatted(.units(allowed: [.hours, .minutes], width: .wide))
        return .result(value: session.seconds, dialog: "Logged \(spoken) of \(session.trackerName).")
    }
}

/// Control Center toggle: the system sets `value`; true starts, false stops.
public struct ToggleTimerIntent: SetValueIntent, LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start or Stop Timer"
    public static let isDiscoverable = false            // a Control's action, not a Shortcuts action
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker") public var tracker: TimeTrackerEntity?
    @Parameter(title: "Running") public var value: Bool
    @Dependency private var backend: TrackerBackend

    public init() {}
    public init(tracker: TimeTrackerEntity?) { self.tracker = tracker }

    public func perform() async throws -> some IntentResult {
        if value, let tracker {
            let change = try await backend.service.startClock(trackerID: tracker.id, category: nil)
            await TimerActivityController.shared.show(change.started)
            await SharedClockMirror.write(change.started)
        } else {
            _ = try await backend.service.stopClock()
            await TimerActivityController.shared.end()
            await SharedClockMirror.write(nil)
        }
        return .result()
    }
}
```

`isDiscoverable` [16]: Apple's own sample uses `static let isDiscoverable = false`.

### 7.5 Add a journal note (list substrate)

```swift
public struct AddNoteIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add a Note"
    public static let description = IntentDescription(
        "Adds an entry to a list tracker. Nothing is overwritten; a day can hold many entries. Entries are public records on your PDS unless the tracker lives in a space.")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which list?")
    public var tracker: ListTrackerEntity

    @Parameter(title: "Text", requestValueDialog: "What should it say?",
               inputOptions: String.IntentInputOptions(multiline: true))
    public var text: String

    @Parameter(title: "Title") public var title: String?

    @Parameter(title: "Choice", optionsProvider: ListChoiceOptions())
    public var choice: String?

    @Dependency private var backend: TrackerBackend
    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$text) to \(\.$tracker)") { \.$title; \.$choice }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        try await backend.service.addListEntry(trackerID: tracker.id, text: text, title: title, choice: choice)
        return .result(dialog: "Added to \(tracker.name).")
    }
}

public struct ListChoiceOptions: DynamicOptionsProvider {
    @IntentParameterDependency<AddNoteIntent>(\.$tracker) var intent
    public init() {}
    public func results() async throws -> [String] { intent?.tracker.vocabulary ?? [] }
}
```

- `String.IntentInputOptions(multiline:)` [16].
- The `text`-with-`inputOptions` initializer is
  `init(title:description:default:inputOptions:requestValueDialog:inputConnectionBehavior:)`.

**Optional `.journal` schema variant.** It adds a standard "Create journal
entry" Shortcuts action. It is Shortcuts-only and gives no Siri AI.

- `@AppIntent(schema: .journal.createEntry)` requires `message: AttributedString`,
  `title: String?`, `location: GeoToolbox.PlaceDescriptor?`,
  `mediaItems: [IntentFile]` and `entryDate: Date?`.
- It returns `ReturnsValue<JournalEntryEntity>`, where
  `@AppEntity(schema: .journal.entry)` has `title`, `message`, `mediaItems`,
  `entryDate` and `location`.
- Extra **optional** properties are allowed and are seen only by Shortcuts:
  `var tracker: ListTrackerEntity?`.
- Images: the entry lexicon caps attachments at 4 images ≤ 1 MB. Map
  `mediaItems` through `utils/images` downscaling. Image entries need the
  network (blob upload), so `LongRunningIntent` is unnecessary but the intent
  must fail gracefully offline.

Defer to phase 2.

### 7.6 Start a check-in (foreground flow)

```swift
public struct StartCheckInIntent: AppIntent, TargetContentProvidingIntent {
    public static let title: LocalizedStringResource = "Start Check-in"
    public static let description = IntentDescription("Opens a check-in and walks through its trackers one card at a time.")
    public static let supportedModes: IntentModes = .foreground(.immediate)    // [26]
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Check-in", description: "Defaults to the one that's due.")
    public var checkIn: CheckInEntity?

    public init() {}
    public init(checkIn: CheckInEntity?) { self.checkIn = checkIn }

    public func perform() async throws -> some IntentResult {
        // Navigation happens in .onAppIntentExecution (below), which runs just before foregrounding.
        .result()
    }
}
```

In the app's root view:

```swift
RootView()
    .onAppIntentExecution(StartCheckInIntent.self) { intent in      // [26]
        router.startCheckIn(id: intent.checkIn?.id)                  // nil → checkin.js "due" logic
    }
    .onAppIntentExecution(OpenTrackerIntent.self) { intent in
        router.open(trackerURI: intent.target.id)
    }
```

Apple: "The system runs your action closure shortly before foregrounding the
app. Therefore, you can only read the parameter values from the intent." For
multiple scenes, `TargetContentProvidingIntent.contentIdentifier` defaults to
the intent's `persistentIdentifier` and pairs with `.handlesExternalEvents(matching:)`.

Check-in reminder notifications get entity annotations [27], so "start this
one" works from the notification:

```swift
let content = UNMutableNotificationContent()
content.title = checkIn.name
content.filterCriteria = "checkin"                                     // Focus filter, §12
content.appEntityIdentifiers = [EntityIdentifier(for: CheckInEntity.self, identifier: checkIn.id)]
```

### 7.7 Today's progress (dialog + interactive snippet)

```swift
public struct GetTodayProgressIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Today's Progress"
    public static let description = IntentDescription("Says how many of today's trackers are done and what's left.")
    @Dependency private var backend: TrackerBackend
    public init() {}

    public func perform() async throws
        -> some IntentResult & ReturnsValue<DayProgressEntity> & ProvidesDialog & ShowsSnippetIntent {
        let p = try await backend.service.todayProgress(now: .now)
        var entity = DayProgressEntity()
        entity.done = p.done
        entity.total = p.total
        entity.remaining = p.remaining.map(\.name)

        let left = p.remaining.prefix(systemContext.isVoiceOnly ? 3 : 5).map(\.name)   // [27]
        let full: LocalizedStringResource = left.isEmpty
            ? "All \(p.total) done."
            : "\(p.done) of \(p.total) done. Left: \(left.formatted(.list(type: .and)))."
        return .result(
            value: entity,
            dialog: IntentDialog(full: full, supporting: "\(p.done) of \(p.total) done"),
            snippetIntent: TodaySnippetIntent()
        )
    }
}
```

`IntentDialog(full:supporting:)`: `full` is spoken when there's no screen, and
`supporting` is shown under a visual snippet. The interactive snippet follows.
It re-runs `perform()` after every button, so it always re-reads the store.

```swift
import SwiftUI

public struct TodaySnippetIntent: SnippetIntent {                          // [26]
    public static let title: LocalizedStringResource = "Today"
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func perform() async throws -> some IntentResult & ShowsSnippetView {
        let p = try await backend.service.todayProgress(now: .now)
        return .result(view: TodaySnippetView(progress: p))
    }
}

struct TodaySnippetView: View {
    let progress: DayProgressSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(progress.done) of \(progress.total)").font(.headline)
            ForEach(progress.remaining.filter { $0.inputMethod == "toggle" }.prefix(4), id: \.id) { t in
                Button(intent: MarkHabitDoneIntent(habit: HabitEntity(snapshot: t))) {
                    Label(t.name, systemImage: "circle")
                }
            }
        }
        .padding()
    }
}
```

When the app changes data while a snippet is visible, call
`TodaySnippetIntent.reload()`. Apple: "render your views quickly", and "ensure
[the snippet intent] doesn't mutate the app state". Snippet views use the app's
tokens through the same `ui/` primitives the widget uses (colour comes from the
tracker label, and status is never a colour).

### 7.8 Streak

```swift
public struct GetStreakIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Streak"
    public static let description = IntentDescription("Says the current streak for a tracker.")
    @Parameter(title: "Tracker", requestValueDialog: "Which tracker?") public var tracker: TrackerEntity
    @Dependency private var backend: TrackerBackend
    public init() {}

    public static var parameterSummary: some ParameterSummary { Summary("Get the streak for \(\.$tracker)") }

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let days = try await backend.service.streak(trackerID: tracker.id, now: .now)
        let dialog: IntentDialog = days == 0
            ? "\(tracker.name) has no streak going."
            : "\(tracker.name): \(days) \(days == 1 ? "day" : "days")."
        return .result(value: days, dialog: dialog)
    }
}
```

The streak comes from TrackerKit's port of `goals.js#deriveGoalStatus`. The
no-goal sentinel is `met: null`, so "no streak" is a real answer, never "done".
Plural rules should go in a String Catalog (`.stringsdict`-style variations)
rather than the ternary shown.

### 7.9 Dataset row (Shortcuts only)

Dataset rows have a per-tracker schema (`fields[]`), which a static intent
parameter list can't express. Ship
`LogRowIntent(tracker: DatasetTrackerEntity, values: String)` where `values` is
`"reps=10, weight=60"` parsed against the tracker's fields (the MCP `log_row`
contract). Give it no App Shortcut. A richer form would use a `@UnionValue`
per field type [unverified usability]. Phase 2.

### 7.10 Open and search (schemas, [27])

```swift
@AppIntent(schema: .system.open)
public struct OpenTrackerIntent: OpenIntent, TargetContentProvidingIntent {
    public var target: TrackerEntity              // schema property: implicitly a parameter
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public init() {}
    public func perform() async throws -> some IntentResult { .result() }   // navigation in .onAppIntentExecution
}

@AppIntent(schema: .system.searchInApp)
public struct SearchTrackersIntent: ShowInAppSearchResultsIntent {
    public static let searchScopes: [StringSearchScope] = [.general]
    public var criteria: StringSearchCriteria
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    public init() {}
    @MainActor
    public func perform() async throws -> some IntentResult {
        AppRouter.shared.showSearch(criteria.term)    // @MainActor router in the app (exposed via a protocol)
        return .result()
    }
}
```

- The Xcode templates (`system_open`, `system_searchInApp`) generate the
  required properties. With the schema macro, "Apple Intelligence only uses the
  properties that each schema defines".
- Notes from the iOS 27 release notes:
  - Fixed: "Siri might run the incorrect `OpenIntent` or `system.open` intent
    when multiple intents targeting different entity types are available".
    Keep **one** open intent per entity type.
  - `ShowInAppSearchResultsIntent` is used by Spotlight when a query has more
    than ten results.
- Annotating `perform()` `@MainActor` here is fine. It's a nonisolated
  requirement and an isolated witness of an `async` requirement is allowed
  (the hop is automatic). [unverified: Swift 6.4 diagnostic-free]

### 7.11 Test-only seed intent

```swift
#if DEBUG
public struct SeedFixtureIntent: AppIntent {
    public static let title: LocalizedStringResource = "Seed Fixture"
    public static let isDiscoverable = false
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func perform() async throws -> some IntentResult { /* load the artboard fixture */ .result() }
}
#endif
```

---

## 8. App Shortcuts and Siri phrases

These are the rules for every phrase, from WWDC25-244, the HIG and the docs:

- **Each phrase must include `\(.applicationName)`.**
- A phrase can include **at most one parameter**, which must be an
  `AppEntity` or `AppEnum`. One App Shortcut is generated per enum case and per
  `suggestedEntities()` result.
- An app can have **up to 10 App Shortcuts**. Apple's best practice is
  "usually between two and five intents, and not more than ten".
- `shortTitle` and `systemImageName` are required (the optional overload is
  deprecated).
- Use one provider per app, in the app target.
- Call `updateAppShortcutParameters()` when the parameter values change.
- Phrases should be brief and natural, with variants.

```swift
// App target
import AppIntents
import TrackerIntents

nonisolated struct TrackerShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .grayBrown }

    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartCheckInIntent(),
            phrases: [
                "Check in with \(.applicationName)",
                "Start my check-in in \(.applicationName)",
                "Start my \(\.$checkIn) check-in in \(.applicationName)",
            ],
            shortTitle: "Check In",
            systemImageName: "sun.horizon"
        )
        AppShortcut(
            intent: LogValueIntent(),
            phrases: [
                "Log \(\.$tracker) in \(.applicationName)",
                "Add to \(\.$tracker) in \(.applicationName)",
                "Log a value in \(.applicationName)",
            ],
            shortTitle: "Log a Value",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: MarkHabitDoneIntent(),
            phrases: [
                "Mark \(\.$habit) done in \(.applicationName)",
                "Check off \(\.$habit) in \(.applicationName)",
                "I did \(\.$habit) in \(.applicationName)",
            ],
            shortTitle: "Mark Done",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: RateMoodIntent(),
            phrases: [
                "Rate my mood in \(.applicationName)",
                "Log my mood in \(.applicationName)",
                "Log a \(\.$level) mood in \(.applicationName)",
            ],
            shortTitle: "Rate Mood",
            systemImageName: "face.smiling"
        )
        AppShortcut(
            intent: StartTimerIntent(),
            phrases: [
                "Start \(\.$tracker) in \(.applicationName)",
                "Start my \(\.$tracker) timer in \(.applicationName)",
                "Start a timer in \(.applicationName)",
            ],
            shortTitle: "Start Timer",
            systemImageName: "play.circle"
        )
        AppShortcut(
            intent: StopTimerIntent(),
            phrases: [
                "Stop the timer in \(.applicationName)",
                "Stop timing in \(.applicationName)",
                "Stop my \(.applicationName) timer",
            ],
            shortTitle: "Stop Timer",
            systemImageName: "stop.circle"
        )
        AppShortcut(
            intent: AddNoteIntent(),
            phrases: [
                "Add a note to \(\.$tracker) in \(.applicationName)",
                "Write in my \(\.$tracker) in \(.applicationName)",
                "Add a note in \(.applicationName)",
            ],
            shortTitle: "Add a Note",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: GetTodayProgressIntent(),
            phrases: [
                "How am I doing today in \(.applicationName)",
                "What's left today in \(.applicationName)",
                "Show today in \(.applicationName)",
            ],
            shortTitle: "Today",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: GetStreakIntent(),
            phrases: [
                "What's my \(\.$tracker) streak in \(.applicationName)",
                "How long is my \(\.$tracker) streak in \(.applicationName)",
            ],
            shortTitle: "Streak",
            systemImageName: "flame"
        )
        // 9 of 10. Keep the 10th free (e.g. a later "Log a Session" for past time).
    }
}
```

Notes:

- **Conversation after the phrase.** "Log a value in X" has no parameter in the
  phrase, so Siri asks "Which tracker?" then "How much?". The `requestValueDialog`
  strings are those prompts. "Log Water in X" fills the tracker and asks only
  "How much?".
- **Collisions.** "Start a timer" / "Stop the timer" without the app name
  belong to the Clock app. Our phrases always carry the name, and
  `negativePhrases` (`NegativeAppShortcutPhrases`) [16] can list phrases that
  must never route to us [unverified initializer syntax; check the Xcode 27
  docs before use].
- **Localization.** Phrases go in an `AppShortcuts.xcstrings` String Catalog
  (Xcode extracts them). Every phrase must still carry `\(.applicationName)`
  in each language.
- **Discoverability in the UI.** Add
  `SiriTipView(intent: MarkHabitDoneIntent(), isVisible: $showTip)` [16] on the
  first log and a `ShortcutsLink()` [16] row in Settings. Follow the spec's
  copy rules: show the tip once, dismissible, no explanation of the design.
- **Testing phrases.** Use Xcode's App Shortcuts Preview (Product menu) and
  Spotlight, where App Shortcuts appear as you type (per "Verifying your App
  Intents implementation").
- **Action button.** Any App Shortcut can be assigned to it, so Start Timer and
  Mark Done are the natural candidates. Nothing to code.

---

## 9. Onscreen awareness and donations

Annotate what's visible. These are the iOS 18.4 modifiers; WWDC26 calls them
the "View Annotations API":

```swift
// Tracker solo (one primary entity on screen): NSUserActivity with the entity id.
TrackerSoloScreen(tracker: tracker)
    .userActivity("to.atpota.tracker.viewTracker", element: tracker) { tracker, activity in
        activity.title = tracker.name
        activity.appEntityIdentifier = EntityIdentifier(for: TrackerEntity.self, identifier: tracker.id)
    }

// Home / Trackers lists: one entity per row.
ForEach(trackers) { tracker in
    TrackerRow(tracker: tracker)
        .appEntityIdentifier(EntityIdentifier(for: TrackerEntity.self, identifier: tracker.id))
}

// Or for a selectable List, lazily (also covers selected rows scrolled off screen):
List(selection: $selection) { /* rows */ }
    .appEntityIdentifier(forSelectionType: String.self) { uri in
        EntityIdentifier(for: TrackerEntity.self, identifier: uri)
    }
```

- The `appEntityIdentifier(forSelectionType:identifier:)` closure is
  `@Sendable (I) -> EntityIdentifier?`, so capture nothing main-actor-bound.
- With `TrackerEntity: Transferable`, Siri can act on "this" (summarize it,
  share it into another app's intent).
- The check-in card annotates the current tracker the same way.
- Apple: "Don't attach unrelated app entities to your interface".

Donations (`AppIntent.donate()` / `IntentDonationManager.shared.donate(intent:result:)`):

- Donate on every in-app log, mark, timer start/stop and note. Do **not**
  donate the note text: Apple's guidance is to fill parameters that predict the
  next action and omit content.
- `PredictableIntent` [16] (`predictionConfiguration`) can tailor suggestion
  text, e.g. "Log Water (usual: 2 L)". Phase 2.
- `IntentDonationManager.shared.deleteDonations(matching:)` on sign-out.

---

## 10. Widgets and Controls that run intents

### 10.1 Interactive "Today" widget

The widget reads the App Group snapshot and its buttons run
`MarkHabitDoneIntent`. "When the button or toggle's intent completes", WidgetKit
reloads the timeline.

```swift
import WidgetKit
import SwiftUI
import AppIntents
import TrackerIntents

struct TodayHabitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "to.atpota.tracker.widget.today", provider: TodayProvider()) { entry in
            VStack(alignment: .leading) {
                ForEach(entry.habits.prefix(4), id: \.id) { habit in
                    Button(intent: MarkHabitDoneIntent(habit: HabitEntity(snapshot: habit.snapshot), value: !habit.done)) {
                        Label(habit.snapshot.name, systemImage: habit.done ? "checkmark.circle.fill" : "circle")
                    }
                    .buttonStyle(.plain)
                }
            }
            .containerBackground(for: .widget) { Color("Paper") }       // token-backed asset colour
        }
        .configurationDisplayName("Today")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
```

`TodayProvider` is a `TimelineProvider` reading `SharedContainer`. The app calls
`WidgetCenter.shared.reloadTimelines(ofKind:)` after `load()` and after any
log. A configurable variant uses `AppIntentConfiguration` with a
`WidgetConfigurationIntent` (`@Parameter var folder: FolderEntity?`). WWDC26
"WidgetKit foundations" covers App-Intent customization and dynamic styling:

- use `.widgetAccentedRenderingMode(.fullColor)` for the label colour swatch;
- `.systemExtraLargePortrait` is new on iOS 27 [unverified exact case name,
  inferred from the transcript].

A **launcher** button can use
`Button(intent: RunSystemShortcutIntent(shortcut: entry.configuration.shortcut))`
with a `@Parameter var shortcut: SystemShortcut` [27] in the configuration
intent. That lets people put any App Shortcut (e.g. "Check In") on the widget.
Optional.

### 10.2 Controls (Control Center, Lock Screen, Action button)

```swift
import WidgetKit
import SwiftUI
import AppIntents
import TrackerIntents

/// Which time tracker the control drives. Intent-shaped types written in the widget target must be
/// `nonisolated` (the Xcode 27 template defaults targets to MainActor isolation, §4.3) or, better,
/// live in the TrackerIntents package next to the other intents.
nonisolated struct SelectTimerControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Timer"
    @Parameter(title: "Tracker") var tracker: TimeTrackerEntity?   // optional: previews before configuration
    init() {}
}

struct TimerControlState: Sendable {
    var tracker: TimeTrackerEntity?
    var isRunning: Bool
}

struct TimerControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: SelectTimerControlIntent) -> TimerControlState {
        TimerControlState(tracker: configuration.tracker, isRunning: false)
    }
    func currentValue(configuration: SelectTimerControlIntent) async throws -> TimerControlState {
        let running = SharedClockMirror.read()                       // App Group, synchronous
        return TimerControlState(tracker: configuration.tracker,
                                 isRunning: running != nil && running?.trackerID == configuration.tracker?.id)
    }
}

struct TimerControl: ControlWidget {
    static let kind = "to.atpota.tracker.control.timer"
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: TimerControlProvider()) { state in
            ControlWidgetToggle(
                isOn: state.isRunning,
                action: ToggleTimerIntent(tracker: state.tracker)    // SetValueIntent<Bool>; system sets `value`
            ) {
                Label(state.tracker?.name ?? "Timer", systemImage: "stopwatch")
            } valueLabel: { isOn in
                Text(isOn ? "Running" : "Stopped")
            }
        }
        .displayName("Timer")
        .description("Start or stop a time tracker.")
    }
}
```

`MarkDoneControl` is the same with `ControlWidgetButton(action:
MarkHabitDoneIntent(habit:))` and a `HabitEntity?` configuration.

- **Reload:** when the clock changes from the app or from another device
  (picked up on `load()`), call
  `ControlCenter.shared.reloadControls(ofKind: TimerControl.kind)` [18].
- **Isolation:** `ControlWidget`, `ControlWidgetToggle`, `ControlWidgetButton`,
  `StaticControlConfiguration` and `AppIntentControlConfiguration` are
  `@MainActor @preconcurrency` [18]. Write them as ordinary SwiftUI-style
  values; don't call them off-main.
- **Required `init(isOn:action:label:valueLabel:)`:**
  `where Action: SetValueIntent, Action.ValueType == Bool`. That's why
  `ToggleTimerIntent` is a `SetValueIntent`.

---

## 11. Live Activity for the running timer

### 11.1 Attributes (in `TrackerIntents`, used by app + widget extension)

Limits and rules:

- There is one global clock. When a different tracker starts, the previous
  session is logged and the **same** activity is updated, so everything that
  changes lives in `ContentState`.
- Static plus dynamic data are limited to **4 KB**.
- A Live Activity lasts **8 hours** (then up to 4 h more on the Lock Screen).
  The PDS clock keeps running after that. The app ends the activity at the
  limit and the next app open shows the clock in-app.

```swift
import ActivityKit
import Foundation

public struct TimerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var trackerID: String
        public var trackerName: String
        public var category: String?
        public var startedAt: Date
        public var labelID: String?          // brick/slate/…; the view resolves the token colour
    }
    public var accountDID: String            // static for the activity's life
    public init(accountDID: String) { self.accountDID = accountDID }
}
```

### 11.2 Start, update and end, all on the main actor

```swift
import ActivityKit
import TrackerKit

@MainActor
public final class TimerActivityController {
    public static let shared = TimerActivityController()

    /// Start or retarget. Allowed from the background ONLY inside a LiveActivityIntent's perform():
    /// "you can't do this while your app is in the background, unless you … start the Live Activity
    /// using a LiveActivityIntent".
    public func show(_ clock: RunningClockSnapshot) async {
        let state = TimerActivityAttributes.ContentState(
            trackerID: clock.trackerID, trackerName: clock.trackerName,
            category: clock.category, startedAt: clock.startedAt, labelID: clock.labelID)
        let content = ActivityContent(state: state, staleDate: nil)
        if let current = Activity<TimerActivityAttributes>.activities.first {
            await current.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            _ = try Activity.request(
                attributes: TimerActivityAttributes(accountDID: AccountState.currentDID),
                content: content,
                pushType: nil)              // local updates only (count-up needs no pushes)
        } catch {
            // ActivityAuthorizationError (.denied, too many activities, …): the clock still runs.
        }
    }

    public func end() async {
        for activity in Activity<TimerActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Call from app launch / load(): if the PDS says no clock (stopped on another device) end ours;
    /// if a clock started elsewhere, show it (only possible while the app is foreground).
    public func reconcile(with clock: RunningClockSnapshot?) async {
        if let clock { await show(clock) } else { await end() }
    }
}
```

`Activity.request(attributes:content:pushType:)` [16.2] has `pushType: PushType? = nil`.

Cross-device: a clock started on another device can't start our Live Activity
while our app is backgrounded, because there is no push-to-start. That would
need the BFF to send ActivityKit pushes using `Activity.pushToStartToken` [17.2].
Deferred; it would sit beside the deferred web-push work.

### 11.3 The views (widget extension)

```swift
import ActivityKit
import WidgetKit
import SwiftUI
import TrackerIntents

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            // Lock Screen / StandBy
            HStack {
                VStack(alignment: .leading) {
                    Text(context.state.trackerName).font(.headline)
                    if let c = context.state.category { Text(c).font(.subheadline) }
                }
                Spacer()
                ElapsedText(start: context.state.startedAt).font(.title2.monospacedDigit())
                Button(intent: StopTimerIntent()) { Label("Stop", systemImage: "stop.fill") }
            }
            .padding()
            .activityBackgroundTint(Color("Paper"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.state.trackerName) }
                DynamicIslandExpandedRegion(.trailing) { ElapsedText(start: context.state.startedAt) }
                DynamicIslandExpandedRegion(.bottom) {
                    Button(intent: StopTimerIntent()) { Label("Stop", systemImage: "stop.fill") }
                }
            } compactLeading: {
                Image(systemName: "record.circle")
            } compactTrailing: {
                CompactElapsed(start: context.state.startedAt)
            } minimal: {
                Image(systemName: "stopwatch")
            }
        }
        .supplementalActivityFamilies([.small])            // CarPlay / Watch Smart Stack
    }
}

/// Counts UP from startedAt; the system animates it, no updates needed.
struct ElapsedText: View {
    let start: Date
    var body: some View {
        Text(timerInterval: start...Date.distantFuture, pauseTime: nil, countsDown: false, showsHours: true)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 80)          // widget Text(timerInterval:) is horizontally flexible
    }
}

struct CompactElapsed: View {
    let start: Date
    @Environment(\.isDynamicIslandLimitedInWidth) private var narrow      // [27]
    var body: some View {
        if narrow { Image(systemName: "stopwatch") } else { ElapsedText(start: start) }
    }
}
```

- `Text(timerInterval:pauseTime:countsDown:showsHours:)` [16].
- `.supplementalActivityFamilies(_:)` [18].
- `.activityBackgroundTint(_:)` [16.1].
- Never hardcode a hex: `Color("Paper")` is an asset colour generated from the
  tokens (see the design-system port doc).
- The Stop button runs `StopTimerIntent`. As a `LiveActivityIntent` it runs in
  the **app process**, so it can reach the store and outbox and end the
  activity.

---

## 12. Focus filter

People pick our filter in Settings › Focus. The system runs it on every Focus
change:

```swift
import AppIntents
import Foundation

public struct TrackerFocusFilter: SetFocusFilterIntent {
    public static let title: LocalizedStringResource = "Set Tracker Focus"
    public static let description = IntentDescription("Shows one folder on Home and quiets social notifications.")

    @Parameter(title: "Folder") public var folder: FolderEntity?
    @Parameter(title: "Quiet social notifications", default: true) public var quietSocial: Bool

    public init() {}

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(folder?.name ?? "All trackers")",
                              subtitle: quietSocial ? "Social quiet" : nil, image: nil)
    }

    /// Notifications carry `UNNotificationContent.filterCriteria` = "checkin" | "timer" | "social".
    public var appContext: FocusFilterAppContext {
        let allowed = quietSocial ? ["checkin", "timer"] : ["checkin", "timer", "social"]
        return FocusFilterAppContext(notificationFilterPredicate: NSPredicate(format: "SELF IN %@", allowed))
    }

    public func perform() async throws -> some IntentResult {
        FocusMirror.write(folderURI: folder?.id, quietSocial: quietSocial)   // App Group; app + widget read it
        return .result()
    }
}
```

- `TrackerFocusFilter.current` [16] (`static var current: Self { get async throws }`)
  reads the active configuration at launch.
- Call `TrackerFocusFilter.invalidateFocusFilterAppContext()` when folder names
  change.
- Social notifications are AppView-dependent and dark until the consumer
  deploys. The filter criteria are still worth setting now.
- `NSPredicate` is not `Sendable`. It's built inside the computed property and
  returned in a `FocusFilterAppContext` value, which is fine.

---

## 13. Long-running and cancellable work (where it applies)

Normal intents must finish in about **30 s** in the background ("the system
gives tasks 30 seconds"). Our log and timer intents do a local write and return
in milliseconds, and the outbox flush is separate. Only these need more time:

- **Export all data** (CSV/JSON, `utils/exportData.js`) as a Shortcuts action
  returning an `IntentFile`. Make it a `LongRunningIntent` [27]:

```swift
public struct ExportDataIntent: LongRunningIntent {
    public static let title: LocalizedStringResource = "Export My Data"
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let file = try await performBackgroundTask(options: []) {        // LongRunningTaskOptions [27]
            progress.totalUnitCount = 100
            // … page through trackers/entries, update progress.completedUnitCount regularly
            // (the system may cancel the extension if progress stalls)
            try Task.checkCancellation()
            return IntentFile(data: Data(), filename: "tracker-export.json", type: .json)
        } onCancel: { reason in
            // reason == .timeout or .userCancelled: delete the partial temp file
        }
        return .result(value: file)
    }
}
```

`LongRunningTaskOptions` exposes `.requiresGPU`. An empty option set `[]` is
[unverified]; if it isn't `OptionSet`-literal-constructible, use the
`performBackgroundTask { }` overload shown in Apple's sample, which takes no
options.

- **Connected-tracker history import** (backfill). Same pattern, phase 2.

---

## 14. How each request flows

```
"Hey Siri, start my Reading timer in Tracker"
  → Siri matches App Shortcut phrase  (generated from TimeTrackerQuery.suggestedEntities)
  → StartTimerIntent(tracker: Reading)            LiveActivityIntent, allowedExecutionTargets .main
  → app process launched in background (no UI)
  → TrackerBackend.service.startClock            optimistic: local singleton + outbox op (…timer/self)
  → TimerActivityController.show (MainActor)     Activity.request(...)
  → SharedClockMirror.write + ControlCenter reload
  → "Reading is running."                        (spoken; Live Activity appears)
  ... later the outbox flushes to the PDS; other devices see the clock on load()
```

---

## 15. Testing (App Intents Testing [27])

These tests run out-of-process through the real App Intents infrastructure, in
a **UI test bundle** with the same signing team. The test target does **not**
link the app.

```swift
import XCTest
import AppIntentsTesting

@MainActor                                        // XCUIApplication is main-actor isolated
final class TrackerIntentsTests: XCTestCase {
    let app = XCUIApplication()
    var definitions: IntentDefinitions!

    override func setUp() async throws {
        app.launchArguments = ["-fixture", "artboard"]     // same sample account as scripts/preview/fixture.mjs
        app.launch()
        definitions = IntentDefinitions(bundleIdentifier: "to.atpota.tracker")
    }

    func testLogWater() async throws {
        let water = try await definitions.entities["NumberTrackerEntity"].entities(matching: "Water")
        XCTAssertEqual(water.count, 1)
        let result = try await definitions.intents["LogValueIntent"]
            .makeIntent(tracker: water[0], value: 2.5)
            .run()
        let logged: Double = try result.value             // dynamic member lookup on the result
        XCTAssertEqual(logged, 2.5)
    }

    func testTrackersAreInSpotlight() async throws {
        let hits = try await definitions.entities["TrackerEntity"].spotlightQuery("Water")
        XCTAssertEqual(hits.count, 1)                       // physical device: Spotlight ≠ Simulator
    }

    func testSoloScreenAnnotatesItsTracker() async throws {
        let water = try await definitions.entities["TrackerEntity"].entities(matching: "Water")
        try await definitions.intents["OpenTrackerIntent"].makeIntent(target: water[0]).run()
        let annotations = try await definitions.entities["TrackerEntity"].viewAnnotations()
        XCTAssertEqual(annotations.count, 1)
        XCTAssertEqual(try annotations[0].entity.name, "Water")
    }
}
```

API facts:

- `IntentDefinitions(bundleIdentifier:)`, with `.intents`, `.entities`,
  `.enums`, `.valueQueries` and `.transientEntities` collections subscripted by
  type name.
- `AppIntentDefinition.makeIntent(…)` takes keyword arguments and returns
  something you `.run()`, giving a `ResolvedIntentResult` (`@dynamicMemberLookup`).
- `AppEntityDefinition.entities(matching:)`, `.makeReference(identifier:)`,
  `spotlightQuery(_:)` and `viewAnnotations()`.
- `AppEnumDefinition.makeCase(_:)`.

Reading a primitive `value` straight from the result (`let logged: Double`) is
[unverified]. Apple's samples read properties (`result.value.title`).

Then verify by hand:

- Shortcuts editor: parameter summaries read as sentences.
- Spotlight on device.
- Siri end-to-end with varied wording, voice-only (AirPods), with and without
  onscreen context, and in each supported language.

---

## 16. Open questions for the owner

1. **Space trackers in Siri and Spotlight.** The Spotlight index and Siri
   context are on-device, but a tracker in a space is the one place the app
   promises the firehose can't see. Two options:
   - **(a)** index and expose them like any tracker (voice logging works);
   - **(b)** keep them out (`IndexedEntity.hideInSpotlight = true`, and exclude
     them from `suggestedEntities()`) so they never appear in Siri suggestions.

   Recommend (a), with `ownership` correctly `[]` or `.shared`. Copy must never
   call this encrypted (CLAUDE.md, `SPACE_COPY.notEncrypted`).
2. **List trackers as `.notes` schema entities.** Adopting `.notes.appendText`
   and `.notes.note` [27] would let Siri AI handle "add 'planted tomatoes' to
   my garden log" with no App Shortcut. The schema expects a notes app: name,
   content, attachments, pinning, folders. Is a list tracker "genuinely" a
   note? Default: no; App Shortcut only.
3. **Public-record honesty for voice.** The Shortcuts action descriptions above
   carry the public-record sentence once. Spoken results don't, because it
   would repeat on every log. Is that the right "once per surface"?
4. **App name.** Every phrase depends on `CFBundleDisplayName`. Pick a name
   that's easy to say in "… in [name]".

---

## 17. Uncertain or unverified (check in Xcode 27)

- SwiftPM local package vs. framework target for metadata extraction. The
  iOS 27 runtime article still says "configure the package as a shareable
  binary framework", while WWDC25 says packages and static libraries work.
- `IntentExecutionTargets.main` overriding "controls run their intent from the
  widget extension". Only the session example shows it; there is no doc
  statement.
- `@Dependency` declared as a local inside a `@DeferredProperty` getter.
- Reading a primitive `ReturnsValue` in AppIntentsTesting (`let v: Double = try result.value`).
- `LongRunningTaskOptions` empty-set literal.
- `NegativeAppShortcutPhrases` initializer syntax.
- Whether App Shortcut matching honours `INAlternativeAppNames`.
- `com.apple.developer.siri` not being needed. Strongly implied (SiriKit-only),
  but not stated on a doc page.
- `.systemExtraLargePortrait` exact case name (transcript-derived).
- Exact Swift 6.4 diagnostics for app-target App Intents types under default
  `MainActor` isolation, and for `await activity.end(…)` from a `@MainActor`
  controller.
- `@Parameter(title:description:kind:)` short-form defaults.
- Siri AI device and region availability and any waitlist (third-party reports
  only). Also third-party: "Siri AI powered by Gemini" and "SiriKit
  deprecated". The SiriKit docs call it legacy, not deprecated.
- WWDC26-345's `ExecutionTargets` name: docs use `IntentExecutionTargets`, and
  `AppIntent.ExecutionTargets` is a typealias. Both compile; the docs spelling
  is used here.

---

## 18. Sources

Apple documentation (read through the DocC JSON at `developer.apple.com/tutorials/data/…`):

- App Intents: https://developer.apple.com/documentation/appintents
- App Intents updates (June 2026): https://developer.apple.com/documentation/updates/appintents
- App schema domains: https://developer.apple.com/documentation/appintents/app-schema-domains
  (Clock, Journaling, Notes, Reminders, System and in-app search domain pages)
- Apple Intelligence and Siri AI: https://developer.apple.com/documentation/appintents/apple-intelligence-and-siri-ai
- Making actions and content discoverable by Apple Intelligence: https://developer.apple.com/documentation/appintents/making-actions-and-content-discoverable-by-apple-intelligence
- Providing contextual cues to Apple Intelligence and Siri: https://developer.apple.com/documentation/appintents/providing-contextual-cues-to-apple-intelligence-and-siri
- Donating your app's data and actions to the system: https://developer.apple.com/documentation/appintents/donating-your-apps-data-and-actions-to-the-system
- Verifying your App Intents implementation: https://developer.apple.com/documentation/appintents/verifying-your-app-intents-implementation
- Configuring the runtime behavior of your app intents: https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents
- Making app entities available in Spotlight: https://developer.apple.com/documentation/appintents/making-app-entities-available-in-spotlight
- Symbol pages: `SyncableEntity`, `OwnershipProvidingEntity`, `EntityOwnership`, `IndexedEntityQuery`, `IntentExecutionTargets`, `AppIntent/allowedExecutionTargets`, `LongRunningIntent`, `LongRunningTaskOptions`, `CancellableIntent`, `IntentCancellationReason`, `UndoableIntent`, `IntentModes`, `EntityCollection`, `AppUnionValue`, `RunSystemShortcutIntent`, `IntentSystemContext/isVoiceOnly`, `AppIntentError/init(description:)`, `SnippetIntent`, `ShowsSnippetIntent`, `ShowsSnippetView`, `LiveActivityIntent`, `SetFocusFilterIntent`, `FocusFilterAppContext`, `SetValueIntent`, `ControlConfigurationIntent`, `AppShortcutsProvider`, `AppShortcut`, `AppShortcutPhraseToken`, `ShortcutTileColor`, `AppIntentsPackage`, `AppDependencyManager`, `IntentParameter`, `IntentParameterDependency`, `EntityProperty`, `ComputedProperty(title:)`, `TransientAppEntity`, `EnumerableEntityQuery`, `EntityStringQuery`, `IntentDialog`, `DisplayRepresentation`, `ConfirmationActionName`, `Deprecated symbols`
- WidgetKit / SwiftUI: `ControlWidget`, `ControlWidgetToggle`, `ControlWidgetButton`, `StaticControlConfiguration`, `AppIntentControlConfiguration`, `AppIntentControlValueProvider`, `ControlCenter`, `View/appEntityIdentifier(_:)`, `View/appEntityIdentifier(forSelectionType:identifier:)`, `View/appEntityUIElements(_:)`, `EnvironmentValues/isDynamicIslandLimitedInWidth`, `Text/init(timerInterval:pauseTime:countsDown:showsHours:)`
- ActivityKit: `Activity`, `request(attributes:content:pushType:)`, `request(…start:)`, `ActivityAttributes`, `ActivityContent`, `ActivityUIDismissalPolicy`, Displaying live data with Live Activities: https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities
- Core Spotlight `CSSearchableIndex.indexAppEntities(_:priority:)` / `deleteAppEntities(identifiedBy:ofType:)`
- UserNotifications `UNMutableNotificationContent.appEntityIdentifiers`
- App Intents Testing: https://developer.apple.com/documentation/appintentstesting and "Testing your App Intents code"
- SiriKit overview note: https://developer.apple.com/documentation/sirikit
- iOS & iPadOS 27 Release Notes: https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes
- Xcode 27 / 27.1 Release Notes: https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes
- HIG App Shortcuts: https://developer.apple.com/design/human-interface-guidelines/app-shortcuts
- HIG Siri: https://developer.apple.com/design/human-interface-guidelines/siri
- Entitlement: https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups

WWDC26 sessions:

- 240 Build intelligent Siri experiences with App Schemas: https://developer.apple.com/videos/play/wwdc2026/240/
- 343 Explore advanced App Intents features for Siri and Apple Intelligence: https://developer.apple.com/videos/play/wwdc2026/343/
- 344 Code-along: Make your app available to Siri: https://developer.apple.com/videos/play/wwdc2026/344/
- 345 Discover new capabilities in the App Intents framework: https://developer.apple.com/videos/play/wwdc2026/345/
- 295 Validate your App Intents adoption with AppIntentsTesting: https://developer.apple.com/videos/play/wwdc2026/295/
- 310 What's new in Shortcuts: https://developer.apple.com/videos/play/wwdc2026/310/
- 277 WidgetKit foundations: https://developer.apple.com/videos/play/wwdc2026/277/
- 223 Live Activities essentials: https://developer.apple.com/videos/play/wwdc2026/223/
- WWDC26 iOS guide: https://developer.apple.com/wwdc26/guides/ios/

Earlier sessions still relevant: WWDC25-275 "Explore new advances in App
Intents" (https://developer.apple.com/videos/play/wwdc2025/275/) and WWDC25-244
"Get to know App Intents" (https://developer.apple.com/videos/play/wwdc2025/244/).

Secondary (context only, not relied on for API facts):

- Matthew Cassinelli WWDC26 App Intents session index: https://matthewcassinelli.com/wwdc26-sessions-app-intents-siri-ai-apple-developer/
- dracode.dev on iOS 27 Siri: https://dracode.dev/blog/2026-06-08-09-wwdc-2026-siri-2-app-intents/
- Kodeco WWDC26 roundup: https://www.kodeco.com/53131394-wwdc26-sessions-worth-your-time
- Apple Developer Forums thread 759160 (AppIntentsPackage across modules): https://developer.apple.com/forums/thread/759160
