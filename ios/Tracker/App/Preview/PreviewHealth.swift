// Apple Health for a sample account (`-health <mode>`): the phone's own, or one
// in memory with four weeks of samples up to the account's moment, the same
// ones every time. The engine over it is the app's own; only Apple's sheet is
// missing, so what it would ask is answered at once.
//
//     -route settings:Weight/health -health samples -health-sheet copy
//
// opens the link sheet from a tracker's settings, as far as
//
//     choose | both | copy | explain | outcome     first use; both: everything on
//     everything                                   the outcome with both on
//     stop                                         stopping one that uses it
//
// and `-health-sheet review` opens the Apple Health screen, which has no path.

#if DEBUG
import Foundation
import HealthKit
import Synchronization
import TrackerKit

enum PreviewHealth {
    /// nil without `-health`: a sample account has none.
    static func engine(_ world: PreviewWorld) -> HealthEngine? {
        guard let mode = world.arguments.health else { return nil }
        let folder = world.files.snapshot(did: world.did ?? "none").deletingLastPathComponent().appending(path: "health", directoryHint: .isDirectory)
        let kit: any HealthKitStore = mode == .system ? SystemHealthKitStore() : PreviewHealthKit(mode, now: world.clock.now(), cal: world.clock.cal)
        return HealthEngine(kit: kit, folder: folder, word: DeviceTraits.isPhone ? .iPhone : .iPad, clock: world.clock, log: .system("health"))
    }

    /// `-health-sheet <step>`; nil when it isn't asked for, or was opened.
    @MainActor private static var step: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.firstIndex(of: "-health-sheet").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }()

    @MainActor static func sheet(for tracker: TrackerRef, tools: HealthTools) async -> HealthLinkModel? {
        guard let step, step != "review" else { return nil }
        self.step = nil
        // Links made at launch are in first.
        try? await Task.sleep(for: .milliseconds(400))
        let at = tools.store.healthStanding(tools.store.tracker(byUri: tracker.uri) ?? tracker)
        let action: HealthSectionAction = step == "stop" ? .stop : at.link == nil ? .use : at.isUsedHere ? .change : .useHere
        guard let model = HealthLinkModel(action, for: at.tracker, tools: tools), !["choose", "stop"].contains(step) else {
            return HealthLinkModel(action, for: at.tracker, tools: tools)
        }
        if step == "both" || step == "everything" { model.send(.setSave(true)) }
        if ["both", "everything", "copy"].contains(step) { model.send(.setDestination(.tracker)) }
        guard step != "both" else { return model }
        await model.askFirst()
        if step == "everything" { model.send(.confirmCopy) }
        if step == "everything" || step == "outcome" { model.send(.continueToSystem) }
        return model
    }

    /// `-health linked`: some of the account's trackers use it already, one of
    /// them only on another device.
    static func link(in container: AppContainer) async {
        guard let mode = PreviewFixture.launch?.arguments.health else { return }
        let store = container.store
        while store.loadedAt == nil {
            guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
        }
        defer { if step == "review" { container.router.openAppleHealth() } }
        guard mode == .linked else { return }
        var isElsewhereTaken = false
        for tracker in store.trackers where !tracker.tracker.isArchived && tracker.spaceURI == nil {
            guard case .link(let presets) = store.healthStanding(tracker).offer, let id = presets.first, let preset = HealthPresets.preset(id) else { continue }
            if !isElsewhereTaken, preset.id == "sleep" {
                isElsewhereTaken = true
                let linkedAt = ISOTime.string(container.clock.now())
                store.updateTracker(tracker, ["health": .set(["metric": .string(preset.metric), "direction": "read", "publish": false, "linkedAt": .string(linkedAt)])])
                continue
            }
            let choice = HealthChoice(preset: id, read: true, save: false, destination: .device, copyPast: false)
            store.applyHealth(HealthApply(choice: choice, linkIn: preset.isSensitive ? .device : .record), to: tracker.uri)
        }
    }
}

