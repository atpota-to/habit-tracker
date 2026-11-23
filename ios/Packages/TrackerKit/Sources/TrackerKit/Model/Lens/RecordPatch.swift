// The JS `fields` argument of every update: the keys to set and the keys to
// remove (00 §3.4, C-3; 01 §3.8, §4.3).
//
// In JS a patch is an object, and `{ goal: undefined }` removes `goal`:
// the spread keeps the key in memory and `JSON.stringify` drops it, so it
// is gone from the record that is written. `null` is a different thing, a
// real JSON value that is written. A dictionary of values cannot tell the
// two apart, so a removal is its own case here.

/// What a patch does to one key.
public enum PatchValue: Sendable, Hashable {
    /// The key takes this value. `.set(.null)` writes a JSON `null`.
    case set(JSONValue)
    /// The key is taken out of the record: the JS `undefined` and `delete`.
    case remove
}

// A value may be written as a literal, so `["theme": "dark", "goal": .remove]`
// reads as the JS object does (02 §5's vectors are written this way). As
// with `JSONValue`, there is no nil literal: write `.remove`, or
// `.set(.null)` for a JSON `null`.

extension PatchValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {
        self = .set(.bool(value))
    }
}

extension PatchValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self = .set(.int(value))
    }
}

extension PatchValue: ExpressibleByFloatLiteral {
    /// `.int` for a whole number inside `Int`, as a `JSONValue` literal is.
    public init(floatLiteral value: Double) {
        self = .set(value.json)
    }
}

extension PatchValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .set(.string(value))
    }
}

extension PatchValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: JSONValue...) {
        self = .set(.array(elements))
    }
}

extension PatchValue: ExpressibleByDictionaryLiteral {
    /// A key written twice keeps its last value, as a JS object literal does.
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .set(.object(Dictionary(elements, uniquingKeysWith: { _, last in last })))
    }
}

/// The changes one update makes to a record's top-level keys.
///
/// Applying it is shallow, like the JS spread: a value replaces the old one
/// whole, and a nested object is never merged into.
public struct RecordPatch: Sendable, Hashable, ExpressibleByDictionaryLiteral {
    /// What happens to each key the patch names.
    public private(set) var changes: [String: PatchValue]

    /// A patch that changes nothing.
    public init() {
        changes = [:]
    }

    /// Sets every key of `values` and removes every key in `removing`. A
    /// key in both is removed.
    public init(_ values: JSONObject, removing: Set<String> = []) {
        changes = values.mapValues { PatchValue.set($0) }
        for key in removing { changes[key] = .remove }
    }

    /// `["goal": .remove, "name": "Run"]`. A key written twice keeps its
    /// last entry, as a JS object literal does.
    public init(dictionaryLiteral elements: (String, PatchValue)...) {
        changes = Dictionary(elements, uniquingKeysWith: { _, last in last })
    }

    /// The keys the patch sets, with their values.
    public var values: JSONObject {
        changes.compactMapValues { change in
            if case .set(let value) = change { value } else { nil }
        }
    }

    /// The keys the patch removes.
    public var removed: Set<String> {
        Set(changes.compactMap { key, change in change == .remove ? key : nil })
    }

    /// What the patch does to `key`, or nil when it leaves the key alone.
    /// Setting nil takes the key out of the patch.
    public subscript(key: String) -> PatchValue? {
        get { changes[key] }
        set { changes[key] = newValue }
    }

    /// Sets `key`, or removes it from the record when `value` is nil: the JS
    /// `{ key: undefined }`.
    public mutating func set<T: JSONConvertible>(_ key: String, _ value: T?) {
        changes[key] = value.map { .set($0.json) } ?? .remove
    }

    /// Sets `key` to raw JSON, or removes it when `value` is nil. A `.null`
    /// is kept as a JSON `null`, which is not a removal.
    public mutating func setJSON(_ key: String, _ value: JSONValue?) {
        changes[key] = value.map { .set($0) } ?? .remove
    }

    /// Removes `key` from the record.
    public mutating func remove(_ key: String) {
        changes[key] = .remove
    }

    /// Whether the patch names the key at all, to set it or to remove it:
    /// JS `key in fields`.
    public func touches(_ key: String) -> Bool {
        changes[key] != nil
    }

    public var isEmpty: Bool {
        changes.isEmpty
    }

    /// JS `{ ...raw, ...fields }` as it is written: every set key replaced
    /// whole, every removed key gone, every other key as it was.
    ///
    /// A key is found as a `JSONObject` finds it: one spelled another way
    /// that is the same `String` to Swift is that key, where the JS spread
    /// adds a second one (01 §3.12).
    public func applied(to raw: JSONObject) -> JSONObject {
        var next = raw
        for (key, change) in changes {
            switch change {
            case .set(let value): next[key] = value
            case .remove: next.removeValue(forKey: key)
            }
        }
        return next
    }
}
