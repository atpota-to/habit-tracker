// The raw JSON every record is stored as (00 §3.1, 01 §4.2).
//
// K1.3 wrote this file, because `Scale.clamp` reads a tracker's `scale` as
// whatever JSON the record holds. It is the whole of this file as 00 §3.1
// declares it. The rest of `Model/JSON/` (`TrackerJSON`, `OrderedJSON`) is
// K1.2's; the JS coercions over these values are
// `Util/Core/JSCoercion.swift`.
//
// For K1.2: decoding through `Codable` costs about 2 microseconds a value
// (42 ms for a 736 KB snapshot of 20,000 values, in release on Linux), four
// times `JSONSerialization`, because `JSONDecoder` can only be asked kind by
// kind. Where a whole document becomes a `JSONValue` (`TrackerJSON.decode`),
// the parser `OrderedJSON.parse` needs can build it in one pass.

/// A record's value, or any object inside one: an unordered JSON object.
/// The paths that depend on key order use `OrderedJSON` (00 §3.1b).
public typealias JSONObject = [String: JSONValue]

/// One JSON value, kept as it was read so that a key or a value this app
/// does not know survives a read, an edit and a write (01 §0 fact 1).
public enum JSONValue: Sendable, Hashable, Codable {
    case null
    case bool(Bool)
    /// Every number a record of this app holds: atproto has no float type.
    case int(Int)
    /// A number with a fraction, or one outside `Int`: other apps' data only.
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)

    /// Tried in this order: null, String, object, Bool, Int, Double, array.
    ///
    /// A JSON value is one kind, and `JSONDecoder` reads no kind as another
    /// (`0` and `1` are never a Bool, `"2"` is never a number), so the order
    /// decides only what the tries cost: each one that fails builds a
    /// `DecodingError`. Strings and objects are most of a record and come
    /// first; the rest keep 01 §4.2's order.
    ///
    /// A number is an `.int` when it is whole and inside `Int`, however it
    /// was written (`1.0`, `1e2`): the same atproto value. That is settled
    /// here, so it does not rest on the decoder giving an `Int` for `1.0`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(JSONObject.self) {
            self = .object(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = Int(exactly: value).map(JSONValue.int) ?? .double(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a JSON value")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

// Literals, so a record can be written out in code. There is no nil literal
// on purpose: in an object literal `nil` would quietly become `null`. Write
// `.null`.

extension JSONValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }
}

extension JSONValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self = .int(value)
    }
}

extension JSONValue: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) {
        self = .double(value)
    }
}

extension JSONValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension JSONValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: JSONValue...) {
        self = .array(elements)
    }
}

extension JSONValue: ExpressibleByDictionaryLiteral {
    /// A key written twice keeps its last value, as a JS object literal does.
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}

public extension JSONValue {
    var stringValue: String? {
        if case .string(let value) = self { value } else { nil }
    }

    var boolValue: Bool? {
        if case .bool(let value) = self { value } else { nil }
    }

    /// An `.int`, or a `.double` that is a whole number inside `Int`'s
    /// range. A string is never parsed.
    var intValue: Int? {
        switch self {
        case .int(let value): value
        case .double(let value): Int(exactly: value)
        default: nil
        }
    }

    /// An `.int` or a `.double`, as a `Double`.
    var doubleValue: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value
        default: nil
        }
    }

    var arrayValue: [JSONValue]? {
        if case .array(let value) = self { value } else { nil }
    }

    var objectValue: JSONObject? {
        if case .object(let value) = self { value } else { nil }
    }

    var isNull: Bool {
        self == .null
    }
}
