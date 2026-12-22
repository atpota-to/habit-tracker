// SignInIdentity (docs/ios/port/11-screens-home-checkin.md §11.1;
// scripts/check-shell.mjs `auth · who a sign-in handle names (P9.1)`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SignInIdentityTests {
    @Test func normalizesWhatWasTyped() {
        let rows: [(String?, String)] = [
            ("@Alex.bsky.social ", "alex.bsky.social"), ("\u{200B}alex.bsky.social\u{202E}", "alex.bsky.social"),
            ("https://bsky.app/profile/alex.bsky.social/post/3k", "alex.bsky.social"),
            ("https://bsky.app/profile/did%3Aplc%3Aabc", "did:plc:abc"), ("https://pds.example.com", "https://pds.example.com"),
            (nil, ""), ("  ", ""),
            ("https://www.bsky.app/profile/Alex.test", "alex.test"),
            // Computed: a malformed escape stays as written; a host's address keeps its capitals; NFKC.
            ("https://bsky.app/profile/%E0%A4%A", "%e0%a4%a"), ("HTTPS://PDS.Example.com/X", "HTTPS://PDS.Example.com/X"),
            ("https://bsky.app/profile/", "https://bsky.app/profile/"), ("@@Alex.test", "alex.test"),
            ("\u{FF21}lex.test", "alex.test"), ("https://bsky.app/profile/@Alex.test?x=1", "alex.test"),
        ]
        for (raw, want) in rows { #expect(SignInIdentity.normalize(raw) == want, "\(raw ?? "nil")") }
    }

    @Test func classifiesIt() {
        #expect(SignInIdentity.classify("") == .empty)
        #expect(SignInIdentity.classify(nil) == .empty)
        #expect(SignInIdentity.classify("https://x.test") == .url)
        #expect(SignInIdentity.classify("HTTP://x.test") == .url)
        #expect(SignInIdentity.classify("did:web:x.test") == .did)
        #expect(SignInIdentity.classify("alex.bsky.social") == .handle)
    }

    @Test func hosts() {
        #expect(SignInIdentity.hostLabelForPds("https://morel.us-east.host.bsky.network") == "bsky.social")
        #expect(SignInIdentity.hostLabelForPds("https://bsky.network") == "bsky.social")
        #expect(SignInIdentity.hostLabelForPds("https://notbsky.network") == "notbsky.network")
        #expect(SignInIdentity.hostLabelForPds("https://pds.example.com:8443/x") == "pds.example.com")
        #expect(SignInIdentity.hostLabelForPds("nope") == nil)
        #expect(SignInIdentity.hostLabelForPds(nil) == nil)
        #expect(SignInIdentity.hostFromResourceMeta(.object(["authorization_servers": .array(["junk", "https://bsky.social"])]))
            == "bsky.social")
        #expect(SignInIdentity.hostFromResourceMeta(.object(["authorization_servers": .array([.int(1), .null, "https://A.test"])]))
            == "a.test")
        #expect(SignInIdentity.hostFromResourceMeta(.object([:])) == nil)
        #expect(SignInIdentity.hostFromResourceMeta(.object(["authorization_servers": "https://bsky.social"])) == nil)
        #expect(SignInIdentity.hostFromResourceMeta(nil) == nil)
    }

    /// Computed (node over `hostnameOf`): a lookalike in another script shows
    /// as what it is, and an address no browser would open has no host.
    @Test func hostnamesAsABrowserReadsThem() {
        let rows: [(String, String?)] = [
            ("https://Bsky.Network:443/x", "bsky.network"), ("http://é.com", "xn--9ca.com"), ("https://a b", nil), ("https://", nil),
            ("https://[::1]/", "[::1]"), ("https://1.2.3", "1.2.0.3"), ("https://0x7f.1", "127.0.0.1"),
            ("HTTPS://USER:p@Host.TEST:8080/a", "host.test"), ("https://a..b", "a..b"), ("https://%41.com", "a.com"),
            ("https://a_b.c", "a_b.c"), ("https://a.b.", "a.b."), ("https:/x.y/z", "x.y"), ("https:x.y", "x.y"),
            ("https://999.999.999.999", nil), ("foo://Bar.Baz/x", "Bar.Baz"), ("https://\u{FF41}\u{FF42}\u{FF43}.com", "abc.com"),
            ("https://a%00b", nil), ("https://-a.com", "-a.com"), ("mailto:x@y.z", nil), ("at://did:plc:a/x", nil),
            ("https://did:plc:x", nil), ("https://bücher.de/", "xn--bcher-kva.de"), ("https://bsky\u{3002}social", "bsky.social"),
            ("https://xn--bcher-kva.de", "xn--bcher-kva.de"), ("https://b\u{0455}ky.social", "xn--bky-fhd.social"),
            ("https://xn--a", nil), ("https://xn--", nil), ("https://xn--abc-", "xn--abc-"), ("https://\u{85}a.com", nil), ("https://\u{301}a.com", nil),
            ("https://a\u{2024}com", nil), ("https://a\u{2026}com", nil), ("https://\u{1E9E}.de", "ss.de"), ("https://℀.com", nil),
            ("https://Σ.gr", "xn--4xa.gr"), ("https://ß.de", "xn--zca.de"), ("https://①.com", "1.com"), ("https://a／b.com", nil), ("https://xn--bcher-kva0", nil),
            ("https://xn--bcher-kva\u{E9}.de", nil), ("https://XN--BCHER-KVA.de", "xn--bcher-kva.de"),
            ("https:\\\\x.y\\z", "x.y"), ("https://例え.テスト", "xn--r8jz45g.xn--zckzah"),
        ]
        for (url, want) in rows { #expect(SignInIdentity.hostnameOf(url) == want, "\(url)") }
    }

    /// Computed (node over `hostnameOf`): what nobody can see is dropped where
    /// a browser drops it and refused where it refuses it, so a name can't
    /// look like another and read as a third.
    @Test func hostnamesHoldingWhatIsNotSeen() {
        let rows: [(String, String?)] = [
            // Dropped: variation selectors, the grapheme joiner.
            ("https://bsky\u{FE0F}.social", "bsky.social"), ("https://bsky\u{E0100}.social", "bsky.social"),
            ("https://a\u{34F}b", "ab"), ("https://a\u{2064}b", "ab"),
            // Refused: direction marks, tags, fillers, separators, a byte that is no UTF-8.
            ("https://bsky\u{200E}.social", nil), ("https://bsky\u{202E}.social", nil), ("https://a\u{E0041}b.com", nil),
            ("https://\u{3164}.com", nil), ("https://a\u{180E}b", nil), ("https://a\u{2028}b.com", nil), ("https://a\u{1680}b.com", nil),
            ("https://a%FFb.com", nil), ("https://a\u{FFFD}b.com", nil), ("https://a\u{2FF0}b.com", nil), ("https://\u{6DD}x", nil),
            // A joiner only where a script needs one.
            ("https://bsky\u{200D}.social", nil), ("https://\u{915}\u{94D}\u{200D}\u{937}.com", "xn--11b2ezcw70k.com"),
            ("https://\u{915}\u{94D}\u{200C}\u{937}.com", "xn--11b2ezcs70k.com"),
            // Characters that only hold a stop.
            ("https://evil\u{FE52}example", nil), ("https://bsky\u{33C7}social", nil), ("https://a\u{FE12}b", nil), ("https://\u{1F100}b", nil),
        ]
        for (url, want) in rows { #expect(SignInIdentity.hostnameOf(url) == want, "\(url.unicodeScalars.map { String($0.value, radix: 16) })") }
        #expect(SignInIdentity.hostLabelForPds("https://morel.bsky\u{FE0F}.network") == "bsky.social")
    }

    /// Computed: a capital sigma is σ wherever it stands (only a typed ς is
    /// one), and Greek's small iota and Cherokee's small letters are written
    /// out, or a name in capitals would read as another's.
    @Test func hostnamesInCapitals() {
        let rows: [(String, String)] = [
            ("https://ΟΔΟΣ.gr", "xn--pxavbq.gr"), ("https://οδος.gr", "xn--pxavbm.gr"), ("https://xn--3xa.gr", "xn--3xa.gr"),
            ("https://\u{3F2}.gr", "xn--4xa.gr"), ("https://\u{1FB3}.gr", "xn--mxaq.gr"),
            ("https://\u{13A0}.com", "xn--58d.com"), ("https://\u{AB70}.com", "xn--58d.com"),
        ]
        for (url, want) in rows { #expect(SignInIdentity.hostnameOf(url) == want, "\(url)") }
    }

    /// An account's own document names its host, so its length is anyone's to
    /// choose: Punycode costs the square of it.
    @Test(.timeLimit(.minutes(1))) func aHostTooLongToBeOne() {
        var name = String.UnicodeScalarView()
        for i in 0 ..< UInt32(12_000) { name.append(Unicode.Scalar(0x4E00 + i)!) }
        let start = ContinuousClock.now
        #expect(SignInIdentity.hostnameOf("https://\(String(name)).com") == nil)
        #expect(SignInIdentity.hostnameOf("https://xn--\(String(repeating: "a", count: 200_000)).com") == nil)
        #expect(ContinuousClock.now - start < .seconds(8))
        // Longer than DNS holds, and still read as a browser reads it.
        #expect(SignInIdentity.hostnameOf("https://\(String(repeating: "é", count: 300)).com")?.hasPrefix("xn--9caaaa") == true)
        #expect(SignInIdentity.hostnameOf("https://\(String(repeating: "a", count: 5000)).com")?.utf8.count == 5004)
    }

    @Test func fromAProfile() {
        func identity(_ profile: [String: JSONValue], _ input: String?) -> SignInIdentity? {
            SignInIdentity.identityFromProfile(.object(JSONObject(uniqueKeysWithValues: profile.map { ($0.key, $0.value) })), input: input)
        }
        #expect(identity(["did": "did:plc:a", "handle": "a.test", "displayName": " A ", "avatar": "https://cdn/a"], "a.test")
            == SignInIdentity(did: "did:plc:a", handle: "a.test", displayName: "A", avatar: "https://cdn/a"))
        #expect(identity(["did": "did:plc:a", "handle": "handle.invalid"], "typed.test")?.handle == "typed.test")
        #expect(identity(["did": "did:plc:a", "handle": "handle.invalid"], "did:plc:a")?.handle == nil)
        #expect(identity(["did": "did:plc:a"], "typed.test") == SignInIdentity(did: "did:plc:a", handle: "typed.test"))
        #expect(identity(["did": "did:plc:a", "displayName": "  ", "avatar": ""], nil) == SignInIdentity(did: "did:plc:a"))
        #expect(identity(["handle": "x"], "x") == nil)
        #expect(identity(["did": "x"], "x") == nil)
        #expect(SignInIdentity.identityFromProfile(nil, input: "x") == nil)
        #expect(SignInIdentity.identityFromProfile(.null, input: "x") == nil)
    }

    @Test func howItIsNamed() {
        let a = SignInIdentity(did: "did:plc:a", handle: "a.test")
        #expect(a.identityName == "a.test")
        #expect(SignInIdentity(did: "did:plc:a").identityName == "did:plc:a")
        #expect(SignInIdentity(did: "did:plc:a", handle: "a.test", displayName: "Alex").identityName == "Alex")
        #expect(SignInIdentity(did: "did:plc:a", handle: "a.test", displayName: "did:plc:a").identityName == "a.test")
        #expect(a.identityHandle == "@a.test")
        #expect(SignInIdentity(did: "did:plc:a", handle: "did:plc:a").identityHandle == "did:plc:a")
        #expect(SignInIdentity(did: "").identityHandle == "")
        #expect(SignInIdentity.signInIdOf(a) == "did:plc:a")
        #expect(SignInIdentity.signInIdOf(SignInIdentity(did: "", handle: "a.test")) == "a.test")
        #expect(SignInIdentity.signInIdOf(SignInIdentity(did: "")) == nil)
        #expect(SignInIdentity.signInIdOf(nil) == nil)
    }

    @Test func words() {
        #expect(SignInIdentity.continueWords("bsky.social") == "Continue at bsky.social")
        #expect(SignInIdentity.continueWords(nil) == "Continue to your host")
        #expect(SignInIdentity.openingWords("bsky.social") == "Opening bsky.social")
        #expect(SignInIdentity.openingWords(nil) == "Opening your host")
        #expect(SignInIdentity.hostPageWords("bsky.social")
            == "You sign in on bsky.social’s own page, then come straight back.")
        #expect(SignInIdentity.hostPageWords(nil) == "You sign in on your host’s own page, then come straight back.")
        #expect(SignInIdentity.notFoundWords("@nope.test")
            == "No account has the handle @nope.test. Check the spelling, or use your full handle, like alex.bsky.social.")
        #expect(SignInIdentity.lookupFailedWords("a.test") == "Couldn’t look up @a.test just now.")
        #expect(SignInIdentity.lookupFailedWords("@@a.test") == "Couldn’t look up @@a.test just now.")
        for words in [SignInIdentity.hostPageWords("x"), SignInIdentity.notFoundWords("x"), SignInIdentity.lookupFailedWords("x")] {
            #expect(!words.contains("'") && !words.contains("\u{2014}"), "\(words)")
        }
        #expect(IdentityNotFound(input: "a.test").message == "No account found for a.test")
        #expect(IdentityLookupFailed(input: "a.test", cause: IdentityNotFound(input: "x")).message == "Could not look up a.test")
    }
}
