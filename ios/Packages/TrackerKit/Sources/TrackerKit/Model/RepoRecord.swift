// The record envelope (docs/ios/port/00-conventions.md §3.3; 01-model.md
// §1.4, §4.4): `{ uri, cid, rkey, space?, value }` for every record the store
// holds, a tracker's with its `substrate`. One type for every collection: the
// `*Ref` aliases name what a parameter expects, and a named lens
// (`record.tracker`, `record.entry`, …) reads the raw `value`.
//
// `uri` is ALWAYS set, an optimistic record's too (`buildAtUri` or
// `SpaceURI.buildRecord`). A joined dataset row carries its private part in
// `part` (08 `fieldPrivacy.joinPart`); its `value` then holds public and
// private values together and must never be sent to the PDS as it is.
//
// Snapshot JSON (02 §3.6) uses the JS keys: `uri`, `cid` (omitted when nil),
// `rkey`, `collection`, `space` (omitted when nil), `value`, `part` (omitted
// when nil), and a tracker also writes `substrate` (the JS shape). Decoding is
// lenient where the JS snapshot is loose, and decides four things the specs
// leave open:
//
// - the collection is `collection`, else a valid `substrate`, else a valid
//   legacy `kind`, else `value["$type"]`, else the URI's (a space URI's
//   parsed collection, a public URI's third segment), else (the persisted
//   init only) its default; it throws only when every step fails;
// - a missing `uri` (a JS optimistic entry) is rebuilt from the account's DID
//   (`decoder.userInfo[.trackerDid]`, or the persisted init's `did`),
//   `SpaceURI.buildRecord` when `space` is set, else `buildAtUri`; with no DID
//   or no `rkey` it throws;
// - a missing `rkey` is the URI's (`SpaceURI.rkeyOf`);
// - a missing or null `value` is `{}`; a `cid` or `space` that isn't a
//   string is nil; a `part` that isn't an object is nil.

import Foundation

public extension CodingUserInfoKey {
    /// The signed-in account's DID, for rebuilding the URI of a snapshot
    /// record that has none (a JS optimistic entry). A `String`.
    static let trackerDid = CodingUserInfoKey(rawValue: "app.ethogram.did")!
}

public struct RepoRecord: Sendable, Hashable, Identifiable, Codable {
    /// Always set, optimistic records included.
    public var uri: String
    public var rkey: String
    /// nil until a load replaces the optimistic copy.
    public var cid: String?
    /// The NSID; a tracker's is its substrate's collection.
    public var collection: String
    /// The bare space URI of a record in a permissioned repo.
    public var space: String?
    /// The raw record: the ONLY storage.
    public var value: JSONObject
    /// The private part joined into one of the owner's dataset rows; set only
    /// on a joined row.
    public var part: JoinedPart?
    /// The free limit it is past (D-43; `Limits`), of trackers or of custom
    /// boards; nil for one in use. The store marks the account's own as its
    /// state changes. No part of the record: neither the snapshot nor an export
    /// carries it.
    public var overLimit: Int?

    public var id: String { uri }

    public init(uri: String, rkey: String, cid: String? = nil, collection: String, space: String? = nil,
                value: JSONObject, part: JoinedPart? = nil) {
        self.uri = uri
        self.rkey = rkey
        self.cid = cid
        self.collection = collection
        self.space = space
        self.value = value
        self.part = part
    }

