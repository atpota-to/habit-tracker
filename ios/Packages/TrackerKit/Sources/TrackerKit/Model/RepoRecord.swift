// The one envelope every record is held in (00 §3.3, C-1; 01 §1.4, §4.4):
// the JS `{ uri, cid, rkey, space?, value }`, with `substrate` on a tracker.

/// A record of this account's repo (or of a space), as the store holds it.
///
/// `value` is the raw record and the only storage: read it through a lens
/// (`record.lens(Goal.self)`, or the named lens for its collection), so that
/// what this app does not know in it is kept.
///
/// Two things differ from the JS shape, both so that no reader has to
/// guess. `uri` is always set: a JS optimistic entry is `{ rkey, value }`,
/// and here its URI is built when the record is made. And the collection is
/// stored for every record, where the JS stores `substrate` on trackers only
/// and knows the rest from the list a record sits in.
public struct RepoRecord: Sendable, Hashable, Identifiable, Codable {
    /// The record's address: `buildAtUri` for the public repo,
    /// `SpaceURI.buildRecord` in a space. Set for optimistic records too.
    public var uri: String
    public var rkey: String
    /// nil until a load replaces the optimistic copy.
    public var cid: String?
    /// The collection's NSID. A tracker's is its substrate's collection.
    public var collection: String
    /// The bare space URI, for a record in a permissioned repo.
    public var space: String?
    /// The raw record.
    public var value: JSONObject

    public var id: String { uri }

    public init(uri: String, rkey: String, cid: String? = nil, collection: String, space: String? = nil, value: JSONObject) {
        self.uri = uri
        self.rkey = rkey
        self.cid = cid
        self.collection = collection
        self.space = space
        self.value = value
    }
}

public extension RepoRecord {
    /// The substrate, when the record is a tracker; nil for every other
    /// record.
    var substrate: Substrate? {
        Substrate(collection: collection)
    }

    /// The collection, when it is one of this app's.
    var trackerCollection: TrackerCollection? {
        TrackerCollection(nsid: collection)
    }

    /// JS `spaceOf(record)`: `record.space || spaceOfUri(record.uri) || null`.
    /// The space the record lives in, or nil for the public repo. An empty
    /// `space` counts as none.
    var spaceURI: String? {
        if let space, !space.isEmpty { return space }
        return SpaceURI.spaceOf(uri)
    }

    /// The record's value seen as a `V`. Reading never fails: a lens over
    /// the wrong kind of record just finds none of its keys.
    func lens<V: LexiconObject>(_ type: V.Type = V.self) -> V {
        V(raw: value)
    }

    /// Edits the value through a lens and keeps the result. When `body`
    /// throws, the record is left as it was.
    mutating func modify<V: LexiconObject, R>(_ type: V.Type, _ body: (inout V) throws -> R) rethrows -> R {
        var lens = V(raw: value)
        let result = try body(&lens)
        value = lens.raw
        return result
    }
}

// MARK: - The named lenses

/// The record's value seen as the record it is (00 §3.3): `record.tracker`
/// for a tracker of any substrate, `record.entry` for an entry, and so on.
/// Use the one that matches `collection`. Nothing checks that it does: a
/// lens over another kind of record finds the keys the two share and
/// none of the rest.
///
/// Each reads `value` and writes back into it, so an edit reads
/// `record.tracker.name = "Run"`, and what the lens does not know in the
/// value stays.
public extension RepoRecord {
    /// A tracker of any of the six substrates. `substrate` says which.
    var tracker: TrackerValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var entry: EntryValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var folder: FolderValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var challenge: ChallengeValue {
        get { lens() }
        set { value = newValue.raw }
    }

    /// A challenge participant.
    var participant: ChallengeParticipantValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var comment: CommentValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var follow: FollowValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var like: LikeValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var block: BlockValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var dashboard: DashboardValue {
        get { lens() }
        set { value = newValue.raw }
    }

    /// A chart on a board (`dashboard.widget`).
    var widget: DashboardWidgetValue {
        get { lens() }
        set { value = newValue.raw }
    }

    /// One check-in occurrence (`checkin`).
    var occurrence: CheckinOccurrenceValue {
        get { lens() }
        set { value = newValue.raw }
    }

    /// The check-in setup (`checkins`).
    var checkins: CheckinsValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var preferences: PreferencesValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var progress: ProgressValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var referral: ReferralValue {
        get { lens() }
        set { value = newValue.raw }
    }

    var profile: ProfileValue {
        get { lens() }
        set { value = newValue.raw }
    }

    /// The running clock's record (`timer`).
    var timer: TimerValue {
        get { lens() }
        set { value = newValue.raw }
    }
}

// What kind of record a parameter expects. Each is the same type: they
// document, they do not check.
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

// MARK: - The snapshot shape

public extension CodingUserInfoKey {
    /// The signed-in account's DID, as a `String`, for decoding a snapshot:
    /// a record cached without a `uri` (a JS optimistic entry) has it built
    /// from this. One decoder has one `userInfo` for the whole document,
    /// which suits a DID and nothing finer (00 §6.4 pitfall 33).
    ///
    /// The initializer is failable in name only: it refuses no string.
    static let trackerDid = CodingUserInfoKey(rawValue: "\(trackerNS).did")!
}

