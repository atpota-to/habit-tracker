import Foundation
import Testing
import TrackerKit

/// 06 §5.2 (check-social-models "richtext", check-sharing "postService"),
/// the byte counts of §5.1, 03 §5.8's rows as far as they are rich text,
/// then every row of `js-richtext-posts.json` and `js-richtext-host.json`.
@Suite struct RichTextTests {
    private static let runner = "🏃🏽‍♀️"

    private static func mention(_ start: Int, _ end: Int, _ did: String) -> Facet {
        Facet(byteStart: start, byteEnd: end, features: [.mention(did: did)])
    }

    /// The text a facet marks: its bytes, read back.
    private static func marked(_ facet: Facet, in text: String) -> String {
        String(decoding: Array(text.utf8)[facet.byteStart..<facet.byteEnd], as: UTF8.self)
    }

    // MARK: 06 §5.1, §5.2

    @Test func utf8LenCountsBytes() {
        #expect(RichText.utf8Len(Self.runner) == 17)
        #expect(JSText.utf16Count(Self.runner) == 7)
        #expect(JSText.scalars(Self.runner).count == 5)
        #expect(Self.runner.count == 1)
        #expect(RichText.utf8Len("é") == 2)
        #expect(RichText.utf8Len("’") == 3)
        #expect(RichText.utf8Len(nil) == 0)
        #expect(RichText.utf8Len("") == 0)
    }

