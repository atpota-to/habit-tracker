import Foundation
import Testing
import TrackerKit

/// The sign-in trip's parameters on an address (03 §5.16):
/// `CallbackQuery.read`, `read(url:)` and `stripped` against
/// oauth-client-backend.js#readCallbackQuery. First the spec's own table
/// and examples, then every row of `js-callback-query.json`, which
/// `ios/Tools/trackerkit-data/callback.mjs` wrote by running the JS.
///
/// The web's nonce vectors (`addPendingSignIn`, `claimPendingSignIn`) are
/// not ported: the port has no nonce (03 §2.5).
@Suite struct CallbackQueryTests {
    private func trip(_ found: Bool, session: String = "", did: String = "", signin: String = "", error: String = "",
                      query: String = "") -> CallbackTrip {
        CallbackTrip(found: found, session: session, did: did, signin: signin, error: error, query: query)
    }

    // MARK: 03 §5.16, the table

    @Test func theTripsParametersAndTheQueryWithoutThem() {
        #expect(CallbackQuery.read("?x=1&signin=n1&session=T&did=D") == trip(true, session: "T", did: "D", signin: "n1", query: "x=1"))
        #expect(CallbackQuery.read("?signin=n1?error=access_denied") == trip(true, signin: "n1", error: "access_denied"))
        #expect(CallbackQuery.read("?tab=1&signin=n1?error=x") == trip(true, signin: "n1", error: "x", query: "tab=1"))
        // Only the first extra "?" splits.
        #expect(CallbackQuery.read("?x=1?signin=n2?error=y") == trip(true, signin: "n2?error=y", query: "x=1"))
        #expect(CallbackQuery.read("") == trip(false))
        #expect(CallbackQuery.read(nil) == trip(false))
        #expect(CallbackQuery.read("?group=at%3A%2F%2Fx") == trip(false, query: "group=at%3A%2F%2Fx"))
        #expect(CallbackQuery.read("?session=") == trip(true))
        // No "?" at the front.
        #expect(CallbackQuery.read("session=T&did=did%3Aplc%3Aa") == trip(true, session: "T", did: "did:plc:a"))
        #expect(CallbackQuery.read("?error=User+denied+it") == trip(true, error: "User denied it"))
        #expect(CallbackQuery.read("?error=User%20denied%20it") == trip(true, error: "User denied it"))
        #expect(CallbackQuery.read("?q=a b&ref=mira.test&session=T") == trip(true, session: "T", query: "q=a+b&ref=mira.test"))
        #expect(CallbackQuery.read("?a=~&b=%7E&c=x%2By") == trip(false, query: "a=%7E&b=%7E&c=x%2By"))
        // The first wins, and all of them are removed.
        #expect(CallbackQuery.read("?session=T1&session=T2&did=D") == trip(true, session: "T1", did: "D"))
        #expect(CallbackQuery.read("?ref=mira&signin=n1&session=T&did=did%3Aplc%3Aalice&error=")
            == trip(true, session: "T", did: "did:plc:alice", signin: "n1", query: "ref=mira"))
    }

    @Test func theFourParametersAreTheWebsInItsOrder() throws {
        #expect(CallbackQuery.params == ["session", "did", "signin", "error"])
        #expect(CallbackQuery.params == (try Fixture.load()).params)
    }

    // MARK: 03 §5.16, stripped

    @Test func aReceivedAddressLosesTheFour() throws {
        let link = try #require(URL(string: "https://app.example/profile/did:plc:mira?session=TOKEN&did=did:plc:evil&tab=1#x"))
        #expect(CallbackQuery.stripped(link).absoluteString == "https://app.example/profile/did:plc:mira?tab=1#x")

        // The pending `ref` is still there to be captured afterwards.
        let invite = try #require(URL(string: "https://app.example/challenge/did:plc:a/3k?ref=%40mira&signin=n1"))
        #expect(CallbackQuery.stripped(invite).absoluteString == "https://app.example/challenge/did:plc:a/3k?ref=%40mira")

        // With none of the four, the address comes back as it was.
        let group = try #require(
            URL(string: "https://app.example/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fspace%2Fto.atpota.tracker.group%2F3kg"))
        #expect(CallbackQuery.stripped(group) == group)
        #expect(CallbackQuery.stripped(group).absoluteString
            == "https://app.example/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fspace%2Fto.atpota.tracker.group%2F3kg")
    }

    // MARK: 03 §5.16, what completeSignIn reads, and the design check

    /// 03 §5.2 row 2's callback: the DID arrives form-encoded, as the
    /// backend's `searchParams.set` writes it.
    @Test func theCallbackAddressIsReadStillEncoded() throws {
        let callback = try #require(URL(string: "tracker://oauth/callback?session=abc&did=did%3Aplc%3Ax"))
        #expect(CallbackQuery.read(url: callback) == trip(true, session: "abc", did: "did:plc:x"))
        // The app's own scheme (00 C-15), and a token as the backend makes one.
        let token = String(repeating: "0123456789abcdef", count: 4)
        let own = try #require(URL(string: "to.atpota.tracker://oauth/callback?session=\(token)&did=did%3Aplc%3Aalice"))
        #expect(CallbackQuery.read(url: own) == trip(true, session: token, did: "did:plc:alice"))
        // The error redirects (callback.js#withError): "+" is a space, so
        // the query is read as form data and not as `URL.query` decodes it.
        let denied = try #require(URL(string: "to.atpota.tracker://oauth/callback?error=User+denied+it"))
        #expect(CallbackQuery.read(url: denied) == trip(true, error: "User denied it"))
        let failed = try #require(URL(string: "to.atpota.tracker://oauth/callback?error=Authentication+failed%3A+boom%2C+a%2Bb"))
        #expect(CallbackQuery.read(url: failed) == trip(true, error: "Authentication failed: boom, a+b"))
        // An address with no query at all.
        let bare = try #require(URL(string: "to.atpota.tracker://oauth/callback"))
        #expect(CallbackQuery.read(url: bare) == trip(false))
    }

    /// The §2.5 rule, as far as this file goes: a universal link carrying
    /// someone's session is stripped, and stripping reads and writes
    /// nothing else. (Nothing here takes a token store or a transport;
    /// `BFFClientTests` holds the client's half.)
    @Test func aLinkCarryingASessionIsOnlyStripped() throws {
        let tokens = InMemorySessionTokenStore()
        tokens.setToken("MINE", for: "did:plc:me")
        let transport = MockTransport()

        let link = try #require(URL(string: "https://app.example/profile/did:plc:mira?session=abc&did=did:plc:x"))
        let stripped = CallbackQuery.stripped(link)
        #expect(stripped.absoluteString == "https://app.example/profile/did:plc:mira")
        #expect(CallbackQuery.read(url: stripped) == trip(false))

        #expect(tokens.activeDid() == "did:plc:me")
        #expect(tokens.token(for: "did:plc:me") == "MINE")
        #expect(tokens.token(for: "did:plc:x") == nil)
        #expect(transport.requests.isEmpty)
    }

    // MARK: stripped, outside the query

    @Test func everythingOutsideTheQueryIsKeptAsItWasSpelled() throws {
        func stripped(_ address: String) throws -> String {
            CallbackQuery.stripped(try #require(URL(string: address), "\(address) is no URL")).absoluteString
        }
        // The fragment, and a "?" or a parameter inside it, are the fragment's.
        #expect(try stripped("https://app.example/x?session=T#top") == "https://app.example/x#top")
        #expect(try stripped("https://app.example/x?session=T#") == "https://app.example/x#")
        #expect(try stripped("https://app.example/x?session=T&a=1#frag?session=U&did=D") == "https://app.example/x?a=1#frag?session=U&did=D")
        #expect(try stripped("https://app.example/x#frag?session=U&did=D") == "https://app.example/x#frag?session=U&did=D")
        #expect(try stripped("https://app.example/x#session=T") == "https://app.example/x#session=T")
        #expect(try stripped("https://app.example/x?#session=T") == "https://app.example/x?#session=T")
        // A scheme, a host, a port, a user and a path are not respelled.
        #expect(try stripped("HTTPS://User:pw@App.Example:8443/a/../b/./c?session=T#f") == "HTTPS://User:pw@App.Example:8443/a/../b/./c#f")
        #expect(try stripped("https://app.example/profile/did%3Aplc%3Amira?did=D&tab=2") == "https://app.example/profile/did%3Aplc%3Amira?tab=2")
        #expect(try stripped("https://app.example?session=T") == "https://app.example")
        #expect(try stripped("https://app.example/?error=access_denied") == "https://app.example/")
        #expect(try stripped("mailto:a@b.c?session=T&subject=Hi") == "mailto:a@b.c?subject=Hi")
        // An address with no host of its own.
        #expect(try stripped("/profile/x?session=T&tab=2") == "/profile/x?tab=2")
        #expect(try stripped("?tab=2&session=T") == "?tab=2")
        // Nothing is left of an address that was only the four.
        #expect(try stripped("?session=T&did=D") == "?")
        // The joined-as-text address of the backend's error redirect.
        #expect(try stripped("https://app.example/profile/x?tab=1&signin=n1?error=Denied") == "https://app.example/profile/x?tab=1")
    }

    /// What is left of the query is written again as form data, but only
    /// when one of the four was found.
    @Test func theRestOfTheQueryIsRewrittenOnlyWhenOneWasFound() throws {
        let kept = try #require(URL(string: "https://app.example/x?a=~&b=%7e&c=x%2By&d"))
        #expect(CallbackQuery.stripped(kept) == kept)
        #expect(CallbackQuery.stripped(kept).absoluteString == "https://app.example/x?a=~&b=%7e&c=x%2By&d")
        let rewritten = try #require(URL(string: "https://app.example/x?a=~&b=%7e&c=x%2By&d&session=T"))
        #expect(CallbackQuery.stripped(rewritten).absoluteString == "https://app.example/x?a=%7E&b=%7E&c=x%2By&d=")
        // An empty query, and none.
        let empty = try #require(URL(string: "https://app.example/x?"))
        #expect(CallbackQuery.stripped(empty) == empty)
        let none = try #require(URL(string: "https://app.example/x"))
        #expect(CallbackQuery.stripped(none) == none)
    }

    /// An address made relative to a base is read, and comes back, as the
    /// address it stands for.
    @Test func anAddressWithABaseIsReadWhole() throws {
        let base = try #require(URL(string: "https://app.example/base/?b=2"))
        let relative = try #require(URL(string: "x?session=T&tab=1", relativeTo: base))
        #expect(CallbackQuery.read(url: relative) == trip(true, session: "T", query: "tab=1"))
        #expect(CallbackQuery.stripped(relative).absoluteString == "https://app.example/base/x?tab=1")
        let plain = try #require(URL(string: "x?tab=1", relativeTo: base))
        #expect(CallbackQuery.stripped(plain) == plain)
    }

    /// An address's `search` has its "?" in front, and only that one is
    /// the search's own: a query that starts with a "?" itself keeps it,
    /// and it is the cut between the two parts.
    @Test func aQueryThatStartsWithAQuestionMarkOfItsOwn() throws {
        let url = try #require(URL(string: "https://app.example/x??did&a=1&did=null"))
        #expect(CallbackQuery.read(url: url) == trip(true, did: "null", query: "a=1"))
        #expect(CallbackQuery.stripped(url).absoluteString == "https://app.example/x?a=1")
        #expect(CallbackQuery.read("??did&a=1&did=null") == trip(true, did: "null", query: "a=1"))
        // The same query without the search's "?" is another search: one part, where the first `did` is read.
        #expect(CallbackQuery.read("?did&a=1&did=null") == trip(true, query: "a=1"))
        let two = try #require(URL(string: "https://app.example/x??session=T1&session=T2#top"))
        #expect(CallbackQuery.read(url: two) == trip(true, session: "T2"))
        #expect(CallbackQuery.stripped(two).absoluteString == "https://app.example/x#top")
    }

    // MARK: read, the corners

    /// `has`, `get` and `set` tell names apart by code unit: two spellings
    /// of one character are two names, where Swift's `==` calls them one.
    @Test func namesAreToldApartByCodeUnit() {
        // é composed, then decomposed: the second part sets only its own.
        #expect(CallbackQuery.read("?e\u{301}=1&\u{E9}=2?\u{E9}=3").query == "e%CC%81=1&%C3%A9=3")
        #expect(CallbackQuery.read("?\u{E9}=1&e\u{301}=2?e\u{301}=3").query == "%C3%A9=1&e%CC%81=3")
        // The Kelvin sign is not K.
        #expect(CallbackQuery.read("?K=1&\u{212A}=2?\u{212A}=3").query == "K=1&%E2%84%AA=3")
        // A "?" followed by a combining mark is still the "?".
        #expect(CallbackQuery.read("?\u{301}session=T") == trip(false, query: "%CC%81session=T"))
        #expect(CallbackQuery.read("?a=1?\u{301}session=T").query == "a=1&%CC%81session=T")
        // A name is one of the four only as it is spelled, once decoded.
        #expect(CallbackQuery.read("?%73ession=T&d%69d=D") == trip(true, session: "T", did: "D"))
        #expect(CallbackQuery.read("?Session=T&DID=D&session+=x") == trip(false, query: "Session=T&DID=D&session+=x"))
    }

    /// `URLSearchParams#set`: the first pair of the name takes the value,
    /// the later ones go, and a new name is added at the end.
    @Test func theSecondPartIsSetOverTheFirst() {
        #expect(CallbackQuery.read("?a=1&b=2&a=3&c=4&a=5?c=9&a=8&d=7").query == "a=8&b=2&c=9&d=7")
        #expect(CallbackQuery.read("?a=1&a=2&a=3").query == "a=1&a=2&a=3")
        #expect(CallbackQuery.read("?a=1?b=2&b=3").query == "a=1&b=3")
        #expect(CallbackQuery.read("?session=T&x=1?session=U") == trip(true, session: "U", query: "x=1"))
        #expect(CallbackQuery.read("?error=first?error=") == trip(true))
        // A second "?" right after the first is the start of the second part.
        #expect(CallbackQuery.read("?a=1??b=2").query == "a=1&b=2")
        #expect(CallbackQuery.read("?a=1???b=2").query == "a=1&%3Fb=2")
        #expect(CallbackQuery.read("??session=T") == trip(true, session: "T"))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var params: [String]
        var rows: [Row]
        var urls: [Address]

        struct Row: Decodable {
            var s: String?
            var found: Bool
            var session: String
            var did: String
            var signin: String
            var error: String
            var query: String
        }

        struct Address: Decodable {
            var url: String
            var found: Bool
            var session: String
            var did: String
            var signin: String
            var error: String
            var out: String
        }

        /// The folder a larger run of the same exporter was written to,
        /// when the environment names one (`callback.mjs#build`). The
        /// committed file is a few hundred rows; this is how tens of
        /// thousands are compared without committing them.
        static let override = ProcessInfo.processInfo.environment["TRACKERKIT_CALLBACK_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

        static func load() throws -> Fixture {
            guard let override else { return try JSCoreFixture.load("js-callback-query") }
            let url = URL(fileURLWithPath: override).appendingPathComponent("js-callback-query.json")
            return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        }
    }

    @Test func readMatchesJS() throws {
        let fixture = try Fixture.load()
        var rows = Mismatches()
        for row in fixture.rows {
            let name = "readCallbackQuery(\(row.s.map { String(reflecting: $0) } ?? "null"))"
            let trip = CallbackQuery.read(row.s)
            rows.check(trip.found, row.found, "\(name).found")
            rows.checkText(trip.session, row.session, "\(name).session")
            rows.checkText(trip.did, row.did, "\(name).did")
            rows.checkText(trip.signin, row.signin, "\(name).signin")
            rows.checkText(trip.error, row.error, "\(name).error")
            rows.checkText(trip.query, row.query, "\(name).search")
        }
        rows.report("CallbackQuery.read")
        #expect(fixture.rows.count >= 400)
    }

    @Test func wholeAddressesMatchJS() throws {
        let fixture = try Fixture.load()
        var rows = Mismatches()
        for row in fixture.urls {
            let name = String(reflecting: row.url)
            guard let url = URL(string: row.url) else {
                rows.check("no URL", "a URL", "URL(string: \(name))")
                continue
            }
            let trip = CallbackQuery.read(url: url)
            rows.check(trip.found, row.found, "\(name) found")
            rows.checkText(trip.session, row.session, "\(name) session")
            rows.checkText(trip.did, row.did, "\(name) did")
            rows.checkText(trip.signin, row.signin, "\(name) signin")
            rows.checkText(trip.error, row.error, "\(name) error")
            let stripped = CallbackQuery.stripped(url)
            if row.found {
                rows.checkText(stripped.absoluteString, row.out, "\(name) stripped")
            } else {
                // The web leaves such an address alone, and so does this:
                // the same URL, not one written again.
                rows.check(stripped == url && stripped.absoluteString == url.absoluteString, true, "\(name) left as it was")
            }
        }
        rows.report("CallbackQuery.read(url:) and stripped")
        #expect(fixture.urls.count >= 150)
    }
}
