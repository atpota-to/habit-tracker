import Foundation
import Synchronization

// The device's small key-value storage: the web's localStorage (00 §3.9,
// 02 §3.6). Keys are the web's localStorage keys as they are.
//
// For now this file holds only the protocol and the in-memory store, which
// Phase 2's utils take (04's `ClockMemory`) and their tests use (unit 2w).
// K3.3 adds `UserDefaultsKeyValueStore`, the store over the App Group's
// defaults.

/// A string or some bytes under a key. A key holds one value: setting
/// either kind replaces what was there, and reading the other kind back
/// gives nil, as `UserDefaults` does.
public protocol KeyValueStore: Sendable {
    func string(forKey key: String) -> String?
    /// A nil value removes the key.
    func setString(_ value: String?, forKey key: String)
    func data(forKey key: String) -> Data?
    /// A nil value removes the key.
    func setData(_ value: Data?, forKey key: String)
    /// Removes every key that starts with `prefix`: an account's keys when
    /// it signs out.
    func removeAll(withPrefix prefix: String)
}

/// A `KeyValueStore` that keeps everything in memory, for tests and
/// previews. Safe to share between tasks.
public final class MemoryKeyValueStore: KeyValueStore {
    private enum Value {
        case string(String)
        case data(Data)
    }

    private let values = Mutex<[String: Value]>([:])

    public init() {}

    public func string(forKey key: String) -> String? {
        values.withLock { held in
            if case .string(let value)? = held[key] { value } else { nil }
        }
    }

    public func setString(_ value: String?, forKey key: String) {
        values.withLock { $0[key] = value.map(Value.string) }
    }

    public func data(forKey key: String) -> Data? {
        values.withLock { held in
            if case .data(let value)? = held[key] { value } else { nil }
        }
    }

    public func setData(_ value: Data?, forKey key: String) {
        values.withLock { $0[key] = value.map(Value.data) }
    }

    public func removeAll(withPrefix prefix: String) {
        values.withLock { held in
            for key in held.keys where key.hasPrefix(prefix) { held[key] = nil }
        }
    }
}
