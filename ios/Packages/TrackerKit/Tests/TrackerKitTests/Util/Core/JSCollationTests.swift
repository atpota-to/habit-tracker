import Foundation
import Testing
import TrackerKit

/// The `jsLocaleCompare` rows of 01 §6.10, then every pair of
/// `js-core-collation.json`.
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

    // MARK: Against JS

    private struct Fixture: Decodable {
        var orders: [Order]
        var pairs: [Pair]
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
        #expect(fixture.orders.count == 5)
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
}
