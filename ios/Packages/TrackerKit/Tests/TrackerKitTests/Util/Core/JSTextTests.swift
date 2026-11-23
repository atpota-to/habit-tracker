import Foundation
import Testing
import TrackerKit

/// The `JSText` rows of 06 §5.1 and the `clampText` rows of 05 §2.2.3, then
/// every row of `js-core-text.json`; `lowercased` against the `lower` rows
/// and the `finalSigma` runs of `js-design-text.json`.
@Suite struct JSTextTests {
    @Test func whitespaceVectors() {
        #expect(JSText.collapseWS("  a \u{00A0}\u{3000} b\n") == " a b ")
        #expect(JSText.trim(JSText.collapseWS("  a \u{00A0}\u{3000} b\n")) == "a b")
        // U+0085 is not JS whitespace; U+FEFF is.
        #expect(JSText.trim("\u{FEFF}x\u{0085}").unicodeScalars.elementsEqual("x\u{0085}".unicodeScalars))
        #expect(JSText.trimEnd("  x \n\u{2028}") == "  x")
        #expect(JSText.removeAllWhitespace(" a\tb \u{3000}c\n") == "abc")
        #expect(!JSText.isWhitespace("\u{200B}"))
        #expect(!JSText.isWhitespace("\u{180E}"))
        #expect(JSText.isWhitespace("\u{202F}"))
    }

    @Test func lengthVectors() {
        let runner = "🏃🏽‍♀️"
        #expect(JSText.utf16Count(runner) == 7)
        #expect(JSText.scalars(runner).count == 5)
        #expect(runner.count == 1)
        #expect(JSText.utf8Count(runner) == 17)        // richtext.js#utf8Len
        #expect(JSText.utf8Count("é") == 2)
        #expect(JSText.utf8Count("’") == 3)
        #expect(JSText.utf8Count("") == 0)
    }

    @Test func sliceVectors() {
        // The cut splits the pair; the high surrogate is dropped.
        #expect(JSText.utf16Prefix("a😀b", 2) == "a")
        #expect(JSText.utf16Prefix("a😀b", 3) == "a😀")
        #expect(JSText.utf16Prefix("abc", 10) == "abc")
        #expect(JSText.utf16Prefix("abc", 0) == "")
        #expect(JSText.utf16Prefix("abc", -1) == "ab")           // slice(0, -1)
        #expect(JSText.scalarPrefix("a😀b", 2) == "a😀")
        #expect(JSText.scalarPrefix("a😀b", -1) == "a😀")
        // Any Int: slice(0, -Infinity) leaves nothing, slice(0, Infinity) everything.
        #expect(JSText.scalarPrefix("abc", .min) == "")
        #expect(JSText.scalarPrefix("abc", .max) == "abc")
        #expect(JSText.utf16Prefix("abc", .min) == "")
        #expect(JSText.utf16Prefix("abc", .max) == "abc")
        #expect(JSText.utf16LastIndex(of: " ", in: "a b c") == 3)
        #expect(JSText.utf16LastIndex(of: " ", in: "😀 x") == 2)   // a UTF-16 offset
        #expect(JSText.utf16LastIndex(of: " ", in: "abc") == -1)
    }

    @Test func clampTextVectors() {
        #expect(JSText.clampText("abcdef", graphemes: 3) == "abc")
        #expect(JSText.clampText("abcdef", graphemes: 10, bytes: 4) == "abcd")
        // trackerDraft.js#clampCategory is clampText(s, 40, 80).
        #expect(JSText.clampText(String(repeating: "x", count: 50), graphemes: 40, bytes: 80).count == 40)
        let cjk = JSText.clampText(String(repeating: "読", count: 40), graphemes: 40, bytes: 80)
        #expect(cjk.count == 26)                                  // 78 bytes
        #expect(cjk.utf8.count <= 80)
        #expect(JSText.clampText(String(repeating: "😀", count: 45), graphemes: 40, bytes: 80).unicodeScalars.count == 20)
        let family = "👨‍👩‍👧"                                         // 18 bytes, never split
        #expect(JSText.clampText(String(repeating: family, count: 6), graphemes: 40, bytes: 80) == String(repeating: family, count: 4))
        #expect(JSText.graphemes(family + "ab").count == 3)       // graphemesOf
    }

