// What this device keeps about Apple Health (docs/ios/port/25-health-opt-in.md
// §9.2, §9.4): each linked tracker's `HealthDeviceEntry`, in one file for
// every account on the device.
//
// IT NEVER WRITES OVER WHAT IT COULDN'T READ. A file that exists but can't be
// read (before the first unlock after a restart) leaves the store in memory
// alone: changes are kept to be made again on the real state, and nothing is
// written until `reload()` reads it. Bytes that aren't the file, or another
// version of it, are moved aside before the first write. Until then every
// missing receipt only holds copying.
//
// A CONSENT IS ON DISK BEFORE IT COUNTS. What turns something on goes through
// `updateOnDisk`, which changes nothing when it can't be written: the person
// hears it wasn't saved, so no gate may read it now, nor a later write bring
// it back. Everything else goes through `update`, which is kept in memory and
// written when it can be.

import Foundation
import Observation

/// `health-device.json`, by the app's file store.
public protocol HealthDeviceFile: Sendable {
    /// nil when there is no file; throws for one that exists but can't be read.
    func read() throws -> Data?
    /// Atomic.
    func write(_ data: Data) throws
    /// Keeps the file, under another name, out of the next write's way.
    func moveAside() throws
}

@MainActor @Observable public final class HealthDeviceStore {
    public private(set) var state = HealthDeviceState()

    @ObservationIgnored private let file: (any HealthDeviceFile)?
    @ObservationIgnored private let log: LogSink
    /// The file couldn't be read: nothing is written, and `missed` waits for it.
    @ObservationIgnored private var isHeld = false
    @ObservationIgnored private var missed: [(inout HealthDeviceState) -> Void] = []
    /// `state` has something the file doesn't.
    @ObservationIgnored private var isUnsaved = false
    /// What was read had something this build had to leave out.
    @ObservationIgnored private var keepsOldFile = false

    /// Reads the file now: the observers start from it at launch. No file
    /// keeps everything in memory.
    public init(file: (any HealthDeviceFile)?, log: LogSink) {
        self.file = file
        self.log = log
        load()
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
        change { mutate(&$0.trackers[trackerURI, default: HealthDeviceEntry()]) }
    }

    /// The same for what turns something on, all or nothing (25 §9.5 step 7):
    /// false leaves this device as it was.
    public func updateOnDisk(_ trackerURI: String, _ mutate: (inout HealthDeviceEntry) -> Void) -> Bool {
        guard !isHeld else { return false }
        var next = state
        mutate(&next.trackers[trackerURI, default: HealthDeviceEntry()])
        guard next != state || isUnsaved else { return true }
        guard save(next) else { return false }
        state = next
        return true
    }

    /// Forgets a tracker that is unlinked or deleted.
    public func remove(_ trackerURI: String) {
        change { $0.trackers[trackerURI] = nil }
    }

    /// Forgets an account's trackers: it signed out here, or was forgotten.
    public func removeAll(did: String) {
        change { $0.removeAll(did: did) }
    }

    /// On foreground: reads a file that couldn't be read, with the changes
    /// made since on top, or writes what the last write failed to.
    public func reload() {
        if isHeld { load() }
        if isUnsaved { save(state) }
    }

    @discardableResult
    private func change(_ make: @escaping (inout HealthDeviceState) -> Void) -> Bool {
        var next = state
        make(&next)
        if isHeld {
            missed.append(make)
            if next != state { state = next }
            return false
        }
        guard next != state || isUnsaved else { return true }
        state = next
        return save(next)
    }

    private func load() {
        guard let file else { return }
        let data: Data?
        do {
            data = try file.read()
        } catch {
            isHeld = true
            log(.warning, "health device file: can’t be read yet")
            return
        }
        let read = HealthDeviceState.read(data)
        keepsOldFile = !read.whole
        if keepsOldFile { log(.warning, "health device file: read \(read.state.trackers.count) entries, the rest unreadable") }
        var next = read.state
        for make in missed { make(&next) }
        isUnsaved = next != read.state
        isHeld = false
        missed = []
        if next != state { state = next }
    }

    @discardableResult
    private func save(_ state: HealthDeviceState) -> Bool {
        guard let file else { return true }
        do {
            if keepsOldFile {
                try file.moveAside()
                keepsOldFile = false
            }
            try file.write(state.encoded())
            isUnsaved = false
        } catch {
            isUnsaved = true
            log(.warning, "health device file: not written")
        }
        return !isUnsaved
    }
}
