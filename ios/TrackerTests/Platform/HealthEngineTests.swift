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

    init() throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "measured", "-now", "2026-10-18T20:20"]))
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

    /// HealthKit started the app: the account is waited for, and what changed
    /// is read then.
    @Test func startedByAChange() async throws {
        let change = HealthChange(metrics: ["bodyMass"], days: ["2026-10-18"])
        #expect(await BackgroundTasks.healthChanged(change, container))
        #expect(store.loadedAt != nil && kit.watched.isEmpty)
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
