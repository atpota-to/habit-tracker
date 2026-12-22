// A preview launch with no app around it: the bundled fixtures read from the
// repo (`ios/Tracker/Resources/Preview/`, the app's own files, which the test
// bundle doesn't carry), and the hashes `ios/Tools/preview-fixtures.mjs`
// writes of what the web's build says. A helper, not a suite.
//
//     let world = try PreviewRig.world("evening:3", social: true)

import Foundation
import Synchronization
#if canImport(CryptoKit)
import CryptoKit
#endif
import Testing
@testable import TrackerKit

enum PreviewRig {
    static let london = TimeZone(identifier: "Europe/London")!

    /// Whether the app's own files are here: not in a copy of the package alone.
    static var isInRepo: Bool { folder() != nil }

    static func folder(_ filePath: String = #filePath) -> URL? {
        LexiconSet.ancestors(of: filePath).map { $0.appendingPathComponent("ios/Tracker/Resources/Preview", isDirectory: true) }
            .first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("fixture-default.json").path) }
    }

    /// One of the app's files, as `PreviewWorld` is handed it.
    static func file(_ name: String) throws -> Data {
        try Data(contentsOf: try #require(folder()).appendingPathComponent(name))
    }

    /// The same, read once for every test.
    static func json(_ name: String) throws -> JSONObject {
        if let known = held.withLock({ $0[name] }) { return known }
        let read = try #require(TrackerJSON.decode(file(name)).objectValue)
        held.withLock { $0[name] = read }
        return read
    }

    private static let held = Mutex<[String: JSONObject]>([:])

    static func world(_ arguments: PreviewArguments, timeZone: TimeZone = london) throws -> PreviewWorld {
        try PreviewWorld(arguments, timeZone: timeZone, json: json)
    }

    // MARK: Hashes

    /// JSON with every object's keys sorted (`preview-fixtures.mjs#canonical`).
    static func canonical(_ value: JSONValue) -> String {
        var out = ""
        write(value, into: &out)
        return out
    }

    /// What `OrderedJSON(value).stringify()` writes, for the many thousand
    /// rows of a run: every key here is plain ASCII, and so are most values.
    private static func write(_ value: JSONValue, into out: inout String) {
        switch value {
        case .string(let text) where !text.utf8.contains { $0 < 0x20 || $0 == 0x22 || $0 == 0x5C }:
            out += "\"\(text)\""
        case .array(let items):
            out += "["
            for (i, item) in items.enumerated() {
                if i > 0 { out += "," }
                write(item, into: &out)
            }
            out += "]"
        case .object(let held):
            out += "{"
            for (i, key) in held.keys.sorted().enumerated() {
                out += "\(i > 0 ? "," : "")\"\(key)\":"
                if let item = held[key] { write(item, into: &out) }
            }
            out += "}"
        default:
            out += OrderedJSON(value).stringify()
        }
    }

    /// The first 16 digits of a SHA-256.
    static func sha(_ text: String) -> String {
        #if canImport(CryptoKit)
        let hash = Array(CryptoKit.SHA256.hash(data: Data(text.utf8)))
        #else
        let hash = SHA256.hash(Array(text.utf8))
        #endif
        return hash.prefix(8).map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    /// Rows as `[how many, the hash of their hashes]`, whatever order they came in.
    static func digest(_ lines: [String]) -> JSONValue {
        [.int(lines.count), .string(sha(lines.map { sha(masked($0)) }.sorted().joined(separator: "\n")))]
    }

    /// Every key's last two characters left out: an imported workout's are
    /// its source's hash, which no move can follow.
    static func masked(_ text: String) -> String {
        let bytes = Array(text.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            out.append(bytes[i])
            defer { i += 1 }
            guard bytes[i] == UInt8(ascii: "/"), i + 14 <= bytes.count else { continue }
            let key = bytes[(i + 1) ..< (i + 14)]
            guard key.allSatisfy({ (0x32 ... 0x37).contains($0) || (0x61 ... 0x7A).contains($0) }) else { continue }
            guard i + 14 == bytes.count || "\"/ \n".utf8.contains(bytes[i + 14]) else { continue }
            out += key.dropLast(2)
            i += 13
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Every slice, as `preview-worlds-<zone>.json` has it. The likes are
    /// `-social`'s, in `own` there.
    static func digests(_ slices: RecordSlices, running: RunningClock?) -> JSONObject {
        var held: JSONObject = [:]
        held["trackers"] = digest(slices.trackers.map(line))
        held["entriesByTracker"] = digest(slices.entriesByTracker.values.flatMap { $0.map(line) })
        for slice in ListSlice.allCases where slice != .likes { held[slice.rawValue] = digest(slices[slice].map(line)) }
        for slice in SingletonSlice.allCases { held[slice.rawValue] = digest([slices[slice]].compactMap(\.self).map(line)) }
        if let running {
            let said: JSONValue = ["trackerUri": .string(running.trackerUri), "startedAt": .string(running.startedAt),
                                   "category": running.category.map(JSONValue.string) ?? .null,
                                   "note": running.note.map(JSONValue.string) ?? .null]
            held["runningTimer"] = [1, .string(sha(masked(canonical(said))))]
        }
        return held
    }

    static func line(_ record: RepoRecord) -> String {
        "\(record.uri) \(canonical(.object(record.value)))\(record.part == nil ? "" : " joined")"
    }
}
