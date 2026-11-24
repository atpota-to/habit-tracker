# 20 · HealthKit: two-way sync between Apple Health and trackers

Port target: iOS 27.0 deployment target, Xcode 27 (Swift 6.4, iOS 27 SDK), Swift 6
language mode. Researched 2026-10-20 against Apple's developer documentation (the
DocC JSON behind developer.apple.com), the iOS 26.x / 27 / 27.2 release notes, the
WWDC24/25/26 session pages, the App Review Guidelines and the HIG. Sources are at the
end.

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
| Workout zones: `HKWorkoutZoneGroup`, `HKWorkoutZoneConfiguration`, `HKWorkout.zoneGroupsByType`, `HKHealthStore.preferredWorkoutZoneConfiguration(for:)`, `HKWorkoutBuilder.setCustomZoneConfiguration(_:for:)`/`zoneConfiguration(for:)`/`zoneGroup(for:)`, live updates through `HKLiveWorkoutBuilderDelegate` (`didUpdateWorkoutZone`) | Heart-rate and cycling-power zones, with time in zone computed by HealthKit (WWDC26 "Deliver workout insights with HealthKit workout zones"). These are optional extra dataset fields for imported workouts. |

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
<array><string>to.atpota.tracker.health-refresh</string></array>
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

    enum Direction: String, Codable, Sendable { case read, write, both }

    /// Ask for exactly what one tracker link needs. Throws if Health is unavailable. Missing
    /// NSHealth*UsageDescription strings crash the app instead ("You must set the usage keys,
    /// or your app crashes"). A denial doesn't throw: a denied read is undetectable.
    func requestAccess(for metric: HealthMetric, direction: Direction) async throws -> [HKObjectType: Date] {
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

enum HealthSyncError: Error, Sendable { case unavailable, notWritable }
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
    let direction: HealthSync.Direction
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

nonisolated enum DailyAggregation: String, Codable, Sendable {
    case sum, mean, latest, min, max

    /// You can't combine a cumulative option with discrete ones in one query.
    var options: HKStatisticsOptions {
        switch self {
        case .sum:    return .cumulativeSum      // cumulative types only
        case .mean:   return .discreteAverage    // discrete types only
        case .latest: return .mostRecent
        case .min:    return .discreteMin
        case .max:    return .discreteMax
        }
    }

    func quantity(in s: HKStatistics) -> HKQuantity? {
        switch self {
        case .sum:    return s.sumQuantity()
        case .mean:   return s.averageQuantity()
        case .latest: return s.mostRecentQuantity()
        case .min:    return s.minimumQuantity()
        case .max:    return s.maximumQuantity()
        }
    }
}

extension HealthSync {
    /// One value per local day in [first, last]. HealthKit merges overlapping sources
    /// (iPhone and Watch steps, for example) before summing. Days without data are absent, never 0.
    func dailyValues(_ type: HKQuantityType,
                     unit: HKUnit,
                     aggregation: DailyAggregation,
                     first: Date, last: Date,
                     excludingOwnSamples: Bool = false,
                     calendar: Calendar = .autoupdatingCurrent) async throws -> [DayValue] {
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
            options: aggregation.options,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: store)

        return collection.statistics().compactMap { stats in
            guard let q = aggregation.quantity(in: stats) else { return nil }
            return DayValue(day: LocalDay.key(stats.startDate, calendar: calendar), value: q.doubleValue(for: unit))
        }
    }

    /// One day at a time. Use this for the recent reconcile window: the iOS 27 forum report says
    /// collection buckets can come back empty while this query is right.
    func dayValue(_ type: HKQuantityType, unit: HKUnit, aggregation: DailyAggregation,
                  on day: Date, calendar: Calendar = .autoupdatingCurrent) async throws -> Double? {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
            options: aggregation.options)
        return try await descriptor.result(for: store).flatMap { aggregation.quantity(in: $0)?.doubleValue(for: unit) }
    }
}
```

Converting to a tracker value: `scaled = Int((value * pow(10, Double(scale))).rounded())`.
For body fat, multiply by 100 first: `HKUnit.percent()` is a 0–1 fraction. Choose the tracker's unit once,
at link time, from `preferredUnits(for:) async throws -> [HKQuantityType: HKUnit]` (kg/lb, km/mi). Changing
it later would re-interpret stored scaled integers, which is the same reason `scale` locks once entries exist.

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

As built, TrackerKit's `Intervals` also has `nightWindow(ending:cal:)` (this window, from a day key and a
`JSCalendar`) and `unionDuration(_:within:)` (the cut to the window, then the union), so `minutesAsleep`
keeps only its query and §11's 18:00 check runs on Linux (Build corrections).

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
    /// receive all the matching samples"). Run that first drain at link time in the foreground, not
    /// in a background wake.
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

Observer deliveries are best-effort. Add an app-refresh task that reconciles the last 7 days. The
`.backgroundTask(.appRefresh(_:))` scene modifier (iOS 16) is wired into `TrackerApp` above, and the
identifier must be listed in `BGTaskSchedulerPermittedIdentifiers`:

```swift
import BackgroundTasks

