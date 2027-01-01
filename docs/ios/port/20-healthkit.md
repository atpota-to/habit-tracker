# 20 · HealthKit: two-way sync between Apple Health and trackers

Port target: iOS 27.0 deployment target, Xcode 27 (Swift 6.4, iOS 27 SDK), Swift 6
language mode. Researched 2026-10-20 against Apple's developer documentation (the
DocC JSON behind developer.apple.com), the iOS 26.x / 27 / 27.2 release notes, the
WWDC24/25/26 session pages, the App Review Guidelines and the HIG. Sources are at the
end.

Follows the web at `7ad3c23` (main after #177, P9.2 and P9.3, and #176, P10 Books and Films; the
update log at the end says what each needed here).

**How far back Apple Health is read and copied is 26's** (`26-health-history.md`, 2026-12-26, I-105),
which is binding over this spec: the first day of a tracker's range, the list of past workouts, and the
job that reads, copies and sends the past. The sentences below that it changed say so.

Tags used throughout:

- **[27]**: new in the iOS 27 SDK. The doc page reads "iOS 27.0" or the iOS 27 release notes list it.
- **[26.x]**: added in iOS 26.0 through 26.6.
- **[old]**: iOS 18 or earlier. Verified as current (not deprecated) in today's docs.
- **[unverified]**: not confirmed in a primary source. Check it on a device before relying on it.

---

## 0. Summary

1. **Authorization changed in iOS 27.** After the type list, people now see a second
   screen that grants a recent window of history or the full history
   (`earliestAuthorizedSampleDate(for:)` **[27]**). Your app can see when access is limited to a
   window. It still can't tell "denied" apart from "full". Never read a missing day as zero.
2. **Use the Swift-concurrency query descriptors for everything.**
   `HKStatisticsCollectionQueryDescriptor` gives daily buckets for quantity types,
   `HKSampleQueryDescriptor` gives raw samples (sleep, mindful, mood, workouts, blood pressure) and
   `HKAnchoredObjectQueryDescriptor` gives the change feed, deletions included. `HKObserverQuery` with
   `enableBackgroundDelivery` wakes the app. All of these are **[old]** and unchanged in iOS 27.
3. **Make writes idempotent.** Every sample we save carries `HKMetadataKeySyncIdentifier`, which is
   derived from the AT-URI of the entry or the tracker-day. It also carries a
   `HKMetadataKeySyncVersion`: the save time in ms, because entry records keep their `createdAt` across
   edits and have no `updatedAt` (§6.1). Re-saving with a greater version replaces the earlier sample, so
   retries, two devices and re-syncs never duplicate. `HKDeletedObject.metadata` keeps those two keys,
   so a deletion in Apple Health maps back to our record.
4. **Echo loops can't happen by construction.** We only ever write *user-originated* input
   to Health. A value computed from Health is never written back. Every entry derived from Health is
   `auto: true`, and `auto` entries are never mirrored back to Health. Event substrates skip samples
   tagged with their own tracker URI when importing.
5. **Each tracker link has one of three directions:** `read` (Health → tracker), `write` (tracker →
   Health) or `both` (Health is the ledger: in-app input is written to Health and the tracker
   value is re-derived from Health). The mapping table is in §9.
6. **Privacy is the biggest risk, more than any API.** Tracker data lives on a world-readable PDS
   and goes out on the firehose. Apple's rules forbid disclosing HealthKit data to third parties
   without express permission. I recommend this default: Health-derived values stay **on the
   device** as an overlay, and they are published to the PDS only after explicit per-tracker consent.
   Sensitive types get a space or stay on the device. See §8. The owner has since decided it (I-12,
   specified in 25, which supersedes this default).
7. **A workout from Apple Health becomes one row of a workout tracker, built the way a file
   import builds it** (web Phase 8, D-28; §7.6). The tracker is a form with `entryMode: 'workout'`.
   The `HKWorkout`, its statistics and its route are passed to the same pure functions the web's
   GPX and FIT import uses: 09 `WorkoutRoute.importRkey`, `importTimes`, `sameWorkout`,
   `storedRoute` and `Workout.importFields` (09 §2.6.6). Copies are written through 02
   `importWorkouts`. They stay on the device until the person copies them (25). The route is read
   only while the tracker's routes are on, and the full track is never kept. Heart rate read from
   Apple Health never leaves the device by default (I-81).
8. **Measured trackers store base units** (D-24, D-25; §5.2). A distance, weight or water figure
   read from Health is read in its dimension's base unit and stored at the fixed scale. The viewer's
   system and the owner's pin decide only how it prints. No unit is chosen at link time.

---

## 1. What's new and what changed

### iOS 27 (verified against the docs and the iOS 27 release notes)

| API | Notes |
|---|---|
| **Limited or full history** in the permission flow | Release note 172310874: "Updated HealthKit permissions flow now lets users grant apps access to limited history or full history." The HealthKit docs: "After people review data type access, a second screen prompts them to choose how much historical data to grant your app, either a recent limited window or their full history." Time-bound authorization "applies only to sample types." |
| `HKHealthStore.earliestAuthorizedSampleDate(for:) async throws -> [HKObjectType: Date]` and the completion form `getEarliestAuthorizedSampleDate(for:completion:)` | Returns entries only for types with *limited* access. "Your app can't distinguish between denied and full access; limited authorization is the only state your app can identify, by design." HealthKit compares the boundary with the sample's **end** date. "Treat all data before that date as unknown — not an absence of data." |
| `HKQuantityTypeIdentifier.heartRateVariabilityRMSSD` | A new HRV measure. It isn't interchangeable with `heartRateVariabilitySDNN`. The doc page has no unit text yet. Presumably it takes time units (ms) **[unverified]**. |
| `HKCategoryTypeIdentifier.menopausalState` with `HKCategoryValueMenopausalState` (`.menopause`, `.perimenopause`, `.none`) | A point-in-time sample: **start date must equal end date** or the save fails. `.none` is a confirmed "neither", not missing data. Read/write. |
| `HKCategoryTypeIdentifier.bleedingAfterMenopause` | Interval samples valued by `HKCategoryValueVaginalBleeding`. Read/write. |
| Workout zones: `HKWorkoutZoneGroup`, `HKWorkoutZoneConfiguration`, `HKWorkout.zoneGroupsByType`, `HKHealthStore.preferredWorkoutZoneConfiguration(for:)`, `HKWorkoutBuilder.setCustomZoneConfiguration(_:for:)`/`zoneConfiguration(for:)`/`zoneGroup(for:)`, live updates through `HKLiveWorkoutBuilderDelegate` (`didUpdateWorkoutZone`) | Heart-rate and cycling-power zones, with time in zone computed by HealthKit (WWDC26 "Deliver workout insights with HealthKit workout zones"). Not stored: a workout tracker's columns are fixed (D-28, 09 `workout.WORKOUT_FIELDS`), with no columns of its own, so time in zone can't go on a row. At most a reading on this device; out of v1 (§7.6). |

**A regression report to plan around [unverified, open].** A developer forum thread
(838450) reports that on iOS 27 `HKStatisticsCollectionQueryDescriptor` returns empty buckets
for some date ranges, while `HKStatisticsQueryDescriptor` over the same bucket is correct. Other
developers confirm it (CardioBot's author among them). Apple hasn't replied. Mitigation (§5.2):
for the recent reconcile window, compute each day with a per-day `HKStatisticsQueryDescriptor`.
Use the collection query only for long history imports, and treat a nil bucket as unknown, never 0.

### iOS 26.x (still valid on 27)

- **26.0, medications (read-only):** `HKUserAnnotatedMedicationQueryDescriptor` and the `HKMedicationDoseEvent`
  sample (`logStatus`: `.taken`/`.skipped`/…). The release notes say "available for reading". Medications use
  per-object authorization through `HKObjectType.userAnnotatedMedicationType()`. Authorizing a medication also
  grants its doses (WWDC25 session 321). `HKMedicationDoseEvent` has no public initializer, so this data can
  only go Health → tracker.
- **26.0:** `HKWorkoutSession` and `HKLiveWorkoutBuilder` run on iPhone, and `recoverActiveWorkoutSession(completion:)`.
  A time-tracker clock can optionally drive a live workout session.
- **26.1:** the permission sheet shows **one Blood Pressure switch**. "The API is unchanged and apps should request
  for both types in code" (`bloodPressureSystolic` and `bloodPressureDiastolic`). The 26.1 notes also list as
  *fixed* a bug where a `.bloodPressure` `HKCorrelation` failed to save with `errorInvalidArgument` if it didn't
  hold exactly one systolic and one diastolic sample. That's a bug fix, not a new rule. We still write exactly one
  of each, which is what the `HKCorrelation` page describes ("Blood pressure correlations always include two
  quantity samples").
- **26.2:** `HKCategoryTypeIdentifier.hypertensionEvent`, read-only notifications from Apple Watch.
- **26.4:** `HKHealthStore.HKUserPreferencesDidChangeMessage`, a typed `NotificationCenter.MainActorMessage`
  for preferred-unit changes. It's a typed alternative to observing the `HKUserPreferencesDidChange` name, which
  is still documented and not deprecated. (DocC lists it at iOS 26.4. The 26.4 release notes have no HealthKit section.)
- **26.6:** the permission screen now appears for BP types, and temporally weighted averages
  (resting HR, for example) no longer come out inflated when samples overlap.

### Deprecations to avoid (verified as deprecated in the current docs)

| Deprecated | Use instead |
|---|---|
| Every `HKWorkout(activityType:start:end:…)` initializer | `HKWorkoutBuilder` (`beginCollection(at:)` → `addMetadata(_:)` → `endCollection(at:)` → `finishWorkout()`) |
| `HKWorkout.totalEnergyBurned` / `.totalDistance` / `.totalFlightsClimbed` / `.totalSwimmingStrokeCount` | `workout.statistics(for: HKQuantityType(...))` / `allStatistics` |
| `HKCategoryValueMenstrualFlow` (deprecated since iOS 18) | `HKCategoryValueVaginalBleeding` for `menstrualFlow` and the bleeding types |
| `HKStatisticsOptions.discreteMostRecent` | `.mostRecent` |
| `HKQuery.predicateForCategorySamples(with:value:)` (DocC: deprecated in **iOS 27.2**, so the warning appears with the 27.2 SDK) | `HKCategoryValuePredicateProviding` (iOS 16): `predicateForSamples(_:value:)`, which DocC names as the replacement, or `predicateForSamples(equalTo:)`, for example `HKCategoryValueSleepAnalysis.predicateForSamples(equalTo:)` |
| `HKHealthStore.add(_:to:completion:)`, `start(_:)`/`end(_:)` sessions, `splitTotalEnergy`, `dateOfBirth()` | Builder APIs and `dateOfBirthComponents()` |
| `HKCategoryValueSleepAnalysis.asleep` | `.asleepUnspecified`/`.asleepCore`/`.asleepDeep`/`.asleepREM`, and `allAsleepValues` |

---

## 2. Project setup

### Capability and entitlements

In Xcode, add the HealthKit capability to the app target. Leave "Clinical Health Records"
unchecked: App Review "may reject" apps that enable it without using it. Then add Background Delivery. The resulting
`.entitlements`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <!-- Lets the app ask for Health authorization (iOS 8+). -->
    <key>com.apple.developer.healthkit</key>
    <true/>
    <!-- Extra-sensitive types (e.g. "health-records"). Empty: we need none. -->
    <key>com.apple.developer.healthkit.access</key>
    <array/>
    <!-- Required since iOS 15, or enableBackgroundDelivery fails with errorAuthorizationDenied. -->
    <key>com.apple.developer.healthkit.background-delivery</key>
    <true/>
</dict>
</plist>
```

If a widget or App Intents extension also reads Health, give it the same `com.apple.developer.healthkit`
entitlement. Extensions authorize through the host app (`handleAuthorizationForExtension`).

### Info.plist

```xml
<!-- Required, or the app crashes when it requests authorization. Copy follows the HIG: say "Apple Health", never "HealthKit". -->
<key>NSHealthShareUsageDescription</key>
<string>Reads the Apple Health data you link to a tracker, such as steps or sleep, so that tracker fills in on its own.</string>
<key>NSHealthUpdateUsageDescription</key>
<string>Saves what you log in a linked tracker, such as water or mood, to Apple Health.</string>

<!-- Optional daily reconcile when observer deliveries are throttled (see §5.5). -->
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array><string>app.ethogram.health-refresh</string></array>
<key>UIBackgroundModes</key>
<array><string>fetch</string></array>
```

When you enable the capability, Xcode adds `healthkit` to `UIRequiredDeviceCapabilities`.
**Remove it.** Health is an optional feature here, and keeping the key blocks installs on devices
without HealthKit. Gate the feature at runtime with `HKHealthStore.isHealthDataAvailable()`. That is true
on iPhone and on iPad (iPadOS 17+), and false on a Mac running the iPad app.

### Where the code lives (Swift 6 and default isolation)

New Xcode app targets default to `MainActor` isolation (SE-0466 build setting). Put the HealthKit glue
in a separate target or local package that keeps the default `nonisolated` behavior, or mark the types
`nonisolated`. Then HealthKit's background-queue callbacks never pick up an inferred `@MainActor`.
Keep all mapping logic pure and free of HealthKit (day keys, rating ↔ valence, interval union,
reconcile diff) inside TrackerKit, so it builds and is tested on Linux (§11).

---

## 3. Concurrency facts (Swift 6)

The "Conforms To" sections of today's docs give these conformances:

| Sendable | **Not** Sendable |
|---|---|
| `HKHealthStore`, `HKObject`/`HKSample`/`HKQuantitySample`/`HKCategorySample`/`HKWorkout`/`HKStateOfMind`, `HKDeletedObject`, `HKQuantity`, `HKUnit`, `HKQueryAnchor`, `HKStatistics`, `HKStatisticsCollection`, `HKSource`, `HKDevice`, `HKObjectType` and subclasses, `HKQueryDescriptor`, `HKObserverQuery`, `HKWorkoutBuilder`, `HKSamplePredicate`, `HKSampleQueryDescriptor`, `HKAnchoredObjectQueryDescriptor` | `HKStatisticsCollectionQueryDescriptor` and `HKStatisticsQueryDescriptor` (create each and run it inside one function), `HKActivitySummaryQueryDescriptor` and `HKUserAnnotatedMedicationQueryDescriptor` (same rule), `HKWorkoutConfiguration` (create it right before the builder), metadata `[String: Any]`, and **`HKObserverQueryCompletionHandler`**, which is imported as plain `() -> Void` |

Pitfalls, with fixes:

- **The observer completion handler isn't Sendable.** The update handler itself is `@Sendable`, but the
  `completionHandler` it receives is `HKObserverQueryCompletionHandler = () -> Void`. Capturing it in a
  `Task {}` is an error in Swift 6 mode (region isolation: "passing closure as a 'sending' parameter risks
  causing data races", reproduced with Swift 6.4.1 on a mock of the same signature). Box it (`ObserverAck` in
  §5.4). That it may be called from any thread is assumed: the docs name no thread requirement **[unverified]**.
- **Every HealthKit callback runs on a background queue.** That includes
  `.healthDataAccessRequest`'s completion, which "HealthKit calls … on a background queue". Apple's
  sample code mutates `@State` right inside that closure. Under Swift 6 that is a main-actor isolation
  error, so hop with `Task { @MainActor in … }`.
- **Non-Sendable query descriptors.** Calling `result(for:)` on `HKStatisticsCollectionQueryDescriptor` or
  `HKStatisticsQueryDescriptor` from inside an actor compiles, because the local is in a disconnected region
  and is used once (checked on a Linux mock with the SDK's conformances, both with the default nonisolated
  isolation and with `-default-isolation MainActor` plus `NonisolatedNonsendingByDefault`). Don't store one in
  actor state or pass it between tasks.
- **Metadata dictionaries.** Build `[String: Any]` inline at the call site. Region isolation then lets you
  pass it to `HKWorkoutBuilder.addMetadata(_:) async`. Never keep one in shared state.
- **Actor reentrancy.** An observer wake and a foreground sync can interleave on the same actor. The design
  makes every step idempotent: anchored changes only mark days dirty, and those days are recomputed from
  Health and diffed. Interleaving therefore can't double-count. Two interleaved drains of one type can both
  start from the same saved anchor (it's committed only after processing, §5.4), so a batch may be processed
  twice and an older anchor may be committed last. Both cases only replay idempotent work.

---

## 4. Authorization

### Rules that shape the UX

- Ask **only when the person links a tracker**, and only for that tracker's types. The HIG says: "Request
  access to health data only when you need it". It also says: "people can change the permissions
  they grant, so your app needs to make a request every time it needs access."
- `authorizationStatus(for:)` reports **share** (write) status only: `.notDetermined` /
  `.sharingDenied` / `.sharingAuthorized`. Read denial is invisible. A denied read looks like a store
  holding only our own samples.
- `statusForAuthorizationRequest(toShare:read:) async throws -> HKAuthorizationRequestStatus` reports
  whether a sheet *would* appear (`.shouldRequest`/`.unnecessary`).
- **[27]** After requesting, call `earliestAuthorizedSampleDate(for:)`. Clamp every backfill to the returned
  date. Show the reading honestly (for example "Apple Health shares data from 21 Sep with this app") and
  never record or delete entries before that date.
- No public URL opens our app's Health permissions. A developer has asked for one (forum 842499).
  `UIApplication.openSettingsURLString` opens our own settings, which have no Health section. In copy,
  point to "Settings › Privacy & Security › Health".
- HIG: "Avoid adding custom screens that replicate the standard permission screen", and "Manage
  health data sharing solely through the system's privacy settings." A per-tracker *link* screen is fine
  (it's app functionality). Fake permission toggles are not.

### Type catalog (stable ids for the lexicon, HealthKit types for the app)

```swift
import HealthKit

/// Stable ids for a tracker's Health link. We store these, never Apple's raw identifiers,
/// so the lexicon and the web client don't depend on HealthKit.
nonisolated enum HealthMetric: String, CaseIterable, Codable, Sendable {
    case steps, walkingRunningDistance, activeEnergy, exerciseMinutes, standHours, flightsClimbed
    case bodyMass, bodyFat, restingHeartRate, hrvSDNN, hrvRMSSD, bloodPressure
    case water, caffeine, alcoholicDrinks, mindfulSession, sleep, workout, stateOfMind
    case menstrualFlow, menopausalState, toothbrushing

    /// Types to read. Blood pressure reads its two quantity types (iOS 26.1: request both in code).
    var readTypes: [HKObjectType] {
        switch self {
        case .steps:                  return [HKQuantityType(.stepCount)]
        case .walkingRunningDistance: return [HKQuantityType(.distanceWalkingRunning)]
        case .activeEnergy:           return [HKQuantityType(.activeEnergyBurned)]
        case .exerciseMinutes:        return [HKQuantityType(.appleExerciseTime)]
        case .standHours:             return [HKCategoryType(.appleStandHour)]
        case .flightsClimbed:         return [HKQuantityType(.flightsClimbed)]
        case .bodyMass:               return [HKQuantityType(.bodyMass)]
        case .bodyFat:                return [HKQuantityType(.bodyFatPercentage)]
        case .restingHeartRate:       return [HKQuantityType(.restingHeartRate)]
        case .hrvSDNN:                return [HKQuantityType(.heartRateVariabilitySDNN)]
        case .hrvRMSSD:               return [HKQuantityType(.heartRateVariabilityRMSSD)]   // iOS 27
        case .bloodPressure:          return [HKQuantityType(.bloodPressureSystolic),
                                              HKQuantityType(.bloodPressureDiastolic)]
        case .water:                  return [HKQuantityType(.dietaryWater)]
        case .caffeine:               return [HKQuantityType(.dietaryCaffeine)]
        case .alcoholicDrinks:        return [HKQuantityType(.numberOfAlcoholicBeverages)]
        case .mindfulSession:         return [HKCategoryType(.mindfulSession)]
        case .sleep:                  return [HKCategoryType(.sleepAnalysis)]
        case .workout:                return [HKObjectType.workoutType()]
        case .stateOfMind:            return [HKObjectType.stateOfMindType()]                // iOS 18
        case .menstrualFlow:          return [HKCategoryType(.menstrualFlow)]
        case .menopausalState:        return [HKCategoryType(.menopausalState)]              // iOS 27
        case .toothbrushing:          return [HKCategoryType(.toothbrushingEvent)]
        }
    }

    /// Types we may write. Empty means Health → tracker only: the value is measured by a
    /// device or computed by Apple, and writing it would duplicate or fabricate data
    /// (App Review 5.1.3(ii): no false or inaccurate data in HealthKit).
    var shareTypes: [HKSampleType] {
        switch self {
        case .steps, .walkingRunningDistance, .activeEnergy, .exerciseMinutes, .standHours,
             .flightsClimbed, .restingHeartRate, .hrvSDNN, .hrvRMSSD, .sleep:
            return []
        default:
            return readTypes.compactMap { $0 as? HKSampleType }
        }
    }
}
```

**Where it lives** (00 §4.1, reconcile 2026-12-17). The sketch is one enum; the code splits it.
TrackerKit `Util/Health/HealthMetric.swift` declares `HealthMetric: String, CaseIterable, Codable,
Sendable` (the ids above, no HealthKit) with `isWritable`, which is `shareTypes` as a case list:
false for the ten read-only cases above, true for the rest (and 00 §4.1's default aggregation and
direction rules and 25's `HealthMapping`). The app's `HealthMetric+HealthKit.swift` adds `readTypes`
and `shareTypes` as a `nonisolated extension HealthMetric`: the app target is MainActor by default
(00 §6.1), and the `HealthSync` actor reads them. The lens keeps `HealthLink.metric` a `String` (K1.2, built), so
an id this build doesn't know round-trips untouched; a reader parses it with
`HealthMetric(rawValue:)`, and an unknown id links nothing on this device.

**`workout` on a workout tracker** (§7.6) is a link with direction `read` only: a row logged by
hand has no start time, so writing it to Health would mean making up times (5.1.3(ii)). The
`.workout` share type is used only by a time tracker's mapped categories (§6.5). A workout
tracker reads more than `workoutType()`, and what it reads depends on the tracker:

| Read type | Asked for when |
|---|---|
| `HKObjectType.workoutType()` | always |
| the sport's distance type (§7.6's sport table) | `distance` is on |
| `HKQuantityType(.activeEnergyBurned)` | `calories` is on |
| `HKQuantityType(.cyclingCadence)` **[unverified]** | a ride with `cadence` on |
| `HKQuantityType(.heartRate)` **[unverified]** | `hr` or `hrMax` is on (I-81: still device only) |
| `HKSeriesType.workoutRoute()` **[unverified]** | the tracker's routes are on (`routes.visibility` set) |

Whether `HKWorkout.statistics(for:)` returns figures for a type the app has no read permission
for is **[unverified]**, so the request names each type a turned-on column needs. Turning a
column or routes on later asks again for that type alone, at that moment (the HIG's "only when
you need it").

### Requesting: async API

```swift
import HealthKit
import Synchronization

actor HealthSync {
    static let shared = HealthSync()

    /// One long-lived store per app (Apple: "You need only a single HealthKit store per app").
    nonisolated let store = HKHealthStore()
    nonisolated let observer = Mutex<HKObserverQuery?>(nil)
    var anchors: [String: HKQueryAnchor]
    let anchorStore: AnchorStore

    init(anchorStore: AnchorStore = .default) {
        self.anchorStore = anchorStore
        self.anchors = anchorStore.load()
    }

    // The direction is TrackerKit's `HealthLinkDirection` (read, write, both: §10's lens, 00 §5).

    /// Ask for exactly what one tracker link needs. Throws if Health is unavailable. Missing
    /// NSHealth*UsageDescription strings crash the app instead ("You must set the usage keys,
    /// or your app crashes"). A denial doesn't throw: a denied read is undetectable.
    func requestAccess(for metric: HealthMetric, direction: HealthLinkDirection) async throws -> [HKObjectType: Date] {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthSyncError.unavailable }
        let read: Set<HKObjectType> = direction == .write ? [] : Set(metric.readTypes)
        // A write-only link still reads its own samples back (to see deletions); no extra read type needed.
        let share: Set<HKSampleType> = direction == .read ? [] : Set(metric.shareTypes)
        // The UI never offers write/both for a metric with no share types (steps, sleep, …).
        guard !(read.isEmpty && share.isEmpty) else { throw HealthSyncError.notWritable }
        try await store.requestAuthorization(toShare: share, read: read)
        // iOS 27: non-empty only for types the person limited to a recent window.
        return (try? await store.earliestAuthorizedSampleDate(for: read)) ?? [:]
    }

    func canWrite(_ metric: HealthMetric) -> Bool {
        // Guard the empty case: allSatisfy on [] is true, which would report steps or sleep as writable.
        !metric.shareTypes.isEmpty
            && metric.shareTypes.allSatisfy { store.authorizationStatus(for: $0) == .sharingAuthorized }
    }
}

enum HealthSyncError: Error, Sendable { case unavailable, notWritable, notQuantity }
```

`requestAuthorization(toShare:read:) async throws` has been on iOS since 15.0. On iPad with several
windows, set `store.authorizationViewControllerPresenter` if the sheet must attach to a particular scene.

### Requesting: SwiftUI modifier

`healthDataAccessRequest(store:shareTypes:readTypes:trigger:completion:)` has been available since iOS 17 **[old]**.
Apple: "only available if you import both SwiftUI and HealthKitUI." The `trigger` must be a `@State`
value, and every change triggers a request. The declaration is
`@preconcurrency nonisolated func healthDataAccessRequest(store: HKHealthStore, shareTypes: Set<HKSampleType>, readTypes: Set<HKObjectType>? = nil, trigger: some Equatable, completion: @escaping @Sendable (Result<Bool, any Error>) -> Void) -> some View`.

```swift
import SwiftUI
import HealthKit
import HealthKitUI

struct LinkHealthButton: View {
    let metric: HealthMetric
    let direction: HealthLinkDirection
    let onFinish: @MainActor @Sendable (Bool) -> Void

    @State private var trigger = false

    var body: some View {
        Button("Link Apple Health") { trigger.toggle() }
            .disabled(!HKHealthStore.isHealthDataAvailable())
            .healthDataAccessRequest(
                store: HealthSync.shared.store,
                shareTypes: direction == .read ? [] : Set(metric.shareTypes),
                readTypes: direction == .write ? [] : Set(metric.readTypes),
                trigger: trigger
            ) { [onFinish] result in
                // HealthKit calls this on a background queue: hop before touching UI state.
                let finished = (try? result.get()) ?? false
                Task { @MainActor in onFinish(finished) }
            }
    }
}
```

`true` here means the request completed. It does **not** mean the person granted anything.
Medications need the per-object variant:
`.healthDataAccessRequest(store:objectType: HKObjectType.userAnnotatedMedicationType(), predicate: nil, trigger:completion:)`.

---

## 5. Reading

### 5.1 Local-day buckets

The web app buckets every datapoint into a **local civil day** `YYYY-MM-DD` (`entry.date`). Do the same:

```swift
import Foundation

nonisolated enum LocalDay {
    /// "YYYY-MM-DD" in the given calendar's time zone (the entry.date format).
    static func key(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
```

- Daily intervals come from `DateComponents(day: 1)` anchored at `calendar.startOfDay(for:)`. They follow
  the calendar, so 23-hour and 25-hour DST days come out right.
- HealthKit buckets in the **device's current time zone at query time**. After travel, old buckets shift.
  The web `connection` sync has the same property. Limit forward reconciles to a recent window (7 days) and
  make history imports additive only. Raw samples can carry `HKMetadataKeyTimeZone`, and we stamp it on
  every sample we write.
- **Sessions** (time, mindful, workouts) belong wholly to their `startedAt` local day, matching the
  time-substrate rule. **Sleep** is the exception. It uses a night window that ends on the wake day (§5.3).

### 5.2 Daily values for quantity types

```swift
import HealthKit

nonisolated struct DayValue: Sendable, Equatable {
    let day: String      // local civil day
    let value: Double    // in the link's HKUnit
}

/// TrackerKit's `HealthAggregation` (§10's lens: sum, mean, latest, min, max, count, any) with the
/// app's HealthKit half. `count` and `any` are the daily values of category and sample types (stand
/// hours, toothbrushing, "Meditated today?", "Worked out today?": §9); no statistics option
/// computes them, so they read nil here and §5.3's sample queries count them. `nonisolated`: in the
/// MainActor-default app target (00 §6.1) a plain extension's members can't be read from the actor.
nonisolated extension HealthAggregation {
    /// You can't combine a cumulative option with discrete ones in one query.
    var statisticsOptions: HKStatisticsOptions? {
        switch self {
        case .sum:    return .cumulativeSum      // cumulative types only
        case .mean:   return .discreteAverage    // discrete types only
        case .latest: return .mostRecent
        case .min:    return .discreteMin
        case .max:    return .discreteMax
        case .count, .any: return nil
        }
    }

    func quantity(in s: HKStatistics) -> HKQuantity? {
        switch self {
        case .sum:    return s.sumQuantity()
        case .mean:   return s.averageQuantity()
        case .latest: return s.mostRecentQuantity()
        case .min:    return s.minimumQuantity()
        case .max:    return s.maximumQuantity()
        case .count, .any: return nil
        }
    }
}

extension HealthSync {
    /// One value per local day in [first, last]. HealthKit merges overlapping sources
    /// (iPhone and Watch steps, for example) before summing. Days without data are absent, never 0.
    func dailyValues(_ type: HKQuantityType,
                     unit: HKUnit,
                     aggregation: HealthAggregation,
                     first: Date, last: Date,
                     excludingOwnSamples: Bool = false,
                     calendar: Calendar = .autoupdatingCurrent) async throws -> [DayValue] {
        // Never an empty answer for a count or an any: absent days would read as deletions (§7.3).
        guard let options = aggregation.statisticsOptions else { throw HealthSyncError.notQuantity }
        let start = calendar.startOfDay(for: first)
        guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) else { return [] }

        var predicate: NSPredicate = HKQuery.predicateForSamples(withStart: start, end: end)
        // By source: this drops *every* sample this app wrote (contributions and preset taps alike).
        if excludingOwnSamples {
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                predicate,
                NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: HKSource.default())),
            ])
        }

        // Not Sendable: build it and run it in this scope only.
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: predicate),
            options: options,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: store)

        return collection.statistics().compactMap { stats in
            guard let q = aggregation.quantity(in: stats) else { return nil }
            return DayValue(day: LocalDay.key(stats.startDate, calendar: calendar), value: q.doubleValue(for: unit))
        }
    }

    /// One day at a time. As built it only stands in when the collection says nothing: it counts a
    /// sample across midnight whole, on both days (1,000 and 1,000), where the collection shares it
    /// out (750 and 250). Seen on iOS 27.2, 2026-12-24.
    func dayValue(_ type: HKQuantityType, unit: HKUnit, aggregation: HealthAggregation,
                  on day: Date, calendar: Calendar = .autoupdatingCurrent) async throws -> Double? {
        guard let options = aggregation.statisticsOptions else { throw HealthSyncError.notQuantity }
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
            options: options)
        return try await descriptor.result(for: store).flatMap { aggregation.quantity(in: $0)?.doubleValue(for: unit) }
    }
}
```

**Converting to a tracker value (units, D-24 and D-25).** Store with 01 `toStored(_:scale:)` (JS
`scale.toStored`, `Math.round(value * 10^scale)`, ties toward +∞), never with Swift's
`.rounded()`, which rounds ties away from zero (−2.5 → −3; JS gives −2). A measured figure goes
through 07 `Units.baseToStored(_:_:)`, the same rounding at the measure's scale, nil when not
finite (C-161). How the value is read depends on whether the tracker measures:

- **A tracker that measures** (07: a number amount, `inputMethod: 'value'`, or a form's number
  column, with a `dimension`) stores its dimension's base unit at the fixed scale (07
  `units.DIMENSIONS`). Read HealthKit in that base unit's `HKUnit` (C-161: `meter()`, `gram()`,
  `literUnit(with: .milli)`, `degreeCelsius()`, `meter().unitDivided(by: .second())`) and store the
  result with `Units.baseToStored`. No unit is chosen at link time, and `preferredUnits(for:)` is no
  longer read for storage. How a figure prints is the viewer's system (`preferences.units`, else the
  device's region) and the owner's pin (`unitOverride`, display only, read only by the owner),
  through 07's figures. A Health figure prints exactly as a hand-logged one does. 07
  `measureRecord.cleanMeasure` keeps a number tracker's measure only while it's an amount
  (`inputMethod` `value` or absent) with no `connection`, and a form's only on its number columns. A
  `health` key doesn't count as a connection, so a Health-linked tracker keeps its measure.
- **A type with no dimension** (steps, kcal, minutes, %, bpm, ms, mmHg, drinks, hours, mg) keeps a
  free-text unit and the scale in §9's table, and never gets a `dimension`.

| HealthKit type | Dimension | Read in | Stored (unit @ scale) | Example (JS `toStored`) |
|---|---|---|---|---|
| `.distanceWalkingRunning`, a workout's distance | distance | `meter()` | m @ 3 | 5230.4567 m → 5230457 |
| a workout's elevation (§7.6) | elevation | `meter()` | m @ 3 | 84.25 m → 84250 |
| `.bodyMass` | mass | `gram()` | g @ 1 | 71.4 kg → 71400 g → 714000; 71.43 kg → 714300 |
| `.dietaryWater` | volume | `literUnit(with: .milli)` | ml @ 1 | 250 mL → 2500 |
| `.dietaryCaffeine` | none: free-text `mg` | `gramUnit(with: .milli)` | mg @ 0 | 95 mg → 95 |
| `.bodyFatPercentage` | none: free-text `%` | `percent()`, then × 100 | % @ 1 | 0.234 → 23.4 → 234 |

Mass is read in grams, its dimension's base (C-161). `gram()` isn't in §6.2's verified list
**[unverified]**; `gramUnit(with: .kilo)`, which is, then × 1000 gives §11's integers too. Caffeine
is never measured as a mass. Mass's base is g @ 1, so 95 mg would store as 1 (0.1 g) and print as
0.1 g. 07 `units.recogniseUnit('mg')` returns null, so New tracker never offers it. A tracker set
up before units (a free-text `kg` with no `dimension`) still reads in the unit its `unit` names, at
its own scale. Its `scale` and unit lock once entries exist, because changing them would re-read
the stored integers. A measured tracker's `dimension` locks too (05 `trackerForm.locksFor`), but
the pin stays open. For body fat, multiply by 100 first: `HKUnit.percent()` is a 0–1 fraction.

`HKStatisticsCollectionQueryDescriptor.results(for:)` (the long-running form) is useful for a live
"today" readout while a screen is open. Cancel its `Task` to stop it.

### 5.3 Raw samples: sleep, mindful, mood, workouts, BP

The statistics queries accept **quantity types only**. Everything else goes through
`HKSampleQueryDescriptor(predicates:sortDescriptors:limit:)`. The predicate builders are `.categorySample(type:predicate:)`,
`.workout(_:)`, `.stateOfMind(_:)` **[old, iOS 18]**, `.correlation(type:predicate:)` and `.sample(type:predicate:)`.

**Sleep per night.** Count only asleep stages, take the **union** across sources so Watch,
iPhone and other apps never count twice, and attribute the night to the day you wake up. The
18:00 → 18:00 window is our convention **[unverified as Apple's Health-app rule]**:

```swift
extension HealthSync {
    /// Minutes asleep for the night ending on `day`: 18:00 the evening before to 18:00 on `day`.
    func minutesAsleep(nightEnding day: Date, calendar: Calendar = .autoupdatingCurrent) async throws -> Double {
        guard let windowEnd = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day),
              let windowStart = calendar.date(byAdding: .day, value: -1, to: windowEnd) else { return 0 }
        let window = DateInterval(start: windowStart, end: windowEnd)

        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd),
            HKCategoryValueSleepAnalysis.predicateForSamples(equalTo: HKCategoryValueSleepAnalysis.allAsleepValues),
        ])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await descriptor.result(for: store)

        let intervals = samples.compactMap { DateInterval(start: $0.startDate, end: $0.endDate).intersection(with: window) }
        return Intervals.unionDuration(intervals) / 60
    }
}

