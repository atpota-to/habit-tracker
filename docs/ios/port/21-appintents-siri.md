# 21 · App Intents, App Shortcuts and Siri (iOS 27)

Status: research + design, 2026-10-20. Target: Xcode 27 (Swift 6.4), Swift 6
language mode, deployment target iOS 27.0, SwiftUI app. Nothing here is built
yet; this is the contract for the `TrackerIntents` layer of the native port.
It follows the web at `7ad3c23` (main after #177, P9.2 and P9.3, and #176,
P10 Books and Films; the update log at the end says what each needed here).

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
     with `appEntityIdentifier` (SwiftUI view modifiers [18.4],
     `NSUserActivity.appEntityIdentifier` [18.2]).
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
   - Every intent, entity, query and `AppShortcutsProvider` is `Sendable` (the
     protocols inherit `Sendable` and `SendableMetatype`). `AppIntentsPackage`,
     `DynamicOptionsProvider` and WidgetKit's `AppIntentControlValueProvider`
     do **not** (see §4.1).
   - Use `static let` for metadata, and make titles **literal constants**,
     because metadata is extracted at build time.
   - Keep the intents target on the package default, `nonisolated`, and hop to
     `@MainActor` only for UI and ActivityKit.
   - `@Dependency` values must be `Sendable`.
7. **Phase 8 (web `ddecb23`).** A logged amount on a measured tracker
   takes an optional unit and is stored in its base unit through 07's
   figures, never through Foundation's `Measurement` conversions (§3.6,
   §7.1). A workout has its own Shortcuts action (§7.12). A private form
   column is written only through the store's split into the personal
   space, and refused where that space isn't available here. Folders are
   Areas, and only areas are offered (§6.3, §12). Glance surfaces print
   figures the app worked out in the account's units (§10.3).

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
| `LongRunningIntent` (refines `ProgressReportingIntent`) + `performBackgroundTask(options:operation:)` / `performBackgroundTask(options:operation:onCancel:)`, `LongRunningTaskOptions` (`.requiresGPU`; default `[]`) | [27] | Run past the 30 s background limit while reporting progress. The `onCancel:` overload is constrained `where Self: CancellableIntent` | Data export / backfill only |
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
- `ForegroundContinuableIntent` (deprecated 26.0): DocC says "include
  '.foreground(.dynamic)' in the 'supportedModes'", then call
  `continueInForeground(_:alwaysConfirm:)`.
- `LiveActivityStartingIntent` (deprecated 17.0): use `LiveActivityIntent`.
- `AudioStartingIntent` (deprecated 17.0): use `AudioPlaybackIntent`.
- `@AssistantIntent/@AssistantEntity/@AssistantEnum(schema:)`.
- `AppShortcut.init(intent:phrases:shortTitle:systemImageName:)` with
  *optional* title and image: use the non-optional overload.
- `IntentParameter.requestValue(_:) -> any Error`: use the `async throws -> Value` overload.
- `AppShortcutParameterPresentationTitle`.
- `Activity.request(attributes:content:pushType:style:alertConfiguration:startDate:)`
  (introduced and deprecated in 26.0): use the `…alertConfiguration:start:` overload.
- Schema changes: `journal.search` is deprecated, and `calendar.deleteEvents`
  was renamed to `calendar.deleteEvent`.

**iOS 27 release-note items that affect us:**

- `AppEntity` instances have a **10 MB cumulative size limit** including child
  properties; exceeding it can crash the app ("the exception is logged"). The
  notes file this under "Fixed" (181763422), but the limit itself stands.
- *Known issue:* "Non-SF Symbol custom images for entities might not appear in
  Siri results for third-party apps" (177984074, still open; a related
  175031314 is marked fixed). **Use SF Symbols** in `DisplayRepresentation`
  images.
- Fixed in 27: "Siri might not resolve some entity types when your app has
  provided only an `EntityStringQuery`".
- Fixed in Xcode 27: an App Shortcut phrase with an App enum value could give
  unexpected Siri responses. We use one (`MoodLevel`).
- Shortcuts known issue: "If an app intent uses Duration or `LPLinkMetadata`,
  creating a shortcut with that intent and then attempting to edit it with
  'Describe a change' might fail." We avoid `Duration` parameters and pass
  minutes as `Double`. Formatting a `Duration` inside `perform()` for the
  dialog (§7.4) is not an intent *parameter* and should be unaffected
  [unverified].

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
    ├─ TrackerShortcuts: AppShortcutsProvider   ← here (exactly one provider per app; see §3.1)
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

var products: [Product] = [.library(name: "TrackerKit", targets: ["TrackerKit"])]
var targets: [Target] = [
    // Foundation only. `swift build` / `swift test` on Linux.
    .target(name: "TrackerKit"),
    .testTarget(name: "TrackerKitTests", dependencies: ["TrackerKit"]),
]
#if !os(Linux)
// Apple-only (imports AppIntents/ActivityKit). Kept out of the Linux package graph:
// `swift test` builds every target in the package, not only the ones the tests depend on.
products.append(.library(name: "TrackerIntents", targets: ["TrackerIntents"]))
targets.append(.target(name: "TrackerIntents", dependencies: ["TrackerKit"]))
#endif

let package = Package(
    name: "TrackerPackages",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: products,
    targets: targets,
    swiftLanguageModes: [.v6]
)
```

Do **not** add `.defaultIsolation(MainActor.self)` to `TrackerIntents`; see §4.
The string form `.iOS("27.0")` avoids relying on a `.v27` enum case in a given
tools version. The `#if !os(Linux)` guard is evaluated on the host that
resolves the manifest; with the unconditional form, `swift test` on Linux
fails with "no such module 'AppIntents'" (checked with Swift 6.4.1 on Linux).
`swift build --target TrackerKit` works either way.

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

// App target. `AppIntentsPackage` does not inherit Sendable, so under the target's
// default MainActor isolation this type would get a MainActor-isolated conformance;
// `nonisolated` keeps it a plain nonisolated conformance (§4.3).
import AppIntents
import TrackerIntents
nonisolated struct TrackerAppIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TrackerIntentsPackage.self] }
}

// Widget extension: same shape, its own type name.
nonisolated struct TrackerWidgetsIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [TrackerIntentsPackage.self] }
}
```

The `AppShortcutsProvider` goes in the **app target**. A DTS engineer on the
forums: "you should have an AppShortcutProvider declared in your main app
target". WWDC25-244: "Your app should define a single provider, containing all
your App Shortcuts".

**Conflict:** Apple's current "App Shortcuts" article
(`/documentation/appintents/app-shortcuts`) says to "Include this type in your
app, app extension, Swift package, or library that you use to manage your
intents-related code … Define your shortcuts in the same place you define the
app intents that those shortcuts use." So a provider inside `TrackerIntents`
is documented too. We keep the app-target placement because that is the
configuration DTS confirms works for metadata extraction. If the provider ever
moves into the package, delete the app-target one: there must be exactly one.
[unverified which placement Xcode 27's extractor prefers]

### 3.2 Entitlements, capabilities, Info.plist

| Where | Key | Value / note |
|---|---|---|
| App + widget ext (+ intents ext if added) | `com.apple.security.application-groups` | `["group.app.ethogram"]` (placeholder id; format `group.<name>`) |
| App + extensions that must call the BFF | Keychain access group | none of its own: `kSecAttrAccessGroup = "group.app.ethogram"`, the App Group, with only the application-groups entitlement (00 C-17). It holds a token per account and the active pointer (03 §2.2a, P9.1); v1's extensions send no network writes (§3.4) |
| App Info.plist | `NSSupportsLiveActivities` | `YES` (needed to start the timer Live Activity) |
| App Info.plist | `NSSupportsLiveActivitiesFrequentUpdates` | not needed; the timer counts locally |
| App Info.plist | `NSUserActivityTypes` | `["app.ethogram.activity.viewTracker", "app.ethogram.activity.checkin"]` for the onscreen `userActivity` types |
| App Info.plist (optional) | `CFBundleIcons › CFBundlePrimaryIcon › NSAppIconActionTintColorName`, `NSAppIconComplementingColorNames` | Colours of the App Shortcuts platter (asset-catalog colour names) |
| App Info.plist | `CFBundleDisplayName` | The spoken `\(.applicationName)`: `$(TRACKER_DISPLAY_NAME)`, "Ethogram" (D-14, 00 I-2), the same as the in-app name, `AppInfo.name` |
| Siri capability (`com.apple.developer.siri`) | **not needed** for App Intents / App Shortcuts. The entitlement page says the App Store requires it "for iOS or watchOS apps containing Intents app extensions that handle any Siri requests other than shortcut requests", i.e. SiriKit `INIntent` handlers. No page says in so many words that App Intents never need it [unverified for that negative] |

Spoken alternative app names: the SiriKit-era Info.plist key
`INAlternativeAppNames` exists. Whether App Shortcut matching honours it on
iOS 27 is [unverified]. Don't rely on it while the product name is open.

### 3.3 Shared data via the App Group

One container is the source for the app, widgets, controls and the Live
Activity:

```swift
import Foundation

public enum SharedContainer {
    public static let groupID = "group.app.ethogram"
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
        ControlCenter.shared.reloadControls(ofKind: "app.ethogram.control.timer")   // [18]
        WidgetCenter.shared.reloadTimelines(ofKind: "app.ethogram.widget.today")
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
- As built the app alone writes the running clock (`GlanceSurfaces`), and an
  extension's service writes it for what it queued; an intent never does, and
  calls `TimerActivityController.follow(_:)` in place of `show` and `end`.
- An intent run by a widget's or a control's button writes the file before it
  returns: the system redraws at once, and a second later is too late.
- A request left in the inbox by another account waits for that account
  (`InboxFile.take(where:)`; nothing is dropped, C-223).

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
    public var id: String              // AT-URI: at://did/app.ethogram.number/rkey
    public var name: String
    public var substrate: String       // number | time | list | dataset | project
    public var inputMethod: String?    // toggle | counter | value | rating | clock | note | composer | choice | form
    public var unit: String?           // the unit the READER reads (07 `figures.figureUnit`: the owner's pin, else
                                       // their units system), never the record's `unit` (a measured record holds its
                                       // base, "m"); the free-text unit ("glasses") for an unmeasured tracker
    public var dimension: String?      // 07 `units.measureOf`: distance | mass | volume | length | elevation |
                                       // temperature | speed; nil for a free-text unit (and for a counter or a connection)
    public var scale: Int              // 07 `figures.recordScale`: the dimension's for a measured tracker, else the
                                       // record's 0...6; what `IntentLogging.resolveNumber` stores at (§3.6)
    public var entryMode: String?      // dataset: generic | workout (09 `workout.isWorkout`); nil otherwise
    public var sport: String?          // a workout's stored sport id (09 `workout.storedSportOf`), nil otherwise
    public var ratingRange: ClosedRange<Int>?
    public var categories: [String]    // time
    public var vocabulary: [String]    // list choice mode
    public var summary: String?        // description
    public var labelID: String?        // brick | slate | mustard | moss | plum | kraft, or since web D-37 a hex of the
                                       // owner's own, "#C2267A" (00 §5: `TrackerLabel`, a struct since C-285)
    public var emoji: String?          // web D-37: the emoji it wears (05 2.7.5 `emojiFor`, never empty when written);
                                       // nil in a snapshot written before D-37. `mark` is what a widget draws:
                                       // `emoji`, else its glyph's stand-in (`TrackerGlyph.emoji(glyph)`), 00 C-288
    public var inSpace: Bool           // written to a permissioned repo (personal or group space)
    public var inGroupSpace: Bool
    public var isConnected: Bool       // auto-tracked: manual logs refused
    public var isArchived: Bool
    public var isMood: Bool            // the account's mood tracker (preset id), see RateMoodIntent
    public var figuresInApp: Bool      // its Apple Health link is sensitive or device-held here (25
                                       // `HealthGate.onGlanceSurfaces` false): no intent speaks its figures (C-224)
}

public struct CheckinSnapshot: Sendable, Hashable { public var id: String; public var name: String; public var trackerCount: Int }
public struct FolderSnapshot: Sendable, Hashable {   // an AREA only (08 `areas.isAreaFolder`), §3.6
    public var id: String; public var name: String
    public var memberIDs: [String]     // 08 `areas.areaMembers(…).order`, trackers only, an `unavailable` slot dropped
}
public struct LoggedNumber: Sendable, Hashable {     // what `logNumber` recorded, §3.6
    public var value: Double           // the figure as given, in `unit`
    public var unit: String?           // the unit it was read in (the one said, else the reader's); free-text unit or nil
    public var stored: Int             // the integer the entry holds (base unit for a measured tracker)
    public var text: String            // "5 km" (07 `figures.measuredFigureStored`, trimmed), "2 glasses", "2"
}
public struct LoggedRow: Sendable, Hashable { public var trackerName: String; public var noun: String; public var line: String }
public struct RunningClockSnapshot: Sendable, Hashable, Codable { public var trackerID: String; public var trackerName: String; public var category: String?; public var startedAt: Date; public var labelID: String? }
public struct SessionSnapshot: Sendable, Hashable { public var trackerName: String; public var seconds: Int; public var category: String? }
public struct ClockChange: Sendable {
    public var started: RunningClockSnapshot; public var stoppedPrevious: SessionSnapshot?
    public var accountDID: String      // the account the clock started in (the store's `did`), for the Live Activity (P9.1, C-73)
}
public struct DayProgressSnapshot: Sendable { public var done: Int; public var total: Int; public var remaining: [TrackerSnapshot] }

