// This device's session tokens, in the Keychain (docs/ios/port/03-services.md
// §3.4; 00-conventions.md §1.4, C-17, C-136): one item for each account signed
// in here, and one naming the account the app is in. They are shared with the
// widgets and the intents through the App Group, which is an access group of
// its own, and can be read while the phone is locked once it has been unlocked
// since it was turned on, which a turn in the background needs.
//
// A token is written nowhere else and never logged: a failure logs the
// system's status alone.

import Foundation
import Security
import TrackerKit

nonisolated final class KeychainTokenStore: SessionTokenStore {
    private let service: String
    private let accessGroup: String?
    private let log: LogSink

    /// The account the pointer is kept under. No DID is spelled this way.
    private static let pointer = "active"

    /// - Parameter accessGroup: Whose items these are; nil keeps them the app's
    ///   own, as in a build signed without the App Group.
    init(
        service: String = "to.atpota.tracker.bff-session",
        accessGroup: String? = SharedContainer.url() == nil ? nil : SharedContainer.groupID,
        log: LogSink = .system("session")
    ) {
        self.service = service
        self.accessGroup = accessGroup
        self.log = log
    }

    func token(for did: String) -> String? { Self.isAccount(did) ? read(did) : nil }

    func setToken(_ token: String, for did: String) {
        guard Self.isAccount(did) else { return }
        write(token, account: did)
        setActive(did)
    }

    func clearToken(for did: String?) {
        if let did { dropToken(for: did) }
        setActive(nil)
    }

    func activeDid() -> String? { read(Self.pointer) }

    func dropToken(for did: String) {
        if Self.isAccount(did) { delete(did) }
    }

    func setActive(_ did: String?) {
        if let did { write(did, account: Self.pointer) } else { delete(Self.pointer) }
    }

    func tokenDids() -> Set<String> {
        var query = item(nil)
        query[kSecMatchLimit] = kSecMatchLimitAll
        query[kSecReturnAttributes] = true
        var found: CFTypeRef?
        guard succeeded(SecItemCopyMatching(query as CFDictionary, &found), "list") else { return [] }
        let items = found as? [[CFString: Any]] ?? []
        return Set(items.compactMap { $0[kSecAttrAccount] as? String }.filter(Self.isAccount))
    }

    private static func isAccount(_ did: String) -> Bool { !did.isEmpty && did != pointer }

    // MARK: Items

    /// What names an item: every one of the service's for nil.
    private func item(_ account: String?) -> [CFString: Any] {
        var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
        query[kSecAttrAccount] = account
        query[kSecAttrAccessGroup] = accessGroup
        return query
    }

    private func read(_ account: String) -> String? {
        var query = item(account)
        query[kSecMatchLimit] = kSecMatchLimitOne
        query[kSecReturnData] = true
        var found: CFTypeRef?
        guard succeeded(SecItemCopyMatching(query as CFDictionary, &found), "read"), let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func write(_ value: String, account: String) {
        let query = item(account)
        let content: [CFString: Any] = [
            kSecValueData: Data(value.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock,
        ]
        var status = SecItemUpdate(query as CFDictionary, content as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(content) { $1 } as CFDictionary, nil)
            // Another part of the app added it in between.
            if status == errSecDuplicateItem { status = SecItemUpdate(query as CFDictionary, content as CFDictionary) }
        }
        _ = succeeded(status, "write")
    }

    private func delete(_ account: String) {
        _ = succeeded(SecItemDelete(item(account) as CFDictionary), "delete")
    }

    /// Whether a call did what it was asked. Finding nothing isn't a failure.
    private func succeeded(_ status: OSStatus, _ call: String) -> Bool {
        if status != errSecSuccess, status != errSecItemNotFound { log(.error, "The Keychain refused a \(call): \(status)") }
        return status == errSecSuccess
    }
}
