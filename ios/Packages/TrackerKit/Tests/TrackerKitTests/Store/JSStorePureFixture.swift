import Foundation
import Testing
import TrackerKit

/// Reads the `js-store-pure-*.json` fixtures: the store's pure load and leak
/// logic run as the web runs it (trackerStore.js bundled, its private names
/// exported), written by `ios/Tools/trackerkit-data/store-pure.mjs`
/// (Fixtures/README.md). Not a suite; `LeakRuleTests`, `LocalOverlayTests`,
/// `ClockResolutionTests` and `AutoEntryDiffTests` run every row.
enum JSStorePureFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-pure.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_PURE_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static let me = "did:plc:me"
    static let london = JSCoreFixture.london

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    static func nsid(_ name: String) -> String {
        "\(trackerNS).\(name)"
    }

    /// A record as the store holds one, read as the snapshot reads a row:
    /// its collection from `substrate`, its value's `$type`, its URI, or
    /// else `collection`.
    static func record(_ json: JSONObject, collection: String) throws -> RepoRecord {
        try RepoRecord(persisted: json, defaultCollection: collection, did: me)
    }

    static func records(_ json: JSONValue?, collection: String) throws -> [RepoRecord] {
        try (json?.arrayValue ?? []).map { try record(#require($0.objectValue), collection: collection) }
    }

    static func entriesByTracker(_ json: JSONValue?) throws -> [String: [RepoRecord]] {
        var out: [String: [RepoRecord]] = [:]
        for (uri, list) in json?.objectValue ?? [:] { out[uri] = try records(list, collection: nsid("entry")) }
        return out
    }

    /// The overlay's slices, a key left out being an empty list or no
    /// singleton.
    static func slices(_ json: JSONObject) throws -> LocalOverlay.Slices {
        var out = LocalOverlay.Slices(trackers: try records(json["trackers"], collection: nsid("number")),
                                      entriesByTracker: try entriesByTracker(json["entriesByTracker"]))
        for slice in ListSlice.allCases {
            out[list: slice] = try records(json[slice.rawValue], collection: slice.collection.nsid)
        }
        for slice in SingletonSlice.allCases {
            if let row = json[slice.rawValue]?.objectValue { out[singleton: slice] = try record(row, collection: slice.collection.nsid) }
        }
        return out
    }

    static func spaceSlices(_ json: JSONObject) throws -> SpaceMerge.Slices {
        SpaceMerge.Slices(trackers: try records(json["trackers"], collection: nsid("number")),
                          entriesByTracker: try entriesByTracker(json["entriesByTracker"]),
                          folders: try records(json["folders"], collection: nsid("folder")),
                          challenges: try records(json["challenges"], collection: nsid("challenge")),
                          participations: try records(json["participations"], collection: nsid("challengeParticipant")))
    }

    static func bundle(_ json: JSONObject) throws -> SpaceBundle {
        let slices = try spaceSlices(json)
        return SpaceBundle(space: try #require(json["space"]?.stringValue), trackers: slices.trackers,
                           entriesByTracker: slices.entriesByTracker, folders: slices.folders, challenges: slices.challenges,
                           participations: slices.participations,
                           failed: (json["failed"]?.arrayValue ?? []).compactMap(\.stringValue))
    }

    // MARK: js-store-pure-leak

    struct Leak: Decodable {
        var canReference: [CanReference]
        var namesSpace: [NamesSpace]
        var inferSpace: [InferSpace]
        var spaceOf: [SpaceOf]

        struct CanReference: Decodable {
            var dest: String?
            var uri: String?
            var result: Bool
        }

        struct NamesSpace: Decodable {
            var value: JSONValue
            var result: Bool
        }

        struct InferSpace: Decodable {
            var collection: String
            var record: JSONObject?
            var result: String?
        }

        struct SpaceOf: Decodable {
            var record: JSONObject
            var result: String?
        }
    }

    // MARK: js-store-pure-overlay

    struct Overlay: Decodable {
        var did: String
        var cases: [Case]

        struct Case: Decodable {
            var name: String
            var slices: JSONObject
            var local: [Write]
            var result: JSONObject
        }

        struct Write: Decodable {
            var op: JSONObject
            var queued: Bool
        }
    }

    // MARK: js-store-pure-clock

    struct Clock: Decodable {
        var cases: [Case]

        /// A clock as the JS holds it. A clock read from a timer record
        /// with no `startedAt` has none (`undefined`, which JSON leaves
        /// out); `ClockResolution.clockFrom` makes that `""`.
        struct JSClock: Decodable {
            var trackerUri: String
            var startedAt: String?
            var category: String?
            var note: String?

            var clock: RunningClock {
                RunningClock(trackerUri: trackerUri, startedAt: startedAt ?? "", category: category, note: note)
            }
        }

        struct Case: Decodable {
            var name: String
            var current: RunningClock?
            /// `"failed"`, `"absent"`, or the timer record's value.
            var read: JSONValue
            var local: Local?
            var epochMoved: Bool?
            var result: Result
        }

        /// A timer write as the exporter's `timerWrite` makes it.
        struct Local: Decodable {
            var type: String
            var tracker: String?
            var startedAt: String?
            var ts: Int
            var queued: Bool

            var write: LoadJournal.LocalWrite {
                let collection = JSStorePureFixture.nsid("timer")
                let id = "timer-\(ts)"
                if type == "put" {
                    var record: JSONObject = ["$type": .string(collection)]
                    if let tracker { record["tracker"] = .string(tracker) }
                    record["startedAt"] = startedAt.map(JSONValue.string) ?? .null
                    record["createdAt"] = startedAt.map(JSONValue.string) ?? .null
                    return LoadJournal.LocalWrite(op: .put(did: me, collection: collection, rkey: "self", record: record, ts: ts, id: id), queued: queued)
                }
                return LoadJournal.LocalWrite(op: .delete(did: me, collection: collection, rkey: "self", ts: ts, id: id), queued: queued)
            }
        }

        struct Result: Decodable {
            var running: JSClock?
            var handoff: Handoff?
            var dropSingleton: Bool?
        }

        struct Handoff: Decodable {
            var running: JSClock
            var endedAt: String
        }
    }

    // MARK: js-store-pure-spaces

    struct Spaces: Decodable {
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var held: JSONObject
            var steps: [Step]
        }

        struct Step: Decodable {
            var space: SpaceInput
            var base: JSONObject
            var bundles: [JSONObject]
            var `throws`: [String]?
            var result: JSONObject
            var reads: [JSONValue]
            var streak: [JSONValue]
        }

        struct SpaceInput: Decodable {
            var state: State
            var uris: [String]
        }

        struct State: Decodable {
            var status: String
            var supported: Bool?
            var reason: String?
        }
    }

    // MARK: js-store-pure-connection

    struct Connection: Decodable {
        var rows: [Row]

        struct Row: Decodable {
            var name: String
            var tracker: JSONObject
            var existing: [JSONObject]
            var records: [JSONValue]
            var history: Bool
            var capped: Bool
            var derived: [JSONValue]
            var result: Result
            var ops: [Op]
        }

        struct Result: Decodable {
            var ok: Bool
            var capped: Bool?
            var changed: Int?
        }

        struct Op: Decodable, Equatable, CustomStringConvertible {
            var type: String
            var rkey: String
            var space: String?
            var record: JSONObject?

            var description: String {
                "\(type) \(rkey) \(space ?? "-") \(record.map { "\($0)" } ?? "")"
            }
        }
    }
}
