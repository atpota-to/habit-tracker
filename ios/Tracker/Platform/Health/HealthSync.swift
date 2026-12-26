// The engine behind the store's Apple Health seam (docs/ios/port/
// 20-healthkit.md §5 to §7; 25-health-opt-in.md §9.5; 00-conventions.md
// §3.17): `HealthSource` over HealthKit. What it reads is in
// `HealthReads.swift`, what it saves in `HealthWrites.swift`, a workout
// tracker's in `HealthSync+Workouts.swift`.
//
// IT DECIDES NOTHING ABOUT CONSENT. The store asks `HealthGate` before each
// question and again when the answer is back, so nothing here is reached for a
// tracker that isn't linked on this device. A save is the exception: working
// one out waits on Apple Health, so whether it may go is asked once more, in
// `maySave`, with nothing after it but the save.
//
// NOTHING READ IS KEPT OR LOGGED: each call asks HealthKit again.

import Foundation
import HealthKit
import TrackerKit

actor HealthSync: HealthSource {
    let kit: any HealthKitStore
    /// `TrackerStore.maySaveToHealth`, by tracker URI.
    let maySave: @Sendable (String) async -> Bool
    let now: @Sendable () -> Date
    /// Where the phone is, for what is saved; a question brings its own.
    let calendar: @Sendable () -> JSCalendar
    private var saved: HealthTable<SavedSample>
    /// The versions given out, some of saves still under way.
    private var versions: [String: Int] = [:]

    /// - Parameter saved: the file of what was saved last, by its identifier.
    init(kit: any HealthKitStore, saved: any HealthDeviceFile, now: @escaping @Sendable () -> Date,
         calendar: @escaping @Sendable () -> JSCalendar, maySave: @escaping @Sendable (String) async -> Bool) {
        self.kit = kit
        self.saved = HealthTable(saved)
        self.now = now
        self.calendar = calendar
        self.maySave = maySave
    }

    // MARK: What was saved last

    /// Whether an entry is the one saved last is told from this, never from
    /// Apple Health: a sample the person deleted there must stay deleted.
    struct SavedSample: Codable, Sendable, Hashable {
        /// SHA-256 of what was saved, which can't be read back out of it.
        var hash: Data
        var version: Int
        var tracker: String
    }

    static func hash(_ parts: [String]) -> Data {
        Data(SHA256.hash(Array(parts.joined(separator: "\u{0}").utf8)))
    }

    func wasSaved(_ syncID: String, _ hash: Data) throws -> Bool {
        try saved.rows()[syncID]?.hash == hash
    }

    /// The version of a save made now: the time, and always past the last one,
    /// or Apple Health would keep the older sample.
    func version(_ syncID: String, _ editedAt: Date) throws -> Int {
        let last = max(versions[syncID] ?? 0, try saved.rows()[syncID]?.version ?? 0)
        let version = max(HealthSyncID.version(editedAt), last + 1)
        versions[syncID] = version
        return version
    }

    func noteSaved(_ syncID: String, _ hash: Data, version: Int, tracker: String) throws {
        // A later save of the same sample got here first.
        guard try saved.rows()[syncID].map({ $0.version < version }) ?? true else { return }
        try saved.change { $0[syncID] = SavedSample(hash: hash, version: version, tracker: tracker) }
    }

    /// Its sample was taken out: the same entry logged again is saved again.
    func forgetSaved(_ syncID: String) throws {
        guard try saved.rows()[syncID] != nil else { return }
        try saved.change { $0[syncID] = nil }
    }

    func savedIDs(of tracker: String) throws -> [String] {
        try saved.rows().filter { $0.value.tracker == tracker }.map(\.key)
    }

    func forgetSaved(of tracker: String) throws {
        guard try saved.rows().values.contains(where: { $0.tracker == tracker }) else { return }
        try saved.change { $0 = $0.filter { $0.value.tracker != tracker } }
    }

    /// Whether anything of an account's was saved to Apple Health from here.
    func hasSaved(ofAccount did: String) throws -> Bool {
        try saved.rows().values.contains { HealthDeviceState.isOwn($0.tracker, did) }
    }

    /// Everything saved for an account whose data was deleted: a tracker in a
    /// group's space is its author's. What is in Apple Health stays there.
    /// `isAlone`: no other account is on this device.
    func forgetSaved(ofAccount did: String, isAlone: Bool) throws {
        if Mutant.on("saved") { return }; try saved.erase(isAlone: isAlone) { HealthDeviceState.isOwn($0.tracker, did) }
    }

    /// No tracker of anyone on this device uses Apple Health any more.
    func forgetAllSaved() throws {
        try saved.forget()
        versions = [:]
    }

    // MARK: Asking first

    /// Shows Apple's sheet for these types, if it has anything to ask. That it
    /// returns says nothing of what was allowed. For the screens where a person
    /// turns something on (25 §4.6), and for nothing else.
    func requestAccess(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads] = []) async throws {
        guard kit.isAvailable else { throw HealthSyncError.unavailable }
        let read = HealthTypes.read(read, workouts: workouts), share = HealthTypes.share(save)
        guard !(read.isEmpty && share.isEmpty) else { return }
        try await kit.requestAuthorization(share: share, read: read)
    }

    /// The type of a link whose figures go into this tracker as it is now: its
    /// unit or its input may have been changed since it was linked.
    func metric(_ link: HealthLink, of tracker: TrackerRef) throws -> HealthMetric {
        guard kit.isAvailable else { throw HealthSyncError.unavailable }
        guard let metric = link.metric.flatMap(HealthMetric.init(rawValue:)),
              HealthMapping.all.contains(where: { $0.metric == metric && $0.fits(tracker) }) else { throw HealthSyncError.doesNotFit }
        return metric
    }
}
