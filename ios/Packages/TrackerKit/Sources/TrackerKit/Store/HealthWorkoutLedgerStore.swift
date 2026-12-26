// The workout ledger as this device keeps it (docs/ios/port/20-healthkit.md
// §7.6): `HealthWorkoutLedger`, written through to its file (`HealthFile`).

import Foundation
import Observation

extension HealthWorkoutLedger: HealthFileState {
    init() { self.init(trackers: [:]) }
}

@MainActor @Observable public final class HealthWorkoutLedgerStore {
    @ObservationIgnored private let held: HealthFile<HealthWorkoutLedger>

    public var state: HealthWorkoutLedger { held.state }

    /// Reads the file now. No file keeps everything in memory.
    public init(file: (any HealthDeviceFile)?, log: LogSink) {
        held = HealthFile("health workout ledger", file: file, log: log)
    }

    /// The file couldn't be read yet, so what it says was copied, or was
    /// already there, isn't known: nothing is copied until it is.
    var isHeld: Bool { held.isHeld }

    /// A tracker's; empty when it has none.
    public func entry(_ trackerURI: String) -> HealthWorkoutLedger.Entry {
        state.trackers[trackerURI] ?? HealthWorkoutLedger.Entry()
    }

    /// Rows this device copied into a tracker.
    func copied(_ rkeys: [String], into trackerURI: String) {
        guard !rkeys.isEmpty else { return }
        held.change { $0.trackers[trackerURI, default: .init()].add(copied: rkeys) }
    }

    /// Rows that aren't in the tracker after all, or are to go because copying
    /// stops: this device's, not the person's doing, so the workouts show here
    /// again and may be copied again.
    func uncopied(_ rkeys: Set<String>, from trackerURI: String) {
        guard entry(trackerURI).copied.contains(where: rkeys.contains) else { return }
        held.change { $0.trackers[trackerURI]?.copied.removeAll(where: rkeys.contains) }
    }

    /// Workouts that were already in a row of the tracker.
    func pair(_ sameAs: [String: String], in trackerURI: String) {
        guard sameAs.contains(where: { entry(trackerURI).sameAs[$0.key] != $0.value }) else { return }
        held.change { $0.trackers[trackerURI, default: .init()].sameAs.merge(sameAs) { _, new in new } }
    }

    /// Forgets a tracker that is unlinked, deleted, or no longer read here.
    public func remove(_ trackerURI: String) {
        held.change { $0.trackers[trackerURI] = nil }
    }

    /// Forgets an account's trackers: it signed out here, or was forgotten.
    public func removeAll(did: String) {
        held.forget { $0.removeAll(did: did) }
    }

    /// The same for one whose data was deleted; whether it went. `isAlone`: no
    /// other account is on this device (`HealthFile.erase`).
    func eraseAll(did: String, isAlone: Bool) -> Bool {
        held.erase(isAlone: isAlone) { $0.removeAll(did: did) }
    }

    /// On foreground: `HealthDeviceStore.reload`.
    public func reload() { held.reload() }
}