/// Pure, so it lives in TrackerKit and is tested on Linux.
nonisolated enum Intervals {
    static func unionDuration(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: DateInterval?
        for next in intervals.sorted(by: { $0.start < $1.start }) {
            if let c = current, next.start <= c.end {
                current = DateInterval(start: c.start, end: Swift.max(c.end, next.end))
            } else {
                if let c = current { total += c.duration }
                current = next
            }
        }
        if let c = current { total += c.duration }
        return total
    }
}
```

The union can over-count when a third-party app writes a looser "asleep" range than the Watch.
Offer a per-link source filter, for example Apple Watch only:
`HKQuery.predicateForObjects(withDeviceProperty: HKDevicePropertyKeyModel, allowedValues: ["Watch"])`.
Apple Watch writes `.awake` only between sleep samples, so never derive "time in bed" from stages.

**State of mind.** Each sample is an event (`kind` is `.dailyMood` or `.momentaryEmotion`, and `valence`
runs from −1 to 1). Filter the kind with `HKQuery.predicateForStatesOfMind(with: HKStateOfMind.Kind.dailyMood)`.
For a day: take the latest `dailyMood`, or the mean valence of `momentaryEmotion` samples.

**Blood pressure.** Query `.correlation(type: HKCorrelationType(.bloodPressure), predicate:)`, then read
`correlation.objects(for: HKQuantityType(.bloodPressureSystolic))` and the diastolic set. Use mmHg
(`HKUnit.millimeterOfMercury()`).

**Workouts.** `.workout(_:)` with `HKQuery.predicateForWorkouts(with: activityType)`
**[unverified]**, one query per sport a workout tracker reads. Its statistics, route and
the row they make are in §7.6.

**Activity rings.** If a tracker mirrors a ring, `HKActivitySummaryQueryDescriptor` returns per-day
`appleExerciseTime`, `appleStandHours` and `activeEnergyBurned` together with their goals. Read authorization:
`HKObjectType.activitySummaryType()`. HIG: never redraw Activity rings in our own ring style. Show the
numbers as tracker rows.

### 5.4 Change feed, observers and background delivery

The flow: `HKObserverQuery` fires ("something changed"), then `HKAnchoredObjectQueryDescriptor` drains
what was added and deleted since the saved anchor. From that we compute the dirty days, recompute those
days, diff them against the auto entries and enqueue outbox ops. Then we call the observer's completion
handler.

```swift
import HealthKit

/// HKObserverQueryCompletionHandler is imported as a plain () -> Void (not @Sendable).
/// The box only satisfies the Swift 6 checker. Calling it from another thread is assumed safe;
/// the docs don't state a thread requirement [unverified].
nonisolated struct ObserverAck: @unchecked Sendable {
    private let handler: HKObserverQueryCompletionHandler
    init(_ handler: @escaping HKObserverQueryCompletionHandler) { self.handler = handler }
    func callAsFunction() { handler() }
}

extension HealthSync {
    /// Synchronous on purpose: Apple says to set observers up in
    /// application(_:didFinishLaunchingWithOptions:), before HealthKit delivers, on every launch.
    nonisolated func startObservers() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let types = HealthLinkRegistry.linkedSampleTypes()   // local, synchronous read
        guard !types.isEmpty else { return }

        let query = HKObserverQuery(
            queryDescriptors: types.map { HKQueryDescriptor(sampleType: $0, predicate: nil) }
        ) { _, changedTypes, completionHandler, error in
            let ack = ObserverAck(completionHandler)
            // Call it on every path. Three missed acks and HealthKit stops waking us.
            guard error == nil else { ack(); return }
            Task {
                await HealthSync.shared.handleChanges(in: changedTypes ?? Set(types))
                ack()
            }
        }
        observer.withLock { current in
            if let current { store.stop(current) }
            current = query
        }
        store.execute(query)

        Task { await self.enableBackgroundDelivery(for: types) }
    }

    func enableBackgroundDelivery(for types: [HKSampleType]) async {
        for type in types {
            // iOS caps some types at .hourly (stepCount, for one) whatever we ask for.
            let frequency: HKUpdateFrequency = type is HKQuantityType ? .hourly : .immediate
            do { try await store.enableBackgroundDelivery(for: type, frequency: frequency) }
            catch { /* missing entitlement → errorAuthorizationDenied; log it, the foreground sync still works */ }
        }
    }

    func handleChanges(in types: Set<HKSampleType>) async {
        for type in types {
            do {
                let (changes, newAnchor) = try await drainChanges(for: type)
                await processChanges(type: type, changes: changes)   // dirty days → recompute → diff → outbox
                // Commit the anchor only once the outbox holds the ops. If the app is killed in
                // between, the next drain replays these changes instead of losing them.
                anchors[type.identifier] = newAnchor
                try anchorStore.save(anchors)
            } catch {
                // errorDatabaseInaccessible: device locked, Health store encrypted. The saved anchor
                // is untouched; retry on the next delivery or in the foreground.
            }
        }
    }

    struct Changes: Sendable {
        var added: [HKSample] = []
        var deleted: [HKDeletedObject] = []
    }

    /// Drains every change since the saved anchor, in batches, and returns the new anchor
    /// without saving it (the caller commits it after processing).
    /// (Apple's sample in "Running Queries with Swift Concurrency" loops
    /// `while (results.addedSamples != []) && (results.deletedObjects != [])`, which stops as soon as
    /// either list is empty; the stop condition here is "both empty".)
    /// With no saved anchor, the first drain returns the type's whole history (Apple: "Pass nil to
    /// receive all the matching samples"). As built the first anchor is made at link time, from the
    /// samples themselves: a query whose answer is empty gives the anchor of the start, not of the
    /// store's last row, so a type with nothing recent keeps no anchor until something changes.
    /// An anchor is committed only when what changed was carried through (`healthChanged` true;
    /// "What a change waits for", below).
    func drainChanges(for type: HKSampleType, batch: Int = 500) async throws -> (Changes, HKQueryAnchor?) {
        var changes = Changes()
        var anchor = anchors[type.identifier]
        while true {
            let descriptor = HKAnchoredObjectQueryDescriptor(
                predicates: [.sample(type: type, predicate: nil)],
                anchor: anchor,
                limit: batch)
            let result = try await descriptor.result(for: store)
            changes.added += result.addedSamples
            changes.deleted += result.deletedObjects
            anchor = result.newAnchor
            if result.addedSamples.isEmpty && result.deletedObjects.isEmpty { break }
        }
        return (changes, anchor)
    }

    func processChanges(type: HKSampleType, changes: Changes) async {
        // Sketch: added samples → dirty (tracker, startDate day) pairs; deleted objects → the event
        // entry whose rkey derives from deleted.uuid, or the recent window for number trackers.
        // Recompute those days, run TrackerKit.reconcile (§7.3) and enqueue the ops in the outbox.
    }

    /// The 7-day forward reconcile, used by the app-refresh safety net (§5.5) and on foreground.
    func reconcileRecentDays() async {
        // Sketch: for each linked tracker on this device, dayValue(...) per day → reconcile → outbox.
    }
}
```

**What a change waits for (C-328).** A wake gives about thirty seconds, and reading a
whole account with years of entries takes longer. So where Apple Health starts the app, the
account is bound and painted from this phone's copy and isn't read (02 §3.9,
`initialize(did:handle:reading:)`): that waits until the app comes into view.
`TrackerStore.healthNeedsAccount(metrics, ofRoutes:)` says whether the change has to have it
all the same. It doesn't where every tracker of this account's that syncs those types here is
in the store, still reads them, and was never agreed to be copied **from this phone** (its
receipt has no copy consent; the record isn't asked, which may have been changed elsewhere).
Its figures go on the overlay alone, and `healthChanged` answers true without the account once
they are **in the overlay's file** (`HealthOverlay.persist()`): the anchor moves, and nothing
says the change again. Anything else is read for first, and waits for the whole load as before:
a tracker that copies (§7.3, §7.6), one this phone's copy hasn't got, one that reads no more
(it may again, elsewhere), and an account with nothing saved here.

Anchors are `NSSecureCoding`. Persist them outside iCloud (§8). Keep them readable after first unlock,
because background deliveries arrive while the screen is locked:

```swift
import Foundation
import HealthKit

