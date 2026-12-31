// Links back into the app and the pictures on their cards (docs/ios/port/
// 06-utils-social.md §2.21, §3.10; `src/utils/og.js`, `src/utils/appLink.js`
// and the landing rule of `api/share.js`). The web's functions draw the card
// (`/api/og`) and serve the page a link opens (`/s`); the app writes the
// addresses, and reads where a `/s` link leads when one opens it.

import Foundation

/// The addresses on the web app's origin.
public struct AppLinks: Sendable, Hashable {
    /// `https://app.example`, without a slash at the end; "" when the build
    /// names none, which makes every link relative (C-35: a build without one
    /// offers no sharing).
    public var origin: String

    public init(origin: String?) {
        self.origin = HostSettings.withoutTrailingSlashes(origin ?? "")
    }

    /// A card's picture, 1200 by 630: `kind`, `title`, `subtitle`, `value`,
    /// `unit`, `handle`, and a workout's `route` and `color`. Pairs with no
    /// value are left out.
    public func ogImageURL(_ params: [(String, String?)]) -> String {
        "\(origin)/api/og?\(FormURLEncoding.queryDroppingEmpty(params))"
    }

    /// A link that unfurls as a card anywhere and opens the app at `to` (one of
    /// `params`), carrying who shared it: `ref`, a handle or a DID, comes last.
    public func shareURL(_ params: [(String, String?)], ref: String?) -> String {
        "\(origin)/s?\(FormURLEncoding.queryDroppingEmpty(params + [("ref", ref.map { RichText.withoutLeading("@", $0) })]))"
    }

    /// A link straight to a page of the app, `ref` first.
    public func buildAppLink(ref: String?, path: String = "/", params: [(String, String?)] = []) -> String {
        let query = FormURLEncoding.queryDroppingEmpty([("ref", ref.map { RichText.withoutLeading("@", $0) })] + params)
        let rooted = PathText.hasPrefix(path, "/") ? path : "/\(path)"
        return "\(origin)\(rooted)\(query.isEmpty ? "" : "?\(query)")"
    }

    /// Where a `/s` link leads: the path (and query) of `to` on this origin,
    /// Home when `to` names another site, isn't a path or can't be read. The
    /// sign-in's own parameters never come along, and the link's `ref` does.
    /// `query` is the link's, read with `FormURLEncoding.decodeForm`; the first
    /// pair with a name counts.
    public func shareDestination(query: [(String, String)]) -> String {
        func value(_ name: String) -> String {
            query.first { JSText.utf8Equal($0.0, name) }?.1 ?? ""
        }
        let to = value("to"), scheme = PathText.hasPrefix(origin, "http:") ? "http" : "https"
        guard PathText.hasPrefix(to, "/"), let dest = WebAddress.resolve(to, scheme: scheme),
              dest.host == nil || dest.host == WebAddress.host(origin) else {
            return Self.address(path: "/", query: "", ref: value("ref"))
        }
        return Self.address(path: dest.path, query: dest.query ?? "", ref: value("ref"))
    }

    /// `oauth-client-backend.js#CALLBACK_PARAMS`: a link must not carry a
    /// session into the app.
    private static let callbackParams = ["session", "did", "signin", "error"]

    private static func address(path: String, query: String, ref: String) -> String {
        // The `?` is `decodeForm`'s to take off, so one the query itself starts with stays.
        var pairs = FormURLEncoding.decodeForm("?\(query)").filter { pair in !callbackParams.contains { JSText.utf8Equal($0, pair.0) } }
        let ref = RichText.withoutLeading("@", ref)
        if !ref.isEmpty {
            if let at = pairs.firstIndex(where: { JSText.utf8Equal($0.0, "ref") }) {
                pairs = pairs.prefix(at) + [("ref", ref)] + pairs[(at + 1)...].filter { !JSText.utf8Equal($0.0, "ref") }
            } else {
                pairs.append(("ref", ref))
            }
        }
        // A path that begins `//host` is another site to a browser.
        let rooted = "/" + String(path.drop { $0 == "/" })
        let text = FormURLEncoding.query(items: pairs.map { ($0.0, .string($0.1)) })
        return text.isEmpty ? rooted : "\(rooted)?\(text)"
    }

    /// The card's `route`: a coarse copy of a workout's stored PUBLIC route
    /// (`FieldPrivacy.broadcastRoute`'s polyline, its ends already cut off),
    /// never a track and never a private route. nil when the line can't be read
    /// or is too short, and then the card draws none.
    public static func ogRouteParam(_ polyline: String?) -> String? {
        WorkoutRoute.coarseRoute(polyline, maxPoints: 80, precision: 4)
    }
}

/// The kinds of card the app asks for.
public enum OGKind: String, Sendable { case log, goal, record, streak, challenge, referral, profile }
