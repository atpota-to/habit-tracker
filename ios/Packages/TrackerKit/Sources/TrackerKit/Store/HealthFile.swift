// A small file this device keeps about Apple Health, as state that is written
// through (docs/ios/port/25-health-opt-in.md §9.2; 20-healthkit.md §7.6): what
// `HealthDeviceStore` and `HealthWorkoutLedgerStore` share.
//
// IT NEVER WRITES OVER WHAT IT COULDN'T READ. A file that exists but can't be
// read (before the first unlock after a restart) leaves the state in memory
// alone: changes are kept to be made again on the real state, and nothing is
// written until `reload()` reads it. Bytes that aren't the file, or another
// version of it, are moved aside before the first write.

import Foundation
import Observation

/// One file's bytes, by the app's file store.
public protocol HealthDeviceFile: Sendable {
    /// nil when there is no file; throws for one that exists but can't be read.
    func read() throws -> Data?
    /// Atomic.
    func write(_ data: Data) throws
    /// Keeps the file, under another name, out of the next write's way.
    func moveAside() throws
    /// Deletes the one kept so, if there is one.
    func removeAside() throws
    /// The one kept so; nil when there is none.
    func readAside() throws -> Data?
    /// Atomic, over it.
    func writeAside(_ data: Data) throws
}

/// What such a file holds.
protocol HealthFileState: Hashable, Sendable {
    init()
    /// The file's bytes as state; empty for nil, for what isn't the file and
    /// for another version. `whole`: that is all the bytes held.
    static func read(_ data: Data?) -> (state: Self, whole: Bool)
    func encoded() -> Data
}

@MainActor @Observable final class HealthFile<State: HealthFileState> {
    private(set) var state = State()

    /// What the log calls it.
    @ObservationIgnored private let name: String
    @ObservationIgnored private let file: (any HealthDeviceFile)?
    @ObservationIgnored private let log: LogSink
    /// The file couldn't be read: nothing is written, and `missed` waits for it.
    @ObservationIgnored private(set) var isHeld = false
    @ObservationIgnored private var missed: [(inout State) -> Void] = []
    /// `state` has something the file doesn't.
    @ObservationIgnored private var isUnsaved = false
    /// What was read had something this build had to leave out.
    @ObservationIgnored private var keepsOldFile = false

    /// Reads the file now. No file keeps everything in memory.
    init(_ name: String, file: (any HealthDeviceFile)?, log: LogSink) {
        self.name = name
        self.file = file
        self.log = log
        load()
    }

    /// Changes the state and writes it. False when it isn't on disk; the change
    /// still holds here, and is written once it can be. `make` may run again,
    /// on what the file turns out to hold.
    @discardableResult
    func change(_ make: @escaping (inout State) -> Void) -> Bool {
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

    /// The same, all or nothing: false leaves the state as it was.
    func changeOnDisk(_ make: (inout State) -> Void) -> Bool {
        guard !isHeld else { return false }
        var next = state
        make(&next)
        guard next != state || isUnsaved else { return true }
        guard save(next) else { return false }
        state = next
        return true
    }

    /// `change` for an account that leaves this device. Bytes that weren't
    /// understood may be about it, so they go too, set aside or not.
    func forget(_ make: @escaping (inout State) -> Void) {
        change(make)
        guard let file, !isHeld else { return }
        if keepsOldFile {
            keepsOldFile = false
            save(state)
        }
        do {
            try file.removeAside()
        } catch {
            log(.warning, "\(name): the one set aside is still there")
        }
    }

    /// `forget` for an account whose data was deleted
    /// (docs/design/account-deletion.md §8.2). A copy set aside may be the only
    /// one there is of another account's: with others on this device it is read
    /// once more, and only this account's part goes, or it stays as it is.
    ///
    /// - Returns: whether the account's part is gone from the disk.
    func erase(isAlone: Bool, _ make: @escaping (inout State) -> Void) -> Bool {
        if isAlone || Mutant.on("aside") {
            forget(make)
        } else {
            change(make)
            if keepsOldFile, !isHeld { save(state) }
        }
        guard let file else { return true }
        guard !isHeld, !isUnsaved else { return false }
        do {
            guard let aside = try file.readAside() else { return true }
            guard !isAlone, !Mutant.on("alone") else { return !Mutant.on("alone") ? false : true }
            let read = State.read(aside)
            var next = read.state
            make(&next)
            guard read.whole, next != read.state else { return true }
            if next == State() { try file.removeAside() } else { try file.writeAside(next.encoded()) }
            return true
        } catch {
            log(.warning, "\(name): the one set aside wasn't gone through")
            return false
        }
    }

    /// Reads a file that couldn't be read, with the changes made since on top,
    /// or writes what the last write failed to.
    func reload() {
        if isHeld { load() }
        if isUnsaved { save(state) }
    }

    private func load() {
        guard let file else { return }
        let data: Data?
        do {
            data = try file.read()
        } catch {
            isHeld = true
            log(.warning, "\(name): can’t be read yet")
            return
        }
        let read = State.read(data)
        keepsOldFile = !read.whole
        if keepsOldFile { log(.warning, "\(name): some of it is unreadable") }
        var next = read.state
        for make in missed { make(&next) }
        isUnsaved = next != read.state
        isHeld = false
        missed = []
        if next != state { state = next }
    }

    @discardableResult
    private func save(_ state: State) -> Bool {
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
            log(.warning, "\(name): not written")
        }
        return !isUnsaved
    }
}
