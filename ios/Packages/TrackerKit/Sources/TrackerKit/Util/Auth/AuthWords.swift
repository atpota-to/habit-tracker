// The sign-in pages' words for what went wrong, and where they return
// (docs/ios/port/11-screens-home-checkin.md §11.1, §11.2;
// `src/screens/auth/authWords.js`, `CreateAccount.jsx`). A sign-in ends with
// whatever the account's host or the backend said: an OAuth code
// (`access_denied`), the host's description of it, or one of the backend's own
// sentences. A code is never shown as it is.

import Foundation

public enum AuthWords {
    // MARK: What went wrong

    public static let cancelled = "Sign-in was cancelled. Try again when you’re ready."
    public static let expired = "That sign-in link has expired or was already used. Sign in again."
    public static let unavailable = "Your account’s host isn’t answering right now. Try again in a moment."
    public static let notSetUp = "Sign-in isn’t set up on this copy of the app yet."
    /// Native only (C-137): a scheme sign-in whose host has no consent page.
    public static let noConsentPage = "Your account’s host can’t show its consent page, so the app can’t sign in to it this way."
    public static let generic = "Couldn’t sign you in. Try again."

    /// `signInErrorWords`: plain words for an OAuth or sign-in error; `""` for
    /// none. The first rule that matches decides.
    public static func signInErrorWords(_ raw: String?) -> String {
        let text = JSText.trim(raw ?? "")
        if text.isEmpty { return "" }
        // The expressions' `i` flag folds A to Z and nothing else onto them.
        let bytes = text.utf8.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }
        func says(_ words: String...) -> Bool {
            words.contains { bytes.firstRange(of: Array($0.utf8)) != nil }
        }
        if says("access_denied", "denied", "reject", "cancel") { return cancelled }
        if says("expired", "already used", "unknown authorization session", "invalid_grant") { return expired }
        if says("temporarily_unavailable", "unavailable", "timeout", "time out", "timedout", "timed out", "econn",
                "fetch failed", "network") { return unavailable }
        if Array(text.utf8).firstRange(of: Array("VITE_BACKEND_URL".utf8)) != nil { return notSetUp }
        if says("native_consent_unsupported", "consent page") { return noConsentPage }
        return generic
    }

    /// Create an account's words for the same error: its generic sentence
    /// names the host that was picked.
    public static func createAccountErrorWords(_ raw: String?) -> String {
        let words = signInErrorWords((raw ?? "").isEmpty ? "error" : raw)
        return words == generic ? "Couldn’t reach that host. Try again, or pick another." : words
    }

    // MARK: Where to return

    /// The query items that belong to the trip, not the page: the referral
    /// code (kept on the device already) and the sign-in callback's own.
    private static let tripItems = ["ref", "session", "did", "signin", "error"]

    /// `returnPathFor`: the address a signed-out page returns to after a
    /// sign-in: the link the visitor arrived on, never the sign-in pages
    /// themselves (`/` then). `path` is a path with its query, if any (a
    /// group's page is a query); anything that isn't a path on this app is
    /// `/`, dot segments, backslashes and escapes resolved first. The hash is
    /// dropped, and the query left is written again as a form's.
    public static func returnPathFor(_ path: String?) -> String {
        guard let path, isLocal(path), let url = WebAddress.resolve(path), isLocal(url.path) else { return Paths.homePath }
        let page = url.path.utf8.last == UInt8(ascii: "/") ? String(url.path.dropLast()) : url.path
        if page == Paths.signInPath || page == Paths.createAccountPath { return Paths.homePath }
        // `decodeForm` drops one leading `?`, so a query's own is kept.
        let items = FormURLEncoding.decodeForm("?" + (url.query ?? ""))
            .filter { item in !tripItems.contains { PathText.same($0, item.0) } }
        let query = items.map { FormURLEncoding.encode($0.0) + "=" + FormURLEncoding.encode($0.1) }.joined(separator: "&")
        return query.isEmpty ? url.path : "\(url.path)?\(query)"
    }

    /// `/^\/(?!\/)/`: one leading slash, not two (which would name a host).
    private static func isLocal(_ path: String) -> Bool {
        PathText.hasPrefix(path, "/") && !PathText.hasPrefix(path, "//")
    }

    // MARK: The handle

    /// What Sign in says when it's pressed with the field empty.
    public static let noHandle = "Type your handle, like alex.bsky.social."

    /// `cleanHandle`: trimmed, no leading `@`, lower case.
    public static func cleanHandle(_ raw: String?) -> String {
        let text = JSText.trim(raw ?? "").utf8
        return GoalText.jsLowerCase(String(decoding: text.first == UInt8(ascii: "@") ? text.dropFirst() : text[...], as: UTF8.self))
    }

    /// `handleProblem`: why a typed handle can't be right, before the trip to
    /// its host; `""` when it may be. A handle is a domain; a DID or a host's
    /// address also signs in, so those pass. Empty is the caller's (`noHandle`).
    public static func handleProblem(_ raw: String?) -> String {
        let h = cleanHandle(raw)
        if h.isEmpty || ["did:", "http://", "https://"].contains(where: { PathText.hasPrefix(h, $0) }) { return "" }
        if h.unicodeScalars.contains(where: JSText.isWhitespace) {
            return "A handle has no spaces. It looks like alex.bsky.social."
        }
        let dot = UInt8(ascii: ".")
        guard h.utf8.allSatisfy({ (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == dot || $0 == UInt8(ascii: "-") })
        else { return "A handle is letters, numbers, dots and dashes, like alex.bsky.social." }
        if !h.utf8.contains(dot) || h.utf8.first == dot || h.utf8.last == dot {
            return "Use your full handle, like alex.bsky.social."
        }
        return ""
    }
}
