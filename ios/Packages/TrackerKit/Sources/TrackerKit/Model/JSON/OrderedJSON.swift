// JSON with the order of an object's keys kept (00 §3.1b, C-33).
//
// A record's value is a `JSONObject`, a dictionary with no order, and for
// almost everything that is right: the PDS stores DAG-CBOR and no reader
// looks at order. Three outputs of the web app do depend on it, because the
// JS walks an object's keys in the order the engine lists them:
// `connection.js#flattenPaths` over a sample record (05 OQ8), and the two
// exports written with `JSON.stringify(v, null, 2)` (05 §2.23, 12 §13).
// Those use this type.

import Foundation

/// One JSON value whose objects are lists of members, in order.
public enum OrderedJSON: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([OrderedJSON])
    case object([Member])

    /// One `key: value` of an object.
    public struct Member: Sendable, Hashable {
        public var key: String
        public var value: OrderedJSON

        public init(_ key: String, _ value: OrderedJSON) {
            self.key = key
            self.value = value
        }
    }

    /// The value a JSON text spells (RFC 8259, UTF-8), each object's members
    /// in the order JS lists them after `JSON.parse`.
    ///
    /// That is not the order of the text. Keys that are array indexes (`"0"`
    /// to `"4294967294"`, written the one way a number is written, so not
    /// `"01"`) come first, in number order; then every other key in the
    /// order it first appears. A key written twice keeps its first place and
    /// takes its last value, so no key is there twice. Two keys are the same
    /// when their code units are (`"é"` and `"e"` + U+0301 are two keys, as
    /// in JS).
    ///
    /// Numbers, strings and what is refused are as `TrackerJSON.decode` has
    /// them, which reads the same text into a `JSONValue`.
    ///
    /// - Throws: `JSONSyntaxError` when the text is not JSON.
    public static func parse(_ data: Data) throws -> OrderedJSON {
        try JSONReader<OrderedJSON>.read(data)
    }

    /// The value with an order given to each object: array-index keys in
    /// number order, then the other keys by UTF-16 code unit, which is how
    /// `Object.keys(o).sort()` sorts them. The same value always gets the
    /// same order.
    public init(_ value: JSONValue) {
        switch value {
        case .null: self = .null
        case .bool(let flag): self = .bool(flag)
        case .int(let number): self = .int(number)
        case .double(let number): self = .double(number)
        case .string(let text): self = .string(text)
        case .array(let items): self = .array(items.map { OrderedJSON($0) })
        case .object(let members):
            self = .object(
                members.sorted { Self.keyPrecedes($0.key, $1.key) }.map { Member($0.key, OrderedJSON($0.value)) })
        }
    }

    /// The same value with the order dropped. A key that is in an object
    /// twice keeps the value of its last member.
    ///
    /// A list built by hand can hold a key twice, and so can one `parse`
    /// made: two keys that differ in code units and are one `String` to
    /// Swift (`"é"` and `"e"` + U+0301) are two members there and one key of
    /// a `JSONObject`. The members are in JS's order, not the text's, so
    /// for a text that writes such a pair more than once the value kept
    /// here need not be the one `TrackerJSON.decode` keeps, which is the
    /// one written last.
    public var json: JSONValue {
        switch self {
        case .null: return .null
        case .bool(let flag): return .bool(flag)
        case .int(let number): return .int(number)
        case .double(let number): return .double(number)
        case .string(let text): return .string(text)
        case .array(let items): return .array(items.map(\.json))
        case .object(let members):
            var object = JSONObject(minimumCapacity: members.count)
            for member in members { object[member.key] = member.value.json }
            return .object(object)
        }
    }

    /// `JSON.stringify(value, null, indent)`: the members in the order they
    /// are in.
    ///
    /// `indent` is the spaces of one level, held to 0...10 as JS holds it.
    /// With 0 the text has no spaces or line breaks at all; otherwise each
    /// item and member is on its own line, with `": "` after a key, and an
    /// empty list or object is `[]` or `{}`.
    ///
    /// A number is written as JS writes it (`jsNumberString`): `1e+21`,
    /// `1e-7`, and `null` for NaN and the infinities. JS holds every number
    /// as a double, so an `.int` past 2^53 is written as the nearest double
    /// (`9007199254740993` comes out `9007199254740992`), which is the text
    /// the web app's export has for the same record. `TrackerJSON.encode`
    /// keeps every digit.
    ///
    /// A string has `"` and `\` escaped and the characters below U+0020 as
    /// `\b`, `\t`, `\n`, `\f`, `\r` or `\u00xx`. `/` is not escaped, and
    /// what is past ASCII is written as it is.
    public func stringify(indent: Int = 0) -> String {
        var writer = JSONWriter()
        writer.write(self, gap: min(max(indent, 0), 10))
        return String(decoding: writer.bytes, as: UTF8.self)
    }
}

