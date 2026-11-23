// screens/auth/authWords.js (11 §11.1, §2.15): the sign-in pages' words for
// what went wrong, the address a signed-out page returns to after sign-in,
// and the handle as it is typed.
//
// A sign-in that fails comes back with whatever the account's host or the
// backend said: an OAuth code (`access_denied`), the host's description of
// it, or one of the backend's own sentences. A code is never shown as it
// is.

public enum AuthWords {
    /// SIGN_IN_WORDS.
    public enum SignInWords {
        public static let cancelled = "Sign-in was cancelled. Try again when you’re ready."
        public static let expired = "That sign-in link has expired or was already used. Sign in again."
        public static let unavailable = "Your account’s host isn’t answering right now. Try again in a moment."
        public static let notSetUp = "Sign-in isn’t set up on this copy of the app yet."
        public static let generic = "Couldn’t sign you in. Try again."
    }

    /// NO_HANDLE: what Sign in says when it is pressed with the field
    /// empty.
    public static let noHandle = "Type your handle, like alex.bsky.social."

    /// Each rule's words and what it looks for, in the web's order. All but
    /// the last are found in either case.
    private static let rules: [(words: String, found: [String], anyCase: Bool)] = [
        (SignInWords.cancelled, ["access_denied", "denied", "reject", "cancel"], true),
        (SignInWords.expired, ["expired", "already used", "unknown authorization session", "invalid_grant"], true),
        // `timed? ?out` is the four spellings.
        (SignInWords.unavailable,
         ["temporarily_unavailable", "unavailable", "timeout", "time out", "timedout", "timed out", "econn", "fetch failed", "network"], true),
        (SignInWords.notSetUp, ["VITE_BACKEND_URL"], false),
    ]

    /// signInErrorWords: plain words for an OAuth or sign-in error, `""`
    /// for none. The first rule that finds one of its words in the trimmed
    /// error gives the sentence; an error no rule knows is the generic one.
    public static func signInErrorWords(_ raw: String?) -> String {
        let text = JSText.trim(raw ?? "")
        if text.isEmpty { return "" }
        let bytes = Array(text.utf8)
        // A pattern here is ASCII, and without regard to case only an ASCII
        // letter matches one: "ſ" is not "s" to the web's matcher.
        let lowered = bytes.map { $0 >= 65 && $0 <= 90 ? $0 | 0x20 : $0 }
        for rule in rules {
            let haystack = rule.anyCase ? lowered : bytes
            if rule.found.contains(where: { contains(haystack, Array($0.utf8)) }) { return rule.words }
        }
        return SignInWords.generic
    }

    /// The query parameters that belong to the trip and not to the page:
    /// the referral code (kept on the device at launch) and the sign-in's
    /// own (03's `CallbackQuery`).
    static let tripParams = ["ref", "session", "did", "signin", "error"]

    /// returnPathFor: the address a signed-out page returns to after
    /// sign-in. `path` is a path with its query, if any (a group's page is
    /// `/friends/groups?group=…`).
    ///
    /// Anything that is not a path on this app is `/`: nil, a string that
    /// does not start with exactly one `/`, one a browser cannot read, and
    /// one whose path comes out starting with two slashes once its `.` and
    /// `..` are resolved (`/.//host`). The sign-in pages themselves
    /// (`/sign-in`, `/create-account`, with or without a trailing slash)
    /// are `/` too. Otherwise the answer is the resolved path and what is
    /// left of the query once the trip's own parameters are dropped,
    /// written again as a form (as `URLSearchParams` writes it). The hash
    /// is dropped.
    ///
    /// The path is read as a browser reads `new URL(path, origin)`, by
    /// `WebURL` (06, in `OG.swift`), not by Foundation: `\` is a slash, a
    /// tab or a line break inside is not there, and `/\host/x` names
    /// another site, whose path (`/x`) is what comes back, as on the web.
    /// `WebURL`'s one limit is this function's: a host that is not ASCII or
    /// spells an `xn--` label is kept as written, where a browser would map
    /// it and might refuse it. Such an address only ever comes out as a
    /// path on this app.
    public static func returnPathFor(_ path: String?) -> String {
        guard let path, startsWithOneSlash(path), let place = resolved(path), startsWithOneSlash(place.path) else { return "/" }
        for page in ["/sign-in", "/create-account"] where JSText.utf8Equal(place.path, page) || JSText.utf8Equal(place.path, "\(page)/") {
            return "/"
        }
        // The "?" is the one decodeForm takes off: a query that starts with
        // its own keeps it.
        var pairs = place.query.map { FormURLEncoding.decodeForm("?\($0)") } ?? []
        pairs.removeAll { pair in tripParams.contains { JSText.utf8Equal($0, pair.0) } }
        let search = pairs.map { "\(FormURLEncoding.encode($0.0))=\(FormURLEncoding.encode($0.1))" }.joined(separator: "&")
        return search.isEmpty ? place.path : "\(place.path)?\(search)"
    }

