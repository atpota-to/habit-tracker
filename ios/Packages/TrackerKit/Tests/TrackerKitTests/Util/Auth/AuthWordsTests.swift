// AuthWords and PDSHosts (docs/ios/port/11-screens-home-checkin.md §11.1,
// §11.2; scripts/check-shell.mjs `auth · signInErrorWords and returnPathFor`,
// check-welcome.mjs `auth words`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AuthWordsTests {
    // MARK: signInErrorWords

    @Test func whatWentWrong() {
        let rows: [(String?, String)] = [
            ("access_denied", AuthWords.cancelled), ("The user rejected the request", AuthWords.cancelled),
            ("This sign-in link has expired or was already used. Please sign in again.", AuthWords.expired),
            ("invalid_grant", AuthWords.expired), ("Unknown authorization session", AuthWords.expired),
            ("temporarily_unavailable", AuthWords.unavailable), ("fetch failed", AuthWords.unavailable),
            ("Request timed out", AuthWords.unavailable), ("Request timedout", AuthWords.unavailable),
            ("connect ECONNREFUSED", AuthWords.unavailable), ("Gateway Timeout", AuthWords.unavailable),
            ("VITE_BACKEND_URL is not set.", AuthWords.notSetUp), ("vite_backend_url is not set.", AuthWords.generic),
            ("server_error", AuthWords.generic), ("invalid_request", AuthWords.generic), ("boom", AuthWords.generic),
            (nil, ""), ("", ""), ("  ", ""),
            // Native only (C-137).
            ("NATIVE_CONSENT_UNSUPPORTED", AuthWords.noConsentPage),
            ("This account's server can't be asked to show its consent page, so the app can't sign in to it this way.",
             AuthWords.noConsentPage),
            // The first rule that matches decides.
            ("session expired: request cancelled", AuthWords.cancelled),
        ]
        for (raw, want) in rows { #expect(AuthWords.signInErrorWords(raw) == want, "\(raw ?? "nil")") }
    }

    @Test func theWords() {
        #expect(AuthWords.cancelled == "Sign-in was cancelled. Try again when you’re ready.")
        #expect(AuthWords.expired == "That sign-in link has expired or was already used. Sign in again.")
        #expect(AuthWords.unavailable == "Your account’s host isn’t answering right now. Try again in a moment.")
        #expect(AuthWords.notSetUp == "Sign-in isn’t set up on this copy of the app yet.")
        #expect(AuthWords.generic == "Couldn’t sign you in. Try again.")
        #expect(AuthWords.noConsentPage
            == "Your account’s host can’t show its consent page, so the app can’t sign in to it this way.")
        #expect(AuthWords.createAccountErrorWords("boom") == "Couldn’t reach that host. Try again, or pick another.")
        #expect(AuthWords.createAccountErrorWords(nil) == "Couldn’t reach that host. Try again, or pick another.")
        // `err?.message || 'error'`: an error with nothing to say is still said.
        #expect(AuthWords.createAccountErrorWords("") == "Couldn’t reach that host. Try again, or pick another.")
        #expect(AuthWords.createAccountErrorWords("access_denied") == AuthWords.cancelled)
    }

    // MARK: returnPathFor

    @Test func whereASignInReturns() {
        let rows: [(String?, String)] = [
            ("/challenge/did:plc:j/c1", "/challenge/did:plc:j/c1"), ("/sign-in", "/"), ("/create-account/", "/"),
            ("//evil.example", "/"), ("https://x", "/"), (nil, "/"),
            ("/challenge/did:plc:jonas/c1?ref=jonas&session=t&did=d&error=e", "/challenge/did:plc:jonas/c1"),
            ("/profile/x?signin=abc&tab=1", "/profile/x?tab=1"), ("/friends", "/friends"),
            // check-welcome
            ("/sign-in?x=1", "/"), ("/friends?ref=mira.test", "/friends"), ("/\\evil.example/x", "/x"),
            ("/.//evil.example", "/"), ("/a/..//evil.example", "/"), ("/%2e//evil.example", "/"),
            ("/friends/./groups", "/friends/groups"),
            // 11 §11.1
            ("", "/"), ("x", "/"), ("/", "/"), ("//evil.com/x", "/"), ("/sign-in/", "/"), ("/create-account?x=1", "/"),
            ("/.//host", "/"), ("/a/../sign-in", "/"), ("/profile/mira.test", "/profile/mira.test"),
            ("/friends/groups?group=at%3A%2F%2Fx&ref=me", "/friends/groups?group=at%3A%2F%2Fx"),
            ("/profile/x?session=a&did=b&signin=c&error=d&keep=1", "/profile/x?keep=1"), ("/profile/x#hash", "/profile/x"),
            ("/%2e%2e/x", "/x"),
        ]
        for (path, want) in rows { #expect(AuthWords.returnPathFor(path) == want, "\(path ?? "nil")") }
    }

    /// A public page's bar hands its address on, and the sign-in reads it
    /// again: it must come out the same.
    @Test func readTwiceItIsTheSame() throws {
        let from = AuthWords.returnPathFor("\(Paths.profilePath("did:plc:mira"))?ref=alexrivera.bsky.social&tab=x")
        #expect(from == "\(Paths.profilePath("did:plc:mira"))?tab=x")
        #expect(AuthWords.returnPathFor(from) == from)

        let group = "at://did:plc:j/space/to.atpota.tracker.group/3k"
        let back = AuthWords.returnPathFor("\(Paths.groupPagePath(group))&ref=mira.test&session=s1&did=did:plc:me")
        let query = try #require(back.split(separator: "?").last)
        #expect(back.hasPrefix("/friends/groups?"))
        #expect(FormURLEncoding.decodeForm(String(query)).map(\.0) == ["group"])
        #expect(FormURLEncoding.decodeForm(String(query)).first?.1 == group)
    }

    /// Computed (node over `returnPathFor`): the URL parser's own rules, where
    /// Foundation's `URL` answers otherwise.
    @Test func readsAnAddressAsABrowserDoes() {
        let rows: [(String, String)] = [
            ("/a?a=%20", "/a?a=+"), ("/a?x=1&ref=2&y=%41~", "/a?x=1&y=A%7E"), ("/a?", "/a"), ("/a?#x", "/a"), ("/a?&&b", "/a?b="),
            ("/a?b", "/a?b="), ("/a b", "/a%20b"), ("/é", "/%C3%A9"), ("/a?é=ü", "/a?%C3%A9=%C3%BC"),
            ("/a\"<>^`{}|\\b", "/a%22%3C%3E^%60%7B%7D|/b"), ("/a%2fb", "/a%2fb"), ("/a%zz", "/a%zz"),
            ("/\t/evil/x", "/x"), ("/\t/ev il/x", "/"), ("/\\", "/"), ("/a/%2E%2e/b", "/b"), ("/a/.%2e", "/"), ("/a/.", "/a/"),
            ("/a/..", "/"), ("/C|/x", "/C|/x"), ("/a\0b", "/a%00b"), ("/a  ", "/a"), ("/x\n?ref=1", "/x"), ("/[x]", "/[x]"),
            ("/a;b,c@d:e=f&g$h+i!j*k(l)m", "/a;b,c@d:e=f&g$h+i!j*k(l)m"), ("/%5C%5Cevil", "/%5C%5Cevil"), ("/a//b", "/a//b"),
            ("/a/../../b", "/b"), ("/\\\\evil.example", "/"), ("/\\evil.example:99999/x", "/"), ("/\\user:pw@h/x", "/x"),
            ("/\\[::1]/x", "/x"), ("/\\[zz]/x", "/"), ("/a?x=%zz&did=1", "/a?x=%25zz"), ("/a??ref=1", "/a?%3Fref=1"),
        ]
        for (path, want) in rows { #expect(AuthWords.returnPathFor(path) == want, "\(path)") }
    }

    // MARK: The handle

    @Test func cleansAHandle() {
        #expect(AuthWords.cleanHandle(" @Alex.bsky.social ") == "alex.bsky.social")
        #expect(AuthWords.cleanHandle("@@a") == "@a")
        #expect(AuthWords.cleanHandle(nil) == "")
    }

    @Test func whyAHandleCantBeRight() {
        let spaces = "A handle has no spaces. It looks like alex.bsky.social."
        let letters = "A handle is letters, numbers, dots and dashes, like alex.bsky.social."
        let full = "Use your full handle, like alex.bsky.social."
        let rows: [(String?, String)] = [
            ("alex.bsky.social", ""), ("did:plc:abc", ""), ("", ""), (nil, ""), ("@Alex.Bsky.Social", ""), ("did:plc:x", ""),
            ("https://pds.x", ""), ("HTTP://pds.x", ""),
            ("alex bsky", spaces), ("alex\u{A0}bsky", spaces), ("al_ex.bsky", letters), ("al&ex.com", letters), ("é.com", letters),
            ("alex", full), (".alex", full), ("alex.", full),
        ]
        for (raw, want) in rows { #expect(AuthWords.handleProblem(raw) == want, "\(raw ?? "nil")") }
        #expect(AuthWords.noHandle == "Type your handle, like alex.bsky.social.")
    }

    // MARK: PDSHosts

    @Test func hosts() throws {
        let rows = PDSHosts.all.map { [$0.id, $0.name, $0.host, $0.domain, $0.region] }
        #expect(rows == [
            ["bluesky", "Bluesky", "https://bsky.social", "bsky.social", "United States"],
            ["blacksky", "Blacksky", "https://blacksky.app", "blacksky.app", "United States"],
            ["eurosky", "Eurosky", "https://eurosky.social", "eurosky.social", "Germany"],
            ["selfhosted", "self-hosted.social", "https://selfhosted.social", "selfhosted.social", "United States"],
        ])
        #expect(PDSHosts.all.filter(\.recommended).map(\.id) == ["bluesky"])
        #expect(PDSHosts.all.allSatisfy { SignInIdentity.hostnameOf($0.host) == $0.domain })
        let bluesky = try #require(PDSHosts.all.first)
        #expect(bluesky.label(value: "Recommended") == "Create an account on Bluesky, United States, recommended")
        #expect(bluesky.label(value: "Redirecting") == "Create an account on Bluesky, United States, redirecting")
        #expect(PDSHosts.all[2].label(value: nil) == "Create an account on Eurosky, Germany")
    }

    @Test func noWordsHoldADashOrAStraightApostrophe() {
        for words in [AuthWords.cancelled, AuthWords.expired, AuthWords.unavailable, AuthWords.notSetUp, AuthWords.noConsentPage,
                      AuthWords.generic, AuthWords.createAccountErrorWords("boom"), AuthWords.noHandle] {
            #expect(!words.contains("'") && !words.contains("\u{2014}"), "\(words)")
        }
    }
}
