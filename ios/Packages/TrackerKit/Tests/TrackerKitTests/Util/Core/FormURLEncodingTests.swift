import Foundation
import Testing
import TrackerKit

/// The encoding rows of 06 §5.1 and of 03 §5.1 (was `JSEncodingTests`),
/// then every row of `js-core-url.json`.
@Suite struct FormURLEncodingTests {
    @Test func formEncodeVectors() {
        #expect(FormURLEncoding.encode("a b+c/d?e=f&g~h*i-j_k.l!m'n(o)p") == "a+b%2Bc%2Fd%3Fe%3Df%26g%7Eh*i-j_k.l%21m%27n%28o%29p")
        #expect(FormURLEncoding.encode("🏃 é ’") == "%F0%9F%8F%83+%C3%A9+%E2%80%99")
    }

    @Test func queryDroppingEmptyVectors() {
        let pairs: [(String, String?)] = [
            ("kind", "log"), ("title", "Run · km & “x”"), ("value", "0"), ("subtitle", ""), ("handle", nil), ("unit", nil),
        ]
        #expect(FormURLEncoding.queryDroppingEmpty(pairs) == "kind=log&title=Run+%C2%B7+km+%26+%E2%80%9Cx%E2%80%9D&value=0")
        #expect(FormURLEncoding.queryDroppingEmpty([]) == "")
    }

    @Test func uriComponentVectors() {
        #expect(URIComponent.encode("did:plc:preview7harness7fixturez") == "did%3Aplc%3Apreview7harness7fixturez")
        #expect(URIComponent.encode("did:plc:abc!*'()~ +") == "did%3Aplc%3Aabc!*'()~%20%2B")           // 03 §5.1
        #expect(URIComponent.decode("a%3Ab") == "a:b")
        #expect(URIComponent.decode("%E0%A4%A") == nil)
        #expect(URIComponent.decode("a+b") == "a+b")                                                   // "+" is not a space here
    }