    /// cleanHandle: a typed handle as `login` takes it: trimmed, without
    /// one leading `@`, in lower case.
    public static func cleanHandle(_ raw: String?) -> String {
        JSText.lowercased(PathText.dropping(leading: UInt8(ascii: "@"), from: JSText.trim(raw ?? "")))
    }

    /// handleProblem: why a typed handle cannot be right, before the
    /// redirect, or `""` when it may be. A handle is a domain
    /// (`alex.bsky.social`); a DID or a host's address also signs in, so
    /// those pass. Empty passes too: that is the caller's case
    /// (`noHandle`).
    public static func handleProblem(_ raw: String?) -> String {
        let handle = cleanHandle(raw)
        if handle.isEmpty || PathText.starts(handle, with: "did:") || PathText.starts(handle, with: "http://") || PathText.starts(handle, with: "https://") {
            return ""
        }
        if handle.unicodeScalars.contains(where: JSText.isWhitespace) { return "A handle has no spaces. It looks like alex.bsky.social." }
        let allowed = handle.utf8.allSatisfy { ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == UInt8(ascii: ".") || $0 == UInt8(ascii: "-") }
        if !allowed { return "A handle is letters, numbers, dots and dashes, like alex.bsky.social." }
        let dot = UInt8(ascii: ".")
        if !handle.utf8.contains(dot) || handle.utf8.first == dot || handle.utf8.last == dot { return "Use your full handle, like alex.bsky.social." }
        return ""
    }

    // MARK: Reading a path as a browser does

    /// `/^\/(?!\/)/`: a slash, and no second one after it.
    private static func startsWithOneSlash(_ text: String) -> Bool {
        var bytes = text.utf8.makeIterator()
        return bytes.next() == PathText.slash && bytes.next() != PathText.slash
    }

    /// `new URL(reference, 'https://app.invalid')` as far as its path and
    /// its query, or nil where the constructor throws.
    ///
    /// `WebURL.place` answers for a reference on a site it is given, and
    /// refuses one that names another. Here the site does not matter, only
    /// the path, so a reference that names a host is placed on that host:
    /// the reading of the host is still `WebURL`'s, and a host no browser
    /// accepts is still nil.
    private static func resolved(_ reference: String) -> (path: String, query: String?)? {
        // What a browser does first: spaces and controls come off both
        // ends, and every tab and line break comes out of the middle.
        let all = Array(reference.unicodeScalars)
        var first = 0
        var last = all.count
        while first < last, all[first].value <= 0x20 { first += 1 }
        while last > first, all[last - 1].value <= 0x20 { last -= 1 }
        let s = all[first..<last].filter { $0.value != 0x09 && $0.value != 0x0A && $0.value != 0x0D }

        func isSlash(_ c: Unicode.Scalar) -> Bool { c == "/" || c == "\\" }
        guard s.count >= 2, isSlash(s[1]) else { return WebURL.place(reference, on: .placeholder) }
        // A second "/" or "\" makes what follows a host, up to the path.
        var start = 1
        while start < s.count, isSlash(s[start]) { start += 1 }
        var end = start
        while end < s.count, !isSlash(s[end]), s[end] != "?", s[end] != "#" { end += 1 }
        guard let site = WebURL.Site("https://\(String(String.UnicodeScalarView(s[start..<end])))") else { return nil }
        return WebURL.place(reference, on: site)
    }

    /// Whether `needle` stands somewhere in `haystack`, byte for byte.
    private static func contains(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else { return false }
        for start in 0...(haystack.count - needle.count) where haystack[start..<(start + needle.count)].elementsEqual(needle) {
            return true
        }
        return false
    }
}
