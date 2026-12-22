// What 02's vectors share (docs/ios/port/02-store.md §5): `ME`, `NS`, its
// record URIs and ops, and Europe/London. A helper, not a suite.

import Foundation
@testable import TrackerKit

enum StoreVectors {
    static let me = "did:plc:me"
    static let ns = "to.atpota.tracker"
    static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    static let group = "at://did:plc:me/space/to.atpota.tracker.group/3kgrp"
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    /// A public record of `me`'s.
    static func uri(_ collection: String, _ rkey: String) -> String {
        "at://\(me)/\(ns).\(collection)/\(rkey)"
    }

    /// A record of `me`'s in a space.
    static func uri(in space: String, _ collection: String, _ rkey: String) -> String {
        "\(space)/\(me)/\(ns).\(collection)/\(rkey)"
    }

    /// A put.
    static func op(_ id: String, _ collection: String, _ rkey: String, _ record: JSONObject = [:],
                   space: String? = nil, ts: Int = 0, did: String = me) -> OutboxOp {
        OutboxOp(id: id, did: did, type: .put, collection: "\(ns).\(collection)", rkey: rkey, record: record,
                 space: space, ts: ts)
    }

    static func delete(_ id: String, _ collection: String, _ rkey: String, space: String? = nil,
                       ts: Int = 0) -> OutboxOp {
        OutboxOp(id: id, did: me, type: .delete, collection: "\(ns).\(collection)", rkey: rkey, space: space, ts: ts)
    }

    static func row(_ collection: String, _ rkey: String, cid: String? = nil, uri given: String? = nil,
                    space: String? = nil, _ value: JSONObject = [:]) -> RepoRecord {
        RepoRecord(uri: given ?? space.map { uri(in: $0, collection, rkey) } ?? uri(collection, rkey), rkey: rkey,
                   cid: cid, collection: "\(ns).\(collection)", space: space, value: value)
    }

    /// The parsed text, for a vector easier read as JSON.
    static func json(_ text: String) -> JSONValue {
        guard let value = try? TrackerJSON.decode(Data(text.utf8)) else { preconditionFailure("not JSON: \(text)") }
        return value
    }

    static func object(_ text: String) -> JSONObject {
        json(text).objectValue ?? [:]
    }
}
