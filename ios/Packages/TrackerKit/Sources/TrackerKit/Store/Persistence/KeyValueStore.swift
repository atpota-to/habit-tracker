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
///
/// A key is its code units, as localStorage and `UserDefaults` hold one:
/// two spellings of one character (é composed and decomposed) are two
/// keys, and a prefix is read unit by unit, so CR starts CR LF. A store
/// never compares keys with `String`'s `==` or `hasPrefix`, which go by
/// characters and call those the same key and no prefix.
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

    /// A key as its UTF-8 bytes. Two Swift strings have the same bytes
    /// exactly when they have the same UTF-16 units, which is what the web
    /// compares, and one's bytes start the other's exactly when its units do.
    private typealias Key = [UInt8]

    private let values = Mutex<[Key: Value]>([:])

    public init() {}

    public func string(forKey key: String) -> String? {
        values.withLock { held in
            if case .string(let value)? = held[Key(key.utf8)] { value } else { nil }
        }
    }

    public func setString(_ value: String?, forKey key: String) {
        values.withLock { $0[Key(key.utf8)] = value.map(Value.string) }
    }

    public func data(forKey key: String) -> Data? {
        values.withLock { held in
            if case .data(let value)? = held[Key(key.utf8)] { value } else { nil }
        }
    }

    public func setData(_ value: Data?, forKey key: String) {
        values.withLock { $0[Key(key.utf8)] = value.map(Value.data) }
    }

    public func removeAll(withPrefix prefix: String) {
        let start = Key(prefix.utf8)
        values.withLock { held in
            held = held.filter { !$0.key.starts(with: start) }
        }
    }
}
