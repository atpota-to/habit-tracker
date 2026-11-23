// The raw JSON every record is stored as (00 §3.1, 01 §4.2).
//
// A record is kept as the JSON it was read as, so a key or a value this app
// does not know survives a read, an edit and a write (01 §0 fact 1). The
// typed views over it are the lenses (`Model/Lens/`); the JS coercions over
// these values are `Util/Core/JSCoercion.swift`.
//
// There are two ways in from JSON text, and they build the same value:
// - `TrackerJSON.decode(_:)` (`JSONCoding.swift`) reads a whole document in
//   one pass. Use it wherever the text becomes a `JSONValue`.
// - `init(from:)` below is the `Codable` way, for a `JSONValue` inside
//   another `Codable` type. It costs about ten times as much (48 ms against
//   5 ms for a 736 KB snapshot, in release on Linux), because a `Decoder`
//   can only be asked for a value kind by kind.
// Both make a number `.int` unless it has a fraction or is past `Int`; the
// rules are at the top of `JSONCoding.swift`. And both stop at the same
// depth, `TrackerJSON.maxDepth`.

/// A record's value, or any object inside one: an unordered JSON object.
/// The paths that depend on key order use `OrderedJSON` (00 §3.1b).
///
/// Its keys are Swift strings, and two of those are equal when they are
/// canonically equivalent: `"é"` and `"e"` + U+0301, or `"K"` and the Kelvin
/// sign, are one key here, where JS, which compares code units, has two
/// (01 §3.12). So an object that holds such a pair loses one of the two on
/// the way in, and a patch that names one spelling sets or removes the
/// other. This is the one place where what a record holds is not kept. A
/// record's own keys are ASCII, and a key on its own comes back in the
/// spelling it was read in.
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
    /// How an integer is told from a float: the decoder is asked for an
    /// `Int` first, and a decoder gives one only for a number that is whole
    /// and inside `Int`, read from its digits. Only when it refuses is the
    /// number read as a `Double`. No number passes through a type that
    /// forgets which it was (`NSNumber`).
    ///
    /// A number is an `.int` when it is whole and inside `Int`, however it
    /// was written (`1.0`, `1e2`): the same atproto value. That is settled
    /// here, so it does not rest on the decoder giving an `Int` for `1.0`.
    ///
    /// A list or an object inside `TrackerJSON.maxDepth` others is refused,
    /// as `TrackerJSON.decode` refuses it. A decoder comes back into this
    /// initializer once for each level, through several frames of its own,
    /// and a `JSONDecoder` lets 512 levels through: more stack than a
    /// thread of an iPhone has. The depth is the decoder's `codingPath`, so
    /// it counts from the top of the document, the types around this value
    /// included.
    ///
    /// - Throws: `DecodingError.dataCorrupted` for a value nested too deep,
    ///   or one that is no JSON value. What is wrong inside a list or an
    ///   object is thrown as it is, with the path to it.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
            return
        }
        if let value = try? container.decode(String.self) {
            self = .string(value)
            return
        }

        let mayNest = decoder.codingPath.count < TrackerJSON.maxDepth
        // What went wrong inside a list or an object, when it was one.
        var inside: (any Error)?
        if mayNest, let value = Self.nested(JSONObject.self, in: container, &inside) {
            self = .object(value)
        } else if let value = Self.boolOrNumber(in: container) {
            self = value
        } else if mayNest, let value = Self.nested([JSONValue].self, in: container, &inside) {
            self = .array(value)
        } else if let inside {
            throw inside
        } else if mayNest {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a JSON value")
        } else {
            // Not null, a string, a Bool or a number: a list or an object.
            throw DecodingError.dataCorruptedError(in: container, debugDescription: TrackerJSON.tooDeep)
        }
    }

    /// The list or the object in `container`, or nil when there is none
    /// (a `typeMismatch`). Anything else thrown comes from a value inside
    /// it, and is kept in `inside` for the caller to throw.
    ///
    /// The decoder comes back into `init(from:)` from inside this call, so
    /// it and the initializer are kept small: their frames are on the stack
    /// once for every level.
    private static func nested<T: Decodable>(
        _ type: T.Type, in container: any SingleValueDecodingContainer, _ inside: inout (any Error)?
    ) -> T? {
        do {
            return try container.decode(type)
        } catch DecodingError.typeMismatch {
            return nil
        } catch {
            inside = inside ?? error
            return nil
        }
    }

    private static func boolOrNumber(in container: any SingleValueDecodingContainer) -> JSONValue? {
        if let value = try? container.decode(Bool.self) { return .bool(value) }
        if let value = try? container.decode(Int.self) { return .int(value) }
        if let value = try? container.decode(Double.self) { return Int(exactly: value).map(JSONValue.int) ?? .double(value) }
        return nil
    }

    /// An `.int` is handed to the encoder as an `Int`, so it is written as
    /// its digits, and a `.double` as a `Double`. NaN and the infinities are
    /// written as `null`, as `JSON.stringify` writes them: JSON has no
    /// spelling for them, and `JSONEncoder` would throw, taking the whole
    /// record (or the snapshot it is in) with it.
    ///
    /// - Throws: `EncodingError.invalidValue` for a list or an object inside
    ///   `TrackerJSON.maxDepth` others, counted from the top of the document
    ///   (the encoder's `codingPath`). Only a value built in code is that
    ///   deep, or one read near the limit and put inside something else,
    ///   and no reader of this package would read the text back.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value):
            if value.isFinite { try container.encode(value) } else { try container.encodeNil() }
        case .string(let value): try container.encode(value)
        case .array(let value):
            try Self.checkDepth(of: encoder)
            try container.encode(value)
        case .object(let value):
            try Self.checkDepth(of: encoder)
            try container.encode(value)
        }
    }

    private static func checkDepth(of encoder: any Encoder) throws {
        let path = encoder.codingPath
        guard path.count < TrackerJSON.maxDepth else {
            // The error holds a few words in place of the value: printing
            // a value that deep is one more way down the stack.
            throw EncodingError.invalidValue(
                "a list or an object", EncodingError.Context(codingPath: path, debugDescription: TrackerJSON.tooDeep))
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
    /// A whole number inside `Int` is an `.int`, as it is by every other
    /// way in (`Double.json`, both readers): `2.0` is `.int(2)`, so a value
    /// written in code equals the same value once it is read back.
    public init(floatLiteral value: Double) {
        self = value.json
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