nonisolated struct AnchorStore: Sendable {
    let url: URL
    static let `default` = AnchorStore(url: URL.applicationSupportDirectory.appending(path: "health-anchors.plist"))

    func load() -> [String: HKQueryAnchor] {
        guard let data = try? Data(contentsOf: url),
              let raw = try? PropertyListDecoder().decode([String: Data].self, from: data) else { return [:] }
        return raw.compactMapValues { try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
    }

    func save(_ anchors: [String: HKQueryAnchor]) throws {
        let raw = try anchors.mapValues { try NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListEncoder().encode(raw).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }
}

nonisolated enum HealthLinkRegistry {
    private static let key = "health.linkedMetrics"
    static func linkedMetrics() -> Set<HealthMetric> {
        Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(HealthMetric.init(rawValue:)))
    }
    static func setLinkedMetrics(_ metrics: Set<HealthMetric>) {
        UserDefaults.standard.set(metrics.map(\.rawValue).sorted(), forKey: key)
    }
    static func linkedSampleTypes() -> [HKSampleType] {
        Array(Set(linkedMetrics().flatMap(\.readTypes).compactMap { $0 as? HKSampleType }))
    }
}
```

Wiring it into the SwiftUI app lifecycle:

```swift
import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        HealthSync.shared.startObservers()   // on every launch, background launches included
        return true
    }
}

@main
struct TrackerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some Scene {
        WindowGroup { RootView() }
            .backgroundTask(.appRefresh(HealthRefresh.id)) {   // §5.5
                await HealthSync.shared.reconcileRecentDays()
                HealthRefresh.schedule()
            }
    }
}
```

Facts to design around **[old]**:

- **The Simulator doesn't run background observer queries.** Test them on a device.
- **The Health store is encrypted while the device is locked.** Reads fail with
  `HKError.Code.errorDatabaseInaccessible`. Saves still work: HealthKit caches them and merges them on
  unlock. Expect no useful wake while the phone is locked.
- **The completion handler is mandatory.** HealthKit backs off when it isn't called, and after three
  misses it stops sending background updates.
- **Delivery is throttled.** HealthKit "wakes your app at most once per time period", and `stepCount`
  is hourly at most on iOS. Network flushes of the outbox can outlive the wake. The outbox is durable, so
  enqueue first and flush opportunistically (wrap the flush in `UIApplication.beginBackgroundTask`).
- **Persistence of the registration is undocumented** **[unverified]**. Call `enableBackgroundDelivery`
  on every launch (it's idempotent). Call `disableBackgroundDelivery(for:)` when the last link of a type
  is removed.

### 5.5 A daily safety net

Observer deliveries are best-effort. Add an app-refresh task that reconciles the last 7 days (the past
is read only while the app is in front, 26 §5.3). The
`.backgroundTask(.appRefresh(_:))` scene modifier (iOS 16) is wired into `TrackerApp` above, and the
identifier must be listed in `BGTaskSchedulerPermittedIdentifiers`:

```swift
import BackgroundTasks

/// nonisolated: the .backgroundTask action is a @Sendable closure, so a MainActor-isolated
/// static (what a member of the App struct would be) couldn't be read there synchronously.
nonisolated enum HealthRefresh {
    static let id = "app.ethogram.health-refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = .now.addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }
}
```

Call `HealthRefresh.schedule()` once after the first link too.

---

## 6. Writing

### 6.1 The metadata contract

Every sample we save carries these keys:

| Key | Value | Why |
|---|---|---|
| `HKMetadataKeySyncIdentifier` | `app.ethogram:` + the **entry AT-URI** (events: time sessions, dataset rows, moods), or + `<tracker AT-URI>\|<YYYY-MM-DD>` (the one-per-day number contribution) | Saving an object whose sync id matches an existing one replaces it **if the new version is greater**. Workouts and correlations that contain it are updated too. This is the upsert. |
| `HKMetadataKeySyncVersion` | `Int` milliseconds since 1970 of the **moment this device saves the changed sample** (`Date.now`), stored as an `NSNumber` | Required whenever a sync id is set, and HealthKit replaces only on a **greater** version. It can't come from the record: `…entry` has only `createdAt` (no `updatedAt`), and `trackerStore` *keeps* the original `createdAt` on every edit, so a version derived from it never grows and an edit would never replace the old sample. Wall-clock versions mean the latest save wins. Clock skew between two devices can let the older edit win **[accepted risk]**. Adding an optional `updatedAt` to the entry lexicon would make versions deterministic again (a proposal, §10). |
| `HKMetadataKeyWasUserEntered` | `true` | The person typed or tapped it. This keeps Apple's device data separate from manual data. |
| `HKMetadataKeyTimeZone` | `TimeZone.autoupdatingCurrent.identifier` | Exact local-day attribution later. Apple recommends it for sleep. |
| `app.ethogram.health.tracker` (custom) | the tracker AT-URI | The echo filter for event imports (§7) and bulk delete on unlink. |
| `app.ethogram.entry` (custom) | the entry AT-URI, when there is one | A direct back-reference. |

`HKMetadataKeyExternalUUID` is optional. It's a string the source assigns, independent of the store's
UUID, and it doesn't deduplicate. Only the sync id does, so we don't rely on it. Values may be `NSString`,
`NSNumber` or `NSDate` (the `HKObject.metadata` page). Don't start custom keys with `HK`: the prefix is
believed reserved, though the current pages don't say so **[unverified]**.

```swift
import HealthKit

nonisolated enum HealthSyncID {
    static let prefix = "app.ethogram:"
    static func entry(_ entryURI: String) -> String { prefix + entryURI }
    static func day(trackerURI: String, day: String) -> String { prefix + trackerURI + "|" + day }
    /// Pass the save time (`.now`), not the record's createdAt: edits keep createdAt (§6.1).
    static func version(_ savedAt: Date) -> Int { Int((savedAt.timeIntervalSince1970 * 1000).rounded(.down)) }
}

nonisolated enum HealthMetadata {
    static let trackerKey = "app.ethogram.health.tracker"
    static let entryKey = "app.ethogram.health.entry"

    static func make(syncID: String, editedAt: Date, trackerURI: String, entryURI: String? = nil) -> [String: Any] {
        var metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: syncID,
            HKMetadataKeySyncVersion: HealthSyncID.version(editedAt),
            HKMetadataKeyWasUserEntered: true,
            HKMetadataKeyTimeZone: TimeZone.autoupdatingCurrent.identifier,
            trackerKey: trackerURI,
        ]
        if let entryURI { metadata[entryKey] = entryURI }
        return metadata
    }
}
```

What happens on a save with an equal or lower version (ignored or an error) isn't documented
**[unverified]**. Only save, and so only bump the version, when the record actually changed. Keep a
device-local map of sync id → (content hash, last version) next to the anchors. The mirror pass then skips
unchanged records, which keeps "running any sync twice changes nothing" true even with wall-clock versions.
The `editedAt:` parameters in the snippets below take that save time.

### 6.2 Quantity: water, caffeine, weight, body fat, drinks

```swift
extension HealthSync {
    /// Upsert this tracker's own contribution for one day. It's an instant sample at the log time.
    /// Apple advises against samples of 24 hours or longer.
    func upsertDayContribution(_ type: HKQuantityType, amount: Double, unit: HKUnit,
                               trackerURI: String, day: String, at time: Date, editedAt: Date) async throws {
        let syncID = HealthSyncID.day(trackerURI: trackerURI, day: day)
        guard amount > 0 else { _ = try await deleteOwn(type, syncID: syncID); return }
        let sample = HKQuantitySample(
            type: type,
            quantity: HKQuantity(unit: unit, doubleValue: amount),
            start: time, end: time,
            metadata: HealthMetadata.make(syncID: syncID, editedAt: editedAt, trackerURI: trackerURI))
        try await store.save(sample)
    }

    /// A one-tap preset ("+250 mL") in `both` mode: its own event sample.
    func addEvent(_ type: HKQuantityType, amount: Double, unit: HKUnit, trackerURI: String,
                  eventID: String, at time: Date) async throws {
        let sample = HKQuantitySample(
            type: type, quantity: HKQuantity(unit: unit, doubleValue: amount), start: time, end: time,
            metadata: HealthMetadata.make(syncID: HealthSyncID.prefix + eventID, editedAt: time, trackerURI: trackerURI))
        try await store.save(sample)
    }
}
```

Units (`HKUnit` class funcs, verified): `count()`, `meter()`, `meterUnit(with: .kilo)`, `mile()`,
`kilocalorie()`, `minute()`, `hour()`, `second()`, `secondUnit(with: .milli)`, `percent()` (0–1),
`gramUnit(with: .kilo)`, `pound()`, `gramUnit(with: .milli)`, `literUnit(with: .milli)`, `liter()`,
`fluidOunceUS()`, `cupUS()`, `millimeterOfMercury()`, `count().unitDivided(by: .minute())` (bpm), and
`HKUnit(from: "count/min")` for strings.

**Writes from a tracker that measures** (§5.2) start from the stored integer. Convert it to the
base unit with 01 `fromStored(_:scale:)` (2500 at ml @ 1 → 250.0) and save it in the base unit's
`HKUnit`: `literUnit(with: .milli)` for volume, `meter()` for distance, and `gram()` for mass
(714000 at g @ 1 → 71400 g), as reads are (C-212; was kilograms, grams ÷ 1000, settled by the
fold; `gramUnit(with: .kilo)` from grams ÷ 1000 is the same fallback as §5.2's read if `gram()` isn't
there, and the sample is the same mass either way). Never convert through the display unit or the
owner's pin. A preset tap is stored like any figure and saved from the stored figure. An imperial
viewer's typed `8 fl oz` is converted to millilitres when it's typed (07), so Health always gets
millilitres from us. `cupUS()` stays a valid unit, but no tracker unit maps to it: 07 has no cup.

### 6.3 Category: mindful sessions, events, menstrual, menopause

```swift
extension HealthSync {
    func saveMindfulSession(entryURI: String, trackerURI: String, start: Date, end: Date, editedAt: Date) async throws {
        let sample = HKCategorySample(
            type: HKCategoryType(.mindfulSession),
            value: HKCategoryValue.notApplicable.rawValue,
            start: start, end: end,
            metadata: HealthMetadata.make(syncID: HealthSyncID.entry(entryURI), editedAt: editedAt,
                                          trackerURI: trackerURI, entryURI: entryURI))
        try await store.save(sample)
    }

    /// iOS 27. Point in time: start must equal end, or the save fails.
    func saveMenopausalState(_ state: HKCategoryValueMenopausalState, on date: Date,
                             trackerURI: String, day: String, editedAt: Date) async throws {
        let sample = HKCategorySample(
            type: HKCategoryType(.menopausalState), value: state.rawValue, start: date, end: date,
            metadata: HealthMetadata.make(syncID: HealthSyncID.day(trackerURI: trackerURI, day: day),
                                          editedAt: editedAt, trackerURI: trackerURI))
        try await store.save(sample)
    }
}
```

`menstrualFlow` values come from `HKCategoryValueVaginalBleeding` (`.unspecified/.light/.medium/.heavy/.none`).
Every sample **must** carry `HKMetadataKeyMenstrualCycleStart` (Bool). Ask the person whether it's the
first day of their period. Inferring it would be writing inaccurate data. `toothbrushingEvent` and
`handwashingEvent` use `HKCategoryValue.notApplicable`. Check a type's `isMaximumDurationRestricted` before
saving long intervals, and read `maximumAllowedDuration` only when it's `true`: the docs say the getter
"throws an exception" otherwise, which is an Objective-C exception that Swift can't catch. An over-long
sample fails to save with `errorInvalidArgument`.

### 6.4 State of mind ↔ rating (iOS 18 API, still current)

`HKStateOfMind(date:kind:valence:labels:associations:metadata:)`, where valence ∈ [−1, 1] (`metadata`
defaults to `[:]`). `HKStateOfMind.ValenceClassification(valence:)` is a **failable** `init?` that gives
Apple's seven bands (`veryUnpleasant` … `veryPleasant`), so don't hard-code thresholds.

```swift
/// Pure; it belongs in TrackerKit. Rating lo...hi maps linearly onto [-1, 1]: 1...5 → −1, −0.5, 0, 0.5, 1.
nonisolated enum MoodMapping {
    static func valence(rating: Int, lo: Int, hi: Int) -> Double {
        guard hi > lo else { return 0 }
        let clamped = Swift.min(Swift.max(rating, lo), hi)
        return Double(clamped - lo) / Double(hi - lo) * 2 - 1
    }
    static func rating(valence: Double, lo: Int, hi: Int) -> Int {
        let v = Swift.min(Swift.max(valence, -1), 1)
        return lo + Int(((v + 1) / 2 * Double(hi - lo)).rounded())
    }
}

extension HealthSync {
    /// A daily mood rating: one dailyMood sample per (tracker, day), replaced on edit.
    func saveDailyMood(rating: Int, lo: Int, hi: Int, trackerURI: String, day: String,
                       at time: Date, editedAt: Date) async throws {
        let mood = HKStateOfMind(
            date: time, kind: .dailyMood,
            valence: MoodMapping.valence(rating: rating, lo: lo, hi: hi),
            labels: [], associations: [],
            metadata: HealthMetadata.make(syncID: HealthSyncID.day(trackerURI: trackerURI, day: day),
                                          editedAt: editedAt, trackerURI: trackerURI))
        try await store.save(mood)
    }
}
```

Two points are **[unverified]**: that empty `labels` are accepted, and that sync-id replacement applies to
`HKStateOfMind`. It's an `HKSample`, so it should. Test both. On the reverse path, a continuous valence
(other apps can write any value in [−1, 1]) read into a 1–5 rating loses resolution. That's acceptable, and it round-trips our own writes exactly.

### 6.5 Workouts (from time sessions)

```swift
extension HealthSync {
    func saveWorkout(_ activity: HKWorkoutActivityType, start: Date, end: Date,
                     entryURI: String, trackerURI: String, editedAt: Date) async throws -> HKWorkout? {
        let configuration = HKWorkoutConfiguration()   // not Sendable: keep it local
        configuration.activityType = activity
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: HKDevice.local())
        try await builder.beginCollection(at: start)
        try await builder.addMetadata(HealthMetadata.make(
            syncID: HealthSyncID.entry(entryURI), editedAt: editedAt, trackerURI: trackerURI, entryURI: entryURI))
        try await builder.endCollection(at: end)
        return try await builder.finishWorkout()
    }
}
```

**On iOS, saved workouts count toward the Move and Exercise rings, and toward Stand for every overlapping
hour.** Write a workout only for a time category the person explicitly mapped to an activity type
("Run" → `.running`). A "Deep work" session must never become a workout (5.1.3(ii)).
Whether `finishWorkout()` honors sync-id replacement is **[unverified]**. If it doesn't, the fallback on
edit is delete-then-save. `HKLiveWorkoutBuilder` on iPhone **[26.0]** is an optional upgrade for a running
clock that should collect live heart rate and energy. It's out of scope for v1.

A workout saved here comes back through the workouts observer. A workout tracker of the same sport
must never take it as a row: that would turn a time tracker's "Run" session into a second record
of the same run. §7.6 drops every workout this app wrote, by source and by sync id. A workout
tracker's own rows are never written to Health (§4: `read` only).

### 6.6 Blood pressure (dataset row → correlation)

```swift
extension HealthSync {
    func saveBloodPressure(systolic: Double, diastolic: Double, at time: Date,
                           entryURI: String, trackerURI: String, editedAt: Date) async throws {
        let mmHg = HKUnit.millimeterOfMercury()
        let sys = HKQuantitySample(type: HKQuantityType(.bloodPressureSystolic),
                                   quantity: HKQuantity(unit: mmHg, doubleValue: systolic), start: time, end: time)
        let dia = HKQuantitySample(type: HKQuantityType(.bloodPressureDiastolic),
                                   quantity: HKQuantity(unit: mmHg, doubleValue: diastolic), start: time, end: time)
        // Exactly one systolic and one diastolic ("Blood pressure correlations always include two
        // quantity samples"). The sync id goes on the correlation.
        let reading = HKCorrelation(type: HKCorrelationType(.bloodPressure), start: time, end: time,
                                    objects: [sys, dia],
                                    metadata: HealthMetadata.make(syncID: HealthSyncID.entry(entryURI), editedAt: editedAt,
                                                                  trackerURI: trackerURI, entryURI: entryURI))
        try await store.save(reading)
    }
}
```

Authorize the two **quantity** types, not the correlation type. The 26.1 notes say to "request for both
types in code". Whether putting `HKCorrelationType(.bloodPressure)` in an auth set throws is **[unverified]**,
so leave it out. The `HKCorrelationType` overview says correlation types can be used to "Request permission to
read or write matching quantity samples", while developers report an exception when one is passed to
`requestAuthorization`. Requesting the two quantity types is safe under either reading. Background delivery
doesn't support `HKCorrelationType` at all (the `enableBackgroundDelivery` parameter docs), so observe the two
quantity types.

### 6.7 Deleting our own samples

We can delete only objects our app saved, and only while we hold share permission. When a batch
fails, nothing in it is deleted.

```swift
extension HealthSync {
    /// Remove the sample(s) carrying one sync id (an entry or a tracker-day contribution).
    func deleteOwn(_ type: HKSampleType, syncID: String) async throws -> Int {
        try await store.deleteObjects(
            of: type,
            predicate: HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [syncID]))
    }

    /// Unlink or delete a tracker: remove everything it wrote.
    /// Confirm first, and say the count ("Also remove 214 entries this app saved to Apple Health?").
    func deleteAll(writtenBy trackerURI: String, of type: HKSampleType) async throws -> Int {
        try await store.deleteObjects(
            of: type,
            predicate: HKQuery.predicateForObjects(withMetadataKey: HealthMetadata.trackerKey, allowedValues: [trackerURI]))
    }
}
```

When something is deleted in Apple Health, `HKDeletedObject.metadata` keeps **only**
`HKMetadataKeySyncIdentifier` and `HKMetadataKeySyncVersion`. Every other key is lost. This is why the sync id
embeds the entry or tracker URI. Deleted-object records are temporary: keep the observer and background
delivery on, or deletions can be missed.

Save errors to handle: `errorAuthorizationNotDetermined` (we never asked), `errorAuthorizationDenied` (share
permission off: show the reason on the link row, LOCKED style, and stop writing), and `errorInvalidArgument`
(a bad unit, a duration limit, or a duplicate object UUID).

---

## 7. The sync engine: directions, echo-loop prevention, reconcile

### 7.1 Three link directions

| Direction | Source of truth | In-app logging | What we write to Health | What we read |
|---|---|---|---|---|
| `read` (Health → tracker) | Apple Health | Off (like a `connection` tracker; the web shows it read-only) | Nothing | All sources. We write nothing, so nothing of ours to exclude. |
| `write` (tracker → Health) | The tracker (PDS) | On, everywhere (web included) | Each manual entry: one sample per day (number) or per entry (events), upserted by sync id | Only our own deletions, as tombstones |
| `both` (Health as ledger) | Apple Health, with the in-app input as one of its sources | On, on iOS only (the web can't write Health, so it shows the tracker read-only) | Only the person's input: a preset tap, a typed day value, a stopped clock, a check-in answer | All sources, our own samples included, to derive the value |

### 7.2 Invariants (these are what rule out echo loops)

1. **Only user-originated input is ever written to Health.** A value we computed from Health is never saved
   back. A cycle needs a derived value to come back in as input, and that path doesn't exist.
2. **Derived entries are marked.** Every entry produced from Health has `auto: true`, plus `backfill: true`
   for a history import. This reuses the `#connection` semantics in the `entry` lexicon.
3. **`auto` entries are never mirrored to Health**, from this device or any other. A second iPhone or
   iPad sees `auto` on the PDS and leaves it alone.
4. **Event substrates skip their own samples on import.** In `both` mode a time tracker writes a mindful
   session tagged `app.ethogram.health.tracker = <its URI>`. When the observer fires, samples with that tag
   are skipped, because the manual entry already exists. Everything else becomes an `auto` entry. Filter in
   memory after an `HKSampleQueryDescriptor`/anchored query:
   `sample.metadata?[HealthMetadata.trackerKey] as? String != trackerURI`. A workout tracker
   goes further: it skips **every** workout this app wrote, whichever tracker wrote it (§7.6).
5. **Number substrate in `both` mode derives the day from the ledger.** For cumulative types:
   `day = statistics(all sources)`. Our contribution sample is part of it. When the person types a new day
   total `T`, read the day total over all sources `D` (`dailyValues`/`dayValue`) and our current contribution
   `c` (a sample query on its sync id, 0 if absent), then upsert the contribution as `c + (T − D)`. The day
   then sums to `T`. Don't use `T − others` with `excludingOwnSamples: true`: that filter is by *source*, so it
   also drops our own preset-tap event samples (the water "+250 mL" taps), and the day would end up at `T` plus
   those taps. If `c + (T − D)` is negative, Health already holds more than `T` from other apps or earlier
   taps. Say so, and change nothing. For discrete types (weight), upsert our day sample and derive the day
   as `latest`/`mean` over all sources. On a tracker that measures, `T`, `D` and `c` are all in the
   dimension's base unit (§5.2): the typed figure is converted when it's typed, and Health is read
   and saved in the base unit, so no display unit enters the sum.
6. **Everything is idempotent.** Derived rkeys are deterministic. Number entries use
   `deterministicEntryRkey(trackerUri, date)`, as on the web. Event entries use
   `deterministicRkey("\(trackerUri)|hk|\(sample.uuid)")`. A deleted Health sample then maps straight to its
   entry from `HKDeletedObject.uuid`, with no local lookup table. Sample sync ids come from the entry URI or
   the tracker-day. Their versions are the save time, and a sample is re-saved only when its record's content
   changed (the device-local hash map, §6.1). Running any sync twice changes nothing. A workout
   tracker's rows are the exception (§7.6). They use the file import's key, 09
   `WorkoutRoute.importRkey("healthkit:" + uuid, startedAt:cal:)`, so a re-read upserts the same
   record. That key needs the start, which `HKDeletedObject` doesn't carry, so a deleted workout can't be
   mapped back to its row without a lookup. §7.6 is additive only.

Number entries have one datapoint per day, and Health can't represent "a day total" without a
synthetic sample. That's why number `both` is derived (invariant 5), while event substrates in `both`
mode keep manual entries alongside `auto` ones (invariant 4).

### 7.3 Reconcile: a pure diff that mirrors `trackerStore.syncConnectedTracker`

