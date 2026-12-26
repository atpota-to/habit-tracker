// What a person agreed to about Apple Health on this device, and the file
// that keeps it (docs/ios/port/25-health-opt-in.md §9.2, §9.4).
//
// ON THIS DEVICE. `health-device.json` holds, for each tracker's AT-URI:
// whether this device syncs it, a sensitive type's link (never in a record),
// the date a limited history starts, and the receipt of what was shown and
// agreed. Nothing here is ever sent. One file for every account on the
// device, since the observers start before any account is known; the URI says
// whose a tracker is.
//
// READING IS LENIENT, AND ONLY EVER HOLDS. A missing, damaged or
// other-version file reads as empty, a damaged receipt as none and a copy
// consent with any part missing or unknown as no consent, so a bad file can
// stop copying but never start it. `HealthDeviceStore` moves such a file
// aside before its first write, so nothing is lost by reading it.

import Foundation

/// Where a tracker's Apple Health figures go: this device alone, or copied
/// into the tracker.
public enum HealthWhere: String, Sendable, Hashable, Codable { case device, tracker }

/// The repo a tracker is in, fixed when it's made, so also where a copy goes.
public enum HealthRepo: String, Sendable, Hashable, Codable {
    case publicRepo, personalSpace, groupSpace

    /// A space of a type this build doesn't know reads as a group's: more
    /// than its owner may read it.
    public init(tracker: TrackerRef) {
        guard let space = tracker.spaceURI else { self = .publicRepo; return }
        let type = SpaceURI.parse(space).flatMap { SpaceType(nsid: $0.type) }
        self = type == .personal ? .personalSpace : .groupSpace
    }

    public var isSpace: Bool { self != .publicRepo }
}

/// Where a copy consent was given.
public enum ConsentOrigin: String, Sendable, Hashable, Codable {
    case newTracker, settings, takeOver, challengeJoin, firstRun, scope
}

/// What the link sheet is set to.
public struct HealthChoice: Sendable, Hashable, Codable {
    /// A `HealthPresets` id.
    public var preset: String
    public var read: Bool
    public var save: Bool
    public var destination: HealthWhere
    /// Also copy the days already here.
    public var copyPast: Bool

    public init(preset: String, read: Bool, save: Bool, destination: HealthWhere, copyPast: Bool) {
        self.preset = preset
        self.read = read
        self.save = save
        self.destination = destination
        self.copyPast = copyPast
    }

    /// The choice a stored link stands for, less what its preset can't do: a
    /// record may say to save what is only read, or to copy a sensitive type.
    public init(link: HealthLink, preset: String) {
        let direction = link.direction, known = HealthPresets.preset(preset)
        self.init(preset: preset, read: direction == .read || direction == .both,
                  save: (direction == .write || direction == .both) && known?.canSave == true,
                  destination: link.publish == true && known?.isSensitive == false ? .tracker : .device, copyPast: false)
    }

    /// nil: Apple Health isn't used at all.
    public var direction: HealthLinkDirection? {
        switch (read, save) {
        case (true, true): .both
        case (true, false): .read
        case (false, true): .write
        case (false, false): nil
        }
    }

    /// Does it copy figures into the tracker?
    public var copies: Bool { read && destination == .tracker }

    /// The same, less what has no effect: a destination with nothing read,
    /// and past days with nothing copied.
    var settled: HealthChoice {
        var c = self
        if !c.read { c.destination = .device }
        if !c.copies { c.copyPast = false }
        return c
    }
}

/// Agreement, on this device, to copy one tracker's figures of one type.
public struct CopyConsent: Sendable, Hashable, Codable {
    /// The type agreed to, a `HealthMetric` id. A link changed to another one,
    /// here or on another device, has no consent until the person is asked again.
    public var metric: String
    /// For a workout tracker, the sport agreed to (`HealthTrackerFacts.sport`);
    /// nil for the rest. A tracker changed to another one, on the web or
    /// another device, has no consent either: its rides aren't its runs.
    public var sport: String?
    public var confirmedAt: String
    public var wordsVersion: Int
    /// The consent day (a local day key): days from it on are copied as they come.
    public var from: String
    /// Earlier days too, as `backfill` entries.
    public var copyPast: Bool
    /// With `copyPast`, the first of those days.
    public var pastFrom: String?
    /// The repo it was given for.
    public var repo: HealthRepo
    public var origin: ConsentOrigin
    /// For a workout tracker, what goes where, as the confirmation said it
    /// (§2.6); nil for the rest.
    public var scope: HealthCopyScope?
    /// When this device finished copying those earlier days, which it does
    /// once; nil until then, and in the file only once it is said.
    public var pastCopiedAt: String?
    /// The past workouts it is for, by rkey (26 §2.1); nil: none by name.
    public var picked: Set<String>?
    /// Days and sessions: down to which day their past has been copied, so
    /// that none from it on is ever copied again; nil: none yet.
    public var pastDone: String?
    /// Those of them whose copy was deleted by hand while others were still to
    /// be made, by rkey: none is made again, whatever `pastDone` says.
    public var pastDeleted: Set<String>?

