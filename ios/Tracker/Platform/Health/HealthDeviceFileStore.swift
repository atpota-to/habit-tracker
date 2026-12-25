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

    func read() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    func write(_ data: Data) throws {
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

    /// Nothing changes when it can't be written.
    mutating func change(_ make: (inout [String: Row]) -> Void) throws {
        var rows = try rows()
        make(&rows)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try file.write(encoder.encode(rows))
        held = rows
    }
}