```swift
/// TrackerKit (pure, Linux-tested).
nonisolated struct DerivedEntry: Equatable, Sendable {
    let rkey: String     // deterministic (per day for number, per sample for events)
    let date: String     // local civil day
    let value: Int       // scaled integer (seconds for time)
}

nonisolated enum EntryOp: Equatable, Sendable {
    case put(DerivedEntry)
    case delete(rkey: String)
}

/// Diff Health's derived state against the tracker's existing *auto* entries. Manual entries are
/// never touched. `deletableDays` bounds deletes to the days Health can vouch for: forward mode, inside the
/// limited-history window. A history import passes [] so it only ever adds.
nonisolated func reconcile(derived: [DerivedEntry],
                           existingAuto: [String: DerivedEntry],
                           deletableDays: Set<String>) -> [EntryOp] {
    let wanted = Dictionary(derived.map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
    var ops: [EntryOp] = []
    for rkey in wanted.keys.sorted() where existingAuto[rkey] != wanted[rkey] {
        ops.append(.put(wanted[rkey]!))
    }
    for rkey in existingAuto.keys.sorted() where wanted[rkey] == nil {
        if let entry = existingAuto[rkey], deletableDays.contains(entry.date) { ops.append(.delete(rkey: rkey)) }
    }
    return ops
}
```

The ops go through the Swift port of the offline-first outbox, keyed `did::collection::rkey`, so repeated
"today" updates coalesce. Modes, matching the web `connection`:

- **Forward** (automatic): the last 7 days and those a change names, from the first day of the tracker's
  range (26 §3.2) and for copies from the consent's day, deletes allowed.
- **The past**: reading it is 26 §5.3, a year at a time, newest first, and only shows it. Copying it is
  opt-in, off by default (26 §4): additive only, entries tagged `backfill: true`, `backfilledAt` stamped
  when it is done. Neither starts before `earliestAuthorizedSampleDate`. Under limited history, say how
  far back Health shares data, and never fill the gap with zeros.
- **Today** changes all day. Write it at most every 15 minutes, and on foreground and observer wakes. The
  outbox coalescing does the rest.

What surrounds the diff follows `syncConnectedTracker` at web `71efad6` (unchanged from `80b1978` through
`7ad3c23` but for two options #176 added, `records` and `capped`: 14's `LibraryStore` hands the
records a Books or Films page has just read whole (14's `LibraryService.listAll`) to 02's
`syncLibraryCount`, so the source isn't read twice. Health's pass is its own, reads HealthKit, never
`listForeignRecords`, and has no use for them):

- **Signed out, nothing runs.** With no account the pass returns before it reads Health or derives
  anything (`if (!agent || !did) return { ok: false }`); every store mutation also refuses with no
  account before any optimistic change (02 §1.19, `noAccount`). Sign-out stops the observers and
  background delivery (C-47) for every type no other account here links, so a wake that still
  arrives finds no account and writes nothing. With another account signed in here, the sign-out
  carries on as it instead (next bullet).
- **One account at a time** (P9.1, D-29; reconcile 2026-12-17). The pass acts as the active
  account only (`tokens.activeDid()`, 03 §2.2a): it reads that account's links, derives for its
  trackers and queues into the store bound to it, and each op goes out with that account's token
  (02 C-128). The observers and background delivery stay registered for every type an
  account on this device links (25 §9.7: `linkedMetrics()` reads across accounts), and a wake only
  marks days dirty. An account that isn't active catches up when it next is, over the forward
  window (7 days) and §7.6's workouts window; a longer gap is 26's job (§5.3 there). A switch (02
  §3.10, `switchStores(to:)`) moves `sessionGen` (02 §3.7), so a pass in flight drops what it
  derived at its next check, as it does for a deleted tracker; an op it already queued names the
  account left and goes out as it. Health's row of 02's account-change hub (02 §3.10,
  C-129, row 5) carries the rest. At `arrived(did)`, once the next account's snapshot is
  painted, it starts that account's pass (`reconcileRecentDays()`, in a `Task`), whose copies
  wait for its whole load (rule 9), as at launch. Anchors stay per type and
  device-wide (§5.4): they only say that something changed. At `leaving(did, why)`:
  `.switched` stops nothing, since the account is still signed in here; `.signedOut`
  and `.forgotten` run C-47's clean-up for that DID (25: its device entries), remove its overlay
  rows alone (C-216) and its workout ledger entries (`HealthWorkoutLedger.removeAll(did:)`,
  §7.6), then re-register the observers for the types still linked; anchors and hashes go only
  when no account on the device still has a link (25 §6, §7).
- **The tracker must still be there.** The pass checks the tracker is still in the store after reading
  the source and again before enqueuing, so a tracker deleted meanwhile gets no entries (its entry
  deletes are already queued, and puts on the same deterministic rkeys would resurrect them). A new
  tracker the server refused for good (02's `refused`, `wasRefused`) is gone after the reload, so the
  same check stops it.
- **A refused copy.** An entry put the server refuses for good (a 4xx) is dropped by the drain and
  reverted by the reload, with the store's one toast (`A change couldn’t be saved and was reverted.`);
  the next pass derives it again, as the web's connection sync does after every `load()`. Transient
  failures stay queued.

### 7.4 Deletions in each direction

- **A sample deleted in Apple Health.** For `read` and `both` derived entries, recompute the day. An event
  entry whose rkey derives from the deleted UUID names the day to read again, and what Apple Health then
  gives says which entries stay: a workout's rkey holds only part of its UUID, so the UUID suggests a row
  and never proves it (26 §3.6). A figure of a day more than a year back goes from here alone, never a
  copy with it (26 §3.5). For a `write` mirror, record a tombstone (sync id plus version) so the next
  mirror pass doesn't resurrect it. A later edit of the entry, which carries a higher version, writes it
  again. Keeping the tracker entry is the default; this is an **owner decision**.
- **An entry deleted in the app or on the web.** `write`/`both`: `deleteOwn(type, syncID:)`. The
  observer then sees our own deletion, and the recompute is a no-op.
- **Tracker unlinked or deleted.** Offer `deleteAll(writtenBy:)` with the count, and `disableBackgroundDelivery`
  if nothing else uses the type.

### 7.5 More than one device

Health syncs end to end between the person's iPhone, iPad and Watch, and every iOS device can run this
engine. Deterministic rkeys and sync ids make concurrent runs converge. One device lagging behind on
Health sync could still flap today's value. Recommended: a **per-device** setting, "Sync Apple Health on
this iPhone", on by default for the device that created the link and off on the others. Another device can
take over with one tap. Keep this device-local (UserDefaults), not in the record.

### 7.6 Workouts into a workout tracker (web Phase 8, D-28)

A workout tracker is a form (`app.ethogram.dataset`) with `entryMode: 'workout'` and a
`sport`. Its columns are fixed (09 `workout.WORKOUT_FIELDS`). The web fills one from GPX and FIT
files (02 `importWorkouts`, 09 `workoutImport`). The web's `docs/design/companion-app.md` designs a
native companion that does the same from Apple Health. It's planned, not built: `plan.md` lists
it as not scheduled. This section is that design in the iOS app, behind 25's gate. The link uses
the everyday metric `workout`, direction `read` (§4). Nothing here applies to a time tracker's
workouts (§6.5, §9), which stay sessions.

**The row is the one a file import writes, key for key.** It goes through the same pure functions
and the same store action, so a Health workout, a GPX and a FIT of one run are compared and
stored alike:

| Record key | From |
|---|---|
| rkey | 09 `WorkoutRoute.importRkey(sourceID, startedAt:cal:)` (JS `route.importRkey`), with `sourceID = "healthkit:" + workout.uuid.uuidString`. The uuid is passed exactly as `uuidString` gives it (upper case): a lower-case uuid gives another rkey. `startedAt` is the string written to the record, never the raw `Date` |
| `date`, `startedAt`, `endedAt`, `createdAt` | 09 `WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)` (JS `route.importTimes`): `startedAt` and `endedAt` are `ISOTime.string` of the workout's dates (milliseconds, `Z`), `date` is the start's local day (a run from 23:30 to 00:20 local time belongs to the day it started), and `createdAt` is `startedAt`, so writing it again writes the same record |
| `fields` | 09 `Workout.importFields(tracker, summary)` (JS `workout.importFields`), `[JSONValue]` items `{ key, value }` (C-184): only the columns the tracker has on, at their stored scales, a figure Health doesn't give left out, never the entry's own `value`. A copy's summary is `HealthWorkouts.copySummary(summary)`, so hr and hrMax stay on this device (I-81) |
| `route` | 09 `WorkoutRoute.storedRoute(points, visibility: routes)` with `routes = WorkoutImport.readerRoutes(tracker, writeState: store.routeWriteState(tracker))`, the file import's value (09 §2.6.6 step 4: nil with routes off, in a space, or where a private route has nowhere to go, and then no route is read), placed by 08 `fieldPrivacy.splitRow`: Public in the entry, A private space only in the row's part, off nowhere |
| `visibility` | `"unlisted"` (I-44), not the tracker's (I-82) |
| `auto: true` | always |
| `backfill: true` | when `importTimes` says so (it started more than 48 h before `now`) or the gate's decision is `.publish(backfill: true)` |
| private columns | the row's `…entryPart` in the personal space, by 08 `fieldPrivacy.splitRow`, as any form row |

**The sports.** The app maps the activity type, and TrackerKit sees only 09's sport ids. The
HealthKit names in this table weren't in 20's verification pass **[unverified]**:

| Sport (09 `workout.SPORTS`) | `HKWorkoutActivityType` | Distance type | Cadence |
|---|---|---|---|
| run | `.running` | `.distanceWalkingRunning` | none in v1: no cadence statistic is read (spm worked out from step counts is left out) |
| ride | `.cycling` | `.distanceCycling` | `.cyclingCadence` average, `cadenceUnit` `"rpm"` |
| swim | `.swimming` | `.distanceSwimming` | none: a swim has no cadence column |
| walk | `.walking` | `.distanceWalkingRunning` | none in v1 |
| hike | `.hiking` | `.distanceWalkingRunning` | none in v1 |
| row | `.rowing` | `.distanceRowing` | none in v1 |

Every other activity type is ignored in v1 (I-84).

**The figures** are 09's `WorkoutSummary` (3.4; the shape of JS `routeParse.summarise`'s output) in
base units, unrounded, with `sport` the workout's `SportID`, `sportNamed: true` and `points: 0` (no
point crosses; nothing past the reader reads it). `importFields` rounds them into the record:

| Summary key | From the `HKWorkout` |
|---|---|
| `distance` (m) | `workout.statistics(for: <the sport's distance type>)?.sumQuantity()` in `meter()` |
| `moving` (s) | `workout.duration`, which excludes pauses (§9). Over 09's `MAX_MOVING`, `importFields` drops it |
| `elevation` (m) | `workout.metadata?[HKMetadataKeyElevationAscended]` as an `HKQuantity` in `meter()` **[unverified]** |
| `hr`, `hrMax` (bpm) | `statistics(for: HKQuantityType(.heartRate))`: `averageQuantity()` and `maximumQuantity()` in `count().unitDivided(by: .minute())`. On this device only (I-81) |
| `cadence`, `cadenceUnit` | a ride's `.cyclingCadence` average in `count().unitDivided(by: .minute())`, `"rpm"`. Nil for the rest |
| `calories` (kcal) | `statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()` in `kilocalorie()` |

**The route** is read only while `routes` (above: `WorkoutImport.readerRoutes`) is set, and only for
a workout new to this device's overlay. Read it with `HKWorkoutRouteQuery` or its descriptor
**[unverified]**. Map each
`CLLocation` to `{ lat: coordinate.latitude, lon: coordinate.longitude, t: timestamp in ms }`. Drop
a location whose `horizontalAccuracy` is negative, Core Location's mark of an invalid fix
**[unverified]**. Then hand the points to 09 `WorkoutRoute.storedRoute(points, visibility: routes)`
in the same function. Only its output (`{ polyline, trimmed: 500 }`, `{ polyline }` or nil) leaves
that function. The points are never stored, logged, cached or put in the overlay (D-28: the full track
is never kept). `storedRoute` already drops the bad fixes at either end, reads the points in time
order and takes 0,0 as no position, so the app adds no trim of its own. A route can be saved after
its workout **[unverified]**, so a copy with `routes` set, no route, and an end under 15 minutes
before `now` waits one pass. Changing the routes setting re-reads routes for the overlay's rows
only. A row already copied keeps the route it has, where it is, as 02 `importWorkouts` keeps it.

**The seam.** Two more requirements on 00's `HealthSource`, and two pure TrackerKit files:

```swift
// Util/Health/HealthSource.swift (TrackerKit, owner 20): added to 00 §3.17's protocol
public protocol HealthSource: Sendable {
    // … dailyValues, events, save, delete …; and firstDay and events(…until:), which 26 §3.5 added …
    /// Workouts of one sport that started in [since, until), oldest first, without routes.
    func workouts(sport: SportID, since: Date, until: Date, cal: JSCalendar) async throws -> [HealthWorkout]
    /// One workout's route: the `.raw` of 09 WorkoutRoute.storedRoute(points, visibility:); nil for none.
    /// Never a location: the points live only inside the call. Called only with readerRoutes set.
    func route(of uuid: String, visibility: RouteVisibility) async throws -> JSONObject?
}

// Util/Health/HealthWorkouts.swift (TrackerKit, owner 20). Pure, no HealthKit, Linux-tested.
public struct HealthWorkout: Sendable, Hashable {   // never stored: 09's WorkoutSummary isn't Codable
    public var uuid: String                // HKWorkout.uuid.uuidString, as given
    public var sport: SportID              // 09's sport id (K1.2's LexEnum); the app maps the activity type
    public var startedAt: String           // ISOTime.string(workout.startDate)
    public var endedAt: String?            // ISOTime.string(workout.endDate)
    public var summary: WorkoutSummary     // 09 §3.4's type for routeParse.summarise's figures
    public var route: JSONObject?          // filled from HealthSource.route, or nil
    public var fromThisApp: Bool           // its source is this app, or its sync id starts with HealthSyncID.prefix
}
public enum HealthWorkoutSkip: String, Sendable, Hashable, Codable {
    case ownWrite, otherSport, noKey, noStart, beforeWindow, elsewhere, deletedHere, sameAs, matched, duplicate, noFigures }
public struct HealthWorkoutCopy: Sendable, Hashable {     // one row 02 importWorkouts may write
    public var rkey: String; public var date: String; public var startedAt: String; public var endedAt: String?
    public var fields: [JSONValue]         // 09 Workout.importFields(tracker, copySummary(summary)) (C-184)
    public var route: JSONObject?          // 02 ImportWorkout.route's type
    public var importBackfill: Bool        // 09 WorkoutRoute.importTimes(…, nowMs:cal:).backfill
}
public struct HealthWorkoutPlan: Sendable, Hashable {
    public var overlay: [EntryRef]         // rows for HealthOverlay: this device only, hr and hrMax kept
    public var copies: [HealthWorkoutCopy] // each still checked with HealthGate.publish before it's queued
    public var waiting: [String]           // rkeys whose route may still be on its way: overlay only this pass
    public var sameAs: [String: String]    // new pairs, Health rkey → the stored row's rkey
    public var heartRate: [String: [JSONValue]]   // a stored row's rkey → the hr and hrMax cells Health has for it (steps 5, 7, 8)
    public var skipped: [String: HealthWorkoutSkip]
}
public enum HealthWorkouts {
    public static let sourcePrefix = "healthkit:"
    public static func sourceID(_ uuid: String) -> String                       // sourcePrefix + uuid
    public static func rkey(_ w: HealthWorkout, cal: JSCalendar) -> String?     // 09 WorkoutRoute.importRkey(sourceID, startedAt:cal:)
    public static func copySummary(_ s: WorkoutSummary) -> WorkoutSummary       // hr and hrMax removed (I-81)
    /// The workout tracker that reads Health for `sport` on this device: earliest linkedAt, then URI order.
    public static func reader(sport: SportID, trackers: [TrackerRef], links: [String: HealthLink]) -> String?
    /// The uuids whose route to read this pass (routes set, the rkey new to the overlay, not skipped).
    /// `routes` is 09 WorkoutImport.readerRoutes(tracker, writeState: store.routeWriteState(tracker)).
    public static func needsRoute(_ ws: [HealthWorkout], tracker: TrackerRef, routes: RouteVisibility?, rows: [EntryRef],
                                  held: [String: String], ledger: HealthWorkoutLedger.Entry, overlay: Set<String>,
                                  windowStart: String, cal: JSCalendar) -> [String]
    public static func plan(_ ws: [HealthWorkout], tracker: TrackerRef, routes: RouteVisibility?, rows: [EntryRef],
                            held: [String: String], ledger: HealthWorkoutLedger.Entry, windowStart: String,
                            now: Date, cal: JSCalendar) -> HealthWorkoutPlan
}

// Util/Health/HealthWorkoutLedger.swift (TrackerKit, owner 20): what this device copied or paired.
public struct HealthWorkoutLedger: Sendable, Hashable, Codable {
    public static let currentVersion = 1
    public struct Entry: Sendable, Hashable, Codable {
        public var copied: [String]            // rkeys this device queued as copies, sorted
        public var sameAs: [String: String]    // Health rkey → the row's rkey it matched
    }
    public var version: Int
    public var trackers: [String: Entry]       // tracker URI → its entry
    public static func decode(_ data: Data?) -> HealthWorkoutLedger      // lenient, as 25's HealthDeviceState
    public func encoded() -> Data                                         // sorted keys
    public mutating func removeAll(did: String)                          // sign-out or forget (§7.3), by each key's record DID
}
```

The app keeps the ledger in `Application Support/health-workouts.json`, through 25's
`HealthDeviceFileStore` (no store of its own), written atomically with
`.completeFileProtectionUntilFirstUserAuthentication` and `isExcludedFromBackup = true` after
each write (25's `HealthDeviceFile` pattern). It holds rkeys only, never a uuid or a figure. A
tracker's entry is removed when it's unlinked, deleted, or stops reading on this device.

**The plan**, for one workout tracker this device reads (`HealthGate.read` gives `.read`), each
workout in start order:

1. `fromThisApp`: skipped `.ownWrite`. This is the echo rule. A workout §6.5 saved from a time
   session carries `HealthSyncID.prefix` and this app as its source (`HKSource.default()`, the
   filter §5.2 already uses).
2. Not the tracker's sport: `.otherSport`. Then, in 09 §2.6.6's order: 09
   `WorkoutFile.importProblem(summary, cal:)` not nil: `.noStart` or `.noFigures` (no distance and
   no moving time, even when a heart rate or calories would fill a column), as the file import
   refuses it before anything held is looked at (step 2; `importCandidates` reads `problem`
   first); then no rkey (09 `WorkoutRoute.importRkey` gives nil, a start before 1970): `.noKey`.
3. Its `date` before `windowStart`: `.beforeWindow`. The window starts on the link's day
   (`linkedAt`'s local day), or on the consent's `pastFrom` when the person chose to copy earlier
   days (25), and never before `limitedFrom` (§4, 25 §9.7). An earlier one comes in when its rkey is
   in the device entry's `picked` (26 §3.6).
4. Its rkey held by another tracker (`held`, 02 `heldEntryRkeys`; rkeys are repo-wide):
   `.elsewhere`, neither shown nor copied.
5. Its rkey held by this tracker: no copy. Its `hr` and `hrMax` go into `heartRate` under that
   rkey (the view, below). Steps 7 and 8 do the same under the paired row's rkey.
6. Its rkey in `ledger.copied` but not held: the person deleted the copy, here or elsewhere, so
   `.deletedHere`, neither shown nor copied. A copy the server refused for good reads the same
   way and isn't tried again, since a 4xx would refuse it again.
7. Its rkey in `ledger.sameAs`: `.sameAs`.
8. It matches a row of this tracker: `.matched`, and the pair goes into `sameAs`. The match is
   09's, public in Swift (C-185; the JS `workoutImport.js#rowIsWorkout` is private):
   `WorkoutImport.rowIsWorkout(WorkoutImport.rowShape(row), startedAt:date:distance:cal:)` with
   `importTimes`' start and date and the summary's distance. For a row with a start that is
   `WorkoutRoute.sameWorkout` (starts within 60 s, distances within 2 %, the start alone when
   either has no distance); for a row logged by hand, the same local day and
   `WorkoutRoute.sameDistance` (a hand row with no distance never matches). This is how a FIT
   file's run and the Watch's record of the same run end up as one row. The match is made again
   whenever the tracker's rows change (26 §3.6), so a file imported later pairs too.
9. It matches an earlier workout of this pass (`WorkoutRoute.sameWorkout`), for example the
   Watch's run and another app's copy of it in Health: one is kept and the other is `.duplicate`.
   Keep the one with a route, then the one with more fields, then the earlier start, then the
   lower rkey. The best is kept first and a workout goes only if it is the same as one that
   stays, so three in a row whose last is the best keep the run. Two that start together can share
   an rkey (1 in 1,024): the second is `.duplicate`, whatever its distance.
10. `Workout.importFields(tracker, summary)` is empty: `.noFigures` (02 `importWorkouts` would skip
    it as `invalid`). Step 2 already refused a workout `importProblem` names; this is the one whose
    figures fill no column the tracker has on.
11. Otherwise it's an overlay row (`auto: true`, all its fields, hr included, and its route) and a
    copy. With `routes` set, no route, and an end under 15 minutes before `now`, it's `waiting`.
    A copy that would hold no cell (`importFields(tracker, copySummary(summary))` empty: only `hr`
    or `hrMax` on) is not made, route or not: the workout stays an overlay row only, so 02 never
    gets a row it skips as `invalid` on every pass (the web's `importWorkouts` answers `invalid`
    for a row with no fields, whatever else it has; C-217).

**Copying.** Copies run only after a whole load this session (rule 9, `state.loadedAt`),
because `rows`, `held` and the parts must be complete. A change for trackers that copy nothing
needs no load (§5.4, C-328). Before that, a row already on the PDS
would look absent, and the copy would overwrite its hand-edited fields. For each copy, the
engine calls `HealthGate.publish(…, day: copy.date, mode:)`: mode `.forward`; 26's job, which
copies those from before the consent's day, passes `.copyPast` and the `rkey`. A `.hold` copy
stays in the overlay. The `.publish(backfill: b)` copies go out in one 02
`TrackerStore.importWorkouts(_:_:now:)` call, each handed in as 02's `ImportWorkout` (rkey,
`startedAt`, `endedAt`, `fields`, `route`) built by 09 §2.6.6 step 7
(`WorkoutImport.importRows` over a one-workout `WorkoutPreview`, or its three calls; the
engine builds no cell itself) from `copySummary(summary)`, so hr and hrMax never reach it
(I-81), with `backfill: b || importBackfill`, the batch's `visibility` `"unlisted"`, and
`origin: "health"` on its ops (C-210). Those three are additions to 02's signature (C-211).
The call's `written` rkeys go into `ledger.copied`. When it returns `routes: "loading"`,
nothing was written, and the next pass tries again. The store waits that way only for a
private route. A private column's cells in a new row are written when 02's `privatePartSpace`
is set and dropped otherwise, even while the personal space is still being looked up (the
web's `importWorkouts`: `partWritable = !!privatePartSpace()`, then `sayUnsavedPrivate`). That
copy is then in `ledger.copied` and never copied again, so its private cells would be lost
although 25's copy confirmation said the private space holds them. So before the call the pass
reads the part space the way 02 `routeWriteState` does, for a tracker with a private column
(08 `fieldPrivacy.privateFieldKeys`) as for one with private routes: `privatePartSpace` set →
the call as above; `partsState.reachable` false (unavailable) → each copy's private cells are
removed first, as the copy confirmation said ("the app doesn’t copy its …", 25), so the
store's unsaved-values toast never comes from a Health pass, and a copy left with no cell
isn't sent; otherwise (still loading) no call this pass, the copies stay overlay rows like
`waiting`'s, and the next pass tries again. A private route or private column where the
personal space can't be written is saved nowhere, never public (02 `routeWriteState`). Copies
of what is on or after the consent's day are queued oldest first, with one call per pass, so a
burst of Health edits makes one batch. Earlier ones go newest first, 50 at a time, in a job of
their own (26 §5.3).

**The view** (C-209, replacing 25 §9.5 step 3 for workout trackers only). For a workout
tracker this device reads, `effectiveEntriesByTracker` gives:

- the stored rows as stored. A stored row is never replaced by its overlay row: it may carry a
  note, a title, photos, an edit or a part;
- on this device only, a stored row named in the plan's `heartRate` (by its own rkey or as a
  `sameAs` pair) gains the `hr` and `hrMax` cells it lacks. It never gains another key, and never
  loses one;
- the overlay rows that match no stored rkey, are not in `copied`, and have no `sameAs` pair.

**Deletion goes one way.** A workout deleted in Apple Health leaves the overlay on the next pass, a
ticked one from before the window once Apple Health, asked for its day, no longer gives it (26 §3.6);
a row already copied stays (I-85), since `HKDeletedObject` can't name its row (invariant 6).
A copied row the person deletes in the app stays deleted on this device (`ledger.copied`). 25's
stop choices remove a workout tracker's copies by `ledger.copied`, so rows another device copied
before a take-over stay. The confirmation's count says so (an item for 25).

**Check-ins** (I-83). A workout tracker stays loggable by hand and is asked in check-ins.
Only a copied, stored row answers that day's card, as on the web (D-19, `importedRowsOn`: an
`auto`, non-`backfill` row of that date that no other occurrence claims). An overlay row never
answers. The occurrence is a public record, and naming a device-only row in it would publish
the workout's start. A run answered by hand and the Health run of it then pair by step 8.

