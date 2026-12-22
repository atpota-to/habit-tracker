// The app's own links (docs/ios/port/06-utils-social.md §5.3; scripts/
// check-social-models.mjs, check-sharing.mjs "routes"). A row of
// `shareDestination` is what `api/share.js` hands `location.replace`; the rows
// past §5.3's are the same handler's under Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OGTests {
    private let links = AppLinks(origin: nil)

    @Test func shareURLs() {
        #expect(links.shareURL([("kind", "challenge"), ("title", "Autumn kilometres"),
                                ("to", "/profile/did:plc:mira/to.atpota.tracker.challenge/c1")], ref: "@alex.test")
            == "/s?kind=challenge&title=Autumn+kilometres&to=%2Fprofile%2Fdid%3Aplc%3Amira%2Fto.atpota.tracker.challenge%2Fc1&ref=alex.test")
        #expect(links.ogImageURL([("kind", "log"), ("title", "B"), ("subtitle", "1 chart"), ("handle", nil)])
            == "/api/og?kind=log&title=B&subtitle=1+chart")
        #expect(AppLinks(origin: "https://app.test/").shareURL([("title", "x")], ref: nil) == "https://app.test/s?title=x")
        #expect(links.buildAppLink(ref: "@alex", path: "invite", params: [("c", "at://x"), ("e", "")])
            == "/invite?ref=alex&c=at%3A%2F%2Fx")
        #expect(AppLinks(origin: "https://app.test").buildAppLink(ref: nil) == "https://app.test/")
    }

    // MARK: Where a /s link leads

    private static let destinations: [(to: String?, ref: String?, want: String)] = [
        ("/profile/did:plc:mira/to.atpota.tracker.challenge/c1", "alex.test",
         "/profile/did:plc:mira/to.atpota.tracker.challenge/c1?ref=alex.test"),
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
        ("/profile/did:plc:mira/to.atpota.tracker.number/run/history", "@alex.test",
         "/profile/did:plc:mira/to.atpota.tracker.number/run/history?ref=alex.test"),
        // Node 22's handler, past the table.
        ("/a?x=b c&d&&e=%zz", nil, "/a?x=b+c&d=&e=%25zz"),
        ("/é/😀?q=é", nil, "/%C3%A9/%F0%9F%98%80?q=%C3%A9"),
        ("/a\tb\nc", nil, "/abc"),
        ("/a/%2e%2E/b/./c/.", nil, "/b/c/"),
        ("//APP.TEST:443/x", nil, "/x"),
        ("//u:p@app.test/x", nil, "/x"),
        ("//app.test:444/x", nil, "/"),
        ("//app.test./x", nil, "/"),
        ("/x?a=1#session", nil, "/x?a=1"),
        ("/a", "@@x", "/a?ref=%40x"),
        ("/a", "a b&c", "/a?ref=a+b%26c"),
        ("/a?ref=1&ref=2&z=3", "n", "/a?ref=n&z=3"),
        ("/a??b=1", nil, "/a?%3Fb=1"),
        ("/a?", nil, "/a"),
        (" /a", nil, "/"),
    ]

    @Test func shareDestinations() {
        let links = AppLinks(origin: "https://app.test")
        for row in Self.destinations {
            var query = [("kind", "log")]
            if let to = row.to { query.append(("to", to)) }
            if let ref = row.ref { query.append(("ref", ref)) }
            #expect(links.shareDestination(query: query) == row.want, "\(row.to ?? "nil")")
        }
        #expect(links.shareDestination(query: [("to", "/a"), ("to", "/b"), ("ref", "x"), ("ref", "y")]) == "/a?ref=x")
    }

    /// `//` is no address: the web's page fails there, the app goes Home.
    @Test func anUnreadableDestinationIsHome() {
        for to in ["//", "///", "//a b/x"] {
            #expect(AppLinks(origin: "https://app.test").shareDestination(query: [("to", to)]) == "/", "\(to)")
        }
    }

    /// Only the web origin's own pages, whichever origin that is.
    @Test func theOriginDecidesWhatIsOffSite() {
        #expect(AppLinks(origin: nil).shareDestination(query: [("to", "/profile/x?tab=1")]) == "/profile/x?tab=1")
        #expect(AppLinks(origin: nil).shareDestination(query: [("to", "//app.test/x")]) == "/")
        let local = AppLinks(origin: "http://localhost:3000/")
        #expect(local.shareDestination(query: [("to", "//localhost:3000/x")]) == "/x")
        #expect(local.shareDestination(query: [("to", "//localhost/x")]) == "/")
        #expect(AppLinks(origin: "http://app.test").shareDestination(query: [("to", "//app.test:80/x")]) == "/x")
    }

    @Test func decodedFromALink() {
        let query = FormURLEncoding.decodeForm("kind=log&to=%2Fprofile%2Falex%3Ftab%3Da%2Bb&ref=%40mira.test")
        #expect(AppLinks(origin: "https://app.test").shareDestination(query: query) == "/profile/alex?tab=a+b&ref=mira.test")
    }

    // MARK: The card's route

    /// check-sharing.mjs' 10 km loop, as a watch records it.
    static let loop: [GeoPoint] = (0 ... 800).map { i in
        let a = Double(i) / 800 * 2 * Double.pi
        let r = 0.0135 + 0.003 * sin(3 * a)
        return GeoPoint(lat: 51.5 + r * sin(a), lon: -0.12 + 1.6 * r * (cos(a) - 1))
    }

    @Test func routeParam() throws {
        for line in [nil, "", "not a polyline!"] { #expect(AppLinks.ogRouteParam(line) == nil) }
        // Under two points once the extra 25 m are cut.
        #expect(AppLinks.ogRouteParam("oakyH~lVo{A?") == nil)
        #expect(AppLinks.ogRouteParam("ktjyH~lVcfB??_dD") == nil)

        let stored = try #require(WorkoutRoute.storedRoute(Self.loop, visibility: .public))
        let polyline = try #require(stored.polyline)
        #expect(polyline.count == 508 && polyline.hasPrefix("atjyHnvVaCjA_CrAyBzA") && polyline.hasSuffix("wBsB"))
        #expect(stored.trimmed == 500)
        let param = try #require(AppLinks.ogRouteParam(polyline))
        #expect(param == #"i~l^dkAYPURSTQTKVGTCLAT?N@LLj@BP@P@PAn@O`DE`B?p@?l@Bh@Bj@Dd@Fb@J^HVLTJLNJPBNAFAHELGXYVa@Vi@Rm@Pm@b@{AJ]LWLQDEHAPAPBn@RRDTBRAPENMFIBGHYB[@[A]C_@Ea@Ig@Kg@Oe@Ww@Qc@We@Ua@Yc@W]W["#)
        #expect(param.count == 174)
        let drawn = WorkoutRoute.decodePolyline(param, precision: 4)
        #expect(drawn.count == 71)
        #expect(WorkoutRoute.encodePolyline(drawn, precision: 4) == param)
        for p in drawn {
            for end in [Self.loop[0], Self.loop[800]] {
                #expect(WorkoutRoute.haversine(GeoPoint(lat: p.lat, lon: p.lon), end) >= 500)
            }
        }
    }
}
