// Net/BFF/AtprotoOutputs.swift (owner 03; docs/ios/port/03-services.md §3.5,
// §2.4.5): what the repo and space calls answer, as much of it as the app
// reads. A field an answer lacks is nil (the web's `res?.data?.uri || …`), so
// a host that leaves one out never fails a write that went through.

import Foundation

/// `createRecord` and `putRecord`.
public struct WriteOutput: Sendable, Hashable {
    public var uri: String?
    public var cid: String?

    public init(uri: String? = nil, cid: String? = nil) {
        self.uri = uri
        self.cid = cid
    }

    init(json: JSONValue) {
        self.init(uri: json.objectValue?["uri"]?.stringValue, cid: json.objectValue?["cid"]?.stringValue)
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

    init(json: JSONValue) {
        let o = json.objectValue
        self.init(uri: o?["uri"]?.stringValue, cid: o?["cid"]?.stringValue, value: o?["value"]?.objectValue)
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

    /// nil for a row with no address or no record in it: nothing could name or read it.
    init?(json: JSONValue) {
        guard let o = json.objectValue, let uri = o["uri"]?.stringValue, let value = o["value"]?.objectValue else { return nil }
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

    init(json: JSONValue) {
        self.init(records: json.rows("records").compactMap(ListedRecord.init(json:)), cursor: json.nextCursor)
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

    init?(json: JSONValue) {
        guard let o = json.objectValue, let rkey = o["rkey"]?.stringValue else { return nil }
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

    init(json: JSONValue) {
        self.init(records: json.rows("records").compactMap(SpaceListedRecord.init(json:)), cursor: json.nextCursor)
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
    /// An answer's array under `key`; `[]` when it has none.
    func rows(_ key: String) -> [JSONValue] {
        objectValue?[key]?.arrayValue ?? []
    }

    /// An answer's `cursor`; nil when missing or empty (the web pages `while (cursor)`).
    var nextCursor: String? {
        objectValue?["cursor"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }
}