**Waking.** Observe `workoutType()` (an object type, so `.immediate`, as §5.4 picks), and
`HKSeriesType.workoutRoute()` while a reader's routes are on (seen on iOS 27.2: a route saved
after its workout wakes the observer once and says of which day it is, never of which workout; a
deleted one says neither). A wake re-reads the
reader's window rather than only the anchored adds, because the plan needs the whole window for
steps 6 to 9. Workouts are few, and routes are read once per new rkey. The anchored drain only says
that something changed. What is from before the window is 26's job's, only while the app is in
front, never in a background wake. companion-app.md's Wi-Fi-only and charging-only
preferences (both off by default) are not carried over: a pass reads only this device, and the
outbox sends when it can.

**One reader per sport.** Two workout trackers of one sport would each show the same Health
workouts. Link flows offer the link only to a sport with no reader (25). When records from
another device show two, `HealthWorkouts.reader` picks the earliest `linkedAt`, then URI order,
and the other reads nothing here.

**Also.** A copied row is `auto`, so its day is worth half a hand-logged one's (web D-46), and nothing when it's
`backfill` (spec §10.31, I-43's parity). It prints in each viewer's units, as any measured column
does. Time in zone (§1) isn't stored. A workout tracker in a space copies into that space, with
no route: routes aren't offered there (09 `Workout.cleanRoutes`).

---

## 8. Privacy and App Review: decide before building

**Decided since this section was written.** The owner decided I-12 on 2026-10-20: a clear opt-in flow,
specified in `25-health-opt-in.md`, which supersedes the recommended design below and keeps this
section's quotes (25 §11.2; 00 §8 records it). It is an iOS decision, so the web's
`docs/design/decisions.md` (D-1 to D-31 at web `7ad3c23`; neither D-30 nor D-31 names Apple Health) does not carry it. D-8 (2026-10-20) fixed the words of
`SpaceCopy.notEncrypted` for both apps (00 I-1).

This tracker's data model publishes. All PDS records are world-readable and on the firehose. A space
is access control, **not encryption** (`SPACE_COPY.notEncrypted`). Apple's rules for HealthKit data:

- **App Review 5.1.3(i):** no use or disclosure of HealthKit data "to third parties" for "advertising,
  marketing, or other use-based data mining purposes other than improving health management, or for the
  purpose of health research, and then only with permission." "You must disclose the specific health data
  that you are collecting from the device."
- **HealthKit "Protecting user privacy":** "You must not disclose any information gained through HealthKit to a
  third party without express permission from the user. Even with permission, you can only share information
  to a third party if they also provide a health or fitness service to the user." Also: "You must clearly
  disclose to the user how you and your app will use their HealthKit data."
- **5.1.3(ii):** "Apps must not write false or inaccurate data into HealthKit … and may not store personal
  health information in iCloud."

Consequences and a recommended design. This was **for the owner to decide**; I-12 decided it (above).

1. **Default: Health-derived values stay on this device.** A `read` or `both` link stores its config on the
   tracker record (the web needs it to show "Fills in from Apple Health on your iPhone" and disable manual
   logging). The values are computed live from HealthKit and shown as an overlay in the iOS app: rows, goals,
   streaks, insights, check-in cards. Nothing reaches the PDS, the AppView or anyone else. With this default
   the App Store privacy label can keep Health and Fitness as not collected.
2. **Publishing is an explicit, per-tracker consent**, with one honest sentence, for example: "This publishes
   your daily step count from Apple Health to your public record on your PDS. Anyone can read it." Only after
   that does the reconciler write `auto` entries. Challenges and leaderboards need this, so the challenge join
   flow asks at join time. Once published, the privacy label must declare Health and Fitness data as collected
   and linked to identity.
3. **Sensitive types are never public.** Menstrual flow, menopausal state, bleeding types, medications,
   sexual activity, mental-health assessments and state of mind are offered only **into a personal space**
   (with `notEncrypted` beside it), or kept on this device. If Spaces aren't enabled, they're on-device only.
4. **Never write derived values to Health**, which invariant 1 already guarantees. Write only what the person
   entered, and mark it `HKMetadataKeyWasUserEntered`.
5. **No iCloud.** Health-derived caches, anchors and the overlay go in Application Support with
   `isExcludedFromBackup = true`. No CloudKit, `NSUbiquitousKeyValueStore` or iCloud Drive.
6. **Copy rules** (HIG): call it "Apple Health" or "the Apple Health app", never "HealthKit". Use the
   Apple-provided icon only, never as a button. Never redraw Activity rings for anything else. Data we
   save can surface in the Journal app's suggestions.
7. **Workouts, routes and heart rate** (web Phase 8, §7.6). A copied workout is an entry like any
   other: public data, off feeds as `unlisted` (I-44). Its route is HealthKit data too. A Public
   route (`{ polyline, trimmed: 500 }`, the first and last 500 m cut off) is on the firehose for good
   once written. The web's privacy page says so ("A public route is public for good once saved."),
   so the copy's consent words must name the route whenever routes are Public (25). A route kept
   in A private space goes only into the row's part in the personal space, which is access control,
   not encryption (`SPACE_COPY.notEncrypted` beside it). Where the personal space can't be written,
   the route is saved nowhere, never public. Heart rate read from Apple Health is a sensitive type
   in 25's terms (25 names `restingHeartRate` sensitive), while a workout's `hr` column starts
   Public on the web (spec §10.30 is open). Until the owner rules (I-81), Health heart rate
   stays on this device. The full GPS track is never kept anywhere, in memory only while
   `WorkoutRoute.storedRoute` runs.

---

## 9. Proposed mapping table

Columns: what the tracker is, which HealthKit type backs it, the HK aggregation style (from each type's doc
page), the unit, the daily value for a local day, and the directions that make sense.
R = Health → tracker, W = tracker → Health, B = both (ledger). Since I-12 (C-94), 25's sensitive
rows are direction R only, whatever the Dir column says HealthKit would allow. A row that names a
**dimension** stores that dimension's base unit at its fixed scale, and each viewer reads it in
their own units (§5.2). The other rows keep a free-text unit.

| Tracker | HealthKit type | HK style | HKUnit → tracker unit (scale) | Substrate / input | Daily value (local day) | Dir | Notes |
|---|---|---|---|---|---|---|---|
| Steps | `HKQuantityType(.stepCount)` | cumulative | `count()` → steps (0) | number / counter | `.cumulativeSum` | R | Devices record it. Writing it would duplicate. Background delivery is hourly at most. |
| Walk + run distance | `.distanceWalkingRunning` | cumulative | `meter()` → dimension distance, m (3) | number / value | sum | R | Each viewer reads km or mi (07). No unit is picked at link time. |
| Active energy | `.activeEnergyBurned` | cumulative | `kilocalorie()` → kcal (0) | number / value | sum | R | Watch-recorded. |
| Exercise minutes | `.appleExerciseTime` | cumulative | `minute()` → min (0) | number / value | sum | R | Apple-computed ring metric. Share auth is believed disallowed **[unverified]**. Alternative: `HKActivitySummaryQueryDescriptor`. |
| Stand hours | `HKCategoryType(.appleStandHour)` | category (`.stood`/`.idle`) | count → hours (0) | number / counter | count of `.stood` samples whose start is that day | R | Or `HKActivitySummary.appleStandHours`. The unit reads as roll hours when `try store.wheelchairUse().wheelchairUse == .yes` (`wheelchairUse()` throws and returns an `HKWheelchairUseObject`). |
| Flights climbed | `.flightsClimbed` | cumulative | `count()` → flights (0) | number / counter | sum | R | |
| Time in daylight | `.timeInDaylight` (iOS 17) | cumulative | `minute()` → min (0) | number / value | sum | R | Watch-recorded. |
| Weight | `.bodyMass` | discrete arithmetic | `gram()` → dimension mass, g (1) | number / value; goal `reach` with `latest` | `.mostRecent` (or `.discreteAverage` for a mean goal) | B | Write: one instant sample per day, sync id `tracker\|day`, saved in grams from the stored grams (§6.2). Each viewer reads kg or lb, or the owner's pin. Smart scales stay the authority. |
| Body fat | `.bodyFatPercentage` | discrete | `percent()` (0–1) ×100 → % (1) | number / value | latest | B | Convert 0.234 ↔ 23.4 %. |
| Resting heart rate | `.restingHeartRate` | discrete | `count().unitDivided(by: .minute())` → bpm (0) | number / value | latest (Apple re-estimates during the day) | R | The system "may delete earlier samples and replace them with better estimates". Recompute the last 2 days. |
| Walking heart rate | `.walkingHeartRateAverage` | discrete | bpm (0) | number / value | latest | R | Doc: "You cannot save your own walking heart rate samples." |
| HRV (SDNN) | `.heartRateVariabilitySDNN` | discrete | `secondUnit(with: .milli)` → ms (0) | number / value | `.discreteAverage` | R | Apple Watch measures it. |
| HRV (RMSSD) **[27]** | `.heartRateVariabilityRMSSD` | discrete **[unverified]** | ms **[unverified]** | number / value | mean | R | A different statistic from SDNN, so never mix them in one tracker. With an iOS 27 deployment target the type always exists. Offer it only once it has data. |
| Blood pressure | `HKCorrelationType(.bloodPressure)` = `.bloodPressureSystolic` + `.bloodPressureDiastolic` | discrete (each) | `millimeterOfMercury()` → mmHg (0) | **dataset** with fields `systolic`, `diastolic` (number) | one row per reading (no daily aggregate) | B | Row ↔ correlation, sync id = entry URI. A number tracker can read only systolic (`.discreteAverage`). |
| Water | `.dietaryWater` | cumulative | `literUnit(with: .milli)` → dimension volume, ml (1) | number / value with presets ("+250 mL", stored 2500) | sum | B | A preset tap = one event sample. A typed total = our day contribution re-set to `c + (T − D)` (invariant 5), all in millilitres. Each viewer reads ml or fl oz. There's no cup unit (07), so no tracker reads or writes cups. |
| Caffeine | `.dietaryCaffeine` | cumulative | `gramUnit(with: .milli)` → mg (0), free text | number / value with presets ("+95 mg espresso") | sum | B | Same as water, but never the mass dimension: mass is g @ 1, so 95 mg would store as 1 (§5.2). |
| Alcoholic drinks | `.numberOfAlcoholicBeverages` (iOS 15) | cumulative | `count()` → drinks (0) | number / counter | sum | B | A counter works here because the unit is a count. One tap = one sample. A limit goal fits. |
| Calories eaten | `.dietaryEnergyConsumed` (+ protein etc.) | cumulative | `kilocalorie()` → kcal (0) | dataset "Food log" (item, kcal) → number rollup | sum of rows | W (rows → samples) / R into a number tracker | Each row writes a sample at its `createdAt` (sync id = entry URI). |
| Mindful minutes | `HKCategoryType(.mindfulSession)` | category (`notApplicable`) | seconds | **time** (clock) | each sample ↔ session. The day = sum of session seconds. | B | Time sessions with the mapped category write mindful samples. Others' sessions import as `auto` sessions. A number tracker can read "minutes per day" (sum of durations, R). |
| Meditated today? | `.mindfulSession` | category | — | number / toggle | 1 if any session started that day | R | Feeds streak goals. |
| Workouts | `HKObjectType.workoutType()` (`HKWorkout`) | sample | duration in seconds | **time**: category ↔ `HKWorkoutActivityType` | each workout ↔ session, `value = endedAt − startedAt` (the lexicon invariant; `workout.duration`, which excludes pauses, can go in a note) | B, **only for mapped categories** | Writing counts toward rings. Use `HKWorkoutBuilder`. |
| Workout tracker (web Phase 8) | `HKWorkout` of the sport's activity type, `statistics(for:)` (distance, active energy, heart rate, a ride's cadence), `HKMetadataKeyElevationAscended`, `HKWorkoutRoute` | sample | the columns' fixed units: `distance` and `elevation` m (3), `moving` s (0), `hr`/`hrMax` bpm (0), `cadence` spm or rpm (0), `calories` kcal (0) | **dataset** with `entryMode: 'workout'` and a `sport` | one row per workout, keyed by 09 `WorkoutRoute.importRkey` | R | §7.6: built like a file import and written through 02 `importWorkouts`. hr and hrMax stay on this device (I-81). The route is read only while routes are on. Time in zone isn't stored. No dataset → Health path: rows logged by hand have no start time, and HealthKit has no sets/reps/weight model. Strength sets stay app-only. |
| Worked out today? | `HKWorkout` filtered by activity types | sample | — | number / toggle | 1 if any workout started that day | R | |
| Sleep | `HKCategoryType(.sleepAnalysis)` | category (stages) | minutes → hours (1) | number / value | union of `allAsleepValues` in the 18:00 → 18:00 night window ending on the wake day | R | Never write sleep from a typed number: that would fabricate intervals. An optional time "Bedtime" clock could write `.inBed` for the measured interval (W). |
| Daily mood | `HKObjectType.stateOfMindType()` | sample (`.dailyMood`) | valence −1…1 | number / rating (e.g. 1–5) | latest `dailyMood` that day → `MoodMapping.rating` | B | One `dailyMood` per tracker-day, upserted by sync id. Sensitive (§8.3). |
| Emotions log | `HKStateOfMind` (`.momentaryEmotion`) | sample | labels | list / choice (vocabulary = `HKStateOfMind.Label` names) | entries per sample | R | No W: a label alone has no valence, and making one up would be inaccurate. |
| Brushed teeth | `HKCategoryType(.toothbrushingEvent)` | category (`notApplicable`) | — | number / toggle or counter | count (or 1 if any) | B | Toggle on writes an instant event. Toggle off deletes ours. Other apps' events can't be removed: say why. |
| Menstrual flow | `HKCategoryType(.menstrualFlow)` + `HKCategoryValueVaginalBleeding` | category | — | list / choice (`none/light/medium/heavy/unspecified`), one per day | latest that day | B | `HKMetadataKeyMenstrualCycleStart` is required: ask, don't infer. Space or on-device only. |
| Menopausal state **[27]** | `HKCategoryType(.menopausalState)` + `HKCategoryValueMenopausalState` | category, point in time | — | list / choice (`perimenopause/menopause/none`) | latest | B | start == end. Space or on-device only. |
| Bleeding after menopause **[27]** | `HKCategoryType(.bleedingAfterMenopause)` | category, interval | — | list / choice | latest | B | Space or on-device only. |
| Medication taken **[26]** | `HKUserAnnotatedMedication` + `HKMedicationDoseEvent` | sample, read-only | — | number / toggle per medication | 1 if any dose with `logStatus == .taken` that day | R | Per-object auth. No public dose-event initializer. Space or on-device only. |
| Symptoms (headache, …) | `HKCategoryType(.headache)` etc. + `HKCategoryValueSeverity` | category | — | number / rating (severity) | max that day | B | |
| Projects | — | — | — | project | — | — | No direct mapping. A milestone can link a Health-linked number tracker that carries a goal, and linked completion is derived as usual. |

Per substrate:

- **number**: every R/B row above. The `inputMethod` locks with entries, so the Health link and its unit
  lock too once derived entries exist. On a measured tracker, the `dimension` locks and the owner's
  display pin stays open (05 `trackerForm.locksFor`).
- **time**: mindful sessions and workouts. A category is mapped, each mapping is an explicit choice, and the
  session's local day is its `startedAt` day.
- **list**: choice-mode logs for categorical Health data (flow, menopausal state, emotions).
- **dataset**: one row per multi-value Health record (BP readings, food). Number fields carry the
  dataset field's own `scale`, and a measured column (07) its dimension's base unit. A **workout
  tracker** (`entryMode: 'workout'`) is the exception. Its rows come from §7.6's plan through 02
  `importWorkouts`, not from `AutoEntryDiff`. Its keys are `importRkey`s, not
  `deterministicRkey`s, and it's additive only. Blood pressure is sensitive (25), so its rows stay
  on the device.
- **project**: none.

---

## 10. Proposed lexicon addition (a proposal only; no lexicon is edited here)

This is a `#healthLink` object on `number`, `time`, `list` and `dataset`, mutually exclusive with
`#connection`. It's the config only, never values:

```json
"health": {
  "type": "object",
  "description": "Links this tracker to an Apple Health data type, synced by the iOS app. Config only: values stay on the device unless `publish` is true. The web client shows the tracker read-only when direction is read or both.",
  "required": ["metric", "direction", "linkedAt"],
  "properties": {
    "metric":      { "type": "string", "maxLength": 64, "description": "stable id (HealthMetric), e.g. steps, water, mindfulSession, workout, stateOfMind" },
    "direction":   { "type": "string", "enum": ["read", "write", "both"] },
    "aggregation": { "type": "string", "enum": ["sum", "mean", "latest", "min", "max", "count", "any"] },
    "unit":        { "type": "string", "maxLength": 32, "description": "HKUnit unitString fixed at link time, e.g. mL, kg, count/min" },
    "publish":     { "type": "boolean", "default": false, "description": "explicit consent to write derived values as auto entries to this tracker's repo" },
    "categoryMap": { "type": "array", "maxLength": 64, "items": { "type": "ref", "ref": "#healthCategory" }, "description": "time trackers: category → workout activity or mindful" },
    "linkedAt":    { "type": "string", "format": "datetime" },
    "backfilledAt":{ "type": "string", "format": "datetime" }
  }
}
```

The `#healthCategory` it refers to (reconcile 2026-12-17: no spec declared it):

```json
"healthCategory": {
  "type": "object",
  "description": "One time-tracker category mapped to Apple Health: its sessions are saved as a workout of that activity, or as a mindful session.",
  "required": ["category", "activity"],
  "properties": {
    "category": { "type": "string", "maxLength": 80, "maxGraphemes": 40, "description": "one of the time tracker's categories, as a session's choice stores it" },
    "activity": { "type": "string", "maxLength": 32, "knownValues": ["mindful", "run", "ride", "swim", "walk", "hike", "row"], "description": "mindful, or a workout sport id (09 workout.SPORTS); never an HKWorkoutActivityType raw value" }
  }
}
```

In Swift (TrackerKit `Model/Defs/HealthLink.swift`, owner 20; built, with the seven aggregations and `HealthCategoryMap`):

```swift
public struct HealthCategoryMap: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }
    public var category: String? { get { read("category") } set { write("category", newValue) } }
    public var activity: String? { get { read("activity") } set { write("activity", newValue) } }
    public var sport: SportID? { activity.flatMap(SportID.init(rawValue:)) }
    public var isMindful: Bool { activity == "mindful" }
}
// HealthLink.categoryMap is [HealthCategoryMap]? (an array of lens objects, as TrackerValue's
// fields). HealthAggregation has count and any (seven cases, as the enum above) and is a
// LexEnum: an unknown value reads nil and keeps its raw (aggregationRaw). All built (K1.2 and
// its 2026-12-17 follow-up, LensRoundTripTests.healthLink).
```

