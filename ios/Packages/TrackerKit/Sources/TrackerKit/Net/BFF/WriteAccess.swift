// Net/BFF/WriteAccess.swift (owner 03; docs/ios/port/03-services.md §3.4, §2.2
// "Grants" and "Step-up"; C-130, C-132): whether the session may write
// another app's records, and the words when asking for it couldn't start
// (`oauth-client-backend.js#grantAllowsWrite`, `hooks/useWriteAccess.js`).
// Sign-in covers the app's own collections and Bluesky posts; anything else
// (a library's books and films) is asked for when it is needed.

import Foundation

/// Whether the grant covers writing records of `collection`. nil: the grant
/// isn't known, or no collection was named; try the write and read a
/// `SCOPE_MISSING`.
public func grantAllowsWrite(_ grants: BFFGrants?, _ collection: String?) -> Bool? {
    guard let grants, let collection, !collection.isEmpty else { return nil }
    if grants.generic || grants.anyCollection { return true }
    if collection.utf8.starts(with: "to.atpota.tracker.".utf8) {
        return !grants.missingAppCollections.contains(collection)
    }
    return grants.collections.contains(collection)
}

/// `allowedFor`: false when any of them is refused, else nil when any isn't
/// known, else true. Each is asked, in order. An empty list is true: the
/// caller guards it.
public func allowedFor(_ collections: [String], _ has: (String) -> Bool?) -> Bool? {
    let each = collections.map(has)
    if each.contains(false) { return false }
    return each.contains(nil) ? nil : true
}

/// How `AuthSession.requestAccess` ended.
public enum RequestAccessOutcome: Sendable, Hashable {
    /// Nothing needed adding: no sheet was shown.
    case already
    /// Back with a new session for the same account; its grant was read again.
    case granted
    /// The backend's sentence: someone signed in as another account.
    case refused(String)
    /// The person closed the sheet: nothing changed.
    case cancelled
    /// Asking was refused or never got there: `AccessWords.words(for:)`.
    case failed(XRPCError)
}

/// `accessWords`: what to tell the person when asking for access couldn't start.
public enum AccessWords {
    public static func words(for error: (any Error)?) -> String {
        let e = error as? XRPCError
        switch e?.code {
        case "SCOPE_PENDING":
            let after = e?.retryAfter ?? 0
            let seconds = after == 0 ? 60 : after
            let minutes = max(1, seconds / 60 + (seconds % 60 > 0 ? 1 : 0))
            return "Your account’s server needs a moment to see this connection. Try again in about \(minutes) minute\(minutes == 1 ? "" : "s")."
        case "TOO_MANY_NEW":
            return "You’ve connected a lot of new kinds of records today. Try again tomorrow."
        case "REGISTRY_FULL", "REGISTRY_UNAVAILABLE":
            return "The app can’t connect new kinds of records right now. Try again later."
        case "COLLECTION_REFUSED":
            return "That kind of record can’t be connected."
        case "FRONTEND_SESSION_INVALID", "OAUTH_SESSION_MISSING":
            return "Sign in again first, then try once more."
        default:
            return "That didn’t start. Check your connection and try again."
        }
    }
}
