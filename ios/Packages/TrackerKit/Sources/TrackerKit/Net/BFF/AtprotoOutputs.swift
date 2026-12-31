// Net/BFF/AtprotoOutputs.swift (owner 03; docs/ios/port/03-services.md §3.5,
// §2.4.5): what the repo and space calls answer, as much of it as the app
// reads. A field an answer lacks is nil (the web's `res?.data?.uri || …`), so
// a host that leaves one out never fails a write that went through. A read is
// stricter: a record without its value, a row that isn't a record, or a page
// without its list, throws (`XRPCError` with no status: Try again can help),
// where leaving it out would read as none, or as a record that was deleted.
// `null` for the list is some hosts' empty one.

import Foundation

/// `createRecord` and `putRecord`.
public struct WriteOutput: Sendable, Hashable {
    public var uri: String?
    public var cid: String?
    /// Where the account's limit at its host stands after it; nil when nobody
    /// says.
    public var limit: RateLimit?

    public init(uri: String? = nil, cid: String? = nil, limit: RateLimit? = nil) {
        self.uri = uri
        self.cid = cid
        self.limit = limit
    }

    init(json: JSONValue, limit: RateLimit? = nil) {
        self.init(uri: json.objectValue?["uri"]?.stringValue, cid: json.objectValue?["cid"]?.stringValue, limit: limit)
    }
}

/// `com.atproto.repo.getRecord`.
public struct GetRecordOutput: Sendable, Hashable {
    public var uri: String?
    public var cid: String?
    public var value: JSONObject?

    public init(uri: String? = nil, cid: String? = nil, value: JSONObject? = nil) {
        self.uri = uri
        self.cid = cid
        self.value = value
    }

    init(json: JSONValue) throws {
        let o = try json.record()
        self.init(uri: o["uri"]?.stringValue, cid: o["cid"]?.stringValue, value: o["value"]?.objectValue)
    }
}

/// One row of `com.atproto.repo.listRecords`.
public struct ListedRecord: Sendable, Hashable {
    public var uri: String
    public var cid: String?
    public var value: JSONObject

    public init(uri: String, cid: String? = nil, value: JSONObject) {
        self.uri = uri
        self.cid = cid
        self.value = value
    }

    /// Throws for a row with no address or no record in it.
    init(json: JSONValue) throws {
        guard let o = json.objectValue, let uri = o["uri"]?.stringValue, let value = o["value"]?.objectValue else {
            throw JSONValue.unanswered("listRecords")
        }
        self.init(uri: uri, cid: o["cid"]?.stringValue, value: value)
    }
}

public struct ListRecordsOutput: Sendable, Hashable {
    public var records: [ListedRecord]
    /// nil on the last page.
    public var cursor: String?

    public init(records: [ListedRecord] = [], cursor: String? = nil) {
        self.records = records
        self.cursor = cursor
    }

    init(json: JSONValue) throws {
        self.init(records: try json.page("records", of: "listRecords").map(ListedRecord.init(json:)), cursor: json.nextCursor)
    }
}

/// One row of `com.atproto.space.listRecords`, which carries no address: the
/// caller builds it from the space it asked.
public struct SpaceListedRecord: Sendable, Hashable {
    public var collection: String?
    public var rkey: String
    public var cid: String?
    public var value: JSONValue?

    public init(collection: String? = nil, rkey: String, cid: String? = nil, value: JSONValue? = nil) {
        self.collection = collection
        self.rkey = rkey
        self.cid = cid
        self.value = value
    }

    /// Throws for a row with no key. One without its record is the reader's to
    /// judge: a listing that only counts doesn't need it.
    init(json: JSONValue) throws {
        guard let o = json.objectValue, let rkey = o["rkey"]?.stringValue else { throw JSONValue.unanswered("listRecords") }
        self.init(collection: o["collection"]?.stringValue, rkey: rkey, cid: o["cid"]?.stringValue,
                  value: o["value"].flatMap { $0.isNull ? nil : $0 })
    }
}

public struct SpaceListRecordsOutput: Sendable, Hashable {
    public var records: [SpaceListedRecord]
    public var cursor: String?

    public init(records: [SpaceListedRecord] = [], cursor: String? = nil) {
        self.records = records
        self.cursor = cursor
    }

    init(json: JSONValue) throws {
        self.init(records: try json.page("records", of: "listRecords").map(SpaceListedRecord.init(json:)), cursor: json.nextCursor)
    }
}

/// Someone a space's owner lets in, and what they may do there.
public struct SpaceMember: Sendable, Hashable, Codable {
    public var did: String
    public var read: Bool
    public var write: Bool

    public init(did: String, read: Bool, write: Bool) {
        self.did = did
        self.read = read
        self.write = write
    }

    init?(json: JSONValue) {
        guard let o = json.objectValue, let did = o["did"]?.stringValue else { return nil }
        self.init(did: did, read: jsTruthy(o["read"]), write: jsTruthy(o["write"]))
    }
}

extension JSONValue {
    /// An answer's array under `key`; `[]` when it is `null`, nil when there is none.
    func rows(_ key: String) -> [JSONValue]? {
        guard let value = objectValue?[key] else { return nil }
        return value.isNull ? [] : value.arrayValue
    }

    /// One page's rows; throws when the answer isn't a page.
    func page(_ key: String, of method: String) throws -> [JSONValue] {
        guard let rows = rows(key) else { throw Self.unanswered(method) }
        return rows
    }

    /// A read's answer as the object it should be.
    func answered(_ method: String) throws -> JSONObject {
        guard let objectValue else { throw Self.unanswered(method) }
        return objectValue
    }

    /// `getRecord`'s answer. A record that isn't there is refused as such, so
    /// one without its value was not read, and must not be written over.
    func record() throws -> JSONObject {
        let o = try answered("getRecord")
        guard o["value"]?.objectValue != nil else { throw Self.unanswered("getRecord") }
        return o
    }

    static func unanswered(_ method: String) -> XRPCError {
        XRPCError(status: nil, code: nil, message: "\(method) wasn't answered")
    }

    /// An answer's `cursor` as it is sent back; nil on the last page, when it
    /// is missing or empty (the web pages `while (cursor)`).
    var nextCursor: String? {
        objectValue?["cursor"].flatMap { jsTruthy($0) ? jsString($0) : nil }
    }
}

/// Reads a listing to its end: `page` asks from a cursor, nil for the first
/// page, and answers the next one, nil when it was the last or when it has read
/// enough. A host whose cursors go in a circle would be read for ever, the same
/// records counted again each time round, so a cursor seen before fails the read.
func eachCursor(_ page: (String?) async throws -> String?) async throws {
    var seen: Set<String> = []
    var cursor: String?
    repeat {
        cursor = try await page(cursor)
        if let cursor, !seen.insert(cursor).inserted {
            throw XRPCError(status: nil, code: nil, message: "The list goes in a circle")
        }
    } while cursor != nil
}