`activity` holds 09's sport ids (a stable string the web can read), not Apple's numbers: §6.5 maps
`run` to `.running` with §7.6's sports table, and an activity this build doesn't know saves
nothing. The `aggregation` list is seven on purpose: `count` and `any` are §9's daily values for
category and sample types, which `HKStatisticsOptions` doesn't compute (§5.2).

Open questions for the owner: whether the link belongs on the public record at all (it reveals
"weight is fed from Apple Health", which the name usually reveals anyway), or local-only (then the web can't
disable manual logging); whether `auto` Health entries should be kept off the activity feed the way
`backfill` is; and whether `…entry` should gain an optional `updatedAt` (stamped on every edit, as tracker
records already do). With it, `HKMetadataKeySyncVersion` could be derived from the record and be identical
on every device (§6.1).

Since web `ddecb23`: workouts need nothing more from the lexicons. The entry already has `route`,
`startedAt`, `endedAt`, `auto` and `backfill`, and the dataset has `entryMode`, `sport` and
`routes`. The `unit` property above is moot on a tracker that measures: its `dimension` and the
record's own `unit` and `scale` fix what's stored (§5.2), so the link never names a unit for it.

---

## 11. Testing

- **Pure logic in TrackerKit, on Linux:** `LocalDay.key`, `Intervals.unionDuration`, `MoodMapping`, scale
  conversion, sync-id construction and `reconcile`. The versions in this document compiled and passed spot
  checks with Swift 6.4.1 on Linux in `-swift-version 6` mode: the Europe/London 25-hour day, the 18:00
  night window across DST, the 1–5 ↔ valence round trip, and the reconcile put/delete set. The
  HealthKit-dependent snippets have **not** been compiled, because there's no iOS SDK here. Build them in
  Xcode 27 first. Add DST and time-zone cases (Europe/London at the
  October change, for example) and limited-history cases (no deletes before the boundary).
- **The Simulator** has a Health app and HealthKit data: add samples by hand. Background observer
  deliveries don't run there. Test them on a device, locked and unlocked, and check that three skipped acks
  stop delivery.
- **Preview harness:** put `HealthSync` behind a small protocol (`dailyValues`, `samples`, `save`, `delete`)
  so screens can be shot with fixture data from `scripts/preview/fixture.mjs` translated to Swift.
- **iOS 27 checks on a device:** limited history (pick "recent window" and confirm the backfill clamps and
  the copy), whether collection buckets go empty (forum 838450: compare with per-day queries), and
  sync-id replacement for `HKWorkout` and `HKStateOfMind`.
- **How far back, and the past** (26): its suites are in 26 §6.2, and §6.4 there has the sample data.
- **Workouts (§7.6), pure, on Linux** (`HealthWorkoutTests`). The values below are the web's own,
  from running the JS at `ddecb23` (Node 22, `TZ=Europe/London`, `en-US`), so the Swift must give
  the same:

  | Call | Result |
  |---|---|
  | `importRkey("healthkit:8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B", "2026-12-12T08:30:00.000Z")` | `"3n4hiioj6k23w"` (hash `& 0x3ff` = 60) |
  | the same uuid, `"2026-12-13T17:05:30.250Z"` | `"3n4kvrfeask3w"` |
  | the same uuid in lower case, `08:30:00.000Z` | `"3n4hiioj6k2dw"`: case changes the key |
  | the same uuid, `08:30:00.123Z` | `"3n4hiiomwns3w"` |
  | `"healthkit:C0FFEE00-1111-2222-3333-444455556666"`, `08:30:00.000Z` / `2026-12-13T17:05:30.250Z` | `"3n4hiioj6k2mg"` / `"3n4kvrfeaskmg"` |
  | `"healthkit:00000000-0000-0000-0000-000000000000"`, `08:30:00.000Z` | `"3n4hiioj6k22x"` |
  | `importRkey("", start)`, `importRkey(id, nil)` | nil, nil |
  | `importTimes` start `2026-12-12T08:30:00.000Z`, end `09:22:10.000Z`, now `10:00Z` | date `2026-12-12`, `createdAt` = start, backfill false |
  | the same, now `2026-12-14T08:30:00.000Z` (exactly 48 h) / `…08:30:00.001Z` | backfill false / true |
  | the same, now `2026-12-15T09:00Z` (a phone off for three days) | backfill true |
  | start `2026-06-30T23:30Z`, end `2026-07-01T00:20Z`, now `2026-07-01T01:00Z` | date `2026-07-01` (00:30 BST), backfill false |
  | end before start; no `now` | `endedAt` nil; backfill true |
  | `sameWorkout` FIT `{08:30:02Z, 10200.4 m}` with Health `{08:30:00Z, 10180 m}` / `9900 m` / `{08:31:03Z, 10200.4 m}` (61 s after the FIT) / no distance | true / false / false / true |
  | `sameWorkout` Watch `{08:30:00Z, 10200.4}` with another app `{08:30:41Z, 10105}` / `{08:31:01Z, 10200}` | true (`.duplicate`) / false |
  | `sameDistance(10000, 10180)` / `(10000, 10200)` / `(10000, 10205)` / `(10000, 10250)` / `(0, 10000)` | true / true / false / false / false |
  | `importFields`, a run with every column, `{ distance 10200.4, moving 3130.4, elevation 84.25, hr 151.6, hrMax 178, cadence nil, calories 712.3 }` | `distance 10200400, moving 3130, elevation 84250, hr 152, hrMax 178, calories 712` |
  | the same through `copySummary` (hr and hrMax removed) | `distance 10200400, moving 3130, elevation 84250, calories 712` |
  | a run's default columns (distance, moving, elevation, hr), `copySummary` | `distance 10200400, moving 3130, elevation 84250` |
  | a ride's default columns, `{ 40500 m, 5400.2 s, 312.7 m, cadence 86.4 "rpm", 980 kcal }` | `distance 40500000, moving 5400, elevation 312700, cadence 86` |
  | a swim's default columns, `{ 1500 m, 1925.6 s, 400 kcal }` | `distance 1500000, moving 1926` |
  | a run's default columns, indoors (no distance), `moving 1800` | `moving 1800` only |
  | elevation 0 and calories 0 | elevation 0 kept, calories left out |
  | moving 360000 s | moving left out (over `MAX_MOVING`) |
  | a run's columns with a cadence in `"rpm"` | cadence left out (a ride's rpm never goes into a run's spm) |
  | a tracker with only `distance` on, no distance in the summary | `[]`, so `.noFigures` |
  | a tracker with only `hr` on, `{ 10200.4 m, hr 151.6 }`, routes off | `hr 152` (an overlay row), `copySummary` `[]`, so no copy (C-217) |

  `storedRoute` on a straight 3 km line north from 51.5, −0.12 (301 points, one every 10 m and 3 s,
  as `{ lat, lon, t }`): Public gives `{"polyline":"itjyH~lV_cB?","trimmed":500}`, 2 points from
  51.50549 to 51.52149, each 610 m as the crow flies from its end of the line. A private space
  gives `{"polyline":"_riyH~lVsgD?"}`, whole. Off gives nil. A 0.9 km line gives nil for Public and
  2 points for a private space. A workout that never moved (every point in one place) gives nil.
  A 0,0 first fix, points out of time order, or a stale first fix 5 km away and 2 minutes earlier
  give the same Public route as the clean line.

  Units (§5.2, JS `toStored`): 71400 g (71.4 kg) → 714000 at g @ 1; 71430 g → 714300; 250 mL → 2500
  at ml @ 1, and `fromStored(2500, 1)` = 250; 0.234 × 100 → 234 at % @ 1; 0.095 g → 1 at g @ 1
  (why caffeine is never mass); −2.5 → −2 at scale 0. 07 `recogniseUnit`: `kg` → mass, `mL` and
  `ml` → volume, `km` → distance; `mg`, `steps`, `%`, `bpm`, `kcal` and `h` → nil. 07
  `cleanMeasure` keeps `dimension: mass` on a number `value` tracker with a `health` key, and drops
  it with a `connection` or on a counter.

  The plan's own cases (no JS counterpart; assert them in Swift): a `fromThisApp` workout is
  `.ownWrite` even when its sport matches; an rkey another tracker holds is `.elsewhere` and isn't
  in `overlay`; an rkey in `ledger.copied` that isn't stored is `.deletedHere`; a hand-logged 10 km
  row on the day pairs with a 10.18 km Health run (`.matched`, `sameAs` gains the pair); with
  routes on, a workout with no route that ended 10 minutes before `now` is in `waiting` and not in
  `copies`, and one that ended 20 minutes before is in `copies` with no route; the overlay keeps
  `hr` and `hrMax`, and `copies` never has them.

  Step 2's gate (JS `routeParse.importProblem` at `2ac5180`, run 2026-12-17, and again at `7ad3c23`): `{ startedAt
  "2026-12-12T08:00:00.000Z", moving 0, calories 300 }` and `{ …, distance 0, moving 0, hr 140 }`
  → `no-figures`, so `.noFigures` before anything held is looked at, even on a tracker whose
  `calories` or `hr` column is on; `{ startedAt null, distance 5000, moving 1800 }` → `no-start`;
  `{ …, moving 1 }` → nil. A tracker with private routes whose `routeWriteState` is
  `unavailable`, or one in a space with routes set, has `routes` nil: `needsRoute` is empty and no
  copy carries a route.

---

## 12. Not verified yet (check on a device or ask Apple)

**Answered on an iOS 27.2 simulator, 2026-12-23 to 24:** items 1, 3, 8, 10, 16 and 17 whole and 2
for workouts, each in its line. The rest, and a background wake, a locked phone, a Watch's
workouts and a second device, need a phone. So do years of real data: 26 §6.5 has what to look at.

1. What a save does with an equal or lower `HKMetadataKeySyncVersion`. **Equal replaces the sample;
   lower is ignored, with no error. After a delete any version is taken.**
2. Whether sync-id replacement covers `HKWorkoutBuilder.finishWorkout()` (**yes: one workout left, the
   newer**) and `HKStateOfMind` (not tried).
3. Whether `HKStateOfMind` accepts empty `labels`/`associations`. **It does.**
4. Which types refuse **share** authorization. Docs confirm only `walkingHeartRateAverage`.
   `appleExerciseTime`, `appleStandTime`, `appleStandHour` and `appleMoveTime` are believed disallowed.
   We never request them for writing.
5. Whether a correlation type in an auth set throws. We request systolic and diastolic only, per the 26.1 notes.
6. The status of the iOS 27 `HKStatisticsCollectionQueryDescriptor` empty-bucket report in 27.1 and 27.2 (no Apple reply).
7. Whether `enableBackgroundDelivery` registration persists across launches. We call it every launch anyway.
8. The exact limited-history choices. A developer reports "Past 30 Days and Future Data" vs "All Recorded
   Data and Future Data". Apple's docs say only "a recent limited window". **Those are the words, on a
   second page after the types. The boundary is the moment of the grant less 30 days, so the first
   whole day is the next one.**
9. The unit text and aggregation style of `heartRateVariabilityRMSSD` (the doc page has no discussion yet).
10. Whether HealthKit prorates cumulative samples that straddle a day boundary in per-day
    `HKStatisticsQueryDescriptor` runs the way the collection query does. **It doesn't (§5.2).**
11. Apple Health's own convention for which day a night of sleep belongs to (we use 18:00 → 18:00, ending on the wake day).
12. Whether Swift 6.4 / SE-0463 imports `HKObserverQueryCompletionHandler` as `@Sendable` in any context.
    The `ObserverAck` box is harmless either way. Also whether the handler may be called from a thread other
    than the update handler's (assumed, not documented).
13. **App Review's stance on publishing HealthKit-derived values to a world-readable PDS**, even with
    consent. This is the largest risk (§8), and an owner decision.
14. Whether custom metadata keys starting with `HK` are rejected (believed reserved, not stated on the current pages).
15. Whether the 26.1 blood-pressure fix lets a `.bloodPressure` correlation with other than one systolic and one
    diastolic sample save (the note reads as a bug fix; we always write exactly one of each).
16. Workouts (§7.6), none of which were in the 2026-10-20 pass: the `HKWorkoutActivityType` cases
    and distance types in §7.6's sport table (`.distanceRowing` above all); `.cyclingCadence` and its
    unit; `HKQuery.predicateForWorkouts(with:)`; `HKMetadataKeyElevationAscended` and its value
    type; whether `workout.statistics(for:)` needs read permission for each quantity type. **All as
    §7.6 has them, the elevation a quantity. `statistics(for:)` needs none of its own: a run gave its
    calories after Active Energy was refused on Apple's sheet. So asking a column's type is for
    the person to see, never a condition for its figure; the columns decide (I-123).**
17. Routes: `HKSeriesType.workoutRoute()` as a read type and as an observer type; reading the
    locations through `HKWorkoutRouteQuery` or a descriptor; whether a route sample can be saved
    after its workout (the 15-minute wait); that a negative `horizontalAccuracy` marks an invalid
    fix; that reading a route's locations needs no Core Location permission or purpose string. **All
    yes. HealthKit keeps such a fix as given, so the app leaves it out itself.**
18. That a workout another device of this app saved has `HKSource.default()` as its source here.
    The sync-id prefix check covers it either way.
19. Whether `HKWorkout.uuid` is stable across a person's devices once Health syncs it. If it isn't,
    two devices key one workout two ways, and §7.6's step 8 (the 60 s and 2 % match) is what keeps
    one row.

---

## Sources

Primary (Apple):

- HealthKit updates (June 2026 / June 2025): https://developer.apple.com/documentation/updates/healthkit
- iOS & iPadOS 27 release notes (HealthKit): https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes
- iOS & iPadOS 27.2 RC, 26, 26.1, 26.2, 26.6 release notes: https://developer.apple.com/documentation/ios-ipados-release-notes
- Xcode 27 release notes (Swift 6.4, iOS 27 SDK): https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes
- Authorizing access to health data (limited history, the SwiftUI modifier): https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data
- `getEarliestAuthorizedSampleDate(for:completion:)` / `earliestAuthorizedSampleDate(for:)`: https://developer.apple.com/documentation/healthkit/hkhealthstore/getearliestauthorizedsampledate(for:completion:)
- `earliestPermittedSampleDate()`: https://developer.apple.com/documentation/healthkit/hkhealthstore/earliestpermittedsampledate()
- `requestAuthorization(toShare:read:)`: https://developer.apple.com/documentation/healthkit/hkhealthstore/requestauthorization(toshare:read:)
- `healthDataAccessRequest(store:shareTypes:readTypes:trigger:completion:)`: https://developer.apple.com/documentation/swiftui/view/healthdataaccessrequest(store:sharetypes:readtypes:trigger:completion:)
- `healthDataAccessRequest(store:objectType:predicate:trigger:completion:)`: https://developer.apple.com/documentation/swiftui/view/healthdataaccessrequest(store:objecttype:predicate:trigger:completion:)
- Setting up HealthKit; entitlements: https://developer.apple.com/documentation/healthkit/setting-up-healthkit, https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.healthkit, https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.healthkit.background-delivery, https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.healthkit.access
- `HKHealthStore`: https://developer.apple.com/documentation/healthkit/hkhealthstore
- `HKObserverQuery`, Executing Observer Queries, `HKObserverQueryCompletionHandler`, `enableBackgroundDelivery`: https://developer.apple.com/documentation/healthkit/hkobserverquery, https://developer.apple.com/documentation/healthkit/executing-observer-queries, https://developer.apple.com/documentation/healthkit/hkobserverquerycompletionhandler, https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:)
- Query descriptors: https://developer.apple.com/documentation/healthkit/hkstatisticscollectionquerydescriptor, https://developer.apple.com/documentation/healthkit/hkstatisticsquerydescriptor, https://developer.apple.com/documentation/healthkit/hksamplequerydescriptor, https://developer.apple.com/documentation/healthkit/hkanchoredobjectquerydescriptor, https://developer.apple.com/documentation/healthkit/hksamplepredicate, https://developer.apple.com/documentation/healthkit/running-queries-with-swift-concurrency
- Statistics: https://developer.apple.com/documentation/healthkit/hkstatisticsoptions, https://developer.apple.com/documentation/healthkit/hkstatistics, https://developer.apple.com/documentation/healthkit/hkquantityaggregationstyle
- Metadata: https://developer.apple.com/documentation/healthkit/hkmetadatakeysyncidentifier, https://developer.apple.com/documentation/healthkit/hkmetadatakeysyncversion, https://developer.apple.com/documentation/healthkit/hkmetadatakeyexternaluuid, https://developer.apple.com/documentation/healthkit/hkmetadatakeywasuserentered, https://developer.apple.com/documentation/healthkit/hkmetadatakeytimezone
- Deleting: https://developer.apple.com/documentation/healthkit/hkhealthstore/deleteobjects(of:predicate:withcompletion:), https://developer.apple.com/documentation/healthkit/hkdeletedobject/metadata
- `HKQuery` predicates: https://developer.apple.com/documentation/healthkit/hkquery
- State of mind: https://developer.apple.com/documentation/healthkit/hkstateofmind; WWDC24 "Explore wellbeing APIs in HealthKit": https://developer.apple.com/videos/play/wwdc2024/10109/
- Workouts: https://developer.apple.com/documentation/healthkit/hkworkoutbuilder, https://developer.apple.com/documentation/healthkit/hkworkout, https://developer.apple.com/documentation/healthkit/hkliveworkoutbuilder; WWDC26 "Deliver workout insights with HealthKit workout zones": https://developer.apple.com/videos/play/wwdc2026/207/
- Sleep, menstrual, menopause: https://developer.apple.com/documentation/healthkit/hkcategoryvaluesleepanalysis, https://developer.apple.com/documentation/healthkit/hkcategorytypeidentifier/menstrualflow, https://developer.apple.com/documentation/healthkit/hkcategoryvaluevaginalbleeding, https://developer.apple.com/documentation/healthkit/recording-and-querying-menopausal-state, https://developer.apple.com/documentation/healthkit/hkcategorytypeidentifier/menopausalstate
- HRV: https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/heartratevariabilityrmssd, https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/heartratevariabilitysdnn
- Medications: https://developer.apple.com/documentation/healthkit/hkmedicationdoseevent, https://developer.apple.com/documentation/healthkit/hkuserannotatedmedicationquerydescriptor; WWDC25 "Meet the HealthKit Medications API": https://developer.apple.com/videos/play/wwdc2025/321/
- `HKError.Code`: https://developer.apple.com/documentation/healthkit/hkerror/code
- Protecting user privacy: https://developer.apple.com/documentation/healthkit/protecting-user-privacy
- App Review Guidelines 5.1.3: https://developer.apple.com/app-store/review/guidelines/#health-and-health-research
- HIG, HealthKit: https://developer.apple.com/design/human-interface-guidelines/healthkit

Secondary (developer reports, not Apple statements):

- "iOS 27 Health permissions: a reckoning is coming", Apple Developer Forums 842499: https://developer.apple.com/forums/thread/842499
- "HKStatisticsCollectionQueryDescriptor intermittently returns no data … on iOS 27", forum 838450: https://developer.apple.com/forums/thread/838450
- "Observe HealthKit data changes with locked iPhone", forum 730202: https://developer.apple.com/forums/thread/730202

Repo context used: `lexicons/app.ethogram.number.json` (`#connection`, `#rating`, `#goal`),
`lexicons/app.ethogram.entry.json` (`auto`, `backfill`, `startedAt`/`endedAt`, `fields`),
`lexicons/app.ethogram.time.json` (`categories`), `lexicons/app.ethogram.dataset.json` (`#field`),
`src/utils/tid.js` (`deterministicEntryRkey`, `deterministicRkey`), and the CLAUDE.md descriptions of
`syncConnectedTracker` and the outbox.

---

## Verification log

Adversarial pass on 2026-10-20 against Apple's DocC JSON (`developer.apple.com/tutorials/data/documentation/…`),
the iOS & iPadOS 26, 26.1–26.6, 27 and 27.2 RC release notes, the Xcode 27 release notes, the WWDC24 10109 /
WWDC25 321 / WWDC26 207 session pages, the App Review Guidelines, the HIG (HealthKit) JSON, and forum threads
838450 and 842499. Swift checks used `swiftc` 6.4.1 on Linux.

**Counts.** 63 claims checked (every type, method, initializer and modifier in the snippets, with signatures,
optionality and availability, plus entitlements, Info.plist keys, deprecations, release notes, quotes and
Sendable conformances). 14 were wrong or overstated and are fixed in place. 3 more are now marked
**[unverified]**.