    /// The JS `persist()` shape of one slice: an entry or a folder may have no
    /// `collection`, no `$type` and no `uri`, so the slice names its
    /// collection (`defaultCollection`, the last step of the chain) and the
    /// account's DID rebuilds a missing URI (throws when `did` is nil).
    public init(persisted: JSONObject, defaultCollection: String, did: String?) throws {
        self = try RepoRecord.make(persisted, defaultCollection: defaultCollection, did: did, codingPath: [])
    }

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let object = try JSONObject(from: decoder)
        let did = decoder.userInfo[.trackerDid] as? String
        self = try RepoRecord.make(object, defaultCollection: nil, did: did, codingPath: decoder.codingPath)
    }

    /// What the snapshot keeps of it.
    public var persisted: JSONObject {
        var o: JSONObject = ["uri": .string(uri), "rkey": .string(rkey), "collection": .string(collection), "value": .object(value)]
        o["cid"] = cid.map(JSONValue.string)
        o["space"] = space.map(JSONValue.string)
        o["part"] = part.map { .object($0.persisted) }
        o["substrate"] = substrate.map { .string($0.rawValue) }
        return o
    }

    public func encode(to encoder: any Encoder) throws {
        try persisted.encode(to: encoder)
    }

    /// The one decoding path (plain `Codable` and the persisted shape).
    private static func make(_ o: JSONObject, defaultCollection: String?, did: String?,
                             codingPath: [any CodingKey]) throws -> RepoRecord {
        func fail(_ message: String) -> DecodingError {
            .dataCorrupted(DecodingError.Context(codingPath: codingPath, debugDescription: message))
        }
        let givenUri = nonEmpty(o["uri"]?.stringValue)
        let givenRkey = o["rkey"]?.stringValue
        let space = o["space"]?.stringValue
        let value: JSONObject
        switch o["value"] {
        case nil, .null?: value = [:]
        case .object(let v)?: value = v
        default: throw fail("RepoRecord: `value` is not an object")
        }

        let uriCollection: String? = givenUri.flatMap { uri in
            SpaceURI.isSpace(uri) ? SpaceURI.parse(uri)?.collection : collectionOfPublicUri(uri)
        }
        guard let collection = nonEmpty(o["collection"]?.stringValue)
            ?? o["substrate"].flatMap(Substrate.init(json:))?.collection.nsid
            ?? o["kind"].flatMap(Substrate.init(json:))?.collection.nsid
            ?? nonEmpty(value["$type"]?.stringValue)
            ?? nonEmpty(uriCollection)
            ?? defaultCollection
        else { throw fail("RepoRecord: no collection, substrate, kind, $type or URI to read one from") }

        let uri: String
        if let givenUri {
            uri = givenUri
        } else {
            guard let did = nonEmpty(did) else { throw fail("RepoRecord: no `uri`, and no DID to rebuild it") }
            guard let rkey = nonEmpty(givenRkey) else { throw fail("RepoRecord: no `uri` and no `rkey`") }
            if let space = nonEmpty(space) {
                guard let built = SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: collection,
                                                       rkey: rkey)
                else { throw fail("RepoRecord: cannot rebuild a space record's `uri`") }
                uri = built
            } else {
                uri = buildAtUri(did: did, collection: collection, rkey: rkey)
            }
        }
        guard let rkey = givenRkey ?? SpaceURI.rkeyOf(uri) else { throw fail("RepoRecord: no `rkey`") }

        let part: JoinedPart? = try o["part"]?.objectValue.map {
            try JoinedPart(persisted: $0, did: did, codingPath: codingPath)
        }
        return RepoRecord(uri: uri, rkey: rkey, cid: o["cid"]?.stringValue, collection: collection, space: space,
                          value: value, part: part)
    }
}

/// `s` unless it is nil or empty (JS falsy for a string).
private func nonEmpty(_ s: String?) -> String? {
    guard let s, !s.isEmpty else { return nil }
    return s
}

// MARK: - Derived

public extension RepoRecord {
    /// `Substrate(collection:)`: nil for a record that is not a tracker.
    var substrate: Substrate? { Substrate(collection: collection) }

    var trackerCollection: TrackerCollection? { TrackerCollection(nsid: collection) }

    /// JS `spaceOf(record)`: `space || spaceOfUri(uri)` (`""` is absent).
    var spaceURI: String? { nonEmpty(space) ?? SpaceURI.spaceOf(uri) }

    /// `value` through any lens.
    func lens<V: LexiconObject>(_ type: V.Type = V.self) -> V { V(raw: value) }

    /// Reads `value` through a lens, lets `body` change it, writes it back.
    mutating func modify<V: LexiconObject, R>(_ type: V.Type, _ body: (inout V) throws -> R) rethrows -> R {
        var lens = V(raw: value)
        defer { value = lens.raw }
        return try body(&lens)
    }

    // Named lenses over `value`: use the one matching `collection`.
    var tracker: TrackerValue { get { lens() } set { value = newValue.raw } }
    var entry: EntryValue { get { lens() } set { value = newValue.raw } }
    var folder: FolderValue { get { lens() } set { value = newValue.raw } }
    var challenge: ChallengeValue { get { lens() } set { value = newValue.raw } }
    var participant: ChallengeParticipantValue { get { lens() } set { value = newValue.raw } }
    var comment: CommentValue { get { lens() } set { value = newValue.raw } }
    var follow: FollowValue { get { lens() } set { value = newValue.raw } }
    var like: LikeValue { get { lens() } set { value = newValue.raw } }
    var block: BlockValue { get { lens() } set { value = newValue.raw } }
    var dashboard: DashboardValue { get { lens() } set { value = newValue.raw } }
    var widget: DashboardWidgetValue { get { lens() } set { value = newValue.raw } }
    var occurrence: CheckinOccurrenceValue { get { lens() } set { value = newValue.raw } }
    var checkins: CheckinsValue { get { lens() } set { value = newValue.raw } }
    var preferences: PreferencesValue { get { lens() } set { value = newValue.raw } }
    var progress: ProgressValue { get { lens() } set { value = newValue.raw } }
    var referral: ReferralValue { get { lens() } set { value = newValue.raw } }
    var profile: ProfileValue { get { lens() } set { value = newValue.raw } }
    var timer: TimerValue { get { lens() } set { value = newValue.raw } }
    var entryPart: EntryPartValue { get { lens() } set { value = newValue.raw } }
    var folderPart: FolderPartValue { get { lens() } set { value = newValue.raw } }
}

