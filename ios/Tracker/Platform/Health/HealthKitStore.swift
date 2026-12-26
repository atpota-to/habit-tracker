// The one door to HealthKit (docs/ios/port/20-healthkit.md §3, §5, §6): what
// the engine asks of the system's store, narrow enough that the tests keep
// samples in memory and ask the same questions of them. Nothing else in the
// app runs a query.
//
// QUESTIONS ARE STRUCTURES, NOT PREDICATES, since only HealthKit can evaluate
// its own.
//
// A THROW IS NOT AN ANSWER. The store is encrypted while the phone is locked,
// and a type never asked for is refused; neither says there is nothing. A type
// the person didn't share does: it reads as empty, and Apple never says so.

import CoreLocation
import HealthKit
import TrackerKit

/// The samples a type's reading counts, where it leaves some of them out.
nonisolated enum HealthPart: Sendable, Hashable {
    /// Of a night, not the time in bed, nor awake.
    case asleep
    /// Of the hours, not those sat through.
    case stood
    /// Of a mind, not a passing emotion.
    case dailyMood

    var predicate: NSPredicate {
        switch self {
        case .asleep: HKCategoryValueSleepAnalysis.predicateForSamples(equalTo: HKCategoryValueSleepAnalysis.allAsleepValues)
        case .stood: HKCategoryValueAppleStandHour.predicateForSamples(.equalTo, value: .stood)
        case .dailyMood: HKQuery.predicateForStatesOfMind(with: .dailyMood)
        }
    }

    func contains(_ sample: HKSample) -> Bool {
        switch self {
        case .asleep: (sample as? HKCategorySample).flatMap { HKCategoryValueSleepAnalysis(rawValue: $0.value) }
            .map(HKCategoryValueSleepAnalysis.allAsleepValues.contains) ?? false
        case .stood: (sample as? HKCategorySample)?.value == HKCategoryValueAppleStandHour.stood.rawValue
        case .dailyMood: (sample as? HKStateOfMind)?.kind == .dailyMood
        }
    }
}

/// Which samples.
nonisolated struct HealthQuery: Sendable {
    var type: HKSampleType
    var from: Date?
    var until: Date?
    /// Only those starting in `from ..< until`; else any that overlaps it.
    var isByStart = false
    /// Only those this app saved for a tracker, by its URI.
    var savedFor: String?
    /// Only those this app saved under one of these identifiers.
    var syncIDs: [String]?
    /// Only those this app didn't save, on this device or another.
    var isOthers = false
    /// Only the workouts of one kind.
    var activity: HKWorkoutActivityType?
    var part: HealthPart?
    var uuid: UUID?
}

/// What happened to one type since an anchor.
nonisolated struct HealthChanges: Sendable {
    /// All HealthKit still says of a sample that is gone.
    struct Deleted: Sendable, Hashable {
        var uuid: String
        var syncID: String?
    }

    var added: [HKSample] = []
    var deleted: [Deleted] = []
    var anchor: HKQueryAnchor?
}