**Confirmed (selection).** `earliestAuthorizedSampleDate(for: Set<HKObjectType>) async throws -> [HKObjectType : Date]`
and the completion form (iOS 27.0), the limited-history quotes and the end-date boundary, release note 172310874.
`heartRateVariabilityRMSSD`, `menopausalState`, `HKCategoryValueMenopausalState` (`.menopause/.perimenopause/.none`),
`bleedingAfterMenopause` and every workout-zone symbol are iOS 27.0, including
`setCustomZoneConfiguration(_:for:) async throws`, `zoneConfiguration(for:) async throws -> …?`,
`zoneGroup(for:) -> …?`, `zoneGroupsByType: [HKQuantityType : HKWorkoutZoneGroup]?` and
`workoutBuilder(_:didUpdateWorkoutZone:)`. `hypertensionEvent` is 26.2,
`HKUserPreferencesDidChangeMessage` (a `MainActorMessage`) is 26.4, and the medications API and
`recoverActiveWorkoutSession` are 26.0. All descriptor initializers and `result(for:)` return types match
(`HKStatisticsQueryDescriptor.result` returns `HKStatistics?`; `newAnchor` is non-optional), as do all
`HKSamplePredicate` builders, `HKQuery` predicates (`predicateForSamples(withStart:end:options: = [])`),
`HKStatistics` accessors, the `HKUnit` factories (all 20), and the `HKWorkoutBuilder` async forms
(`beginCollection(at:)`, `endCollection(at:)`, `finishWorkout() -> HKWorkout?`). The `HKStateOfMind`
initializer matches, and both `healthDataAccessRequest` declarations match verbatim. Also confirmed:
`backgroundTask(_:action: @escaping @Sendable (D) async -> R)`, the entitlement keys,
`UIRequiredDeviceCapabilities` `healthkit`, the locked-device cache-and-merge behavior, the three-missed-acks
rule, the sync-id replacement rule, `HKDeletedObject.metadata` keeping only the two sync keys, the 24-hour
sample advice, the HIG quotes, the 5.1.3 and "Protecting user privacy" quotes, and the Sendable list in §3
(every class listed conforms to `Sendable`; `HKWorkoutConfiguration` and `HKStatisticsCollectionQueryDescriptor`
don't).

**Compiled.** The pure TrackerKit parts (`LocalDay`, `Intervals`, `MoodMapping`, `HealthSyncID`, `DerivedEntry`/
`EntryOp`/`reconcile`, `DayValue`) compile in `-swift-version 6` and pass the spot checks again: a 25-hour London
day, a 25-hour 18:00 window across the October change, 1…5 ↔ −1…1 round-trips, and the reconcile put/delete set.
The §5.4 concurrency shape (the actor with a `nonisolated let` `Mutex`, the `@Sendable` update handler,
`ObserverAck`, `Task` hops, the revised drain/commit, a non-Sendable descriptor run from the actor, a `[String: Any]`
passed to an async method) compiles against a mock module that reproduces the SDK's conformances and
signatures. It compiles both with the default isolation and with `-default-isolation MainActor` plus
`NonisolatedNonsendingByDefault`. Capturing the raw completion handler in `Task {}` fails with "passing closure
as a 'sending' parameter risks causing data races", which confirms the box is needed. Note: these diagnostics
appear only with `-emit-sil` or a full build; `-typecheck` misses them. The SwiftUI and real HealthKit
snippets still need an Xcode 27 build.

**Corrections (old → new).**

1. §1, 26.1: "an `HKCorrelation` of type `.bloodPressure` must contain exactly one systolic and one diastolic
   sample" → the note lists as *fixed* a save failure for correlations that don't hold exactly one of each. It's a
   bug fix, not a rule. One of each is still what we write (§6.6 snippet comment updated to match).
2. §1, 26.4: the message "replaces observing the `HKUserPreferencesDidChange` name" → it's a typed alternative;
   the name isn't deprecated.
3. §1 deprecations: `predicateForCategorySamples(with:value:)` had no version and a replacement Apple doesn't name
   → deprecated in iOS 27.2; DocC's replacement is `predicateForSamples(_:value:)` (or `predicateForSamples(equalTo:)`).
4. §2: "App Review rejects it when unused" → "may reject" (Apple's wording).
5. §3 table: the not-Sendable column omitted `HKStatisticsQueryDescriptor` (used in `dayValue`),
   `HKActivitySummaryQueryDescriptor` and `HKUserAnnotatedMedicationQueryDescriptor` → added.
6. §3 and §5.4: "HealthKit lets you call it from any thread" (stated as fact) → **[unverified]**: the docs name no
   thread requirement.
7. §4 `requestAccess` doc comment: "Throws if … the usage strings are missing" → missing usage strings *crash*
   (Apple's warning). Only unavailability throws.
8. §4 `canWrite`: `allSatisfy` on an empty `shareTypes` returned `true`, reporting steps and sleep as writable →
   guarded with `!metric.shareTypes.isEmpty`.
9. §5.4 `drainChanges` saved the anchor **before** `processChanges` ran, so a kill in between lost the changes
   for good → `drainChanges` returns `(Changes, HKQueryAnchor?)`, and `handleChanges` commits after
   processing. Also added a note that a nil anchor drains the whole history (Apple: "Pass nil to receive all the
   matching samples"), so do the first drain at link time. The "Apple's loop uses `&&`" remark is now confirmed
   and quoted.
10. §6.1 `HKMetadataKeySyncVersion` "from `createdAt`/`updatedAt` … deterministic across devices" → `…entry` has
    no `updatedAt`, and `trackerStore` preserves `createdAt` on edit (`existing?.value?.createdAt || nowIso()`),
    so that version never grows and HealthKit (which replaces only on a *greater* version) would ignore every
    edit. Now: the save time in ms, plus a device-local content-hash map so unchanged records aren't re-saved.
    Clock skew is an accepted risk, and an optional entry `updatedAt` is proposed in §10. Summary point 3,
    invariant 6 and the `HealthSyncID.version` parameter were updated to match.
11. §7.2 invariant 5 (and the §9 water row): "upsert our contribution as `T − others`" with
    `excludingOwnSamples: true` → wrong whenever preset-tap event samples exist. The source filter drops them,
    so the day would total `T` plus the taps. Now `c + (T − D)`, with `D` the all-source day total and `c` our
    current contribution.
12. §9 stand hours: `wheelchairUse() == .yes` (wouldn't compile: the method throws and returns an
    `HKWheelchairUseObject`) → `try store.wheelchairUse().wheelchairUse == .yes`.
13. §6.4: `ValenceClassification(valence:)` presented as total → it's a failable `init?`. "A 7-point valence"
    → valence is continuous in [−1, 1]; the seven bands are the classification.
14. §6.1: "Custom keys must not start with `HK`" (stated as fact) → **[unverified]**. The `HKObject.metadata`
    page lists the value types (`NSString`/`NSNumber`/`NSDate`) but doesn't mention a reserved prefix.

Additions: §6.3 now warns that `maximumAllowedDuration` raises an Objective-C exception when
`isMaximumDurationRestricted` is false. §6.6 notes that `HKCorrelationType`'s overview mentions using
correlation types to request permission, and that background delivery rejects correlation types. §8 quotes 5.1.3(i)
in full. §12 gains items 14 and 15.

**Residual concerns.**

- No iOS SDK here. `LinkHealthButton`, `TrackerApp`/`AppDelegate`, `AnchorStore` (`.completeFileProtectionUntilFirstUserAuthentication`)
  and the real HealthKit calls were checked against DocC signatures, not compiled. The claim that Apple's sample
  (mutating `@State` in the `@Sendable` completion) is a Swift 6 error is reasoned, not compiled.
- Whether `HKStatisticsCollectionQueryDescriptor.result(for:)` is `nonisolated(nonsending)` or concurrent in the
  shipped overlay isn't visible in DocC. The pattern compiles either way on the mock.
- The 18:00 sleep window, equal-version save behavior, sync-id replacement for `HKWorkout`/`HKStateOfMind`,
  empty `labels`, share-disallowed types, registration persistence and the forum-838450 regression stay
  open (§12). The forum thread now also carries a user report that choosing "Limited access" avoids the empty
  buckets while "Full access" still fails.
- Cumulative-sum de-duplication across sources could, in principle, merge an instant water sample of ours with
  another app's sample at the same instant. Not documented either way **[unverified]**.
- With wall-clock sync versions, two devices that edit the same entry within clock-skew distance can let the
  older edit win in Health. The owner should decide on the entry `updatedAt` proposal (§10).

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against the web at `71efad6` (PRs #158 to #164) with `git diff
80b1978 71efad6` on every web file this spec cites.

**Changed.**

- §7.3: what surrounds the pure diff, from `trackerStore.js` at `71efad6`:
  signed out the pass returns at once (`syncConnectedTracker`'s `!agent ||
  !did`) and every store mutation refuses before any optimistic change
  (the new `noAccount` guards, #159; 02 §1.19); the tracker is checked
  again before enqueuing, which also covers a new tracker the server
  refused for good (`state.refused`, #158); a refused entry put is reverted
  with the store's dropped-write toast and derived again on the next pass.
- §0 item 6 and §8: I-12 is decided (25 supersedes the recommended
  design; 00 §8); the instruction to add it to the web's
  `docs/design/decisions.md` is gone, since that file holds only the web's
  D-1 to D-23; D-8 (decided 2026-10-20) fixed `SpaceCopy.notEncrypted`'s
  words (00 I-1). §8 keeps its quotes.

**Checked and unchanged.** `syncConnectedTracker`, `syncAllConnections`,
`refreshConnection`, `backfillConnectedTracker` and `backfillWithFeedback`
are byte-identical at both commits, so §7.3's diff, its modes and §7.4
still mirror them. `src/utils/tid.js` (`deterministicEntryRkey`,
`deterministicRkey`) and the four lexicons §10 reads did not change.
`scripts/preview/fixture.mjs` gained the variants `no-trackers`,
`all-archived` and `reminders-off` but its base sample account is the same,
so §11's fixture note stands. §8's "access control, not encryption"
paraphrases CLAUDE.md, which still says so, and quotes no web sentence.
Nothing here names the app. I-13 to I-16 are untouched by D-8, D-22 and
D-23: signed out (D-22) a tracker page shows the record's setup and no
entries (`RemoteTracker.jsx`), so a Health figure reaches a visitor only as
25 §7 says.

## Update log (2026-12-16: web 71efad6 → ddecb23)

Read against the web at `ddecb23` (Phase 8: units P8.1, metrics P8.2, private fields P8.3, areas
P8.4, workouts P8.5 and P8.7, routes P8.6; D-24 to D-28) with `git diff 71efad6 ddecb23` on every
web file this spec cites, and the new files read whole at `HEAD`: `src/utils/route.js`,
`workout.js`, `routeParse.js` (`summarise`, `sourceIdOf`, `sportFromFit`), `workoutImport.js`,
`units.js`, `measureRecord.js`, `fieldPrivacy.js` (`splitRow`), `tid.js` (`tidFrom`),
`trackerStore.js` (`importWorkouts`, `heldEntryRkeys`, `routeWriteState`), `checkinFlow.js`
(`importedRowsOn`) with `hooks/useCheckinFlow.js`, the entry and dataset lexicons,
`docs/design/companion-app.md`, `decisions.md` D-24, D-25 and D-28, `spec.md` §10.30 and §10.31,
`plan.md` and `src/constants/legal.js`. 25 was read for its rules only; its own update goes to a
second writer, who gets this log's items for 25 in the report. Every vector in §11 comes from
running the web's JS at `ddecb23` (Node 22, `TZ=Europe/London`, `en-US`).

| Section | Change | Web source at HEAD |
|---|---|---|
| §0 | Items 7 (workouts into a workout tracker, built as a file import builds them) and 8 (base units) added | `docs/design/companion-app.md`; D-24, D-25, D-28 |
| §1 | Workout zones: not stored, because a workout tracker's columns are fixed; at most a reading on the device, out of v1 | `src/utils/workout.js` (`WORKOUT_FIELDS`) |
| §4 | A workout tracker's link is `read` only; its read types follow its columns and routes (the new table) | `workout.js` (`WORKOUT_FIELDS`, `SPORTS[].cadenceUnit`, `routesOf`); `companion-app.md` "Background sync and battery" |
| §5.2 | Units: measured trackers are read in the base unit and stored at the fixed scale with 01 `toStored`; `preferredUnits(for:)` is no longer read for storage; the conversion table; caffeine is never a mass; a `health` key keeps the measure | `src/utils/units.js` (`DIMENSIONS`, `recogniseUnit`), `scale.js` (`toStored`), `measureRecord.js` (`cleanMeasure`); D-24, D-25 |
| §5.3 | A workouts paragraph pointing to §7.6 | (none) |
| §6.2 | Writes start from the stored figure: `fromStored`, then the base `HKUnit`, never the display unit or the pin; no cups | `units.js`, `scale.js` (`fromStored`) |
| §6.5 | A workout this app saves never comes back as a workout tracker's row | `companion-app.md` |
| §7.2 | Invariant 4: a workout tracker skips every workout this app wrote. Invariant 5: `T`, `D` and `c` in base units. Invariant 6: workout rows key by `importRkey` and are additive only | `route.js` (`importRkey`), `tid.js` (`tidFrom`) |
| §7.6 | New: the row, the sports, the figures, the route, the seam (`HealthSource.workouts`, `route`), `HealthWorkouts`, `HealthWorkoutLedger`, the plan, copying, the view, deletion, check-ins, waking, one reader per sport | `trackerStore.js` (`importWorkouts`, `heldEntryRkeys`, `routeWriteState`); `route.js` (`importRkey`, `importTimes`, `sameWorkout`, `sameDistance`, `storedRoute`); `workout.js` (`importFields`, `SPORTS`, `cleanRoutes`, `MAX_MOVING`); `workoutImport.js` (`rowIsWorkout`); `routeParse.js` (`summarise`); `fieldPrivacy.js` (`splitRow`); `checkinFlow.js` (`importedRowsOn`); `leveling.js` (`XP.autoEntry`); `companion-app.md`; spec.md §10.31 |
| §8 | Item 7: workouts, routes and heart rate (a Public route is on the firehose for good; a private one is access control, not encryption; Health heart rate stays on the device) | `src/constants/legal.js` ("A public route is public for good once saved."); spec.md §10.30 |
| §9 | The intro (25's sensitive rows are R only, C-94; dimensions); distance, weight, water and caffeine rows in base units; the Workout log row replaced by the workout tracker row; the number and dataset bullets | `units.js`, `workout.js` |
| §10 | No lexicon change needed for workouts; the link's `unit` is moot on a measured tracker | `lexicons/app.ethogram.entry.json` (`route`, `startedAt`, `endedAt`), `…dataset.json` (`entryMode`, `sport`, `routes`) |
| §11 | Workout, route and unit vectors from the JS, and the plan's own cases | the scripts below |
| §12 | Items 16 to 19 (workout and route HealthKit names, the source of another device's saves, the uuid across devices) | (none) |

The vectors came from five throwaway scripts in the session's scratch directory (not in the
repo). Three import `route.js`, `workout.js`, `units.js`, `scale.js` and `tid.js` from `src/`
(`importRkey`, `importTimes`, `sameWorkout`, `sameDistance`, `workoutColumns`, `importFields`,
`SPORTS`, `DIMENSIONS`, `toStored`, `fromStored`, `recogniseUnit`, `tidFrom`), one builds a
straight 3 km line of `{ lat, lon, t }` points for `storedRoute`, and one runs `measureRecord.js`'s
`cleanMeasure`. `git diff --stat HEAD -- src lexicons` was empty, so the
working tree they imported is `ddecb23`.

**Checked and unchanged.** `syncConnectedTracker`, `refreshConnection`, `backfillConnectedTracker`
and `backfillWithFeedback` are byte-identical at `71efad6` and `ddecb23`, so §7.3's diff, its modes
and §7.4 still mirror them (and `AutoEntryDiff` still serves every substrate but a workout
tracker). `tid.js`'s `deterministicEntryRkey` and `deterministicRkey` are unchanged; the file only
gained `tidFrom`, which `importRkey` uses. The number lexicon gained measures and `metrics`, and the time
lexicon `metrics` (P8.1, P8.2), none of which a Health link reads or writes: a metric is derived, never
stored (07), so Health-filled entries feed metrics as any entry does. §6.1's metadata contract, §6.3,
§6.4, §6.6 and §6.7, §7.1's directions, §5.4's observer code (an object type already gets
`.immediate`), §5.5 and §2's setup need no change: no new entitlement, purpose string or
background mode. The purpose strings (§2) already say "such as steps or sleep", which covers
workouts. Areas (P8.4) and private columns (P8.3) change no Health path: a part is written by the
store's split, never by the engine. §8's "access control, not encryption" still paraphrases
CLAUDE.md. Nothing here names the app.

**Not verified.** No iOS SDK here, so every HealthKit name §7.6 adds is **[unverified]** (§12
items 16 to 19): the activity types and distance types per sport, `.distanceRowing`,
`.cyclingCadence`, `predicateForWorkouts(with:)`, `HKMetadataKeyElevationAscended`, the route
query and `HKSeriesType.workoutRoute()`, whether a route sample can land after its workout, the
`horizontalAccuracy` rule, whether reading a route needs a Core Location permission, and whether
`HKWorkout.uuid` is the same on each of a person's devices.
The Swift in §7.6 is a sketch at 00's conventions. It wasn't compiled, because 09's `WorkoutSummary`,
02's `importWorkouts` and 25's `HealthLink` aren't written in Swift yet. 09's real name for the
summary type wins over `WorkoutSummary`.

**Verification (adversarial), 2026-12-16.** A second reader checked about 110 of this update's
claims against the web's JS at `HEAD` (read with `git show`; `src/` and `lexicons/` there equal
`ddecb23` but for `legal.js`'s supporter lines and date, which this spec doesn't quote). Every §11
vector was run again in fresh scripts (Node 22, `TZ=Europe/London`, `en-US`) and matched:
`importRkey` (every key, sub-millisecond input truncated, null for an empty source id),
`importTimes` (exactly 48 h is not backfill, 48 h plus 1 ms is, measured from the start; an end
before the start drops `endedAt`; no `now` is backfill), `sameWorkout` (60 s in, 61 s out, the
start alone without a distance) and `sameDistance`, `importFields` (all six cases, elevation 0
kept, calories 0 dropped, moving outside 1 to 359999 dropped, an rpm cadence into a run dropped),
`toStored`/`fromStored`, `recogniseUnit` (`mg`, `cup`, `%`, `bpm`, `kcal` null), `tidFrom`,
`DIMENSIONS`, and `storedRoute` (public, private, off, short, indoor, a 0,0 first fix, out of
order, a stale fix; `unlisted` gives null). Also checked: `importWorkouts`' order of refusals,
`record.visibility`, a held row's kept note, title, photos, backfill and route; `routeWriteState`,
`privatePartSpace`, `partsUnreachable` and `heldEntryRkeys`; `cleanMeasure`'s amount and
number-column rule; `importedRowsOn`; `XP.autoEntry` 3 and `backfill` scoring nothing; the four
connection functions byte-identical at `71efad6`; `tid.js` changed only by `tidFrom`; §8's quote
of the privacy page. Corrections:
- §7.6 "Copying": the store waits (`routes: "loading"`) only for a private route; a new row's
  private column is dropped while the personal space is still being looked up, and a Health copy
  is never made again, so the pass now waits for the part space (still loading: no call; known
  unreachable: the private cells removed before the call). The `TrackerStore+HealthWorkouts.swift`
  row below says so.
- The app file `Tracker/Platform/Health/HealthWorkoutReads.swift` is now
  `HealthSync+Workouts.swift` (the table below and N6.3c): 25's TrackerKit type
  `HealthWorkoutReads` lives in `Util/Health/HealthCopyScope.swift`, and an app file of the same
  name that doesn't declare it would mislead.

Still unverified after this pass: every HealthKit name (no SDK), the Swift (not compiled), 09's
and 02's Swift names (`WorkoutSummary`, `importWorkouts`' added arguments, C-211), and the
plan's own design choices (step 9's keep order, the 15-minute `waiting` rule), which have no web
counterpart to check against.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read with `git diff ddecb23 2ac5180` on every web file this spec cites. Of those, CLAUDE.md,
`decisions.md`, `plan.md`, `spec.md`, `legal.js` and `trackerStore.js` changed, all for P9.1
(several accounts, D-29) or the Atmosphere wording; `syncConnectedTracker`, its three siblings,
`importWorkouts`, `heldEntryRkeys`, `routeWriteState` and `privatePartSpace` are byte-identical,
and `legal.js`'s "A public route is public for good once saved." is unchanged. Nothing here says
atproto to a person. Built TrackerKit read: `Model/Defs/HealthLink.swift`, `EntryDefs.swift`
(`RouteValue`), `LensRoundTripTests.healthLink`.

| Section | Change | Rests on |
|---|---|---|
| §4 | `requestAccess` takes `HealthLinkDirection`; "Where it lives": the enum's ids and `isWritable` in TrackerKit, `readTypes`/`shareTypes` in the app's `HealthMetric+HealthKit.swift`; `HealthLink.metric` stays a `String`, parsed with `HealthMetric(rawValue:)` | 00 §4.1, §5; K1.2 as built |
| §4 | `HealthSyncError` gains `notQuantity` | §5.2 below |
| §5.2 | `DailyAggregation` becomes an app extension on TrackerKit's `HealthAggregation`: `statisticsOptions` and `quantity(in:)`, nil for `count` and `any`; the two reads throw `notQuantity` for them rather than answer no days | 00 §5; §9's stand hours, toothbrushing, "Meditated today?", "Worked out today?" |
| §7.3 | `syncConnectedTracker` unchanged through `2ac5180`; sign-out stops observers only for types no other account links, and with another account here carries on; new bullet "One account at a time": the pass acts as `tokens.activeDid()`, observers stay for every account's links, a switch's `sessionGen` drops a pass in flight, `StoreSignOut.leaving`'s three cases, the overlay and ledger removed per DID (C-216) | 03 §2.2a; 02 §3.7, §3.10, C-127, C-128; 25 §9.7, C-47 as amended |
| §7.6 | The row table, the route paragraph, the seam and the plan make 09's Swift calls by name (`WorkoutRoute.importRkey`/`importTimes`/`storedRoute`/`sameWorkout`/`sameDistance`, `Workout.importFields`, `WorkoutImport.readerRoutes`/`rowShape`/`rowIsWorkout`/`importRows`) and copy none | 09 §2.6.6, C-184, C-185 |
| §7.6 | The route reads `routes = WorkoutImport.readerRoutes(tracker, writeState: store.routeWriteState(tracker))`, not `tracker.routes.visibility`: nil in a space or where a private route has nowhere to go, and then no route is read; `needsRoute` and `plan` take `routes` | 09 §2.6.6 step 4; `useWorkoutImport.js` (`writeState === 'unavailable' ? null : routeVisibility(tracker)`) |
| §7.6 | Plan step 2 adds `WorkoutFile.importProblem(summary, cal:)` (`.noStart`, `.noFigures`), before anything held, as `importCandidates` reads `problem` first; step 10 keeps `.noFigures` for figures that fill no column | 09 §2.6.6 step 2; `workoutImport.js` |
| §7.6 | `HealthWorkoutCopy.fields: [JSONValue]`; `HealthSource.route(of:visibility: RouteVisibility)` returns storedRoute's `.raw`; `HealthWorkout.sport`, `workouts(sport:)` and `reader(sport:)` take `SportID`; `HealthWorkouts.rkey` takes `cal`; `HealthWorkoutSkip.noStart`; copies reach 02 as `ImportWorkout` built by 09's step 7 | C-184; 09 §3.4, §3.7; 02 §3.2 (`ImportWorkout`); K1.2 (`SportID`, `RouteValue`) |
| §8 | `decisions.md` is D-1 to D-29 | `decisions.md` at `2ac5180` |
| §10 | `#healthCategory` declared (`category`, `activity`: `mindful` or a sport id); Swift `HealthCategoryMap`; `categoryMap` typed; `aggregation` stays seven | K1.2 report (undeclared); 00 §4.1's `HealthLink.swift` row |
| §11 | Step 2's gate and the `routes` nil cases | JS `importProblem` at `2ac5180`, run 2026-12-17 (Node 22, `TZ=Europe/London`) |
| §4, §5.2 | `HealthMetric+HealthKit.swift` and the `HealthAggregation` extension are `nonisolated extension`s (a plain one in the MainActor-default app can't be read by the `HealthSync` actor: swiftc 6.4.1, `-default-isolation MainActor`, run 2026-12-17); `LinkHealthButton.direction` is `HealthLinkDirection` | 00 §6.1, 00 §4.1's glue row ("`nonisolated` types"), 00 §5 |
| §5.2, §9, §11, C-212 | 07's C-161, which names 20: a measured figure is read in its base `HKUnit` and stored with 07 `Units.baseToStored`; mass is read in `gram()` (was `gramUnit(with: .kilo)` × 1000; the same integers) | 07 C-161, §3.3 (`baseToStored`) |
| §0, §7.2, §7.6, §8, §9, For 00 | 09's Swift names in the citations left in JS form (`WorkoutRoute.importRkey`/`storedRoute`, `Workout.cleanRoutes`), as §7.6 already has them | 09 §3.2, §3.6 |
| §7.6 | Plan step 2 in 09 §2.6.6's order: `importProblem` before the key, so `.noStart` is reachable (a start that won't parse also gives no key); steps 8 and 9 rewrapped | 09 §2.6.6 steps 2, 3; JS `importProblem`, `importRkey` |
| §7.6 | `HealthWorkout` drops `Codable` (09's `WorkoutSummary` isn't, and the type is never stored); `HealthWorkoutPlan.heartRate` holds `[JSONValue]` cells (C-184's shape); the copy's `ImportWorkout` is built from `copySummary(summary)` (the `fields` row, Copying), so hr never reaches the PDS | 09 §3.4; C-184; I-81 |

Report items, as decided: 09's two differences (no step 2; `tracker.routes.visibility`) applied;
C-215 settled by 09 (C-185); K1.2's five-case `HealthAggregation` and its test are
behind this spec (two cases to add, below); `#healthCategory` declared rather than dropped (§6.5's
mapped categories need it); `LexEnum` accepted; `metric` as a `String` accepted; "`HealthMetric`
is app-side" holds only for its HealthKit half (00 §4.1 puts the ids in TrackerKit). A second
check the same day added the last five rows: 07's C-161, which names this spec, the app
extensions' isolation, and the names and types the first pass left.

### For 00 and the README

**New Swift files.**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Util/Health/HealthWorkouts.swift` (TrackerKit) | `HealthWorkout`, `HealthWorkoutSkip`, `HealthWorkoutCopy`, `HealthWorkoutPlan`, `HealthWorkouts` (`sourcePrefix`, `sourceID`, `rkey`, `copySummary`, `reader`, `needsRoute`, `plan`) | 20 | `HealthWorkoutTests` |
| `Util/Health/HealthWorkoutLedger.swift` (TrackerKit) | `HealthWorkoutLedger` and its `Entry` (`copied`, `sameAs`), lenient `decode`, sorted `encoded`, `removeAll(did:)` | 20 | `HealthWorkoutTests` |
| `Store/HealthWorkoutLedgerStore.swift` (TrackerKit) | `@MainActor @Observable final class HealthWorkoutLedgerStore` over an injected 25 `HealthDeviceFile` (25's `HealthDeviceStore` pattern: a read that throws holds writes, another version is moved aside) | 20 | `HealthWorkoutTests` |
| `Store/TrackerStore+HealthWorkouts.swift` (TrackerKit) | the workouts pass: window, `needsRoute`, routes, `plan`, `HealthGate.publish`, the part space's wait and private-cell removal (§7.6 "Copying"), one `importWorkouts` call, the ledger; and the view rule of C-209 | 02 file, 20 behaviour | `HealthWorkoutTests` against a fake `HealthSource` |
| `Tracker/Platform/Health/HealthSync+Workouts.swift` (app) | `HealthSync`'s `workouts(sport:since:until:cal:)` and `route(of:visibility:)`; the activity type ↔ sport map; the statistics; `CLLocation` → `{ lat, lon, t }` → 09 `WorkoutRoute.storedRoute` inside the call; a workout tracker's read types (§4) | 20 | device checks (§12 items 16 to 19) |
| `Tracker/Platform/Health/HealthWorkoutLedgerFileStore.swift` (app) | `nonisolated struct HealthWorkoutLedgerFileStore: HealthDeviceFile` over `Application Support/health-workouts.json` (atomic, protected, excluded from backup after each write; moved aside to `health-workouts.unreadable.json`) | 20 | none (as `HealthDeviceFileStore`) |
| `Tests/TrackerKitTests/Health/HealthWorkoutTests.swift` | suites `HealthWorkoutKeyTests` (`importRkey` and `importTimes` through `HealthWorkouts`), `HealthWorkoutPlanTests` (steps 1 to 11, the waiting rule, `copySummary`), `HealthWorkoutLedgerTests`, `HealthWorkoutViewTests` (C-209) with §11's vectors | 20 | itself |

Changed: `Util/Health/HealthSource.swift` gains `workouts(sport:since:until:cal:)` and
`route(of:visibility:)` (00 §3.17's protocol text). `Util/Health/HealthMetric.swift`'s
`HealthMapping` gives distance, weight and water a `dimension` in place of unit choices, keeps
caffeine and the rest free text, and gains a workout-tracker row per sport. 00 §2's *Health files*
row adds `health-workouts.json`. `HealthLogicTests` gains §11's unit conversions. No renames.

**Proposed rulings.**

- **C-208 Workout source id and key.** `sourceID = "healthkit:" + HKWorkout.uuid.uuidString`,
  passed as given (upper case). A workout row's rkey is 09 `WorkoutRoute.importRkey(sourceID,
  startedAt:cal:)`, with `startedAt` the record's ISO string. That is invariant 6's one exception (it amends C-8's
  `deterministicRkey` rule for workout trackers), and workout rows are additive only. `companion-app.md` says "prefixed by the platform" without spelling the prefix,
  so a web companion, if one is ever built, should use the same string. That's a web docs note, not
  this port's change. Owner 20.
- **C-209 The view for a workout tracker** replaces 25 §9.5 step 3 for workout trackers only.
  A stored row is never replaced by its overlay row. On this device it gains only the `hr` and
  `hrMax` cells it lacks, from the plan's `heartRate` (by rkey or `sameAs` pair). The overlay rows that match no stored
  rkey, aren't in `copied` and have no `sameAs` pair are added. Reason: an imported row edited by
  hand keeps `auto` since P8.6, so 25's replace-by-rkey would hide the edit, the note and the
  photos. Owners 25 (rule text), 02 (`effectiveEntriesByTracker`).
- **C-210 Health ops are marked.** The ops the Health pass queues carry `origin: "health"`, a
  new optional op field (02). 25 §9.5's drain re-check (step 4) and purge on stop (step 5) apply
  only to ops with it, never to a row edit or a file import, which are both `auto` on a workout
  tracker, nor to a copied session someone wrote a note on or a copy put back with Undo. Dropping or purging an entry put also removes the part op queued with it (same rkey,
  personal space), so no private part lands for an entry that didn't. Owners 02, 25.
- **C-211 `importWorkouts` for Health.** 02's Swift `importWorkouts` takes, besides the web's
  arguments, a per-workout `backfill: Bool?` (true forces it, nil keeps the 48 h rule, and a held
  row still keeps its own), a batch `visibility: String?` (nil is the tracker's, as on the web) and
  an `origin`. Called without them it behaves as the web. Owner 02.
- **C-212 Health units.** A measured tracker linked to Health is read and saved in its
  dimension's base unit, stored with 07 `Units.baseToStored` at 07's fixed scale (07's C-161:
  mass read in `gram()`, volume in millilitres, distance in metres; reconcile 2026-12-17, was 01
  `toStored` and kilograms × 1000). `preferredUnits(for:)` no longer picks a stored
  unit, so 25 §3.2's Unit `Segmented` and its lock become the owner's pin (open) over a locked
  dimension. Caffeine stays free-text `mg`, never mass. Owners 20, 25.
- **C-213 A workout tracker's read types** follow its columns and routes (§4's table): the
  heart rate type only while `hr` or `hrMax` is on, the route type only while routes are on, each
  asked for when it's turned on. `HealthLinkRegistry.linkedSampleTypes()` adds
  `HKSeriesType.workoutRoute()` while a reader's routes are on. Owner 20 (25 for the words).
- **C-214 Check-ins read stored rows.** 11's port of D-19's linking (`importedRowsOn`) reads
  the store's rows, never `HealthOverlay`, and a workout tracker's Health link doesn't make 05's
  `Connections.logsItself` (C-8) true (I-83's default). Owners 11, 05, 25.
- **C-215 09 exposes the row match** (settled: 09's C-185, reconcile 2026-12-17). The
  JS `workoutImport.js#rowIsWorkout` is private; 09 should expose its Swift port (a row with a
  start: `sameWorkout`; a hand-logged row: the same day and `sameDistance`) for §7.6's step 8,
  rather than 20 copying it. Owner 09.

**Owner questions** (each has a default; none blocks).

- **I-81 Heart rate from Apple Health on workout rows.** 25 treats heart rate as sensitive
  (device only, never saved); a workout's `hr` column is as its owner picked (D-35). Options:
  (a) Health heart rate never leaves the device, whatever the column's visibility, and shows on
  this device through the overlay; (b) it goes only into the row's part when the column is A
  private space (25's I-42 lists that option for sensitive types and defaults to device only); (c) it follows the
  column's visibility, as a file import does. **Default (a).** A heart rate typed by hand into a
  copied row is the person's input and is stored as the column says.
- **I-82 Visibility of a copied workout.** (a) `"unlisted"`, as every Health copy (I-44);
  (b) the tracker's, as `companion-app.md` and the web's file import write it. **Default (a).**
- **I-83 A workout tracker linked to Health, in check-ins and by hand.** (a) It stays
  loggable by hand and is asked in check-ins; only a copied, stored row answers a card, and a hand
  answer pairs with the Health run by the 2 % rule; (b) I-16's rule, never asked and hand logs
  refused. **Default (a)**, since rows are events and a run without a watch is still a run.
- **I-84 Other activity types** (elliptical, wheelchair, strength, HIIT and the rest).
  (a) Ignored in v1; (b) "place or skip" per type in the link's settings, as `companion-app.md`
  has it. **Default (a).**
- **I-85 A workout deleted in Apple Health after it was copied.** (a) The row stays; it may
  carry a note or photos, and the tracker's page deletes it; (b) the row is deleted too, which
  needs a device-local uuid → rkey map. **Default (a).**
- **I-86 A Public route from Apple Health.** (a) It follows the tracker's routes setting, with
  the copy's consent words naming the route when routes are Public; (b) a route read from Health
  is only ever kept in A private space. **Default (a)**, since the trim is the file import's and the
  person chose Public in the routes setting (App Review 5.1.3: disclosure with express permission).

**Build-plan items.**

- A new TrackerKit item after K3.7 (proposed **K3.7b**, "the Health workouts core"):
  `HealthWorkouts`, `HealthWorkoutLedger`, `HealthWorkoutLedgerStore`,
  `TrackerStore+HealthWorkouts` (the pass against a fake `HealthSource`), C-209's view,
  C-210's marked ops with the scoped re-check and purge, with `HealthWorkoutTests`. After
  K3.7 and the items that port 09's `workout` and `route` and 02's `importWorkouts`.
- **N6.3c** "HealthKit workout import", after N6.3a and K3.7b: `HealthSync+Workouts`,
  `HealthWorkoutLedgerFileStore`, the workouts and route observers, the per-column read
  requests, and §12 items 16 to 19 checked on a device. A workout tracker's link sheet and
  words come with N6.3b (25).

**For 25's writer** (the report repeats these). Per-sport presets for workout trackers; the copy
confirmation's words for a route (Public: trimmed, public for good; A private space: the personal
space, with `notEncrypted`) and for private columns going to the personal space; the line saying
Health heart rate stays on the iPhone (I-81); §3.2's Unit row as the pin (C-212); the
`logsItself` exception and check-in behaviour (I-83, C-214); the stop choices' count by
`ledger.copied`; one reader per sport in the link flow; the review notes (§10.3) and the privacy
label naming workouts and routes; and the `workout` metric now reading the heart rate and route
types (C-213).

**Added by the reconcile** (2026-12-17):

- **New files (00 §4):** none. Changed: `Model/Defs/HealthLink.swift` (built at K1.2) gains
  `HealthCategoryMap` (§10), `HealthLink.categoryMap: [HealthCategoryMap]?`, and
  `HealthAggregation`'s `count` and `any` (seven cases); `LensRoundTripTests.healthLink` then
  expects `aggregation == .count` and seven cases, and its `"activity":"running"` round-trips as
  an activity this build doesn't know (`sport == nil`). `Tracker/Platform/Health/`'s files gain
  `HealthAggregation.statisticsOptions` (00 §5's row, as written). `HealthWorkoutTests` gains §11's
  step 2 and `routes` cases. 00 §3.17's `HealthSource` text: `workouts(sport: SportID, …)` and
  `route(of:visibility: RouteVisibility) -> JSONObject?` (storedRoute's `.raw`). `HealthWorkouts`:
  `rkey(_:cal:)`, `reader(sport: SportID, …)`, `needsRoute` and `plan` take `routes:
  RouteVisibility?`; `HealthWorkout.sport: SportID`; `HealthWorkoutSkip.noStart`;
  `HealthWorkoutCopy.fields: [JSONValue]`.
- **Renames (00 §5):** none new. §4 and §5.2 now use 00 §5's `HealthLinkDirection` and
  `HealthAggregation`.
- **Pitfalls (00 §6.4):** a `count` or `any` aggregation never reaches a statistics query: no
  answer would read as no days, and no days in the forward window are deletions (§5.2, §7.3).
  The app's extensions of TrackerKit types that the `HealthSync` actor reads
  (`HealthMetric+HealthKit.swift`, `HealthAggregation.statisticsOptions` and `quantity(in:)`) are
  `nonisolated extension`s: in the MainActor-default app a plain extension's members can't be
  read synchronously from an actor.
- **C-215** is settled by 09 (C-185: `WorkoutImport.rowShape` and `rowIsWorkout` are
  public). Remove it from the open list.
- **C-212 (changed: 07's C-161).** A measured Health figure is read in its dimension's
  base `HKUnit` (mass in `gram()`, no longer kilograms × 1000) and stored with 07
  `Units.baseToStored`. 00 takes C-161's wording for both.
- **`HealthWorkout`** is `Sendable, Hashable`, not `Codable` (09's `WorkoutSummary` isn't), and
  `HealthWorkoutPlan.heartRate` is `[String: [JSONValue]]`.
- **C-216 Health clean-up is per account** (P9.1). `HealthOverlay` gains
  `removeAll(did:)`, matching each tracker URI's record DID through `SpaceURI` as 25's
  `HealthDeviceStore.removeAll(did:)` does; C-47's "forgets its overlay" calls it for the DID
  left, never `removeAll()`, so the account the sign-out carries on as keeps its own. At
  `StoreSignOut.leaving` (Health's row of 02's account-change hub, 02 §3.10, C-129)
  `.switched` stops nothing; `.signedOut` and `.forgotten` run
  C-47's clean-up for that DID and `HealthWorkoutLedger.removeAll(did:)`, then re-register the
  observers for the types other accounts here still link; anchors and hashes go only when none
  has a link. The pass acts as `tokens.activeDid()` only, and a switch's `sessionGen` drops a
  pass in flight (§7.3). Owners 02 (`Store/HealthOverlay.swift`), 20, 25 (C-47's text).
- **The `HealthLink` decisions** (K1.2's report): seven aggregations; `#healthCategory` declared
  with `activity` a stable id (`mindful` or a 09 sport id); the enums stay `LexEnum`; `metric`
  stays a `String`. Owner 20; 01 notes nothing new (its row already names `HealthCategoryMap`).
- **README build plan:** K3.7b and N6.3c also need K2.1b, K2.1c (`WorkoutFile.importProblem`,
  `WorkoutSummary`), 09's "The import's model" (`readerRoutes`, `rowShape`, `rowIsWorkout`,
  `importRows(_:previews:cal:)`) and K3.6 (`importWorkouts`), as 09's build items say. K3.7b
  also needs K3.6's several-accounts step (02 §4 step 14a: `StoreSignOut.leaving` and the
  account-change hub), for C-216. K1.2's follow-up (the two aggregation cases and `HealthCategoryMap`) goes with
  K3.7, whose Health half is the first code to read the link; N6.3a's engine needs it.
- **C-217 No empty copy** (settled by the fold). Plan step 11 makes no copy of a workout
  whose copy would hold no cell (`Workout.importFields(tracker, copySummary(summary))` empty, as
  on a tracker with only `hr` or `hrMax` on) and no route: it stays an overlay row, so 02's
  `importWorkouts` never skips it as `invalid` on every pass. Step 10 still reads the full
  summary, since the overlay row keeps hr. Owner 20.
- **Writes in the base unit** (settled by the fold): C-212's "saved in its base unit" holds,
  so §6.2 saves mass in `gram()` from the stored grams (was kilograms, grams ÷ 1000; the same
  mass), as reads are.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Read with `git diff 2ac5180 9c1794f` (#177) and `git diff 3ecea517 7ad3c23e` (#176) on every web
file this spec cites. #177 changed `checkinFlow.js`, `goals.js` and `trackerStore.js` (the goal's
plan, D-30: a copy's plan restarted in `copyTracker`, the goal-share latch per start in
`maybeAutoShare`), and #176 changed `trackerStore.js`, `legal.js` and `connection.js` (Books and
Films, D-31: `syncLibraryCount`, `networkAccount`, the `records` and `capped` options, a bare
date read as its local day in `recordLocalDate`); both changed `scripts/preview/fixture.mjs`, only
behind the `pace` and `library` variants, which §11's harness line doesn't use; none of the
rest moved (`workout.js`, `workoutImport.js`, `route.js`, `routeParse.js`, `tid.js`, `units.js`,
`scale.js`, `measureRecord.js`, `fieldPrivacy.js`, `leveling.js`, `useWorkoutImport.js`,
`useCheckinFlow.js`). Of what moved, only `syncConnectedTracker`'s signature touches a sentence
here. `importedRowsOn`, `importWorkouts`, `heldEntryRkeys`, `routeWriteState` and
`privatePartSpace` are byte-identical at `2ac5180` and `7ad3c23`, as are `syncAllConnections`,
`refreshConnection`, `backfillConnectedTracker` and `backfillWithFeedback`; `legal.js` still has
"A public route is public for good once saved." No §11 vector moved: §11's step 2 gate, re-run with
`routeParse.importProblem` at `7ad3c23` (Node 22, `TZ=Europe/London`), gives `no-figures` twice,
`no-start` and `null`, as before. The goal's plan (#177) reads the stored rows and the overlay
through the goal engine like any goal, and Books and Films are connected trackers, which never
carry a `health` link (§10), so neither needs anything else here.

| Section | Change | Rests on |
|---|---|---|
| Front matter | Update (2026-12-17, web `7ad3c23`): the spec follows the web at `7ad3c23` | this log |
| §7.3 | Update (2026-12-17, web `7ad3c23`): `syncConnectedTracker` is unchanged through `7ad3c23` but for #176's `records` and `capped` options (14's `LibraryStore` hands a Books or Films page's records to 02's `syncLibraryCount`); Health's pass, its own, reads HealthKit and has no use for them | `trackerStore.js` at `7ad3c23` (`syncConnectedTracker`, `syncLibraryCount`); `git diff 3ecea517 7ad3c23e` |
| §8 | Update (2026-12-17, web `7ad3c23`): `decisions.md` is D-1 to D-31; neither D-30 nor D-31 names Apple Health | `decisions.md` at `7ad3c23` (`grep -i 'health\|apple\|native'` from D-30 on: nothing) |
| §11 | Update (2026-12-17, web `7ad3c23`): step 2's gate re-run at `7ad3c23`, the same four answers | JS `routeParse.importProblem` at `7ad3c23` (Node 22, `TZ=Europe/London`) |

### For 00 and the README

- No new Swift file, suite, ruling or owner question from 20, and no build-plan change.
- 02 (for its own spec): the Swift `syncConnectedTracker` takes optional `records` and `capped`
  (#176's library path). §7.3's Health pass is its own reconcile and never calls it.
- README: S0.9 and S0.10 need nothing of 20 beyond this log (the §7.3 sentence).

## Update log (2026-12-25: as built)

Built (README K2.10, K3.7, K3.7b, N6.3a to N6.3c). Corrected in place: §5.2, §5.4,
§7.6's steps 9 and 11, Copying, Waking and the ledger, §12. The rest, where this
spec and the files differ:

| Section | As built |
|---|---|
| §4 | a type never asked about fails every query with `errorAuthorizationNotDetermined`, and an observer of several types dies of one such type, so there is one observer for each |
| §5.2 | a tracker's unit changed since linking gives no figure rather than a wrong one (`HealthMapping.fits`); a statistic a type can't give is refused before HealthKit, which would raise |
| §6 | a weight for a day gone by is saved at midday, or a second after what was last weighed that day; no sample lies in the future; a link that only saves works without reading ever being asked for |
| §7.6 | `skipped` is keyed by the workout's uuid; a route is asked for again for a day after its workout, though a copy waits only 15 minutes; a pass whose routes were never asked for copies the workouts without them |
| §7.6 | `HealthWorkoutLedgerFileStore` was not written: `HealthDeviceFileStore("health-workouts.json")` is the one file code |

The keys, times and routes of 60 varied workouts saved to and read from HealthKit on a
simulator were the web's own (`importRkey`, `importTimes`, `storedRoute`, `importFields`).
A Health consent names the metric or the sport it was given for (C-244, 25).

## Update log (2026-12-26: Apple Health's past)

I-105 is decided: a person chooses how far back a tracker is filled in, and ticks the past
workouts that come in. `26-health-history.md` is the spec. Here: the head, §5.5, §7.3's
modes, §7.4, §7.6's seam, steps 3 and 8, Copying, Deletion and Waking, §11 and §12. The
seven-day pass, the diff, the plan's order of checks, the keys and the figures stand.