    public init(metric: String, sport: String? = nil, confirmedAt: String, wordsVersion: Int, from: String, copyPast: Bool,
                pastFrom: String? = nil, repo: HealthRepo, origin: ConsentOrigin, scope: HealthCopyScope? = nil,
                pastCopiedAt: String? = nil, picked: Set<String>? = nil, pastDone: String? = nil,
                pastDeleted: Set<String>? = nil) {
        self.metric = metric
        self.sport = sport
        self.confirmedAt = confirmedAt
        self.wordsVersion = wordsVersion
        self.from = from
        self.copyPast = copyPast
        self.pastFrom = pastFrom
        self.repo = repo
        self.origin = origin
        self.scope = scope
        self.pastCopiedAt = pastCopiedAt
        self.picked = picked
        self.pastDone = pastDone
        self.pastDeleted = pastDeleted
    }
}

/// What this device showed about one tracker, and when.
public struct HealthReceipt: Sendable, Hashable, Codable {
    /// When the person went on from the explainer to Apple's sheet.
    public var explainedAt: String?
    public var wordsVersion: Int
    /// The metric ids asked for, in the order they were chosen.
    public var requestedRead: [String]
    public var requestedSave: [String]
    /// When Apple's sheet was answered. What was answered to a read is never
    /// known.
    public var requestedAt: String?
    /// The copy consent, if one was given.
    public var copy: CopyConsent?

    public init(explainedAt: String? = nil, wordsVersion: Int, requestedRead: [String] = [],
                requestedSave: [String] = [], requestedAt: String? = nil, copy: CopyConsent? = nil) {
        self.explainedAt = explainedAt
        self.wordsVersion = wordsVersion
        self.requestedRead = requestedRead
        self.requestedSave = requestedSave
        self.requestedAt = requestedAt
        self.copy = copy
    }
}

/// One tracker on this device.
public struct HealthDeviceEntry: Sendable, Hashable, Codable {
    /// This device reads and saves for it.
    public var syncHere: Bool
    /// The effective link's metric, mirrored here so the observers can start
    /// at launch from this file alone.
    public var metric: String?
    /// A sensitive type's link, kept off the record; read through `link`.
    public var localLink: JSONObject?
    /// The first whole local day Apple Health shares, when it's limited.
    public var limitedFrom: String?
    /// Its link saves, and Apple Health took what is logged here when last
    /// asked. Only for what the screens offer: what is saved asks again.
    public var savesHere: Bool
    public var receipt: HealthReceipt?
    /// How far back days and sessions fill in (26 §2.1); nil: as it was before
    /// that was asked, the year up to the day it was linked.
    public var history: HealthHistory?
    /// The past workouts brought in here, by rkey; nil: none.
    public var picked: Set<String>?

    public init(syncHere: Bool = false, metric: String? = nil, localLink: JSONObject? = nil,
                limitedFrom: String? = nil, savesHere: Bool = false, receipt: HealthReceipt? = nil,
                history: HealthHistory? = nil, picked: Set<String>? = nil) {
        self.syncHere = syncHere
        self.metric = metric
        self.localLink = localLink
        self.limitedFrom = limitedFrom
        self.savesHere = savesHere
        self.receipt = receipt
        self.history = history
        self.picked = picked
    }

    public var link: HealthLink? { localLink.map(HealthLink.init(raw:)) }
}

/// The device file: every tracker with something to keep here.
public struct HealthDeviceState: Sendable, Hashable, Codable {
    public static let currentVersion = 1

    public var version: Int
    /// Keyed by the tracker's AT-URI.
    public var trackers: [String: HealthDeviceEntry]

    public init(version: Int = HealthDeviceState.currentVersion, trackers: [String: HealthDeviceEntry] = [:]) {
        self.version = version
        self.trackers = trackers
    }

    /// Reads the file's bytes; empty for nil, for what isn't the file and for
    /// another version of it.
    public static func decode(_ data: Data?) -> HealthDeviceState {
        read(data).state
    }

