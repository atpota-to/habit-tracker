// What the repo and space calls answer, as the web's services read them
// (03 §2.4.5, §3.5; 00 §3.6): the `data` of an `/oauth/proxy` reply for
// `com.atproto.repo.*`, `com.atproto.space.*` and `com.atproto.simplespace.*`.
//
// Each is read from the reply's `JSONValue` key by key, the way
// trackerService.js, spaceService.js and connectionService.js read
// `res?.data?.…`, so an odd key never makes a page unreadable:
//
// - a `uri`, `cid` or `cursor` is there only when it is text and not empty
//   (the JS reads each with `||`, and a loop ends on a cursor that is not
//   truthy), so `output.uri ?? buildAtUri(…)` is the JS's `uri || buildAtUri(…)`;
// - a row a loader could not use is left out: a listed record with no
//   `uri` (the JS takes its rkey off the `uri`), a space record with no
//   `rkey`, a member with no `did`.
//
// The typed calls that answer with these are in `RepoAgent.swift`.

/// What `putRecord` and `createRecord` answer: `{ uri, cid }`.
public struct WriteOutput: Sendable, Hashable {
    public var uri: String?
    public var cid: String?

    public init(uri: String? = nil, cid: String? = nil) {
        self.uri = uri
        self.cid = cid
    }

    init(json: JSONValue?) {
        let object = json?.objectValue ?? [:]
        self.init(uri: object["uri"].flatMap(AtprotoOutput.text), cid: object["cid"].flatMap(AtprotoOutput.text))
    }
}

/// What `getRecord` answers: `{ uri, cid?, value }`.
public struct GetRecordOutput: Sendable, Hashable {
    public var uri: String?
    public var cid: String?
    /// The record. nil when the answer has none, or one that is no object:
    /// a caller writes `value ?? [:]` for the JS's `value || {}`.
    public var value: JSONObject?

    public init(uri: String? = nil, cid: String? = nil, value: JSONObject? = nil) {
        self.uri = uri
        self.cid = cid
        self.value = value
    }

    init(json: JSONValue?) {
        let object = json?.objectValue ?? [:]
        self.init(uri: object["uri"].flatMap(AtprotoOutput.text), cid: object["cid"].flatMap(AtprotoOutput.text),
                  value: object["value"]?.objectValue)
    }
}

/// One record of a `listRecords` page.
public struct ListedRecord: Sendable, Hashable {
    /// `at://<did>/<collection>/<rkey>`. Its last segment is the rkey.
    public var uri: String
    public var cid: String?
    /// The record, `[:]` when the row has none or one that is no object.
    public var value: JSONObject

    public init(uri: String, cid: String? = nil, value: JSONObject = [:]) {
        self.uri = uri
        self.cid = cid
        self.value = value
    }

    /// nil for a row with no `uri`: every loader takes the rkey off it.
    init?(json: JSONValue) {
        guard let object = json.objectValue, let uri = object["uri"].flatMap(AtprotoOutput.text) else { return nil }
        self.init(uri: uri, cid: object["cid"].flatMap(AtprotoOutput.text), value: object["value"]?.objectValue ?? [:])
    }
}

/// What `com.atproto.repo.listRecords` answers: `{ records, cursor? }`.
public struct ListRecordsOutput: Sendable, Hashable {
    /// In the order the host listed them.
    public var records: [ListedRecord]
    /// Where the next page starts. nil on the last page: a loader loops
    /// `while let cursor`.
    public var cursor: String?

    public init(records: [ListedRecord] = [], cursor: String? = nil) {
        self.records = records
        self.cursor = cursor
    }

    /// `res?.data?.records || []` and `res?.data?.cursor`.
    init(json: JSONValue?) {
        let object = json?.objectValue ?? [:]
        self.init(records: (object["records"]?.arrayValue ?? []).compactMap { ListedRecord(json: $0) },
                  cursor: object["cursor"].flatMap(AtprotoOutput.text))
    }
}

