// The sign-in trip's parameters on an address, and the address without
// them (03 §2.2 step 2, §2.5, §3.4; 00 C-96):
// oauth-client-backend.js#readCallbackQuery and #CALLBACK_PARAMS.
//
// The backend ends a sign-in at `<callback>?session=<token>&did=<did>`, or
// at `?error=<words>` when it failed. Two things read that here:
//
// - `BFFClient.completeSignIn(callbackURL:)` reads the callback address the
//   web sign-in sheet handed back, and is the only code that takes a
//   session from an address.
// - Every other address the app receives (a universal link, a `/s`
//   destination) goes through `stripped` first, so `session`, `did`,
//   `signin` and `error` are gone before the router or the referral
//   capture sees it. A link carrying someone's session signs nobody in.
//
// Nothing in this file writes a token. The web's `signin` nonce is read
// only so it can be taken off: the port has none (03 §2.5).

import Foundation

/// What `readCallbackQuery` answers: each of the trip's parameters, "" when
/// absent, and the query without them.
public struct CallbackTrip: Sendable, Hashable {
    /// Whether any of the four was there at all, even empty (`?session=`).
    public var found: Bool
    /// The first `session` (JS `get(k) || ''`), "" when there is none.
    public var session: String
    public var did: String
    /// Read only so it can be stripped; never used on iOS.
    public var signin: String
    public var error: String
    /// The rest of the query, written again as form data, without "?". ""
    /// when nothing is left. (The JS `search` is this after a "?".)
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

public enum CallbackQuery {
    /// `CALLBACK_PARAMS`, in its order: the parameters the OAuth trip puts
    /// on the way back. They never stay on an address.
    public static let params = ["session", "did", "signin", "error"]

    /// oauth-client-backend.js#readCallbackQuery.
    ///
    /// `query` is an address's `search`: its query as it was received,
    /// still percent-encoded, with the "?" in front. That one "?" is
    /// dropped, so a query handed over without it reads the same, unless it
    /// starts with a "?" of its own (use `read(url:)` for a whole address).
    /// Text after a further "?" is read as more parameters, each set over
    /// the first part's as `URLSearchParams#set` sets one: an address
    /// joined as text, `?signin=n1?error=x`, reads `signin` "n1" and
    /// `error` "x". Only the first further "?" splits.
    ///
    /// Names and values are read as form data (`FormURLEncoding.decodeForm`:
    /// "+" is a space, then the escapes), and what is left is written back
    /// the way `URLSearchParams#toString` writes it
    /// (`FormURLEncoding.encode`: "~" is `%7E`, a space is "+"), in order.
    public static func read(_ query: String?) -> CallbackTrip {
        var raw = ArraySlice((query ?? "").utf8)
        if raw.first == questionMark { raw.removeFirst() }
        var pairs: [(String, String)]
        if let cut = raw.firstIndex(of: questionMark) {
            pairs = FormURLEncoding.decodeForm(String(decoding: raw[..<cut], as: UTF8.self))
            set(FormURLEncoding.decodeForm(String(decoding: raw[(cut + 1)...], as: UTF8.self)), over: &pairs)
        } else {
            pairs = FormURLEncoding.decodeForm(String(decoding: raw, as: UTF8.self))
        }

        var trip = CallbackTrip()
        var values: [String] = []
        for param in params {
            // `has`, then `get(k) || ''` (the first one), then `delete`
            // (every one).
            let first = pairs.first { JSText.utf8Equal($0.0, param) }
            trip.found = trip.found || first != nil
            values.append(first?.1 ?? "")
            pairs.removeAll { JSText.utf8Equal($0.0, param) }
        }
        trip.session = values[0]
        trip.did = values[1]
        trip.signin = values[2]
        trip.error = values[3]
        trip.query = pairs.map { FormURLEncoding.encode($0.0) + "=" + FormURLEncoding.encode($0.1) }.joined(separator: "&")
        return trip
    }

    /// The trip's parameters on a whole address: `read` of its `search`,
    /// as the address spells it.
    public static func read(url: URL) -> CallbackTrip {
        read(parts(of: url).search)
    }

    /// `url` without the four parameters: what the web's `replaceState`
    /// leaves on the address. With none of them there, `url` itself comes
    /// back unchanged. With one, everything outside the query (scheme,
    /// host, path, fragment) is kept as it was spelled, and the rest of the
    /// query is written again as `read` gives it, so a universal link's
    /// route is untouched.
    ///
    /// The router applies it to every address the app receives, before
    /// routing it or reading its `ref` (00 C-96).
    public static func stripped(_ url: URL) -> URL {
        let cut = parts(of: url)
        let trip = read(cut.search)
        guard trip.found else { return url }
        var text = cut.head
        if !trip.query.isEmpty { text += "?" + trip.query }
        text += cut.tail
        // An address that was only a query has nothing left: "?" is that
        // address with an empty one. (`URL(string:)` has no reason to fail:
        // the text is the address it was read from with a shorter query.)
        return URL(string: text.isEmpty ? "?" : text) ?? url
    }

    // MARK: Private

    private static let questionMark = UInt8(ascii: "?")

    /// `URLSearchParams#set` of each of `more`, in order: the first pair of
    /// that name takes the value and the later ones go; with none, the
    /// pair is added at the end. Names are told apart by code unit, as JS
    /// tells them.
    ///
    /// One pass, with each name's places looked up and not searched for:
    /// the query comes from a link anyone can write, and setting pair by
    /// pair would take the square of its length.
    private static func set(_ more: [(String, String)], over pairs: inout [(String, String)]) {
        var places: [[UInt8]: [Int]] = [:]
        for (place, pair) in pairs.enumerated() {
            places[Array(pair.0.utf8), default: []].append(place)
        }
        var gone = [Bool](repeating: false, count: pairs.count)
        var anyGone = false
        for (name, value) in more {
            let key = Array(name.utf8)
            if let held = places[key], let first = held.first {
                pairs[first].1 = value
                if held.count > 1 {
                    for place in held.dropFirst() { gone[place] = true }
                    places[key] = [first]
                    anyGone = true
                }
            } else {
                // A new name has one place, past `gone`: it is never removed.
                places[key] = [pairs.count]
                pairs.append((name, value))
            }
        }
        guard anyGone else { return }
        pairs = pairs.enumerated().compactMap { place, pair in place < gone.count && gone[place] ? nil : pair }
    }

    /// An address cut where its query is (RFC 3986): `search` runs from
    /// the first "?" to the first "#" and has that "?" in front, as
    /// `location.search` has; `head` is what comes before it and `tail` is
    /// the "#" and what follows. With no "?" before the "#", `search` is
    /// nil. A "?" inside the fragment is the fragment's.
    ///
    /// Read off the address's own text and not through `URLComponents`, so
    /// that everything outside the query comes back byte for byte, and an
    /// address made relative to a base is read as the address it stands
    /// for.
    private static func parts(of url: URL) -> (head: String, search: String?, tail: String) {
        let text = Array(url.absoluteString.utf8)
        let hash = text.firstIndex(of: UInt8(ascii: "#")) ?? text.endIndex
        let tail = String(decoding: text[hash...], as: UTF8.self)
        guard let mark = text[..<hash].firstIndex(of: questionMark) else {
            return (String(decoding: text[..<hash], as: UTF8.self), nil, tail)
        }
        return (String(decoding: text[..<mark], as: UTF8.self), String(decoding: text[mark..<hash], as: UTF8.self), tail)
    }
}
