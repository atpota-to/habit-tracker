// Net/BFF/SessionTokenStore.swift (owner 03; docs/ios/port/03-services.md §3.4,
// §2.2, §2.2a; C-136): where this device's session tokens are kept, one per
// account, with one pointer to the account the app is in. In the app they are
// Keychain items (`KeychainTokenStore`), shared with the extensions through
// the App Group; nothing else ever holds one, and none is ever logged.

import Foundation
import Synchronization

/// The session tokens on this device. A read or a write that fails is a
/// session the next launch doesn't have, as the web's blocked storage is.
public protocol SessionTokenStore: Sendable {
    /// `tracker-backend-session-<did>`.
    func token(for did: String) -> String?
    /// Keeps the token and points at its account.
    func setToken(_ token: String, for did: String)
    /// Removes that account's token (none for nil) and the pointer, whoever it points at.
    func clearToken(for did: String?)
    /// The account the app is in: `tracker-backend-did`.
    func activeDid() -> String?
    /// Removes that account's token only: the pointer stays.
    func dropToken(for did: String)
    /// Moves the pointer; nil removes it.
    func setActive(_ did: String?)
    /// Every account a token is kept for.
    func tokenDids() -> Set<String>
}

/// Tokens in memory: tests and previews.
public final class InMemorySessionTokenStore: SessionTokenStore {
    private struct State {
        var tokens: [String: String]
        var active: String?
    }

    private let state: Mutex<State>

    public init(tokens: [String: String] = [:], active: String? = nil) {
        state = Mutex(State(tokens: tokens, active: active))
    }

    public func token(for did: String) -> String? {
        state.withLock { $0.tokens[did] }
    }

    public func setToken(_ token: String, for did: String) {
        state.withLock {
            $0.tokens[did] = token
            $0.active = did
        }
    }

    public func clearToken(for did: String?) {
        state.withLock {
            if let did { $0.tokens[did] = nil }
            $0.active = nil
        }
    }

    public func activeDid() -> String? {
        state.withLock { $0.active }
    }

    public func dropToken(for did: String) {
        state.withLock { $0.tokens[did] = nil }
    }

    public func setActive(_ did: String?) {
        state.withLock { $0.active = did }
    }

    public func tokenDids() -> Set<String> {
        state.withLock { Set($0.tokens.keys) }
    }
}
