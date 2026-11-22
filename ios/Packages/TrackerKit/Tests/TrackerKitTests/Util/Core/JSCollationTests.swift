import Foundation
import Testing
import TrackerKit

/// The `jsLocaleCompare` rows of 01 §6.10, then every pair, every sorted
/// list and every `base` row of `js-core-collation.json`.
@Suite struct JSCollationTests {
    @Test func localeCompareVectors() {
        let rows: [(String, String, Int)] = [
            ("ab", "aB", -1), ("a", "A", -1), ("B", "a", 1), ("Z", "a", 1),
            ("2026-10-20T08:00:00+01:00", "2026-10-20T08:00:00.000Z", 1), ("x10", "x9", -1), ("", "a", -1), ("abc", "ab", 1),
            ("2026-10-20", "2026-10-20T00:00:00.000Z", -1), ("_", "-", -1), ("a-b", "ab", -1), ("3kabc", "3kAbc", -1),
            ("morning-2026-10-01-1", "evening-2026-10-01-1", 1), ("x-2026-10-01-10", "x-2026-10-01-9", -1), ("é", "f", -1),
            ("a b", "ab", -1),
        ]
        for (a, b, want) in rows {
            #expect(jsLocaleCompare(a, b) == want, "\"\(a)\".localeCompare(\"\(b)\")")
            #expect(jsLocaleCompare(b, a) == -want, "\"\(b)\".localeCompare(\"\(a)\")")
        }
    }

    @Test func theThreeLevels() {
        #expect(jsLocaleCompare("", "") == 0)
        #expect(jsLocaleCompare("Run", "Run") == 0)
        // Letters first, then accents, then case.
        #expect(jsLocaleCompare("eb", "éa") == 1)
        #expect(jsLocaleCompare("Ea", "éa") == -1)
        #expect(jsLocaleCompare("é", "E") == 1)
        #expect(jsLocaleCompare("é", "è") == -1)
        // Composed or decomposed, the same letter.
        #expect(jsLocaleCompare("é", "e\u{301}") == 0)
        // A control character counts for nothing.
        #expect(jsLocaleCompare("a\u{1}b", "ab") == 0)
        // An emoji sorts before every digit and letter, as in ICU.
        #expect(jsLocaleCompare("🏃 Run", "Apple") == -1)
        #expect(jsLocaleCompare("🏃 Run", "1 mile") == -1)
        // Letters of other scripts come after z, lower case first.
        #expect(jsLocaleCompare("z", "я") == -1)
        #expect(jsLocaleCompare("я", "Я") == -1)
    }

    @Test func theOtherLatinLetters() {
        // A Latin letter with no accent to take off has ICU's place too:
        // between two letters of the alphabet, or as other letters. Node's
        // answers; each of the first eleven sorted after z before.
        let rows: [(String, String, Int)] = [
            ("Yıldız", "Yusuf", -1), ("Kıvanç", "Kubra", -1), ("Guðrún", "Gunnar", -1), ("Əli", "Zaur", -1), ("Əli", "Elif", 1),
            ("ĳs", "ik", -1), ("ı", "j", -1), ("ð", "e", -1), ("Ŋaire", "Nora", 1), ("Ŋaire", "Olga", -1), ("Þór", "Zeynep", 1),
            ("Kaʻahumanu", "Kai", -1), ("Kaʻahumanu", "Kahu", 1),
            // Two letters in one sit between their small and capital spellings.
            ("ĳ", "Ij", -1), ("ĳ", "iJ", 1), ("ǈ", "LJ", 1), ("ʰ", "H", 1), ("ª", "A", 1),
            // Catalan's l with a dot is one letter, however it is typed.
            ("col·lecció", "coŀlecció", 0), ("col·lecció", "colmena", -1), ("col·lecció", "collecció", 1),
        ]
        for (a, b, want) in rows {
            #expect(jsLocaleCompare(a, b) == want, "\"\(a)\".localeCompare(\"\(b)\")")
            #expect(jsLocaleCompare(b, a) == -want, "\"\(b)\".localeCompare(\"\(a)\")")
        }
    }

    @Test func whatAKeyboardTypesInPlaceOfASCII() {
        // Curly quotes, the no-break space, the ellipsis, dashes and the
        // fullwidth forms sort with the ASCII they stand for. Node's answers.
        let rows: [(String, String, Int)] = [
            ("O’Brian", "O'Brien", -1), ("O’Brien", "O'Brien", 1), ("a\u{A0}b", "a b", 1), ("a\u{A0}b", "a c", -1),
            ("a\u{3000}b", "a\u{A0}b", -1), ("Wait…", "Wait...", 1), ("Wait…", "Wait.", 1), ("Wait…", "Wait,", 1),
            ("Mon–Fri", "Mon-Fri", 1), ("Mon–Fri", "Mon,Fri", -1), ("¿Qué?", "?Que", 1), ("¿Qué?", "Que", -1),
            ("½", "1/2", 1), ("½", "1", 1), ("½", "2", -1), ("Ａ", "b", -1), ("Ａ", "a", 1), ("Ａ", "A", 1), ("ａ", "A", -1),
            ("“x”", "\"x\"", 1), ("“x”", "\"y\"", -1),
        ]
        for (a, b, want) in rows {
            #expect(jsLocaleCompare(a, b) == want, "\"\(a)\".localeCompare(\"\(b)\")")
            #expect(jsLocaleCompare(b, a) == -want, "\"\(b)\".localeCompare(\"\(a)\")")
        }
    }

