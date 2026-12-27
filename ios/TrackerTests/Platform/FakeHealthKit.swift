// Apple Health in memory (docs/ios/port/20-healthkit.md §11): real samples,
// kept as HealthKit was seen to keep them on the simulator, for the engine's
// tests to ask what the engine asks of `HKHealthStore`.

import Foundation
import HealthKit
import Synchronization
import TrackerKit

@testable import Tracker

nonisolated final class FakeHealthKit: HealthKitStore {
    /// `HKError.errorDatabaseInaccessible`: the phone is locked.
    static let locked = HKError(.errorDatabaseInaccessible)
    static let notAsked = HKError(.errorAuthorizationNotDetermined)

    private struct Kept {
        var sample: HKSample
        /// This app's.
        var isOurs: Bool
    }

    private enum Event {
        case added(HKSample)
        case deleted(HKSampleType, HealthChanges.Deleted)

        var type: HKSampleType {
            switch self {
            case .added(let sample): sample.sampleType
            case .deleted(let type, _): type
            }
        }
    }

    private struct Observer {
        var types: Set<HKSampleType>
        var changed: @Sendable (Set<HKSampleType>, (any Error)?, ObserverAck) -> Void
    }

    private struct State {
        var kept: [Kept] = []
        var events: [Event] = []
        var observers: [Int: Observer] = [:]
        var nextObserver = 0
        var delivery: [String: HKUpdateFrequency] = [:]
        var error: HKError?
        var neverAsked: Set<HKSampleType> = []
        var isAvailable = true
        var share: [HKSampleType: HKAuthorizationStatus] = [:]
        var requestStatus: HKAuthorizationRequestStatus? = .unnecessary
        var earliest: [HKObjectType: Date] = [:]
        var tracks: [UUID: [GeoPoint]] = [:]
        var asked: [String] = []
        var askedFor: (share: Set<HKSampleType>, read: Set<HKObjectType>)?
        var acks = 0
    }

    private let state = Mutex(State())
    let cal: JSCalendar

    init(_ cal: JSCalendar) { self.cal = cal }

    // MARK: What a test says and sees

    /// Another app's samples.
    func add(_ samples: HKSample...) {
        state.withLock { state in
            for sample in samples {
                state.kept.append(Kept(sample: sample, isOurs: false))
                state.events.append(.added(sample))
            }
        }
    }

    /// The person deletes one in Apple Health.
    func remove(where isGone: (HKSample) -> Bool) {
        _ = state.withLock { Self.remove(from: &$0) { isGone($0.sample) } }
    }

    func setError(_ error: HKError?) { state.withLock { $0.error = error } }
    /// To share these was never asked: a question about them is an error, and
    /// what may be saved can be.
    func setNeverAsked(_ types: HKSampleType...) { state.withLock { $0.neverAsked = Set(types) } }
    func setAvailable(_ isAvailable: Bool) { state.withLock { $0.isAvailable = isAvailable } }
    func setShare(_ status: HKAuthorizationStatus, _ types: HKSampleType...) { state.withLock { for type in types { $0.share[type] = status } } }
    func setRequestStatus(_ status: HKAuthorizationRequestStatus?) { state.withLock { $0.requestStatus = status } }
    func setEarliest(_ dates: [HKObjectType: Date]) { state.withLock { $0.earliest = dates } }
    func setTrack(_ points: [GeoPoint], of uuid: UUID) { state.withLock { $0.tracks[uuid] = points } }

    /// What this app has saved, oldest first.
    var ours: [HKSample] { state.withLock { $0.kept.filter(\.isOurs).map(\.sample).sorted { $0.startDate < $1.startDate } } }
    var watched: Set<String> { state.withLock { Set($0.observers.values.flatMap(\.types).map(\.identifier)) } }
    var delivery: [String: HKUpdateFrequency] { state.withLock { $0.delivery } }
    var acks: Int { state.withLock { $0.acks } }
    var askedFor: (share: Set<HKSampleType>, read: Set<HKObjectType>)? { state.withLock { $0.askedFor } }

    /// Every question since this was last read, in order.
    func takeAsked() -> [String] {
        state.withLock {
            defer { $0.asked = [] }
            return $0.asked
        }
    }

    /// HealthKit says that a type changed, or that it can't be watched.
    func fire(_ type: HKSampleType, _ error: HKError? = nil) {
        let heard = state.withLock { state in
            let ids = state.observers.filter { $0.value.types.contains(type) }.keys
            defer { if error != nil { for id in ids { state.observers[id] = nil } } }
            return ids.compactMap { state.observers[$0]?.changed }
        }
        for changed in heard {
            changed([type], error, ObserverAck { [self] in state.withLock { $0.acks += 1 } })
        }
    }

    private func ask(_ question: String, of type: HKSampleType? = nil) throws {
        let error = state.withLock {
            $0.asked.append(question)
            return $0.error ?? (type.map($0.neverAsked.contains) == true ? Self.notAsked : nil)
        }
        if let error { throw error }
    }

    // MARK: HealthKitStore

    var isAvailable: Bool { state.withLock { $0.isAvailable } }

    func requestAuthorization(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws {
        try ask("authorize")
        state.withLock { $0.askedFor = (share, read) }
    }

    func requestStatus(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws -> HKAuthorizationRequestStatus {
        try ask("status \(share.count) \(read.count)")
        guard let status = state.withLock({ $0.requestStatus }) else { throw Self.locked }
        return status
    }

    func shareStatus(of type: HKSampleType) -> HKAuthorizationStatus { state.withLock { $0.share[type] ?? .notDetermined } }

    func earliestShared(_ types: Set<HKObjectType>) async throws -> [HKObjectType: Date] {
        try ask("earliest")
        return state.withLock { $0.earliest.filter { types.contains($0.key) } }
    }

    func samples(_ query: HealthQuery) async throws -> [HKSample] {
        try ask("samples \(query.type.identifier)", of: query.type)
        return state.withLock { $0.kept.filter { Self.isIn(query, $0) }.map(\.sample).sorted { $0.startDate < $1.startDate } }
    }

    func first(_ query: HealthQuery) async throws -> HKSample? {
        try ask("first \(query.type.identifier)", of: query.type)
        return state.withLock { $0.kept.filter { Self.isIn(query, $0) }.map(\.sample).min { $0.startDate < $1.startDate } }
    }

    private static func isIn(_ q: HealthQuery, _ kept: Kept) -> Bool {
        let s = kept.sample
        guard s.sampleType == q.type else { return false }
        if q.savedFor != nil || q.syncIDs != nil, !kept.isOurs { return false }
        if q.isOthers, kept.isOurs || s.trackerURI != nil { return false }
        if let part = q.part, !part.contains(s) { return false }
        if let uri = q.savedFor, s.trackerURI != uri { return false }
        if let ids = q.syncIDs, !ids.contains(s.syncID ?? "") { return false }
        if let uuid = q.uuid, s.uuid != uuid { return false }
        if let activity = q.activity, (s as? HKWorkout)?.workoutActivityType != activity { return false }
        if let from = q.from, q.isByStart ? s.startDate < from : s.endDate < from { return false }
        if let until = q.until, s.startDate >= until { return false }
        return true
    }

    func figure(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, _ time: DateInterval) async throws -> Double? {
        try ask("figure \(cal.dayKey(time.start))", of: type)
        // HealthKit raises here, and the app ends.
        precondition(how.suits(type), "\(how) of \(type)")
        return state.withLock { Self.figure($0.kept.map(\.sample), type, how, unit, time) }
    }

    func figures(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, from first: Date, until end: Date) async throws -> [Date: Double] {
        try ask("figures \(cal.dayKey(first)) \(cal.dayKey(end))", of: type)
        precondition(how.suits(type), "\(how) of \(type)")
        var days: [Date: Double] = [:], day = first
        while day < end {
            let next = cal.startOfDay(cal.addingDays(1, to: day))
            days[day] = state.withLock { Self.figure($0.kept.map(\.sample), type, how, unit, DateInterval(start: day, end: next)) }
            day = next
        }
        return days
    }

    /// A total is shared out over the time its sample covers.
    private static func figure(_ samples: [HKSample], _ type: HKQuantityType, _ how: HealthAggregation, _ unit: HKUnit, _ time: DateInterval) -> Double? {
        let parts = samples.compactMap { $0 as? HKQuantitySample }.filter { $0.quantityType == type }.sorted { $0.startDate < $1.startDate }.compactMap { s -> Double? in
            let value = s.quantity.doubleValue(for: unit), long = s.endDate.timeIntervalSince(s.startDate)
            if long == 0 { return s.startDate >= time.start && s.startDate < time.end ? value : nil }
            guard let shared = DateInterval(start: s.startDate, end: s.endDate).intersection(with: time)?.duration, shared > 0 else { return nil }
            return how == .sum ? value * shared / long : value
        }
        guard !parts.isEmpty else { return nil }
        return switch how {
        case .sum: parts.reduce(0, +)
        case .mean: parts.reduce(0, +) / Double(parts.count)
        case .latest: parts.last
        case .min: parts.min()
        case .max: parts.max()
        case .count, .any: nil
        }
    }

    func line<Line: Sendable>(of workout: UUID, _ line: @Sendable ([GeoPoint]) -> Line) async throws -> Line {
        try ask("track", of: HKSeriesType.workoutRoute())
        return line(state.withLock { $0.tracks[workout] ?? [] })
    }

    func save(_ samples: [HKSample]) async throws {
        try ask("save \(samples.count)")
        state.withLock { state in
            for sample in samples { Self.keep(sample, in: &state) }
        }
    }

    func saveWorkout(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: HealthMetadata) async throws {
        try await save([Workouts.of(activity, time, metadata.dictionary)])
    }

    /// One with the same identifier stays for a lower version, and gives way to
    /// any other.
    private static func keep(_ sample: HKSample, in state: inout State) {
        let version = { (sample: HKSample) in (sample.metadata?[HKMetadataKeySyncVersion] as? NSNumber)?.intValue ?? 0 }
        let isSame = { (kept: Kept) in kept.isOurs && kept.sample.sampleType == sample.sampleType && sample.syncID != nil && kept.sample.syncID == sample.syncID }
        if let held = state.kept.first(where: isSame) {
            guard version(sample) >= version(held.sample) else { return }
            _ = remove(from: &state, where: isSame)
        }
        state.kept.append(Kept(sample: sample, isOurs: true))
        state.events.append(.added(sample))
    }

    private static func remove(from state: inout State, where isGone: (Kept) -> Bool) -> Int {
        let gone = state.kept.filter(isGone).map(\.sample)
        state.kept.removeAll(where: isGone)
        state.events += gone.map { .deleted($0.sampleType, .init(uuid: $0.uuid.uuidString, syncID: $0.syncID)) }
        return gone.count
    }

    func delete(_ query: HealthQuery) async throws -> Int {
        try ask("delete")
        return state.withLock { state in Self.remove(from: &state) { $0.isOurs && Self.isIn(query, $0) } }
    }

    // MARK: Changes

    func anchor(_ type: HKSampleType, from first: Date) async throws -> HKQueryAnchor? {
        try ask("anchor \(type.identifier)", of: type)
        return state.withLock { state in
            state.events.lastIndex {
                if case .added(let sample) = $0 { sample.sampleType == type && sample.endDate >= first } else { false }
            }.map { HKQueryAnchor(fromValue: $0 + 1) }
        }
    }

    func changes(_ type: HKSampleType, since anchor: HKQueryAnchor) async throws -> HealthChanges {
        try ask("changes \(type.identifier)", of: type)
        return state.withLock { state in
            var changes = HealthChanges(anchor: anchor)
            guard let from = (0 ... state.events.count).first(where: { HKQueryAnchor(fromValue: $0) == anchor }) else { return changes }
            changes.anchor = HKQueryAnchor(fromValue: state.events.count)
            for event in state.events[from...] where event.type == type {
                switch event {
                case .added(let sample): changes.added.append(sample)
                case .deleted(_, let gone): changes.deleted.append(gone)
                }
            }
            return changes
        }
    }

    func observe(_ types: Set<HKSampleType>,
                 _ changed: @escaping @Sendable (Set<HKSampleType>, (any Error)?, ObserverAck) -> Void) -> @Sendable () -> Void {
        let id = state.withLock { state in
            state.nextObserver += 1
            state.observers[state.nextObserver] = Observer(types: types, changed: changed)
            return state.nextObserver
        }
        return { [self] in state.withLock { $0.observers[id] = nil } }
    }

    func setDelivery(of type: HKObjectType, _ often: HKUpdateFrequency?) async throws {
        state.withLock { $0.delivery[type.identifier] = often }
    }
}

/// `HKWorkout`'s own initializer is deprecated for a builder that needs a
/// store; a test has none. Behind a protocol, only this says so.
nonisolated protocol MakesWorkouts {
    static func make(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: [String: Any]?) -> HKWorkout
    static func make(_ activity: HKWorkoutActivityType, _ time: DateInterval, moving: TimeInterval, _ metres: Double, _ kcal: Double,
                     _ metadata: [String: Any]?) -> HKWorkout
}

nonisolated enum Workouts: MakesWorkouts {
    @available(iOS, deprecated: 17) @available(macOS, deprecated: 14)
    static func make(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: [String: Any]?) -> HKWorkout {
        HKWorkout(activityType: activity, start: time.start, end: time.end, workoutEvents: nil, totalEnergyBurned: nil, totalDistance: nil, metadata: metadata)
    }
    @available(iOS, deprecated: 17) @available(macOS, deprecated: 14)
    static func make(_ activity: HKWorkoutActivityType, _ time: DateInterval, moving: TimeInterval, _ metres: Double, _ kcal: Double,
                     _ metadata: [String: Any]?) -> HKWorkout {
        HKWorkout(activityType: activity, start: time.start, end: time.end, duration: moving, totalEnergyBurned: HKQuantity(unit: .kilocalorie(), doubleValue: kcal),
                  totalDistance: HKQuantity(unit: .meter(), doubleValue: metres), metadata: metadata)
    }
}

nonisolated extension MakesWorkouts {
    static func of(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: [String: Any]?) -> HKWorkout { make(activity, time, metadata) }
    /// Another app's.
    static func other(_ activity: HKWorkoutActivityType, _ time: DateInterval) -> HKWorkout { make(activity, time, nil) }
    /// Another app's, with its figures: each is under the type its sport's
    /// distance has.
    static func other(_ activity: HKWorkoutActivityType, _ time: DateInterval, moving: TimeInterval, metres: Double, kcal: Double, up: Double) -> HKWorkout {
        make(activity, time, moving: moving, metres, kcal, [HKMetadataKeyElevationAscended: HKQuantity(unit: .meter(), doubleValue: up)])
    }
}

/// A file in memory that a locked phone can't read.
nonisolated final class FakeHealthFile: HealthDeviceFile {
    private struct State {
        var data: Data?
        var isLocked = false
        var aside: Data?
        var writes = 0
    }

    private let state = Mutex(State())

    init(_ data: Data? = nil, isLocked: Bool = false) { state.withLock { $0 = State(data: data, isLocked: isLocked) } }

    var data: Data? { state.withLock { $0.data } }
    var aside: Data? { state.withLock { $0.aside } }
    var writes: Int { state.withLock { $0.writes } }
    func setLocked(_ isLocked: Bool) { state.withLock { $0.isLocked = isLocked } }

    func read() throws -> Data? {
        try state.withLock {
            if $0.isLocked { throw CocoaError(.fileReadNoPermission) }
            return $0.data
        }
    }

    func write(_ data: Data) throws {
        try state.withLock {
            if $0.isLocked { throw CocoaError(.fileWriteNoPermission) }
            $0.data = data
            $0.writes += 1
        }
    }

    func moveAside() throws {
        state.withLock {
            $0.aside = $0.data
            $0.data = nil
        }
    }

    func removeAside() throws { state.withLock { $0.aside = nil } }
    func readAside() throws -> Data? { aside }
    func writeAside(_ data: Data) throws { state.withLock { $0.aside = data } }
}