/// Implemented by the app's offline-first store (optimistic local write + outbox op).
/// Every method returns after the LOCAL write; network flush happens later.
public protocol TrackerIntentService: Sendable {
    func trackers() async throws -> [TrackerSnapshot]                 // not archived
    func trackers(ids: [String]) async throws -> [TrackerSnapshot]
    func folders() async throws -> [FolderSnapshot]
    func checkins() async throws -> [CheckinSnapshot]
    func nextCheckin(now: Date) async throws -> CheckinSnapshot?       // utils/checkin.js port
    func logNumber(trackerID: String, value: Double, unit: String?, day: Date) async throws -> LoggedNumber   // §3.6
    func logWorkout(trackerID: String, distance: Double?, distanceUnit: String?, moving: String?,
                    elevation: Double?, elevationUnit: String?, day: Date) async throws -> LoggedRow        // §3.6, §7.12
    func setDone(trackerID: String, done: Bool, day: Date) async throws -> DayBefore?   // as built: what the day held, nil when nothing changed
    func putBack(_ before: DayBefore) async throws                     // as built: Undo puts the day back whole
    func clearDay(trackerID: String, day: Date) async throws
    func startClock(trackerID: String, category: String?) async throws -> ClockChange
    func stopClock() async throws -> SessionSnapshot?
    func runningClock() async throws -> RunningClockSnapshot?
    func addListEntry(trackerID: String, text: String, title: String?, choice: String?) async throws
    func todayProgress(now: Date) async throws -> DayProgressSnapshot
    func streak(trackerID: String, now: Date) async throws -> Int      // goals.js deriveGoalStatus port
}
```

**Signed out.** With no account the store holds nothing and refuses every
mutation before any optimistic change, returning its failure value instead
(02 §1.19, `noAccount`; the web's `trackerStore.js` guards all 55
mutations this way at `7ad3c23`, as at `2ac5180` and `ddecb23`; 49 at
`71efad6`). For
an intent that value is a bare refusal (`ok: false` with no refusal words
to speak, 02 §6 Q10), and a
refusal is not a write, so the service checks the session before it calls
the store and speaks its own words: with no signed-in DID (the
store's, or in a process outside the app the widget snapshot's `did`),
`trackers()`, `trackers(ids:)`, `folders()` and `checkins()` answer `[]`, so
Siri, Shortcuts and every picker offer nothing, and every other member
throws before it touches the store, which the intents surface as
`IntentFailure.signedOut` (§7). Sign-out
resets the store, so the next widget snapshot the writer builds has `did:
nil` and no trackers (00 §3.17), the clock mirror is written `nil`, the Live
Activity ends (`TimerActivityController.reconcile` with no clock, §11.2),
donations are deleted (§9)
and the Spotlight index loses the account's trackers (§6.4). A request
already in the inbox when the app drains it signed out replays through a
store action that refuses it (00 C-16), so it writes nothing. With another
account signed in here, a sign-out carries on as it instead (next
paragraph), and the snapshot, the mirror and the index follow that account.

**One account at a time** (P9.1, D-29; reconcile 2026-12-17; C-222).
Several accounts can be signed in on the device, and one is active:
`tokens.activeDid()`, the pointer in the Keychain shared through the App
Group (03 §2.2a, 00 C-17). Every intent, entity query, widget, control,
Siri phrase, Spotlight item, donation, the Focus filter and the Live
Activity act as that account and only it: no account parameter, no
account picker, no per-account widget. In the app the service reads the
store's `did`, which is the active account's; outside it, the widget
snapshot's `did`, and the snapshot only ever holds the active account.
"Signed out" above means no active account: none here, or the active
one's session refused at launch, which the web marks signed out without
carrying on (`oauth-client-backend.js#initialize`, `markSignedOut`). An
id whose record DID (through 01's `SpaceURI`, so a group-space tracker
reads as its writer's) isn't the active account's never resolves: `trackers(ids:)` drops it, a query
that drops every id it was asked for for that reason throws
`IntentFailure.otherAccount` (§7), and a mutating member given one throws
it before it touches the store. So a Shortcut, widget or control set up
under the other account says why rather than "not found", and a write
can't land in the account it wasn't made for (22's Log in words, whose
confirmation can outlive a swap, relies on it). A switch,
an account added at sign-in and a sign-out that carries on are one
in-process swap (02 §3.10, `switchStores(to:)`). What this layer does is
its two rows of 02's account-change hub (02 §3.10, C-129: row 1
the inbox, row 3 the glance surfaces), each an `AccountChangeHandler`
called at `leaving(did, why)` with the account left before anything of
it is reset, then at `arrived(did)` with the next. At `leaving`, for
`.switched` and `.signedOut` (the account you're in):

1. The intent inbox is drained into the
   store still bound to `did` (`IntentInbox.drain()`, C-16), so a tap
   made as the account left is written as it; its ops stay keyed to that
   DID and go out with its token (02 C-128). A request drained
   later whose `did` isn't the bound account's is dropped and logged
   without its contents (C-223), as one drained signed out is
   (C-103).
2. The Spotlight items of `did`'s trackers are removed (§6.4).
3. The donations are deleted (§9).
4. Its Live Activity ends (§11.2, `end(accountDID:)`).
5. The clock mirror is cleared and the widget snapshot is rewritten with
   `did: nil`, then every timeline and control reloads, so a widget or
   control that runs mid-swap answers `signedOut` rather than act as the
   account left (C-103's rewrite, for every account change).

For `.forgotten` (another account, not the active one) only step 4 runs,
in case an activity of it is left; nothing shared holds it otherwise.
At `arrived(did)` (02 §3.10 step 9, once `initialize` has painted the
next account's snapshot), the writer writes its widget snapshot and
reloads every timeline and
control (`WidgetCenter.shared.reloadAllTimelines()`,
`ControlCenter.shared.reloadAllControls()`), the clock mirror takes its
running clock or nil, `reconcile(with:accountDID:)` starts its own Live
Activity when its clock runs (11 §2.7, C-197), its trackers are
indexed (§6.4), and `TrackerShortcuts.updateAppShortcutParameters()`
runs (below). A Focus filter or a configured widget naming an area of the
account left reads as no area (§10.1, §12).

**A write the server refuses later.** Every mutating member returns after
the local write, so its dialog says what this device recorded. If the drain
later drops the op for good (a 4xx), the store reverts it on the reload and
says so once, in the app (`A change couldn’t be saved and was reverted.`,
02). A new tracker the server refused that way (02's `refused`,
`wasRefused`) is gone from the store after the reload, so its entity stops
resolving like any deleted tracker's.

These structs are `public`, but Swift's synthesized memberwise initializers are
`internal`. The app's store adapter (another module) builds `TrackerSnapshot`,
`RunningClockSnapshot` and the rest, so each struct needs an explicit
`public init(...)` in TrackerKit, or the adapter fails to compile with
"initializer is inaccessible due to 'internal' protection level".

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
        // Read-mostly service over the App Group store (no network). Build it first: the
        // `dependency:` autoclosure is `@Sendable` and nonisolated, so it can't reference a
        // MainActor-isolated static from this (MainActor-default) target. Writing
        // `add(dependency: TrackerBackend(service: SharedStoreReader.service))` inline fails with
        // "main actor-isolated static property 'service' can not be referenced from a Sendable closure".
        let backend = TrackerBackend(service: SharedStoreReader.service)
        AppDependencyManager.shared.add(dependency: backend)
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

### 3.6 Phase 8 in the facade: units, workouts, private columns, areas

Web `ddecb23` (P8.1 to P8.7) changed what a log is. The facade keeps one
rule per change, so no intent, widget or snippet reimplements it.

**A measured figure (D-24, D-25).** A number amount (`inputMethod:
'value'`, not connected) or a form's number column may measure a
dimension; its record then stores the BASE unit at the dimension's fixed
scale (metres at 3, grams at 1, °C at 2…), and each reader reads it in
their own system (`preferences.units`, else the device's region) unless
the owner pinned a unit (owner only). The facade follows the web's log
sheet and the MCP server's `log`:

- `logNumber(trackerID:value:unit:day:)` reads `value` in `unit` when one
  is given, else in the reader's unit (`TrackerSnapshot.unit`, which is
  07 `figures.figureUnit`, the unit the log sheet's label names), and
  stores 07 `figures.displayToStoredNumber(tracker, value, unit: unit)`:
  the ONE path a typed figure enters a record. On a measured tracker a
  `unit` that isn't one of its dimension's (07 `units.isUnitOf`) is
  refused before any write, as the MCP's `measuredUnit` refuses it; on a
  free-text tracker a `unit` other than its own (case-insensitive) is
  refused, as the MCP's `refuseOtherUnit` refuses it (`IntentFailure`,
  §7). An intent's unit is an `IntentUnit` case, not the words said, so on
  a free-text tracker it also matches when 07 `units.recogniseUnit(own)`
  reads the tracker's own unit as that id ("litres" is `L`, so "2 litres"
  to a free-text Water counting "litres" is stored as 2, unconverted, as
  the MCP stores `unit: "litres"`); "glasses" reads as none, so any unit
  said to Water is refused. The units an intent accepts are the app's (07
  `units.UNITS`, 19 ids); the MCP also accepts a dimension's base (`m/s`),
  which the app has no unit for, so an intent never offers it.
- **The guardrail.** The store's `logNumber` runs 05
  `EntryGuardrails.check` on the day's final value and refuses a breach
  with a toast and `OkResult.refusal = .guardrail(message)` (00
  `StoreRefusal`), writing nothing. The app's adapter turns that refusal
  into `AppIntentError(description: refusal.message)`, so the dialog never
  says "Logged" for a figure that wasn't: on Run with a daily cap of 50 km
  (`entry.max` 50000000), "Log 60 to Run" read by an imperial reader
  stores nothing and says `Over the daily cap of 31.07 mi` (the web's words,
  no full stop, in the reader's unit since D-24). Out of the app's process
  the request is queued, and the store refuses it with the same toast when
  the app drains the inbox (00 C-16).
- **No figure converts through Foundation.** `Measurement.converted(to:)`
  uses Foundation's coefficients (`UnitLength.miles` 1609.34 m,
  `UnitMass.pounds` 0.453592 kg, `UnitSpeed.kilometersPerHour` 0.277778
  m/s, from Apple's DocC tables), not the app's (1609.344, 453.59237 g,
  1/3.6), so it stores a different integer: 3 mi is 4828020 through
  Foundation and 4828032 through 07, 150 lb is 680388 against 680389
  (Swift 6.4.1 `swiftc` on Linux against `v1b.mjs`, below). A
  `Measurement` an intent receives is read in its own unit, the unit is
  mapped to a 07 unit id by identity (`.kilometers` → `km`, `.miles` →
  `mi`, `.meters` → `m`, `.yards` → `yd`, `.feet` → `ft`), and only then
  converted by 07 (C-218, folded into 07's C-161).
- The dialog prints what was stored in the unit it was given in, trimmed
  (07 `figures.measuredFigureStored(t, stored, unit:, trim: true)`); a
  free-text tracker prints as before (`LoggedNumber.text`).
- Connected trackers never measure (a connection counts in the source's
  own units: 07 `units.measureOf` returns nil), and neither does a
  counter, a rating or a toggle, so their path is unchanged.

**A form row, and a workout's (D-26, D-28).** A row is written by the
store's `addRow`, which splits it by each column's CURRENT visibility (08
`fieldPrivacy.splitRow`): public values in the `…entry`, private ones in
its `…entryPart` in the personal space. The facade never writes a part
itself. Where the part can't be written (no personal space, or spaces
don't work here: `privatePartSpace()` is nil, so 08
`fieldPrivacy.privateInputLocks(t, writable: false)` locks every private
column with `Kept in your private space, which isn’t available here.`),
an intent that carries a value for a locked column is refused before any
write and says which column (I-89; the MCP's `log_row` refuses a
private column the same way, before writing anything). A value for a
column the tracker doesn't have on is refused too (MCP `log_row`: only
the tracker's own fields). No intent writes a route: only an import
does (09 `route.storedRoute`, the import sheet), and a manual log never
carries one.

**Areas (D-27).** `folders()` lists AREAS only: a public folder in the
account's own repo (08 `areas.isAreaFolder`), never a group's descriptor
folder, which the web never lists, opens or offers. `memberIDs` is the
joined order (08 `areas.areaMembers`): the folder's public members plus
the personal-space trackers its `…folderPart` lists, so a Focus filter or a
widget set to an area shows its private members too, on this device. The
member list lives only in the App Group snapshot (device-local, like the
store snapshot), never in a donation or the Spotlight index. The code name
stays `FolderEntity`/`FolderSnapshot`, as the web keeps "folder" in code
(CLAUDE.md "Areas"); every word a person reads says Area.

**Out of the app's process.** `logWorkout` is never queued in the intent
inbox (00 C-16): a row may hold a private value, and only the store's
split may place it. `InboxIntentService.logWorkout` throws
`IntentFailure.openApp`; no widget or control offers it, and
`LogWorkoutIntent` runs `.main` (§3.4). This is the one mutating
`TrackerIntentService` member with no `InboxRequest.Kind`, which amends
00 §3.17 ("exactly the mutating TrackerIntentService methods") and C-16's
list of kinds. `logNumber` keeps its inbox path with the unit resolved at
intent time: the request carries the stored figure (C-219).

**Where the rules live.** Every decision above is pure and Linux-safe, so
it lives in TrackerKit's `IntentLogging` (`Intents/IntentLogging.swift`):

- `resolveNumber(_ t: TrackerSnapshot, value: Double, unit: String?)` →
  `Result<LoggedNumber, IntentLogRefusal>`. It reads only the snapshot
  (`dimension`, `scale`, and `unit`, which is already the reader's: the
  owner's pin, else the account's system), so the app and
  `InboxIntentService` get the same integer from the same snapshot. A
  measured figure is 07 `Units.displayToStored(.double(value), measure,
  FigureOpts(unit: unit.flatMap(MeasureUnit.init(rawValue:))), viewer:)`
  with the unit forced, which equals `figures.displayToStoredNumber` on
  the record because a forced unit bypasses the pin and the system. A
  free-text figure is 01 `toStored(value, scale:)`.
- `resolveWorkout(_ t: FigureHolder, distance:distanceUnit:moving:elevation:elevationUnit:locks:viewer:)`
  → `Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal>`,
  over the 07 and 09 ports, on the record itself. It runs only in the
  app, since a workout is never queued.

`IntentLogRefusal` (`notItsUnit(name, units)`, `noUnits(name, own)`,
`privateColumn(label)`, `notOn(name, column)`, `movingTime`,
`nothingToLog`, `wrongKind`) carries its words, so the Linux suite
asserts the copy. `IntentFailure` (§7) only wraps them in an
`AppIntentError`. The guardrail is the store's own refusal: the adapter
speaks `OkResult.refusal.message`, and `IntentLogging` doesn't repeat
the check.

---

## 4. Swift 6 strict-concurrency rules for this layer

1. **Most of it is `Sendable` by protocol.** These inherit `Sendable` and
   `SendableMetatype` in the 27 SDK: `AppIntent` (and every refinement:
   `SetValueIntent`, `LiveActivityIntent`, `ControlConfigurationIntent`,
   `WidgetConfigurationIntent`, …), `AppEntity`, `AppEnum`, `EntityQuery` and its
   refinements (`EntityStringQuery`, `EnumerableEntityQuery`,
   `IndexedEntityQuery`) and `AppShortcutsProvider`. The property wrappers
   `IntentParameter`, `EntityProperty` and `IntentParameterDependency` are
   final classes declared `Sendable`.
   - **Not** Sendable by protocol (DocC declarations): `AppIntentsPackage`
     (`protocol AppIntentsPackage`, no inheritance), `DynamicOptionsProvider`
     (`: _SupportsAppDependencies` only; `EntityQuery` inherits *it*, not the
     other way round) and WidgetKit's `AppIntentControlValueProvider`. A
     standalone options provider such as `TimeCategoryOptions` is therefore
     only as Sendable as its stored properties; keep it stateless apart from
     `@IntentParameterDependency`.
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
     setting). Under it, a type whose primary declaration conforms to a
     protocol that inherits `SendableMetatype` (every `AppIntent`, `AppEntity`,
     `EntityQuery`, `AppShortcutsProvider`, `ControlConfigurationIntent`) is
     **inferred `nonisolated` as a whole**. There is no conformance error, but
     every member, helpers included, is nonisolated, so a helper that touches
     MainActor state synchronously fails with "call to main actor-isolated …
     in a synchronous nonisolated context". (Checked with Swift 6.4.1 and
     `-default-isolation MainActor`, with and without
     `InferIsolatedConformances`/`NonisolatedNonsendingByDefault`, against mock
     protocols shaped like the DocC declarations.)
   - A type that conforms only to a protocol **without** `Sendable` stays
     `@MainActor` and gets an inferred MainActor-isolated conformance. That
     covers `AppIntentsPackage`, `AppIntentControlValueProvider`, WidgetKit's
     `TimelineProvider`, and any plain `struct … : Sendable` helper whose
     memberwise `init` then becomes MainActor-isolated. Using such a
     conformance from nonisolated generic code is an error ("main
     actor-isolated conformance of 'X' to 'P' cannot be used in nonisolated
     context"). Declare these `nonisolated struct` (Swift 6.2+ allows
     `nonisolated` on type declarations).
   - The package target defaults to `nonisolated`, which is one reason the
     intents live there.
   - So, in the app and widget targets: `nonisolated` is redundant (but
     harmless) on the `AppShortcutsProvider` and on intents, and needed on
     `AppIntentsPackage` types, control value providers, timeline providers
     and the state structs they build. [unverified: exact Xcode 27 diagnostic
     wording, since the check used mocks, not the real SDK]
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
   look the activity up by `id` inside the call. A Swift 6.4.1 check against
   a mock with the DocC shape (`class Activity<A>: Identifiable`, nonisolated
   `async` `update`/`end`, nonisolated static `activities`) compiles the
   §11.2 controller without diagnostics; the real SDK is [unverified].
6. **Property wrappers.** `@Parameter` (`IntentParameter`) and `@Property`
   (`EntityProperty`) are final classes declared `Sendable`, safe inside
   Sendable types. Still, don't hand them to your own background tasks. Read
   the value into a local `let` first (`let value = self.value`).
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

A spoken unit (§3.6, §7.1, §7.12) is `IntentUnit`, in the same file
(`TrackerIntents/Entities/AppEnums.swift`, 00 §4). It is NOT named
`MeasureUnit`, because TrackerKit already declares `public enum
MeasureUnit: String` (01's `Model/Enums.swift`, built in K1.2; 07's
`Util/Measure/Units.swift` extends it), and a second
`MeasureUnit` in a module that imports TrackerKit would shadow it, so
every unqualified use there would mean the wrong type. The two enums
have the same cases (07's names: `inch`, `litre`, `flOz`, `celsius`,
`fahrenheit`, `kmh`) and the same raw values (07's unit ids), so the
mapping is `MeasureUnit(rawValue: said.rawValue)!`, with no table.

```swift
public enum IntentUnit: String, AppEnum {
    case km, m, cm, mm, mi, yd, ft
    case inch = "in"
    case kg, g, lb, oz, ml
    case litre = "L"
    case flOz = "fl oz"
    case celsius = "°C", fahrenheit = "°F"
    case kmh = "km/h", mph
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Unit"
    public static let caseDisplayRepresentations: [IntentUnit: DisplayRepresentation] = [
        .km: DisplayRepresentation(title: "kilometres", subtitle: nil, image: nil,
                                   synonyms: ["km", "kms", "kilometre", "kilometer", "kilometers"]),
        // … one per case: the title is 07 `units.unitWords(id)`, the synonyms are the words
        // 07 `units.recogniseUnit` reads as that id (its UNIT_WORDS table)
    ]
    public var measureUnit: MeasureUnit { MeasureUnit(rawValue: rawValue)! }   // TrackerKit's, 01 (07 extends it)
}
```

---

## 6. Entities and queries

### 6.1 Entity map

| Entity | Wraps | Query | Indexed | Used by |
|---|---|---|---|---|
| `TrackerEntity` | any tracker | `TrackerEntityQuery`: `EntityStringQuery`, `IndexedEntityQuery` | **yes** | open, streak, search, focus, onscreen, Spotlight |
| `NumberTrackerEntity` | number substrate (toggle/counter/value/rating), not connected (so never Books or Films, §6.3) | `NumberTrackerQuery`: `EntityStringQuery` | no | Log a value, rate |
| `HabitEntity` | number + `toggle` | `HabitQuery` | no | Mark done (Siri, widget, control) |
| `TimeTrackerEntity` | time substrate | `TimeTrackerQuery` | no | Start timer, control |
| `ListTrackerEntity` | list substrate | `ListTrackerQuery` | no | Add a note |
| `WorkoutTrackerEntity` | a dataset with `entryMode: 'workout'` (09 `workout.isWorkout`), not archived | `WorkoutTrackerQuery`: `EntityStringQuery` | no | Log a workout (§7.12) |
| `CheckinEntity` | a check-in in the `…checkins` singleton | `CheckinQuery`: `EnumerableEntityQuery` | no | Start check-in |
| `FolderEntity` | an **area**: a public `…folder` the account owns (08 `areas.isAreaFolder`), never a group's descriptor folder; reads "Area" | `FolderQuery`: `EnumerableEntityQuery` | no | Focus filter, Today widget configuration |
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
    public var unit: String?          // the reader's unit ("km" or "mi"), never the record's base (§3.6)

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
        case ("dataset", _) where s.entryMode == "workout":
            Self.sportSymbols[s.sport ?? ""] ?? "figure.run"   // a workout reads by its sport (09 `workout.SPORTS`)
        case ("dataset", _):       "tablecells"
        default:                   "checklist"
        }
    }
    /// SF Symbols per sport (09 `workout.SPORT_IDS`). The names are [unverified] against the
    /// SF Symbols 8 catalogue; a missing name draws nothing, so check each on a Mac.
    static let sportSymbols: [String: String] = [
        "run": "figure.run", "ride": "figure.outdoor.cycle", "swim": "figure.pool.swim",
        "walk": "figure.walk", "hike": "figure.hiking", "row": "figure.rower",
    ]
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

`@Property(title:indexingKey:)` [18] and the macros `@ComputedProperty(title:)` /
`@ComputedProperty(title:indexingKey:)` / `@DeferredProperty(title:)` [26]
exist. Apple's guidance (WWDC25-275) is to prefer `@ComputedProperty` and fall
back to `@DeferredProperty` only when the value is expensive. Expose the properties the **Shortcuts "Use
Model" action** should see (WWDC26-310: the model only knows the properties you
expose).

```swift
// Add to TrackerEntity when the store can answer cheaply. @DeferredProperty only resolves
// when a system feature (Shortcuts, Use Model) asks for it, and Spotlight does NOT index it:
// "The system doesn't index it when you donate an IndexedEntity to a Spotlight index."
@DeferredProperty(title: "Current streak")
public var currentStreak: Int {
    get async throws {                              // Apple's examples show `get async`; `throws` [unverified]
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

Every query resolves the active account's ids only (§3.5, "One account at
a time"): `trackers(ids:)` drops an id of another account on this device,
and `entities(for:)` throws `IntentFailure.otherAccount` when every id it
was asked for was dropped that way. `CheckinQuery` and `FolderQuery` read
the active account's singleton and folders, so another account's ids never
match there either.

`NumberTrackerEntity.unit` is the snapshot's: the reader's unit for a
measured amount (§3.6), so the subtitle reads "km" for one reader and "mi"
for another while the record holds metres. It also carries `dimension:
String?` (nil for a free-text unit), which `LogValueIntent` validates a
said unit against.

The others use the same shape:

- `HabitEntity.accepts`: `substrate == "number" && inputMethod == "toggle" && !isConnected`.
- Books and Films (P10, D-31; 14) are number amounts whose `connection` is
  fixed at create (14's `Library`, JS `library.js#libraryOf`), so
  `isConnected` is true and `NumberTrackerQuery` and `HabitQuery` leave
  them out: no intent logs them. A book or a film is saved through 14's
  sheet, which writes Bookhive's or Popfeed's own record over the
  network, never an entry; the count follows from those records, read
  again after the save and at every load (02 `syncLibraryCount`,
  `syncConnectedTracker`). They stay `TrackerEntity`s (open, streak,
  Spotlight), subtitled by their unit, "books" or "films", with the
  `number` symbol: `TrackerSnapshot` carries no library, and the web's
  `book` and `film` glyphs (05 `trackerGlyph.js`) are the app's drawing,
  not an SF Symbol. No intent adds a book or logs a film: D-31 names
  none.