    @Test func baseComparesLettersOnly() {
        // a.localeCompare(b, 'en', { sensitivity: 'base' }) (04 fact 13,
        // checkinSetup.js#trackerChoices): 0 where only an accent or a
        // capital differs. Node's answers.
        let rows: [(String, String, Int)] = [
            ("Résumé", "resume", 0), ("Run", "run", 0), ("Run", "Rún", 0), ("run", "Run 2", -1), ("a-b", "ab", -1), ("a b", "ab", -1),
            ("B", "a", 1), ("Zoë", "Zof", -1), ("ß", "SS", 0), ("æ", "AE", 0), ("ø", "O", 0), ("ð", "D", 0), ("ı", "i", 1),
            ("Mom’s", "Mom's", 0), ("Untitled", "untitled ", -1), ("x10", "X9", -1), ("a\u{1}b", "AB", 0), ("", "", 0),
        ]
        for (a, b, want) in rows {
            #expect(jsLocaleCompareBase(a, b) == want, "\"\(a)\" against \"\(b)\"")
            #expect(jsLocaleCompareBase(b, a) == -want, "\"\(b)\" against \"\(a)\"")
        }
        // Where the full comparison goes on to the accents and the case.
        #expect(jsLocaleCompare("Run", "run") == 1)
        #expect(jsLocaleCompare("Run", "Rún") == -1)
    }

    @Test func twoASCIIStringsAndTheSameWithOneOtherCharacterAgree() {
        // Two ASCII strings are compared byte by byte, anything else by its
        // weights: both ways give one order. A no-break space at the end of
        // both sends them the second way and changes no answer here (it
        // weighs as a space, and none of these strings holds a character
        // that sorts before one).
        let stamps = ["2026-10-20T08:00:00.000Z", "2026-10-20T08:00:00+01:00", "2026-10-20", "morning-2026-10-01-1", "Run", "run", "RUN", "r-un", "r\u{1}un", "", "x10", "x9"]
        for a in stamps {
            for b in stamps {
                let quick = jsLocaleCompare(a, b)
                #expect(quick == -jsLocaleCompare(b, a), "\(a) against \(b)")
                let slow = jsLocaleCompare(a + "\u{A0}", b + "\u{A0}")
                #expect(quick == slow, "\(a) against \(b): \(quick) byte by byte, \(slow) by weights")
                #expect(jsLocaleCompareBase(a, b) == jsLocaleCompareBase(a + "\u{A0}", b + "\u{A0}"), "\(a) against \(b), base")
            }
        }
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var orders: [Order]
        var pairs: [Pair]
        var base: [Pair]
        struct Order: Decodable { var name: String; var groups: [[String]] }
        struct Pair: Decodable { var a: String; var b: String; var c: Int }
    }

    private static func spelled(_ s: String) -> String {
        "\"\(s)\" " + s.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: "+")
    }

    /// Every pair of every sorted list: two strings of one group compare
    /// equal, and a string of an earlier group sorts first.
    @Test func wholeOrdersMatchJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-collation")
        #expect(fixture.orders.count == 9)
        for order in fixture.orders {
            var rows = Mismatches()
            let ranked = order.groups.enumerated().flatMap { index, group in group.map { (index, $0) } }
            for (rankA, a) in ranked {
                for (rankB, b) in ranked {
                    let want = rankA == rankB ? 0 : (rankA < rankB ? -1 : 1)
                    rows.check(jsLocaleCompare(a, b), want, "\(Self.spelled(a)) against \(Self.spelled(b))")
                }
            }
            rows.report("jsLocaleCompare, \(order.name)")
        }
    }

    @Test func localeCompareMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-collation")
        var rows = Mismatches()
        for pair in fixture.pairs {
            let spelled = "\(Array(pair.a.unicodeScalars).map { String($0.value, radix: 16) }) vs \(Array(pair.b.unicodeScalars).map { String($0.value, radix: 16) })"
            rows.check(jsLocaleCompare(pair.a, pair.b), pair.c, "\"\(pair.a)\".localeCompare(\"\(pair.b)\") \(spelled)")
            rows.check(jsLocaleCompare(pair.b, pair.a), -pair.c, "\"\(pair.b)\".localeCompare(\"\(pair.a)\") \(spelled)")
        }
        rows.report("jsLocaleCompare")
    }

    @Test func baseCompareMatchesJS() throws {
        let fixture: Fixture = try JSCoreFixture.load("js-core-collation")
        var rows = Mismatches()
        for pair in fixture.base {
            rows.check(jsLocaleCompareBase(pair.a, pair.b), pair.c, "\(Self.spelled(pair.a)) against \(Self.spelled(pair.b))")
            rows.check(jsLocaleCompareBase(pair.b, pair.a), -pair.c, "\(Self.spelled(pair.b)) against \(Self.spelled(pair.a))")
        }
        rows.report("jsLocaleCompareBase")
    }
}