    /// The same, and whether that is all the file held: false when any of it,
    /// down to one consent, had to be left out, and then `HealthDeviceStore`
    /// keeps a copy of the file.
    static func read(_ data: Data?) -> (state: HealthDeviceState, whole: Bool) {
        guard let data else { return (HealthDeviceState(), true) }
        guard let object = (try? TrackerJSON.decode(data))?.objectValue,
              object["version"]?.intValue == currentVersion else { return (HealthDeviceState(), false) }
        let stored = object["trackers"]?.objectValue
        var state = HealthDeviceState()
        for (uri, value) in stored ?? [:] {
            if let entry = HealthDeviceEntry(json: value) { state.trackers[uri] = entry }
        }
        return (state, stored != nil && holds(state.json, all: .object(object)))
    }

    /// Is everything `stored` says in `kept`? A key left out says null.
    private static func holds(_ kept: JSONValue, all stored: JSONValue) -> Bool {
        if stored == kept || stored == .null { return true }
        guard let kept = kept.objectValue, let stored = stored.objectValue else { return false }
        return stored.allSatisfy { holds(kept[$0.key] ?? .null, all: $0.value) }
    }

    /// The file's bytes: compact JSON, every key written (null where there is
    /// nothing; `savesHere`, and what the past is kept by, only when there is
    /// any) and sorted, so the same state is always the same bytes.
    public func encoded() -> Data {
        // `TrackerJSON.encode` fails on nothing a `JSONValue` can hold.
        (try? TrackerJSON.encode(json)) ?? Data()
    }

    /// The metrics this device's observers register for: every synced
    /// tracker's, of every account here. Needs no store and no record.
    public func linkedMetrics() -> Set<String> {
        Set(trackers.values.filter(\.syncHere).compactMap(\.metric))
    }

    /// Does this device read or save anything for this account's trackers?
    /// (§7's sign-out line.)
    public func hasLinks(did: String) -> Bool {
        trackers.contains { uri, entry in
            (entry.syncHere || entry.localLink != nil) && Self.isOwn(uri, did)
        }
    }

    /// Forgets an account's trackers, when it signs out here or is forgotten.
    public mutating func removeAll(did: String) {
        trackers = trackers.filter { !Self.isOwn($0.key, did) }
    }

    /// Is the record this account's? A tracker in a group's space is in its
    /// author's name, not the space owner's.
    public static func isOwn(_ uri: String, _ did: String) -> Bool {
        Units.didOfUri(uri).map { JSText.utf8Equal($0, did) } ?? false
    }
}

// MARK: - The file's JSON

extension HealthDeviceState {
    var json: JSONValue {
        ["version": .int(version), "trackers": .object(trackers.mapValues(\.json))]
    }

    public init(from decoder: any Decoder) throws {
        let object = try JSONObject(from: decoder)
        self.init(version: object["version"]?.intValue ?? Self.currentVersion,
                  trackers: (object["trackers"]?.objectValue ?? [:]).compactMapValues(HealthDeviceEntry.init(json:)))
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}

extension HealthDeviceEntry {
    var json: JSONValue {
        var out: JSONObject = [
            "syncHere": .bool(syncHere), "metric": .init(text: metric), "localLink": localLink.map(JSONValue.object) ?? .null,
            "limitedFrom": .init(text: limitedFrom), "receipt": receipt?.json ?? .null,
        ]
        if savesHere { out["savesHere"] = .bool(true) }
        if let history { out["history"] = .string(history.text) }
        if let picked = JSONValue(keys: picked) { out["picked"] = picked }
        return .object(out)
    }

    init?(json: JSONValue) {
        guard let o = json.objectValue else { return nil }
        self.init(syncHere: o["syncHere"] == .bool(true), metric: o["metric"]?.stringValue,
                  localLink: o["localLink"]?.objectValue, limitedFrom: o.localDay("limitedFrom"),
                  savesHere: o["savesHere"] == .bool(true), receipt: o["receipt"].flatMap(HealthReceipt.init(json:)),
                  history: o["history"]?.stringValue.flatMap(HealthHistory.init(text:)), picked: o.keys("picked"))
    }

    public init(from decoder: any Decoder) throws {
        guard let entry = HealthDeviceEntry(json: try JSONValue(from: decoder)) else {
            throw DecodingError.notHealthObject(decoder)
        }
        self = entry
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}

extension HealthReceipt {
    var json: JSONValue {
        ["explainedAt": .init(text: explainedAt), "wordsVersion": .int(wordsVersion),
         "requestedRead": .array(requestedRead.map(JSONValue.string)),
         "requestedSave": .array(requestedSave.map(JSONValue.string)),
         "requestedAt": .init(text: requestedAt), "copy": copy?.json ?? .null]
    }

