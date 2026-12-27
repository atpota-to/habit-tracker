// The small files this device keeps about Apple Health, on disk
// (docs/ios/port/25-health-opt-in.md §9.2, §9.7; 20-healthkit.md §5.4, §8.4).
//
// THEY STAY HERE. A figure or a type name from Apple Health may not go to
// iCloud (App Review 5.1.3(ii)), so each is left out of the backup, which the
// system forgets whenever a file is replaced and is said again after every
// write.
//
// They can be read while the phone is locked, from the first time it is
// unlocked after a restart: Apple Health wakes the app behind the lock screen.

import Foundation
import TrackerKit

nonisolated struct HealthDeviceFileStore: HealthDeviceFile {
    let url: URL

    /// In Application Support, by the file's name.
    init(_ name: String, in folder: URL = .applicationSupportDirectory) {
        url = folder.appending(path: name, directoryHint: .notDirectory)
    }

    func read() throws -> Data? { try Self.read(url) }
    func readAside() throws -> Data? { try Self.read(aside) }
    func write(_ data: Data) throws { try Self.write(data, to: url) }
    func writeAside(_ data: Data) throws { try Self.write(data, to: aside) }

    private static func read(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    private static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var kept = url, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try kept.setResourceValues(values)
    }

    /// `health-device.json` becomes `health-device.unreadable.json`, over an
    /// earlier one.
    func moveAside() throws {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try? FileManager.default.removeItem(at: aside)
        try FileManager.default.moveItem(at: url, to: aside)
    }

    func removeAside() throws {
        do {
            try FileManager.default.removeItem(at: aside)
        } catch CocoaError.fileNoSuchFile {}
    }

    private var aside: URL {
        url.deletingPathExtension().appendingPathExtension("unreadable").appendingPathExtension(url.pathExtension)
    }

    /// A write makes the new file beside the old and then takes its place. The
    /// app stopped between the two leaves it for good, figures and all, named
    /// as nothing here reads or forgets, and in the backup: only a whole write
    /// is left out of it. For each launch, before anything here is written.
    static func clearHalfWritten(in folder: URL) {
        let manager = FileManager.default
        for url in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where url.lastPathComponent.hasPrefix("health-") && !["json", "plist"].contains(url.pathExtension) {
            try? manager.removeItem(at: url)
        }
    }
}

/// A property list by key, read the first time it is asked for and written
/// through. Both throw while the file is there and can't be read, so what it
/// holds is never written over unread.
nonisolated struct HealthTable<Row: Codable & Sendable>: Sendable {
    private let file: any HealthDeviceFile
    private var held: [String: Row]?

    init(_ file: any HealthDeviceFile) { self.file = file }

    mutating func rows() throws -> [String: Row] {
        if let held { return held }
        guard let data = try file.read() else {
            held = [:]
            return [:]
        }
        let rows = try? PropertyListDecoder().decode([String: Row].self, from: data)
        if rows == nil { try file.moveAside() }
        held = rows ?? [:]
        return rows ?? [:]
    }

    /// Nobody here uses Apple Health any more: every row goes, and so does a
    /// file of them that couldn't be read. Throws while this one can't be.
    mutating func forget() throws {
        if try !rows().isEmpty { try change { $0 = [:] } }
        try file.removeAside()
    }

    /// Drops the rows `isGone` says, of an account whose data was deleted
    /// (docs/design/account-deletion.md §8.2). A file set aside goes too when
    /// no other account is on this device. Otherwise it may be the only copy of
    /// another's: read once more, it loses those rows, or stays as it is.
    mutating func erase(isAlone: Bool, _ isGone: (Row) -> Bool) throws {
        if try rows().values.contains(where: isGone) { try change { $0 = $0.filter { !isGone($0.value) } } }
        guard !isAlone else { return try file.removeAside() }
        guard let data = try file.readAside(), let aside = try? PropertyListDecoder().decode([String: Row].self, from: data) else { return }
        let left = aside.filter { !isGone($0.value) }
        guard left.count < aside.count else { return }
        if left.isEmpty { try file.removeAside() } else { try file.writeAside(Self.encoded(left)) }
    }

    private static func encoded(_ rows: [String: Row]) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(rows)
    }

    /// Nothing changes when it can't be written.
    mutating func change(_ make: (inout [String: Row]) -> Void) throws {
        var rows = try rows()
        make(&rows)
        try file.write(Self.encoded(rows))
        held = rows
    }
}
