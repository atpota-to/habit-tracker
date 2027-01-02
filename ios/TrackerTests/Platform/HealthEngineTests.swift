// Apple Health's parts in the app, over a sample account and samples in memory
// (docs/ios/port/20-healthkit.md §7.2, §11; 25-health-opt-in.md §9.5, §9.7;
// 00-conventions.md C-41, C-47, C-216): from a sample to a tracker's figure
// and its record, and from what is logged to a sample.

import Foundation
import HealthKit
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct HealthEngineTests {
    typealias B = HealthBench
    private let kit: FakeHealthKit
    private let container: AppContainer
    private let engine: HealthEngine
    private let folder = FileManager.default.temporaryDirectory.appending(path: "health-\(UUID().uuidString)", directoryHint: .isDirectory)

    init() throws { try self.init("measured") }

    private init(_ fixture: String) throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", fixture, "-now", "2026-10-18T20:20"]))
        let world = try PreviewFixture.world(arguments, timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
        kit = FakeHealthKit(world.clock.cal)
        engine = HealthEngine(kit: kit, folder: folder, word: .iPhone, clock: world.clock, log: .silent)
        container = .preview(world, health: engine)
        // As the app's launch does.
        engine.observers.start()
    }

    private var store: TrackerStore { container.store }

    /// At most ten seconds: the machine is shared.
    private func wait(_ location: SourceLocation = #_sourceLocation, _ isDone: () -> Bool) async throws {
        for _ in 0 ..< 1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(), sourceLocation: location)
    }

    /// A write the app was stopped in the middle of leaves figures under a name
    /// nothing reads, in the phone's backup: the next launch takes it away, and
    /// nothing else of these.
    @Test func aWriteCutShortGoes() throws {
        let manager = FileManager.default, folder = manager.temporaryDirectory.appending(path: "health-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? manager.removeItem(at: folder) }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let kept = ["another.sqlite-wal", "health-device.unreadable.json", "health-hashes.plist"]
        for name in kept + ["health-hashes.plist.sb-a4e00fc1-WfKGEv", "health-overlay.json.sb-a4e00fc1-BUNYke"] {
            try Data("72 bpm".utf8).write(to: folder.appending(path: name))
        }
        _ = HealthEngine(kit: kit, folder: folder, word: .iPhone, clock: SystemStoreClock(), log: .silent)
        #expect(try manager.contentsOfDirectory(atPath: folder.path()).sorted() == kept)
    }

    /// The sample account's Weight, linked here.
    private func link(_ direction: (read: Bool, save: Bool), copying from: String? = nil) async throws -> RepoRecord {
        await container.start()
        try await wait { store.loadedAt != nil }
        let weight = try #require(store.trackers.first { $0.tracker.name == "Weight" })
        // What is logged by hand stands: these days are Apple Health's to say.
        for day in ["2026-10-16", "2026-10-17", "2026-10-18"] { store.clearDay(weight, date: day) }
        kit.setShare(.sharingAuthorized, HKQuantityType(.bodyMass))
        let consent = from.map {
            CopyConsent(metric: "bodyMass", confirmedAt: "2026-10-18T19:00:00.000Z", wordsVersion: HealthWords.consentVersion, from: $0, copyPast: false,
                        repo: .publicRepo, origin: .settings)
        }
        let choice = HealthChoice(preset: "weight", read: direction.read, save: direction.save, destination: from == nil ? .device : .tracker, copyPast: false)
        #expect(store.applyHealth(HealthApply(choice: choice, linkIn: .record, consent: consent), to: weight.uri))
        return weight
    }

    private func add(_ kilos: Double, _ day: String, _ hour: Int) throws {
        let at = try #require(kit.cal.parseLocal(day: day, hour: hour))
        kit.add(HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kilos), start: at, end: at))
    }

    /// "18 = 714000", an automatic one marked.
    private func days(_ entries: [String: [RepoRecord]], _ tracker: RepoRecord) -> Set<String> {
        Set((entries[tracker.uri] ?? []).compactMap { entry in
            guard let day = entry.value["date"]?.stringValue, day > "2026-10-15", let value = entry.entry.value else { return nil }
            return "\(day.suffix(2)) = \(value)" + (jsTruthy(entry.value["auto"]) ? " auto" : "")
        })
    }

    /// Without an agreement to copy, a figure stays on this device.
    @Test func shownHereAndNowhereElse() async throws {
        try add(71.4, "2026-10-17", 7)
        let weight = try await link((true, false)), stored = days(store.entriesByTracker, weight)
        try await wait { days(store.effectiveEntriesByTracker, weight).contains("17 = 714000 auto") }
        #expect(days(store.entriesByTracker, weight) == stored)
        // One more, and HealthKit says so.
        try await wait { kit.watched == [HKQuantityType(.bodyMass).identifier] }
        kit.fire(HKQuantityType(.bodyMass))
        try await wait { kit.acks == 1 }
        try add(71.2, "2026-10-18", 7)
        kit.fire(HKQuantityType(.bodyMass))
        try await wait { kit.acks == 2 }
        #expect(days(store.effectiveEntriesByTracker, weight).contains("18 = 712000 auto") && days(store.entriesByTracker, weight) == stored)
    }

    /// With one, in the tracker too, from the day agreed on, and no longer
    /// once it is taken back.
    @Test func copiedWhileAgreed() async throws {
        for day in ["2026-10-16", "2026-10-17"] { try add(71.4, day, 7) }
        let weight = try await link((true, false), copying: "2026-10-17")
        try await wait { days(store.entriesByTracker, weight).contains("17 = 714000 auto") }
        #expect(!days(store.entriesByTracker, weight).contains("16 = 714000 auto"))
        #expect(store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: weight.uri))
        try add(71.2, "2026-10-18", 7)
        await store.reconcileRecentDays()
        #expect(!days(store.effectiveEntriesByTracker, weight).contains("18 = 712000 auto"))
        try await wait { kit.watched.isEmpty && kit.delivery.isEmpty }
    }

    /// What is typed is saved while it may be.
    @Test func savedWhileAllowed() async throws {
        let weight = try await link((false, true))
        #expect(store.maySaveToHealth(weight.uri))
        #expect(store.logNumber(weight, value: 714_000, date: "2026-10-17").ok)
        try await wait { kit.ours.contains { kit.cal.dayKey($0.startDate) == "2026-10-17" } }
        let sample = try #require(kit.ours.first { kit.cal.dayKey($0.startDate) == "2026-10-17" } as? HKQuantitySample)
        #expect(abs(sample.quantity.doubleValue(for: .gramUnit(with: .kilo)) - 71.4) < 1e-9)
        #expect(sample.trackerURI == weight.uri)
        // Turned off in Settings, then by the person here.
        kit.setShare(.sharingDenied, HKQuantityType(.bodyMass))
        #expect(!store.maySaveToHealth(weight.uri))
        kit.setShare(.sharingAuthorized, HKQuantityType(.bodyMass))
        #expect(store.applyHealth(HealthApply(choice: nil, linkIn: .record, removeSaved: true), to: weight.uri))
        #expect(!store.maySaveToHealth(weight.uri))
        try await wait { kit.ours.isEmpty }
    }

    // MARK: A workout tracker

    /// From a run on the Watch to a row here and a copy in the tracker: its
    /// figures and the line of its route with the ends off, and nothing of the
    /// track it came from.
    @Test func aRunWithItsRoute() async throws {
        let test = try HealthEngineTests("workouts"), kit = test.kit, store = test.store
        await test.container.start()
        try await wait { store.loadedAt != nil }
        let running = try #require(store.trackers.first { $0.tracker.name == "Running" })
        // Linked on another device, on the 15th.
        let link: JSONObject = ["metric": "workout", "direction": "read", "linkedAt": "2026-10-15T08:00:00.000Z"]
        store.updateTracker(running, ["routes": .set(["visibility": "public"]), "health": .set(.object(link))])
        let run = try test.run("2026-10-18", at: 9), before = try test.run("2026-10-16", at: 9)
        kit.add(before, run)
        for one in [before, run] { kit.setTrack(Self.track, of: one.uuid) }
        #expect(try test.linkRuns(running, from: "2026-10-18"))
        let line = try #require(WorkoutRoute.storedRoute(Self.track, visibility: .public))
        func rows(_ entries: [EntryRef]?, _ day: String) -> [EntryRef] {
            (entries ?? []).filter { $0.value["startedAt"]?.stringValue == "\(day)T08:00:00.000Z" }
        }
        try await wait { rows(store.entriesByTracker[running.uri], "2026-10-18").count == 1 }

        let copy = try #require(rows(store.entriesByTracker[running.uri], "2026-10-18").first)
        #expect(copy.rkey == WorkoutRoute.importRkey("healthkit:\(run.uuid.uuidString)", startedAt: "2026-10-18T08:00:00.000Z", cal: kit.cal))
        #expect(copy.value["route"] == .object(line.raw) && copy.value["visibility"] == "unlisted" && copy.value["auto"] == true)
        #expect(copy.value["endedAt"] == "2026-10-18T08:30:00.500Z" && copy.value["value"] == nil)
        #expect(copy.value["fields"] == [["key": "moving", "value": 1801], ["key": "elevation", "value": 62_500]])
        // The one before the day agreed on is shown, and nowhere else.
        #expect(rows(store.entriesByTracker[running.uri], "2026-10-16").isEmpty)
        let shown = try #require(rows(store.effectiveEntriesByTracker[running.uri], "2026-10-16").first)
        #expect(shown.value["route"] == .object(line.raw))

        // Its routes are watched now, and one that was deleted is gone here.
        try await wait { kit.watched == [HKWorkoutType.workoutType().identifier, HKSeriesType.workoutRoute().identifier] }
        kit.setTrack([], of: before.uuid)
        let gone = HealthChange(metrics: ["workout"], days: [], deleted: ["A"], isOfRoutes: true)
        #expect(await BackgroundTasks.healthChanged(gone, test.container))
        #expect(rows(store.effectiveEntriesByTracker[running.uri], "2026-10-16").first.map { $0.value["route"] == nil } == true)
        #expect(rows(store.entriesByTracker[running.uri], "2026-10-18").first?.value["route"] == .object(line.raw))

        // Not one point of the track is on this device or on its way out.
        try await wait { FileManager.default.fileExists(atPath: test.folder.appending(path: "health-overlay.json").path) }
        for file in try FileManager.default.contentsOfDirectory(at: test.folder, includingPropertiesForKeys: nil) {
            let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            #expect(!text.contains("51.5") && !text.contains("\"lat\""), "\(file.lastPathComponent)")
        }
        // What was copied is remembered by its key alone, and stays here.
        let ledger = test.folder.appending(path: "health-workouts.json")
        let text = String(decoding: try Data(contentsOf: ledger), as: UTF8.self)
        #expect(text.contains(copy.rkey) && !text.contains(run.uuid.uuidString) && !text.contains("polyline"))
        #expect(try ledger.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        // Turned off: they are no longer read, or watched.
        store.updateTracker(try #require(store.trackers.first { $0.uri == running.uri }), ["routes": .remove])
        try await wait { kit.watched == [HKWorkoutType.workoutType().identifier] }
    }

    /// Three kilometres north, a point every five seconds.
    private static let track = (0 ... 300).map { GeoPoint(lat: 51.5 + Double($0) * 0.00009, lon: -0.1, t: 1_792_310_400_000 + Double($0) * 5000) }

    /// Half an hour and half a second, and 62.5 m up.
    private func run(_ day: String, at hour: Int) throws -> HKWorkout {
        let start = try #require(kit.cal.parseLocal(day: day, hour: hour))
        return Workouts.of(.running, DateInterval(start: start, duration: 1800.5),
                           [HKMetadataKeyElevationAscended: HKQuantity(unit: .meter(), doubleValue: 62.5)])
    }

    private func linkRuns(_ running: RepoRecord, from day: String) throws -> Bool {
        let tracker = try #require(store.trackers.first { $0.uri == running.uri })
        let consent = CopyConsent(metric: "workout", sport: "run", confirmedAt: "2026-10-18T19:00:00.000Z", wordsVersion: HealthWords.consentVersion,
                                  from: day, copyPast: false, repo: .publicRepo, origin: .settings, scope: HealthCopyScope.of(tracker: tracker))
        let choice = HealthChoice(preset: "workout-run", read: true, save: false, destination: .tracker, copyPast: false)
        return store.applyHealth(HealthApply(choice: choice, linkIn: .record, consent: consent), to: running.uri)
    }

    /// HealthKit started the app. Nothing of the account was saved here, so it
    /// is read; a change that nothing here is linked to doesn't wait for that
    /// (20 §5.4, `HealthWakeTests`).
    @Test func startedByAChange() async throws {
        let change = HealthChange(metrics: ["bodyMass"], days: ["2026-10-18"])
        #expect(await BackgroundTasks.healthChanged(change, container))
        #expect(store.did != nil && kit.watched.isEmpty)
        try await wait { store.loadedAt != nil }
    }

    /// Behind the lock screen HealthKit may say what changed and not what a day
    /// comes to: that is to be said again, and then it is read.
    @Test func lockedWhenItChanged() async throws {
        let weight = try await link((true, false))
        try add(71.4, "2026-10-17", 8)
        kit.setError(FakeHealthKit.locked)
        let change = HealthChange(metrics: ["bodyMass"], days: ["2026-10-17"])
        #expect(await !BackgroundTasks.healthChanged(change, container))
        kit.setError(nil)
        #expect(await BackgroundTasks.healthChanged(change, container))
        #expect(days(store.effectiveEntriesByTracker, weight).contains("17 = 714000 auto"))
    }

    /// Signing out ends it all, and leaves nothing of the account's here.
    @Test func signedOut() async throws {
        _ = try await link((true, true))
        try await wait { !kit.watched.isEmpty }
        _ = await container.auth.logout()
        try await wait { kit.watched.isEmpty }
        #expect(store.healthDevice.state.trackers.isEmpty && store.healthOverlay.entriesByTracker.isEmpty)
        #expect(await BackgroundTasks.healthChanged(HealthChange(metrics: ["bodyMass"], days: nil), container))
    }

    /// A sample account has none.
    @Test func notInAPreview() throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        #expect(AppContainer.preview(try PreviewFixture.world(arguments)).health == nil)
    }
}