/// One record of a `com.atproto.space.listRecords` page. It has no `uri`:
/// the caller builds one from the space, the repo, the collection and the
/// rkey (spaceService.js#listSpaceRecords).
public struct SpaceListedRecord: Sendable, Hashable {
    /// The row's own collection, when it names one: the caller's
    /// `r.collection || collection`.
    public var collection: String?
    public var rkey: String
    public var cid: String?
    /// nil where the row has no value or `null` (the JS `r.value ?? null`).
    public var value: JSONValue?

    public init(collection: String? = nil, rkey: String, cid: String? = nil, value: JSONValue? = nil) {
        self.collection = collection
        self.rkey = rkey
        self.cid = cid
        self.value = value
    }

    /// nil for a row with no `rkey`, which has no address.
    init?(json: JSONValue) {
        guard let object = json.objectValue, let rkey = object["rkey"].flatMap(AtprotoOutput.text) else { return nil }
        let value = object["value"]
        self.init(collection: object["collection"].flatMap(AtprotoOutput.text), rkey: rkey,
                  cid: object["cid"].flatMap(AtprotoOutput.text), value: value == .null ? nil : value)
    }
}

/// What `com.atproto.space.listRecords` answers: `{ records, cursor? }`.
public struct SpaceListRecordsOutput: Sendable, Hashable {
    public var records: [SpaceListedRecord]
    public var cursor: String?

    public init(records: [SpaceListedRecord] = [], cursor: String? = nil) {
        self.records = records
        self.cursor = cursor
    }

    init(json: JSONValue?) {
        let object = json?.objectValue ?? [:]
        self.init(records: (object["records"]?.arrayValue ?? []).compactMap { SpaceListedRecord(json: $0) },
                  cursor: object["cursor"].flatMap(AtprotoOutput.text))
    }
}

/// One member of a space, as `com.atproto.simplespace.listMembers` lists
/// one and spaceService.js#listMembers reads it:
/// `{ did, read: !!read, write: !!write }`.
public struct SpaceMember: Sendable, Hashable, Codable {
    public var did: String
    public var read: Bool
    public var write: Bool

    public init(did: String, read: Bool, write: Bool) {
        self.did = did
        self.read = read
        self.write = write
    }

    /// nil for a row with no `did`. `read` and `write` are read by
    /// truthiness, so a missing one is false.
    init?(json: JSONValue) {
        guard let object = json.objectValue, let did = object["did"].flatMap(AtprotoOutput.text) else { return nil }
        self.init(did: did, read: jsTruthy(object["read"]), write: jsTruthy(object["write"]))
    }

    /// - Throws: `DecodingError.dataCorrupted` for a value with no `did`.
    public init(from decoder: any Decoder) throws {
        guard let member = SpaceMember(json: try JSONValue(from: decoder)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "A member has a did."))
        }
        self = member
    }
}

enum AtprotoOutput {
    /// A key the JS reads with `||`: its text, or nil when it is missing,
    /// not text, or empty.
    static func text(_ value: JSONValue) -> String? {
        guard let text = value.stringValue, !text.isEmpty else { return nil }
        return text
    }

    /// The pages of `com.atproto.space.listSpaces`: the `uri` of each space
    /// that has one (`if (s?.uri) out.push(s.uri)`), and the cursor.
    static func spaces(_ json: JSONValue?) -> (uris: [String], cursor: String?) {
        let object = json?.objectValue ?? [:]
        let uris = (object["spaces"]?.arrayValue ?? []).compactMap { $0.objectValue?["uri"].flatMap(text) }
        return (uris, object["cursor"].flatMap(text))
    }

    /// The pages of `com.atproto.simplespace.listMembers`.
    static func members(_ json: JSONValue?) -> (members: [SpaceMember], cursor: String?) {
        let object = json?.objectValue ?? [:]
        return ((object["members"]?.arrayValue ?? []).compactMap { SpaceMember(json: $0) }, object["cursor"].flatMap(text))
    }
}
