// What the person chose for a tracker and Apple Health, and what this
// device keeps of it (25 §2.1, §9.1, §9.2, §9.4; 00 C-88).
//
// The device's half lives in one file, `health-device.json`, outside every
// backup: which trackers this device syncs, each link's metric for the read
// at launch, the receipts of what the person agreed to here, and the links
// of sensitive types, which never go in a record. `HealthDeviceState` is
// that file as a value; `Store/HealthDeviceStore.swift` reads and writes it.
//
// The web has no such feature, so nothing here follows a JS file.

import Foundation

/// Where a tracker's figures from Apple Health go (25 §2.2): they stay on
/// this device, or they are copied into the tracker as entries.
public enum HealthWhere: String, Sendable, Hashable, Codable {
    case device, tracker
}

/// The kind of repo a tracker lives in, which is where its copied figures
/// would go and so which sentence the person agreed to (25 §2.2, §4.4).
public enum HealthRepo: String, Sendable, Hashable, Codable {
    case publicRepo, personalSpace, groupSpace

    /// The kind of a tracker's repo, from the record's space
    /// (`RepoRecord.spaceURI`): the public repo for nil and `""`, the
    /// personal space for a space of that type, and a group's space for any
    /// other. This app makes no third kind; a space it cannot name is read
    /// as one other people may be in.
    public init(space: String?) {
        guard let space, !space.isEmpty else {
            self = .publicRepo
            return
        }
        self = SpaceURI.parse(space).flatMap { SpaceType(nsid: $0.type) } == .personal ? .personalSpace : .groupSpace
    }
}

/// Where the person was when they agreed to copy a tracker's figures.
public enum ConsentOrigin: String, Sendable, Hashable, Codable {
    case newTracker, settings, takeOver, challengeJoin, firstRun
}

/// The link sheet's choices for one tracker (25 §4.2): what it uses, the
/// two checkboxes, where its figures go, and whether to copy the days this
/// device already shows.
public struct HealthChoice: Sendable, Hashable, Codable {
    /// A `HealthPreset` id.
    public var preset: String
    /// Fill it in from Apple Health.
    public var read: Bool
    /// Save what you log here to Apple Health.
    public var save: Bool
    public var destination: HealthWhere
    public var copyPast: Bool

    public init(preset: String, read: Bool, save: Bool, destination: HealthWhere, copyPast: Bool) {
        self.preset = preset
        self.read = read
        self.save = save
        self.destination = destination
        self.copyPast = copyPast
    }

    /// The link's direction for the two checkboxes: `both`, `read` or
    /// `write`, and nil with neither ticked, which is no link.
    public var direction: HealthLinkDirection? {
        HealthLinkDirection(reads: read, saves: save)
    }
}

/// The person's agreement, on this device, to copy a tracker's figures
/// into the account (25 §4.4, §9.2).
///
/// `from` is the consent day, a local day key: days from it on are copied
/// as ordinary `auto` entries. Earlier days are copied only when `copyPast`
/// is on, back to `pastFrom` and no further, as `backfill` entries.
/// `confirmedAt` is a datetime string.
public struct CopyConsent: Sendable, Hashable, Codable, JSONConvertible {
    public var confirmedAt: String
    /// `HealthWords.consentVersion` when the person agreed.
    public var wordsVersion: Int
    public var from: String
    public var copyPast: Bool
    /// With `copyPast`, the first earlier day agreed to: the copy sheet's
    /// `From {12 Mar}`, or a challenge's first day.
    public var pastFrom: String?
    /// The kind of repo the sentence named.
    public var repo: HealthRepo
    public var origin: ConsentOrigin

    public init(confirmedAt: String, wordsVersion: Int, from: String, copyPast: Bool, pastFrom: String? = nil,
                repo: HealthRepo, origin: ConsentOrigin) {
        self.confirmedAt = confirmedAt
        self.wordsVersion = wordsVersion
        self.from = from
        self.copyPast = copyPast
        self.pastFrom = pastFrom
        self.repo = repo
        self.origin = origin
    }

