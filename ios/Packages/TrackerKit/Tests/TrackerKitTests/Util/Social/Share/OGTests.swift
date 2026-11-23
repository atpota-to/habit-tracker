import Foundation
import Testing
import TrackerKit

/// 06 §5.3: the app's links (og.js, appLink.js) and where a `/s` link
/// lands (api/share.js), then every row of `js-links-og.json` and
/// `js-links-share.json`.
@Suite struct OGTests {
    /// 06 §5.0: no origin, so links read `/s?…`.
    let links = AppLinks(origin: nil)
    let site = AppLinks(origin: "https://app.test")

    /// The destination of `https://app.test/s?to=<to>&ref=<ref>`.
    private func landing(_ to: String?, ref: String? = nil, on links: AppLinks? = nil) -> String {
        var query: [(String, String)] = []
        if let to { query.append(("to", to)) }
        if let ref { query.append(("ref", ref)) }
        return (links ?? site).shareDestination(query: query)
    }

    // MARK: Building links

    @Test func originLosesItsTrailingSlashes() {
        #expect(AppLinks(origin: nil).origin == "")
        #expect(AppLinks(origin: "").origin == "")
        #expect(AppLinks(origin: "https://app.test/").origin == "https://app.test")
        #expect(AppLinks(origin: "https://app.test///").origin == "https://app.test")
        #expect(AppLinks(origin: "https://app.test").origin == "https://app.test")
        #expect(AppLinks(origin: "/").origin == "")
    }