    @Test func xrpcQueryVectors() {
        // 03 §5.1: formQuery.
        #expect(FormURLEncoding.query(items: [
            ("q", .string("c++ a&b")), ("cursor", .string("2026-10-18T19:20:00.123+00:00")), ("r", .string("did:plc:x")),
        ]) == "q=c%2B%2B+a%26b&cursor=2026-10-18T19%3A20%3A00.123%2B00%3A00&r=did%3Aplc%3Ax")
        // The query of HostSettings.xrpcURL's row: nil dropped, "" kept, a list comma-joined.
        #expect(FormURLEncoding.query(items: [
            ("a", .int(1)), ("b", nil), ("d", .string("x y")), ("e", .bool(false)), ("f", .string("")), ("g", .list(["p", "q"])),
        ]) == "a=1&d=x+y&e=false&f=&g=p%2Cq")
        #expect(FormURLEncoding.query(items: []) == "")
        // listRecords through the proxy, the typeahead, the sign-in URL (their queries only).
        #expect(FormURLEncoding.query(items: [
            ("repo", .string("did:plc:alex")), ("collection", .string("to.atpota.tracker.entry")), ("limit", .int(100)), ("cursor", nil),
        ]) == "repo=did%3Aplc%3Aalex&collection=to.atpota.tracker.entry&limit=100")
        #expect(FormURLEncoding.query(items: [("q", .string("mira ok")), ("limit", .int(8))]) == "q=mira+ok&limit=8")
        #expect(FormURLEncoding.query(items: [
            ("handle", .string("alice.bsky.social")), ("redirect_uri", .string("tracker://oauth/callback")),
        ]) == "handle=alice.bsky.social&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback")
    }

    @Test func decodeFormVectors() {
        func pairs(_ query: String) -> [[String]] { FormURLEncoding.decodeForm(query).map { [$0.0, $0.1] } }
        // "+" is a space, which URLComponents.queryItems leaves alone.
        #expect(pairs("session=abc&did=did%3Aplc%3Aalex&error=The+user+said+no") == [
            ["session", "abc"], ["did", "did:plc:alex"], ["error", "The user said no"],
        ])
        #expect(pairs("?a=1&a=2&b") == [["a", "1"], ["a", "2"], ["b", ""]])
        #expect(pairs("a=b=c&&=x&%zz=%4") == [["a", "b=c"], ["", "x"], ["%zz", "%4"]])
        #expect(pairs("") == [])
        // A broken escape beside a character past ASCII: the escape is one
        // U+FFFD and the character stays, as the URL standard and a browser
        // have it. (Node's own URLSearchParams gives two U+FFFD here, which
        // is why the fixture holds no such row.)
        #expect(pairs("a=%C3é") == [["a", "\u{FFFD}é"]])
        #expect(pairs("é%FF=ü%E2%82") == [["é\u{FFFD}", "ü\u{FFFD}"]])
        // What the serializer wrote reads back.
        let written = FormURLEncoding.query(items: [("title", .string("Run · km & “x” + 100%")), ("to", .string("/profile/did:plc:mira"))])
        #expect(pairs(written) == [["title", "Run · km & “x” + 100%"], ["to", "/profile/did:plc:mira"]])
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var component: [Encoded]
        var form: [Encoded]
        var decode: [Decoded]
        var query: [Query]
        var dropEmpty: [DropEmpty]
        var parse: [Parse]
        struct Encoded: Decodable { var s: String; var enc: String }
        struct Decoded: Decodable { var s: String; var r: String? }
        struct Query: Decodable { var items: [Item]; var q: String }
        struct DropEmpty: Decodable { var pairs: [[String?]]; var q: String }
        struct Parse: Decodable { var q: String; var pairs: [[String]] }

        /// `[name, value]`, the value a string, a whole number, a boolean, a list of strings or null.
        struct Item: Decodable {
            var name: String
            var value: QueryValue?

            init(from decoder: any Decoder) throws {
                var pair = try decoder.unkeyedContainer()
                name = try pair.decode(String.self)
                if try pair.decodeNil() {
                    value = nil
                } else if let bool = try? pair.decode(Bool.self) {
                    value = .bool(bool)
                } else if let int = try? pair.decode(Int.self) {
                    value = .int(int)
                } else if let string = try? pair.decode(String.self) {
                    value = .string(string)
                } else {
                    value = .list(try pair.decode([String].self))
                }
            }
        }
    }

    @Test func encodeURIComponentMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-url")
        var rows = Mismatches()
        for row in fixture.component {
            rows.checkText(URIComponent.encode(row.s), row.enc, "encodeURIComponent(\"\(row.s)\")")
            // And back: decodeURIComponent undoes encodeURIComponent.
            rows.checkText(URIComponent.decode(row.enc), row.s, "decodeURIComponent(\"\(row.enc)\")")
        }
        rows.report("URIComponent.encode")
    }

    @Test func decodeURIComponentMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-url")
        var rows = Mismatches()
        for row in fixture.decode {
            rows.checkText(URIComponent.decode(row.s), row.r, "decodeURIComponent(\"\(row.s)\")")
        }
        rows.report("URIComponent.decode")
    }

    @Test func formSerializerMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-url")
        var rows = Mismatches()
        for row in fixture.form {
            rows.checkText(FormURLEncoding.encode(row.s), row.enc, "URLSearchParams value \"\(row.s)\"")
        }
        for row in fixture.query {
            rows.checkText(FormURLEncoding.query(items: row.items.map { ($0.name, $0.value) }), row.q, "query \(row.items.map(\.name))")
        }
        for row in fixture.dropEmpty {
            let pairs = try row.pairs.map { pair -> (String, String?) in (try #require(pair[0]), pair[1]) }
            rows.checkText(FormURLEncoding.queryDroppingEmpty(pairs), row.q, "og.js#qs \(row.pairs)")
        }
        rows.report("FormURLEncoding")
    }

    @Test func formParserMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-url")
        var rows = Mismatches()
        for row in fixture.parse {
            let got = FormURLEncoding.decodeForm(row.q)
            rows.check(got.count, row.pairs.count, "pairs of \"\(row.q)\"")
            for (mine, theirs) in zip(got, row.pairs) {
                rows.checkText(mine.0, theirs[0], "a name of \"\(row.q)\"")
                rows.checkText(mine.1, theirs[1], "a value of \"\(row.q)\"")
            }
        }
        rows.report("FormURLEncoding.decodeForm")
    }
}