    public init?(json: JSONValue) {
        guard let file = HealthFileObject(json),
              let confirmedAt: String = file.required("confirmedAt"), let wordsVersion: Int = file.required("wordsVersion"),
              let from: String = file.required("from"), let copyPast: Bool = file.required("copyPast"),
              let pastFrom: String? = file.optional("pastFrom"),
              let repo = file.required("repo", as: String.self).flatMap(HealthRepo.init(rawValue:)),
              let origin = file.required("origin", as: String.self).flatMap(ConsentOrigin.init(rawValue:))
        else { return nil }
        self.init(confirmedAt: confirmedAt, wordsVersion: wordsVersion, from: from, copyPast: copyPast, pastFrom: pastFrom,
                  repo: repo, origin: origin)
    }

    public var json: JSONValue {
        .object([
            "confirmedAt": .string(confirmedAt), "wordsVersion": .int(wordsVersion), "from": .string(from),
            "copyPast": .bool(copyPast), "pastFrom": HealthFileObject.orNull(pastFrom), "repo": .string(repo.rawValue),
            "origin": .string(origin.rawValue),
        ])
    }

    public init(from decoder: any Decoder) throws { self = try HealthFileObject.decode(from: decoder) }
    public func encode(to encoder: any Encoder) throws { try HealthFileObject.encode(self, to: encoder) }
}

/// What this device showed and asked for one tracker, and when (25 §9.2):
/// the explainer, the request to Apple Health with the metric ids it named,
/// and the copy consent when there is one. Evidence, kept on the device.
///
/// A receipt never says what Apple Health answered: the app cannot tell a
/// refused read from no data (25 §2.1).
public struct HealthReceipt: Sendable, Hashable, Codable, JSONConvertible {
    public var explainedAt: String?
    public var wordsVersion: Int
    public var requestedRead: [String]
    public var requestedSave: [String]
    public var requestedAt: String?
    public var copy: CopyConsent?

    public init(explainedAt: String? = nil, wordsVersion: Int, requestedRead: [String] = [], requestedSave: [String] = [],
                requestedAt: String? = nil, copy: CopyConsent? = nil) {
        self.explainedAt = explainedAt
        self.wordsVersion = wordsVersion
        self.requestedRead = requestedRead
        self.requestedSave = requestedSave
        self.requestedAt = requestedAt
        self.copy = copy
    }

    public init?(json: JSONValue) {
        guard let file = HealthFileObject(json),
              let explainedAt: String? = file.optional("explainedAt"), let wordsVersion: Int = file.required("wordsVersion"),
              let requestedRead = file.strings("requestedRead"), let requestedSave = file.strings("requestedSave"),
              let requestedAt: String? = file.optional("requestedAt"), let copy: CopyConsent? = file.optional("copy")
        else { return nil }
        self.init(explainedAt: explainedAt, wordsVersion: wordsVersion, requestedRead: requestedRead,
                  requestedSave: requestedSave, requestedAt: requestedAt, copy: copy)
    }

    public var json: JSONValue {
        .object([
            "explainedAt": HealthFileObject.orNull(explainedAt), "wordsVersion": .int(wordsVersion),
            "requestedRead": requestedRead.json, "requestedSave": requestedSave.json,
            "requestedAt": HealthFileObject.orNull(requestedAt), "copy": copy?.json ?? .null,
        ])
    }

    public init(from decoder: any Decoder) throws { self = try HealthFileObject.decode(from: decoder) }
    public func encode(to encoder: any Encoder) throws { try HealthFileObject.encode(self, to: encoder) }
}

/// What this device keeps for one tracker (25 §9.2).
public struct HealthDeviceEntry: Sendable, Hashable, Codable, JSONConvertible {
    /// Whether this device syncs the tracker with Apple Health (C-66). The
    /// device that linked it does; another one takes over through the link
    /// sheet.
    public var syncHere: Bool
    /// The metric of the link in effect, kept here as well so the launch
    /// read needs no store (`HealthDeviceState.linkedMetrics`).
    public var metric: String?
    /// A sensitive type's link, which is kept here and never in the record
    /// (25 §9.3): the `health` object, read through the `HealthLink` lens.
    public var localLink: JSONObject?
    /// The first whole day Apple Health shares, when the person limited the
    /// history (25 §9.7). A local day key.
    public var limitedFrom: String?
    public var receipt: HealthReceipt?