- `TimeTrackerEntity`: `substrate == "time"`; it carries `categories: [String]`.
- `ListTrackerEntity`: `substrate == "list"`; it carries `vocabulary: [String]`.
- `WorkoutTrackerEntity.accepts`: `substrate == "dataset" && entryMode ==
  "workout" && !isArchived` (a workout is never connected). It carries
  `sport: String?` and shows the sport's name as its subtitle (09
  `workout.getSport(sport).name`, "Running"; `WORKOUT_FALLBACK.name`,
  "Workout", for a sport the app doesn't know), with the sport's symbol
  (§6.2). Its `typeDisplayRepresentation` is `"Workout"`.

```swift
public struct CheckinEntity: AppEntity, SyncableEntity {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Check-in"
    public static let defaultQuery = CheckinQuery()
    public let id: String                         // check-in id inside the …checkins singleton (synced)
    @Property(title: "Name") public var name: String
    public let trackerCount: Int
    public init(_ c: CheckinSnapshot) { id = c.id; trackerCount = c.trackerCount; name = c.name }
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(trackerCount) trackers",
                              image: .init(systemName: "sun.horizon"))
    }
}

/// A short list (Morning, Evening, …): EnumerableEntityQuery lets the system offer them all
/// and auto-generates a "Find Check-ins" Shortcuts action.
public struct CheckinQuery: EnumerableEntityQuery {
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func allEntities() async throws -> [CheckinEntity] {
        try await backend.service.checkins().map(CheckinEntity.init)
    }
    public func entities(for ids: [String]) async throws -> [CheckinEntity] {
        try await allEntities().filter { ids.contains($0.id) }
    }
    public func suggestedEntities() async throws -> [CheckinEntity] { try await allEntities() }
}
```

`FolderEntity` / `FolderQuery` are identical in shape to the check-in pair.
`id` is the folder AT-URI and the query is an `EnumerableEntityQuery`. Since
P8.4 a folder is an **Area** in every word a person reads (D-27), so its
`typeDisplayRepresentation` is `"Area"`, its subtitle is 08
`areas.areaReading` ("5 trackers and 1 challenge", "No trackers yet"), its
symbol is `square.grid.2x2` [unverified name], and `FolderQuery` lists only
what `TrackerIntentService.folders()` returns: areas (08
`areas.isAreaFolder`), never a group's descriptor folder (§3.6). Areas are
not indexed in Spotlight and have no `OpenIntent` in v1 (I-91).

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
    static let indexName = "app.ethogram.trackers"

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
- `remove` on delete and archive;
- `remove` with every tracker id of the account on sign-out, before the
  store resets (signed out the service answers no trackers, §3.5, so a
  `reindexAllEntities` would index nothing);
- on every account change (P9.1): `remove` with the account left's ids at
  the hub's `leaving`, then `index` the next account's at its `arrived`
  (§3.5; 02 §3.10, C-129). The named index only ever holds the active
  account's trackers, so a result never opens another account's.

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
| 1 | `LogValueIntent` | `AppIntent` | `tracker: NumberTrackerEntity`, `value: Double`, `unit: IntentUnit?`, `date: Date?` | `ReturnsValue<Double> & ProvidesDialog` | yes | `.main` |
| 2 | `MarkHabitDoneIntent` | `SetValueIntent` (Bool), `UndoableIntent` | `habit: HabitEntity`, `value: Bool = true` | `ProvidesDialog` | yes | `.main` |
| 3 | `RateMoodIntent` | `AppIntent` | `level: MoodLevel`, `tracker: NumberTrackerEntity?` | `ReturnsValue<Int> & ProvidesDialog` | yes | `.main` |
| 4 | `StartTimerIntent` | `LiveActivityIntent` | `tracker: TimeTrackerEntity`, `category: String?` | `ProvidesDialog` | yes | `.main` |
| 5 | `StopTimerIntent` | `LiveActivityIntent` | none | `ReturnsValue<Int> & ProvidesDialog` (seconds) | yes | `.main` |
| 6 | `ToggleTimerIntent` | `SetValueIntent`, `LiveActivityIntent` | `tracker: TimeTrackerEntity?`, `value: Bool` | `IntentResult` | no (Control) | `.main` |
| 7 | `AddNoteIntent` | `AppIntent` | `tracker: ListTrackerEntity`, `text: String`, `title: String?`, `choice: String?` | `ProvidesDialog` | yes | `.main` |
| 8 | `StartCheckinIntent` | `AppIntent`, `TargetContentProvidingIntent` | `checkin: CheckinEntity?` | `IntentResult` | yes | `.main`, foreground |
| 9 | `GetTodayProgressIntent` | `AppIntent` | none | `ReturnsValue<DayProgressEntity> & ProvidesDialog & ShowsSnippetIntent` | yes | any |
| 10 | `GetStreakIntent` | `AppIntent` | `tracker: TrackerEntity` | `ReturnsValue<Int> & ProvidesDialog` | yes | any |
| 11 | `OpenTrackerIntent` | `@AppIntent(schema: .system.open)` `OpenIntent`, `TargetContentProvidingIntent` | `target: TrackerEntity` | `IntentResult` | no (schema + Spotlight) | `.main` |
| 12 | `SearchTrackersIntent` | `@AppIntent(schema: .system.searchInApp)` `ShowInAppSearchResultsIntent` | `criteria: StringSearchCriteria` | `IntentResult` | no (schema) | `.main` |
| 13 | `LogRowIntent` | `AppIntent` | `tracker` (`DatasetTrackerEntity`), `values` in one line, `note`, `date` | `ProvidesDialog` | no (Shortcuts only) | `.main` |
| 14 | `TodaySnippetIntent` | `SnippetIntent` | none | `ShowsSnippetView` | n/a | any |
| 15 | `TrackerFocusFilter` | `SetFocusFilterIntent` | `folder: FolderEntity?` (an area), `quietSocial: Bool` | `IntentResult` | n/a | any |
| 16 | config intents | `WidgetConfigurationIntent`, `ControlConfigurationIntent` | tracker pickers; the Today widget's area | none | n/a | any |
| 17 | `LogWorkoutIntent` | `AppIntent` | `tracker: WorkoutTrackerEntity`, `distance: Double?`, `distanceUnit: IntentUnit?`, `moving: String?`, `elevation: Double?`, `elevationUnit: IntentUnit?`, `date: Date?` | `ProvidesDialog` | no (I-90) | `.main` |

A shared helper for the honest failure lines:

```swift
import AppIntents

enum IntentFailure {
    static func connected(_ name: String) -> AppIntentError {          // [27] init(description:)
        AppIntentError(description: "\(name) fills itself from another app, so it can’t be logged by hand.")
    }
    static func wrongKind(_ name: String, expected: String) -> AppIntentError {
        AppIntentError(description: "\(name) isn't a \(expected) tracker.")
    }
    static let noMoodTracker = AppIntentError(description: "There's no mood tracker yet.")
    static let noClock = AppIntentError(description: "No timer is running.")
    static let signedOut = AppIntentError(description: "Open the app and sign in first.")   // §3.5 "Signed out"
    /// P9.1 (§3.5, I-93): an id of another account on this device. It names no account: it can
    /// speak on the Lock Screen.
    static let otherAccount = AppIntentError(description: "That’s in another account on this device. Switch to it in the app first.")

    // Phase 8 (§3.6). New iOS copy (the web has no intents), each mirroring an MCP refusal; I-88.
    // `units` is 07 `units.unitsForDimension(dimension)` read as 07 `units.unitWords`, joined as the web
    // joins a list ("kilometres, miles, metres or yards": no comma before "or", as spec.js's MEASURE_WORDS;
    // not `.formatted(.list(type: .or))`, whose en_US output has one [unverified]).
    static func notItsUnit(_ name: String, units: [String]) -> AppIntentError {    // MCP `measuredUnit`
        let list = units.count < 2 ? units.joined()
            : units.dropLast().joined(separator: ", ") + " or " + units.last!
        return AppIntentError(description: "\(name) takes \(list).")
    }
    static func noUnits(_ name: String, own: String?) -> AppIntentError {          // MCP `refuseOtherUnit`
        AppIntentError(description: own.map { "\(name) counts \($0) and doesn’t convert units." }
                       ?? "\(name) has no unit and doesn’t convert units.")
    }
    static func privateColumn(_ label: String) -> AppIntentError {                 // 08 PRIVATE_LOCK_WORDS.unavailable
        AppIntentError(description: "\(label) is kept in your private space, which isn’t available here.")
    }
    static func notOn(_ name: String, column: String) -> AppIntentError {          // MCP `log_row`: own fields only
        AppIntentError(description: "\(name) doesn’t keep \(column.lowercased()).")
    }
    static let movingTime = AppIntentError(description: "Moving time needs h:mm:ss, mm:ss or minutes.")  // dataset.js MOVING_ERROR
    static let nothingToLog = AppIntentError(description: "Say a distance or a time to log.")
    static let openApp = AppIntentError(description: "Open the app to log this.")                       // inbox, §3.6
    /// 00 C-85 (C-224): a tracker whose figures stay off glance surfaces; `streak` throws it.
    static func figuresInApp(_ name: String) -> AppIntentError {
        AppIntentError(description: "\(name) shows its figures only in the app.")
    }
}
```

`IntentUnit` (§5) is an `AppEnum` with one case per 07 unit id (`km`,
`mi`, `m`, `yd`, `ft`, `cm`, `mm`, `in`, `kg`, `g`, `lb`, `oz`, `ml`, `L`,
`fl oz`, `°C`, `°F`, `km/h`, `mph`). Each case's `DisplayRepresentation`
is its 07 `units.unitWords` ("kilometres"), with the words 07
`units.recogniseUnit` accepts as `synonyms:` ("km", "kms", "kilometers",
"kilometre"…), so "5 miles" and "5 mi" both resolve. The case's
`rawValue` is the 07 id, so validation and conversion go through 07
only. One enum spans every dimension (an `AppEnum`'s cases are static),
so a mass unit is offered for a distance tracker and refused in
`perform()` with `notItsUnit` (I-87 has the alternative).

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

    @Parameter(title: "Unit", description: "Leave it out to log in the unit the tracker reads in.")
    public var unit: IntentUnit?

    @Parameter(title: "Date", description: "Defaults to today.", kind: .date)
    public var date: Date?

    @Dependency private var backend: TrackerBackend

    public init() {}
    public init(tracker: NumberTrackerEntity, value: Double, unit: IntentUnit? = nil) {
        self.tracker = tracker
        self.value = value
        self.unit = unit
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$value) \(\.$unit) to \(\.$tracker)") { \.$date }
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let tracker = self.tracker
        // §3.6: the service validates `unit` against the tracker (07 `units.isUnitOf` for a measured one,
        // the tracker's own unit for a free-text one) and stores 07 `figures.displayToStoredNumber`.
        let logged = try await backend.service.logNumber(
            trackerID: tracker.id, value: value, unit: unit?.rawValue, day: date ?? .now)
        return .result(value: logged.value, dialog: "Logged \(logged.text) to \(tracker.name).")
    }
}
```

Vectors (`v1.mjs`, Node 22, `TZ=Europe/London`, over the web's
`figures.js` and `units.js` at `ddecb23`; Run is an amount measuring
distance, so its record holds metres at scale 3; the reader is the owner):

| Reader's system | Said | Stored | `LoggedNumber.text` |
|---|---|---|---|
| metric | `5` (no unit: km) | 5000000 | `5 km` |
| imperial | `5` (no unit: mi) | 8046720 | `5 mi` |
| imperial | `5 km` | 5000000 | `5 km` |
| either | `3 mi` | 4828032 | `3 mi` |
| imperial, owner pinned km | `5` (no unit: km, the owner's pin) | 5000000 | `5 km` |
| either, Weight (mass) | `150 lb` | 680389 (grams at scale 1) | `150 lb` |
| either, a temperature | `98.6 °F` | 3700 (°C at scale 2) | `98.6 °F` |
| either, Water (`glasses`, free text) | `2` | 2 | `2 glasses` (the old path) |
| either, Run | `5 ft` | nothing written | `Run takes kilometres, miles, metres or yards.` |
| either, Water | `2 L` | nothing written | `Water counts glasses and doesn’t convert units.` |
| either, a free-text amount counting `litres` | `2 L` (said "2 litres") | 2 | `2 litres` (07 `units.recogniseUnit("litres")` is `L`, §3.6) |
| imperial, Run with `entry.max` 50000000 (50 km a day) | `60` (no unit: mi) | 96560640 refused, nothing written | `Over the daily cap of 31.07 mi` (the store's guardrail refusal, §3.6) |

(The last two rows were added by the verification below, from
`spec21-23-verify/js/c.mjs` and `e.mjs` on the same `ddecb23` tree.)

The `text` of a measured figure is 07 `figures.measuredFigureStored(t,
stored, unit: said ?? reader's, trim: true)`; a free-text one keeps the
existing `"\(amount) \(unit)"` (amount at `.fractionLength(0...2)`).
`ReturnsValue<Double>` returns the figure as given (5 for "5 km"), never
the stored integer or metres, so a Shortcut chaining it reads what was said.

- The service throws for connected trackers (it knows from the snapshot), so
  there's one rule in one place. The queries already leave connected
  trackers out (§6.3), so `IntentFailure.connected` is reached only by a
  stale id: a tracker connected after a Shortcut or a widget resolved it,
  such as an amount connected in settings to Bookhive's books.
- `@Parameter(title:description:kind:)` maps onto the documented
  `init(title:description:default:kind:requestValueDialog:inputConnectionBehavior:)`
  [18], whose DocC declaration gives every argument after `title` a default
  (`description: = nil`, `default: = nil`, `kind: = .dateTime`,
  `requestValueDialog: = nil`, `inputConnectionBehavior: = .default`), so the
  short form compiles. Argument **order** still matters: labels must follow
  the declaration order.
- `Double` plus `IntentUnit?`, not `Measurement`: one intent serves
  seven dimensions and free-text units, while a `Measurement` parameter
  fixes its unit class at compile time (`IntentParameter`'s Measurement
  initializers [18] each take one `Value.ValueType`, such as
  `Measurement<UnitLength>`), and a Foundation conversion would store a
  different integer (§3.6). The value is read in the unit said, else in
  the reader's unit (the web's log sheet types in `figureUnit` with no
  picker); the MCP's `log` instead REQUIRES a unit on a measured tracker
  (I-87).
- "How much?" names no unit (a `requestValueDialog` is a static literal);
  the dialog names the unit the figure was read in, so a wrong guess is
  heard at once.

**Donate in-app logs** so Siri learns the routine:

```swift
// In the app's log action (main actor), after the optimistic write:
let intent = LogValueIntent(tracker: NumberTrackerEntity(snapshot: snapshot), value: value)
Task { _ = try? await intent.donate() }              // AppIntent.donate() async throws [16] (a sync overload also exists)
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
    /// `displayName` makes the summary read "Mark Water as done", not "… as true".
    @Parameter(title: "Done", default: true, displayName: .init(true: "done", false: "not done"))
    public var value: Bool

    @Dependency private var backend: TrackerBackend

    public init() {}
    public init(habit: HabitEntity, value: Bool = true) { self.habit = habit; self.value = value }

    public static var parameterSummary: some ParameterSummary {
        Summary("Mark \(\.$habit) as \(\.$value)")
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let habit = self.habit, done = value, service = backend.service
        // UndoableIntent [26]: undone, the day is put back as it was (its note, its figure), never toggled.
        if let before = try await service.setDone(trackerID: habit.id, done: done, day: .now) {
            await Self.offerUndo(of: before, backend, to: undoManager)
        }
        return .result(dialog: done ? "\(habit.name) is done for today." : "\(habit.name) is cleared for today.")
    }
}
```

`undoManager` is declared `@MainActor var undoManager: UndoManager? { get }`
[26], hence the `await` (as in Apple's WWDC25-275 sample). `UndoManager` is a
`@MainActor`, `Sendable` class, and `registerUndo(withTarget:handler:)` takes
`TargetType: AnyObject` (a final class, so `TrackerBackend` qualifies) with an
`@escaping @MainActor (TargetType) -> Void` handler. The handler captures only
Sendable values (`TrackerBackend`, `HabitEntity`, `Bool`). This shape compiles
under Swift 6.4.1 against a mock with those declarations.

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
        _ = try await backend.service.logNumber(trackerID: target.id, value: Double(rating), unit: nil, day: .now)
        return .result(value: rating, dialog: "Mood \(rating) of \(range.upperBound).")
    }
}
```

### 7.4 Start / stop the timer (time substrate) with a Live Activity

The running clock is the PDS singleton `app.ethogram.timer/self`. There is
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
        await TimerActivityController.shared.show(change.started, accountDID: change.accountDID)   // @MainActor hop
        await SharedClockMirror.write(change.started)                    // App Group + reload control
        if let prev = change.stoppedPrevious {
            // A spoken duration, not "at 1:02", which reads as a clock time (and .hourMinute
            // rounds 42 s to "0:01").
            let spoken = Duration.seconds(prev.seconds)
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2))
            return .result(dialog: "Stopped \(prev.trackerName) after \(spoken). \(tracker.name) is running.")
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
        // "20 seconds", "1 hour, 2 minutes". With [.hours, .minutes] alone a 20 s session reads "0 minutes".
        let spoken = Duration.seconds(session.seconds)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2))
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
        if value {
            // No tracker: an unconfigured control, or one set up under another account (§3.5, P9.1).
            // Turning it on starts nothing, and never stops the active account's clock.
            guard let tracker else { return .result() }
            let change = try await backend.service.startClock(trackerID: tracker.id, category: nil)
            await TimerActivityController.shared.show(change.started, accountDID: change.accountDID)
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

`isDiscoverable` [17]: Apple's own sample ("Testing your App Intents code") uses
`static let isDiscoverable = false`.

### 7.5 Add a journal note (list substrate)

```swift
public struct AddNoteIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add a Note"
    public static let description = IntentDescription(
        "Adds an entry to a list tracker. Nothing is overwritten; a day can hold many entries. Entries are public records on your PDS unless the tracker lives in a space.")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which list?")
    public var tracker: ListTrackerEntity

    // Labels in declaration order: `inputOptions:` comes BEFORE `requestValueDialog:`.
    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(multiline: true),
               requestValueDialog: "What should it say?")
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

- `String.IntentInputOptions(multiline:)` [16] compiles: the full init is
  `init(keyboardType: = .asciiCapable, capitalizationType: = .sentences,
  multiline: = false, autocorrect: = true, smartQuotes: = true, smartDashes: = true)`.
  Note the `.asciiCapable` keyboard default when testing non-Latin input.
