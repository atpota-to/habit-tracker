// What this device keeps about Apple Health (docs/ios/port/25-health-opt-in.md
// §9.2, §9.4): each linked tracker's `HealthDeviceEntry`, in one file for
// every account on the device (`HealthFile`). Until a file that can't be read
// is, every missing receipt only holds copying.
//
// A CONSENT IS ON DISK BEFORE IT COUNTS. What turns something on goes through
// `updateOnDisk`, which changes nothing when it can't be written: the person
// hears it wasn't saved, so no gate may read it now, nor a later write bring
// it back. Everything else goes through `update`, which is kept in memory and
// written when it can be.

import Foundation
import Observation

extension HealthDeviceState: HealthFileState {
    init() { self.init(trackers: [:]) }
}

@MainActor @Observable public final class HealthDeviceStore {
    @ObservationIgnored private let held: HealthFile<HealthDeviceState>

    public var state: HealthDeviceState { held.state }

    /// The file is there and can't be read yet (the phone hasn't been unlocked
    /// since it was turned on), so an empty `state` proves nothing.
    public var isHeld: Bool { held.isHeld }

    /// Reads the file now: the observers start from it at launch. No file
    /// keeps everything in memory.
    public init(file: (any HealthDeviceFile)?, log: LogSink) {
        held = HealthFile("health device file", file: file, log: log)
    }

    public func entry(_ trackerURI: String) -> HealthDeviceEntry? {
        state.trackers[trackerURI]
    }

    /// Changes a tracker's entry, making one when it has none, and writes it.
    /// False when it isn't on disk: the file couldn't be read yet, or the
    /// write failed. The change still holds here, and is written once it can
    /// be, so a consent doesn't come this way (`updateOnDisk`).
    ///
    /// `mutate` may run again, on what the file turns out to hold.
    @discardableResult
    public func update(_ trackerURI: String, _ mutate: @escaping (inout HealthDeviceEntry) -> Void) -> Bool {
        held.change { mutate(&$0.trackers[trackerURI, default: HealthDeviceEntry()]) }
    }

    /// The same for what turns something on, all or nothing (25 §9.5 step 7):
    /// false leaves this device as it was.
    public func updateOnDisk(_ trackerURI: String, _ mutate: (inout HealthDeviceEntry) -> Void) -> Bool {
        held.changeOnDisk { mutate(&$0.trackers[trackerURI, default: HealthDeviceEntry()]) }
    }

    /// Forgets a tracker that is unlinked or deleted.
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

    /// On foreground: reads a file that couldn't be read, with the changes
    /// made since on top, or writes what the last write failed to.
    public func reload() { held.reload() }
}