    public init(syncHere: Bool, metric: String? = nil, localLink: JSONObject? = nil, limitedFrom: String? = nil,
                receipt: HealthReceipt? = nil) {
        self.syncHere = syncHere
        self.metric = metric
        self.localLink = localLink
        self.limitedFrom = limitedFrom
        self.receipt = receipt
    }

    public init?(json: JSONValue) {
        guard let file = HealthFileObject(json),
              let syncHere: Bool = file.required("syncHere"), let metric: String? = file.optional("metric"),
              let localLink: JSONValue? = file.optional("localLink"), let limitedFrom: String? = file.optional("limitedFrom"),
              let receipt: HealthReceipt? = file.optional("receipt")
        else { return nil }
        // A link is an object. Anything else there is not one this build can keep.
        if let localLink, localLink.objectValue == nil { return nil }
        self.init(syncHere: syncHere, metric: metric, localLink: localLink?.objectValue, limitedFrom: limitedFrom, receipt: receipt)
    }

    public var json: JSONValue {
        .object([
            "syncHere": .bool(syncHere), "metric": HealthFileObject.orNull(metric),
            "localLink": localLink.map(JSONValue.object) ?? .null, "limitedFrom": HealthFileObject.orNull(limitedFrom),
            "receipt": receipt?.json ?? .null,
        ])
    }

    public init(from decoder: any Decoder) throws { self = try HealthFileObject.decode(from: decoder) }
    public func encode(to encoder: any Encoder) throws { try HealthFileObject.encode(self, to: encoder) }
}

/// The device file as a value (25 §9.2): one entry per tracker, keyed by
/// the tracker's AT-URI, so two accounts on one device never mix.
///
/// The file's JSON is exactly 25 §9.2's: every key is written, with `null`
/// for a value there is none of. `Codable` reads and writes that same form.
public struct HealthDeviceState: Sendable, Hashable, Codable, JSONConvertible {
    public static let currentVersion = 1

    public var version: Int
    public var trackers: [String: HealthDeviceEntry]

    public init(version: Int = HealthDeviceState.currentVersion, trackers: [String: HealthDeviceEntry] = [:]) {
        self.version = version
        self.trackers = trackers
    }

    /// The state a JSON value holds, or nil when it is not a device file of
    /// this version.
    ///
    /// An optional key (`trackers`, an entry's `metric`, `localLink`,
    /// `limitedFrom` and `receipt`, a receipt's `explainedAt`,
    /// `requestedAt` and `copy`, a consent's `pastFrom`) that is missing or
    /// `null` reads as nothing there, and a key this build does not know is
    /// passed over. A required key that is missing or `null` (`version`,
    /// `syncHere`, `wordsVersion`, `requestedRead`, `requestedSave`,
    /// `confirmedAt`, `from`, `copyPast`, `repo`, `origin`), or a value of
    /// the wrong kind (a `syncHere` that is no Boolean, a receipt that is
    /// no object, a repo this build has no name for), makes the whole value
    /// unreadable:
    /// an entry read by halves would be written back by halves, and the
    /// half lost could be a consent or a sensitive link.
    public init?(json: JSONValue) {
        guard let file = HealthFileObject(json),
              let version: Int = file.required("version"), version == Self.currentVersion,
              let listed: JSONValue? = file.optional("trackers")
        else { return nil }
        var trackers: [String: HealthDeviceEntry] = [:]
        if let listed {
            guard let members = listed.objectValue else { return nil }
            for (uri, value) in members {
                guard let entry = HealthDeviceEntry(json: value) else { return nil }
                trackers[uri] = entry
            }
        }
        self.init(version: version, trackers: trackers)
    }

    public var json: JSONValue {
        .object(["version": .int(version), "trackers": .object(trackers.mapValues(\.json))])
    }

    public init(from decoder: any Decoder) throws { self = try HealthFileObject.decode(from: decoder) }
    public func encode(to encoder: any Encoder) throws { try HealthFileObject.encode(self, to: encoder) }

    /// The state the file's bytes hold, or nil for bytes that are not a
    /// device file of this version: text that is not JSON, another
    /// `version`, or a value `init(json:)` cannot read. That is the file
    /// the store moves aside before it writes (25 §9.2), where `decode`
    /// alone could not tell it from an empty one.
    public init?(fileData: Data) {
        guard let json = try? TrackerJSON.decode(fileData) else { return nil }
        self.init(json: json)
    }

