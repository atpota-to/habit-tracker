// What a lens can read out of a record and write back into it (00 §3.2,
// 01 §4.3).
//
// Reading is lenient and never throws or traps: a value of the wrong kind
// reads as nil, which is what the web's guards (`typeof x === 'string'`,
// `Array.isArray`, `?.`) make of it. The value itself stays in the record
// until something writes over it.

/// A type with one JSON form.
public protocol JSONConvertible: Sendable {
    /// nil when `json` is not this type's kind of value. Never throws.
    init?(json: JSONValue)
    var json: JSONValue { get }
}

extension JSONValue: JSONConvertible {
    public init?(json: JSONValue) {
        self = json
    }

    public var json: JSONValue {
        self
    }
}

extension String: JSONConvertible {
    /// A `.string` only: a number is never read as its digits.
    public init?(json: JSONValue) {
        guard let value = json.stringValue else { return nil }
        self = value
    }

    public var json: JSONValue {
        .string(self)
    }
}

extension Bool: JSONConvertible {
    /// A `.bool` only. JS truthiness is `jsTruthy`, not this.
    public init?(json: JSONValue) {
        guard let value = json.boolValue else { return nil }
        self = value
    }

    public var json: JSONValue {
        .bool(self)
    }
}

extension Int: JSONConvertible {
    /// An `.int`, or a `.double` that is a whole number inside `Int`
    /// (`JSONValue.intValue`). `1.5`, NaN and `"2"` are nil.
    public init?(json: JSONValue) {
        guard let value = json.intValue else { return nil }
        self = value
    }

    public var json: JSONValue {
        .int(self)
    }
}

extension Double: JSONConvertible {
    /// An `.int` or a `.double` (`JSONValue.doubleValue`).
    public init?(json: JSONValue) {
        guard let value = json.doubleValue else { return nil }
        self = value
    }

    /// A whole number inside `Int` is written as `.int`, the case the same
    /// number has when it is read back from JSON, so a record built here
    /// equals its own reloaded copy. `-0` is `.int(0)`.
    public var json: JSONValue {
        Int(exactly: self).map(JSONValue.int) ?? .double(self)
    }
}

extension Array: JSONConvertible where Element: JSONConvertible {
    /// An `.array` only. Items that are not an `Element` are left out, as
    /// the web's normalizers leave them out (`members` and `vocabulary` keep
    /// their strings). Writing the list back through a typed setter
    /// therefore drops them from the record too.
    public init?(json: JSONValue) {
        guard let items = json.arrayValue else { return nil }
        self = items.compactMap { Element(json: $0) }
    }

    public var json: JSONValue {
        .array(map(\.json))
    }
}

/// A string enum that mirrors a lexicon `enum` or `knownValues`.
///
/// A raw value the enum does not know reads as nil through a typed getter
/// and stays in the record until a setter writes over it, which is how the
/// JS treats a string none of its switches name. `Codable` comes with it:
/// the standard library encodes a `String`-raw enum as its raw value, so a
/// `Codable` struct can store one (00 §3.2).
public protocol LexEnum: RawRepresentable, CaseIterable, Hashable, Sendable, Codable, JSONConvertible
    where RawValue == String {}

public extension LexEnum {
    init?(json: JSONValue) {
        guard let raw = json.stringValue else { return nil }
        self.init(rawValue: raw)
    }

    var json: JSONValue {
        .string(rawValue)
    }
}
