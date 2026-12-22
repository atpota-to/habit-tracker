// The session tokens in the Keychain (docs/ios/port/03-services.md §2.2, §3.4;
// C-17, C-136): what the protocol promises, the same as the one kept in
// memory, and how the items are kept. Every test has a service of its own, so
// none reads what another, or the app, keeps on this simulator.

import Foundation
import Security
import Synchronization
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct KeychainTokenStoreTests {
    private let service = "to.atpota.tracker.tests-\(UUID().uuidString)"
    private static let alex = "did:plc:alex", mira = "did:plc:mira"

    private func store(log: LogSink = .silent) -> KeychainTokenStore { KeychainTokenStore(service: service, log: log) }

    /// Deletes what a test kept.
    private func tidy() {
        let every: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
        SecItemDelete(every as CFDictionary)
    }

    /// One account's token and the pointer, read back by another store: a new launch.
    @Test func aTokenIsKept() {
        defer { tidy() }
        let first = store()
        #expect(first.token(for: Self.alex) == nil && first.activeDid() == nil && first.tokenDids().isEmpty)
        first.setToken("one", for: Self.alex)
        let next = store()
        #expect(next.token(for: Self.alex) == "one")
        #expect(next.activeDid() == Self.alex)
        #expect(next.tokenDids() == [Self.alex])
        // Signing in again replaces it.
        next.setToken("two", for: Self.alex)
        #expect(first.token(for: Self.alex) == "two")
        #expect(first.tokenDids() == [Self.alex])
    }

    /// Every step on both stores: they answer the same.
    @Test func itAnswersAsTheOneInMemoryDoes() {
        defer { tidy() }
        let kept = store(), memory = InMemorySessionTokenStore()
        let steps: [(String, @MainActor (any SessionTokenStore) -> Void)] = [
            ("sign in as Alex", { $0.setToken("a1", for: Self.alex) }),
            ("then as Mira", { $0.setToken("m1", for: Self.mira) }),
            ("back to Alex", { $0.setActive(Self.alex) }),
            ("Alex's token renewed", { $0.setToken("a2", for: Self.alex) }),
            ("Mira's gone, the pointer stays", { $0.dropToken(for: Self.mira) }),
            ("Mira's gone twice", { $0.dropToken(for: Self.mira) }),
            ("Mira again", { $0.setToken("m2", for: Self.mira) }),
            ("Alex signs out: the pointer goes, whoever it was at", { $0.clearToken(for: Self.alex) }),
            ("nobody's token", { $0.clearToken(for: nil) }),
            ("a pointer alone", { $0.setActive(Self.alex) }),
            ("no pointer", { $0.setActive(nil) }),
            ("Mira signs out", { $0.clearToken(for: Self.mira) }),
        ]
        for (name, step) in steps {
            step(kept)
            step(memory)
            #expect(kept.activeDid() == memory.activeDid(), "\(name)")
            #expect(kept.tokenDids() == memory.tokenDids(), "\(name)")
            for did in [Self.alex, Self.mira, "did:plc:nobody"] {
                #expect(kept.token(for: did) == memory.token(for: did), "\(name), \(did)")
            }
        }
    }

    /// The pointer is an item of its own, which is nobody's token.
    @Test func thePointerIsNoAccount() {
        defer { tidy() }
        let store = store()
        store.setActive(Self.alex)
        #expect(store.token(for: "active") == nil)
        #expect(store.tokenDids().isEmpty)
        store.setToken("x", for: "active")
        store.dropToken(for: "active")
        store.setToken("x", for: "")
        #expect(store.activeDid() == Self.alex)
        #expect(store.tokenDids().isEmpty)
    }

    /// In the App Group, readable while the phone is locked, never in iCloud.
    @Test func howAnItemIsKept() throws {
        defer { tidy() }
        store().setToken("one", for: Self.alex)
        // Written over, it is kept the same way.
        store().setToken("two", for: Self.alex)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecMatchLimit: kSecMatchLimitAll,
            kSecReturnAttributes: true, kSecAttrSynchronizable: kSecAttrSynchronizableAny,
        ]
        var found: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess)
        let items = try #require(found as? [[CFString: Any]])
        #expect(Set(items.compactMap { $0[kSecAttrAccount] as? String }) == [Self.alex, "active"])
        for item in items {
            #expect(item[kSecAttrAccessGroup] as? String == "group.to.atpota.tracker")
            #expect(item[kSecAttrAccessible] as? String == kSecAttrAccessibleAfterFirstUnlock as String)
            #expect(item[kSecAttrSynchronizable] as? Bool != true)
        }
    }

    /// A refusal logs the system's status, and neither the token nor whose it is.
    @Test func aRefusalLogsNoToken() {
        let lines = Mutex<[String]>([])
        let store = KeychainTokenStore(service: service, accessGroup: "group.not.ours", log: LogSink { _, line in
            lines.withLock { $0.append(line) }
        })
        store.setToken("a-secret", for: Self.alex)
        #expect(store.token(for: Self.alex) == nil)
        #expect(store.tokenDids().isEmpty)
        let said = lines.withLock { $0 }
        #expect(!said.isEmpty)
        #expect(!said.contains { $0.contains("a-secret") || $0.contains(Self.alex) })
    }
}
