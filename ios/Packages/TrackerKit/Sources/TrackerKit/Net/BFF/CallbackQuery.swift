// Net/BFF/CallbackQuery.swift (owner 03; docs/ios/port/03-services.md §3.4,
// §2.2 step 2, §2.5; `oauth-client-backend.js#readCallbackQuery`): the
// parameters the sign-in trip puts on an address.
//
// A session is taken only from the address the web auth sheet hands back
// (`BFFClient.completeSignIn`). Every other address the app receives goes
// through `stripped` first (C-96), so a link carrying someone's session signs
// nobody in.

import Foundation

/// What an address's query says about a sign-in trip.
public struct CallbackTrip: Sendable, Hashable {
    /// Any of the four was there, even empty.
    public var found: Bool
    /// `""` when absent; the first when repeated.
    public var session: String
    public var did: String
    /// The web's one-time nonce: read only so it can be taken off.
    public var signin: String
    public var error: String
    /// The rest, written again as a form's, without a `?`; `""` when nothing is left.
    public var query: String

    public init(found: Bool = false, session: String = "", did: String = "", signin: String = "", error: String = "",
                query: String = "") {
        self.found = found
        self.session = session
        self.did = did
        self.signin = signin
        self.error = error
        self.query = query
    }
}

/// Printed, dumped or logged, a trip says whether it brought a session, never which.
extension CallbackTrip: CustomStringConvertible, CustomReflectable {
    public var description: String {
        "CallbackTrip(did: \(did), session: \(session.isEmpty ? "none" : "taken"), error: \(error))"
    }

    public var customMirror: Mirror {
        Mirror(self, children: ["trip": description])
    }
}

public enum CallbackQuery {
    /// `CALLBACK_PARAMS`, in order.
    public static let params = ["session", "did", "signin", "error"]

    /// `readCallbackQuery`: a query with or without its `?`. Text past a
    /// second `?` is more parameters, put over the first part's (an address
    /// joined as text, `?signin=n1?error=x`); only the first extra `?` splits.
    public static func read(_ query: String?) -> CallbackTrip {
        var raw = Array((query ?? "").utf8)[...]
        let mark = UInt8(ascii: "?")
        if raw.first == mark { raw = raw.dropFirst() }
        let cut = raw.firstIndex(of: mark)
        var pairs = FormURLEncoding.decodeForm(String(decoding: raw[..<(cut ?? raw.endIndex)], as: UTF8.self))
        if let cut {
            for (name, value) in FormURLEncoding.decodeForm(String(decoding: raw[(cut + 1)...], as: UTF8.self)) {
                set(&pairs, name, value)
            }
        }
        var trip = CallbackTrip()
        func take(_ name: String) -> String {
            guard let first = pairs.first(where: { JSText.utf8Equal($0.0, name) }) else { return "" }
            trip.found = true
            pairs.removeAll { JSText.utf8Equal($0.0, name) }
            return first.1
        }
        trip.session = take("session")
        trip.did = take("did")
        trip.signin = take("signin")
        trip.error = take("error")
        trip.query = pairs.map { FormURLEncoding.encode($0.0) + "=" + FormURLEncoding.encode($0.1) }.joined(separator: "&")
        return trip
    }

    public static func read(url: URL) -> CallbackTrip {
        read(URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
    }

    /// An address without the four, its scheme, host, path and fragment as
    /// they were; unchanged when it has none of them.
    public static func stripped(_ url: URL) -> URL {
        let trip = read(url: url)
        guard trip.found, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.percentEncodedQuery = trip.query.isEmpty ? nil : trip.query
        return parts.url ?? url
    }

    /// `URLSearchParams#set`: the first of that name takes the value and the
    /// others go; a new name joins the end.
    private static func set(_ pairs: inout [(String, String)], _ name: String, _ value: String) {
        guard let at = pairs.firstIndex(where: { JSText.utf8Equal($0.0, name) }) else {
            pairs.append((name, value))
            return
        }
        pairs[at].1 = value
        var index = -1
        pairs.removeAll { pair in
            index += 1
            return index > at && JSText.utf8Equal(pair.0, name)
        }
    }
}