nonisolated protocol HealthKitStore: Sendable {
    /// False on a Mac, and where the device keeps no health data.
    var isAvailable: Bool { get }

    // MARK: Permission

    func requestAuthorization(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws
    func requestStatus(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws -> HKAuthorizationRequestStatus
    /// Whether it may be saved. Whether it may be read is never known.
    func shareStatus(of type: HKSampleType) -> HKAuthorizationStatus
    /// The first moment shared, for each type whose history the person limited.
    func earliestShared(_ types: Set<HKObjectType>) async throws -> [HKObjectType: Date]

    // MARK: Reading

    /// Oldest first.
    func samples(_ query: HealthQuery) async throws -> [HKSample]
    /// The one that started first; nil when there are none.
    func first(_ query: HealthQuery) async throws -> HKSample?
    /// One figure over every app's samples in a stretch of time (a day at
    /// most), two devices' counted once, a total's sample shared out over the
    /// days it covers. nil when there are none. `how` must suit the type
    /// (`HealthAggregation.suits`): HealthKit raises for one that doesn't.
    func figure(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, _ time: DateInterval) async throws -> Double?
    /// The same for each day from `first` until `end`, by the start of the day.
    func figures(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, from first: Date, until end: Date) async throws -> [Date: Double]
    /// What `line` makes of a workout's track, all of its routes' fixes in
    /// order; the track itself goes no further. Of one with no route, or gone,
    /// it is given none.
    func line<Line: Sendable>(of workout: UUID, _ line: @Sendable ([GeoPoint]) -> Line) async throws -> Line

    // MARK: Saving

    /// All or none.
    func save(_ samples: [HKSample]) async throws
    func saveWorkout(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: HealthMetadata) async throws
    /// Only what this app saved can go. Returns how many did.
    func delete(_ query: HealthQuery) async throws -> Int

    // MARK: Changes

    /// What a type has had added and deleted since `anchor`, all of it.
    func changes(_ type: HKSampleType, since anchor: HKQueryAnchor) async throws -> HealthChanges
    /// An anchor to start from: that of the last sample saved that is no older
    /// than `first`, or nil when there is none. A type's whole past is years of
    /// samples.
    func anchor(_ type: HKSampleType, from first: Date) async throws -> HKQueryAnchor?
    /// Calls `changed` whenever one of `types` changes, from any thread, once
    /// to begin with; each call must be acknowledged. An error ends it. Returns
    /// what stops it.
    func observe(_ types: Set<HKSampleType>,
                 _ changed: @escaping @Sendable (Set<HKSampleType>, (any Error)?, ObserverAck) -> Void) -> @Sendable () -> Void
    /// Should the system start the app for this type's changes? nil: no more.
    func setDelivery(of type: HKObjectType, _ often: HKUpdateFrequency?) async throws
}

/// Apple Health itself. One `HKHealthStore` for the life of the app, as Apple
/// asks.
nonisolated struct SystemHealthKitStore: HealthKitStore {
    let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    // MARK: Permission

    func requestAuthorization(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws {
        try await store.requestAuthorization(toShare: share, read: read)
    }

    func requestStatus(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws -> HKAuthorizationRequestStatus {
        try await store.statusForAuthorizationRequest(toShare: share, read: read)
    }

    func shareStatus(of type: HKSampleType) -> HKAuthorizationStatus {
        store.authorizationStatus(for: type)
    }

    func earliestShared(_ types: Set<HKObjectType>) async throws -> [HKObjectType: Date] {
        try await store.earliestAuthorizedSampleDate(for: types)
    }

    // MARK: Reading

    private func predicate(_ q: HealthQuery) -> NSPredicate? {
        var all: [NSPredicate] = []
        if q.from != nil || q.until != nil {
            all.append(HKQuery.predicateForSamples(withStart: q.from, end: q.until, options: q.isByStart ? .strictStartDate : []))
        }
        if q.savedFor != nil || q.syncIDs != nil { all.append(HKQuery.predicateForObjects(from: HKSource.default())) }
        if let uri = q.savedFor { all.append(HKQuery.predicateForObjects(withMetadataKey: HealthMetadata.trackerKey, allowedValues: [uri])) }
        if let ids = q.syncIDs { all.append(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: ids)) }
        if q.isOthers {
            // The same app on another device may be another source: the tracker it names tells.
            let ours = [HKQuery.predicateForObjects(from: HKSource.default()), HKQuery.predicateForObjects(withMetadataKey: HealthMetadata.trackerKey)]
            all += ours.map(NSCompoundPredicate.init(notPredicateWithSubpredicate:))
        }
        if let activity = q.activity { all.append(HKQuery.predicateForWorkouts(with: activity)) }
        if let part = q.part { all.append(part.predicate) }
        if let uuid = q.uuid { all.append(HKQuery.predicateForObject(with: uuid)) }
        return all.isEmpty ? nil : NSCompoundPredicate(andPredicateWithSubpredicates: all)
    }

    func samples(_ query: HealthQuery) async throws -> [HKSample] {
        try await HKSampleQueryDescriptor(predicates: [.sample(type: query.type, predicate: predicate(query))],
                                          sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
    }

    func first(_ query: HealthQuery) async throws -> HKSample? {
        try await HKSampleQueryDescriptor(predicates: [.sample(type: query.type, predicate: predicate(query))],
                                          sortDescriptors: [SortDescriptor(\.startDate)], limit: 1).result(for: store).first
    }

    func figure(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, _ time: DateInterval) async throws -> Double? {
        guard let options = how.statisticsOptions else { throw HealthSyncError.notQuantity }
        // One figure for a stretch of time counts a sample across midnight
        // whole, on both days. A figure for each day shares it out, and is only
        // doubted when it says nothing (20 §1, the iOS 27 report).
        if how == .sum, let day = try await figures(type, how, in: unit, from: time.start, until: time.end)[time.start] { return day }
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: time.start, end: time.end)), options: options)
        do {
            return try await query.result(for: store).flatMap(how.quantity)?.doubleValue(for: unit)
        } catch HKError.errorNoData {
            return nil
        }
    }

    func figures(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, from first: Date, until end: Date) async throws -> [Date: Double] {
        guard let options = how.statisticsOptions else { throw HealthSyncError.notQuantity }
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: first, end: end)), options: options,
            anchorDate: first, intervalComponents: DateComponents(day: 1))
        do {
            // A sample across an end of it brings a part of the day beyond.
            return try await query.result(for: store).statistics().filter { $0.startDate >= first && $0.startDate < end }.reduce(into: [:]) { days, day in
                days[day.startDate] = how.quantity(in: day)?.doubleValue(for: unit)
            }
        } catch HKError.errorNoData {
            return [:]
        }
    }

    func line<Line: Sendable>(of workout: UUID, _ line: @Sendable ([GeoPoint]) -> Line) async throws -> Line {
        guard let workout = try await samples(HealthQuery(type: .workoutType(), uuid: workout)).first as? HKWorkout else { return line([]) }
        let routes = try await HKSampleQueryDescriptor(predicates: [.workoutRoute(HKQuery.predicateForObjects(from: workout))],
                                                       sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
        var points: [GeoPoint] = []
        for route in routes {
            for try await at in HKWorkoutRouteQueryDescriptor(route).results(for: store) where at.horizontalAccuracy >= 0 {
                points.append(GeoPoint(lat: at.coordinate.latitude, lon: at.coordinate.longitude,
                                       t: (at.timestamp.timeIntervalSince1970 * 1000).rounded(.down)))
            }
        }
        return line(points)
    }

    // MARK: Saving

    func save(_ samples: [HKSample]) async throws {
        try await store.save(samples)
    }

    func saveWorkout(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: HealthMetadata) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = activity
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: time.start)
            try await builder.addMetadata(metadata.dictionary)
            try await builder.endCollection(at: time.end)
            _ = try await builder.finishWorkout()
        } catch {
            builder.discardWorkout()
            throw error
        }
    }

    func delete(_ query: HealthQuery) async throws -> Int {
        guard let predicate = predicate(query) else { return 0 }
        do {
            return try await store.deleteObjects(of: query.type, predicate: predicate)
        } catch HKError.errorNoData {
            return 0
        }
    }

    // MARK: Changes

    func anchor(_ type: HKSampleType, from first: Date) async throws -> HKQueryAnchor? {
        // An answer's anchor is that of the last thing in it, not the store's
        // last: with no sample there, the next question would be about all of
        // the past.
        let recent = HKQuery.predicateForSamples(withStart: first, end: nil)
        var last: HKQueryAnchor?, at: HKQueryAnchor?
        while true {
            let query = HKAnchoredObjectQueryDescriptor(predicates: [.sample(type: type, predicate: recent)], anchor: at, limit: 1000)
            let next = try await query.result(for: store)
            at = next.newAnchor
            if !next.addedSamples.isEmpty { last = at }
            if next.addedSamples.isEmpty, next.deletedObjects.isEmpty { return last }
        }
    }

    func changes(_ type: HKSampleType, since anchor: HKQueryAnchor) async throws -> HealthChanges {
        var changes = HealthChanges(anchor: anchor)
        while true {
            let query = HKAnchoredObjectQueryDescriptor(predicates: [.sample(type: type)], anchor: changes.anchor, limit: 1000)
            let next = try await query.result(for: store)
            changes.added += next.addedSamples
            changes.deleted += next.deletedObjects.map {
                .init(uuid: $0.uuid.uuidString, syncID: $0.metadata?[HKMetadataKeySyncIdentifier] as? String)
            }
            changes.anchor = next.newAnchor
            if next.addedSamples.isEmpty, next.deletedObjects.isEmpty { return changes }
        }
    }

    func observe(_ types: Set<HKSampleType>,
                 _ changed: @escaping @Sendable (Set<HKSampleType>, (any Error)?, ObserverAck) -> Void) -> @Sendable () -> Void {
        let query = HKObserverQuery(queryDescriptors: types.map { HKQueryDescriptor(sampleType: $0, predicate: nil) }) { _, some, handler, error in
            changed(some ?? types, error, ObserverAck(handler))
        }
        store.execute(query)
        return { [store] in store.stop(query) }
    }

    func setDelivery(of type: HKObjectType, _ often: HKUpdateFrequency?) async throws {
        if let often {
            try await store.enableBackgroundDelivery(for: type, frequency: often)
        } else {
            try await store.disableBackgroundDelivery(for: type)
        }
    }
}
