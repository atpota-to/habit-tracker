// URIComponent and FormURLEncoding: `encodeURIComponent`,
// `decodeURIComponent` and URLSearchParams (docs/ios/port/06-utils-social.md
// §2.0, vectors §5.1; 03-services.md §5.1, there named JSEncodingTests;
// 00-conventions §3.10). The rows marked Node were computed by Node 22, except
// that a raw non-ASCII character in a form query is decoded as the WHATWG URL
// standard and browsers do (Node 22 mis-decodes one that sits beside a %
// escape: `[...new URLSearchParams('%7eé%G1')]` gives `~�%G1`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FormURLEncodingTests {
    // MARK: 06 §5.1

    @Test func formEncode() {
        #expect(FormURLEncoding.encode("a b+c/d?e=f&g~h*i-j_k.l!m'n(o)p")
            == "a+b%2Bc%2Fd%3Fe%3Df%26g%7Eh*i-j_k.l%21m%27n%28o%29p")
        #expect(FormURLEncoding.encode("🏃 é ’") == "%F0%9F%8F%83+%C3%A9+%E2%80%99")
    }

    @Test func queryDroppingEmptyValues() {
        let pairs: [(String, String?)] = [("kind", "log"), ("title", "Run · km & “x”"), ("value", "0"), ("subtitle", ""), ("handle", nil), ("unit", nil)]
        #expect(FormURLEncoding.queryDroppingEmpty(pairs) == "kind=log&title=Run+%C2%B7+km+%26+%E2%80%9Cx%E2%80%9D&value=0")
    }

    @Test func uriComponent() {
        #expect(URIComponent.encode("did:plc:preview7harness7fixturez") == "did%3Aplc%3Apreview7harness7fixturez")
        #expect(URIComponent.decode("a%3Ab") == "a:b")
        #expect(URIComponent.decode("%E0%A4%A") == nil)
    }

    // MARK: 03 §5.1

    @Test func queryItems() {
        let items: QueryItems = [("q", .string("c++ a&b")), ("cursor", .string("2026-10-18T19:20:00.123+00:00")), ("r", .string("did:plc:x"))]
        #expect(FormURLEncoding.query(items: items) == "q=c%2B%2B+a%26b&cursor=2026-10-18T19%3A20%3A00.123%2B00%3A00&r=did%3Aplc%3Ax")
        #expect(URIComponent.encode("did:plc:abc!*'()~ +") == "did%3Aplc%3Aabc!*'()~%20%2B")
        let typed: QueryItems = [("a", .int(1)), ("b", nil), ("d", .string("x y")), ("e", .bool(false)), ("f", .string("")), ("g", .list(["p", "q"]))]
        #expect(FormURLEncoding.query(items: typed) == "a=1&d=x+y&e=false&f=&g=p%2Cq")
        #expect(FormURLEncoding.query(items: []) == "")
        #expect(FormURLEncoding.query(items: [("q", .string("mira ok")), ("limit", .int(8))]) == "q=mira+ok&limit=8")
        #expect(FormURLEncoding.query(items: [("actors", .string("did:plc:a")), ("actors", .string("did:web:ex.com"))])
            == "actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com")
    }

    // MARK: Node

    /// (s, encodeURIComponent, URLSearchParams' value).
    static let encodeRows: [(String, String, String)] = [
        ("😀", "%F0%9F%98%80", "%F0%9F%98%80"),
        ("a𝄞b", "a%F0%9D%84%9Eb", "a%F0%9D%84%9Eb"),
        ("中文 ’", "%E4%B8%AD%E6%96%87%20%E2%80%99", "%E4%B8%AD%E6%96%87+%E2%80%99"),
        ("\u{0000}\u{007F}\u{0080}", "%00%7F%C2%80", "%00%7F%C2%80"),
        ("-_.!~*'()", "-_.!~*'()", "-_.%21%7E*%27%28%29"),
        ("#$&+,/:;=?@[]", "%23%24%26%2B%2C%2F%3A%3B%3D%3F%40%5B%5D", "%23%24%26%2B%2C%2F%3A%3B%3D%3F%40%5B%5D"),
        ("e\u{0301}", "e%CC%81", "e%CC%81"), // no normalization
    ]

    @Test func encodeMatchesNode() {
        for (s, uri, form) in Self.encodeRows {
            #expect(URIComponent.encode(s) == uri, "\(s.debugDescription)")
            #expect(FormURLEncoding.encode(s) == form, "\(s.debugDescription)")
        }
    }

    /// (s, decodeURIComponent, nil where it throws URIError).
    static let decodeRows: [(String, String?)] = [
        ("%F0%9F%98%80", "😀"), ("%f0%9f%98%80", "😀"), ("%ED%A0%80", nil), ("%C0%80", nil), ("%F4%90%80%80", nil),
        ("%E2%82", nil), ("%E2%82%AC", "€"), ("%", nil), ("%2", nil), ("%G1", nil), ("a+b", "a+b"), ("%25", "%"),
        ("%C3%A9%20x", "é x"), ("é", "é"),
    ]

    @Test func decodeMatchesNode() {
        for (s, want) in Self.decodeRows {
            #expect(URIComponent.decode(s) == want, "\(s)")
        }
    }

    /// (query, `[...new URLSearchParams(query)]`).
    static let formRows: [(String, [(String, String)])] = [
        ("?a=1&b=x+y&&c", [("a", "1"), ("b", "x y"), ("c", "")]),
        ("a=%zz&b=%C3%A9&c=%FF", [("a", "%zz"), ("b", "é"), ("c", "\u{FFFD}")]),
        ("=v&k=", [("", "v"), ("k", "")]),
        ("x=1=2&x=3", [("x", "1=2"), ("x", "3")]),
        ("??a=1", [("?a", "1")]),
        ("q=%E2%80%99+%F0%9F%98%80", [("q", "’ 😀")]),
        ("session=abc&did=did%3Aplc%3Ax&signin=n0nce", [("session", "abc"), ("did", "did:plc:x"), ("signin", "n0nce")]),
        ("%7eé%G1", [("~é%G1", "")]), // WHATWG; Node 22 gives ~�%G1
        ("", []),
    ]

    @Test func decodeFormMatchesURLSearchParams() {
        for (query, want) in Self.formRows {
            let got = FormURLEncoding.decodeForm(query)
            #expect(got.map(\.0) == want.map(\.0) && got.map(\.1) == want.map(\.1), "\(query)")
        }
    }

    @Test func roundTrip() {
        let pairs: QueryItems = [("title", .string("Run · km & “x” 🏃🏽‍♀️ = 100%")), ("k", .string("a+b c"))]
        let decoded = FormURLEncoding.decodeForm(FormURLEncoding.query(items: pairs))
        #expect(decoded.map(\.1) == ["Run · km & “x” 🏃🏽‍♀️ = 100%", "a+b c"])
    }
}