/// Samples in memory. It says no more than HealthKit would: a type with
/// nothing reads as empty, and why is never said.
nonisolated final class PreviewHealthKit: HealthKitStore {
    private struct State {
        var samples: [HKSample] = []
        /// What it was asked to share, and to save.
        var read: Set<HKObjectType> = [], saved: Set<HKSampleType> = []
    }

    private let mode: PreviewArguments.Health
    private let now: Date
    private let cal: JSCalendar
    private let state = Mutex(State())

    init(_ mode: PreviewArguments.Health, now: Date, cal: JSCalendar) {
        self.mode = mode
        self.now = now
        self.cal = cal
        if mode != .empty { state.withLock { $0.samples = Self.month(before: now, cal) } }
        // What is linked was asked for.
        let workouts = Workout.sports.compactMap(\.id).map {
            HealthWorkoutReads(sport: $0.rawValue, columns: WorkoutKey.allCases.map(\.rawValue), route: true)
        }
        if mode == .linked { state.withLock { $0.read = HealthTypes.read(Set(HealthMetric.allCases.map(\.rawValue)), workouts: workouts) } }
    }

    // MARK: The samples

    private static func month(before now: Date, _ cal: JSCalendar) -> [HKSample] {
        var out: [HKSample] = []
        let today = cal.startOfDay(now)
        for back in 0 ..< 28 {
            let day = cal.addingDays(-back, to: today), wobble = Double((back * 37) % 11) / 10
            func at(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3600) }
            func add(_ id: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit, _ hour: Double, for long: TimeInterval = 0) {
                out.append(HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value), start: at(hour), end: at(hour) + long))
            }
            func add(_ id: HKCategoryTypeIdentifier, _ value: Int, _ hour: Double, for long: TimeInterval) {
                out.append(HKCategorySample(type: HKCategoryType(id), value: value, start: at(hour), end: at(hour) + long))
            }
            add(.stepCount, 3200 + 900 * wobble, .count(), 8, for: 1800)
            add(.stepCount, 4100 + 1300 * wobble, .count(), 17, for: 2400)
            add(.distanceWalkingRunning, 5200 + 1800 * wobble, .meter(), 17, for: 2400)
            add(.activeEnergyBurned, 420 + 90 * wobble, .kilocalorie(), 17, for: 2400)
            add(.appleExerciseTime, 32 + 12 * wobble, .minute(), 17, for: 2400)
            add(.flightsClimbed, (8 + 6 * wobble).rounded(), .count(), 9, for: 60)
            add(.bodyMass, 71.4 + 0.05 * Double(back) - 0.3 * wobble, .gramUnit(with: .kilo), 7)
            for (hour, ml) in [(8.0, 250.0), (13.0, 500.0), (18.0, 250.0 + (250 * wobble).rounded())] { add(.dietaryWater, ml, .literUnit(with: .milli), hour) }
            add(.dietaryCaffeine, 95, .gramUnit(with: .milli), 8.5)
            add(.restingHeartRate, 52 + (4 * wobble).rounded(), HealthFigureUnit.beats, 7)
            add(.sleepAnalysis, HKCategoryValueSleepAnalysis.asleepCore.rawValue, -0.7, for: 3600 * (7.1 + 0.6 * wobble))
            if back % 3 != 2 { add(.mindfulSession, 0, 6.8, for: 600) }
            if back % 3 == 0 { out.append(PreviewWorkouts.of(.running, DateInterval(start: at(18), duration: 3130 - 200 * wobble), metres: 10_200 - 900 * wobble)) }
        }
        return out.filter { $0.startDate <= now }
    }

    // MARK: Permission

    var isAvailable: Bool { true }

    func requestAuthorization(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws {
        if mode == .restricted { throw HKError(.errorHealthDataRestricted) }
        state.withLock {
            $0.read.formUnion(read)
            $0.saved.formUnion(share)
        }
    }

    func requestStatus(share: Set<HKSampleType>, read: Set<HKObjectType>) async throws -> HKAuthorizationRequestStatus {
        state.withLock { $0.read.isSuperset(of: read) && $0.saved.isSuperset(of: share) } ? .unnecessary : .shouldRequest
    }

    func shareStatus(of type: HKSampleType) -> HKAuthorizationStatus {
        guard state.withLock({ $0.saved.contains(type) }) else { return .notDetermined }
        return mode == .refused ? .sharingDenied : .sharingAuthorized
    }

    func earliestShared(_ types: Set<HKObjectType>) async throws -> [HKObjectType: Date] {
        guard mode == .limited else { return [:] }
        return Dictionary(uniqueKeysWithValues: types.map { ($0, cal.startOfDay(cal.addingDays(-10, to: now))) })
    }

    // MARK: Reading

    private func held(_ query: HealthQuery) -> [HKSample] {
        state.withLock(\.samples).filter { s in
            s.sampleType == query.type && query.uuid.map { $0 == s.uuid } != false
                && query.savedFor.map { $0 == s.trackerURI } != false && query.syncIDs.map { s.syncID.map($0.contains) == true } != false
                && query.activity.map { ($0 as HKWorkoutActivityType?) == (s as? HKWorkout)?.workoutActivityType } != false
                && query.from.map { (query.isByStart ? s.startDate : s.endDate) >= $0 } != false && query.until.map { s.startDate < $0 } != false
        }.sorted { $0.startDate < $1.startDate }
    }

    func samples(_ query: HealthQuery) async throws -> [HKSample] { held(query) }

    func figure(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, _ time: DateInterval) async throws -> Double? {
        let values = held(HealthQuery(type: type, from: time.start, until: time.end, isByStart: true))
            .compactMap { ($0 as? HKQuantitySample)?.quantity.doubleValue(for: unit) }
        return switch how {
        case .sum: values.isEmpty ? nil : values.reduce(0, +)
        case .mean: values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        case .latest: values.last
        case .min: values.min()
        case .max: values.max()
        case .count, .any: nil
        }
    }

    func figures(_ type: HKQuantityType, _ how: HealthAggregation, in unit: HKUnit, from first: Date, until end: Date) async throws -> [Date: Double] {
        var days: [Date: Double] = [:], day = first
        while day < end {
            let next = cal.startOfDay(cal.addingDays(1, to: day))
            days[day] = try await figure(type, how, in: unit, DateInterval(start: day, end: next))
            day = next
        }
        return days
    }

    func line<Line: Sendable>(of workout: UUID, _ line: @Sendable ([GeoPoint]) -> Line) async throws -> Line { line([]) }

    // MARK: Saving. Changes are never told of, and a workout isn't kept.

    func save(_ samples: [HKSample]) async throws {
        let ids = Set(samples.compactMap(\.syncID))
        state.withLock {
            $0.samples.removeAll { $0.syncID.map(ids.contains) == true }
            $0.samples += samples
        }
    }

    func saveWorkout(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metadata: HealthMetadata) async throws {}

    func delete(_ query: HealthQuery) async throws -> Int {
        let gone = Set(held(query).map(\.uuid))
        state.withLock { $0.samples.removeAll { gone.contains($0.uuid) } }
        return gone.count
    }

    func anchor(_ type: HKSampleType, from first: Date) async throws -> HKQueryAnchor? { nil }
    func changes(_ type: HKSampleType, since anchor: HKQueryAnchor) async throws -> HealthChanges { HealthChanges(anchor: anchor) }
    func observe(_ types: Set<HKSampleType>, _ changed: @escaping @Sendable (Set<HKSampleType>, (any Error)?, ObserverAck) -> Void) -> @Sendable () -> Void { {} }
    func setDelivery(of type: HKObjectType, _ often: HKUpdateFrequency?) async throws {}
}

/// The one way to make a workout in memory is deprecated; asked for through a
/// protocol, it warns of nothing.
private nonisolated protocol MakesPreviewWorkouts {
    static func make(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metres: Double) -> HKWorkout
}

private nonisolated enum PreviewWorkouts: MakesPreviewWorkouts {
    @available(iOS, deprecated: 17) @available(macOS, deprecated: 14)
    static func make(_ activity: HKWorkoutActivityType, _ time: DateInterval, _ metres: Double) -> HKWorkout {
        HKWorkout(activityType: activity, start: time.start, end: time.end, workoutEvents: nil, totalEnergyBurned: nil,
                  totalDistance: HKQuantity(unit: .meter(), doubleValue: metres), metadata: nil)
    }
}

private nonisolated extension MakesPreviewWorkouts {
    static func of(_ activity: HKWorkoutActivityType, _ time: DateInterval, metres: Double) -> HKWorkout { make(activity, time, metres) }
}
#endif
