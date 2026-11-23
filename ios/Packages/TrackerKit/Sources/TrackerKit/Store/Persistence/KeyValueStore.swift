import Foundation
import Synchronization

// The device's small key-value storage: the web's localStorage (00 §3.9,
// 02 §3.6). Keys are the web's localStorage keys as they are.
//
// Two stores: `UserDefaultsKeyValueStore` over the App Group's defaults,
// which the app uses, and `MemoryKeyValueStore` for tests and previews.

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

/// A `KeyValueStore` over `UserDefaults`: the App Group's suite in the app
/// (`group.to.atpota.tracker`, 00 §2 "App Group defaults"), so a widget and
/// an intent read what the app wrote.
///
/// `UserDefaults` is safe to use from any thread, which is what makes this
/// class `Sendable`; the compiler cannot see it (00 §6.2).
///
/// On Apple platforms `UserDefaults` tells two keys apart by their code
/// units, as localStorage does. What it cannot do is list them that way:
/// its keys come as a Swift dictionary (`dictionaryRepresentation()`), in
/// which two spellings of one character are one key, so of two keys that
/// differ only in that the listing has one. `removeAll(withPrefix:)`
/// therefore lists again after each key it removes, and tries each listed
/// key's composed and decomposed spellings too. What is left out of its
/// reach: a key that is spelled a third way and is hidden behind a twin
/// the prefix does not start.
///
/// On Linux, where only the tests run, Foundation's own `UserDefaults`
/// compares its keys as Swift compares strings, so two such keys can be
/// one there (which of them, by how they hash). No key of the app comes
/// near either: each is ASCII, a constant or a constant and a DID.
public final class UserDefaultsKeyValueStore: KeyValueStore, @unchecked Sendable {
    private let defaults: UserDefaults

    /// The defaults of a suite, or the app's own for a nil name and for a
    /// name `UserDefaults` refuses (the app's bundle id, the global domain).
    public init(suiteName: String?) {
        defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    public func string(forKey key: String) -> String? {
        // Not `string(forKey:)`, which on Apple platforms reads a number as
        // its digits: a key that holds anything but a string has none.
        defaults.object(forKey: key) as? String
    }

    public func setString(_ value: String?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func data(forKey key: String) -> Data? {
        defaults.object(forKey: key) as? Data
    }

    public func setData(_ value: Data?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    public func removeAll(withPrefix prefix: String) {
        // The key's bytes, never `hasPrefix`, which goes by characters: to
        // it CR is no prefix of CR LF (00 §3.9).
        let start = Array(prefix.utf8)
        var removed: Set<[UInt8]> = []
        var foundOne = true
        // Until a listing has nothing new: removing a key lets the twin it
        // hid be listed. A key that cannot be removed (it is in another
        // domain of the defaults) is tried once.
        while foundOne {
            foundOne = false
            for listed in defaults.dictionaryRepresentation().keys {
                let spellings = [listed, listed.precomposedStringWithCanonicalMapping, listed.decomposedStringWithCanonicalMapping]
                for key in spellings {
                    let bytes = Array(key.utf8)
                    guard bytes.starts(with: start), !removed.contains(bytes), defaults.object(forKey: key) != nil else { continue }
                    defaults.removeObject(forKey: key)
                    removed.insert(bytes)
                    foundOne = true
                }
            }
        }
    }
}