    init?(json: JSONValue) {
        guard let o = json.objectValue else { return nil }
        self.init(explainedAt: o["explainedAt"]?.stringValue, wordsVersion: o["wordsVersion"]?.intValue ?? 0,
                  requestedRead: o.strings("requestedRead"), requestedSave: o.strings("requestedSave"),
                  requestedAt: o["requestedAt"]?.stringValue, copy: o["copy"].flatMap(CopyConsent.init(json:)))
    }

    public init(from decoder: any Decoder) throws {
        guard let receipt = HealthReceipt(json: try JSONValue(from: decoder)) else {
            throw DecodingError.notHealthObject(decoder)
        }
        self = receipt
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}

extension CopyConsent {
    var json: JSONValue {
        var out: JSONObject = [
            "metric": .string(metric), "confirmedAt": .string(confirmedAt), "wordsVersion": .int(wordsVersion),
            "from": .string(from), "copyPast": .bool(copyPast), "pastFrom": .init(text: pastFrom),
            "repo": .string(repo.rawValue), "origin": .string(origin.rawValue), "scope": scope?.json ?? .null,
        ]
        if let sport { out["sport"] = .string(sport) }
        if let pastCopiedAt { out["pastCopiedAt"] = .string(pastCopiedAt) }
        if let picked = JSONValue(keys: picked) { out["picked"] = picked }
        if let pastDone { out["pastDone"] = .string(pastDone) }
        if let pastDeleted = JSONValue(keys: pastDeleted) { out["pastDeleted"] = pastDeleted }
        return .object(out)
    }

    /// nil when any part that says what was agreed is missing or unknown.
    init?(json: JSONValue) {
        guard let o = json.objectValue, let metric = o["metric"]?.stringValue,
              let confirmedAt = o["confirmedAt"]?.stringValue, let version = o["wordsVersion"]?.intValue,
              let from = o.localDay("from"),
              // Unread, it would let what was copied and then deleted be copied again.
              o["pastDone"].map({ $0 == .null || o.localDay("pastDone") != nil }) ?? true,
              let repo = o["repo"]?.stringValue.flatMap(HealthRepo.init(rawValue:)),
              let origin = o["origin"]?.stringValue.flatMap(ConsentOrigin.init(rawValue:)) else { return nil }
        self.init(metric: metric, sport: o["sport"]?.stringValue, confirmedAt: confirmedAt, wordsVersion: version, from: from,
                  copyPast: o["copyPast"] == .bool(true), pastFrom: o.localDay("pastFrom"), repo: repo, origin: origin,
                  scope: o["scope"].flatMap(HealthCopyScope.init(json:)), pastCopiedAt: o["pastCopiedAt"]?.stringValue,
                  picked: o.keys("picked"), pastDone: o.localDay("pastDone"), pastDeleted: o.keys("pastDeleted"))
    }

    public init(from decoder: any Decoder) throws {
        guard let consent = CopyConsent(json: try JSONValue(from: decoder)) else {
            throw DecodingError.notHealthObject(decoder)
        }
        self = consent
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}

extension HealthCopyScope {
    var json: JSONValue {
        ["entry": .array(entry.map(JSONValue.string)), "part": .array(part.map(JSONValue.string)),
         "route": .string(route.rawValue)]
    }

    /// A route this build can't read was agreed no further than `off`.
    init?(json: JSONValue) {
        guard let o = json.objectValue else { return nil }
        self.init(entry: o.strings("entry"), part: o.strings("part"),
                  route: o["route"]?.stringValue.flatMap(HealthCopyRoute.init(rawValue:)) ?? .off)
    }

    public init(from decoder: any Decoder) throws {
        guard let scope = HealthCopyScope(json: try JSONValue(from: decoder)) else {
            throw DecodingError.notHealthObject(decoder)
        }
        self = scope
    }

    public func encode(to encoder: any Encoder) throws { try json.encode(to: encoder) }
}

private extension JSONValue {
    init(text: String?) { self = text.map(JSONValue.string) ?? .null }

    /// Sorted, so the same ones are always the same bytes; nil for none.
    init?(keys: Set<String>?) {
        guard let keys, !keys.isEmpty else { return nil }
        self = .array(keys.sorted().map(JSONValue.string))
    }
}

extension JSONObject {
    func strings(_ key: String) -> [String] { (self[key]?.arrayValue ?? []).compactMap(\.stringValue) }

    /// A set of keys; nil for none.
    func keys(_ key: String) -> Set<String>? {
        let keys = Set(strings(key))
        return keys.isEmpty ? nil : keys
    }

    func localDay(_ key: String) -> String? {
        self[key]?.stringValue.flatMap { LocalDay.isValid($0) ? $0 : nil }
    }
}

extension DecodingError {
    static func notHealthObject(_ decoder: any Decoder) -> DecodingError {
        .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a Health device record"))
    }
}
