// The observers, the files behind them and what permission says
// (docs/ios/port/20-healthkit.md §4, §5.4, §8.4, §11; 25-health-opt-in.md
// §4.7, §9.2, §9.5; C-47, C-216).

import Foundation
import HealthKit
import Synchronization
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct HealthObserversTests {
    typealias B = HealthBench
    private static let steps = HKQuantityType(.stepCount), water = HKQuantityType(.dietaryWater)

    /// This device's file, a store in memory, and what the observers told.
    private final class Rig {
        let b = HealthBench()
        let file: FakeHealthFile
        let anchors: FakeHealthFile
        let device: HealthDeviceStore
        let observers: HealthObservers
        var told: [HealthChange] = []
        var isHandled = true
        var hold: Task<Void, Never>?
        var linked = 0
        var unlinked = 0

        let overlay: HealthOverlay

        /// - Parameter routes: the overlay's file: the trackers whose routes
        ///   an earlier launch read.
        init(_ links: [String: String] = [:], file: FakeHealthFile? = nil, anchors: FakeHealthFile = FakeHealthFile(), routes: URL? = nil,
             patience: Duration = .seconds(20)) {
            overlay = HealthOverlay(cacheURL: routes)
            self.file = file ?? FakeHealthFile()
            self.anchors = anchors
            device = HealthDeviceStore(file: self.file, log: .silent)
            for (tracker, metric) in links { Self.link(device, tracker, metric) }
            let clock = BenchClock(b)
            observers = HealthObservers(kit: b.kit, device: device, overlay: overlay, anchors: AnchorStore(anchors), clock: clock, log: .silent, patience: patience)
            observers.handle = { [unowned self] change in
                told.append(change)
                await hold?.value
                return isHandled
            }
            observers.linked = { [unowned self] in linked += 1 }
            observers.unlinked = { [unowned self] in unlinked += 1 }
        }

        static func link(_ device: HealthDeviceStore, _ tracker: String, _ metric: String) {
            device.update(tracker) {
                $0.syncHere = true
                $0.metric = metric
            }
        }
    }

    private struct BenchClock: StoreClock {
        let b: HealthBench
        init(_ b: HealthBench) { self.b = b }
        func now() -> Date { b.now }
        var cal: JSCalendar { b.cal }
        var locale: Locale { Locale(identifier: "en_GB") }
    }

    /// At most ten seconds: the machine is shared.
    private func wait(_ isDone: () -> Bool, _ location: SourceLocation = #_sourceLocation) async throws {
        for _ in 0 ..< 1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(), sourceLocation: location)
    }

    /// A type with something lately, read once, so that its next changes are
    /// told apart.
    private func primed(_ rig: Rig, _ type: HKSampleType, with sample: HKSample) async throws {
        rig.b.kit.add(sample)
        rig.observers.start()
        rig.b.kit.fire(type)
        try await wait { rig.b.kit.acks == 1 }
        rig.told = []
    }

    private func lately(_ rig: Rig) -> HKSample {
        rig.b.quantity(.stepCount, 10, .count(), rig.b.at("2026-10-14", 9))
    }

    // MARK: What is watched

    /// By the time `start` returns: the launch it is part of ends next.
    @Test func watchingBeforeLaunchEnds() {
        let rig = Rig(["at://a": "steps", "at://b": "bloodPressure", "at://c": "someday"])
        #expect(rig.b.kit.watched.isEmpty)
        rig.observers.start()
        #expect(rig.b.kit.watched == Set([Self.steps, HKQuantityType(.bloodPressureSystolic), HKQuantityType(.bloodPressureDiastolic)].map(\.identifier)))
        #expect(rig.linked == 1)
    }

    /// Nothing linked: HealthKit hears nothing of this app.
    @Test func nothingLinked() async throws {
        let rig = Rig()
        rig.observers.start()
        rig.observers.resume()
        try await Task.sleep(for: .milliseconds(100))
        #expect(rig.b.kit.watched.isEmpty && rig.b.kit.delivery.isEmpty && rig.b.kit.takeAsked().isEmpty && rig.linked == 0)
    }

    @Test func howOften() async throws {
        let rig = Rig(["at://a": "steps", "at://b": "sleep", "at://c": "workout"])
        rig.observers.start()
        try await wait { rig.b.kit.delivery.count == 3 }
        #expect(rig.b.kit.delivery == [Self.steps.identifier: .hourly, HKCategoryType(.sleepAnalysis).identifier: .immediate, HKWorkoutType.workoutType().identifier: .immediate])
    }

    /// Routes too while a workout tracker's are read here, from the moment the
    /// app starts, and no longer than that.
    @Test func routesWhileTheyAreRead() async throws {
        let route = HKSeriesType.workoutRoute(), workout = HKWorkoutType.workoutType()
        let folder = FileManager.default.temporaryDirectory.appending(path: "routes-\(UUID().uuidString).json")
        let file = Data(#"{"version":1,"entries":{},"knownFrom":{},"heartRate":{},"routes":{"at://r":"public","at://gone":"private"}}"#.utf8)
        try file.write(to: folder)
        let rig = Rig(["at://r": "workout", "at://w": "workout"], routes: folder)
        rig.observers.start()
        #expect(rig.b.kit.watched == [workout.identifier, route.identifier])
        try await wait { rig.b.kit.delivery == [workout.identifier: .immediate, route.identifier: .immediate] }
        // Whatever is said of them first is the last days', and of routes only.
        rig.b.kit.fire(route)
        try await wait { rig.b.kit.acks == 1 }
        #expect(rig.told == [HealthChange(metrics: ["workout"], days: nil, isOfRoutes: true)])
        // They are turned off; the workouts are watched on.
        rig.overlay.forget(trackerURI: "at://r")
        try await wait { rig.b.kit.watched == [workout.identifier] && rig.b.kit.delivery == [workout.identifier: .immediate] }
        #expect(rig.unlinked == 0)
        // One nobody syncs here any more, left in the cache, watches nothing.
        #expect(rig.overlay.trackersWithRoutes == ["at://gone"])
    }

    /// A route saved says of which day its workout is, as well as any sample;
    /// one deleted says nothing, and is no word about its workout.
    @Test func whichRoutes() {
        let b = HealthBench(), run = Workouts.other(.running, DateInterval(start: b.at("2026-10-17", 23, 30), duration: 3600))
        let saved = HealthChange(HealthChanges(added: [run]), of: HKSeriesType.workoutRoute(), metrics: ["workout"], cal: b.cal)
        #expect(saved == HealthChange(metrics: ["workout"], days: ["2026-10-17"], isOfRoutes: true))
        let gone = HealthChange(HealthChanges(deleted: [.init(uuid: "A")]), of: HKSeriesType.workoutRoute(), metrics: ["workout"], cal: b.cal)
        #expect(gone.isOfRoutes && !gone.isEmpty && gone.days == [] && gone.deleted == ["A"])
        #expect(!HealthChange(HealthChanges(added: [run]), of: .workoutType(), metrics: ["workout"], cal: b.cal).isOfRoutes)
    }

    /// Linked and unlinked while the app runs; the last one gone, everything
    /// goes with it.
    @Test func followsTheFile() async throws {
        let rig = Rig(["at://a": "steps"])
        try await primed(rig, Self.steps, with: lately(rig))
        Rig.link(rig.device, "at://did:plc:other/n/b", "water")
        try await wait { rig.b.kit.watched.count == 2 }
        rig.device.remove("at://a")
        try await wait { rig.b.kit.watched == [Self.water.identifier] }
        try await wait { rig.b.kit.delivery == [Self.water.identifier: .hourly] }
        #expect(rig.unlinked == 0)
        // That account signs out.
        rig.device.removeAll(did: "did:plc:other")
        try await wait { rig.b.kit.watched.isEmpty && rig.unlinked > 0 }
        #expect(try AnchorStore(rig.anchors).types().isEmpty)
        #expect(rig.linked == 1)
    }

    /// Unlinked in an earlier launch that ended too soon to say so.
    @Test func whatWasLeftOn() async throws {
        let anchors = FakeHealthFile()
        try AnchorStore(anchors).set(HKQueryAnchor(fromValue: 1), of: Self.steps)
        let rig = Rig(["at://b": "water"], anchors: anchors)
        rig.observers.start()
        #expect(try AnchorStore(anchors).types() == [Self.water.identifier])
        #expect(rig.unlinked == 0)
        // Watched, and unlinked before it was ever read.
        rig.device.remove("at://b")
        try await wait { rig.unlinked > 0 && rig.b.kit.delivery.isEmpty }
        #expect(try AnchorStore(anchors).types().isEmpty)
    }

    /// Before the phone's first unlock the file can't be read: not the same as
    /// nothing linked.
    @Test func aFileNotReadYet() async throws {
        let first = Rig(["at://a": "steps"])
        let anchors = FakeHealthFile()
        try AnchorStore(anchors).set(HKQueryAnchor(fromValue: 1), of: Self.steps)
        first.file.setLocked(true)
        let rig = Rig(file: first.file, anchors: anchors)
        rig.observers.start()
        #expect(rig.unlinked == 0 && rig.b.kit.watched.isEmpty)
        #expect(try AnchorStore(anchors).types() == [Self.steps.identifier])
        first.file.setLocked(false)
        rig.device.reload()
        rig.observers.resume()
        #expect(rig.b.kit.watched == [Self.steps.identifier])
    }

    // MARK: What is heard

    /// First where to go on from, then only what is new, by its day.
    @Test func whatChanged() async throws {
        let rig = Rig(["at://a": "steps"]), b = rig.b
        b.kit.add(lately(rig))
        rig.observers.start()
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 1 }
        #expect(rig.told == [HealthChange(metrics: ["steps"], days: nil)])
        // Over midnight: both days. And one five years old, which a tracker
        // may show.
        b.kit.add(b.quantity(.stepCount, 10, .count(), b.at("2026-10-17", 23, 50), for: 1200), b.quantity(.stepCount, 10, .count(), b.at("2021-10-17", 9)))
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 2 }
        #expect(rig.told.count == 2 && rig.told.last == HealthChange(metrics: ["steps"], days: ["2021-10-17", "2026-10-17", "2026-10-18"]))
        // Nothing new: the store isn't asked.
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 3 }
        #expect(rig.told.count == 2)
    }

    /// HealthKit's own first anchor would then be the start of everything, and
    /// the next change years of samples.
    @Test func nothingLately() async throws {
        let rig = Rig(["at://a": "steps"]), b = rig.b, first = HealthChange(metrics: ["steps"], days: nil)
        for day in 1 ... 9 { b.kit.add(b.quantity(.stepCount, 10, .count(), b.at("2026-10-0\(day)", 9))) }
        rig.observers.start()
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 1 }
        #expect(rig.told == [first])
        #expect(try AnchorStore(rig.anchors).anchor(of: Self.steps) == nil)
        // Still watched, and asked for once a change, not at every turn.
        #expect(try AnchorStore(rig.anchors).types() == [Self.steps.identifier])
        rig.observers.resume()
        b.kit.add(b.quantity(.stepCount, 10, .count(), b.at("2026-10-18", 9)))
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 2 }
        #expect(rig.told == [first, first])
        b.kit.add(b.quantity(.stepCount, 10, .count(), b.at("2026-10-18", 10)))
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 3 }
        #expect(rig.told.count == 3 && rig.told.last?.days == ["2026-10-18"])
        #expect(b.kit.takeAsked().filter { $0.hasPrefix("changes") }.count == 1)
    }

    @Test func aNightIsTheDayWokenUpOn() async throws {
        let rig = Rig(["at://a": "sleep"]), b = rig.b, sleep = HKCategoryType(.sleepAnalysis)
        try await primed(rig, sleep, with: b.category(.sleepAnalysis, HKCategoryValueSleepAnalysis.asleepCore.rawValue, b.at("2026-10-15", 23), for: 3600))
        b.kit.add(b.category(.sleepAnalysis, HKCategoryValueSleepAnalysis.asleepCore.rawValue, b.at("2026-10-16", 23), for: 3600))
        b.kit.fire(sleep)
        try await wait { b.kit.acks == 2 }
        #expect(rig.told == [HealthChange(metrics: ["sleep"], days: ["2026-10-17"])])
    }

    /// One of this app's says its day; of any other, only that it is gone.
    @Test func whatWasDeleted() async throws {
        let rig = Rig(["at://a": "water"]), b = rig.b, water = B.tracker("water", measuredWater)
        let other = b.water(100, b.at("2026-10-18", 9))
        try await b.sync.save(B.day("2026-10-15", 1000, of: water), of: water, link: B.link("water", .write), editedAt: b.now)
        try await primed(rig, Self.water, with: other)
        b.kit.remove { _ in true }
        b.kit.fire(Self.water)
        try await wait { b.kit.acks == 2 }
        #expect(rig.told == [HealthChange(metrics: ["water"], days: ["2026-10-15"], deleted: [other.uuid.uuidString])])
    }

    // MARK: Nothing missed

    /// The account couldn't be read, or the phone was locked: HealthKit is
    /// answered, and the same changes come again.
    @Test func askedAgain() async throws {
        let rig = Rig(["at://a": "steps"]), b = rig.b
        try await primed(rig, Self.steps, with: lately(rig))
        b.kit.add(b.quantity(.stepCount, 10, .count(), b.at("2026-10-18", 9)))
        rig.isHandled = false
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 2 }
        b.kit.setError(FakeHealthKit.locked)
        b.kit.fire(Self.steps)
        try await wait { b.kit.acks == 3 }
        #expect(rig.told.count == 1)
        b.kit.setError(nil)
        rig.isHandled = true
        rig.observers.resume()
        try await wait { rig.told.count == 2 }
        #expect(rig.told[1] == rig.told[0] && rig.told[0].days == ["2026-10-18"])
        // And then no more.
        rig.observers.resume()
        try await Task.sleep(for: .milliseconds(100))
        #expect(rig.told.count == 2)
    }

    /// A long wait for the account isn't HealthKit's.
    @Test func answeredInTime() async throws {
        let rig = Rig(["at://a": "steps"], patience: .milliseconds(50)), (stream, go) = AsyncStream<Void>.makeStream()
        rig.hold = Task { for await _ in stream {} }
        rig.b.kit.add(lately(rig))
        rig.observers.start()
        rig.b.kit.fire(Self.steps)
        try await wait { rig.b.kit.acks == 1 }
        // Nor is what it says meanwhile.
        rig.b.kit.fire(Self.steps)
        try await wait { rig.b.kit.acks == 2 }
        #expect(rig.told.count == 1)
        #expect(try AnchorStore(rig.anchors).anchor(of: Self.steps) == nil)
        go.finish()
        try await wait { (try? AnchorStore(rig.anchors).anchor(of: Self.steps)) != nil }
        try await wait { rig.told.count == 1 && rig.b.kit.acks == 2 }
    }

    /// An observer ends with its first error, and starts again when the app is
    /// in front.
    @Test func anObserverThatFailed() async throws {
        let rig = Rig(["at://a": "steps"])
        rig.observers.start()
        rig.b.kit.fire(Self.steps, FakeHealthKit.notAsked)
        try await wait { rig.b.kit.acks == 1 }
        #expect(rig.b.kit.watched.isEmpty && rig.told.isEmpty)
        rig.observers.resume()
        #expect(rig.b.kit.watched == [Self.steps.identifier])
    }

    // MARK: Files

    @Test func aFileOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "health-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = HealthDeviceFileStore("health-device.json", in: folder)
        #expect(try file.read() == nil)
        try file.moveAside()
        for text in ["one", "two"] {
            try file.write(Data(text.utf8))
            #expect(try file.read() == Data(text.utf8))
            // Said again after each: the system forgets it with the old file.
            #expect(try file.url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
            try file.moveAside()
            #expect(try file.read() == nil)
        }
        let aside = folder.appending(path: "health-device.unreadable.json")
        #expect(try Data(contentsOf: aside) == Data("two".utf8))
        try file.removeAside()
        try file.removeAside()
        #expect(!FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)))
    }

    @Test func anchorsKept() throws {
        let file = FakeHealthFile(), anchor = HKQueryAnchor(fromValue: 42)
        let anchors = AnchorStore(file)
        #expect(try anchors.anchor(of: Self.steps) == nil)
        try anchors.set(anchor, of: Self.steps)
        try anchors.set(anchor, of: Self.steps)
        #expect(file.writes == 1)
        #expect(try AnchorStore(file).anchor(of: Self.steps) == anchor && AnchorStore(file).anchor(of: Self.water) == nil)
        try anchors.keep(only: [Self.water.identifier])
        #expect(try AnchorStore(file).types().isEmpty)
        // One that can't be read is put aside, and one that is locked is not.
        let broken = FakeHealthFile(Data("no".utf8))
        #expect(try AnchorStore(broken).types().isEmpty)
        #expect(broken.aside == Data("no".utf8))
        // Until nothing here is linked.
        try AnchorStore(broken).forget()
        #expect(broken.aside == nil && broken.data == nil)
        let locked = FakeHealthFile(Data("no".utf8), isLocked: true)
        #expect(throws: CocoaError.self) { try AnchorStore(locked).set(anchor, of: Self.steps) }
        #expect(locked.aside == nil && locked.data != nil)
    }

    /// What was saved for an account whose data was deleted goes, and another's
    /// stays, in the file and in a copy of it that was set aside.
    @Test func rowsOfOneAccountErased() throws {
        nonisolated struct Row: Codable, Equatable, Sendable { var did: String }
        func encoded(_ rows: [String: Row]) throws -> Data { try PropertyListEncoder().encode(rows) }
        func held(_ data: Data?) throws -> [String] { try PropertyListDecoder().decode([String: Row].self, from: try #require(data)).keys.sorted() }
        let both = try encoded(["1": Row(did: "a"), "2": Row(did: "b")]), file = FakeHealthFile(both)
        try file.writeAside(both)
        var table = HealthTable<Row>(file)
        try table.erase(isAlone: false) { $0.did == "a" }
        #expect(try held(file.data) == ["2"] && held(file.aside) == ["2"])
        try table.erase(isAlone: false) { $0.did == "a" }
        #expect(file.writes == 1, "nothing of it is left to write")
        try file.writeAside(encoded(["1": Row(did: "a")]))
        try table.erase(isAlone: false) { $0.did == "a" }
        #expect(file.aside == nil)
        // One that can't be read stays, unless nobody else is here.
        try file.writeAside(Data("no".utf8))
        try table.erase(isAlone: false) { $0.did == "a" }
        #expect(file.aside == Data("no".utf8))
        try table.erase(isAlone: true) { $0.did == "b" }
        #expect(try file.aside == nil && held(file.data).isEmpty)
        // A locked file isn't said to be clear.
        var locked = HealthTable<Row>(FakeHealthFile(both, isLocked: true))
        #expect(throws: CocoaError.self) { try locked.erase(isAlone: false) { $0.did == "a" } }
    }

    // MARK: Permission

    @Test func whatPermissionSays() async {
        let kit = FakeHealthKit(HealthBench().cal), probe = HealthAccessProbe(kit: kit)
        #expect(await probe.requestStatus(read: [], save: [], workouts: []) == .unnecessary)
        #expect(await probe.requestStatus(read: ["someday"], save: ["menstrualFlow"], workouts: []) == .unnecessary)
        #expect(kit.takeAsked().isEmpty)
        #expect(await probe.requestStatus(read: ["bloodPressure"], save: ["water"], workouts: []) == .unnecessary)
        #expect(kit.takeAsked() == ["status 1 2"])
        kit.setRequestStatus(.shouldRequest)
        #expect(await probe.requestStatus(read: ["steps"], save: [], workouts: []) == .shouldRequest)
        kit.setRequestStatus(nil)
        #expect(await probe.requestStatus(read: ["steps"], save: [], workouts: []) == .unknown)

        // Steps and sleep are never saved.
        #expect(probe.saveStatus(["water"]) == .notDetermined && probe.saveStatus(["steps", "sleep"]) == .notApplicable && probe.saveStatus([]) == .notApplicable)
        kit.setShare(.sharingAuthorized, Self.water)
        #expect(probe.saveStatus(["steps", "water"]) == .allowed && probe.saveStatus(["bodyMass", "water"]) == .notDetermined)
        kit.setShare(.sharingDenied, HKQuantityType(.bodyMass))
        #expect(probe.saveStatus(["bodyMass", "water"]) == .denied)
        kit.setAvailable(false)
        #expect(await probe.requestStatus(read: ["steps"], save: [], workouts: []) == .unknown && !probe.isAvailable())
    }

    /// The first whole day that is shared.
    @Test func limitedAccess() async {
        let b = HealthBench(), probe = HealthAccessProbe(kit: b.kit)
        #expect(await probe.limitedFrom(["steps"], cal: b.cal).isEmpty)
        b.kit.setEarliest([Self.steps: b.at("2026-10-01"), Self.water: b.at("2026-10-01", 14), HKQuantityType(.bloodPressureSystolic): b.at("2026-09-01"),
                           HKQuantityType(.bloodPressureDiastolic): b.at("2026-09-05", 8)])
        #expect(await probe.limitedFrom(["steps", "water", "bloodPressure", "sleep"], cal: b.cal)
            == ["steps": "2026-10-01", "water": "2026-10-02", "bloodPressure": "2026-09-06"])
        b.kit.setError(FakeHealthKit.locked)
        #expect(await probe.limitedFrom(["steps"], cal: b.cal).isEmpty)
    }

    /// Apple's sheet: the types of one act, and none where there is nothing.
    @Test func asking() async throws {
        let b = HealthBench()
        try await b.sync.requestAccess(read: ["someday"], save: ["sleep"])
        #expect(b.kit.askedFor == nil)
        try await b.sync.requestAccess(read: ["water"], save: ["water", "menopausalState"])
        let asked = try #require(b.kit.askedFor)
        #expect(asked.share == [Self.water] && asked.read == [Self.water])
        b.kit.setAvailable(false)
        await #expect(throws: HealthSyncError.unavailable) { try await b.sync.requestAccess(read: ["water"], save: []) }
    }

    /// A workout tracker asks for the type of each column it has on, and of no
    /// other; and for routes only while it keeps them (20 §4, C-213).
    @Test func whatAWorkoutTrackerAsksFor() async throws {
        func types(_ sport: String, _ columns: [WorkoutKey], route: Bool = false) -> Set<HKObjectType> {
            HealthTypes.read(["workout"], workouts: [HealthWorkoutReads(sport: sport, columns: columns.map(\.rawValue), route: route)]).subtracting([.workoutType()])
        }
        let distances: [(SportID, HKQuantityTypeIdentifier)] = [
            (.run, .distanceWalkingRunning), (.ride, .distanceCycling), (.swim, .distanceSwimming), (.walk, .distanceWalkingRunning),
            (.hike, .distanceWalkingRunning), (.row, .distanceRowing),
        ]
        #expect(distances.map(\.0) == SportID.allCases)
        for (sport, distance) in distances {
            let id = sport.rawValue
            #expect(types(id, []).isEmpty && types(id, [.moving, .elevation]).isEmpty)
            #expect(types(id, [.distance]) == [HKQuantityType(distance)])
            #expect(types(id, [.calories]) == [HKQuantityType(.activeEnergyBurned)])
            #expect(types(id, [.hr]) == [HKQuantityType(.heartRate)] && types(id, [.hrMax]) == types(id, [.hr]))
            #expect(types(id, [.cadence]) == (sport == .ride ? [HKQuantityType(.cyclingCadence)] : []))
            #expect(types(id, [], route: true) == [HKSeriesType.workoutRoute()])
        }
        // Another app's sport, or a column still to come: the workouts alone.
        #expect(types("kite", [.distance], route: true).isEmpty)
        #expect(HealthTypes.read([], workouts: [HealthWorkoutReads(sport: "run", columns: ["power"], route: false)]) == [.workoutType()])

        let b = HealthBench(), reads = HealthWorkoutReads(sport: "run", columns: ["distance", "hr"], route: true)
        #expect(await HealthAccessProbe(kit: b.kit).requestStatus(read: ["workout"], save: [], workouts: [reads]) == .unnecessary)
        #expect(b.kit.takeAsked() == ["status 0 4"])
        try await b.sync.requestAccess(read: ["workout"], save: ["workout"], workouts: [reads])
        let asked = try #require(b.kit.askedFor)
        #expect(asked.read == [.workoutType(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.heartRate), HKSeriesType.workoutRoute()])
        #expect(asked.share == HealthTypes.share(["workout"]))
    }
}