// MARK: - The order of keys

extension OrderedJSON {
    /// The number a key is when JS treats it as an array index: `"0"` to
    /// `"4294967294"` (2^32 - 2) in ASCII digits with no zero in front.
    static func arrayIndex(_ key: String) -> UInt32? {
        let utf8 = key.utf8
        guard let first = utf8.first, first >= UInt8(ascii: "0"), first <= UInt8(ascii: "9") else { return nil }
        let count = utf8.count
        guard count <= 10, first != UInt8(ascii: "0") || count == 1 else { return nil }
        var value: UInt64 = 0
        for byte in utf8 {
            guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else { return nil }
            value = value * 10 + UInt64(byte - UInt8(ascii: "0"))
        }
        return value <= 4_294_967_294 ? UInt32(value) : nil
    }

    /// Whether key `a` is written before key `b` when the keys have no
    /// order of their own: array indexes first, by number, then the rest by
    /// UTF-16 code unit.
    static func keyPrecedes(_ a: String, _ b: String) -> Bool {
        switch (arrayIndex(a), arrayIndex(b)) {
        case let (a?, b?): a < b
        case (_?, nil): true
        case (nil, _?): false
        case (nil, nil): a.utf16.lexicographicallyPrecedes(b.utf16)
        }
    }
}

// MARK: - Reading

extension OrderedJSON: JSONTree {
    /// An object while the reader is inside it: its members in the order
    /// the text first names each key.
    struct OpenObject {
        /// Up to this many members a new key is looked for by walking the
        /// list; past it, in `places`.
        static var walkLimit: Int { 16 }

        var members: [Member] = []
        var hasArrayIndex = false
        /// Where each key is in `members`, once there are more than
        /// `walkLimit` of them.
        var places: [ExactKey: Int] = [:]

        func place(of key: String) -> Int? {
            if members.count <= Self.walkLimit {
                return members.firstIndex { JSText.utf8Equal($0.key, key) }
            }
            return places[ExactKey(key)]
        }

        mutating func append(_ member: Member) {
            members.append(member)
            if members.count == Self.walkLimit + 1 {
                for (place, member) in members.enumerated() { places[ExactKey(member.key)] = place }
            } else if members.count > Self.walkLimit {
                places[ExactKey(member.key)] = members.count - 1
            }
        }
    }

    /// A key as JS compares keys: by code unit. Swift's `==` on a `String`
    /// calls `"é"` and `"e"` + U+0301 equal.
    struct ExactKey: Hashable {
        let key: String

        init(_ key: String) {
            self.key = key
        }

        static func == (a: ExactKey, b: ExactKey) -> Bool {
            JSText.utf8Equal(a.key, b.key)
        }

        func hash(into hasher: inout Hasher) {
            var key = key
            key.withUTF8 { hasher.combine(bytes: UnsafeRawBufferPointer($0)) }
        }
    }

    static func noMembers() -> OpenObject {
        OpenObject()
    }

    static func add(_ key: String, _ value: OrderedJSON, to object: inout OpenObject) {
        if let place = object.place(of: key) {
            object.members[place].value = value
            return
        }
        if !object.hasArrayIndex, arrayIndex(key) != nil { object.hasArrayIndex = true }
        object.append(Member(key, value))
    }

    static func object(closing object: OpenObject) -> OrderedJSON {
        guard object.hasArrayIndex else { return .object(object.members) }
        var indexed: [(index: UInt32, member: Member)] = []
        var named: [Member] = []
        for member in object.members {
            if let index = arrayIndex(member.key) {
                indexed.append((index, member))
            } else {
                named.append(member)
            }
        }
        // No two members share a key, so no two share an index.
        indexed.sort { $0.index < $1.index }
        return .object(indexed.map(\.member) + named)
    }
}
