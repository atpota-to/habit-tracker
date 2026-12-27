// RichText (docs/ios/port/06-utils-social.md §5.2; scripts/
// check-social-models.mjs "richtext", check-sharing.mjs "postService"). The
// hosts past §5.2's are Node 22's `new URL(…).host`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RichTextTests {
    @Test func countsUtf8() {
        #expect(RichText.utf8Len("🏃🏽‍♀️") == 17)
        #expect(RichText.utf8Len("’") == 3)
        #expect(RichText.utf8Len(nil) == 0)
    }

    // MARK: Facets

    @Test func buildsFacetsOverBytes() {
        let post = RichText.buildRichText([
            .plain("Hi "), .rich(text: "@mira.test", mention: "did:plc:mira"), .plain(" 🏃🏽‍♀️ "),
            .rich(text: "link", link: "https://x.test"), .plain(" "), .rich(text: "#Run", tag: "#Run"), .plain(""), nil,
            .rich(text: ""),
        ])
        #expect(post.text == "Hi @mira.test 🏃🏽‍♀️ link #Run")
        #expect(post.facets == [
            Facet(byteStart: 3, byteEnd: 13, features: [.mention(did: "did:plc:mira")]),
            Facet(byteStart: 32, byteEnd: 36, features: [.link(uri: "https://x.test")]),
            Facet(byteStart: 37, byteEnd: 41, features: [.tag("Run")]),
        ])
    }

    @Test func plainWordsHaveNoFacets() {
        #expect(RichText.buildRichText([.plain("a"), .plain("b")]) == RichTextResult(text: "ab", facets: nil))
        #expect(RichText.buildRichText([]) == RichTextResult(text: ""))
        #expect(RichText.buildRichText([.rich(text: "a", mention: "", link: "", tag: "")]).facets == nil)
    }

    @Test func oneSegmentKeepsItsFeaturesInOrder() {
        let post = RichText.buildRichText([.rich(text: "x", mention: "did:a", link: "https://a", tag: "##t")])
        #expect(post.facets == [Facet(byteStart: 0, byteEnd: 1, features: [.mention(did: "did:a"), .link(uri: "https://a"), .tag("#t")])])
    }

    @Test func composedPost() throws {
        let post = RichText.buildRichText([
            .plain("Run 🏃🏽‍♀️ go\n\n"), .rich(text: "@mira.test", mention: "did:plc:mira"), .plain(" "),
            .rich(text: "@jonas.test", mention: "did:plc:jonas"),
        ])
        #expect(post.text == "Run 🏃🏽‍♀️ go\n\n@mira.test @jonas.test")
        let facets = try #require(post.facets)
        #expect(facets.map { [$0.byteStart, $0.byteEnd] } == [[26, 36], [37, 48]])
        let bytes = Array(post.text.utf8)
        #expect(facets.map { String(decoding: bytes[$0.byteStart ..< $0.byteEnd], as: UTF8.self) } == ["@mira.test", "@jonas.test"])
        #expect(RichText.buildRichText([.plain(""), .rich(text: "@a.b", mention: "did:a")])
            == RichTextResult(text: "@a.b", facets: [Facet(byteStart: 0, byteEnd: 4, features: [.mention(did: "did:a")])]))
    }

    @Test func facetsAreCodedAsThePostStoresThem() throws {
        let facet = Facet(byteStart: 3, byteEnd: 13, features: [.mention(did: "did:a"), .link(uri: "https://a"), .tag("Run")])
        let want: JSONValue = [
            "index": ["byteStart": 3, "byteEnd": 13],
            "features": [
                ["$type": "app.bsky.richtext.facet#mention", "did": "did:a"],
                ["$type": "app.bsky.richtext.facet#link", "uri": "https://a"],
                ["$type": "app.bsky.richtext.facet#tag", "tag": "Run"],
            ],
        ]
        let data = try JSONEncoder().encode(facet)
        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == want)
        #expect(JSONValue.object(facet.json) == want)
        #expect(try JSONDecoder().decode(Facet.self, from: data) == facet)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FacetFeature.self, from: Data(#"{"$type":"app.bsky.richtext.facet#mention"}"#.utf8))
        }
    }

    // MARK: Length

    @Test func clampsToCodePoints() {
        func count(_ s: String) -> Int { s.unicodeScalars.count }
        let xs = RichText.clampPostText(String(repeating: "x", count: 301))
        #expect(xs == String(repeating: "x", count: 299) + "…")
        let words = RichText.clampPostText((0 ..< 80).map { "word\($0)" }.joined(separator: " "))
        #expect(words == (0 ..< 44).map { "word\($0)" }.joined(separator: " ") + "…")
        #expect(count(words) == 298)
        #expect(RichText.clampPostText(String(repeating: "😀", count: 305)) == String(repeating: "😀", count: 299) + "…")
        #expect(RichText.clampPostText(String(repeating: "a ", count: 200), max: 10) == "a a a a…")
        // The space is past 60 % in UTF-16 units, not in code points.
        #expect(RichText.clampPostText(String(repeating: "😀", count: 150) + " " + String(repeating: "x", count: 200))
            == String(repeating: "😀", count: 150) + "…")
        #expect(RichText.clampPostText(nil) == "")
        #expect(RichText.clampPostText(String(repeating: "x", count: 300)) == String(repeating: "x", count: 300))
    }

    @Test func budgetsAPost() {
        func budget(_ used: Int, _ left: Int) -> PostBudget { PostBudget(used: used, left: left, max: 300) }
        #expect(RichText.postBudget("Hello", mentionHandles: []) == budget(5, 295))
        #expect(RichText.postBudget("Hello", mentionHandles: ["mira.bsky.social"]) == budget(25, 275))
        #expect(RichText.postBudget("Hello", mentionHandles: ["a.b", "cc.dd"]) == budget(19, 281))
        #expect(RichText.postBudget("", mentionHandles: ["x"]) == budget(5, 295))
        #expect(RichText.postBudget("👍🏽", mentionHandles: []).used == 2)
        #expect(RichText.postBudget(String(repeating: "x", count: 320), mentionHandles: []).left == 0)
        #expect(RichText.postBudget(nil, mentionHandles: []).used == 0)
        #expect(RichText.postBudget("a", mentionHandles: [nil]).used == 5)
    }

    // MARK: Cards and hosts

    @Test func externalEmbeds() throws {
        let card = try #require(RichText.externalEmbed(uri: "https://x", title: String(repeating: "t", count: 305), description: nil))
        #expect(card == ExternalEmbed(uri: "https://x", title: String(repeating: "t", count: 300), description: "", thumb: nil))
        #expect(RichText.externalEmbed(uri: "", title: "a", description: "b") == nil)
        #expect(RichText.externalEmbed(uri: nil, title: "a", description: "b") == nil)
        let blob = BlobRef(raw: ["$type": "blob", "ref": ["$link": "bafy"]])
        #expect(RichText.externalEmbed(uri: "u", title: nil, description: String(repeating: "d", count: 1001), image: blob)
            == ExternalEmbed(uri: "u", title: "", description: String(repeating: "d", count: 1000), thumb: blob))
    }

    @Test func hosts() {
        let rows = [
            ("https://bsky.app/profile/x?ref=1", "bsky.app"), ("https://Example.TEST:8080/a", "example.test:8080"),
            ("mailto:x@y", ""), ("not a url", "not a url"), ("", ""),
            // Node 22.
            ("http://a.b:80/", "a.b"), ("https://a.b:443", "a.b"), ("https://a.b:0443", "a.b"), ("https://a.b:80", "a.b:80"),
            ("ws://a:80", "a"), ("wss://a:443", "a"), ("ftp://a:21", "a"), ("foo://a:80/x", "a:80"), ("foo://A.B/", "A.B"),
            ("https:a.b/c", "a.b"), ("https:\\\\a.b\\c", "a.b"), ("https://u:p@h.x/", "h.x"), (" https://a.b ", "a.b"),
            ("https://a:", "a"), ("https://a:0", "a:0"), ("https://a:99999/", "https://a:99999/"), ("https://a:x/", "https://a:x/"),
            ("https://", "https://"), ("https://a b/", "https://a b/"), ("1https://x", "1https://x"),
            ("https://é.test/", "xn--9ca.test"), ("https://%80/", "https://%80/"), ("https://[::1]:8080/", "[::1]:8080"), ("foo:a", ""), ("foo:///x", ""), ("file:///x", ""),
        ]
        for (uri, want) in rows { #expect(RichText.hostOf(uri) == want, "\(uri)") }
    }
}
