// The JS `fields` argument of an update or a create (docs/ios/port/
// 00-conventions.md §3.4; 01-model.md §4.3): keys to set and keys to remove.
// A removal is JS `{ key: undefined }` or `delete`; a set value may be JSON
// `null`, which is kept as null. `applied(to:)` is JS `{ ...raw, ...fields }`,
// shallow: a nested object is replaced whole, never merged.

import Foundation

/// One change: set the key to a value (`.null` included), or remove it.
public enum PatchValue: Sendable, Hashable {
    case set(JSONValue)
    /// JS `undefined` / `delete`.
    case remove
}

public struct RecordPatch: Sendable, Hashable, ExpressibleByDictionaryLiteral {
    public private(set) var changes: [String: PatchValue]

    public init() { changes = [:] }

    /// `values` set (each as given, `.null` kept), then every key in
    /// `removing` removed (a key in both is removed). `values` defaults to
    /// empty so `RecordPatch(removing: ["goal"])` reads as it says.
    public init(_ values: JSONObject = [:], removing: Set<String> = []) {
        var changes = values.mapValues(PatchValue.set)
        for key in removing { changes[key] = .remove }
        self.changes = changes
    }

    /// `["goal": .remove, "name": .set("Run")]`. A repeated key keeps the last.
    public init(dictionaryLiteral elements: (String, PatchValue)...) {
        changes = [String: PatchValue](elements, uniquingKeysWith: { _, last in last })
    }

    /// The `.set` entries.
    public var values: JSONObject {
        changes.compactMapValues { if case .set(let v) = $0 { v } else { nil } }
    }

    /// The keys to remove.
    public var removed: Set<String> {
        Set(changes.compactMap { $0.value == .remove ? $0.key : nil })
    }

    /// The change for `key`; setting nil drops the key from the patch (it is
    /// then left alone, not removed).
    public subscript(key: String) -> PatchValue? {
        get { changes[key] }
        set { changes[key] = newValue }
    }

    /// Sets `key` to `value`'s JSON; nil removes the key (JS `undefined`).
    public mutating func set<T: JSONConvertible>(_ key: String, _ value: T?) {
        changes[key] = value.map { .set($0.json) } ?? .remove
    }

    /// Sets explicit JSON, `.null` included (kept as null); nil removes.
    public mutating func setJSON(_ key: String, _ value: JSONValue?) {
        changes[key] = value.map(PatchValue.set) ?? .remove
    }

    /// Removes `key` (JS `{ key: undefined }`).
    public mutating func remove(_ key: String) { changes[key] = .remove }

    /// JS `key in fields`: true for a set or a removal.
    public func touches(_ key: String) -> Bool { changes[key] != nil }

    public var isEmpty: Bool { changes.isEmpty }

    /// JS `{ ...raw, ...fields }`, shallow: each set replaces its key whole,
    /// each removal deletes it.
    public func applied(to raw: JSONObject) -> JSONObject {
        var next = raw
        for (key, change) in changes {
            switch change {
            case .set(let v): next[key] = v
            case .remove: next.removeValue(forKey: key)
            }
        }
        return next
    }
}