- The `text`-with-`inputOptions` initializer is
  `init(title:description:default:inputOptions:requestValueDialog:inputConnectionBehavior:)`
  [16]; every argument after `title` has a default, but Swift requires them in
  this order, so the original `requestValueDialog:, inputOptions:` order was a
  compile error.
- `choice` uses
  `init(title:description:inputOptions:requestValueDialog:inputConnectionBehavior:optionsProvider:)`
  [16] (`where OptionsProvider.DefaultValue.ValueType == String`).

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
public struct StartCheckinIntent: AppIntent, TargetContentProvidingIntent {
    public static let title: LocalizedStringResource = "Start Check-in"
    public static let description = IntentDescription("Opens a check-in and walks through its trackers one card at a time.")
    public static let supportedModes: IntentModes = .foreground(.immediate)    // [26]
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Check-in", description: "Defaults to the one that's due.")
    public var checkin: CheckinEntity?

    public init() {}
    public init(checkin: CheckinEntity?) { self.checkin = checkin }

    public func perform() async throws -> some IntentResult {
        // Navigation happens in .onAppIntentExecution (below), which runs just before foregrounding.
        .result()
    }
}
```

In the app's root view:

```swift
RootView()
    .onAppIntentExecution(StartCheckinIntent.self) { intent in      // [26]
        router.startCheckin(id: intent.checkin?.id)                  // nil → checkin.js "due" logic
    }
    .onAppIntentExecution(OpenTrackerIntent.self) { intent in
        router.open(trackerURI: intent.target.id)
    }
```

**As built (2026-12-24)** the intents that open a page do it in `perform()`,
through `TrackerNavigator`, and are not `TargetContentProvidingIntent`s: under App
Intents Testing with the app in front `onAppIntentExecution` was never called
and no page opened. The two blocks above are what the documentation says.

Apple: "The system runs your action closure shortly before foregrounding the
app. Therefore, you can only read the parameter values from the intent." The
`onAppIntentExecution(_:perform:)` [26] docs add that the closure runs "before
the system calls the app intent's `perform()` method". For multiple scenes,
`TargetContentProvidingIntent.contentIdentifier` [26] defaults to "the name of
the app intent type". Route it with `.handlesExternalEvents(matching:)` on the
`Scene` or `.handlesExternalEvents(preferring:allowing:)` on a view.

Check-in reminder notifications get entity annotations [27], so "start this
one" works from the notification:

```swift
let content = UNMutableNotificationContent()
content.title = checkin.name
content.filterCriteria = "checkin"                                     // Focus filter, §12
content.appEntityIdentifiers = [EntityIdentifier(for: CheckinEntity.self, identifier: checkin.id)]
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
parameter list can't express, so they are named in one line:
`LogRowIntent(tracker: DatasetTrackerEntity, values: String, note: String?,
date: Date?)`, "Log a Form", where `values` is `"Reps=10, Weight=60 kg"` read
against the tracker's fields (the MCP `log_row` contract). It has no App
Shortcut. A richer form would use a `@UnionValue` per field type [unverified
usability].

**Built (2027-01-01)**, in the package, with TrackerKit's tests
(`IntentRowTests`, `IntentLoggingTests`) run on Linux; the intent, its entity
and its query are only parsed. `IntentLogging.resolveRow` reads the line: a
column by its name or its key, with a comma, a semicolon or a new line between
them, a comma inside a figure or a note left alone. Anything it can't read is
refused whole, before any write, in words that name the form's own columns
(`IntentLogRefusal.noColumn`, `.unreadRow`, `.unfilled`, …). It answers what
was logged: "Logged the set to Lifts: Squat · 8 · 82.5 kg." A workout is a form,
so it is taken here as well as by `LogWorkoutIntent`. The facade's `logRow` is
the app's own alone, as `logWorkout` is: only the store may split a row between
its entry and its private part.

Since P8.1 and P8.3 (the MCP's `log_row` did the same at `ddecb23`):

- A measured number column takes a unit after its figure (`"weight=60
  kg"`), read by 07 `units.recogniseUnit(word, column's dimension)`, and
  is stored through 07 `figures.displayToStoredNumber(t, value, field:,
  unit:)`; with no unit it is read in the reader's unit for that column
  (07 `figures.figureUnit(t, field:)`). A unit on a free-text column other
  than its own is refused (`IntentFailure.noUnits`).
- A workout's `moving` takes 09 `workout.parseMoving`'s forms
  (`"moving=52:10"`), stored in whole seconds.
- A private column (08 `fieldPrivacy.privateFieldKeys`) is written through
  the store's split into the row's part when the personal space can take
  it; where it can't (08 `fieldPrivacy.privateInputLocks`), the whole
  request is refused before any write with `IntentFailure.privateColumn`
  (I-89), as the MCP refuses it. A dataset in a space has no private
  column (every column is the space's), so nothing locks there.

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
- From the iOS 27 release notes: Fixed: "Siri might run the incorrect
  `OpenIntent` or `system.open` intent when multiple intents targeting
  different entity types are available". Keep **one** open intent per entity
  type.
- From "Making app entities available in Spotlight" (not the release notes):
  "When a search query yields more than ten results, Spotlight can use this
  intent [`ShowInAppSearchResultsIntent`] to launch your app and display the
  results".
- `.system.search` is deprecated in 27 ("Use .system.searchInApp instead").
  Both `.system.open` and `.system.searchInApp` list Siri and Shortcuts as the
  supported experiences.
- Annotating `perform()` `@MainActor` here is fine. It's a nonisolated
  requirement and an isolated witness of an `async` requirement is allowed
  (the hop is automatic). This compiles without diagnostics in Swift 6.4.1
  against a mock `AppIntent` (Sendable protocol, nonisolated
  `perform() async throws`); the real SDK is [unverified].

### 7.11 Test-only seed intent

**Not written.** UI tests launch with `-fixture`, which every other suite uses
(README "How to build, test and shoot it").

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

### 7.12 Log a workout (a form's workout mode, P8.5)

A workout is a FORM (`app.ethogram.dataset`, `entryMode: 'workout'`,
a `sport`), and its rows are form rows (no `value`). The web logs one from
the log sheet (09's `WorkoutBody`: the day, Distance, Moving time, the
other columns), and the MCP's `log_row` takes `moving` in whole seconds
and `distance` and `elevation` with a unit. The intent takes the two
figures a person says (and elevation), in the words of the tracker's
sport.

```swift
import AppIntents
import TrackerKit

public struct LogWorkoutIntent: AppIntent {
    public static let title: LocalizedStringResource = "Log a Workout"
    public static let description = IntentDescription(
        "Logs a run, ride, swim, walk, hike or row with its distance and moving time. Entries are public records on your PDS unless the tracker lives in a space.",
        categoryName: "Logging"
    )
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }   // never the inbox (§3.6)

    @Parameter(title: "Workout", requestValueDialog: "Which workout?")
    public var tracker: WorkoutTrackerEntity
    @Parameter(title: "Distance") public var distance: Double?
    @Parameter(title: "Distance unit") public var distanceUnit: IntentUnit?
    @Parameter(title: "Moving time", description: "Like 52:10, 1:02:05 or 52 min.") public var moving: String?
    @Parameter(title: "Elevation gain") public var elevation: Double?
    @Parameter(title: "Elevation unit") public var elevationUnit: IntentUnit?
    @Parameter(title: "Date", description: "Defaults to today.", kind: .date) public var date: Date?

    @Dependency private var backend: TrackerBackend
    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$distance) \(\.$distanceUnit) in \(\.$moving) to \(\.$tracker)") {
            \.$elevation; \.$elevationUnit; \.$date
        }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        guard distance != nil || moving != nil || elevation != nil else { throw IntentFailure.nothingToLog }
        let row = try await backend.service.logWorkout(
            trackerID: tracker.id, distance: distance, distanceUnit: distanceUnit?.rawValue,
            moving: moving, elevation: elevation, elevationUnit: elevationUnit?.rawValue, day: date ?? .now)
        return .result(dialog: "Logged the \(row.noun) to \(row.trackerName): \(row.line).")
    }
}
```

What the service does, in order, before any write:

1. The tracker must still be a workout, not archived (else
   `IntentFailure.wrongKind(name, expected: "workout")`).
2. `distance` is read in `distanceUnit` when given, else in the reader's
   unit for the column (07 `figures.figureUnit(t, field: "distance")`:
   km or mi, a swim's and a row's m or yd, 07
   `units.SPORT_DISTANCE_UNITS`), validated by 07 `units.isUnitOf(unit,
   "distance")` (else `notItsUnit`), and stored by 07
   `figures.displayToStoredNumber(t, value, field: "distance", unit:)`.
   `elevation` the same on its column (m or ft).
3. `moving` is parsed by 09 `workout.parseMoving` (minutes, m:ss,
   h:mm:ss, or words such as `52 min`, `1 hour 5 minutes`), stored as
   whole seconds; text it can't read throws `IntentFailure.movingTime`
   (the web's `MOVING_ERROR`).
4. A figure for a column the tracker doesn't have on is refused
   (`notOn`): only the columns the tracker keeps are written, as the
   import writes only them (09 `workout.importFields`).
5. A column whose input is locked (08 `fieldPrivacy.privateInputLocks`,
   no personal space here) is refused with `privateColumn(label)`
   (I-89).
6. The row goes through the store's `addRow` (08 `fieldPrivacy.splitRow`
   places private values in its part), with no `startedAt`/`endedAt`
   (a manual log carries neither), no route (§3.6) and no `auto`.

`LoggedRow.noun` is the sport's (09 `workout.getSport(sport).noun`, `run`;
`WORKOUT_FALLBACK.noun`, `workout`) and `line` is 09 `workout.rowFigure(t,
row)` over the row as written, in the reader's units. Vectors (`v2.mjs`,
Node 22, `TZ=Europe/London`, the web's `workout.js` and `figures.js` at
`ddecb23`; the trackers are the `workout-run`, `workout-swim` and
`workout-ride` columns, the reader the owner):

| Reader | Said | Stored | Dialog |
|---|---|---|---|
| metric | Running, `10.2`, `52:10` | distance 10200000, moving 3130 | `Logged the run to Running: 10.2 km · 52:10 · 5:07 /km.` |
| imperial | Running, `10.2` (mi), `52:10` | distance 16415309 | `Logged the run to Running: 10.2 mi · 52:10 · 5:07 /mi.` |
| imperial | Running, `10.2 km`, `52:10` | distance 10200000 | `Logged the run to Running: 6.34 mi · 52:10 · 8:14 /mi.` |
| metric | Swimming, `1500`, `28` (minutes) | distance 1500000, moving 1680 | `Logged the swim to Swimming: 1,500 m · 28:00 · 1:52 /100 m.` |
| imperial | Cycling, `24.3 km`, `1:00:00` | distance 24300000, moving 3600 | `Logged the ride to Cycling: 15.1 mi · 1:00:00 · 15.1 mph.` |
| either | Running, moving `52 minutes and 10 seconds` | nothing written | `Moving time needs h:mm:ss, mm:ss or minutes.` |

(The second row's line is worked from `rowFigure` on the stored row: 10.2
mi in 52:10 is 5:07 a mile. `parseMoving` vectors: `52` → 3120, `52.5` →
3150, `52:10` → 3130, `1:02:05` → 3725, `1h 05m` → 3900, `52 minutes` →
3120, `1 hour 5 minutes` → 3900, `45s` → 45, `61:00` → 3660, `0`,
`100:00:00` and `abc` → nil.)

- **Donation:** after an in-app workout log, donate `LogWorkoutIntent`
  with the tracker only, never its figures (a private column's value
  never enters a donation, §9).
- **No App Shortcut in v1** (I-90); the action is in Shortcuts and
  Siri can run it from a person's own shortcut.
- The row is an ordinary hand-logged row, as one from the log sheet:
  whatever the check-in does with such a row (11) it does with this one.
  The intent adds no rule of its own (only an `auto` import answers a
  card when the check-in opens, D-19, and an intent's row is never
  `auto`).

---

## 8. App Shortcuts and Siri phrases

These are the rules for every phrase, from WWDC25-244, the HIG and the docs:

