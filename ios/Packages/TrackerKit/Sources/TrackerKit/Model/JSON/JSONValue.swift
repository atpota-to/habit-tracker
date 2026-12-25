// The storage of every record (docs/ios/port/01-model.md §0 fact 1, §4.2;
// 00-conventions §3.1). The web treats a record value as an open JSON object
// (`{ ...cur.value, ...fields }`, `delete record.x`), so the port keeps each
// one as a raw `JSONObject` and reads it through lenses (Model/Lens/): keys the
// port doesn't know, unknown enum strings, mistyped values and explicit nulls
// all survive a read-modify-write.
//
// Numbers: atproto has no floats, so an integer is `.int`: an integer literal
// in `Int` range exactly, and any other integral value up to 2^53 in
// magnitude (a foreign `1.0` reads as `.int(1)` and writes back as `1`).
// `.double` is the rest: a fraction, a magnitude past `Int`, and an integral
// value past 2^53 that was not an integer literal (`1.152921504606847e18`, or
// a `Double` computed in Swift), which JS prints with its shortest digits
// (`1152921504606847000`) where `Int` would print the binary's
// (`1152921504606846976`).
// `JSONObject` is unordered; the three paths that need the JS key order use
// `OrderedJSON` (00 §3.1b).

import Foundation

/// A record value, or any JSON object. Unordered: JS key order is
/// `OrderedJSON`'s job.
public typealias JSONObject = [String: JSONValue]

/// One JSON value. `.int` is an integer literal in `Int` range, or another
/// integral value up to 2^53 in magnitude; `.double` the rest (a fraction, a
/// magnitude past `Int`, an integral value past 2^53 that was not an integer
/// literal).
public enum JSONValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)
}

// MARK: - Codable

extension JSONValue: Codable {
    /// 01 §4.2's order: nil, Bool, Int, Double, String, array, object.
    /// `JSONDecoder` never reads `0`/`1` as a Bool, and reads an integral
    /// number with a fraction or exponent (`1.0`, `1e2`) as an `Int`, so a
    /// foreign `1.0` is `.int(1)`. Its `Int` also takes a fraction from 2^52
    /// up and truncates it (`9007199254740993.5` → `…993`), so an `Int` is kept
    /// only when the literal's exact value (its `Decimal`) is that integer;
    /// any other number is its `Double`, `.int` when integral up to 2^53
    /// (`safeInt`), as `TrackerJSON.decode` and JS read it. A number past
    /// `Int` is `.double`. Where this path still differs from
    /// `TrackerJSON.decode`: JSONCoding.swift's header.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let v = try? c.decode(Bool.self) { self = .bool(v); return }
        if let v = try? c.decode(Int.self) {
            // No Decimal (an exponent past its range, `1e-400`): the Int is
            // what the Double would give, 0.
            let exact = (try? c.decode(Decimal.self)).map { $0 == Decimal(v) } ?? true
            if exact { self = .int(v); return }
        }
        if let v = try? c.decode(Double.self) { self = JSONValue.safeInt(v).map(JSONValue.int) ?? .double(v); return }
        if let v = try? c.decode(String.self) { self = .string(v); return }
        if let v = try? c.decode([JSONValue].self) { self = .array(v); return }
        if let v = try? c.decode(JSONObject.self) { self = .object(v); return }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a JSON value")
    }

    /// A `.double` is written as the number JS holds: an integral one in
    /// `Int` range as its exact integer (`5.0` → `5`, `-0.0` → `0`, as
    /// `JSON.stringify` prints them up to 2^53; past it JS prints its
    /// shortest digits, `2^60` → `1152921504606847000`, the same number, and
    /// the exact integer reads back with the same `intValue`), a non-finite
    /// one as `null` (`JSON.stringify(Infinity)`). The rest goes through the
    /// encoder's own number format, which can differ from the JS's in
    /// exponent spelling only (`1e-07` for `1e-7`, `1e+20` for
    /// `100000000000000000000`): the same number either way. This is the
    /// snapshot's path; `TrackerJSON.encode` prints the JS's bytes exactly.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .double(let v):
            if !v.isFinite {
                try c.encodeNil()
            } else if let i = JSONValue.exactInt(v) {
                try c.encode(i)
            } else {
                try c.encode(v)
            }
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }

    /// `d` as an `Int` when it is integral and inside `Int`'s range
    /// (-2^63 ≤ d < 2^63); `-0.0` is 0. Only the Codable writer uses it.
    static func exactInt(_ d: Double) -> Int? {
        guard d.isFinite, d.rounded(.towardZero) == d, d >= -0x1p63, d < 0x1p63 else { return nil }
        return Int(d)
    }

    /// `d` as an `Int` when it is integral and |d| ≤ 2^53, the range where
    /// `String(Int(d))` is the text JS prints for `d` (past it `Number#toString`
    /// prints the shortest digits: `1152921504606847000` for 2^60); `-0.0` is
    /// 0. What a number that is not an integer literal becomes `.int` by.
    static func safeInt(_ d: Double) -> Int? {
        guard d.isFinite, d.rounded(.towardZero) == d, d.magnitude <= 0x1p53 else { return nil }
        return Int(d)
    }
}

// MARK: - Literals

// NOT ExpressibleByNilLiteral: in a patch or a JSONObject literal `nil` would
// silently become `.null`. Write `.null`.
extension JSONValue: ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
    ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(integerLiteral value: Int) { self = .int(value) }
    /// A float literal is `.double` as written: `1.0` is `.double(1.0)`, which
    /// is not equal to `.int(1)` (what a decoded `1.0` becomes).
    public init(floatLiteral value: Double) { self = .double(value) }
    public init(stringLiteral value: String) { self = .string(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    /// A repeated key keeps the last value, as a JS object literal does.
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(JSONObject(elements, uniquingKeysWith: { _, last in last }))
    }
}

// MARK: - Accessors

public extension JSONValue {
    /// The string of a `.string`; nil for anything else (never stringifies).
    var stringValue: String? { if case .string(let s) = self { s } else { nil } }
    /// The value of a `.bool`; nil for anything else (no JS truthiness: that
    /// is `jsTruthy`).
    var boolValue: Bool? { if case .bool(let b) = self { b } else { nil } }
    /// An `.int`, or a `.double` that is integral and inside `Int` range
    /// (`abs < 9.2e18`). Never parses a string.
    var intValue: Int? {
        switch self {
        case .int(let i): i
        case .double(let d) where d.rounded(.towardZero) == d && abs(d) < 9.2e18: Int(d)
        default: nil
        }
    }
    /// A number of either kind as a `Double`; nil for anything else.
    var doubleValue: Double? {
        switch self {
        case .int(let i): Double(i)
        case .double(let d): d
        default: nil
        }
    }
    /// The elements of an `.array`; nil for anything else.
    var arrayValue: [JSONValue]? { if case .array(let a) = self { a } else { nil } }
    /// The members of an `.object`; nil for anything else.
    var objectValue: JSONObject? { if case .object(let o) = self { o } else { nil } }
    /// JSON `null` (not an absent key: that is a nil `JSONValue?`).
    var isNull: Bool { self == .null }

    /// Are there more than `levels` lists and objects inside one another here?
    func nests(past levels: Int) -> Bool {
        switch self {
        case .array(let a): levels <= 0 || a.contains { $0.nests(past: levels - 1) }
        case .object(let o): levels <= 0 || o.values.contains { $0.nests(past: levels - 1) }
        default: false
        }
    }
}
