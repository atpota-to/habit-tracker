// A refused write and its private parts (docs/ios/port/02-store.md §2.26,
// §3.2, vectors §5.28; C-119, C-120; D-26, D-27;
// `src/state/trackerStore.js#versionsOf` to `#partDecision`). The rule is
// never to lose a private value; a stale part (an old value kept beside the
// entry the host has) or an orphan (a part whose entry never landed) is the
// accepted cost.
//
// A part op carries `versions`, oldest first: what the part was to be beside
// each public write it rode with, tagged with that write's `since`. Tag 0
// rides with nothing that can be refused: a part written alone, or (`host`)
// the part the host had when the op was first queued. When the host refuses a
// write for good, `partDecision` says what is left to send; `WriteLedger`
// knows what became of each write.

import Foundation

/// What this session knows of a public write: it landed (or its tag is 0), it
/// was refused for good, or its answer never came.
public enum TagStatus: String, Sendable { case known, unsure, refused }

/// One element of a part op's `versions`.
public struct PartVersion: Codable, Sendable, Hashable {
    /// The `since` of the entry or folder op it was queued with; 0 for the
    /// host's part and for a part op that rode alone.
    public var tag: Int
    public var type: OutboxOp.Kind
    /// A put's part.
    public var record: JSONObject?
    /// true only on the version built from the writer's start (`hostVersion`):
    /// the host has it already, so it is never sent.
    public var host: Bool?

    public init(tag: Int, type: OutboxOp.Kind, record: JSONObject? = nil, host: Bool? = nil) {
        self.tag = tag
        self.type = type
        self.record = record
        self.host = host
    }

    /// The version as the web stores it: `record` only with a put, `host`
    /// only when true.
    public var json: JSONObject {
        var o: JSONObject = ["tag": .int(tag), "type": .string(type.rawValue)]
        if type == .put { o["record"] = record.map(JSONValue.object) }
        if host == true { o["host"] = true }
        return o
    }

    /// A missing `tag` is 0. nil when it is neither a put nor a delete.
    public init?(json o: JSONObject) {
        guard let type = o["type"]?.stringValue.flatMap(OutboxOp.Kind.init(rawValue:)) else { return nil }
        self.init(tag: o["tag"]?.intValue ?? 0, type: type, record: o["record"]?.objectValue,
                  host: jsTruthy(o["host"]) ? true : nil)
    }

    public init(from decoder: any Decoder) throws {
        guard let version = PartVersion(json: try JSONObject(from: decoder)) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath,
                                                                    debugDescription: "Not a part version"))
        }
        self = version
    }

    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}

/// What to send of a part after a refusal.
public enum PartTarget: Sendable, Hashable {
    case put(JSONObject), delete
}

/// What becomes of a live part op after the write it rode with was refused.
public enum RefusedPartOutcome: Sendable, Hashable {
    /// Nothing is left to send: delete the live op. The host's part stays.
    case dropLive
    /// The live op stands as it is.
    case leave
    /// A new op in its place, under a new id, its one version tagged 0.
    case replace(OutboxOp)
}

/// What the host's part is when a part write is queued, as its writer knows
/// it. The writer that gives none leaves it out (a nil `PartStart?`), which
/// the web tells from "none there" as `undefined` from `null`.
public enum PartStart: Sendable, Hashable {
    case hostHas(JSONObject), hostHasNone
}

public enum PartVersions {
    /// The version an op of `type` and `record` is, beside the write tagged `tag`.
    public static func versionOf(tag: Int, type: OutboxOp.Kind, record: JSONObject?, host: Bool = false) -> PartVersion {
        PartVersion(tag: tag, type: type, record: type == .put ? record : nil, host: host ? true : nil)
    }

    /// The version the writer's start makes: the host's part, or its absence.
    public static func hostVersion(_ start: PartStart) -> PartVersion {
        switch start {
        case .hostHas(let record): versionOf(tag: 0, type: .put, record: record, host: true)
        case .hostHasNone: versionOf(tag: 0, type: .delete, record: nil, host: true)
        }
    }

    /// A part op's versions. One queued before versions existed reads as one,
    /// tagged with its `since`, else its `ts`.
    public static func versionsOf(_ op: OutboxOp) -> [PartVersion] {
        if let versions = op.versions, !versions.isEmpty { return versions }
        return [versionOf(tag: op.since ?? op.ts, type: op.type, record: op.record)]
    }

    /// Without the versions a refusal can never need: those of a refused
    /// write, those before the newest one known, and an older one of a write
    /// that has a newer one (an edit replaced before that write was sent).
    public static func pruneVersions(_ versions: [PartVersion], status: (Int) -> TagStatus) -> [PartVersion] {
        var list = versions.filter { status($0.tag) != .refused }
        if let known = list.lastIndex(where: { status($0.tag) == .known }) { list.removeFirst(known) }
        var seen: Set<Int> = []
        var kept: [PartVersion] = []
        for version in list.reversed() {
            if version.tag != 0, !seen.insert(version.tag).inserted { continue }
            kept.append(version)
        }
        return kept.reversed()
    }

    /// Two part records as one that loses neither's values: the newer's, with
    /// the older's columns (an area's members) it doesn't name after its own,
    /// and the older's route unless the newer says one (a null included).
    public static func mergePart(collection: String, older: JSONObject?, newer: JSONObject?) -> JSONObject? {
        guard let older else { return newer }
        guard let newer else { return older }
        var out = older.merging(newer) { _, new in new }
        if JSText.utf8Equal(collection, TrackerCollection.folderPart.nsid) {
            let members = newer["members"]?.arrayValue ?? []
            let named = Set(members)
            out["members"] = .array(members + (older["members"]?.arrayValue ?? []).filter { !named.contains($0) })
            return out
        }
        let fields = newer["fields"]?.arrayValue ?? []
        let named = Set(fields.map { $0.objectValue?["key"] })
        let rest = (older["fields"]?.arrayValue ?? []).filter { !named.contains($0.objectValue?["key"]) }
        out["fields"] = .array(fields + rest)
        return out
    }

    /// What the refusal of the write stamped `since` leaves of a part op's
    /// versions: nil when nothing is to be sent (the host's part stays as it
    /// is), else what to send.
    ///
    /// The versions tagged at or after `since` rode with refused writes and
    /// go. Of the rest, the newest known one is what the host's part should be
    /// beside the host's entry; a put after it rode with a write whose answer
    /// never came, so its values are laid over (`mergePart`) and a delete
    /// skipped, and every value is kept whether that write landed or not.
    public static func partDecision(_ versions: [PartVersion], since: Int, status: (Int) -> TagStatus,
                                    collection: String = TrackerCollection.entryPart.nsid) -> PartTarget? {
        let left = versions.filter { $0.tag < since && status($0.tag) != .refused }
        let k = left.lastIndex { status($0.tag) == .known }
        let known = k.map { left[$0] }
        var record = known?.type == .put ? known?.record : nil
        var merged = false
        for version in left[(k.map { $0 + 1 } ?? 0)...] {
            guard version.type == .put, let next = version.record else { continue }
            record = mergePart(collection: collection, older: record, newer: next)
            merged = true
        }
        guard merged else {
            guard let known, known.host != true else { return nil }
            return known.type == .delete ? .delete : known.record.map(PartTarget.put)
        }
        if let known, known.host == true, known.type == .put, sameRecord(record, known.record) { return nil }
        return record.map(PartTarget.put)
    }

    /// The same part, compared by value: a record's key order is not kept
    /// (C-120), so where the web would send an equal record again, this
    /// sends nothing.
    public static func sameRecord(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        a == b
    }
}
