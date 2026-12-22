// JSText: JS string semantics (docs/ios/port/06-utils-social.md §2.0, vectors
// §5.1; 05's clampText vectors; 00-conventions §3.10). The rows marked Node
// were computed by Node 22 (`trim`, `length`, `slice`, `Array.from`,
// `TextEncoder`, `Intl.Segmenter`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSTextTests {
    // MARK: 06 §5.1

    @Test func collapseAndTrim() {
        let collapsed = JSText.collapseWS("  a \u{00A0}\u{3000} b\n")
        #expect(collapsed == " a b ")
        #expect(JSText.trim(collapsed) == "a b")
    }

    @Test func whitespaceIsJSWhitespace() {
        #expect(JSText.utf8Equal(JSText.trim("\u{FEFF}x\u{0085}"), "x\u{0085}")) // U+0085 is not JS whitespace; U+FEFF is
        #expect(JSText.trimEnd("  x \u{2028}\u{2029}\u{205F}") == "  x")
        #expect(JSText.removeAllWhitespace("a\u{1680}b\u{180E}c\u{200B}d") == "ab\u{180E}c\u{200B}d") // U+180E and U+200B are not
        let js: [UInt32] = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680, 0x2000, 0x2005, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF]
        let not: [UInt32] = [0x85, 0x180E, 0x200B, 0x200D, 0x2060, 0x1F600, 0x61]
        #expect(js.allSatisfy { JSText.isWhitespace(Unicode.Scalar($0)!) })
        #expect(!not.contains { JSText.isWhitespace(Unicode.Scalar($0)!) })
    }

    @Test func countsOfARunner() {
        let runner = "🏃🏽‍♀️"
        #expect(JSText.utf16Count(runner) == 7)
        #expect(JSText.scalars(runner).count == 5)
        #expect(runner.count == 1)
        #expect(JSText.utf8Count(runner) == 17)
        #expect(JSText.utf8Count("é") == 2)
        #expect(JSText.utf8Count("’") == 3)
        #expect(JSText.utf8Count("") == 0)
    }

    @Test func utf16PrefixDropsAHalfPair() {
        #expect(JSText.utf16Prefix("a😀b", 2) == "a")
    }

    // MARK: Node

    /// (s, `s.length`, `Array.from(s).length`, UTF-8 bytes).
    static let countRows: [(String, Int, Int, Int)] = [
        ("👨‍👩‍👧", 8, 5, 18), ("🇬🇧", 4, 2, 8), ("é", 1, 1, 2), ("e\u{0301}", 2, 2, 3), ("𝄞", 2, 1, 4), ("読", 1, 1, 3),
    ]

    @Test func countsMatchNode() {
        for (s, utf16, scalars, utf8) in Self.countRows {
            #expect(JSText.utf16Count(s) == utf16, "\(s)")
            #expect(JSText.scalars(s).count == scalars, "\(s)")
            #expect(JSText.utf8Count(s) == utf8, "\(s)")
        }
    }

    /// (s, n, `s.slice(0, n)` less a split high surrogate, `Array.from(s).slice(0, n).join('')`).
    static let prefixRows: [(String, Int, String, String)] = [
        ("a😀b", 2, "a", "a😀"), ("a😀b", 3, "a😀", "a😀b"), ("a😀b", -1, "a😀", "a😀"), ("a😀b", -2, "a", "a"),
        ("abc", 10, "abc", "abc"), ("abc", -10, "", ""), ("🇬🇧x", 3, "🇬", "🇬🇧x"),
    ]

    @Test func prefixesMatchNode() {
        for (s, n, utf16, scalars) in Self.prefixRows {
            #expect(JSText.utf8Equal(JSText.utf16Prefix(s, n), utf16), "\(s).slice(0, \(n))")
            #expect(JSText.utf8Equal(JSText.scalarPrefix(s, n), scalars), "Array.from(\(s)).slice(0, \(n))")
        }
    }

    @Test func lastIndexCountsCodeUnits() {
        #expect(JSText.utf16LastIndex(of: " ", in: "😀 a 😀 b") == 7)
        #expect(JSText.utf16LastIndex(of: "é", in: "é x e\u{0301}") == 0) // code units, not canonical equivalence
        #expect(JSText.utf16LastIndex(of: "z", in: "abc") == -1)
    }

    // MARK: clampText (05's Drafts.clampText vectors)

    @Test func clampTextByGraphemesAndBytes() {
        #expect(JSText.clampText(String(repeating: "読", count: 40), graphemes: 40, bytes: 80).count == 26)
        #expect(JSText.clampText(String(repeating: "😀", count: 45), graphemes: 40, bytes: 80).count == 20)
        #expect(JSText.clampText(String(repeating: "👨‍👩‍👧", count: 6), graphemes: 40, bytes: 80).count == 4)
        #expect(JSText.clampText("abcdef", graphemes: 3) == "abc")
        #expect(JSText.clampText("abcdef", graphemes: 10, bytes: 4) == "abcd")
        #expect(JSText.clampText("a🏃🏽‍♀️b", graphemes: 2, bytes: 17) == "a") // a cluster is never cut
    }

    @Test func utf8EqualIsByteEquality() {
        #expect("é" == "e\u{0301}") // Swift compares canonically
        #expect(!JSText.utf8Equal("é", "e\u{0301}")) // JS === does not
        #expect(JSText.utf8Equal("x", "x"))
        let long = String(repeating: "at://did:plc:test/", count: 9)
        #expect(JSText.utf8Equal("", "") && !JSText.utf8Equal("", "x") && !JSText.utf8Equal("x", ""))
        #expect(JSText.utf8Equal(long + "é", long + "é") && !JSText.utf8Equal(long + "a", long + "b"))
        #expect(!JSText.utf8Equal(long, long + "a") && !JSText.utf8Equal("K", "\u{212A}"))
        #expect(JSText.utf8Equal(String(long.dropFirst(5)), long.dropFirst(5).description) && JSText.utf8Equal("a\0b", "a\0b"))
        #expect(!JSText.utf8Equal("a\0b", "a\0c"), "past a NUL")
    }
}