    /// The state to work with, whatever the file holds: an empty one for no
    /// file (nil) and for bytes `init(fileData:)` cannot read. Reading as
    /// empty can only hold copying, since there is then no receipt; it can
    /// never cause it (25 §9.2).
    public static func decode(_ data: Data?) -> HealthDeviceState {
        data.flatMap(HealthDeviceState.init(fileData:)) ?? HealthDeviceState()
    }

    /// The file's bytes: compact JSON with every object's keys in order, so
    /// the same state is always the same bytes, on every platform.
    public func encoded() -> Data {
        // `TrackerJSON.encode` is declared to throw and never does (00
        // §3.1). `OrderedJSON` writes the same text without the `throws`.
        (try? TrackerJSON.encode(json)) ?? Data(OrderedJSON(json).stringify().utf8)
    }

    /// The metric of every tracker this device syncs, across every account
    /// on it: what the observers are started for at launch, before any
    /// store has loaded (25 §9.2).
    public func linkedMetrics() -> Set<String> {
        Set(trackers.values.compactMap { entry in
            entry.syncHere ? entry.metric.flatMap { $0.isEmpty ? nil : $0 } : nil
        })
    }

    /// Removes the entries of an account's trackers, at sign-out (C-47).
    ///
    /// An entry is the account's when its key's record DID is `did`. For a
    /// tracker in a space that is the DID in the URI's record part, not its
    /// authority: a group space's authority is the space's owner, so going
    /// by it would drop another account's links and keep this one's.
    public mutating func removeAll(did: String) {
        trackers = trackers.filter { uri, _ in
            guard let owner = Self.recordDID(of: uri) else { return true }
            return !JSText.utf8Equal(owner, did)
        }
    }

    /// The DID of the repo a tracker's URI is a record of: the authority of
    /// a public URI, and the author of a record in a space. nil for a
    /// string that is neither.
    private static func recordDID(of trackerURI: String) -> String? {
        if SpaceURI.isSpace(trackerURI) { return SpaceURI.parse(trackerURI)?.did }
        let scheme = "at://".utf8
        guard trackerURI.utf8.starts(with: scheme) else { return nil }
        let authority = trackerURI.utf8.dropFirst(scheme.count).prefix { $0 != UInt8(ascii: "/") }
        return authority.isEmpty ? nil : String(decoding: authority, as: UTF8.self)
    }
}

/// One object of the device file, read key by key, and the `Codable` pair
/// the file's types share.
///
/// Each read answers nil for a value it cannot take, which the caller's
/// `guard` turns into an unreadable object. `optional` answers
/// `.some(nil)` for a key that is missing or `null`.
struct HealthFileObject {
    let members: JSONObject

    init?(_ json: JSONValue) {
        guard let members = json.objectValue else { return nil }
        self.members = members
    }

    func required<T: JSONConvertible>(_ key: String, as type: T.Type = T.self) -> T? {
        members[key].flatMap { T(json: $0) }
    }

    func optional<T: JSONConvertible>(_ key: String, as type: T.Type = T.self) -> T?? {
        guard let value = members[key], value != .null else { return .some(nil) }
        guard let read = T(json: value) else { return nil }
        return .some(read)
    }

    /// A list of strings. A list holding anything else is not one.
    func strings(_ key: String) -> [String]? {
        guard let items = members[key]?.arrayValue else { return nil }
        let strings = items.compactMap(\.stringValue)
        return strings.count == items.count ? strings : nil
    }

    static func orNull(_ text: String?) -> JSONValue {
        text.map(JSONValue.string) ?? .null
    }

    /// Reads a value from its JSON form, taken as one value, as a lens is
    /// (`LexiconObject.init(from:)` has why).
    static func decode<T: JSONConvertible>(_ type: T.Type = T.self, from decoder: any Decoder) throws -> T {
        let container = try decoder.singleValueContainer()
        guard let value = T(json: try container.decode(JSONValue.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a \(T.self) of the Health device file")
        }
        return value
    }

    static func encode<T: JSONConvertible>(_ value: T, to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value.json)
    }
}