    @Test func stackedConsonantsAreOneGrapheme() {
        // A consonant, a joining sign and the next consonant are one cluster
        // to Intl.Segmenter (Node 22, Unicode 17). A Swift Character knows
        // that for six scripts; JSText.graphemes for all twenty.
        let rows: [(String, [String])] = [
            ("ស្រី", ["ស្រី"]),                                  // Khmer srei: 4 code points
            ("ខ្មែរ", ["ខ្មែ", "រ"]),                            // Khmer
            ("ကမ္ဘာ", ["က", "မ္ဘ", "ာ"]),                        // Burmese
            ("သင်္ဘော", ["သ", "င်္ဘေ", "ာ"]),                    // Burmese, a mark before the joining sign
            ("ᨲ᩠ᩅ", ["ᨲ᩠ᩅ"]),                                   // Tai Tham
            ("क्षत्रिय", ["क्ष", "त्रि", "य"]),                   // Devanagari, which Swift knows too
            ("ក\u{17D2}", ["ក\u{17D2}"]),                       // nothing to join to
            ("ក\u{17D2}a", ["ក\u{17D2}", "a"]),                 // not a consonant after it
        ]
        for (s, want) in rows {
            let got = JSText.graphemes(s)
            #expect(got.map { Array($0.utf8) } == want.map { Array($0.utf8) }, "\(s): \(got)")
            #expect(got.joined().utf8.elementsEqual(s.utf8))
        }
        // clampText(s, 1): the whole word, where a Character would cut after
        // the joining sign and leave it dangling.
        #expect(JSText.clampText("ស្រី", graphemes: 1).unicodeScalars.count == 4)
        #expect(JSText.clampText("ខ្មែរ", graphemes: 1).unicodeScalars.count == 4)
        #expect(JSText.clampText("ကမ္ဘာ", graphemes: 2).unicodeScalars.count == 4)
        #expect(JSText.clampText("ស្រី", graphemes: 1, bytes: 11).isEmpty)      // 12 bytes, never split
    }

    @Test func equalityIsByCodeUnit() {
        #expect("é" == "e\u{301}")                                 // Swift's ==
        #expect(!JSText.utf8Equal("é", "e\u{301}"))               // JS's ===
        #expect(JSText.utf8Equal("é", "é"))
    }

    /// `String#includes`, which 05's connection filters, the Trackers list's
    /// search and the emoji search go through.
    @Test func includesGoesByCodeUnit() {
        #expect(JSText.includes("abc", ""))
        #expect(JSText.includes("", ""))
        #expect(!JSText.includes("", "a"))
        #expect(JSText.includes("Live at Leeds", "Live"))
        #expect(!JSText.includes("Live at Leeds", "live"))
        #expect(JSText.includes("e\u{301}", "e"))            // Swift's `contains` says no: it goes by character
        #expect(!JSText.includes("\u{E9}", "e"))
        #expect(!JSText.includes("\u{E9}", "e\u{301}"))       // and yes here: the two spell one character
        #expect(JSText.includes("a😀b", "😀b"))
        #expect(JSText.includes("aaab", "aab"))
        #expect(!JSText.includes("ab", "abc"))
    }

