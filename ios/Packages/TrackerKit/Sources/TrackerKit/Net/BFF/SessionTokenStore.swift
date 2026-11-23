// Where the backend's session tokens are kept (03 §2.2 "Token storage",
// §3.4): oauth-client-backend.js#_tokenFor, #_setToken and #_clearToken.
//
// The web keeps one token per DID in localStorage under
// `tracker-backend-session-<did>`, and the DID of the account in use under
// `tracker-backend-did`. On iOS a token is a secret, so the app keeps them
// in the Keychain (`KeychainTokenStore`, in the app target: TrackerKit
// imports no Security, 00 §6.3). TrackerKit has the protocol and the store
// the tests and previews use.

import Synchronization

/// One backend session token per DID, and which DID is the account in use.
///
/// A DID is told from another by its code units, as a localStorage key is.
public protocol SessionTokenStore: Sendable {
    /// The token saved for `did` (`tracker-backend-session-<did>`).
    func token(for did: String) -> String?
    /// Saves the token and makes `did` the account in use.
    func setToken(_ token: String, for did: String)
    /// Removes that DID's token, when one is named (the JS `if (did)`: not
    /// nil and not ""), and in every case forgets which account is in use.
    func clearToken(for did: String?)
    /// The DID of the account in use (`tracker-backend-did`).
    func activeDid() -> String?
}

/// A `SessionTokenStore` that keeps everything in memory, for tests and
/// previews. Safe to share between tasks.
public final class InMemorySessionTokenStore: SessionTokenStore {
    private struct State {
        /// By the DID's UTF-8 bytes: two Swift strings have the same bytes
        /// exactly when they have the same UTF-16 units, which is what the
        /// web compares.
        var tokens: [[UInt8]: String] = [:]
        var active: String?
    }

    private let state = Mutex(State())

    public init() {}

    public func token(for did: String) -> String? {
        state.withLock { $0.tokens[Array(did.utf8)] }
    }

    public func setToken(_ token: String, for did: String) {
        state.withLock { held in
            held.tokens[Array(did.utf8)] = token
            held.active = did
        }
    }

    public func clearToken(for did: String?) {
        state.withLock { held in
            if let did, !did.isEmpty { held.tokens[Array(did.utf8)] = nil }
            held.active = nil
        }
    }

    public func activeDid() -> String? {
        state.withLock { $0.active }
    }
}
