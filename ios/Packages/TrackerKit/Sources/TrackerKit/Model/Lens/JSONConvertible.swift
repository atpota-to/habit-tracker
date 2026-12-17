// Typed, lenient reads of a `JSONValue` (docs/ios/port/00-conventions.md §3.2;
// 01-model.md §4.3). A conversion never throws: a wrong type reads as nil,
// which is what the JS guards (`Array.isArray`, `typeof x === 'string'`, `?.`)
// do with it.

import Foundation

/// A Swift value read from and written to one JSON value.
public protocol JSONConvertible: Sendable {
    /// nil = the value is absent or of the wrong type (never throws).
    init?(json: JSONValue)
    var json: JSONValue { get }
}

/// A string enum mirroring a lexicon `enum` or `knownValues`. An unknown raw
/// value reads as nil through the typed getter but stays in the record's
/// `raw` until a setter overwrites it. `Codable` (00 §3.2), so a `Codable`
/// struct or a route payload can store one.
public protocol LexEnum: RawRepresentable, CaseIterable, Hashable, Sendable, Codable, JSONConvertible
    where RawValue == String {}

public extension LexEnum {
    init?(json: JSONValue) {
        guard let s = json.stringValue else { return nil }
        self.init(rawValue: s)
    }
    var json: JSONValue { .string(rawValue) }
}

/// `.string` only (no `String(x)` coercion: that is `jsString`).
extension String: JSONConvertible {
    public init?(json: JSONValue) {
        guard case .string(let s) = json else { return nil }
        self = s
    }
    public var json: JSONValue { .string(self) }
}

/// `JSONValue.intValue`: an `.int`, or an integral `.double` inside `Int`.
extension Int: JSONConvertible {
    public init?(json: JSONValue) {
        guard let i = json.intValue else { return nil }
        self = i
    }
    public var json: JSONValue { .int(self) }
}

/// `JSONValue.doubleValue`: a number of either kind. Written back as `.int`
/// when integral up to 2^53 (atproto has no floats; `1.0` is `1`), as
/// `TrackerJSON.decode` reads the same number; past 2^53 it stays `.double`,
/// so `TrackerJSON.encode` prints JS's digits (`1152921504606847000` for 2^60).
extension Double: JSONConvertible {
    public init?(json: JSONValue) {
        guard let d = json.doubleValue else { return nil }
        self = d
    }
    public var json: JSONValue {
        if let i = JSONValue.safeInt(self) { return .int(i) }
        return .double(self)
    }
}

/// `.bool` only (no JS truthiness: that is `jsTruthy`).
extension Bool: JSONConvertible {
    public init?(json: JSONValue) {
        guard case .bool(let b) = json else { return nil }
        self = b
    }
    public var json: JSONValue { .bool(self) }
}

/// Identity: the raw value, whatever it is.
extension JSONValue: JSONConvertible {
    public init?(json: JSONValue) { self = json }
    public var json: JSONValue { self }
}

/// `.array` only; elements that fail to convert are dropped, so writing the
/// array back through a typed setter drops them too, as the JS normalizers do
/// (members and vocabulary filter out non-strings).
extension Array: JSONConvertible where Element: JSONConvertible {
    public init?(json: JSONValue) {
        guard case .array(let elements) = json else { return nil }
        self = elements.compactMap(Element.init(json:))
    }
    public var json: JSONValue { .array(map(\.json)) }
}