public extension RepoRecord {
    /// The record as a snapshot holds it: keys `uri`, `rkey`, `collection`
    /// and `value`, `cid` and `space` when they are set, and `substrate` on
    /// a tracker, as the JS snapshot has it.
    /// `init(persisted:defaultCollection:did:)` reads it back as this
    /// record.
    ///
    /// With it a whole snapshot is one `JSONValue`, for `TrackerJSON.encode`
    /// to write and `TrackerJSON.decode` to read: the same bytes for the
    /// same records on every platform, with nothing of Foundation's JSON
    /// coders in it, written five times and read ten times as fast as the
    /// `Codable` way (measured on Linux).
    var persisted: JSONObject {
        var envelope: JSONObject = ["uri": .string(uri), "rkey": .string(rkey), "collection": .string(collection), "value": .object(value)]
        if let cid { envelope["cid"] = .string(cid) }
        if let substrate { envelope["substrate"] = .string(substrate.rawValue) }
        if let space { envelope["space"] = .string(space) }
        return envelope
    }

    /// Writes `persisted`: keys `uri`, `cid`, `rkey`, `collection`, `space`
    /// and `value`, and `substrate` on a tracker. `cid` and `space` are left
    /// out when nil.
    func encode(to encoder: any Encoder) throws {
        // As one value, so that no key strategy of the encoder touches a
        // key (`LexiconObject.encode(to:)` has why).
        var container = encoder.singleValueContainer()
        try container.encode(persisted)
    }

    /// Reads what `encode(to:)` writes, and a record of the JS snapshot that
    /// says which collection it is of: by `collection`, by `substrate` (or
    /// the older `kind`), by its value's `$type`, or by its URI. A cached
    /// record that says it in none of these ways (no URI, and a value with
    /// no `$type`) is only known by the list it sits in: the JS snapshot is
    /// read slice by slice, through `init(persisted:defaultCollection:did:)`.
    ///
    /// A missing `uri` (a JS optimistic entry is `{ rkey, value }`) is built
    /// from `decoder.userInfo[.trackerDid]`.
    ///
    /// - Throws: `DecodingError.dataCorrupted` when nothing says the
    ///   collection, or as `init(persisted:defaultCollection:did:)` does.
    init(from decoder: any Decoder) throws {
        let envelope = try decoder.singleValueContainer().decode(JSONObject.self)
        let did = decoder.userInfo[.trackerDid] as? String
        do {
            try self.init(envelope: envelope, defaultCollection: nil, did: did)
        } catch let problem as EnvelopeProblem {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: problem.rawValue))
        }
    }

    /// A record as the JS `persist()` wrote it (`trackerStore.js`): possibly
    /// with no `collection`, no `$type` and no `uri`.
    ///
    /// The collection is the first of these that is there: `collection`;
    /// `substrate`, or the older `kind`, when it names a substrate; the
    /// value's `$type`; the collection in the URI; `defaultCollection`, the
    /// collection of the slice the record came from. A missing `rkey` is the
    /// one in the URI, and a missing `value` is `{}`. A missing `uri` is
    /// built from `did`, in the record's `space` when it has one.
    ///
    /// - Throws: `DecodingError.dataCorrupted` when there is neither an
    ///   `rkey` nor a URI to take one from, or no `uri` and no `did`.
    init(persisted: JSONObject, defaultCollection: String, did: String?) throws {
        do {
            try self.init(envelope: persisted, defaultCollection: defaultCollection, did: did)
        } catch let problem as EnvelopeProblem {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: [], debugDescription: problem.rawValue))
        }
    }

    private enum EnvelopeProblem: String, Error {
        case noCollection = "A cached record does not say which collection it is of."
        case noRkey = "A cached record has neither an rkey nor a URI to take one from."
        case noURI = "A cached record has no uri, and there is no DID to build one from."
    }

    private init(envelope: JSONObject, defaultCollection: String?, did: String?) throws {
        /// JS `x || undefined` for a string: nil for a missing key, a value
        /// that is not a string, and `""`.
        func text(_ key: String, in object: JSONObject) -> String? {
            guard let value = object[key]?.stringValue, !value.isEmpty else { return nil }
            return value
        }

        let value = envelope["value"]?.objectValue ?? [:]
        let uri = text("uri", in: envelope)
        let space = text("space", in: envelope)

        func substrateCollection(_ key: String) -> String? {
            text(key, in: envelope).flatMap(Substrate.init(rawValue:))?.collection.nsid
        }
        guard let collection = text("collection", in: envelope)
            ?? substrateCollection("substrate")
            ?? substrateCollection("kind")
            ?? text("$type", in: value)
            ?? (SpaceURI.isSpace(uri) ? SpaceURI.parse(uri)?.collection : collectionOfPublicUri(uri))
            ?? defaultCollection
        else { throw EnvelopeProblem.noCollection }

        guard let rkey = text("rkey", in: envelope) ?? SpaceURI.rkeyOf(uri).flatMap({ $0.isEmpty ? nil : $0 })
        else { throw EnvelopeProblem.noRkey }

        let address: String
        if let uri {
            address = uri
        } else if let did, !did.isEmpty {
            address = SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: collection, rkey: rkey)
                ?? buildAtUri(did: did, collection: collection, rkey: rkey)
        } else {
            throw EnvelopeProblem.noURI
        }

        self.init(uri: address, rkey: rkey, cid: text("cid", in: envelope), collection: collection, space: space, value: value)
    }
}
