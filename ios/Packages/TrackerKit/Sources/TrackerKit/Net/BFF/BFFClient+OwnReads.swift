// Net/BFF/BFFClient+OwnReads.swift (owner 03; docs/ios/port/03-services.md
// §3.5a; `oauth-client-backend.js#ownReads`, `#_sessionStands`): who answers
// one load of the account's own public records.

import Foundation

extension BFFClient {
    /// What reads `did`'s public repo for one load, or one listing: its host
    /// itself while the session's answer has said where that is, else the
    /// backend's proxy. Offline it is always the proxy, so the first call
    /// through the backend is still what ends that (`noteSuccess`).
    func ownReads(of did: String) -> any RepoAgent {
        guard let pds, let token = sessionToken, isIn(did), !offline, !isOver else { return agent(as: did) }
        return OwnRepoReader(host: pds, did: did, transport: transport, proxied: agent(as: did)) { [weak self] in
            await self?.isIn(did) == true
        } stands: { [weak self] in
            await self?.sessionStands(did, readAt: pds, since: token) ?? false
        }
    }

    private func isIn(_ did: String) -> Bool { userDid == did && sessionToken != nil }

    /// The backend refused the session, or every call through it.
    private var isOver: Bool { needsSignIn && (signInReason == .expired || signInReason == .reauth) }

    /// For a load that read the repo straight from `host`, which a session
    /// that has ended doesn't stop: does this one still stand, and is that
    /// still its host? The backend is asked once. Refused, it is over (the
    /// shell then says so, or the account's data was deleted and is cleared
    /// from here), and what was read is not to be applied: an account emptied
    /// elsewhere would read as one with nothing in it. No answer is not a
    /// refusal.
    ///
    /// - Parameter token: the session the load began with.
    func sessionStands(_ did: String, readAt host: String, since token: String) async -> Bool {
        await revalidate()
        guard isIn(did), !isOver, !deletedAccounts().contains(did) else { return false }
        // An answer with no address in it says nothing against the one it gave
        // before. A session begun since has to name the same host.
        return pds == host || (pds == nil && sessionToken == token)
    }
}
