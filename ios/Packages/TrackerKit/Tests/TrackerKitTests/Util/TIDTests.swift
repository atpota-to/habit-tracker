import Foundation
import Testing
import TrackerKit

/// 01 §6.3, then every row of `js-ids-tid.json`.
@Suite struct TIDTests {
    private static let alphabet = "234567abcdefghijklmnopqrstuvwxyz"
    /// 2026-10-20T12:00:00.000Z
    private static let noon = Date(timeIntervalSince1970: 1_792_497_600)

    /// JS string order (code units), which for a TID is byte order.
    private static func precedes(_ a: String, _ b: String) -> Bool {
        a.utf8.lexicographicallyPrecedes(b.utf8)
    }

    @Test func encodeVectors() {
        let rows: [(UInt64, UInt16, String)] = [
            (0, 0, "2222222222222"),
            (1, 0, "2222222222322"),
            (0, 1, "2222222222223"),
            (0, 1023, "22222222222zz"),
            (1_700_000_000_000_000, 0, "3ke6kg3wk2222"),
            (1_760_000_000_000_000, 512, "3m2qrrgw222k2"),
            (1_792_497_600_000_000, 7, "3mycljfew222b"),            // 2026-10-20T12:00:00Z
            (1_792_497_600_000_001, 7, "3mycljfew232b"),
        ]
        for (micros, clockId, want) in rows {
            #expect(TID.encode(micros: micros, clockId: clockId) == want, "micros \(micros), clock \(clockId)")
        }
    }

    /// Only ten bits of the clock id are written (`_clockId & 0x3ff`), and
    /// no `micros` traps.
    @Test func encodeTakesAnyNumbers() {
        #expect(TID.encode(micros: 0, clockId: 1024) == "2222222222222")
        #expect(TID.encode(micros: 0, clockId: 1025) == "2222222222223")
        #expect(TID.encode(micros: 0, clockId: .max) == "22222222222zz")
        #expect(JSIdsFixture.isKey(TID.encode(micros: .max, clockId: .max), alphabet: Self.alphabet))
        // The 65th bit is bit 54 of micros, and the bits above it are not written.
        #expect(TID.encode(micros: 1 << 54, clockId: 0) != TID.encode(micros: 0, clockId: 0))
        #expect(TID.encode(micros: 1 << 55, clockId: 0) == TID.encode(micros: 0, clockId: 0))
    }

    @Test func generatorVectors() {
        let generator = TIDGenerator(clockId: 7)
        #expect(generator.clockId == 7)
        #expect(generator.next(now: Self.noon) == "3mycljfew222b")
        #expect(generator.next(now: Self.noon) == "3mycljfew232b")                          // micros + 1
        // The clock going backwards never makes a smaller TID.
        #expect(generator.next(now: Self.noon.addingTimeInterval(-1)) == "3mycljfew242b")   // micros + 2
        // A later time is taken as it is.
        #expect(generator.next(now: Self.noon.addingTimeInterval(1)) == TID.encode(micros: 1_792_497_601_000_000, clockId: 7))
    }

    /// `Date.now()` is whole milliseconds: what is left of `now` is dropped,
    /// and a time at or before 1970 is the first microsecond.
    @Test func generatorReadsWholeMilliseconds() {
        let generator = TIDGenerator(clockId: 0)
        #expect(generator.next(now: Date(timeIntervalSince1970: 1_792_497_600.1239)) == TID.encode(micros: 1_792_497_600_123_000, clockId: 0))
        let early = TIDGenerator(clockId: 0)
        #expect(early.next(now: Date(timeIntervalSince1970: -5)) == TID.encode(micros: 1, clockId: 0))
        #expect(early.next(now: Date(timeIntervalSince1970: 0)) == TID.encode(micros: 2, clockId: 0))
        #expect(JSIdsFixture.isKey(TIDGenerator(clockId: 0).next(now: .distantFuture), alphabet: Self.alphabet))
        #expect(JSIdsFixture.isKey(TIDGenerator(clockId: 0).next(now: .distantPast), alphabet: Self.alphabet))
    }

    @Test func generateTidIsATidAndOnlyGrows() {
        #expect(TIDGenerator.shared.clockId < 1024)
        #expect(TIDGenerator().clockId < 1024)
        var last = generateTid()
        #expect(JSIdsFixture.isKey(last, alphabet: Self.alphabet))
        #expect(last.hasPrefix("3"))                                    // any date from 2005 to 2040
        for _ in 0..<1000 {
            let next = generateTid()
            #expect(JSIdsFixture.isKey(next, alphabet: Self.alphabet))
            #expect(Self.precedes(last, next), "\(next) after \(last)")
            last = next
        }
        let rkey = generateRkey()
        #expect(JSIdsFixture.isKey(rkey, alphabet: Self.alphabet))
        #expect(Self.precedes(last, rkey))
    }

    /// The generator is one piece of shared state (01 §4.16): calls from
    /// several tasks at once still hand out each microsecond once.
    @Test func generatorHandsOutEachMicrosecondOnce() async {
        let generator = TIDGenerator(clockId: 3)
        let now = Self.noon
        let lists = await withTaskGroup(of: [String].self) { group in
            for _ in 0..<8 {
                group.addTask { (0..<500).map { _ in generator.next(now: now) } }
            }
            var lists: [[String]] = []
            for await list in group { lists.append(list) }
            return lists
        }
        for list in lists {
            #expect(zip(list, list.dropFirst()).allSatisfy { Self.precedes($0, $1) })
        }
        let expected = Set((0..<4000).map { TID.encode(micros: 1_792_497_600_000_000 + UInt64($0), clockId: 3) })
        #expect(Set(lists.joined()) == expected)
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var sequences: [Sequence]
        struct Sequence: Decodable { var clock: UInt16; var steps: [Step] }
        struct Step: Decodable { var ms: Int; var us: String; var tid: String }
    }

    /// tid.js#generateTid, one fresh module per sequence with its clock id
    /// and `Date.now()` pinned: single calls from 1970 to the last JS date,
    /// and runs where the clock stands still or goes back.
    @Test func generatorMatchesTidJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("tid")
        var rows = Mismatches()
        var beyond64Bits = 0
        var longest = 0
        for sequence in fixture.sequences {
            let generator = TIDGenerator(clockId: sequence.clock)
            longest = max(longest, sequence.steps.count)
            for (index, step) in sequence.steps.enumerated() {
                let micros = try #require(UInt64(step.us), "\(step.us) is not a number of microseconds")
                if micros >= 1 << 54 { beyond64Bits += 1 }
                rows.check(generator.next(now: JSCoreFixture.date(ms: step.ms)), step.tid,
                           "clock \(sequence.clock), call \(index + 1), Date.now() \(step.ms)")
                rows.check(TID.encode(micros: micros, clockId: sequence.clock), step.tid,
                           "TID.encode(micros: \(micros), clockId: \(sequence.clock))")
            }
        }
        rows.report("TIDGenerator.next and TID.encode")
        // The fixture still holds what it was made to: a 65-bit number and a long run.
        #expect(beyond64Bits >= 5)
        #expect(longest >= 40)
    }
}