// Documentation aliases: the kind of record a parameter expects. The SAME type.
public typealias TrackerRef = RepoRecord
public typealias EntryRef = RepoRecord
public typealias FolderRef = RepoRecord
public typealias ChallengeRef = RepoRecord
public typealias ParticipantRef = RepoRecord
public typealias FollowRef = RepoRecord
public typealias LikeRef = RepoRecord
public typealias BlockRef = RepoRecord
public typealias DashboardRef = RepoRecord
public typealias WidgetRef = RepoRecord
public typealias OccurrenceRef = RepoRecord
public typealias CheckinsRef = RepoRecord
public typealias PreferencesRef = RepoRecord
public typealias ProgressRef = RepoRecord
public typealias ReferralRef = RepoRecord
public typealias ProfileRef = RepoRecord
public typealias TimerRef = RepoRecord
public typealias EntryPartRef = RepoRecord
public typealias FolderPartRef = RepoRecord

// MARK: - JoinedPart

/// The private part joined into one of the owner's dataset rows: the JS
/// `row.part` (`{ uri?, cid?, rkey, space, value, entryFields }`; 01 §1.4,
/// §4.4). Flat, not a nested `RepoRecord`: a struct cannot store an optional
/// of itself.
///
/// JSON: `cid` omitted when nil; `entryFields` written as `null` when nil,
/// because 08 `publicValueOf` must tell "the entry had no `fields` key"
/// (null) from a missing part. Decoding reads a null or missing `cid` or
/// `entryFields` as nil, rebuilds a missing `uri` (a JS optimistic part) in
/// the personal space as `RepoRecord` does, and reads a missing `rkey` from
/// the URI.
public struct JoinedPart: Sendable, Hashable, Codable {
    /// The part's space-record URI.
    public var uri: String
    public var cid: String?
    /// The entry's rkey.
    public var rkey: String
    /// The personal space URI (always set by the store).
    public var space: String?
    /// The `app.ethogram.entryPart` record.
    public var value: JSONObject
    /// The public entry's own `fields` as stored; nil = it had no `fields` key.
    public var entryFields: [JSONValue]?

    public var lens: EntryPartValue { EntryPartValue(raw: value) }

    /// The part as its own record (collection `entryPart`).
    public var record: RepoRecord {
        RepoRecord(uri: uri, rkey: rkey, cid: cid, collection: TrackerCollection.entryPart.nsid, space: space,
                   value: value)
    }

    public init(uri: String, rkey: String, cid: String? = nil, space: String?, value: JSONObject,
                entryFields: [JSONValue]?) {
        self.uri = uri
        self.rkey = rkey
        self.cid = cid
        self.space = space
        self.value = value
        self.entryFields = entryFields
    }

    public init(from decoder: any Decoder) throws {
        let object = try JSONObject(from: decoder)
        self = try JoinedPart(persisted: object, did: decoder.userInfo[.trackerDid] as? String,
                              codingPath: decoder.codingPath)
    }

    var persisted: JSONObject {
        var o: JSONObject = ["uri": .string(uri), "rkey": .string(rkey), "value": .object(value),
                             "entryFields": entryFields.map(JSONValue.array) ?? .null]
        o["cid"] = cid.map(JSONValue.string)
        o["space"] = space.map(JSONValue.string)
        return o
    }

    public func encode(to encoder: any Encoder) throws {
        try persisted.encode(to: encoder)
    }

    init(persisted o: JSONObject, did: String?, codingPath: [any CodingKey]) throws {
        func fail(_ message: String) -> DecodingError {
            .dataCorrupted(DecodingError.Context(codingPath: codingPath, debugDescription: message))
        }
        let space = o["space"]?.stringValue
        let givenRkey = o["rkey"]?.stringValue
        let value: JSONObject
        switch o["value"] {
        case nil, .null?: value = [:]
        case .object(let v)?: value = v
        default: throw fail("JoinedPart: `value` is not an object")
        }
        let uri: String
        if let given = nonEmpty(o["uri"]?.stringValue) {
            uri = given
        } else {
            guard let built = SpaceURI.buildRecord(spaceUri: space, authorDid: did,
                                                   collection: TrackerCollection.entryPart.nsid, rkey: givenRkey)
            else { throw fail("JoinedPart: no `uri`, and no space, DID and rkey to rebuild it") }
            uri = built
        }
        guard let rkey = givenRkey ?? SpaceURI.rkeyOf(uri) else { throw fail("JoinedPart: no `rkey`") }
        self.init(uri: uri, rkey: rkey, cid: o["cid"]?.stringValue, space: space, value: value,
                  entryFields: o["entryFields"]?.arrayValue)
    }
}