    @Test func lowercaseIsToLowerCase() {
        func lower(_ s: String) -> [UInt32] { JSText.lowercased(s).unicodeScalars.map(\.value) }
        func scalars(_ s: String) -> [UInt32] { s.unicodeScalars.map(\.value) }
        // A capital sigma that ends a word is the final form, ς (U+03C2);
        // anywhere else it is σ (U+03C3). Swift's lowercased() writes σ for both.
        #expect(lower("ΟΔΟΣ") == scalars("οδος"))
        #expect(scalars("ΟΔΟΣ".lowercased()) == scalars("οδοσ"))
        #expect(lower("ΟΔΟΣ ΑΛΦΑ") == scalars("οδος αλφα"))
        #expect(lower("ΟΔΟΣΑ") == scalars("οδοσα"))
        #expect(lower("ΑΣ") == scalars("ας"))
        #expect(lower("ΑΣΣ") == scalars("ασς"))
        // No letter before it: not the end of a word.
        #expect(lower("Σ") == scalars("σ"))
        #expect(lower(" Σ") == scalars(" σ"))
        #expect(lower("1Σ") == scalars("1σ"))
        // A full stop, an apostrophe, a colon and an accent are passed over
        // on the way to the letter on either side; a hyphen and a space are not.
        #expect(lower("a.Σ") == scalars("a.ς"))
        #expect(lower("aΣ.b") == scalars("aσ.b"))
        #expect(lower("aΣ’b") == scalars("aσ’b"))
        #expect(lower("aΣ:b") == scalars("aσ:b"))
        #expect(lower("aΣ-b") == scalars("aς-b"))
        #expect(lower("a\u{301}Σ") == scalars("a\u{301}ς"))
        #expect(lower("ΑΣ\u{301}Α") == scalars("ασ\u{301}α"))
        // A modifier letter is passed over too, though it is a cased letter.
        #expect(lower("ʰΣ") == scalars("ʰσ"))
        #expect(lower("aΣʰ") == scalars("aςʰ"))
        #expect(lower("aΣʰa") == scalars("aσʰa"))
        // The rest is each code point's own mapping, with no locale.
        #expect(lower("Hello World") == scalars("hello world"))
        #expect(lower("İstanbul") == scalars("i\u{307}stanbul"))
        #expect(lower("I") == scalars("i"))
        #expect(lower("STRASSE ẞ") == scalars("strasse ß"))
        #expect(lower("\u{212A}\u{212B}") == scalars("kå"))            // the Kelvin and Ångström signs
        #expect(lower("") == [])
    }

    /// The time `lowercased` takes grows with the text, not with its
    /// square: a link's actor, a handle and a pressed key reach it as they
    /// arrive (RouteParser.isMe, AuthWords.cleanHandle, KeyboardRules).
    ///
    /// Appending a mapping as a sequence to a `String.UnicodeScalarView`
    /// copies the whole text each time, which made these 720,000 scalars
    /// take ten seconds. The measure here is the same work with no rule in
    /// it, each scalar's own mapping appended once, timed in this process
    /// on this text: so the bound does not lean on how fast the machine or
    /// the build is. `lowercased` takes up to twice that; with the copy it
    /// took some two hundred times it.
    @Test func lowercasingTakesTimeInStepWithTheText() {
        let count = 80_000
        let text = String(repeating: "AB.CD-İΣ ", count: count)
        let clock = ContinuousClock()
        var readings: [String] = []
        var inStep = false
        // A stall of the machine can stretch one timing, so one try in
        // three that is in step is enough. The copy is out of step in all.
        for _ in 0..<3 where !inStep {
            var plain = String.UnicodeScalarView()
            let measure = clock.measure {
                for scalar in text.unicodeScalars {
                    for mapped in scalar.properties.lowercaseMapping.unicodeScalars { plain.append(mapped) }
                }
            }
            var lowered = ""
            let taken = clock.measure { lowered = JSText.lowercased(text) }
            // İ is two scalars in lower case, and the sigma ends a word each time.
            #expect(lowered.utf8.elementsEqual(String(repeating: "ab.cd-i\u{307}ς ", count: count).utf8))
            #expect(String(plain).utf8.elementsEqual(String(repeating: "ab.cd-i\u{307}σ ", count: count).utf8))
            inStep = taken < measure * 25
            readings.append("\(taken) against \(measure)")
        }
        #expect(inStep, "lowercased of \(count * 9) scalars against their mappings alone: \(readings)")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var whitespace: [UInt32]
        var trimmed: [UInt32]
        var cases: [Case]
        var prefix: [Prefix]
        var lastIndex: [LastIndex]
        var clamp: [Clamp]
        var graphemes: [Graphemes]
        var equal: [Equal]
        struct Case: Decodable {
            var s: String; var trim: String; var trimEnd: String; var collapse: String; var strip: String
            var utf16: Int; var scalars: [UInt32]; var utf8: Int
        }
        struct Prefix: Decodable { var s: String; var n: Int; var utf16: [UInt16]; var scalar: String }
        struct LastIndex: Decodable { var s: String; var needle: String; var i: Int }
        struct Clamp: Decodable { var s: String; var g: Int; var b: Int?; var r: String }
        struct Graphemes: Decodable { var s: String; var g: [String] }
        struct Equal: Decodable { var a: String; var b: String; var eq: Bool }
    }