- **Each phrase must include `\(.applicationName)`.**
- A phrase can include **at most one parameter** (HIG: "An App Shortcut can
  include a single optional value, or parameter"), which must be an
  `AppEntity` or `AppEnum`. One App Shortcut is generated per enum case and per
  `suggestedEntities()` result.
- An app can have **up to 10 App Shortcuts** (HIG: "Each app can include up to
  10 App Shortcuts"). The "usually between two and five intents" best-practice
  wording is [unverified]; it isn't in the current HIG page.
- `shortTitle` and `systemImageName` are required (the optional overload is
  deprecated).
- Use one provider per app, in the app target.
- Call `updateAppShortcutParameters()` when the parameter values change.
- Phrases should be brief and natural, with variants.

```swift
// App target
import AppIntents
import TrackerIntents

// `nonisolated` is inferred anyway (AppShortcutsProvider inherits Sendable, §4.3); kept explicit.
nonisolated struct TrackerShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .grayBrown }

    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartCheckinIntent(),
            phrases: [
                "Check in with \(.applicationName)",
                "Start my check-in in \(.applicationName)",
                "Start my \(\.$checkin) check-in in \(.applicationName)",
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
        // 9 of 10. Keep the 10th free (e.g. a later "Log a Session" for past time). It is contested:
        // 13 proposes three more (rank, friends, notifications) and a workout could take it
        // ("Log a run in …"); 21 picks (C-67), and LogWorkoutIntent ships without one (I-90).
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
  `static var negativePhrases: NegativeAppShortcutPhrases { get }` [17] can list
  phrases that "will completely bypass your app". The DocC initializer is
  `NegativeAppShortcutPhrases(phrases: [NegativeAppShortcutPhrase])`, and
  `NegativeAppShortcutPhrase` is `ExpressibleByStringInterpolation`:

  ```swift
  static var negativePhrases: NegativeAppShortcutPhrases {
      NegativeAppShortcutPhrases(phrases: ["Start a timer", "Stop the timer"])
  }
  ```

  [unverified: whether a negative phrase needs `\(.applicationName)`; the docs
  don't say].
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

An `NSUserActivity` is offered to the owner's other devices by default, so the
app opens the page a handed-off one names (Handoff; not tried on two devices).

Annotate what's visible. These are the iOS 18.4 modifiers; WWDC26 calls them
the "View Annotations API":

```swift
// Tracker solo (one primary entity on screen): NSUserActivity with the entity id.
TrackerSoloScreen(tracker: tracker)
    .userActivity("app.ethogram.activity.viewTracker", element: tracker) { tracker, activity in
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
- Only the signed-in account's own trackers carry an entity: a
  `TrackerEntity` id resolves only through this account's store. Someone
  else's tracker, and the read-only public pages a signed-out visitor
  reaches by a link (D-22: a profile, a tracker and its history, a
  challenge, a check-in; 11's `\.isSignedOut`), carry none.
- Apple: "Don't attach unrelated app entities to your interface".

Donations (`AppIntent.donate()` / `IntentDonationManager.shared.donate(intent:result:)`):

- Donate on every in-app log, mark, timer start/stop and note. Do **not**
  donate the note text: Apple's guidance is to fill parameters that predict the
  next action and omit content.
- Never donate a form row's values or a workout's figures (§7.12 donates the
  tracker only): a private column's value lives in the personal space, and a
  donation is kept by the system outside the app's control. A
  `LogValueIntent` donation carries the value as typed and its `unit` (a
  number amount has no private part).
- `PredictableIntent` [16] (`predictionConfiguration`) can tailor suggestion
  text, e.g. "Log Water (usual: 2 L)". Phase 2.
- `IntentDonationManager.shared.deleteDonations(matching:)` on sign-out and
  on every account change (P9.1, §3.5): a donation names the account
  left's trackers, and a suggestion would offer them to the next.

---

## 10. Widgets and Controls that run intents

### 10.1 Interactive "Today" widget

The widget reads the App Group snapshot and its buttons run
`MarkHabitDoneIntent`. As built a yes or no is a `Toggle(isOn:intent:)`, which the
system flips as it is pressed; trackers that can't be ticked are shown too, and
open their page. "When the button or toggle's intent completes", WidgetKit
reloads the timeline.

```swift
import WidgetKit
import SwiftUI
import AppIntents
import TrackerIntents

struct TodayHabitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.ethogram.widget.today", provider: TodayProvider()) { entry in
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

`TodayProvider` is a `TimelineProvider` reading `SharedContainer`. Declare it
(and its entry type) `nonisolated struct`, for the same reason as the control
provider in §10.2 (§4.3). The app calls
`WidgetCenter.shared.reloadTimelines(ofKind:)` after `load()` and after any
log. A configurable variant uses `AppIntentConfiguration` with a
`WidgetConfigurationIntent` (`@Parameter(title: "Area") var folder:
FolderEntity?`, an area since P8.4, nil for every tracker): the provider
keeps the habits whose URI is in that area's `FolderSnapshot.memberIDs`
(08 `areas.areaMembers`' joined order, its personal-space members
included, §3.6), in that order. Every widget shows the active account
(§3.5, P9.1): an area configured under another account isn't in the
snapshot's folders, so it reads as nil, every habit, never an empty
widget, and the writer reloads every timeline on an account change. WWDC26
"WidgetKit foundations" covers App-Intent customization and dynamic styling:

- `.widgetAccentedRenderingMode(_:)` [18] is an **`Image`** modifier
  (`Image.widgetAccentedRenderingMode(_ renderingMode: WidgetAccentedRenderingMode?)`),
  not a general `View` modifier. It keeps an image full-colour in the accented
  rendering mode (`.fullColor`). It can't be applied to a `Circle`/`Rectangle`
  swatch, so draw the label swatch as an `Image` or accept the system tint;
- `WidgetFamily.systemExtraLargePortrait` is new on iOS 27 [27] ("An
  extra-large widget that uses a portrait orientation").

A **launcher** button can use
`Button(intent: RunSystemShortcutIntent(shortcut: entry.configuration.shortcut))`
with a `@Parameter var shortcut: SystemShortcut` [27, iOS only] in the
configuration intent. That lets people put any App Shortcut (e.g. "Check In")
on the widget. Apple: "Only use `RunSystemShortcutIntent` to initialize a
`Button` … and place the button in a widget". Optional.

### 10.2 Controls (Control Center, Lock Screen, Action button)

```swift
import WidgetKit
import SwiftUI
import AppIntents
import TrackerIntents

/// Which time tracker the control drives. ControlConfigurationIntent inherits Sendable, so this type
/// is inferred nonisolated even in the MainActor-default widget target (§4.3); the explicit
/// `nonisolated` is harmless. Better still, put it in the TrackerIntents package with the other intents.
nonisolated struct SelectTimerControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Timer"
    @Parameter(title: "Tracker") var tracker: TimeTrackerEntity?   // optional: previews before configuration
    init() {}
}

/// `nonisolated` here IS needed: a plain `Sendable` struct in a MainActor-default target keeps a
/// MainActor-isolated memberwise init, which the nonisolated provider below couldn't call.
nonisolated struct TimerControlState: Sendable {
    var tracker: TimeTrackerEntity?
    var isRunning: Bool
}

/// AppIntentControlValueProvider does not inherit Sendable, so without `nonisolated` this would get a
/// MainActor-isolated conformance ("cannot be used in nonisolated context" from generic code).
nonisolated struct TimerControlProvider: AppIntentControlValueProvider {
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
    static let kind = "app.ethogram.control.timer"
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
  `ControlCenter.shared.reloadControls(ofKind:)` [18] with the kind string.
  `TimerControl` lives in the widget extension, so the app can't reference
  `TimerControl.kind`. Keep the kind strings as constants in `TrackerIntents`
  (as `SharedClockMirror.write` does), and have `TimerControl.kind` read the
  same constant.
- **Provider protocol:** `currentValue(configuration:) async throws -> Value` and
  `previewValue(configuration:) -> Value` (synchronous), per the WidgetKit
  DocC. `AppIntentControlConfiguration(kind:provider:content:)` [18].
- **Isolation:** `ControlWidget`, `ControlWidgetToggle`, `ControlWidgetButton`,
  `StaticControlConfiguration` and `AppIntentControlConfiguration` are
  `@MainActor @preconcurrency` [18]. Write them as ordinary SwiftUI-style
  values; don't call them off-main.
- **Required `init(isOn:action:label:valueLabel:)`:**
  `where Action: SetValueIntent, Action.ValueType == Bool`. That's why
  `ToggleTimerIntent` is a `SetValueIntent`.


### 10.3 Figures on glance surfaces (P8.1 to P8.5)

The widgets, controls, snippets and Spotlight never convert a figure. A
figure a glance surface prints is worked out by the app when it writes the
widget snapshot or builds an entity, through 07's figures in the
account's units (`preferences.units`, else the device's region, 07
`units.resolveSystem`) with the owner's pin read as the owner's (the
reader of every glance surface is the account's owner):

- `TrackerSnapshot.unit` is 07 `figures.figureUnit` (§3.5), so an entity's
  subtitle reads "km" or "mi", never the record's "m".
- The next check-in's line (11 `NextCheckin.summary`) and a measured
  goal's label (the web's `goals.js` reads it through 07
  `figures.measuredFigure`: "14.10 / 20 km") arrive as text.
- A workout's day reads as its summed distance ("10.2 km", the web's
  `homeModel` `dayWords`, 05) and its week as "27.5 km this week" (the
  web's `trackerPage.js#workoutRowWords`); while its private distance's part isn't
  read yet it says "Done" rather than a figure (`dayWords` with 08
  `fieldPrivacy.privatePartsHold`): a part not read is never read as none
  (architecture rule 9).
- A change of the Units row or a pin rewrites the snapshot (the writer's
  debounce, 00 C-16) and reloads the timelines, as any store change does.
- No metric (D-26, P8.2) reaches a glance surface in v1: the web's Home,
  check-ins and challenges read only a tracker's main goal (I-92).
- Every glance surface and every intent reads the store's
  `glanceEntriesByTracker` (00 C-85, §3.17), never
  `effectiveEntriesByTracker`: it drops the overlay entries of a sensitive
  or device-held Apple Health link, and a workout row's Health `hr` and
  `hrMax` cells and overlay routes (25 C-231), so they never reach a
  widget, the Lock Screen or Siri. An intent's dialog for such a tracker
  is C-85's `{name} shows its figures only in the app.`: the facade's
  `streak` throws `IntentFailure.figuresInApp` for a tracker whose
  `figuresInApp` is true, so `GetStreakIntent` and `currentStreak` give no
  figure. `GetTodayProgressIntent` and its snippet count it by its glance
  entries, as the Today widget does, and name it without a figure; the
  logging intents speak only what was said (C-224).

"Done today" (`doneToday`, `DayProgressSnapshot`) is unchanged by Phase 8:
a form or a workout is done on a day it has a row, whatever its columns'
visibility, since the public `…entry` exists either way.

### 10.4 A tracker's own widget (2026-12-31; 00 C-309)

One tracker, chosen when the widget is set up: `TrackerWidget`, kind
`app.ethogram.widget.tracker`, an `AppIntentConfiguration` over
`TrackerWidgetConfigIntent` (`TrackerIntents/Intents/TrackerWidgetConfigIntent.swift`):

| Parameter | Type | What it does |
|---|---|---|
| Tracker | `TrackerEntity?` | the tracker shown; with none, the account's first |
| When Tapped | `WidgetTapChoice`, `Log it` (the default) or `Open its page` | where a press on the widget leads |

Families: small and medium on the Home Screen, and the Lock Screen's three
(circular, rectangular, inline).

**What it says is the head of the tracker's page**, 12's
`TrackerPage.heroModel`, carried as a `GlanceFigure` (`label`, `value`,
`unit`, `note`, and the goal's bar as `progress` with its plan's `mark`, each
0 to 1). Nothing is worked out for the widget alone, so it and the page never
disagree. The sample account's, from the web's `trackerPage.js#heroModel` on
Sunday 18 October 2026, 20:20 in London:

| Tracker | Label | Figure | Note | Bar |
|---|---|---|---|---|
| Run | This week | 14.1 of 20 km | 5.9 km to go this week. | 14.1 of 20 |
| Water | Today | 5 of 8 glasses | 3 glasses to go today. | 5 of 8 |
| Strength | This week | 2 of 3 sessions | 1 session to go this week. | 2 of 3 |
| Meditate | Streak | 13 days | Done today. | |
| Reading | This week | 4h 31m | 1h 06m today. | |
| Weight | Latest | 71.4 kg | −0.6 kg this month. | |
| Garden log | This week | 2 notes | Last note Thursday. | |
| Mood | This week | 3.3 average | Not rated today. | |
| Kitchen reno | Steps | 5 of 9 | Next: Splashback, due 27 Oct. | 5 of 9 |

**A figure for today is another one tomorrow**, and the app may not be opened
for days. So the snapshot carries, per tracker, its figure from now on while
nothing more is logged (`WidgetSnapshot.figures`, a list of
`GlanceFigureMoment { from, figure }`): the head read now, then at the start
of each of the next seven days, of next month and of next year
(`GlanceFigure.turns`), keeping only those that differ from the one before.
On Monday the sample's Run says "0.0 of 20 km", "20.0 km to go this week.";
Water "0 of 8 glasses", "8 glasses to go today."; Meditate "13 days", "Not
done yet today." and on Tuesday "0 days"; Weight on 1 November "Logged 18
Oct."; Mood on Monday no figure and "Nothing rated this week." The timeline
(`GlanceTimeline.tracker`) has an entry at each of those turns and at the
next midnight. Past the last moment a widget says what it last knew. The
day's first moment starts at the day's start, not at `now`, so two snapshots
of one day are equal and the writer skips the second (00 C-16). A figure is
memoized per tracker by its record, entries, device entry, parts, viewer,
locale and day (`GlanceMemory.figures`), so a log reads again only the
tracker it was for; a project's is read afresh, since it follows the
trackers its steps link. A running clock isn't counted until it is stopped:
the Live Activity shows it (§11).

**The last seven days.** The snapshot also says, per tracker, which of the
seven days up to its own day have something logged
(`WidgetSnapshot.loggedDays`, day keys, oldest first): an entry of any kind
that day, and for a yes or no a yes, which is what `doneToday` says of
today. A project has none, having no entries. `WidgetSnapshot.week(of:at:cal:)`
turns them into the week ending on the day a timeline entry is for
(`GlanceDay { letter, isLogged }`, today last, the letter the weekday's
first), so tomorrow's entry has dropped the oldest day and ends on a day with
nothing in it. The sample account's on that Sunday, Monday to Sunday, from
the fixture's entries: Water and Meditate all seven; Stretch Tuesday to
Saturday; Mood Monday to Saturday; Run Thursday and Saturday; Reading
Monday, Wednesday, Thursday, Saturday and Sunday; Garden log Tuesday and
Thursday; Strength Monday and Thursday.

**No figure** for a tracker whose `figuresInApp` is true (C-85): nothing of
it is in `figures` or `loggedDays`, and its widget says "Its figures show in
the app." A file written before there were figures has no `figures` key and
still reads; a tracker with none says "Open the app to bring it up to date."
One written before there were weeks has no `loggedDays`, and its widgets
draw none.

**The Home Screen** (`TrackerGlance/TrackerGlanceView.swift`). The widget is
on the tracker's tint (its container background), so the emoji stands on a
chip of the page's surface (`GlanceChip`, as someone else's tracker's tile
has it, 10 §9.9). The top row is the chip, the name and the widget's one
button; a name too long for that row has the line under it to itself. Under
them, at the bottom, the head: the label, the figure with its unit, the bar
and the note. The bar is `GlanceBar`: the label's soft track, its mark
colour filled to `progress`, and a notch at `mark`. In a tinted or clear
Home Screen every colour is the system's (`widgetRenderingMode`): inks are
`.primary` and `.secondary`, fills `.quaternary`.

**What gives way** is chosen in one place, the whole widget at once
(`TrackerGlanceFace.fits`, one `ViewThatFits` over whole layouts, the first
that fits whole): with the header and the words each choosing for itself,
both took their roomy form at the largest text and a small widget overflowed
(`WidgetGlanceTests.aTrackersWidgetIsNeverCut` found it). In order: all of
it; without the label, since "5.9 km to go this week" says which week;
the label and no note; neither; no bar; and only then the name on the
button's row, cut to fit, with the bar and then without. A note beside a
figure is drawn whole, on as many lines as it needs, or not at all. Where
there is no figure the note is all the widget says ("Nothing rated this
week.", "Its figures show in the app."), so it is cut to two lines and then
to one before the name is.

A medium widget has the week beside the words (`GlanceWeek`), at the bottom
right: seven rounds over their letters, one logged filled in the label's
mark colour and one not a ring in its soft, since status is never a colour
alone; today's letter is the heavy one. It is the medium widget's only: a
small one has no room, and at text sizes above `xxLarge` it gives its room
to the words (`WidgetGlanceTests.theWeekIsAMediumWidgets`).

**A tap.** The button at the top right is the board tile's (12 §1.3,
`TileActionStyle`), round, 32 points in a 44 point target. A yes or no has
its tick, a `Toggle(isOn:intent:)` over `MarkHabitDoneIntent` as on the
Today widget (§10.1): the page's surface with the tick in the label's ink,
and once done the label's solid; named "Mark {name} done", or "Done today"
once it is. Anything else logged by hand has a plus, a `Button(intent:)`
over `OpenLogSheetIntent`, named "Log {name}", in both sizes and whatever
the setup. `OpenLogSheetIntent` (`TrackerIntents/Intents/`) is a foreground
intent that isn't offered in Shortcuts (`isDiscoverable = false`): it asks
the app's `TrackerNavigator` for the tracker's `…/log`, which opens its page
with the log sheet up. A button, not a `Link`, because a small widget is one
link and takes buttons. The rest of the widget is its `widgetURL`: the log
sheet (`TrackerSnapshot.logPath`), or the tracker's page when the widget is
set up to Open its page. A project, a connected tracker and an archived one
have no log sheet (`TrackerSnapshot.takesLog`): no button, and they open
their page.

**The Lock Screen.** Inline: "{name} · {figure}", then the figure alone, then
the name, whichever fits, after a tick, a ring or a bars symbol. Circular: a
capacity gauge with the figure in it where the head has a bar; else a tick
for a yes or no, or the emoji as a shape over the figure. Rectangular: the
name, the figure, then the bar or the note.

**Nothing to show** (`GlanceTimeline.tracker`), each opening the page that
mends it: "Open the app and sign in first." and "Your trackers haven’t loaded
yet." as every widget (Home); "No trackers yet." (New tracker); and for a
tracker that is archived, deleted or another account's, "This tracker is
archived or gone. Edit the widget to choose another." (the list). One past
the free limit (00 C-304) is read only and isn't in the snapshot's trackers,
so its widget says the same, and the Log widget passes it over: the words
were written before the limits and don't name them.

**Locked**, the name, the emoji and every figure are `privacySensitive`, and
the week's days are all rings under their letters (`GlanceWeek` reads
`redactionReasons`: a shape isn't a thing the system blanks), named "The
last 7 days" (`WidgetGlanceTests.aTrackersWidgetIsHiddenWhileLocked`).

VoiceOver reads the head in one breath (`GlanceFigure.spoken`): "This week,
14.1 of 20 km. 5.9 km to go this week." The week is one element after it
(`GlanceDay.spoken`): "Logged on 2 of the last 7 days."

### 10.5 The Log widget (2026-12-31; 00 C-309)

A handful of trackers, each one tap from logged: `QuickLogWidget`, kind
`app.ethogram.widget.log`, an `AppIntentConfiguration` over
`QuickLogWidgetConfigIntent` with one parameter, Trackers
(`[TrackerEntity]?`). Small and medium.

`QuickLogGlance(snapshot, ids:)`: those chosen, in the order chosen, one that
is gone, archived or another account's passed over, a repeat dropped. With
none chosen, or none of them left, every tracker logged by hand
(`takesLog`), the ones still to do today first
(`DayProgressSnapshot.remaining`), in the account's order.

A grid of cells (`TrackerGlance/QuickLogGlanceView.swift`), two across on a
small widget and four on a medium, two rows at the most: 4 and 8
(`QuickLogGlanceView.limit`). At larger text one row, never a cell cut in
half. A cell is the tracker's emoji over its name on its tint, at least 44
points tall. A yes or no is a `Toggle` over `MarkHabitDoneIntent`: ticked,
the whole cell is the tracker's solid with a tick where the emoji was, since
an emoji is never drawn straight on a solid (D-37). Anything else is a
`Button(intent:)` over `OpenLogSheetIntent` (§10.4), named "Log {name}":
buttons, not links, so a small widget's four each lead to their own tracker.
The space between cells opens Home.

With none chosen, a tracker ticked here goes behind those still to do, so
its cell gives its place to the next one; chosen ones stay where they were
put, ticked.

Nothing to show: "No trackers to log yet." (New tracker), and the two every
widget has. The timeline is now and the next midnight, when nothing is done
yet.

Whether a count's +1 should be logged in place, without the app, is 00's
I-141.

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
    /// "In general, your app needs to be in the foreground to start a Live Activity. … However, you
    /// can start a Live Activity while your app is in the background by using an app intent that
    /// conforms to LiveActivityIntent." (Displaying live data with Live Activities)
    /// `accountDID` is the account the clock runs in (C-73: the caller passes it). An activity belongs
    /// to the account that started it (P9.1, 11 §2.7): another account's ends, never retargets.
    public func show(_ clock: RunningClockSnapshot, accountDID: String) async {
        let state = TimerActivityAttributes.ContentState(
            trackerID: clock.trackerID, trackerName: clock.trackerName,
            category: clock.category, startedAt: clock.startedAt, labelID: clock.labelID)
        let content = ActivityContent(state: state, staleDate: nil)
        await end(except: accountDID)
        // Only this account's: one just ended may still be listed (another account's never retargets).
        if let current = Activity<TimerActivityAttributes>.activities
            .first(where: { $0.attributes.accountDID == accountDID }) {
            await current.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            _ = try Activity.request(
                attributes: TimerActivityAttributes(accountDID: accountDID),
                content: content,
                pushType: nil)              // local updates only (count-up needs no pushes)
        } catch {
            // ActivityAuthorizationError (.denied, too many activities, …): the clock still runs.
        }
    }

    /// Every activity, or only `accountDID`'s (an account left: §3.5, the account-change hub's `leaving`).
    public func end(accountDID: String? = nil) async {
        for activity in Activity<TimerActivityAttributes>.activities
        where accountDID == nil || activity.attributes.accountDID == accountDID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func end(except accountDID: String) async {
        for activity in Activity<TimerActivityAttributes>.activities
        where activity.attributes.accountDID != accountDID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Call from app launch, load() and every account change, with the active account (nil: none).
    /// No clock (stopped on another device, or none in this account): end ours; a clock started
    /// elsewhere or the next account's: show it (only possible while the app is foreground).
    public func reconcile(with clock: RunningClockSnapshot?, accountDID: String?) async {
        if let clock, let accountDID { await show(clock, accountDID: accountDID) } else { await end() }
    }
}
```

**Several accounts** (P9.1, C-197, 11 §2.7). The account left's activity
ends at the hub's `leaving` (§3.5 step 4; 02 §3.10), before the swap, so
its Stop button can't reach the next account's clock; the next account's
own running clock starts its own at the `reconcile` its `arrived` runs.
`StopTimerIntent` and `ToggleTimerIntent` act as the active account, as
every intent does.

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
- `.activityBackgroundTint(_:)` (DocC lists iOS 16.0; usable from ActivityKit's 16.1).
- `Activity.request(attributes:content:pushType:)` [16.2],
  `update(_:)` / `end(_:dismissalPolicy:)` [16.2] (both `async`), and
  `ActivityContent(state:staleDate:relevanceScore:)` [16.2] (`relevanceScore` defaults to 0).
- Limits are from "Displaying live data with Live Activities": "Static and dynamic
  data … can't exceed a combined size of 4 KB", and eight hours active, then
  "up to four additional hours" on the Lock Screen (12 h maximum).
- Never hardcode a hex. As built the widgets draw from 10's `Palette`: Today's
  ground is `Palette.surface`, the activity's its tracker's tint, and nothing
  uses `Color("Paper")`.
- `Text(timerInterval:)` to `Date.distantFuture` asks for a very wide line; under a
  `minimumScaleFactor` the real Lock Screen drew it at its smallest and off the
  line, which no in-app picture shows. `ElapsedText` has a slot of fixed width.
- The Stop button runs `StopShownTimerIntent(startedAt:)`, which stops the clock the
  activity shows and no other. As a `LiveActivityIntent` it runs in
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
    public static let title: LocalizedStringResource = "Set Area and Notifications"
    public static let description = IntentDescription("Shows one area on Home and quiets social notifications.")

    @Parameter(title: "Area") public var folder: FolderEntity?     // an area (P8.4); the code name keeps "folder"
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
- Call `TrackerFocusFilter.invalidateFocusFilterAppContext()` when area names
  change.
- The app applies the mirror's `folderURI` through 08 `areas.areaMembers`
  (personal-space members included), so Home under the Focus shows the same
  trackers the area's page lists, in the order Home always has: the
  check-ins', then the account's (C-221). An area deleted
  since the Focus was set, or one with nothing in it to log (empty, or only
  projects and trackers that fill themselves in), reads as no area (every
  tracker), never as an
  empty Home; a group's descriptor folder is never offered (§3.6). So does
  an area of another account on this device (P9.1, §3.5): the filter is a
  device setting, and the app applies it to the active account's areas
  only.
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
  returning an `IntentFile`. Make it a `LongRunningIntent` [27] that is also a
  `CancellableIntent` [26.4], because it uses the `onCancel:` overload:

```swift
import AppIntents
import UniformTypeIdentifiers                       // UTType.json for IntentFile(type:)

/// `CancellableIntent` is REQUIRED for the `onCancel:` overload: its DocC declaration is
/// `performBackgroundTask<T>(options:operation:onCancel:) … where Self : CancellableIntent`.
/// With `LongRunningIntent` alone this is a compile error ("requires that 'ExportDataIntent'
/// conform to 'CancellableIntent'"). WWDC26-345's sample adopts both.
public struct ExportDataIntent: LongRunningIntent, CancellableIntent {
    public static let title: LocalizedStringResource = "Export My Data"
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    @Dependency private var backend: TrackerBackend
    public init() {}
    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let file = try await performBackgroundTask(options: []) {        // LongRunningTaskOptions [27]; [] is the default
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

`LongRunningTaskOptions` is an `OptionSet` (`ExpressibleByArrayLiteral`) whose
only documented member is `.requiresGPU`; `options: LongRunningTaskOptions = []`
is the declared default, so `options: []` can simply be omitted. The
`operation` closure is `@escaping () async throws -> T` (not `@Sendable`), and
`onCancel` is `@escaping @Sendable (IntentCancellationReason) -> Void`
(`.timeout`, `.userCancelled`). It runs instead of
`withIntentCancellationHandler(operation:onCancel:isolation:)`.

- **Connected-tracker history import** (backfill). Same pattern, phase 2.

Since P8.3, P8.4 and P8.6 the JSON holds the entries as their public
records, the rows' private parts in `entryParts` and the areas' in
`folderParts` (05's `exportData` port, the web's `exportData.js`). While
the parts aren't read whole this session, the export waits inside
`performBackgroundTask` for the store's parts state (05
`ExportData.accountPartsHold`, the web's `exportData.js#accountPartsHold`,
which holds for each form's private columns through 08
`fieldPrivacy.privatePartsHold` and for a workout's private routes through
08 `fieldPrivacy.routeHold`, named "Cycling’s routes"), reporting progress
so the system doesn't take it for stalled. Where they can't be read here
it exports without them, and its dialog says what the file lacks in the
web's words (05 `ExportData.accountExportNote`: "The file won’t have
Ride’s Heart rate: it’s kept in your private space, which isn’t available
here."). A part not read is never exported as none.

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

// XCUIApplication is main-actor isolated. Apple's own sample ("Testing your App Intents code")
// writes the same class with no annotation, relying on the UI-test target's isolation; if Xcode
// reports that `setUp()` "has different actor isolation from nonisolated overridden declaration",
// drop this `@MainActor` and follow the sample. [unverified which one Xcode 27 accepts]
@MainActor
final class TrackerIntentsTests: XCTestCase {
    let app = XCUIApplication()
    var definitions: IntentDefinitions!

    override func setUp() async throws {
        app.launchArguments = ["-fixture", "artboard"]     // same sample account as scripts/preview/fixture.mjs
        app.launch()
        definitions = IntentDefinitions(bundleIdentifier: "app.ethogram")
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
- `AppIntentDefinition.makeIntent` is a property
  (`var makeIntent: IntentValuePropertiesCallable<AnyAppIntent>`) that you call
  with keyword arguments. `AnyAppIntent.run() async throws -> ResolvedIntentResult`,
  and `ResolvedIntentResult` is `@dynamicMemberLookup`.
- `AppEntityDefinition`: `entities(matching:) async throws -> [AnyAppEntity]`,
  `entities(identifiers:)`, `suggestedEntities()`, `allEntities()`,
  `makeReference(identifier:)`, `spotlightQuery(_: String?)` and
  `viewAnnotations() async throws -> [ViewAnnotation]`
  (`ViewAnnotation.entity: AnyAppEntity`, `.isSelected`).
- `AppEnumDefinition.makeCase(_:)`.

Reading a primitive `value` straight from the result (`let logged: Double`)
follows the documented pattern: `ResolvedIntentResult` has a generic
`subscript<T>(dynamicMember:) -> T`, and the article itself writes
`XCTAssertEqual(try result.value, "Hello World")` and
`let event: AnyAppEntity = try createResult.value`. `Double` specifically is
[unverified].

Then verify by hand:

- Shortcuts editor: parameter summaries read as sentences.
- Spotlight on device.
- Siri end-to-end with varied wording, voice-only (AirPods), with and without
  onscreen context, and in each supported language.
- Signed out (§3.5): the Shortcuts pickers offer no tracker, check-in or
  area, every other action says `Open the app and sign in first.`, the
  Today widget and the controls show no tracker, and Spotlight lists none
  of the account's trackers.
- Units (§3.6, §7.1): with the account on Imperial, "Log 5 to Run" says
  `Logged 5 mi to Run.` and the entry holds 8046720; "Log 5 kilometres to
  Run" says `Logged 5 km to Run.` and holds 5000000; "Log 5 feet to Run"
  says `Run takes kilometres, miles, metres or yards.` and writes nothing.
  Switch Units to Metric: Run's subtitle in Shortcuts reads km after the
  next snapshot.
- Workouts (§7.12): "Log a Workout" on Running with `10.2` and `52:10`
  writes one row, dialog `Logged the run to Running: 10.2 km · 52:10 ·
  5:07 /km.`; with spaces off and Distance made private, a distance
  given in a Shortcut is refused with `Distance is kept in your private
  space, which isn’t available here.` and nothing is written (the intent
  has no heart-rate parameter, so Distance is the column to test); on
  Swimming, an elevation given is refused with `Swimming doesn’t keep
  elevation gain.`
- Areas (§6.3, §12): the Focus filter and the Today widget offer areas
  only (no group's folder), and an area holding a personal-space tracker
  shows it.

---

## 16. Open questions for the owner

1. **Space trackers in Siri and Spotlight.** The Spotlight index and Siri
   context are on-device, but a tracker in a space is the one place the app
   promises the firehose can't see. Two options:
   - **(a)** index and expose them like any tracker (voice logging works);
   - **(b)** keep them out (implement the instance requirement
     `var hideInSpotlight: Bool { inSpace }` [18.4] on `TrackerEntity`; it is
     a get-only *instance* property, not a static you assign; and exclude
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
4. **App name.** Settled (D-14, 2026-12-27): Ethogram. Every phrase depends on
   `CFBundleDisplayName`, `$(TRACKER_DISPLAY_NAME)`, which now says it, as
   `src/constants/app.js` and `AppInfo.name` do. How well Siri hears
   "… in Ethogram" has not been tried on a device. No dialog here names the
   app (§2's copy rules).
5. **Phase 8 (web `ddecb23`).** Units in a spoken log, the private-column
   refusal, a workout's App Shortcut, areas in Spotlight and metrics on
   glance surfaces are I-87 to I-92 in the 2026-12-16 update
   log, each with its default.

---

## 17. Uncertain or unverified (check in Xcode 27)

- SwiftPM local package vs. framework target for metadata extraction. The
  iOS 27 runtime article still says "configure the package as a shareable
  binary framework", while WWDC25 says packages and static libraries work.
- `IntentExecutionTargets.main` overriding "controls run their intent from the
  widget extension". Only the session example shows it; there is no doc
  statement.
- `@Dependency` declared as a local inside a `@DeferredProperty` getter, and a
  `get async throws` accessor on `@DeferredProperty` (Apple shows `get async`).
- Reading a primitive `ReturnsValue` in AppIntentsTesting as `Double`. The
  generic-subscript pattern itself is documented.
- Whether a negative App Shortcut phrase needs `\(.applicationName)`. The
  initializer `NegativeAppShortcutPhrases(phrases:)` is DocC-verified.
- Whether App Shortcut matching honours `INAlternativeAppNames`.
- `com.apple.developer.siri` never being needed for App Intents. The
  entitlement page ties it to "Intents app extensions"; the negative isn't stated.
- Concurrency checks were run with Swift 6.4.1 on Linux against **mock**
  protocols shaped like the DocC declarations, not the real SDK: inferred
  `nonisolated` for Sendable-protocol conformers under default `MainActor`
  isolation, isolated conformances for `AppIntentsPackage` /
  `AppIntentControlValueProvider`, `await activity.end(…)` from a `@MainActor`
  controller, the `UndoableIntent` registration, and `@MainActor perform()`
  witnesses. Re-run in Xcode 27.
- `@MainActor` on the AppIntentsTesting `XCTestCase` subclass vs. Apple's
  unannotated sample.
- Placement of the single `AppShortcutsProvider` (app target per DTS, vs. the
  App Shortcuts article allowing a package or library).
- Whether `OwnershipProvidingEntity` returning `.public` (almost every tracker)
  makes Siri add a confirmation step to intents that act on `TrackerEntity`.
  The docs say the system prompts "when an intent acts on shared or publicly
  accessible app entities" for "destructive or sensitive actions like
  deleting or updating". Our writes take the typed entities (`NumberTrackerEntity`
  and the rest), which don't adopt it, so logging should not prompt. Confirm on
  device.
- Siri AI device and region availability and any waitlist (third-party reports
  only). Also third-party: "Siri AI powered by Gemini" and "SiriKit
  deprecated". The SiriKit docs call it legacy, not deprecated.
- WWDC26-345's `ExecutionTargets` name: docs use `IntentExecutionTargets`, and
  `AppIntent.ExecutionTargets` is a typealias. Both compile; the docs spelling
  is used here.
- Phase 8 (§3.6, §7.12): whether an `AppEnum`'s `DisplayRepresentation`
  synonyms let Siri resolve "5 kilometres" to `value` 5 and `unit .km` in
  one utterance, or only on a follow-up question; whether an `AppEnum`
  case may have a raw value with a space or a degree sign (`fl oz`, `°C`)
  (if not, give `IntentUnit` the case names as raw values and map each case to TrackerKit's `MeasureUnit` by a `switch`); whether a
  `String` parameter (`moving`) keeps "52:10" as typed from Siri's
  dictation; the SF Symbol names `figure.outdoor.cycle`,
  `figure.pool.swim`, `figure.hiking`, `figure.rower` and
  `square.grid.2x2`. Foundation's coefficients (§3.6) are from Apple's
  DocC tables and swift-corelibs-foundation on Linux, not run on iOS.
- P9.1 (§3.5, §6.3): what a widget or control configuration does when its
  entity query throws (`IntentFailure.otherAccount`) rather than return
  nothing: shows the configuration as missing, or fails the timeline. If it
  fails it, the queries drop another account's ids silently in those
  contexts and only a person-run intent hears the words. Also whether
  `ControlCenter.shared.reloadAllControls()` reloads a control whose
  configuration is unchanged.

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

---

## Verification log

Adversarial pass on 2026-10-20 by reading Apple's DocC JSON directly
(`developer.apple.com/tutorials/data/documentation/<framework>/<symbol>.json`
for AppIntents, AppIntentsTesting, WidgetKit, SwiftUI, ActivityKit,
CoreSpotlight, UserNotifications, Foundation, XCTest and BundleResources), the
HIG App Shortcuts JSON, the iOS 27 and Xcode 27 release notes JSON, the WWDC26
session pages 240/343/344/345/295/310/277/223 (titles confirmed; the 345
transcript and code read) and the WWDC25-244/275 transcripts. Swift snippets
were checked with Swift 6.4.1 on Linux. The pure parts were compiled and run:
the TrackerKit facade, `SharedContainer`/`SharedClockMirror` against WidgetKit
stubs, `MoodLevel.rating(in:)`, `symbol(for:)`, and the `Duration`, list and
number formatting. The concurrency shapes were compiled against mock modules
that copy the DocC declarations, with and without `-default-isolation
MainActor`, `InferIsolatedConformances` and `NonisolatedNonsendingByDefault`.
A throwaway SwiftPM package tested the manifest under `swift test`.

**Counts:** 104 concrete claims checked (symbol names, signatures,
availability, deprecations, Info.plist keys and entitlements, quotes, and
compile behaviour). 22 were wrong or misleading and are corrected in place.
7 earlier `[unverified]` items are now verified, and a few new ones are marked.

### Corrections (old → new)

1. **§0.6, §4.1 Sendable list.** Old: "`DynamicOptionsProvider` (via
   `EntityQuery`) and `AppIntentsPackage`" inherit `Sendable`. New: DocC
   declares `protocol AppIntentsPackage` (no inheritance) and
   `protocol DynamicOptionsProvider : _SupportsAppDependencies`, and
   `EntityQuery` inherits *it*. WidgetKit's `AppIntentControlValueProvider` is
   not Sendable either.
2. **§4.3 default isolation.** Old: an unannotated `struct …: AppIntent` in a
   MainActor-default target "becomes `@MainActor` … so you get conformance
   errors". New: in Swift 6.4, types conforming to a `SendableMetatype`-refining
   protocol are inferred **nonisolated as a whole**, so there is no error,
   but helpers become nonisolated too. The real hazard is the reverse: types
   conforming only to **non-Sendable** protocols (`AppIntentsPackage`,
   `AppIntentControlValueProvider`, `TimelineProvider`, plain `Sendable`
   helper structs) stay `@MainActor`. That gives isolated conformances or
   MainActor memberwise inits ("main actor-isolated conformance … cannot be
   used in nonisolated context"). Mock-verified.
3. **§3.1 manifest.** Old: an unconditional `TrackerIntents` target, with
   "`swift test` on Linux" claimed to work. New: `swift test` builds every
   target and failed on Linux with "no such module 'AppIntents'". The target
   and product are now added under `#if !os(Linux)`; `swift test` passes
   (tested).
4. **§3.1 app/widget `AppIntentsPackage` types.** Old: `struct
   TrackerAppIntentsPackage: AppIntentsPackage`. New: `nonisolated struct …`
   (non-Sendable protocol; see 2).
5. **§3.5 widget dependency registration.** Old:
   `add(dependency: TrackerBackend(service: SharedStoreReader.service))`
   inline. New: build `let backend` first. The `@Sendable` autoclosure can't
   reference a MainActor-isolated static of the widget target (compile error
   reproduced).
6. **§3.5 TrackerKit facade.** Added: public structs need explicit
   `public init`, because synthesized memberwise inits are internal and the
   app's adapter can't construct them.
7. **§6.2 `@DeferredProperty` comment.** Old: "Spotlight resolves it when
   indexing". New: DocC says "The system doesn't index it when you donate an
   IndexedEntity to a Spotlight index". `get async throws` is marked
   [unverified]; Apple shows `get async`.
8. **§16 `hideInSpotlight`.** Old: `IndexedEntity.hideInSpotlight = true`.
   New: an instance requirement, `var hideInSpotlight: Bool { get }` [18.4],
   implemented on the entity.
9. **§7.5 `AddNoteIntent.text`.** Old:
   `@Parameter(title:, requestValueDialog:, inputOptions:)`, a compile error
   (argument order). New: `title:, inputOptions:, requestValueDialog:`, per
   the DocC declaration order.
10. **§7.4 `isDiscoverable`.** Old: [16]. New: [17].
11. **§8 `negativePhrases`.** Old: [16] with the syntax unverified. New:
    `static var negativePhrases: NegativeAppShortcutPhrases` [17], built with
    `NegativeAppShortcutPhrases(phrases: [NegativeAppShortcutPhrase])`
    (example added).
12. **§13 `ExportDataIntent`.** Old: `LongRunningIntent` only, while calling
    `performBackgroundTask(options:operation:onCancel:)`. New: adds
    `CancellableIntent`, because the DocC overload is
    `where Self : CancellableIntent` (the compile error was reproduced with a
    mock). Also added `import UniformTypeIdentifiers`, and the "`[]` empty
    set [unverified]" is now verified as the declared default.
13. **§10.1 `.widgetAccentedRenderingMode(.fullColor)` "for the label colour
    swatch".** New: it's an `Image` modifier only; a shape swatch can't use it.
14. **§10.1 `.systemExtraLargePortrait`.** Old: [unverified]. New: verified
    as `WidgetFamily.systemExtraLargePortrait` [27].
15. **§10.2 control types.** Old: `struct TimerControlState: Sendable` and
    `struct TimerControlProvider` with no isolation annotation. New: both are
    `nonisolated struct`. The `SelectTimerControlIntent` comment is corrected
    (nonisolated is inferred there). The app-side reload now uses a shared kind
    constant, because the app can't see `TimerControl.kind`.
16. **§7.6 `contentIdentifier`.** Old: defaults to `persistentIdentifier`.
    New: per DocC, "the name of the app intent type". Also corrected: the
    view-level modifier is `handlesExternalEvents(preferring:allowing:)`, and
    `(matching:)` is on `Scene`.
17. **§7.10.** Old: "ShowInAppSearchResultsIntent is used by Spotlight when a
    query has more than ten results", listed under the iOS 27 release notes.
    New: attributed to "Making app entities available in Spotlight". Added
    that `.system.search` is deprecated in 27.
18. **§7.4 dialogs.** Old: "Stopped X at \(… .time(pattern: .hourMinute))"
    and `.units(allowed: [.hours, .minutes])`. Run on Linux Foundation, these
    gave "at 1:02" (sounds like a clock time), "0:01" for 42 s, and "1 minute"
    for 42 s. New: `.units(allowed: [.hours, .minutes, .seconds], width:
    .wide, maximumUnitCount: 2)` → "42 seconds", "1 hour, 2 minutes".
19. **§0.3.** `NSUserActivity.appEntityIdentifier` is [18.2] (the
    SwiftUI modifiers are [18.4]).
20. **§11.3.** `.activityBackgroundTint(_:)` [16.1] → DocC lists iOS 16.0.
21. **§3 tree / §3.1 provider placement.** Old: the provider "must be" in the
    app target. New: documented conflict. The current "App Shortcuts" article
    allows the provider in "app, app extension, Swift package, or library".
    The DTS placement is kept, and it must be exactly one provider.
22. **§11.2 Live Activity quote.** Old: a non-verbatim paraphrase. New: the
    verbatim text from "Displaying live data with Live Activities".

Also tightened: §3.2 Siri entitlement (now quotes the entitlement page),
§7.1 `@Parameter(title:description:kind:)` (verified [18] with defaults;
[unverified] removed), §7.2 Bool `displayName:` added so the summary reads
naturally (`Bool.IntentDisplayName(true:false:)` verified), §7.2 undo note
(exact `UndoManager`/`registerUndo` declarations), §1 deprecations (exact
versions and replacements), §1 LongRunningIntent row (constraint), §1
release-note bullets (exact wording and radar numbers), §8 HIG quotes for the
10-shortcut and one-parameter rules, §15 AppIntentsTesting signatures, and §17
(resolved items removed, new ones added).

### Verified as written (sample)

`SyncableEntity`/`SyncableEntityIdentifier`, `OwnershipProvidingEntity`/`EntityOwnership`,
`IndexedEntityQuery` + `CSSearchableIndexDescription`, `IntentExecutionTargets`
and `AppIntent`/`EntityQuery.allowedExecutionTargets` [27];
`AppIntentError(description:)`, `IntentSystemContext.isVoiceOnly`,
`EntityCollection`, `AppUnionValue`, `RelevantEntities`, `RunSystemShortcutIntent`,
`UNMutableNotificationContent.appEntityIdentifiers`, `isDynamicIslandLimitedInWidth`,
`.system.open`/`.system.searchInApp`, `.notes.*`, `.clock.*` [27];
`CancellableIntent`, `IntentValueRepresentation` [26.4]; `SnippetIntent`,
`ShowsSnippetIntent`, `reload()`, `UndoableIntent`, `IntentModes`,
`TargetContentProvidingIntent`, `onAppIntentExecution`, `requestChoice`,
`@ComputedProperty`/`@DeferredProperty` [26]; `ControlWidgetToggle(isOn:action:label:valueLabel:)`
(`Action: SetValueIntent, ValueType == Bool`), `AppIntentControlConfiguration(kind:provider:content:)`,
`ControlCenter.reloadControls(ofKind:)`, `SetValueIntent`, `@UnionValue`,
`indexAppEntities(_:priority:)`, `deleteAppEntities(identifiedBy:ofType:)`,
`@Property(title:indexingKey:)` [18]; `Activity.request(attributes:content:pushType:)`,
`end(_:dismissalPolicy:)` [16.2], `pushToStartToken` [17.2]; `AppDependencyManager.add`
(`@autoclosure @escaping @Sendable`, `Dependency: Sendable`); the journal
schema shapes (Shortcuts-only, `journal.search` deprecated); all eight WWDC26
session titles and URLs.

### Residual concerns

- All concurrency conclusions come from Swift 6.4.1 on Linux against mocks of
  the DocC declarations. Attributes DocC omits (for example `@preconcurrency`
  or `@MainActor` on imported ObjC members) could change the diagnostics in
  Xcode 27. Re-run §4.3, §4.5, §7.2, §10.2 and §15 in Xcode.
- SwiftPM package vs. framework for metadata extraction is still a doc
  conflict (runtime article vs. WWDC25-275).
- Whether `.main` overrides "controls run their intent from the extension"
  is still only shown in WWDC26-345, not on a doc page.
- `OwnershipProvidingEntity` returning `.public` for nearly every tracker may
  add confirmation prompts on update/delete intents over `TrackerEntity`. The
  write intents use the typed entities, which don't adopt it.
- AppIntentsTesting: `@MainActor` on the `XCTestCase` subclass, and reading a
  `Double` result.
- The "between two and five" App Shortcuts wording couldn't be found in the
  current HIG or the WWDC25-244 transcript.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against the web at `71efad6` (PRs #158 to #164). This spec leans on
the web only through the store its intents write through, the copy rules
and the app's name; Apple's APIs were not re-researched.

**Changed.**

- §3.5: two new paragraphs. *Signed out*: the store refuses every mutation
  with no account before any optimistic change (web `trackerStore.js`, 49
  `noAccount()` guards, #159; 02 §1.19), so the service answers empty
  entity lists and every other member throws (surfaced as
  `IntentFailure.signedOut`) rather than read the store's wordless refusal
  (02 §6 Q10) as a write; what sign-out empties (the widget
  snapshot's `did`, the clock mirror, the Live Activity, donations,
  Spotlight); an inbox request replayed signed out writes nothing. *A write
  the server refuses later*: the dialog reports the local write; a 4xx the
  drain drops is reverted by the store with its one toast (`A change
  couldn’t be saved and was reverted.`), and a refused new tracker (02
  `refused`, #158) stops resolving.
- §7 `IntentFailure`: `signedOut`, `Open the app and sign in first.` (new
  iOS copy: the web has no intents; it names no app, per §2).
- §6.4: Spotlight removes the account's trackers on sign-out.
- §9: only the signed-in account's own trackers carry an entity; the D-22
  public pages carry none.
- §15: a signed-out check among the by-hand checks.
- §3.2 and §16.4: the app's name follows 00 I-2 (the web's
  `src/constants/app.js`, `APP_NAME = 'Ethogram'`, mirrored by
  `AppInfo.name`; `CFBundleDisplayName` is `$(TRACKER_DISPLAY_NAME)`, the
  same name since D-14, which Siri speaks).

**Checked and unchanged.** `src/utils/checkin.js`, `goals.js`, `scale.js`
and `exportData.js`, which the facade's ports follow, did not change. The
MCP tools §7 claims parity with are as listed. `scripts/preview/fixture.mjs`
kept its base sample account (§15's `-fixture artboard`); it gained the
variants `no-trackers`, `all-archived` and `reminders-off`. The
public-record sentence in the action descriptions and §16.1's "never call
it encrypted" still match CLAUDE.md and the new `SpaceCopy.notEncrypted`
(D-8), which says a space "isn’t encrypted". I-21 to I-24 are untouched by
D-8 and D-23; D-22 adds only §9's rule (public pages carry no entity). The
web's motion, boot screen and update gate (#160, #161, #164) touch no
intent.

## Update log (2026-12-16: web 71efad6 → ddecb23)

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read with `git diff ddecb23 2ac5180` on the web files this spec cites. Two
changed: CLAUDE.md (P9.1, the Atmosphere wording) and `trackerStore.js`
(P9.1's `forgetAccountOnDevice`, `deviceClockOf` and `resetTrackers`'
`keepDeviceSubscription`; `logNumber`, `tapToggle`, `clearDay`,
`addListEntry`, `startClock`, `stopClock` and `importWorkouts` are
byte-identical, and `noAccount()` still guards 55 mutations). No copy here
says atproto. P9.1 (D-29, `oauth-client-backend.js`, `utils/accounts.js`)
has no intents on the web; what it means here rests on 03 §2.2a, 02 §3.10
(`StoreSignOut.leaving`, C-127, C-128) and 11 C-197.
Built TrackerKit read: `Model/Enums.swift`'s `MeasureUnit`.

| Section | Change | Rests on |
|---|---|---|
| §3.2 | The Keychain row is the App Group access group, no `keychain-access-groups` entitlement; it holds a token per account and the active pointer | 00 C-17, §5; 03 §2.2a |
| §3.5 | 49 → 55 guarded mutations; `ClockChange.accountDID`; "One account at a time": everything acts as `tokens.activeDid()`, another account's ids don't resolve, and what `StoreSignOut.leaving` does in five steps, then after the next account's paint (C-222, C-223) | `trackerStore.js` at `2ac5180`; 03 §2.2a; 02 §3.10; 00 C-16, C-103 |
| §6.3 | Queries resolve the active account's ids only; `otherAccount` when every id was another account's | §3.5 |
| §6.4 | Spotlight follows the account: `remove` at `leaving`, `index` after the paint | §3.5 |
| §7 | `IntentFailure.otherAccount` (I-93) | §3.5 |
| §7.4 | `StartTimerIntent` and `ToggleTimerIntent` pass `change.accountDID`; a control with no tracker starts nothing and no longer stops the clock | 00 §5 (`show(_:accountDID:)`), C-73; P9.1 makes the nil tracker reachable |
| §9 | Donations deleted on every account change | §3.5 |
| §10.1 | Widgets show the active account; another account's area reads as nil | §3.5; C-221 |
| §10.3 | Glance surfaces and intents read `glanceEntriesByTracker`, so Health `hr`/`hrMax` cells and overlay routes never reach them; C-85's dialog | 00 C-85; 25 C-231 (names 21; not carried here before) |
| §11.2 | `show(_:accountDID:)`, `end(accountDID:)`, `reconcile(with:accountDID:)`: another account's activity ends, never retargets; `AccountState.currentDID` gone | 00 §4.1, §5, C-73; 11 §2.7, C-197 |
| §12 | The Focus filter's area of another account reads as no area | §3.5 |
| §17 | A throwing query in a widget or control configuration; `reloadAllControls` | (none) |
| §11.2 | Second check: `show` updates only the activity of `accountDID` (`first(where:)`, was `.first`), so one `end(except:)` just ended, if still listed, is never retargeted; `end(except:)` rewrapped | C-73; 11 §2.7, C-197 |
| §5, C-218 | C-218 folded into 07's C-161, as 07's reconcile did | 07's "Added by the reconcile" |

Checked: `IntentUnit`'s 19 cases have `MeasureUnit`'s case names, raw values
and order exactly (the built `Model/Enums.swift`, compared by script), so
`measureUnit`'s force-unwrap always succeeds. I-53's words ("Open the app
and sign in first.") stand for no active account.

### For 00 and the README

**New Swift files for 00 §4** (paths under `ios/Packages/TrackerKit/Sources/`
unless they say otherwise):

| Path | Contents | Owner | Suite |
|---|---|---|---|
| `TrackerKit/Intents/IntentLogging.swift` | `enum IntentLogging` (`resolveNumber`, `resolveWorkout`), `enum IntentLogRefusal` with its words (§3.6) | 21 | `TrackerKitTests/Intents/IntentLoggingTests.swift` (Linux): the §7.1 and §7.12 vectors |
| `TrackerIntents/Entities/AppEnums.swift` (existing file) | adds `IntentUnit: AppEnum`, 19 cases with 07's case names, `rawValue` = 07 unit id, synonyms from 07 `units.recogniseUnit`'s words, `measureUnit` (§5). Not `MeasureUnit`: TrackerKit's `MeasureUnit` (01's `Model/Enums.swift`, extended by 07) has that name | 21 | App Intents tests (§15) |
| `TrackerIntents/Entities/WorkoutTrackerEntity.swift` | `WorkoutTrackerEntity` (§6.3) | 21 | App Intents tests |
| `TrackerIntents/Queries/WorkoutTrackerQuery.swift` | `WorkoutTrackerQuery: EntityStringQuery` (§6.1; queries live in `Queries/`, 00 §4) | 21 | App Intents tests |
| `TrackerIntents/Intents/LogWorkoutIntent.swift` | `LogWorkoutIntent` (§7.12) | 21 | App Intents tests |

Changed declarations in existing files:

- `Intents/IntentFacade.swift` (00 §3.17) gains
  `TrackerSnapshot.dimension`, `.scale` (07 `figures.recordScale`),
  `.entryMode` and `.sport`, and `unit` becomes the reader's unit. It
  also gains `FolderSnapshot.memberIDs`, `LoggedNumber`, `LoggedRow`, and
  the service members `logNumber(trackerID:value:unit:day:) ->
  LoggedNumber` and
  `logWorkout(trackerID:distance:distanceUnit:moving:elevation:elevationUnit:day:)
  -> LoggedRow`.
- `IntentLogging.resolveNumber(_ t: TrackerSnapshot, value:unit:)` reads
  only the snapshot, so the inbox and the app compute one integer.
  `resolveWorkout(_ t: FigureHolder, …, viewer:)` runs in the app only.
- `TrackerIntents/Shared/InboxIntentService.swift` implements
  `logWorkout` by throwing `IntentFailure.openApp`.
- `Store/IntentInbox.swift`'s `InboxRequest.Kind.logNumber` carries
  `stored: Int` (C-219), and `logWorkout` has no kind. That amends
  00 §3.17's comment "exactly the mutating TrackerIntentService methods"
  and C-16's one kind per mutating method: say "every mutating member but
  `logWorkout`, which a non-app process refuses".
- The app's store adapter turns a refused `OkResult` (00 `StoreRefusal`,
  e.g. `.guardrail`) into `AppIntentError(description: refusal.message)`
  before any dialog says "Logged" (§3.6).

All of it needs 07's `units`/`figures` port and 09's `workout` port
first.

**Renames for 00 §5:**

| Spec | Old | New |
|---|---|---|
| 21 | `logNumber(trackerID:value:day:) -> Double` | `logNumber(trackerID:value:unit:day:) -> LoggedNumber` |
| 21, 02 | `InboxRequest.Kind.logNumber(trackerID:value:)` | `.logNumber(trackerID:stored:)` |
| 21 | `FolderEntity` "Folder" (type display name), the Focus filter's and Today widget's `folder` parameter title "Folder", the filter's description "Shows one folder on Home…" | "Area", "Area", "Shows one area on Home and quiets social notifications." (Swift names keep `folder`, as the web's code does) |

**Proposed rulings:**

- **C-218.** No figure enters a record through Foundation's
  `Measurement.converted(to:)` or `UnitConverter`: Foundation's
  coefficients differ from the web's (miles 1609.34 against 1609.344,
  pounds 0.453592 kg against 453.59237 g, km/h 0.277778 against 1/3.6), so
  3 mi stores 4828020 against 4828032 and 150 lb 680388 against 680389. A
  `Measurement`, a spoken or typed unit is mapped to a 07 unit id and
  converted by 07 (`figures.displayToStoredNumber`) only. It binds 21, 22
  (Log in words) and any other native path that turns a figure into a
  record. It restates 07's C-161 ("No Foundation measurement types
  for tracker figures") for intents and adds one thing: a `Measurement`
  an intent receives is mapped to a 07 unit id by identity. Folded into
  C-161 at the reconcile (2026-12-17, 07's "Added by the
  reconcile"); it stays here as that ruling's reasons for intents.
- **C-219.** An intent run outside the app resolves its unit at intent
  time: `InboxRequest.Kind.logNumber` carries the stored integer
  (`IntentLogging.resolveNumber`), so a replay hours later stores what was
  said even if the account's units changed in between. `logWorkout` is
  never queued (a row may hold a private value, which only the store's
  split may place).
- **C-220.** Glance surfaces (widgets, controls, snippets, entity
  subtitles, Spotlight) never convert a figure. The app works each one out
  through 07's figures in the account's units with the owner's pin when it
  writes the widget snapshot or builds an entity, and rewrites the
  snapshot when the Units row or a pin changes (§10.3).
- **C-221.** Every folder picker the system shows (the Focus filter,
  the Today widget's configuration) lists areas only (08
  `areas.isAreaFolder`), never a group's descriptor folder. A widget lists 08
  `areas.areaMembers` in their joined order (§3.6); Home under a Focus shows
  the same trackers in its own order (§12).

**Owner questions:**

- **I-87. A unit in a spoken log.** (a) Optional; with none the
  figure is read in the unit the reader reads (the web's log sheet, which
  types in `figureUnit` with no picker); one 19-case `IntentUnit` enum
  for every dimension, a wrong one refused in `perform()`. (b) Required on
  a measured tracker, as the MCP's `log` requires it. (c) As (a), but the
  unit parameter's options come from a `DynamicOptionsProvider` over the
  chosen tracker's dimension (a tighter picker; whether Siri resolves a
  dynamic option in one utterance is [unverified]). Default (a).
- **I-88. New copy** (the web has no intents): `{Tracker} takes
  kilometres, miles, metres or yards.`, `{Tracker} counts glasses and
  doesn’t convert units.` / `{Tracker} has no unit and doesn’t convert
  units.`, `{Column} is kept in your private space, which isn’t available
  here.` (08's `PRIVATE_LOCK_WORDS.unavailable` with the column named),
  `{Tracker} doesn’t keep {column}.` (the column's label lower-cased, as
  `IntentFailure.notOn` does: `Swimming doesn’t keep elevation gain.`),
  `Say a distance or a time to log.`,
  `Open the app to log this.`, `Logged {figure} to {Tracker}.` (unchanged
  shape, now in the unit said), `Logged the {noun} to {Tracker}: {line}.`,
  the action `Log a Workout` and its description. Default: as written.
- **I-89. A private column's value where the personal space can't
  take it.** (a) Refuse the whole request before any write, naming the
  column (the MCP's `log_row`). (b) Write the row without it and say so in
  the dialog (the log sheet locks the input; the store's `addRow` writes
  the rest and toasts `{Column} wasn’t saved: it’s kept in your private
  space, which isn’t available here.`, 02's port of `trackerStore.js#unsavedPrivateWords`).
  Default (a): a voice user can't see a lock, and nothing half-written
  needs undoing.
- **I-90. A workout's App Shortcut.** (a) None in v1: `Log a
  Workout` is a Shortcuts action, which a person's own shortcut can give
  Siri. (b) Take the 10th App Shortcut ("Log \(\.$tracker) in …", one per
  workout tracker). Default (a): the 10th slot is contested (13 proposes
  three), and the action works without it.
- **I-91. Areas in Spotlight.** (a) No: only trackers are indexed,
  as the web's search covers trackers only. (b) Index areas too, with an
  `OpenAreaIntent` (`.system.open`) to the area's page. Default (a).
- **I-92. Metrics on glance surfaces or in Siri.** (a) None: the
  web's Home, check-ins, challenges and auto-share read only the main goal
  (D-26). (b) A metric as a widget figure, or a "What's my weekly
  distance" intent. Default (a).

**Build plan (README Phase 6):** N6.2 adds `IntentUnit`, the unit on
`LogValueIntent`, `WorkoutTrackerEntity` and `LogWorkoutIntent`, areas in
`FolderQuery`, the Focus filter and the Today widget's configuration, and
the export's parts wait (21 §3.6, §6.3, §7.1, §7.12, §12, §13), after the
K2 ports of 05 (`exportData`), 07 (`units`, `figures`), 08 (`fieldPrivacy`, `areas`) and 09
(`workout`); `IntentLogging` and its Linux suite land with those K2 items.
N6.1 follows §10.3 for every figure a widget prints.

**Added by the reconcile** (2026-12-17):

- **New files (00 §4):** none. Changed declarations: `Intents/IntentFacade.swift`'s
  `ClockChange` gains `accountDID: String`; 00 §3.17's `InboxRequest` gains
  `did: String` (the widget snapshot's `did` when `InboxIntentService`
  queued it; required, since no build has shipped a request without it);
  00 §4.1's `TimerActivityController` row reads `show(_:accountDID:)`,
  `end(accountDID: String? = nil)`, `reconcile(with:accountDID: String?)`.
  `IntentFailure.otherAccount` joins `IntentFailure.swift`. 21's rows of
  the app's account-change hub (02 §3.10, C-129, built by
  `AppContainer.live()`) carry §3.5's five steps at `leaving` and the
  next account's at `arrived`; `App/Effects/WidgetSnapshotWriter.swift`
  reloads every timeline and control on an account change.
- **Renames (00 §5):** none new. 00 §5's 21 rows (`show(_:accountDID:)`,
  the App Group Keychain group) are now in the text. 11 §2.7's
  `RunningClockActivity` is 21's `TimerActivityAttributes` and
  `TimerActivityController` (00 §5 has 11's `StopClockIntent` →
  `StopTimerIntent` already; the activity's name is missing there).
- **Pitfalls (00 §6.4):** a widget or control can run while the app swaps
  accounts: the snapshot is emptied (`did: nil`) at `leaving` and written
  for the next account at `arrived` (02 C-129), so nothing acts as the account
  left; a `ControlWidgetToggle` whose configured entity no longer resolves
  hands `ToggleTimerIntent` a nil tracker with `value` true, which must
  start nothing.
- **C-222 Intents, widgets and Siri act as the active account
  only** (P9.1). One widget snapshot, holding the active account, its
  `did` naming it; rewritten with `did: nil` at the hub's `leaving` and
  for the next account at its `arrived` (02 C-129), then every timeline and control
  reloaded. Entity queries resolve only the active account's ids (another
  account's: `IntentFailure.otherAccount`); the clock mirror, the
  Spotlight index, donations, App Shortcut parameters and the Live
  Activity follow the active account; a widget's or the Focus filter's
  area of another account reads as no area. Why one snapshot and not one
  per DID: the extension would need the pointer to pick a file, an
  inactive account's file would go stale with no one writing it, and an
  action from it would reach a store that isn't bound. Owners 21, 02 (the
  hub, the writer), 03 (the pointer).
- **C-223 The intent inbox names its account.** `InboxRequest.did`
  is stamped when queued; `IntentInbox.drain()` runs at the hub's
  `leaving`, first (row 1; `.switched`, `.signedOut`) into the store still
  bound, and a request drained later whose `did` isn't the bound DID is
  dropped and logged without its contents, as C-103 drops one drained
  signed out. Owners 02 (`InboxRequest`, `IntentInbox`), 21.
- **C-103 (amend):** "rewrites the widget snapshot with `did: nil`" holds
  at `leaving` for every account change; the snapshot then follows the
  next account when a sign-out carries on (03 §2.2a). The sink's work for
  `.switched` and `.forgotten` is §3.5's. Owner 00.
- **I-93 New copy:** `That’s in another account on this device.
  Switch to it in the app first.` (an id of another account; it names no
  account because it can speak on the Lock Screen). Default: as written.
- **README build plan:** N6.1 (widgets, controls, the Live Activity) and
  N6.2 (intents, Spotlight, the Focus filter) also need K3.6's
  several-accounts step (02 §4 step 14a: `StoreSignOut` and the
  account-change hub) and
  K3.7's `IntentInbox` with `InboxRequest.did`; N6.2's line "the sign-out
  clean-up (C-103)" becomes "the account-change clean-up (C-103,
  C-222, C-223)", and N6.1's Live Activity follows 21 §11.2's
  account rule.
- **C-218** is folded into 07's C-161, which 07's reconcile
  widened with this ruling's one addition (a unit an intent or the parser
  receives maps to a 07 unit id by identity). 00 records C-161 only;
  21 cites it.
- **§11.2 `show(_:accountDID:)`** updates only an activity whose
  `accountDID` is the one passed (`first(where:)`), never `.first`: an
  activity `end(except:)` just ended may still be listed, and another
  account's must end, never be retargeted.
- **C-224 Which intents speak C-85's line** (settled by the fold;
  00 C-85 named the dialog but no intent). `TrackerSnapshot.figuresInApp`
  is true when 25's `HealthGate.onGlanceSurfaces` is false for the
  tracker's link on this device; the snapshot writer sets it, and the
  facade reads it in or out of the app. The facade's `streak` then throws
  `IntentFailure.figuresInApp(name)`: `{name} shows its figures only in
  the app.`, so `GetStreakIntent` and `currentStreak` return no figure.
  `GetTodayProgressIntent` and `TodaySnippetIntent` count such a tracker
  by `glanceEntriesByTracker`, as the Today widget does, naming it without
  a figure. The logging intents (`LogValueIntent`, `MarkHabitDoneIntent`,
  `RateMoodIntent`, `LogWorkoutIntent`) speak only the value said, never a
  figure read back, so none speaks the line. Owners 21, 25.

Read against the web at `ddecb23` (PRs #163, #166 to #169): what a log is
after Phase 8 (`src/utils/units.js`, `figures.js`, `figureHelpers.js`,
`workout.js`, `fieldPrivacy.js`, `rowLocks.js`, `areas.js`, `homeModel.js`,
`goals.js`, `exportData.js`, `agentInstructions.js`, `trackerStore.js`'s
`logNumber`, `addRow` and `importWorkouts`) and the MCP server this spec
claims parity with (`mcp/src/server.js`, `atproto.js`, `units.js`,
`privacy.js`). Apple's Measurement parameter initializers and Foundation's
unit coefficients were checked in the DocC JSON
(`appintents/intentparameter`, `foundation/unitlength`, `unitmass`,
`unitvolume`, `unitspeed`, `unittemperature`). Vectors from
`<scratch>/spec21-23-write/v1.mjs`,
`v1b.mjs` and `v2.mjs` (Node 22, `TZ=Europe/London`, importing a
`git archive` of `ddecb23`'s `src/`), and `swift/conv.swift` (`swiftc`,
Swift 6.4.1, Linux) for Foundation's integers.

| Section | Change | Web source at HEAD |
|---|---|---|
| §0 | point 7: Phase 8 in one paragraph | CLAUDE.md "Units" to "Routes" |
| §3.5 | `TrackerSnapshot.unit` is the reader's unit; `dimension`, `entryMode`, `sport`; `FolderSnapshot.memberIDs`; `LoggedNumber`, `LoggedRow`; `logNumber(…unit:…)`, `logWorkout` | `utils/figures.js#figureUnit`, `units.js#measureOf`, `workout.js#isWorkout`, `storedSportOf`, `areas.js#areaMembers` |
| §3.6 (new) | units, workouts, private columns and areas in the facade; no Foundation conversion; the inbox; `IntentLogging` | `figures.js#displayToStoredNumber`, `measuredFigureStored`; `mcp/src/atproto.js#measuredUnit`, `refuseOtherUnit`; `fieldPrivacy.js#splitRow`, `privateInputLocks`, `PRIVATE_LOCK_WORDS`; `areas.js#isAreaFolder` |
| §6.1, §6.2, §6.3 | `WorkoutTrackerEntity`; `FolderEntity` is an area; the reader's unit in subtitles; sport symbols | `workout.js#SPORTS`, `WORKOUT_FALLBACK`; `areas.js#areaReading` |
| §7 | intent 17 `LogWorkoutIntent`; `unit` on intent 1; `IntentFailure`'s Phase 8 refusals; `IntentUnit` | `units.js#UNITS`, `unitWords`, `recogniseUnit`; `dataset.js#MOVING_ERROR` |
| §7.1 | the `unit` parameter, the dialog in the unit said, the vector table; the `Measurement` bullet rewritten | `figures.js`, `units.js`; `mcp/src/server.js` (`log`'s `unit`) |
| §7.9 | `LogRowIntent` units, moving time and private columns | `mcp/src/atproto.js#logRow`, `mcp/src/privacy.js` |
| §7.12 (new) | Log a workout: the intent, the service's order, the vector table | `workout.js#parseMoving`, `rowFigure`, `importFields`; `LogBodies.jsx#WorkoutBody`; `trackerPageLog.js` |
| §8, §9 | the 10th slot noted as contested; no row values or workout figures in a donation | — |
| §10.1, §10.3 (new) | the Today widget's area; figures on glance surfaces | `homeModel.js#dayWords`, `goals.js` (measured labels), `fieldPrivacy.js#privatePartsHold` |
| §12 | the Focus filter offers areas, applied through `areaMembers` | `areas.js` |
| §13 | the export's parts and its wait | `exportData.js#accountPartsHold`, `accountExportNote` |
| §15, §16, §17 | by-hand checks; open question 5; unverified points | — |

**Checked and unchanged.** `src/utils/checkin.js` and `scale.js` did not
change. `goals.js` changed only its labels (a measured goal reads in the
viewer's units), so `GetStreakIntent`'s count is unchanged. Time, list,
toggle, counter, rating, game and project logging are unchanged: only an
amount and a form's number column measure (07 `units.measureOf`). The
MCP's tool set is as §7 lists it (`log_row`'s private-column refusal and
`get_entries`' `privateFields` and public `route` are the only new
behaviours, both mirrored or out of scope here). Space trackers keep §16
question 1 as it was (a space is access control, not encryption;
`SPACE_COPY.notEncrypted`); a space tracker's form has no private column,
so §3.6's split never applies to it. #166 (granular scopes): a write the grant
doesn't cover answers `SCOPE_MISSING` to the drain, after the intent's
local write, so §3.5's "A write the server refuses later" stands. #167
(motion), #168 (legal pages) and #169 (docs) touch no intent.

**Not verified.** Everything in §17's Phase 8 bullet: `AppEnum` synonyms
in one utterance, raw values with spaces or a degree sign, a `String`
parameter's dictation of "52:10", and five SF Symbol names. Foundation's
coefficients on iOS itself (checked in Apple's DocC tables and in
swift-corelibs-foundation on Linux).

**Verification (adversarial), 2026-12-16.** A second agent checked 52
claims against the web at `HEAD` (`ddecb23`, read with `git show`) and
re-ran every vector with Node 22 under `TZ=Europe/London`. The vectors
came from its own scripts over a `git archive` of `src/`
(`spec21-23-verify/js/a.mjs` to `f.mjs`), plus `swiftc` 6.4.1 on Linux
for Foundation's integers.

What passed:

- All ten of §7.1's original rows and all six of §7.12's.
- 15 `parseMoving` forms, including `5:75`, `99:59:59` and `52 minutes and
  10 seconds`.
- The six workout presets' names and their column labels.
- `WORKOUT_FALLBACK`; `unitsForDimension("distance")`'s words;
  `isUnitOf`; the 19 unit ids.
- `MOVING_ERROR` and `PRIVATE_LOCK_WORDS`.
- `privateInputLocks`' `writable` and `loaded` rules; `workoutDayText`'s
  "Done"; `accountPartsHold` and `accountExportNote`.
- C-218's 4828020 and 680388; the MCP's `measuredUnit`,
  `refuseOtherUnit` and `refusePrivateColumn`.

The diff covers every in-scope web change; `onboardingPresets.js`'s
workout presets reach 21 only through §7.12's names.

Corrections made:

- The App Intents unit enum is `IntentUnit` in `Entities/AppEnums.swift`,
  not `MeasureUnit` in a new `Shared/` file. The old name shadowed 07's
  TrackerKit `MeasureUnit` in every file that imports TrackerKit.
- `WorkoutTrackerQuery` gets its own file in `Queries/` (00 §4).
- `TrackerSnapshot` gains `scale` (07 `figures.recordScale`).
  `resolveNumber` now takes the snapshot alone, since the widget process
  has no record to hand 07.
- The guardrail: the store's `logNumber` refuses a breach with
  `OkResult.refusal`. The adapter now speaks it (`Over the daily cap of
  31.07 mi`) instead of a "Logged" dialog, and a §7.1 row was added.
- A free-text tracker whose own unit 07 `recogniseUnit` reads as the said
  `IntentUnit` (its "litres" against `L`) no longer refuses the very unit
  it counts. A §7.1 row was added.
- `RateMoodIntent` passed no `unit:` to the new protocol member, which
  has no default, so it would not compile.
- The §15 workout check gave a heart rate to an intent with no
  heart-rate parameter. It now uses a private Distance, plus Swimming's
  `Swimming doesn’t keep elevation gain.`
- I-88's `{Tracker} doesn’t keep elevation.` is now `{Tracker}
  doesn’t keep {column}.`: `notOn` lower-cases the label, "Elevation
  gain".
- I-89 (b) cited a `rowLocks.lockedOnce` toast. The store's words
  are `trackerStore.js#unsavedPrivateWords`.
- §13's wait now names 05 `ExportData.accountPartsHold` and the private
  routes it also holds for (08 `fieldPrivacy.routeHold`).
- "For 00" now states that `logWorkout`'s missing inbox kind amends 00
  §3.17 and C-16, and that C-218 restates 07's C-161.
- A `---` straight after §10.3's last paragraph made it a setext
  heading. A blank line was added.

Still unverified: everything in §17's Phase 8 bullet; `IntentUnit` raw
values with a space, a slash or a degree sign as an `AppEnum`; and 09's
Swift names, since 09 is being written at the same time and is cited
here by JS name only.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Read with `git diff 2ac5180 9c1794f` (#177) and `git diff 3ecea517 7ad3c23e` (#176) on the web
files this spec cites. Seven moved: `scripts/preview/fixture.mjs` (both PRs, only behind the `pace`
and `library` variants; §15's `artboard` sample account is unchanged), `goals.js` (#177's `countFromDay`, `goalSeriesDays`; the
measured labels §10.3 quotes are unchanged), `trackerPageLog.js` (#177: a total counting from its
start counts from that day; §7.12 cites it for a workout's row only), `onboardingPresets.js` (#177:
day-stamped deadlines and the renamed reading presets; §7.12's workout names are unchanged),
`homeModel.js` and `trackerPage.js` (#177's pace clause, #176's library row words; `dayWords` and
`workoutRowWords`, which §10.3 cites, are byte-identical) and `trackerStore.js` (#177's goal-share
latch and a copied plan's start, #176's `syncLibraryCount` and `networkAccount`; `logNumber`,
`tapToggle`, `clearDay`, `addListEntry`, `addRow`, `startClock`, `stopClock` and `importWorkouts`
are byte-identical, and `grep -c 'noAccount()'` is still 55 at `9c1794f`, `3ecea517` and
`7ad3c23e`). None of #177 reaches an intent: the pace toward a goal is no figure a glance surface
or a dialog prints, and the goal engine the facade calls reads `countFrom` itself. #176's Books and
Films are connected number trackers (`library.js#libraryOf` reads the fixed connection;
`connection.js#hasConnection` is true), so the entity rules already leave them out; one bullet
says so.

| Section | Change | Rests on |
|---|---|---|
| Front matter | Update (2026-12-17, web `7ad3c23`): the spec follows the web at `7ad3c23` | this log |
| §3.5 | Update (2026-12-17, web `7ad3c23`): 55 guarded mutations at `7ad3c23`, as at `2ac5180` | `trackerStore.js` at `9c1794f`, `3ecea517`, `7ad3c23e` (`grep -c 'noAccount()'`: 55 each) |
| §6.1 | Update (2026-12-17, web `7ad3c23`): `NumberTrackerEntity`'s row says never Books or Films | §6.3 below |
| §6.3 | Update (2026-12-17, web `7ad3c23`): a bullet: Books and Films are connected, so `NumberTrackerQuery` and `HabitQuery` leave them out and no intent logs them; the sheet writes the other app's record, never an entry, and the count follows from the records read again after a save and at every load; they stay `TrackerEntity`s, subtitled "books" or "films", symbol `number` (no library on `TrackerSnapshot`); no new intent (D-31 names none) | `library.js` (`libraryOf`, `libraryConnection`, `LIBRARIES`' `many`), `trackerForm.js#pickLibrary` (`unit: lib.many`, `connection: libraryConnection(id)`), `oneTap.js` (`action: 'library'`, only through the sheet), `libraryStore.js` (`saveLibrary` reads again, `countAll` → `syncLibraryCount`), `trackerStore.js#syncAllConnections`, `decisions.md` D-31 |
| §7.1 | Update (2026-12-17, web `7ad3c23`): `IntentFailure.connected` is reached only by a stale id, since the queries leave connected trackers out | §6.3 |
| §7 | Reconcile (2026-12-17, web `7ad3c23`): `IntentFailure.connected` reads `{name} fills itself from another app, so it can’t be logged by hand.`, its apostrophe curled as the web's words have them (00 I-33's default) | 14 §11 item 4; `trackerPageLog.js#refusalFor` (`so there’s nothing to log by hand.`) |

### For 00 and the README

- No new Swift file, suite, ruling or owner question from 21, and no build-plan change.
- 21's own choice (§6.3), no question: `TrackerEntity.symbol(for:)` gives Books and Films the
  `number` symbol, since `TrackerSnapshot` has no library field. A later pass may add one (from
  14's `Library`) and the `book` and `film` SF Symbols, checked on a Mac as §17 does the sport
  symbols.
- README: S0.10's 21 item (Books and Films left out of the logging queries) is carried.

## Update log (2026-12-25: as built)

Built (README N6.1, N6.2, K3.7), and run on the simulator through App
Intents Testing; by voice, in Spotlight's own results, under a Focus, on a real
Lock Screen and with Handoff nothing has been tried. Corrected in place: §3.3,
§3.5, §7.2, §7.6, §7.9, §7.11, §9, §10.1, §11.3. The rest, where this spec and the
files differ:

| Section | As built |
|---|---|
| §3.1 | the one `AppShortcutsProvider` is in the app target, and has to be: one in the package gave no App Shortcuts (C-67) |
| §3.5 | `FolderSnapshot` has `reading`, already worded ("5 trackers and 1 challenge") |
| §7 | `IntentFailure.notLoaded`: "Your trackers haven’t loaded yet. Try again in a moment.", when a first load doesn't come back in 12 s |
| §7.1 | a number logged by an intent sets the day's value; it doesn't add to it |
| §7.4 | `StartTimerIntent.tracker` is optional: with none it takes the usual one (`usualTimer()`: the one running or last started here, else the only one) and otherwise asks which; starting the clock that already runs, with the same category or none said, leaves it running |
| §7.8 | a streak is said in its goal's own period: weeks for a weekly goal |
| §7 | `ExportDataIntent` is here too; whether it should run on a locked phone is I-116 |
| §8 | `ShortcutsLink` stands under Settings' last section, not in a row; the Siri tip shows once a device on Home, after the first yes or no ticked by hand |
| §10.1 | a tracker that isn't ticked in place wears its emoji on its tint. In a tinted or clear Home Screen and on the Lock Screen a picture is drawn by how solid it is, so there the emoji's light parts are drawn more solid than its dark ones, over a faint outline: a book keeps its pages and a black heart is still seen (`GlanceBox`, `WidgetGlanceTests.inTheSystemsColours`) |
| §10 | names, figures and a tracker's emoji are `.privacySensitive()`; the running time isn't. A challenge's widget reads its standings only while one is placed; nobody else on it is named |
| §10.2 | the timer control with no tracker chosen starts nothing |
| §11 | the activity has the `.small` family too (Smart Stack, CarPlay), with no Stop there; the island uses the bright colours, being black in either theme |

## Update log (2026-12-31: a tracker's own widget and the Log widget)

§10.4 and §10.5 are new, with 00's C-309 and I-141. Built and run on a Mac:
the package's `GlanceFigureTests` (the figures above, from the web's
`heroModel`, and the weeks, from the fixture's entries),
`WidgetSnapshotTests` and the app's `WidgetGlanceTests`, which draw both at
every family and text size. The bundle registers five widgets
(`TrackerWidgetsBundle.swift`: `TrackerWidget`, `QuickLogWidget`, then the
three there were).

Seen on the iPhone simulator's Home Screen, the sample account's snapshot
written by a Debug build launched with `-glance`: both widgets in the
system's gallery, the setup card choosing a tracker, a yes or no ticked in
the Log widget (the intent ran in the app, the snapshot was rewritten and
the widget reloaded), and a tracker widget's plus bringing the app forward
on that tracker's log sheet. The first drawing was corrected against what
was seen there: a small widget cut a long note, so a note is whole or
absent; a `Log` capsule `Link` did nothing in a small widget, so the action
is a button with an intent; the medium widget's empty half took the week.

Not tried: a real Home or Lock Screen on a device, where the App Group is a
signed one; the Lock Screen's three families anywhere but in the tests'
drawing; a tinted or clear Home Screen.
