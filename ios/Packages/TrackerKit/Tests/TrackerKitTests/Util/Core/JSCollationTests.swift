// jsLocaleCompare: `a.localeCompare(b)` with no locale, ICU's root collation
// (docs/ios/port/01-model.md §4.14, vectors §6.10; 00-conventions §3.10). The
// rows past §6.10 were computed by Node 22 (ICU 78), whose signs the web reads.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JSCollationTests {
    // MARK: 01 §6.10

    static let specRows: [(String, String, Int)] = [
        ("ab", "aB", -1), ("a", "A", -1), ("B", "a", 1), ("Z", "a", 1),
        ("2026-10-20T08:00:00+01:00", "2026-10-20T08:00:00.000Z", 1),
        ("x10", "x9", -1), ("", "a", -1), ("abc", "ab", 1),
        ("2026-10-20", "2026-10-20T00:00:00.000Z", -1), ("_", "-", -1), ("a-b", "ab", -1),
        ("3kabc", "3kAbc", -1), ("morning-2026-10-01-1", "evening-2026-10-01-1", 1),
        ("x-2026-10-01-10", "x-2026-10-01-9", -1), ("é", "f", -1), ("a b", "ab", -1),
    ]

    @Test func specSigns() {
        for (a, b, want) in Self.specRows {
            #expect(jsLocaleCompare(a, b) == want, "(\(a.debugDescription), \(b.debugDescription))")
            #expect(jsLocaleCompare(b, a) == -want, "(\(b.debugDescription), \(a.debugDescription))")
        }
    }

    // MARK: Node 22

    static let nodeRows: [(String, String, Int)] = [
        // Equal under the collation, or only by code point
        ("a", "a", 0), ("é", "e\u{0301}", 0), ("a\u{0000}b", "ab", 0), ("a\u{200B}b", "ab", 0),
        // Accents are secondary, case tertiary
        ("é", "e", 1), ("é", "É", -1), ("resume", "résumé", -1), ("Zoë", "Zoe", 1), ("Zoé", "Zoë", -1),
        // Letters that expand or stand apart
        ("Strauß", "Strauss", 1), ("Ægir", "Aegir", 1), ("ø", "o", 1), ("ł", "m", -1), ("ı", "i", 1),
        ("ð", "d", 1), ("þ", "z", 1), ("ŋ", "n", 1),
        // Punctuation, symbols and digits before letters
        ("Mira’s run", "Miras run", -1), ("O’Brien", "O'Brien", 1), ("Walk – daily", "Walk - daily", 1),
        ("#1", "@me", 1), ("$5", "€5", -1), ("½ marathon", "1/2 marathon", 1), ("🏃 Run", "Run", -1),
        ("10k", "5k", -1), ("٢", "3", -1), ("ａ", "a", 1),
        // Scripts in UCA order
        ("Иван", "иван", 1), ("Ёлка", "Елка", 1), ("α", "a", 1), ("Ωμέγα", "Ψ", 1), ("김", "이", -1),
        ("佐藤", "鈴木", -1), ("さとう", "サトウ", -1), ("か", "が", -1), ("一", "中", -1),
        // Whitespace orders tab < LF < VT < FF < CR < space
        ("\t", " ", -1), ("\n", "\r", -1), ("\u{00A0}", " ", 1),
    ]

    @Test func nodeSigns() {
        for (a, b, want) in Self.nodeRows {
            #expect(jsLocaleCompare(a, b) == want, "(\(a.debugDescription), \(b.debugDescription))")
            #expect(jsLocaleCompare(b, a) == -want, "(\(b.debugDescription), \(a.debugDescription))")
        }
    }

    @Test func sortsNamesAsTheWebDoes() {
        let names = ["water", "Water", "WATER", "Sleep", "Steps", "Stretch", "Read 📚", "Read", "#1", "@me", "10k", "5k", "Água", "Agua"]
        let sorted = names.sorted { jsLocaleCompare($0, $1) < 0 }
        // [...names].sort((a, b) => a.localeCompare(b)) in Node 22
        #expect(sorted == ["@me", "#1", "10k", "5k", "Agua", "Água", "Read", "Read 📚", "Sleep", "Steps", "Stretch", "water", "Water", "WATER"])
    }
}