    @Test func whitespaceIsTheJSSet() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-text")
        // Every scalar there is: the ones \s matches, and no other.
        var mine: [UInt32] = []
        for value in UInt32(0)...0x10FFFF {
            if let scalar = Unicode.Scalar(value), JSText.isWhitespace(scalar) { mine.append(value) }
        }
        #expect(mine == fixture.whitespace)
        #expect(mine == fixture.trimmed)
        #expect(mine.count == 25)
    }

    @Test func stringFunctionsMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-text")
        var rows = Mismatches()
        for row in fixture.cases {
            let name = "\(row.scalars.map { String($0, radix: 16) })"
            rows.checkText(JSText.trim(row.s), row.trim, "trim \(name)")
            rows.checkText(JSText.trimEnd(row.s), row.trimEnd, "trimEnd \(name)")
            rows.checkText(JSText.collapseWS(row.s), row.collapse, "collapseWS \(name)")
            rows.checkText(JSText.removeAllWhitespace(row.s), row.strip, "removeAllWhitespace \(name)")
            rows.check(JSText.utf16Count(row.s), row.utf16, "length \(name)")
            rows.check(JSText.scalars(row.s).map(\.value), row.scalars, "Array.from \(name)")
            rows.check(JSText.utf8Count(row.s), row.utf8, "utf8Len \(name)")
        }
        rows.report("JSText")
    }

    @Test func slicesMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-text")
        var rows = Mismatches()
        for row in fixture.prefix {
            // JS keeps a lone high surrogate where the cut splits a pair;
            // utf16Prefix drops it (06 §2.0.1), and that is the only difference.
            var want = row.utf16
            if let last = want.last, UTF16.isLeadSurrogate(last) { want.removeLast() }
            rows.check(Array(JSText.utf16Prefix(row.s, row.n).utf16), want, "\"\(row.s)\".slice(0, \(row.n))")
            rows.checkText(JSText.scalarPrefix(row.s, row.n), row.scalar, "Array.from(\"\(row.s)\").slice(0, \(row.n))")
        }
        for row in fixture.lastIndex {
            let needle = try #require(row.needle.count == 1 ? row.needle.first : nil, "the needle is one character")
            rows.check(JSText.utf16LastIndex(of: needle, in: row.s), row.i, "\"\(row.s)\".lastIndexOf(\"\(row.needle)\")")
        }
        rows.report("JSText slices")
    }

    @Test func clampTextMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-text")
        var rows = Mismatches()
        for row in fixture.clamp {
            let got = row.b.map { JSText.clampText(row.s, graphemes: row.g, bytes: $0) } ?? JSText.clampText(row.s, graphemes: row.g)
            rows.checkText(got, row.r, "clampText(\"\(row.s)\", \(row.g), \(row.b.map(String.init) ?? "∞"))")
        }
        rows.report("JSText.clampText")
    }

    @Test func graphemesMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-text")
        var rows = Mismatches()
        for row in fixture.graphemes {
            let name = "graphemesOf \(row.s.unicodeScalars.map { String($0.value, radix: 16) })"
            rows.check(JSText.graphemes(row.s).map { Array($0.utf8) }, row.g.map { Array($0.utf8) }, name)
        }
        rows.report("JSText.graphemes")
    }

    @Test func equalityMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-text")
        var rows = Mismatches()
        for row in fixture.equal {
            rows.check(JSText.utf8Equal(row.a, row.b), row.eq, "\"\(row.a)\" === \"\(row.b)\"")
        }
        rows.report("JSText.utf8Equal")
    }

    /// `lower` of `js-design-text.json` (`design-pure.mjs`, unit 2p, whose
    /// Section action the helper was written for): `s.toLowerCase()`.
    private struct LowerFixture: Decodable {
        var lower: [Row]
        var finalSigma: FinalSigma
        struct Row: Decodable { var s: String; var r: String }
        /// Runs of code points, first and last.
        struct FinalSigma: Decodable { var letters: [[UInt32]]; var passedOver: [[UInt32]] }
    }

    @Test func lowercaseMatchesJS() throws {
        let fixture: LowerFixture = try JSCoreFixture.load("js-design-text")
        var rows = Mismatches()
        var finals = 0
        for row in fixture.lower {
            let name = "\(row.s.unicodeScalars.map { String($0.value, radix: 16) }).toLowerCase()"
            rows.check(JSText.lowercased(row.s).unicodeScalars.map { String($0.value, radix: 16) },
                       row.r.unicodeScalars.map { String($0.value, radix: 16) }, name)
            if row.r.unicodeScalars.contains("\u{3C2}"), row.s.unicodeScalars.contains("\u{3A3}") { finals += 1 }
        }
        // The rows do hold the one rule that looks at a letter's neighbours.
        #expect(finals > 40)
        #expect(fixture.lower.count > 250)
        rows.report("JSText.lowercased")
    }

    /// Every scalar there is, before a capital sigma: a letter (the sigma
    /// after it is final), one that is passed over on the way to a letter,
    /// or neither, as `toLowerCase()` takes it. The two properties the rule
    /// reads come from the standard library's tables; this holds them to
    /// Node's on whatever platform the suite runs.
    @Test func theFinalSigmaTakesEveryCodePointAsJSDoes() throws {
        let fixture: LowerFixture = try JSCoreFixture.load("js-design-text")
        var want = [UInt8](repeating: 0, count: 0x11_0000)
        for (kind, runs) in [(UInt8(1), fixture.finalSigma.letters), (2, fixture.finalSigma.passedOver)] {
            for run in runs {
                let first = try #require(run.first), last = try #require(run.last)
                try #require(run.count == 2 && first <= last && last <= 0x10_FFFF)
                for value in first...last { want[Int(value)] = kind }
            }
        }
        func endsFinal(_ scalars: [Unicode.Scalar]) -> Bool {
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars)
            return JSText.lowercased(String(view)).unicodeScalars.last == "\u{3C2}"
        }
        var rows = Mismatches()
        for value in UInt32(0)...0x10_FFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            let got: UInt8 = endsFinal([scalar, "\u{3A3}"]) ? 1 : endsFinal(["a", scalar, "\u{3A3}"]) ? 2 : 0
            rows.check(got, want[Int(value)], "U+\(String(value, radix: 16, uppercase: true)) before a capital sigma (1 a letter, 2 passed over, 0 neither)")
        }
        #expect(fixture.finalSigma.letters.count > 100 && fixture.finalSigma.passedOver.count > 300)
        rows.report("JSText.lowercased's final sigma")
    }
}
