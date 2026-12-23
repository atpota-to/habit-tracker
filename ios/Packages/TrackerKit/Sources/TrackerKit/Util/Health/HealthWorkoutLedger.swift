// Which workouts this device has copied into a tracker, and which of Apple
// Health's it took for a row that was already there (docs/ios/port/
// 20-healthkit.md §7.6; 25-health-opt-in.md §9.1). In
// `Application Support/health-workouts.json`, on this device alone, for every
// account on it: rkeys, never a workout's id in Apple Health nor a figure.
//
// It is what lets a copy the person deleted stay deleted, and what *Delete
// them* takes out, so a row another device copied stays. Read leniently: an
// entry that can't be read is one with nothing in it, and a workout already
// copied is then held by the tracker anyway.

import Foundation

public struct HealthWorkoutLedger: Sendable, Hashable, Codable {
    public static let currentVersion = 1

    public struct Entry: Sendable, Hashable, Codable {
        /// The rkeys this device queued as copies, sorted.
        public var copied: [String]
        /// A workout's rkey → the rkey of the row it was already in.
        public var sameAs: [String: String]

        public init(copied: [String] = [], sameAs: [String: String] = [:]) {
            self.copied = copied
            self.sameAs = sameAs
        }

        /// Adds rkeys, keeping them sorted and each once.
        mutating func add(copied rkeys: [String]) {
            copied = Set(copied).union(rkeys).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        }

        var isEmpty: Bool { copied.isEmpty && sameAs.isEmpty }
    }

    public var version: Int
    /// Keyed by the tracker's AT-URI.
    public var trackers: [String: Entry]

    public init(version: Int = HealthWorkoutLedger.currentVersion, trackers: [String: Entry] = [:]) {
        self.version = version
        self.trackers = trackers
    }

    /// Reads the file's bytes; empty for nil, for what isn't the file and for
    /// another version of it.
    public static func decode(_ data: Data?) -> HealthWorkoutLedger { read(data).state }

    /// The same, and whether that is all the file held.
    static func read(_ data: Data?) -> (state: HealthWorkoutLedger, whole: Bool) {
        guard let data else { return (HealthWorkoutLedger(), true) }
        guard let object = (try? TrackerJSON.decode(data))?.objectValue,
              object["version"]?.intValue == currentVersion else { return (HealthWorkoutLedger(), false) }
        let ledger = HealthWorkoutLedger(trackers: (object["trackers"]?.objectValue ?? [:]).compactMapValues(Entry.init(json:)))
        return (ledger, ledger.json == .object(object))
    }

    /// The file's bytes: compact JSON with sorted keys, so the same ledger is
    /// always the same bytes.
    public func encoded() -> Data {
        // `TrackerJSON.encode` fails on nothing a `JSONValue` can hold.
        (try? TrackerJSON.encode(json)) ?? Data()
    }

    /// Forgets an account's trackers, when it signs out here or is forgotten.
    public mutating func removeAll(did: String) {
        trackers = trackers.filter { !HealthDeviceState.isOwn($0.key, did) }
    }
}

// MARK: - The file's JSON

extension HealthWorkoutLedger {
    var json: JSONValue {
        ["version": .int(version), "trackers": .object(trackers.mapValues(\.json))]
    }

    public init(from decoder: any Decoder) throws {
        let object = try JSONObject(from: decoder)
        self.init(version: object["version"]?.intValue ?? Self.currentVersion,
                  trackers: (object["trackers"]?.objectValue ?? [:]).compactMapValues(Entry.init(json:)))
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}

extension HealthWorkoutLedger.Entry {
    var json: JSONValue {
        ["copied": .array(copied.map(JSONValue.string)), "sameAs": .object(sameAs.mapValues(JSONValue.string))]
    }

    init?(json: JSONValue) {
        guard let o = json.objectValue else { return nil }
        self.init(sameAs: (o["sameAs"]?.objectValue ?? [:]).compactMapValues(\.stringValue))
        add(copied: o.strings("copied"))
    }

    public init(from decoder: any Decoder) throws {
        guard let entry = Self(json: try JSONValue(from: decoder)) else { throw DecodingError.notHealthObject(decoder) }
        self = entry
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}