    @Test func facetsAreByteRangesOfEachSegment() {
        let built = RichText.buildRichText([
            .plain("Hi "), .rich(text: "@mira.test", mention: "did:plc:mira"), .plain(" \(Self.runner) "),
            .rich(text: "link", link: "https://x.test"), .plain(" "), .rich(text: "#Run", tag: "#Run"), .plain(""), nil, .rich(text: ""),
        ])
        #expect(built.text == "Hi @mira.test \(Self.runner) link #Run")
        #expect(built.facets == [
            Self.mention(3, 13, "did:plc:mira"),
            Facet(byteStart: 32, byteEnd: 36, features: [.link(uri: "https://x.test")]),
            Facet(byteStart: 37, byteEnd: 41, features: [.tag("Run")]),
        ])
        let facets = built.facets ?? []
        #expect(facets.map { Self.marked($0, in: built.text) } == ["@mira.test", "link", "#Run"])
    }

    @Test func noFacetsIsNoKey() {
        let built = RichText.buildRichText([.plain("a"), .plain("b")])
        #expect(built.text == "ab")
        #expect(built.facets == nil)
        #expect(RichText.buildRichText([]) == RichTextResult(text: ""))
        #expect(RichText.buildRichText([nil, .plain(""), .rich(text: "", mention: "did:plc:mira")]) == RichTextResult(text: ""))
    }

    @Test func oneSegmentKeepsItsFeaturesInOrder() {
        let built = RichText.buildRichText([.rich(text: "x", mention: "did:plc:mira", link: "https://x.test", tag: "Run")])
        #expect(built.facets == [
            Facet(byteStart: 0, byteEnd: 1, features: [.mention(did: "did:plc:mira"), .link(uri: "https://x.test"), .tag("Run")]),
        ])
    }

    @Test func emptyFeaturesAreNone() {
        // The JS tests each for truth: "" is no feature, and a segment left with none makes no facet.
        let built = RichText.buildRichText([.rich(text: "x", mention: ""), .rich(text: "y", link: ""), .rich(text: "z", tag: "")])
        #expect(built == RichTextResult(text: "xyz"))
    }

    @Test func aTagLosesOneLeadingHash() {
        func tag(_ name: String) -> [FacetFeature]? {
            RichText.buildRichText([.rich(text: "t", tag: name)]).facets?.first?.features
        }
        #expect(tag("#Run") == [.tag("Run")])
        #expect(tag("Run") == [.tag("Run")])
        #expect(tag("##Run") == [.tag("#Run")])
        #expect(tag("Run#") == [.tag("Run#")])
        // "#" is a tag, of nothing.
        #expect(tag("#") == [.tag("")])
        // An accent typed after the "#" does not hide it from the JS.
        if case .tag(let name)? = tag("#\u{301}x")?.first {
            #expect(Array(name.utf8) == Array("\u{301}x".utf8))
        } else {
            Issue.record("no tag for a \"#\" with an accent after it")
        }
    }

    @Test func composedPostMarksEachHandle() {
        let built = RichText.buildRichText([
            .plain("Run \(Self.runner) go\n\n"), .rich(text: "@mira.test", mention: "did:plc:mira"), .plain(" "),
            .rich(text: "@jonas.test", mention: "did:plc:jonas"),
        ])
        #expect(built.text == "Run \(Self.runner) go\n\n@mira.test @jonas.test")
        #expect(built.facets == [Self.mention(26, 36, "did:plc:mira"), Self.mention(37, 48, "did:plc:jonas")])
        let facets = built.facets ?? []
        #expect(facets.map { Self.marked($0, in: built.text) } == ["@mira.test", "@jonas.test"])
        // The first offset counts bytes, not code units (check-sharing).
        #expect(facets.first?.byteStart == RichText.utf8Len("Run \(Self.runner) go\n\n"))
    }

    @Test func emptyBodyWithMentions() {
        let built = RichText.buildRichText([.plain(""), .rich(text: "@a.b", mention: "did:a")])
        #expect(built.text == "@a.b")
        #expect(built.facets == [Self.mention(0, 4, "did:a")])
    }

    @Test func clampPostTextVectors() {
        let long = RichText.clampPostText(String(repeating: "x", count: 301))
        #expect(long == String(repeating: "x", count: 299) + "…")
        #expect(long.unicodeScalars.count == 300)

        let words = RichText.clampPostText((0..<80).map { "word\($0)" }.joined(separator: " "))
        #expect(words == (0...43).map { "word\($0)" }.joined(separator: " ") + "…")
        #expect(words.unicodeScalars.count == 298)

        let emoji = RichText.clampPostText(String(repeating: "😀", count: 305))
        #expect(emoji == String(repeating: "😀", count: 299) + "…")
        #expect(emoji.unicodeScalars.count == 300)

        #expect(RichText.clampPostText(String(repeating: "a ", count: 200), max: 10) == "a a a a…")
        // 03 §5.8.
        let seventy = RichText.clampPostText(String(repeating: "word ", count: 70))
        #expect(seventy.unicodeScalars.count == 295)
        #expect(seventy.hasSuffix("d word word…"))
        #expect(RichText.clampPostText("short") == "short")
        #expect(RichText.clampPostText(nil) == "")
        // Text that fits is not touched: no trim, no dots.
        #expect(RichText.clampPostText("  fits  ", max: 8) == "  fits  ")
        #expect(RichText.clampPostText(String(repeating: "x", count: 300)).unicodeScalars.count == 300)
    }

    @Test func clampCutsAtASpaceFoundByUTF16Offset() {
        // lastIndexOf(' ') is UTF-16 offset 300, past 300 * 0.6, so the cut is at the space:
        // counted in code points the space is at 150 and would be too early.
        let text = String(repeating: "😀", count: 150) + " " + String(repeating: "x", count: 200)
        let cut = RichText.clampPostText(text)
        #expect(cut == String(repeating: "😀", count: 150) + "…")
        #expect(cut.unicodeScalars.count == 151)
    }

    @Test func aPairCutInTwoKeepsWhatStoodBeforeIt() {
        // A `max` of -2 or less and no space in the cut: -1 is past `max * 0.6`, so the JS takes
        // `cut.slice(0, -1)`, one UTF-16 unit off the end, which can be the second half of an emoji.
        // The first half is no whitespace, so trimEnd stops at it: "a\n\ud83d…" in Node. The port
        // leaves that half out and nothing else (06 §2.0.1).
        #expect(RichText.clampPostText("a\n😀xxx", max: -2) == "a\n…")
        #expect(RichText.clampPostText("a\u{A0}😀xxx", max: -2) == "a\u{A0}…")
        #expect(RichText.clampPostText("a\n😀xxxx", max: -3) == "a\n…")
        #expect(RichText.clampPostText("\u{FEFF}😀xxx", max: -2) == "\u{FEFF}…")
        #expect(RichText.clampPostText("a\n😀\n😀xxx", max: -2) == "a\n😀\n…")
        #expect(RichText.clampPostText("😀xxx", max: -2) == "…")
        // A whole character off the end leaves the line break bare, and trimEnd takes it.
        #expect(RichText.clampPostText("a\nbxxx", max: -2) == "a…")
        #expect(RichText.clampPostText("a\t\n😀xxx", max: -4) == "a…")
        // With a space in the cut, the cut is at the space, as for any `max`.
        #expect(RichText.clampPostText("a \n😀xxx", max: -2) == "a…")
        #expect(RichText.clampPostText("a, \n😀xxx", max: -2) == "a,…")
        // At -1 and above nothing is taken off a cut with no space, so no pair is cut.
        #expect(RichText.clampPostText("a\n😀xxx", max: -1) == "a\n😀x…")
        #expect(RichText.clampPostText("a\n😀xxx", max: 0) == "a\n😀xx…")
        #expect(RichText.clampPostText("a\n😀xxx", max: 1) == "…")
    }

    @Test func postBudgetVectors() {
        #expect(RichText.postBudget("Hello", mentionHandles: []) == PostBudget(used: 5, left: 295, max: 300))
        #expect(RichText.postBudget("Hello", mentionHandles: ["mira.bsky.social"]) == PostBudget(used: 25, left: 275, max: 300))
        #expect(RichText.postBudget("Hello", mentionHandles: ["a.b", "cc.dd"]) == PostBudget(used: 19, left: 281, max: 300))
        #expect(RichText.postBudget("", mentionHandles: ["x"]) == PostBudget(used: 5, left: 295, max: 300))
        #expect(RichText.postBudget("👍🏽", mentionHandles: []).used == 2)
        #expect(RichText.postBudget(String(repeating: "x", count: 320), mentionHandles: []).left == 0)
        #expect(RichText.postBudget(nil, mentionHandles: []).used == 0)
        // 03 §5.8, and check-sharing's line: the message, the handle, "@", a space, the line break.
        #expect(RichText.postBudget("hi", mentionHandles: ["mira.test"]) == PostBudget(used: 15, left: 285, max: 300))
        // A mention with no handle still counts its "@" and its space.
        #expect(RichText.postBudget("Hello", mentionHandles: [nil]).used == 9)
        // `left` never goes below 0, whatever the limit.
        #expect(RichText.postBudget("Hello", mentionHandles: [], max: -3) == PostBudget(used: 5, left: 0, max: -3))
        #expect(RichText.postBudget("Hello", mentionHandles: [], max: .min).left == 0)
        #expect(RichText.postMaxGraphemes == 300)
    }

    @Test func externalEmbedVectors() throws {
        let card = try #require(RichText.externalEmbed(uri: "https://x", title: String(repeating: "t", count: 305), description: nil))
        #expect(card.title == String(repeating: "t", count: 300))
        #expect(card.description == "")
        #expect(card.thumb == nil)
        #expect(card.json == [
            "$type": "app.bsky.embed.external",
            "external": ["uri": "https://x", "title": .string(String(repeating: "t", count: 300)), "description": ""],
        ])
        #expect(RichText.externalEmbed(uri: "", title: "A title", description: "x") == nil)
        #expect(RichText.externalEmbed(uri: nil, title: "A title", description: "x") == nil)

        let blob = BlobRef(raw: ["$type": "blob", "ref": ["$link": "bafk"], "mimeType": "image/png", "size": 1])
        let withThumb = try #require(RichText.externalEmbed(uri: "https://x", title: "T", description: "D", image: blob))
        #expect(withThumb.json["external"]?.objectValue?["thumb"] == blob.json)
        // A cut inside a surrogate pair drops the half the JS would keep (06 §2.0.1).
        let split = try #require(RichText.externalEmbed(uri: "https://x", title: String(repeating: "t", count: 299) + "😀", description: nil))
        #expect(split.title == String(repeating: "t", count: 299))
    }

    @Test func hostOfVectors() {
        #expect(RichText.hostOf("https://bsky.app/profile/x?ref=1") == "bsky.app")
        #expect(RichText.hostOf("https://Example.TEST:8080/a") == "example.test:8080")
        #expect(RichText.hostOf("mailto:x@y") == "")
        #expect(RichText.hostOf("not a url") == "not a url")
        #expect(RichText.hostOf("") == "")
        // The scheme's own port is not written; another scheme's is.
        #expect(RichText.hostOf("https://example.com:443/") == "example.com")
        #expect(RichText.hostOf("http://example.com:443/") == "example.com:443")
        // A share link with no origin is a path, which is no URL.
        #expect(RichText.hostOf("/s?kind=log&title=Run") == "/s?kind=log&title=Run")
    }

    @Test func hostOfReadsAnAddressAsABrowserDoes() {
        // Where Foundation's reading and the URL standard's part ways (06 §2.15).
        #expect(RichText.hostOf("http:example.com") == "example.com")
        #expect(RichText.hostOf("http:\\\\example.com\\x") == "example.com")
        #expect(RichText.hostOf("https://example.com\\@evil.test/") == "example.com")
        #expect(RichText.hostOf("https://example.com:8443@evil.test/") == "evil.test")
        #expect(RichText.hostOf("  https://exa\tmple.com/  ") == "example.com")
        #expect(RichText.hostOf("https://%65xample.com/") == "example.com")
        #expect(RichText.hostOf("http://1.2.3/") == "1.2.0.3")
        #expect(RichText.hostOf("http://0x7f.1/") == "127.0.0.1")
        #expect(RichText.hostOf("https://[2001:DB8:0:0:0:0:0:1]/") == "[2001:db8::1]")
        #expect(RichText.hostOf("foo://Bar:80/x") == "Bar:80")
        #expect(RichText.hostOf("file://localhost/x") == "")
        // No address at all: the input comes back.
        for broken in ["https://", "https://exa mple.com/", "https://example.com:99999/", "http://user@/x", "http://a.1/", "http://[::1/", "1http://x",
                       "http://%FF.com/", "https:%\n9b"] {
            #expect(RichText.hostOf(broken) == broken)
        }
    }

    @Test func aHostThatIsNotASCIIIsKeptAsWritten() {
        // The one difference from `new URL(x).host`, which gives the xn-- form (06 §2.15).
        #expect(RichText.hostOf("http://bücher.de/") == "bücher.de")
        #expect(RichText.hostOf("https://BÜCHER.de:8443/") == "bücher.de:8443")
        #expect(RichText.hostOf("http://xn--bcher-kva.de/") == "xn--bcher-kva.de")
    }

    // MARK: The record's JSON

    @Test func facetsEncodeAsTheRecordHoldsThem() throws {
        let facet = Facet(byteStart: 3, byteEnd: 13, features: [.mention(did: "did:plc:mira"), .link(uri: "https://x.test"), .tag("Run")])
        let json: JSONValue = [
            "index": ["byteStart": 3, "byteEnd": 13],
            "features": [
                ["$type": "app.bsky.richtext.facet#mention", "did": "did:plc:mira"],
                ["$type": "app.bsky.richtext.facet#link", "uri": "https://x.test"],
                ["$type": "app.bsky.richtext.facet#tag", "tag": "Run"],
            ],
        ]
        #expect(facet.json == json)
        #expect(Facet(json: json) == facet)
        let data = try JSONEncoder().encode([facet])
        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == [json])
        #expect(try JSONDecoder().decode([Facet].self, from: data) == [facet])
        // Not a facet: a feature of a kind this app does not write, or no range.
        #expect(Facet(json: ["index": ["byteStart": 0, "byteEnd": 1], "features": [["$type": "app.bsky.richtext.facet#other"]]]) == nil)
        #expect(Facet(json: ["features": []]) == nil)
        #expect(FacetFeature(json: ["$type": "app.bsky.richtext.facet#mention"]) == nil)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Facet.self, from: Data("{}".utf8)) }
    }

    @Test func aLinkCardEncodesAsTheRecordHoldsIt() throws {
        let blob = BlobRef(raw: ["$type": "blob", "ref": ["$link": "bafk"], "mimeType": "image/png", "size": 1])
        let card = ExternalEmbed(uri: "https://x.test/s?title=Run", title: "Run · 5 km", description: "D", thumb: blob)
        let data = try JSONEncoder().encode(card)
        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == .object(card.json))
        #expect(try JSONDecoder().decode(ExternalEmbed.self, from: data) == card)
        #expect(ExternalEmbed(json: card.json) == card)
        #expect(ExternalEmbed(json: ["$type": "app.bsky.embed.external", "external": ["title": "no address"]]) == nil)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ExternalEmbed.self, from: Data("{}".utf8)) }
    }

    // MARK: Against JS

    private struct Posts: Decodable {
        var build: [Build]
        var clamp: [Clamp]
        var budget: [Budget]
        var embed: [Embed]
        var composed: [Composed]

        struct Build: Decodable { var segments: [Segment?]; var result: Result }
        struct Result: Decodable { var text: String; var facets: [JSONValue]? }
        struct Clamp: Decodable { var text: String; var max: Int?; var lone: Bool?; var r: String }
        struct Budget: Decodable { var message: String?; var handles: [String?]; var max: Int?; var r: Answer }
        struct Answer: Decodable { var used: Int; var left: Int; var max: Int }
        struct Embed: Decodable {
            var uri: String?; var title: String?; var description: String?; var image: JSONValue?
            var titleLone: Bool?; var descriptionLone: Bool?; var r: JSONValue?
        }
        struct Composed: Decodable { var message: String; var mentions: [Mention?]; var text: String?; var facets: [JSONValue]?; var error: String? }
        struct Mention: Decodable { var did: String?; var handle: String? }

        /// A string, or `{ text?, mention?, link?, tag? }`.
        struct Segment: Decodable {
            var segment: RichSegment
            private struct Fields: Decodable { var text: String?; var mention: String?; var link: String?; var tag: String? }

            init(from decoder: any Decoder) throws {
                let value = try decoder.singleValueContainer()
                if let plain = try? value.decode(String.self) {
                    segment = .plain(plain)
                } else {
                    let fields = try value.decode(Fields.self)
                    segment = .rich(text: fields.text ?? "", mention: fields.mention, link: fields.link, tag: fields.tag)
                }
            }
        }
    }

    private static func posts() throws -> Posts {
        try JSLinksFixture.load("js-richtext-posts")
    }

    @Test func buildRichTextMatchesJS() throws {
        var rows = Mismatches()
        for (index, row) in try Self.posts().build.enumerated() {
            let built = RichText.buildRichText(row.segments.map { $0?.segment })
            rows.checkText(built.text, row.result.text, "text of build[\(index)]")
            rows.check(built.facets?.map(\.json), row.result.facets, "facets of build[\(index)]")
            // Each range lies on whole characters of the text's UTF-8.
            let bytes = Array(built.text.utf8)
            for facet in built.facets ?? [] {
                let whole = facet.byteStart >= 0 && facet.byteStart < facet.byteEnd && facet.byteEnd <= bytes.count
                    && String(validating: Array(bytes[facet.byteStart..<facet.byteEnd]), as: UTF8.self) != nil
                rows.check(whole, true, "a facet of build[\(index)] marks whole characters")
            }
        }
        rows.report("RichText.buildRichText")
    }

    @Test func clampPostTextMatchesJS() throws {
        var rows = Mismatches()
        var cutPairs = 0
        var noRoom = 0
        for (index, row) in try Self.posts().clamp.enumerated() {
            let got = row.max.map { RichText.clampPostText(row.text, max: $0) } ?? RichText.clampPostText(row.text)
            // Where the JS cut a pair in two (`lone`), the row holds its text without the half, which is the port's answer.
            rows.checkText(got, row.r, "clamp[\(index)] at \(row.max.map(String.init) ?? "300")")
            if row.lone == true { cutPairs += 1 }
            if let max = row.max, max < 1 { noRoom += 1 }
        }
        rows.report("RichText.clampPostText")
        #expect(rows.checked >= 350)
        #expect(noRoom >= 40, "the rows with a limit below 1")
        #expect(cutPairs >= 10, "the rows that cut a surrogate pair")
    }

    @Test func postBudgetMatchesJS() throws {
        var rows = Mismatches()
        for (index, row) in try Self.posts().budget.enumerated() {
            let got = row.max.map { RichText.postBudget(row.message, mentionHandles: row.handles, max: $0) }
                ?? RichText.postBudget(row.message, mentionHandles: row.handles)
            rows.check([got.used, got.left, got.max], [row.r.used, row.r.left, row.r.max], "budget[\(index)]")
        }
        rows.report("RichText.postBudget")
    }

    @Test func externalEmbedMatchesJS() throws {
        var rows = Mismatches()
        var cutPairs = 0
        for (index, row) in try Self.posts().embed.enumerated() {
            let image = row.image.flatMap { BlobRef(json: $0) }
            let got = RichText.externalEmbed(uri: row.uri, title: row.title, description: row.description, image: image)
            guard let want = row.r?.objectValue else {
                rows.check(got == nil, true, "embed[\(index)] is none")
                continue
            }
            let external = want["external"]?.objectValue
            rows.check(got?.json["$type"], want["$type"], "$type of embed[\(index)]")
            rows.checkText(got?.uri, external?["uri"]?.stringValue, "uri of embed[\(index)]")
            // Where the JS cut a pair in two, the row holds the text without the lone half, as utf16Prefix leaves it.
            rows.checkText(got?.title, external?["title"]?.stringValue, "title of embed[\(index)]")
            rows.checkText(got?.description, external?["description"]?.stringValue, "description of embed[\(index)]")
            rows.check(got?.thumb?.json, external?["thumb"], "thumb of embed[\(index)]")
            rows.check(got?.json["external"]?.objectValue?.keys.sorted(), external?.keys.sorted(), "keys of embed[\(index)]")
            if row.titleLone == true || row.descriptionLone == true { cutPairs += 1 }
        }
        rows.report("RichText.externalEmbed")
        #expect(cutPairs > 0, "no row cuts a surrogate pair")
    }

    /// services/postService.js#sendComposedPost, as far as its text and
    /// facets (03 §2.8.4): the message trimmed and cut to leave room for
    /// the mention line, then one segment a handle.
    private static func composed(_ message: String, _ mentions: [Posts.Mention?]) -> RichTextResult {
        let clean = mentions.compactMap { mention -> (did: String, handle: String)? in
            guard let did = mention?.did, !did.isEmpty, let handle = mention?.handle, !handle.isEmpty else { return nil }
            return (did, handle)
        }
        let reserve = clean.isEmpty ? 0 : clean.reduce(2) { $0 + JSText.utf16Count($1.handle) + 2 }
        let body = RichText.clampPostText(JSText.trim(message), max: max(60, 300 - reserve))
        guard !clean.isEmpty else { return RichText.buildRichText([.plain(body)]) }
        var segments: [RichSegment?] = [.plain(body.isEmpty ? "" : "\(body)\n\n")]
        for (index, mention) in clean.enumerated() {
            if index > 0 { segments.append(.plain(" ")) }
            segments.append(.rich(text: "@\(mention.handle)", mention: mention.did))
        }
        return RichText.buildRichText(segments)
    }

    @Test func aComposedPostMatchesThePostService() throws {
        var rows = Mismatches()
        for (index, row) in try Self.posts().composed.enumerated() {
            let built = Self.composed(row.message, row.mentions)
            if row.error != nil {
                // createBskyPost refuses a post with no text.
                rows.check(JSText.trim(built.text).isEmpty, true, "composed[\(index)] is empty")
                continue
            }
            rows.checkText(built.text, row.text, "text of composed[\(index)]")
            rows.check(built.facets?.map(\.json), row.facets, "facets of composed[\(index)]")
            let handles = row.mentions.compactMap { mention -> String? in
                guard let did = mention?.did, !did.isEmpty, let handle = mention?.handle, !handle.isEmpty else { return nil }
                return "@\(handle)"
            }
            rows.check((built.facets ?? []).map { Self.marked($0, in: built.text) }, handles, "each facet of composed[\(index)] spans its handle")
        }
        rows.report("a composed post")
    }

    @Test func aMessageTheBudgetAcceptsIsPostedWhole() {
        // 06 §5.2, 03 §5.8: 300 - (9 + 2) - 2 = 287 code points and one mention.
        let message = String(repeating: "y", count: RichText.postMaxGraphemes - (JSText.utf16Count("mira.test") + 2) - 2)
        #expect(message.unicodeScalars.count == 287)
        #expect(RichText.postBudget(message, mentionHandles: ["mira.test"]).left == 0)
        let mira = Posts.Mention(did: "did:plc:mira", handle: "mira.test")
        let whole = Self.composed(message, [mira])
        #expect(whole.text == "\(message)\n\n@mira.test")
        #expect(!whole.text.contains("…"))
        #expect(whole.text.unicodeScalars.count <= 300)
        // One more is cut.
        #expect(Self.composed(message + "y", [mira]).text.contains("…"))
        // 03 §5.8: 400 code points and no mention.
        #expect(Self.composed(String(repeating: "x", count: 400), []).text.unicodeScalars.count <= 300)
        // The reserve of two mentions is 2 + 11 + 12, so the limit is 275.
        let two = Self.composed(String(repeating: "x", count: 276), [mira, Posts.Mention(did: "did:plc:jonas", handle: "jonas.test")])
        #expect(two.text.hasPrefix(String(repeating: "x", count: 274) + "…\n\n@mira.test"))
    }

    private struct Hosts: Decodable {
        var hosts: [Row]
        struct Row: Decodable { var s: String; var host: String; var parsed: Bool; var idna: Bool? }
    }

    @Test func hostOfMatchesJS() throws {
        let fixture: Hosts = try JSLinksFixture.load("js-richtext-host")
        var rows = Mismatches()
        var notCompared = 0
        var refused = 0
        for row in fixture.hosts {
            // A host IDNA would rewrite is the one thing left as written (06 §2.15).
            if row.idna == true {
                notCompared += 1
                continue
            }
            if !row.parsed { refused += 1 }
            rows.checkText(RichText.hostOf(row.s), row.host, "hostOf(\(String(reflecting: row.s)))")
        }
        rows.report("RichText.hostOf")
        #expect(rows.checked >= 600)
        #expect(refused >= 200, "the rows that are no URL")
        #expect(notCompared == 15)
    }
}
