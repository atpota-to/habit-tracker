// The small per-device values (docs/ios/port/00-conventions.md §3.9;
// 02-store.md §3.6): what the web keeps in `localStorage`, under the same
// keys (`tracker-checkin-device-<did>`, `tracker-share-<did>`, …) and in the
// same text (a JSON string, `"0"`, stringified milliseconds). The snapshot
// and the outbox are files, never here (`StoreFiles`).
//
// Reads and writes are synchronous and never throw: as with `localStorage`
// behind the web's `try { … } catch {}`, a value that can't be kept is a
// value the next launch doesn't have.

import Foundation
import Synchronization

/// A string-keyed store of small values. Keys are the web's localStorage keys.
public protocol KeyValueStore: Sendable {
    /// `localStorage.getItem(key)`: nil when absent.
    func string(forKey key: String) -> String?
    /// `localStorage.setItem(key, value)`; nil is `removeItem(key)`.
    func setString(_ value: String?, forKey key: String)
    func data(forKey key: String) -> Data?
    /// nil removes the key.
    func setData(_ value: Data?, forKey key: String)
    /// Removes every key that starts with `prefix` (compared by code units).
    func removeAll(withPrefix prefix: String)
    /// Every key held that starts with `prefix` (compared by code units), in
    /// no order.
    func keys(withPrefix prefix: String) -> [String]
}

/// `UserDefaults`: the App Group's suite in the app, so the widget and the
/// intents read the same values.
///
/// `@unchecked Sendable`: its one stored property is a `UserDefaults`, which
/// Apple documents as thread-safe; nothing else is kept (00 §6.1).
public final class UserDefaultsKeyValueStore: KeyValueStore, @unchecked Sendable {
    private let defaults: UserDefaults

    /// The suite named `suiteName`. nil, and a name `UserDefaults` refuses
    /// (the app's own bundle id, the global domain), is `UserDefaults.standard`.
    public init(suiteName: String?) {
        defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    public func setString(_ value: String?, forKey key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    public func data(forKey key: String) -> Data? {
        defaults.data(forKey: key)
    }

    public func setData(_ value: Data?, forKey key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    /// `dictionaryRepresentation()` also lists the system's own domains;
    /// removing one of their keys from this suite changes nothing there.
    public func removeAll(withPrefix prefix: String) {
        for key in keys(withPrefix: prefix) { defaults.removeObject(forKey: key) }
    }

    public func keys(withPrefix prefix: String) -> [String] {
        defaults.dictionaryRepresentation().keys.filter { $0.utf8.starts(with: prefix.utf8) }
    }
}

/// An in-memory store for tests and previews. A key holds a string or data,
/// never both, as `UserDefaults` does.
public final class MemoryKeyValueStore: KeyValueStore {
    private enum Value: Sendable {
        case string(String)
        case data(Data)
    }

    private let values = Mutex<[String: Value]>([:])

    public init() {}

    public func string(forKey key: String) -> String? {
        values.withLock { if case .string(let s)? = $0[key] { s } else { nil } }
    }

    public func setString(_ value: String?, forKey key: String) {
        values.withLock { $0[key] = value.map(Value.string) }
    }

    public func data(forKey key: String) -> Data? {
        values.withLock { if case .data(let d)? = $0[key] { d } else { nil } }
    }

    public func setData(_ value: Data?, forKey key: String) {
        values.withLock { $0[key] = value.map(Value.data) }
    }

    public func removeAll(withPrefix prefix: String) {
        values.withLock { all in
            all = all.filter { !$0.key.utf8.starts(with: prefix.utf8) }
        }
    }

    public func keys(withPrefix prefix: String) -> [String] {
        values.withLock { $0.keys.filter { $0.utf8.starts(with: prefix.utf8) } }
    }

    /// Every key held, sorted: what a test asks after a sign-out.
    public var keys: [String] {
        values.withLock { $0.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) } }
    }
}