/// nonisolated: the .backgroundTask action is a @Sendable closure, so a MainActor-isolated
/// static (what a member of the App struct would be) couldn't be read there synchronously.
nonisolated enum HealthRefresh {
    static let id = "to.atpota.tracker.health-refresh"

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
| `HKMetadataKeySyncIdentifier` | `to.atpota.tracker:` + the **entry AT-URI** (events: time sessions, dataset rows, moods), or + `<tracker AT-URI>\|<YYYY-MM-DD>` (the one-per-day number contribution) | Saving an object whose sync id matches an existing one replaces it **if the new version is greater**. Workouts and correlations that contain it are updated too. This is the upsert. |
| `HKMetadataKeySyncVersion` | `Int` milliseconds since 1970 of the **moment this device saves the changed sample** (`Date.now`), stored as an `NSNumber` | Required whenever a sync id is set, and HealthKit replaces only on a **greater** version. It can't come from the record: `…entry` has only `createdAt` (no `updatedAt`), and `trackerStore` *keeps* the original `createdAt` on every edit, so a version derived from it never grows and an edit would never replace the old sample. Wall-clock versions mean the latest save wins. Clock skew between two devices can let the older edit win **[accepted risk]**. Adding an optional `updatedAt` to the entry lexicon would make versions deterministic again (a proposal, §10). |
| `HKMetadataKeyWasUserEntered` | `true` | The person typed or tapped it. This keeps Apple's device data separate from manual data. |
| `HKMetadataKeyTimeZone` | `TimeZone.autoupdatingCurrent.identifier` | Exact local-day attribution later. Apple recommends it for sleep. |
| `to.atpota.tracker.tracker` (custom) | the tracker AT-URI | The echo filter for event imports (§7) and bulk delete on unlink. |
| `to.atpota.tracker.entry` (custom) | the entry AT-URI, when there is one | A direct back-reference. |

`HKMetadataKeyExternalUUID` is optional. It's a string the source assigns, independent of the store's
UUID, and it doesn't deduplicate. Only the sync id does, so we don't rely on it. Values may be `NSString`,
`NSNumber` or `NSDate` (the `HKObject.metadata` page). Don't start custom keys with `HK`: the prefix is
believed reserved, though the current pages don't say so **[unverified]**.

```swift
import HealthKit

nonisolated enum HealthSyncID {
    static let prefix = "to.atpota.tracker:"
    static func entry(_ entryURI: String) -> String { prefix + entryURI }
    static func day(trackerURI: String, day: String) -> String { prefix + trackerURI + "|" + day }
    /// Pass the save time (`.now`), not the record's createdAt: edits keep createdAt (§6.1).
    static func version(_ savedAt: Date) -> Int { Int((savedAt.timeIntervalSince1970 * 1000).rounded(.down)) }
}

nonisolated enum HealthMetadata {
    static let trackerKey = "to.atpota.tracker.tracker"
    static let entryKey = "to.atpota.tracker.entry"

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
`HKUnit(from: "count/min")` for strings, only ever a catalogued `HealthUnit.healthUnit` (found from a link's `unit` by
`HealthMapping.unit(for:)`), never a record's string: it raises on a string it cannot parse.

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
   session tagged `to.atpota.tracker.tracker = <its URI>`. When the observer fires, samples with that tag
   are skipped, because the manual entry already exists. Everything else becomes an `auto` entry. Filter in
   memory after an `HKSampleQueryDescriptor`/anchored query:
   `sample.metadata?[HealthMetadata.trackerKey] as? String != trackerURI`.
5. **Number substrate in `both` mode derives the day from the ledger.** For cumulative types:
   `day = statistics(all sources)`. Our contribution sample is part of it. When the person types a new day
   total `T`, read the day total over all sources `D` (`dailyValues`/`dayValue`) and our current contribution
   `c` (a sample query on its sync id, 0 if absent), then upsert the contribution as `c + (T − D)`. The day
   then sums to `T`. Don't use `T − others` with `excludingOwnSamples: true`: that filter is by *source*, so it
   also drops our own preset-tap event samples (the water "+250 mL" taps), and the day would end up at `T` plus
   those taps. If `c + (T − D)` is negative, Health already holds more than `T` from other apps or earlier
   taps. Say so, and change nothing. For discrete types (weight), upsert our day sample and derive the day
   as `latest`/`mean` over all sources.
6. **Everything is idempotent.** Derived rkeys are deterministic. Number entries use
   `deterministicEntryRkey(trackerUri, date)`, as on the web. Event entries use
   `deterministicRkey("\(trackerUri)|hk|\(sample.uuid)")`. A deleted Health sample then maps straight to its
   entry from `HKDeletedObject.uuid`, with no local lookup table. Sample sync ids come from the entry URI or
   the tracker-day. Their versions are the save time, and a sample is re-saved only when its record's content
   changed (the device-local hash map, §6.1). Running any sync twice changes nothing.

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

- **Forward** (automatic): from `linkedAt`, over the last 7 days, deletes allowed.
- **History import** (opt-in, off by default): from `max(intended start, earliestAuthorizedSampleDate)`,
  additive only, entries tagged `backfill: true`, `backfilledAt` stamped. Under limited history, say how
  far back Health shares data, and never fill the gap with zeros.
- **Today** changes all day. Write it at most every 15 minutes, and on foreground and observer wakes. The
  outbox coalescing does the rest.

What surrounds the diff follows `syncConnectedTracker` at web `71efad6` (unchanged since `80b1978`):

- **Signed out, nothing runs.** With no account the pass returns before it reads Health or derives
  anything (`if (!agent || !did) return { ok: false }`); every store mutation also refuses with no
  account before any optimistic change (02 §1.19, `noAccount`). Sign-out stops the observers and
  background delivery (C-47), so a wake that still arrives finds no account and writes nothing.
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

- **A sample deleted in Apple Health.** For `read` and `both` derived entries, recompute the day, or delete
  the event entry whose rkey derives from the deleted UUID. For a `write` mirror, record a tombstone
  (sync id plus version) so the next mirror pass doesn't resurrect it. A later edit of the entry, which
  carries a higher version, writes it again. Keeping the tracker entry is the default; this is an
  **owner decision**.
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

---

## 8. Privacy and App Review: decide before building

**Decided since this section was written.** The owner decided I-12 on 2026-10-20: a clear opt-in flow,
specified in `25-health-opt-in.md`, which supersedes the recommended design below and keeps this
section's quotes (25 §11.2; 00 §8 records it). It is an iOS decision, so the web's
`docs/design/decisions.md` (D-1 to D-23) does not carry it. D-8 (2026-10-20) fixed the words of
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

---

## 9. Proposed mapping table

Columns: what the tracker is, which HealthKit type backs it, the HK aggregation style (from each type's doc
page), the unit, the daily value for a local day, and the directions that make sense.
R = Health → tracker, W = tracker → Health, B = both (ledger).

**Amended by 25 §11.2 (00 C-94):** the sensitive rows are direction R only, whatever the Dir column
says: blood pressure, daily mood, menstrual flow, menopausal state and alcoholic drinks (resting heart
rate and HRV already were). The rows 25 §2.5 offers in v1 are data in TrackerKit, `HealthMapping`
(`Util/Health/HealthMetric.swift`), under 25's preset ids (Build corrections has its shape).

| Tracker | HealthKit type | HK style | HKUnit → tracker unit (scale) | Substrate / input | Daily value (local day) | Dir | Notes |
|---|---|---|---|---|---|---|---|
| Steps | `HKQuantityType(.stepCount)` | cumulative | `count()` → steps (0) | number / counter | `.cumulativeSum` | R | Devices record it. Writing it would duplicate. Background delivery is hourly at most. |
| Walk + run distance | `.distanceWalkingRunning` | cumulative | `meterUnit(with: .kilo)` or `mile()` → km/mi (2) | number / value | sum | R | Pick the unit from `preferredUnits(for:)` at link time. |
| Active energy | `.activeEnergyBurned` | cumulative | `kilocalorie()` → kcal (0) | number / value | sum | R | Watch-recorded. |
| Exercise minutes | `.appleExerciseTime` | cumulative | `minute()` → min (0) | number / value | sum | R | Apple-computed ring metric. Share auth is believed disallowed **[unverified]**. Alternative: `HKActivitySummaryQueryDescriptor`. |
| Stand hours | `HKCategoryType(.appleStandHour)` | category (`.stood`/`.idle`) | count → hours (0) | number / counter | count of `.stood` samples whose start is that day | R | Or `HKActivitySummary.appleStandHours`. The unit reads as roll hours when `try store.wheelchairUse().wheelchairUse == .yes` (`wheelchairUse()` throws and returns an `HKWheelchairUseObject`). |
| Flights climbed | `.flightsClimbed` | cumulative | `count()` → flights (0) | number / counter | sum | R | |
| Time in daylight | `.timeInDaylight` (iOS 17) | cumulative | `minute()` → min (0) | number / value | sum | R | Watch-recorded. |
| Weight | `.bodyMass` | discrete arithmetic | `gramUnit(with: .kilo)` or `pound()` → kg/lb (1) | number / value; goal `reach` with `latest` | `.mostRecent` (or `.discreteAverage` for a mean goal) | B | Write: one instant sample per day, sync id `tracker\|day`. Smart scales stay the authority. |
| Body fat | `.bodyFatPercentage` | discrete | `percent()` (0–1) ×100 → % (1) | number / value | latest | B | Convert 0.234 ↔ 23.4 %. |
| Resting heart rate | `.restingHeartRate` | discrete | `count().unitDivided(by: .minute())` → bpm (0) | number / value | latest (Apple re-estimates during the day) | R | The system "may delete earlier samples and replace them with better estimates". Recompute the last 2 days. |
| Walking heart rate | `.walkingHeartRateAverage` | discrete | bpm (0) | number / value | latest | R | Doc: "You cannot save your own walking heart rate samples." |
| HRV (SDNN) | `.heartRateVariabilitySDNN` | discrete | `secondUnit(with: .milli)` → ms (0) | number / value | `.discreteAverage` | R | Apple Watch measures it. |
| HRV (RMSSD) **[27]** | `.heartRateVariabilityRMSSD` | discrete **[unverified]** | ms **[unverified]** | number / value | mean | R | A different statistic from SDNN, so never mix them in one tracker. With an iOS 27 deployment target the type always exists. Offer it only once it has data. |
| Blood pressure | `HKCorrelationType(.bloodPressure)` = `.bloodPressureSystolic` + `.bloodPressureDiastolic` | discrete (each) | `millimeterOfMercury()` → mmHg (0) | **dataset** with fields `systolic`, `diastolic` (number) | one row per reading (no daily aggregate) | B | Row ↔ correlation, sync id = entry URI. A number tracker can read only systolic (`.discreteAverage`). |
| Water | `.dietaryWater` | cumulative | `literUnit(with: .milli)` / `fluidOunceUS()` / `cupUS()` → mL, fl oz or cups (0–1) | number / value with presets ("+250 mL") | sum | B | A preset tap = one event sample. A typed total = our day contribution re-set to `c + (T − D)` (invariant 5). Avoid a scale-0 counter in "cups" when reading other apps' mL. |
| Caffeine | `.dietaryCaffeine` | cumulative | `gramUnit(with: .milli)` → mg (0) | number / value with presets ("+95 mg espresso") | sum | B | Same as water. |
| Alcoholic drinks | `.numberOfAlcoholicBeverages` (iOS 15) | cumulative | `count()` → drinks (0) | number / counter | sum | B | A counter works here because the unit is a count. One tap = one sample. A limit goal fits. |
| Calories eaten | `.dietaryEnergyConsumed` (+ protein etc.) | cumulative | `kilocalorie()` → kcal (0) | dataset "Food log" (item, kcal) → number rollup | sum of rows | W (rows → samples) / R into a number tracker | Each row writes a sample at its `createdAt` (sync id = entry URI). |
| Mindful minutes | `HKCategoryType(.mindfulSession)` | category (`notApplicable`) | seconds | **time** (clock) | each sample ↔ session. The day = sum of session seconds. | B | Time sessions with the mapped category write mindful samples. Others' sessions import as `auto` sessions. A number tracker can read "minutes per day" (sum of durations, R). |
| Meditated today? | `.mindfulSession` | category | — | number / toggle | 1 if any session started that day | R | Feeds streak goals. |
| Workouts | `HKObjectType.workoutType()` (`HKWorkout`) | sample | duration in seconds | **time**: category ↔ `HKWorkoutActivityType` | each workout ↔ session, `value = endedAt − startedAt` (the lexicon invariant; `workout.duration`, which excludes pauses, can go in a note) | B, **only for mapped categories** | Writing counts toward rings. Use `HKWorkoutBuilder`. |
| Workout log | `HKWorkout` + `statistics(for:)` + **[27]** `zoneGroupsByType` | sample | per field | **dataset**: activity (choice), duration, distance, energy, avg HR, time in zones | one row per workout | R | No dataset → Health path: rows have no start time, and HealthKit has no sets/reps/weight model. Strength sets stay app-only. |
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
  lock too once derived entries exist.
- **time**: mindful sessions and workouts. A category is mapped, each mapping is an explicit choice, and the
  session's local day is its `startedAt` day.
- **list**: choice-mode logs for categorical Health data (flow, menopausal state, emotions).
- **dataset**: one row per multi-value Health record (BP readings, workouts, food). Number fields carry the
  dataset field's own `scale`.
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
    "publishFrom": { "type": "string", "maxLength": 10, "description": "local day (YYYY-MM-DD) of the consent that last turned publish on; absent while publish is not true (25 §9.3)" },
    "categoryMap": { "type": "array", "maxLength": 64, "items": { "type": "ref", "ref": "#healthCategory" }, "description": "time trackers: category → workout activity or mindful" },
    "linkedAt":    { "type": "string", "format": "datetime" },
    "backfilledAt":{ "type": "string", "format": "datetime" }
  }
}
```

`#healthCategory`, as built, is `{ "category": string, "activity": string }`: one of the time tracker's
categories, and `mindful` or the id of a workout activity (a stable string of this app's, mapped to
`HKWorkoutActivityType` in the app target; the list of ids is N6.3a's to fix). A sensitive metric's link is
never written to the record: it is kept on the device (25 §9.3).

Open questions for the owner: whether the link belongs on the public record at all (it reveals
"weight is fed from Apple Health", which the name usually reveals anyway), or local-only (then the web can't
disable manual logging); whether `auto` Health entries should be kept off the activity feed the way
`backfill` is; and whether `…entry` should gain an optional `updatedAt` (stamped on every edit, as tracker
records already do). With it, `HKMetadataKeySyncVersion` could be derived from the record and be identical
on every device (§6.1).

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

---

## 12. Not verified yet (check on a device or ask Apple)

1. What a save does with an equal or lower `HKMetadataKeySyncVersion` (ignored or an error).
2. Whether sync-id replacement covers `HKWorkoutBuilder.finishWorkout()` and `HKStateOfMind`.
3. Whether `HKStateOfMind` accepts empty `labels`/`associations`.
4. Which types refuse **share** authorization. Docs confirm only `walkingHeartRateAverage`.
   `appleExerciseTime`, `appleStandTime`, `appleStandHour` and `appleMoveTime` are believed disallowed.
   We never request them for writing.
5. Whether a correlation type in an auth set throws. We request systolic and diastolic only, per the 26.1 notes.
6. The status of the iOS 27 `HKStatisticsCollectionQueryDescriptor` empty-bucket report in 27.1 and 27.2 (no Apple reply).
7. Whether `enableBackgroundDelivery` registration persists across launches. We call it every launch anyway.
8. The exact limited-history choices. A developer reports "Past 30 Days and Future Data" vs "All Recorded
   Data and Future Data". Apple's docs say only "a recent limited window".
9. The unit text and aggregation style of `heartRateVariabilityRMSSD` (the doc page has no discussion yet).
10. Whether HealthKit prorates cumulative samples that straddle a day boundary in per-day
    `HKStatisticsQueryDescriptor` runs the way the collection query does.
11. Apple Health's own convention for which day a night of sleep belongs to (we use 18:00 → 18:00, ending on the wake day).
12. Whether Swift 6.4 / SE-0463 imports `HKObserverQueryCompletionHandler` as `@Sendable` in any context.
    The `ObserverAck` box is harmless either way. Also whether the handler may be called from a thread other
    than the update handler's (assumed, not documented).
13. **App Review's stance on publishing HealthKit-derived values to a world-readable PDS**, even with
    consent. This is the largest risk (§8), and an owner decision.
14. Whether custom metadata keys starting with `HK` are rejected (believed reserved, not stated on the current pages).
15. Whether the 26.1 blood-pressure fix lets a `.bloodPressure` correlation with other than one systolic and one
    diastolic sample save (the note reads as a bug fix; we always write exactly one of each).
16. That each of the 16 `HealthUnit.healthUnit` strings (`count`, `km`, `mi`, `kcal`, `min`, `kg`, `lb`, `%`, `hr`,
    `mL`, `fl_oz_us`, `cup_us`, `mg`, `count/min`, `ms`, `mmHg`) parses with `HKUnit(from:)` and is compatible with its
    type, and that a string it cannot parse raises (so a link's `unit` is only looked up, never passed in; N6.3a).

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

Repo context used: `lexicons/to.atpota.tracker.number.json` (`#connection`, `#rating`, `#goal`),
`lexicons/to.atpota.tracker.entry.json` (`auto`, `backfill`, `startedAt`/`endedAt`, `fields`),
`lexicons/to.atpota.tracker.time.json` (`categories`), `lexicons/to.atpota.tracker.dataset.json` (`#field`),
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

## Build corrections

- 2026-11-23, §4 "Type catalog" (K2.10a): TrackerKit's half of `HealthMetric` (`Util/Health/HealthMetric.swift`) is the 22 ids as a `LexEnum`, `isWritable` and `mappings`; `readTypes` and `shareTypes` stay in the app's `HealthMetric+HealthKit.swift` (00 §4.3, §6.3). `isWritable` is `shareTypes`' rule with every case named and no `default`, so a metric added later has to be put on one side: the sketch's `default` would have made it writable.
- 2026-11-23, §5.2 (K2.10a): `DayValue` is `HealthDayValue` (00 §5), with `stored(scale:multiplier:)` for "Converting to a tracker value". It rounds with `toStored` (`jsRound`, 00 §6.4 pitfall 9) where the sentence says `.rounded()`: the same for every figure that is not negative, and nil where the sketch's `Int(…)` would stop the app (a figure that is not a number, or past `Int`). `multiplier` is 100 for body fat, from the mapping's unit.
- 2026-11-23, §5.3 (K2.10a): `Intervals` gains `nightWindow(ending:cal:) -> DateInterval?` and `unionDuration(_:within:)`. The sketch built the 18:00 window inside the HealthKit query with Foundation's calendar, so §11's "18:00 night window across DST" check had nothing to call on Linux. The window is made with `JSCalendar` and equals the sketch's two `Calendar` calls on every day of 2026 in Europe/London (`HealthLogicTests`).
- 2026-11-23, §6.1 (K2.10a): `HealthSyncID.version` answers for every `Date` (`Int.max` or `Int.min` past `Int`, 0 for one that is not a number) where the one-line sketch would stop the app. Only `HealthSyncID` is in TrackerKit; `HealthMetadata` is the app's (00 §2).
- 2026-11-23, §6.4 (K2.10a): `MoodMapping` takes `lo` and `hi` from a record, so it no longer subtracts them as `Int`s without a check or converts a `Double` straight to an `Int`: bounds further apart than an `Int` holds and a valence that is not a number (read as 0) have an answer. Every other input gives the sketch's result, bounds the wrong way round included.
- 2026-11-23, §9 and §10 (K2.10a): `HealthMapping` is built, with a shape no spec gave. A row has the preset id of 25 §2.5 (`id`), `metric`, `substrate`, `input` (and `otherInputs`: brushed teeth is a toggle or a counter), `aggregation` (nil where each sample is an entry: sessions, workouts, blood pressure readings), `units`, `directions`, and what the "Substrate / input" column seeds: `vocabulary`, `fields` (`systolic`, `diastolic`) and `rating` (1...5). A unit is `HealthUnit`: `unit` (the tracker's), `healthUnit` (HealthKit's unit string, which the link's `unit` holds), `scale`, `multiplier`, `offered` and `startsIn` (25 §3.2's starting unit by `HealthUnitSystem`: metric, uk, us). Choices made where the table leaves one open: hours are written `hrs`, as the web's presets write them (first run's Sleep is `hrs`, 25's author's pass), and `hours` is read as the same unit; sleep's `aggregation` is `sum` and its `healthUnit` `hr`; stand hours' is `count`; water keeps cups (`cup_us`, scale 1) for a tracker that already counts in them and New tracker does not offer it (25 §3.2, §5.2); a counter and a typed value both fit a number row of either (20 makes Steps a counter, first run's Steps is typed); a yes-or-no tracker reads `any` where the row counts. A link names its metric and not its preset, so `HealthMapping.row(for:)` tells a metric's rows apart by the link's `aggregation`. The `healthUnit` strings (`count`, `km`, `mi`, `kcal`, `min`, `kg`, `lb`, `%`, `hr`, `mL`, `fl_oz_us`, `cup_us`, `mg`, `count/min`, `ms`, `mmHg`) are the ones `HKUnit(from:)` documents and were not run against the SDK: check each in N6.3a.
- 2026-11-23, §10 (K2.10a): the JSON gains `publishFrom` and a line on `#healthCategory`'s keys and on the sensitive exception, as 25 §11.2 asks. `HealthLink` (`Model/Defs/HealthLink.swift`) reads every key as optional, as every lens does, and `TrackerValue.health` is declared beside it as an extension, over the key `healthRaw` reads.
- 2026-11-23, §6.2 and §12 (K2.10a fixer round 1): `HKUnit(from:)` is named for the catalogue's own strings only. A link's `unit` comes from a record, and the initializer raises an Objective-C exception on a string it cannot parse (believed from Apple's `unitFromString:` documentation; not run here), which would stop the app on every sync of one odd record. So the app looks the link's unit up in the catalogue (`HealthMapping.unit(for:)`, by `healthUnit` exactly) and builds the `HKUnit` from what it finds; a link whose unit finds none is not read. §12 gains item 16, checking that each of the 16 catalogued strings parses (N6.3a).
- 2026-11-24, §7.3 (unit 3j): `reconcile`, `DerivedEntry` and `EntryOp` are built as 00 C-9's `AutoEntryDiff` (`Store/Pure/AutoEntryDiff.swift`): `Derived` carries the record's derived keys in `fields` (not one `value: Int`), `Op` is `.delete(rkey:date:)` or `.put(Derived)`, `deletableDays` is `Mode.health(deletableDays:)`, and the diff also skips a day with a hand-logged entry on a number tracker (`dayKeyed: true`), which the sketch here would have overwritten.