    @Test func shareURLVectors() {
        #expect(links.shareURL([("kind", "challenge"), ("title", "Autumn kilometres"), ("to", "/profile/did:plc:mira/to.atpota.tracker.challenge/c1")], ref: "@alex.test")
            == "/s?kind=challenge&title=Autumn+kilometres&to=%2Fprofile%2Fdid%3Aplc%3Amira%2Fto.atpota.tracker.challenge%2Fc1&ref=alex.test")
        #expect(AppLinks(origin: "https://app.test/").shareURL([("title", "x")], ref: nil) == "https://app.test/s?title=x")
        // `ref` is last, once, and without one "@"; none when there is nothing to write.
        #expect(links.shareURL([("ref", "inside"), ("title", "x")], ref: "@alex.test") == "/s?title=x&ref=alex.test")
        #expect(links.shareURL([("ref", "inside"), ("title", "x")], ref: nil) == "/s?title=x")
        #expect(links.shareURL([("title", "x")], ref: "") == "/s?title=x")
        #expect(links.shareURL([("title", "x")], ref: "@") == "/s?title=x")
        #expect(links.shareURL([("title", "x")], ref: "@@x") == "/s?title=x&ref=%40x")
        #expect(links.shareURL([], ref: nil) == "/s?")
    }

    @Test func ogImageURLVectors() {
        #expect(links.ogImageURL([("kind", "log"), ("title", "B"), ("subtitle", "1 chart"), ("handle", nil)]) == "/api/og?kind=log&title=B&subtitle=1+chart")
        #expect(site.ogImageURL([("kind", OGKind.challenge.rawValue), ("title", "Autumn kilometres"), ("subtitle", "Most km in October."), ("handle", "alex.test")])
            == "https://app.test/api/og?kind=challenge&title=Autumn+kilometres&subtitle=Most+km+in+October.&handle=alex.test")
        #expect(links.ogImageURL([]) == "/api/og?")
    }

    @Test func buildAppLinkVectors() {
        #expect(links.buildAppLink(ref: "@alex", path: "invite", params: [("c", "at://x"), ("e", "")]) == "/invite?ref=alex&c=at%3A%2F%2Fx")
        #expect(links.buildAppLink(ref: nil) == "/")
        #expect(site.buildAppLink(ref: "alex.test") == "https://app.test/?ref=alex.test")
        #expect(links.buildAppLink(ref: "", path: "") == "/")
        // A lone "@" is a referrer of nothing, written as the JS writes it.
        #expect(links.buildAppLink(ref: "@") == "/?ref=")
        // A path with no slash gains one, so it can never run on from the host.
        #expect(site.buildAppLink(ref: nil, path: ".evil.test/x") == "https://app.test/.evil.test/x")
        #expect(site.buildAppLink(ref: nil, path: "@evil.test/x") == "https://app.test/@evil.test/x")
        #expect(site.buildAppLink(ref: nil, path: ":8080") == "https://app.test/:8080")
        // A `ref` among the params takes the first one's place.
        #expect(links.buildAppLink(ref: "@alex", params: [("a", "1"), ("ref", "other")]) == "/?ref=other&a=1")
        #expect(links.buildAppLink(ref: "@alex", params: [("a", "1"), ("ref", "")]) == "/?ref=alex&a=1")
    }

    @Test func ogKindsAreTheOnesTheAppSends() {
        // api/og.js also labels `invite`, which nothing sends (06 §2.21).
        let kinds: [OGKind] = [.log, .goal, .record, .streak, .challenge, .referral, .profile]
        #expect(kinds.map(\.rawValue) == ["log", "goal", "record", "streak", "challenge", "referral", "profile"])
        #expect(OGKind(rawValue: "invite") == nil)
    }

    // MARK: Where a /s link lands (06 §5.3's table)

    @Test func shareDestinationTable() {
        let rows: [(to: String?, ref: String?, dest: String)] = [
            ("/profile/did:plc:mira/to.atpota.tracker.challenge/c1", "alex.test", "/profile/did:plc:mira/to.atpota.tracker.challenge/c1?ref=alex.test"),
            (nil, nil, "/"),
            ("/profile/did:plc:me?session=abc&did=did:plc:evil&signin=n&error=e&tab=1", "@alex.test", "/profile/did:plc:me?tab=1&ref=alex.test"),
            ("/profile/x?session=1&did=2", nil, "/profile/x"),
            ("/profile/x?ref=old", "new", "/profile/x?ref=new"),
            ("/\\evil.test/x", nil, "/"),
            ("//evil.test/x", nil, "/"),
            ("///profile/x", "@alex.test", "/?ref=alex.test"),
            ("/x/..//evil.test", nil, "/evil.test"),
            ("https://evil.test/", nil, "/"),
            ("profile/x", nil, "/"),
            ("/friends#frag", nil, "/friends"),
            ("/a\\b", "@alex.test", "/a/b?ref=alex.test"),
            ("/profile/x?tab=a\\b", nil, "/profile/x?tab=a%5Cb"),
            ("/profile/a b", nil, "/profile/a%20b"),
            ("/profile/x/../y", nil, "/profile/y"),
            ("/profile/did:plc:mira/to.atpota.tracker.number/run/history", "@alex.test", "/profile/did:plc:mira/to.atpota.tracker.number/run/history?ref=alex.test"),
        ]
        for row in rows {
            #expect(landing(row.to, ref: row.ref) == row.dest, "to \(row.to ?? "(none)"), ref \(row.ref ?? "(none)")")
        }
    }

    // MARK: Each refusal: a shared link never leads off the app's own origin

    @Test func aToThatIsNotAPathLandsOnHome() {
        for to in ["https://evil.test/", "http:/x", "profile/x", "evil.test", "javascript:alert(1)", "data:text/html,x", "to.atpota.tracker://oauth/callback",
                   "at://did:plc:me/x/y", "?session=1", "#x", ".", "../x", " /x", "\t/x", "\u{0}/x", "\\x", "\\\\evil.test", "\\/evil.test"] {
            #expect(landing(to) == "/", "to \(String(reflecting: to))")
            #expect(landing(to, ref: "@alex.test") == "/?ref=alex.test", "to \(String(reflecting: to)) with a referrer")
        }
        // No `to`, or an empty one, is Home too.
        #expect(landing(nil) == "/")
        #expect(landing("") == "/")
        #expect(site.shareDestination(query: []) == "/")
    }

    @Test func twoSlashesNameAnotherSite() {
        for to in ["//evil.test/x", "//evil.test", "//evil.test?x=1", "//evil.test#f", "//EVIL.test/", "//evil.test:443/x", "//evil.test./", "////evil.test",
                   "///profile/x", "//user@evil.test/x", "//%65vil.test/x"] {
            #expect(landing(to) == "/", "to \(to)")
        }
        // Nothing of the other site's address is kept, not its path and not its query.
        #expect(landing("//evil.test/profile/x?tab=1", ref: "@alex.test") == "/?ref=alex.test")
    }

    @Test func aBackslashIsASlashToABrowser() {
        for to in ["/\\evil.test/x", "/\\/evil.test", "/\\\\evil.test", "/\\/\\evil.test", "//evil.test\\x"] {
            #expect(landing(to) == "/", "to \(to)")
        }
        // Inside a path it only separates.
        #expect(landing("/a\\b") == "/a/b")
        #expect(landing("/a\\..\\b") == "/b")
        // In a query it is data.
        #expect(landing("/x?tab=a\\b") == "/x?tab=a%5Cb")
    }

    @Test func aTabOrLineBreakBetweenSlashesIsNotThere() {
        // A browser takes every tab and line break out of an address before it reads it.
        for to in ["/\t/evil.test", "/\n/evil.test", "/\r\\evil.test", "//\tevil.test/x", "/\t\n\r/evil.test"] {
            #expect(landing(to) == "/", "to \(String(reflecting: to))")
        }
        #expect(landing("/a\tb") == "/ab")
        // Spaces and controls at the end come off.
        #expect(landing("/x \n") == "/x")
    }

    @Test func dotSegmentsCannotClimbToASecondSlash() {
        // What is left starting with "//" would be a site to a browser: it starts with one.
        #expect(landing("/x/..//evil.test") == "/evil.test")
        #expect(landing("/.//evil.test") == "/evil.test")
        #expect(landing("/..//evil.test") == "/evil.test")
        #expect(landing("/%2e%2e//evil.test") == "/evil.test")
        #expect(landing("/x/%2E%2E//evil.test/y") == "/evil.test/y")
        #expect(landing("/./\\evil.test") == "/evil.test")
        #expect(landing("/a/../..//evil.test") == "/evil.test")
        // The dots themselves, plain and escaped, in either case.
        #expect(landing("/profile/x/../y") == "/profile/y")
        #expect(landing("/a/%2E./b") == "/b")
        #expect(landing("/a/.%2e") == "/")
        #expect(landing("/a/./b/.") == "/a/b/")
        #expect(landing("/../../x") == "/x")
        #expect(landing("/..") == "/")
        // Three dots are a name.
        #expect(landing("/a/.../b") == "/a/.../b")
    }

    @Test func aUserBeforeTheHostDoesNotMakeItThisSite() {
        #expect(landing("//app.test@evil.test/x") == "/")
        #expect(landing("//app.test:443@evil.test/x") == "/")
        #expect(landing("//evil.test\\@app.test/x") == "/")
        // The other way round it is this site, and the user is not kept.
        #expect(landing("//user@app.test/x") == "/x")
    }

    @Test func aToNoBrowserCanReadLandsOnHome() {
        // The web page throws here and sends the person nowhere (06 §2.21).
        for to in ["//", "/\\", "//a b/", "//[::1", "//:80/x", "//@/x", "//evil.test:99999/", "//evil.test:8a/", "//a%2Fb/x", "//%9b/x", "///?#"] {
            #expect(landing(to) == "/", "to \(to)")
            #expect(landing(to, ref: "@alex.test") == "/?ref=alex.test", "to \(to) with a referrer")
        }
    }

    @Test func thisSiteNamedIsAPathOnIt() {
        #expect(landing("//app.test/x") == "/x")
        #expect(landing("//app.test") == "/")
        #expect(landing("//APP.TEST:443/x?a=1") == "/x?a=1")
        #expect(landing("//app.test\\x") == "/x")
        #expect(landing("//%61pp.test/x") == "/x")
        // And still cannot leave by a second slash.
        #expect(landing("//app.test//evil.test") == "/evil.test")
        #expect(landing("//app.test/..//evil.test") == "/evil.test")
        // Another port, or a trailing dot, is another site.
        #expect(landing("//app.test:8080/x") == "/")
        #expect(landing("//app.test:80/x") == "/")
        #expect(landing("//app.test./x") == "/")
        // A site with a port of its own.
        let local = AppLinks(origin: "http://localhost:3000")
        #expect(landing("//localhost:3000/x", on: local) == "/x")
        #expect(landing("//localhost/x", on: local) == "/")
        #expect(landing("//app.test/x", on: local) == "/")
        // A site named by its address, in any spelling a browser reads as that address.
        let numbered = AppLinks(origin: "http://127.0.0.1:3000")
        #expect(landing("//127.0.0.1:3000/x", on: numbered) == "/x")
        #expect(landing("//0x7f.1:3000/x", on: numbered) == "/x")
        #expect(landing("//127.0.0.2:3000/x", on: numbered) == "/")
    }

    @Test func aHostOnlyIDNAMapsOntoThisSiteIsAnotherSite() {
        // The page runs a host through IDNA before it asks whose it is; the port compares it as written,
        // lowercased and unescaped (06 §2.21). Each of these is `/x` on the web and Home here: never
        // another site, never a session.
        #expect(landing("//\u{FF41}\u{FF50}\u{FF50}.\u{FF54}\u{FF45}\u{FF53}\u{FF54}/x") == "/")        // app.test in fullwidth letters
        #expect(landing("//APP\u{3002}test/x") == "/")                                                    // an ideographic full stop
        #expect(landing("//a\u{AD}pp.test/x") == "/")                                                     // a soft hyphen
        #expect(landing("//\\a\u{FEFF}pp.test/[", ref: "@alex.test") == "/?ref=alex.test")
        // A site whose own name is not ASCII: the same site only when the link spells it as the origin does.
        let named = AppLinks(origin: "https://xn--bcher-kva.de")
        #expect(landing("//xn--bcher-kva.de/x", on: named) == "/x")
        #expect(landing("//XN--BCHER-KVA.de:443/x", on: named) == "/x")
        #expect(landing("//bücher.de/x", on: named) == "/")
        let written = AppLinks(origin: "https://bücher.de")
        #expect(landing("//bücher.de/x", on: written) == "/x")
        #expect(landing("//BÜCHER.de/x", on: written) == "/x")
        #expect(landing("//xn--bcher-kva.de/x", on: written) == "/")
        // A path on the site is the same path whatever the site is called.
        #expect(landing("/x?session=s&tab=1", ref: "@alex.test", on: written) == "/x?tab=1&ref=alex.test")
    }

    @Test func aSignInsOwnParamsNeverRide() {
        #expect(landing("/profile/did:plc:me?session=abc&did=did:plc:evil&signin=n&error=e&tab=1") == "/profile/did:plc:me?tab=1")
        #expect(landing("/x?a=1&session=s&b=2&did=d&c=3&signin=n&d=4&error=e") == "/x?a=1&b=2&c=3&d=4")
        #expect(landing("/x?session=1&session=2") == "/x")
        #expect(landing("/x?session") == "/x")
        #expect(landing("/?session=1") == "/")
        // Escaped, the name is the same name once the query is read.
        #expect(landing("/x?%73ession=1&d%69d=2&sign%69n=3&%65rror=4") == "/x")
        // Another case is another name, which the app's sign-in does not read either.
        #expect(landing("/x?Session=1&DID=2") == "/x?Session=1&DID=2")
        // The link's own query is not the destination's: only `to` and `ref` are read from it.
        #expect(site.shareDestination(query: [("session", "abc"), ("did", "did:plc:evil"), ("to", "/x"), ("signin", "n"), ("error", "e")]) == "/x")
    }

    @Test func theReferrerIsTheLinksOwn() {
        #expect(landing("/profile/x?ref=old", ref: "new") == "/profile/x?ref=new")
        #expect(landing("/x?ref=a&b=1&ref=c", ref: "@r") == "/x?ref=r&b=1")
        #expect(landing("/x", ref: "@alex.test") == "/x?ref=alex.test")
        #expect(landing("/x", ref: "@@x") == "/x?ref=%40x")
        // No referrer of its own: the one inside `to` stays.
        #expect(landing("/x?ref=old") == "/x?ref=old")
        #expect(landing("/x?ref=old", ref: "") == "/x?ref=old")
        #expect(landing("/x?ref=old", ref: "@") == "/x?ref=old")
        // The first `to` and the first `ref` are the ones read.
        #expect(site.shareDestination(query: [("to", "/y"), ("ref", "a"), ("ref", "b"), ("to", "/x")]) == "/y?ref=a")
    }

    @Test func theFragmentIsDroppedAndTheQueryWrittenAgain() {
        #expect(landing("/friends#frag") == "/friends")
        #expect(landing("/x?a=1#b=2") == "/x?a=1")
        #expect(landing("/x#?a=1") == "/x")
        #expect(landing("/x?") == "/x")
        #expect(landing("/x?&&") == "/x")
        #expect(landing("/x??a=1") == "/x?%3Fa=1")
        #expect(landing("/x?q=a+b%20c") == "/x?q=a+b+c")
        #expect(landing("/x?é=ü") == "/x?%C3%A9=%C3%BC")
        // A path keeps its escapes and gains them only where it must.
        #expect(landing("/profile/a b") == "/profile/a%20b")
        #expect(landing("/é") == "/%C3%A9")
        #expect(landing("/a%2Fb") == "/a%2Fb")
        #expect(landing("/%zz") == "/%zz")
    }

    @Test func withNoOriginThePathIsTheSame() {
        // 06 §2.21: the answer is a path, so the origin only decides what is another site.
        #expect(landing("/profile/did:plc:me?session=abc&tab=1", ref: "@alex.test", on: links) == "/profile/did:plc:me?tab=1&ref=alex.test")
        #expect(landing("/x/..//evil.test", on: links) == "/evil.test")
        #expect(landing("//evil.test/x", on: links) == "/")
        #expect(landing("//app.test/x", on: links) == "/")
        // An origin that is no http address is none.
        #expect(landing("//evil.test/x", on: AppLinks(origin: "not an origin")) == "/")
        #expect(landing("/a\\b", on: AppLinks(origin: "to.atpota.tracker://oauth")) == "/a/b")
    }

    // MARK: Against JS

    private struct Links: Decodable {
        var origins: [Origin]
        var og: [OG]
        var share: [Share]
        var app: [App]
        struct Origin: Decodable { var env: String?; var origin: String }
        struct OG: Decodable { var origin: String; var params: [[String?]]; var url: String }
        struct Share: Decodable { var origin: String; var params: [[String?]]; var ref: String?; var url: String }
        struct App: Decodable { var origin: String; var ref: String?; var path: String?; var params: [[String?]]?; var url: String }
    }

    private static func pairs(_ params: [[String?]]) throws -> [(String, String?)] {
        try params.map { pair in (try #require(pair[0]), pair[1]) }
    }

    @Test func linksMatchJS() throws {
        let fixture: Links = try JSLinksFixture.load("js-links-og")
        var rows = Mismatches()
        for row in fixture.origins {
            rows.checkText(AppLinks(origin: row.env).origin, row.origin, "the origin of \(row.env.map { String(reflecting: $0) } ?? "no VITE_APP_URL")")
        }
        for (index, row) in fixture.og.enumerated() {
            rows.checkText(AppLinks(origin: row.origin).ogImageURL(try Self.pairs(row.params)), row.url, "og[\(index)]")
        }
        for (index, row) in fixture.share.enumerated() {
            rows.checkText(AppLinks(origin: row.origin).shareURL(try Self.pairs(row.params), ref: row.ref), row.url, "share[\(index)]")
        }
        for (index, row) in fixture.app.enumerated() {
            let links = AppLinks(origin: row.origin)
            let params = try row.params.map(Self.pairs)
            // A key the JS was not given takes the default here too.
            let got: String
            switch (row.path, params) {
            case let (path?, params?): got = links.buildAppLink(ref: row.ref, path: path, params: params)
            case let (path?, nil): got = links.buildAppLink(ref: row.ref, path: path)
            case let (nil, params?): got = links.buildAppLink(ref: row.ref, params: params)
            case (nil, nil): got = links.buildAppLink(ref: row.ref)
            }
            rows.checkText(got, row.url, "app[\(index)]")
        }
        rows.report("AppLinks")
        #expect(rows.checked >= 380)
    }

    private struct Landings: Decodable {
        var sites: [Site]
        struct Site: Decodable { var origin: String; var rows: [Row] }
        struct Row: Decodable { var q: String; var dest: String?; var `throws`: Bool?; var idna: Bool?; var home: String? }
    }

    @Test func shareDestinationMatchesTheSharePage() throws {
        let fixture: Landings = try JSLinksFixture.load("js-links-share")
        var rows = Mismatches()
        var unreadable = 0
        var mapped = 0
        for site in fixture.sites {
            let links = AppLinks(origin: site.origin)
            for row in site.rows {
                let got = links.shareDestination(query: FormURLEncoding.decodeForm(row.q))
                // Where the page threw, the app lands where the link lands with its `to` taken out.
                if row.throws == true { unreadable += 1 }
                // So it does for a host that is this site's only once IDNA has mapped it, which the
                // page reads as this site and the port, with no IDNA, as another (06 §2.21).
                if row.idna == true {
                    mapped += 1
                    rows.check(row.dest == row.home, false, "\(row.q) is a row the page and the port read differently")
                }
                rows.checkText(got, row.throws == true || row.idna == true ? row.home : row.dest, "\(site.origin)/s?\(row.q)")

                // Whatever the link said: a path on this site, with no session in it.
                let bytes = Array(got.utf8)
                let onSite = bytes.first == UInt8(ascii: "/") && (bytes.count < 2 || (bytes[1] != UInt8(ascii: "/") && bytes[1] != UInt8(ascii: "\\")))
                rows.check(onSite, true, "\(got) is a path on this site (\(row.q))")
                let names = FormURLEncoding.decodeForm(got.utf8.firstIndex(of: UInt8(ascii: "?")).map { String(got[$0...]) } ?? "").map(\.0)
                rows.check(names.contains { ["session", "did", "signin", "error"].contains($0) }, false, "\(got) carries no sign-in (\(row.q))")
                rows.check(got.utf8.contains(UInt8(ascii: "#")), false, "\(got) has no fragment (\(row.q))")
            }
        }
        rows.report("AppLinks.shareDestination")
        #expect(rows.checked >= 4 * 600)
        #expect(unreadable >= 20, "the rows whose `to` no browser can read")
        #expect(mapped == 24, "the rows whose host only IDNA maps onto the site's")
        #expect(fixture.sites.map(\.origin) == ["https://app.test", "http://localhost:3000", "http://127.0.0.1:3000", "https://xn--bcher-kva.de"])
    }
}
