// 03-services.md §5.16: every row as `oauth-client-backend.js#readCallbackQuery`
// answers it (node 22), and the design check that a link signs nobody in.

import Foundation
import Testing
@testable import TrackerKit

struct CallbackQueryTests {
    @Test(arguments: [
        ("?x=1&signin=n1&session=T&did=D", CallbackTrip(found: true, session: "T", did: "D", signin: "n1", query: "x=1")),
        ("?signin=n1?error=access_denied", CallbackTrip(found: true, signin: "n1", error: "access_denied")),
        ("?tab=1&signin=n1?error=x", CallbackTrip(found: true, signin: "n1", error: "x", query: "tab=1")),
        ("?x=1?signin=n2?error=y", CallbackTrip(found: true, signin: "n2?error=y", query: "x=1")),
        ("", CallbackTrip()),
        (nil, CallbackTrip()),
        ("?group=at%3A%2F%2Fx", CallbackTrip(query: "group=at%3A%2F%2Fx")),
        ("?session=", CallbackTrip(found: true)),
        ("session=T&did=did%3Aplc%3Aa", CallbackTrip(found: true, session: "T", did: "did:plc:a")),
        ("?error=User+denied+it", CallbackTrip(found: true, error: "User denied it")),
        ("?error=User%20denied%20it", CallbackTrip(found: true, error: "User denied it")),
        ("?q=a b&ref=mira.test&session=T", CallbackTrip(found: true, session: "T", query: "q=a+b&ref=mira.test")),
        ("?a=~&b=%7E&c=x%2By", CallbackTrip(query: "a=%7E&b=%7E&c=x%2By")),
        ("?session=T1&session=T2&did=D", CallbackTrip(found: true, session: "T1", did: "D")),
        ("?ref=mira&signin=n1&session=T&did=did%3Aplc%3Aalice&error=",
         CallbackTrip(found: true, session: "T", did: "did:plc:alice", signin: "n1", query: "ref=mira")),
        // What `URLSearchParams#set` does with the part past a second "?":
        // the first of a name takes the value, the others go, a new one joins the end.
        ("?a=1&b=2&a=3?a=9&c=4&c=5", CallbackTrip(query: "a=9&b=2&c=5")),
        ("??x=1", CallbackTrip(query: "x=1")),
    ] as [(String?, CallbackTrip)])
    func reads(_ query: String?, _ trip: CallbackTrip) {
        #expect(CallbackQuery.read(query) == trip)
    }

    @Test func params() {
        #expect(CallbackQuery.params == ["session", "did", "signin", "error"])
    }

    @Test func strips() throws {
        func stripped(_ s: String) throws -> String { CallbackQuery.stripped(try #require(URL(string: s))).absoluteString }
        #expect(try stripped("https://app.example/profile/did:plc:mira?session=TOKEN&did=did:plc:evil&tab=1#x")
            == "https://app.example/profile/did:plc:mira?tab=1#x")
        #expect(try stripped("https://app.example/challenge/did:plc:a/3k?ref=%40mira&signin=n1")
            == "https://app.example/challenge/did:plc:a/3k?ref=%40mira")
        let group = "https://app.example/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fspace%2Fto.atpota.tracker.group%2F3kg"
        #expect(try stripped(group) == group)
        // Nothing of the trip's, so nothing is written again.
        #expect(try stripped("https://app.example/x?q=a%20b&t=~") == "https://app.example/x?q=a%20b&t=~")
        // Nothing left: no "?" either.
        #expect(try stripped("https://app.example/profile/did:plc:mira?session=EVIL&did=did:plc:evil")
            == "https://app.example/profile/did:plc:mira")
        #expect(try stripped("https://app.example/x?error=e#top") == "https://app.example/x#top")
    }

    @Test func readsAnAddress() throws {
        let trip = CallbackQuery.read(url: try #require(URL(string: "to.atpota.tracker://oauth/callback?session=abc&did=did%3Aplc%3Ax")))
        #expect(trip == CallbackTrip(found: true, session: "abc", did: "did:plc:x"))
        #expect(CallbackQuery.read(url: try #require(URL(string: "https://app.example/x"))) == CallbackTrip())
    }

    /// check-shell's "a stranger's link signs nobody in", as §2.5 has it here:
    /// a link the app was handed is stripped, and nothing but the auth sheet's
    /// own answer reaches `completeSignIn`.
    @Test func aLinkSignsNobodyIn() async throws {
        let link = try #require(URL(string: "https://app.test/profile/did:plc:mira?session=abc&did=did:plc:x&x=1"))
        let out = BFFRig()
        #expect(CallbackQuery.stripped(link).absoluteString == "https://app.test/profile/did:plc:mira?x=1")
        #expect(await out.client.initialize().authenticated == false)
        #expect(out.tokens.tokenDids().isEmpty && out.tokens.activeDid() == nil && out.net.requests.isEmpty)

        let me = await BFFRig.signedIn("did:plc:me", token: "MINE")
        #expect(CallbackQuery.read(url: CallbackQuery.stripped(link)).found == false)
        #expect(me.tokens.activeDid() == "did:plc:me" && me.tokens.token(for: "did:plc:x") == nil)
        #expect(me.net.requests.map(\.bearer) == ["MINE"])
    }
}
