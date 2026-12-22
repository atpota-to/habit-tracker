// `JSPattern` (docs/ios/port/05-utils-trackers.md §2.0.3): a JS regex without
// the `u` flag, as Node 22 matches it. Each expectation is `m[0]` (or the
// replaced text) of the same pattern there.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSPatternTests {
    func first(_ pattern: String, _ text: String, i: Bool = false) -> String? {
        JSPattern(pattern, ignoringCase: i).firstMatch(in: text)?[0]
    }

    @Test func classesAreAscii() {
        #expect(first(#"\w+"#, "café_1") == "caf")
        #expect(first(#"\w+"#, "é") == nil)
        #expect(first(#"\d+"#, "٣ 42") == "42")
        #expect(first(#"\W"#, "aé") == "é")
        #expect(first(#"\D"#, "4٣") == "٣")
        // `\b` sits between an ASCII word and anything else, an accent included.
        #expect(first(#"caf\b"#, "café") == "caf")
        #expect(first(#"\bb"#, "éb") == "b")
        #expect(first(#"[\w-]+"#, "a-é") == "a-")
    }

    @Test func spaceIsWhatTrimDrops() {
        for space in ["\u{A0}", "\u{FEFF}", "\u{2003}", "\u{202F}", "\u{3000}", "\u{2028}", "\u{B}"] {
            #expect(first(#"a\sb"#, "a\(space)b") != nil, "U+\(String(space.unicodeScalars.first!.value, radix: 16))")
        }
        // Not whitespace to JS.
        for other in ["\u{200B}", "\u{85}", "\u{180E}"] { #expect(first(#"a\sb"#, "a\(other)b") == nil) }
        #expect(first(#"\S+"#, "\u{85}a b") == "\u{85}a")
        #expect(first(#"[^\s]+"#, "a\u{FEFF}b") == "a")
    }

    @Test func dotAndTheEnds() {
        for newline in ["\n", "\r", "\u{2028}", "\u{2029}"] { #expect(first(".+", "a\(newline)b") == "a") }
        #expect(first(".+", "a\u{85}b\u{B}c") == "a\u{85}b\u{B}c")
        // `$` is the very end, not before a last newline.
        #expect(first("a$", "a\n") == nil)
        #expect(first("a$", "ba") == "a")
        #expect(first(#"\$"#, "a$") == "$")
        #expect(first("[$]", "a$") == "$")
        #expect(first("[[]", "a[") == "[")
    }

    @Test func caseFoldsAsciiLettersOnly() {
        #expect(first("min", "MIN", i: true) == "MIN")
        // K (Kelvin) and ſ (long s) fold to k and s only under `u`.
        #expect(first("k", "\u{212A}", i: true) == nil)
        #expect(first("s", "\u{17F}", i: true) == nil)
        #expect(first("[a-z]+", "ABc", i: true) == "ABc")
    }

    @Test func groupsAndReplacing() throws {
        let m = try #require(JSPattern(#"^(min|max)\s+(\d+)(x)?"#).firstMatch(in: "max 40"))
        #expect(m[1] == "max")
        #expect(m[2] == "40")
        #expect(m[3] == nil)
        #expect(JSPattern(#"\d+"#).replacing(in: "a1b22") { "<\($0[0] ?? "")>" } == "a<1>b<22>")
        #expect(JSPattern(#"\s*\n\s*"#).replacing(in: "one \n two\nthree") { _ in " " } == "one two three")
        #expect(JSPattern("b").matches("abc"))
        #expect(!JSPattern("^b").matches("abc"))
        // UTF-16 units, as `m.index` counts.
        #expect(JSPattern("b").firstMatch(in: "🏃b")?.range == 2..<3)
    }
}
