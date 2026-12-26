// TIDs (docs/ios/port/01-model.md §3.3, §4.12, vectors §6.3; `src/utils/tid.js`
// at ddecb23 with `tidFrom`). The rows marked Node were computed by Node 22
// over tid.js (`TZ=Europe/London`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TIDTests {
    /// 2026-10-20T12:00:00.000Z.
    static let noon = Date(timeIntervalSince1970: 1_792_497_600)

    static func isTid(_ s: String) -> Bool {
        s.utf8.count == 13 && s.utf8.allSatisfy { (0x32 ... 0x37).contains($0) || (0x61 ... 0x7a).contains($0) }
    }

    // MARK: encode

    @Test func encode() {
        let rows: [(UInt64, UInt16, String)] = [
            (0, 0, "2222222222222"), (1, 0, "2222222222322"), (0, 1, "2222222222223"), (0, 1023, "22222222222zz"),
            (1_700_000_000_000_000, 0, "3ke6kg3wk2222"), (1_760_000_000_000_000, 512, "3m2qrrgw222k2"),
            (1_792_497_600_000_000, 7, "3mycljfew222b"), (1_792_497_600_000_001, 7, "3mycljfew232b"),
        ]
        for (micros, clock, want) in rows {
            #expect(TID.encode(micros: micros, clockId: clock) == want, "\(micros), \(clock)")
        }
    }

    // MARK: tidFrom

    static let fromRows: [(Int, Int, String?)] = [
        (0, 0, "2222222222222"), (1, 0, "2222222222322"), (0, 1, "2222222222223"), (0, 1023, "22222222222zz"),
        (0, 1024, "2222222222222"), (0, 1025, "2222222222223"), (0, -1, "22222222222zz"), (0, -1024, "2222222222222"),
        (0, -1025, "22222222222zz"), (0, 4_294_967_301, "2222222222227"),
        (1_700_000_000_000_000, 0, "3ke6kg3wk2222"), (1_760_000_000_000_000, 512, "3m2qrrgw222k2"),
        (1_792_497_600_000_000, 7, "3mycljfew222b"), (1_792_497_600_000_001, 7, "3mycljfew232b"),
        (1_797_233_400_000_000, 0, "3n4mg3a7fk222"), (1_797_233_400_000_000, 777, "3n4mg3a7fk2sd"),
        (1_000_000_000_000_000, 3, "2whjumgh22225"),
        (9_007_199_254_740_991, 1023, "bzzzzzzzzzzzz"), (9_007_199_254_740_991, 0, "bzzzzzzzzzz22"),
        (9_007_199_254_740_992, 0, nil), (-1, 0, nil),
        // Node
        (1, 7, "222222222232b"), (2, 7, "222222222242b"), (0, 2_147_483_648, "2222222222222"),
        (0, -2_147_483_648, "2222222222222"), (0, 4_294_968_319, "22222222222zz"), (Int.min, 0, nil), (Int.max, 0, nil),
    ]

    @Test func from() {
        for (micros, clock, want) in Self.fromRows {
            #expect(TID.from(micros: micros, clockId: clock) == want, "\(micros), \(clock)")
            #expect(tidFrom(micros: micros, clockId: clock) == want, "\(micros), \(clock)")
        }
        #expect(TID.from(micros: 1_792_497_600_000_000) == "3mycljfew2222")
    }

    /// 26 §6.2: when a picked workout started, read off its key.
    @Test func itsTime() {
        for (micros, clock, tid) in Self.fromRows {
            guard let tid else { continue }
            #expect(TID.micros(of: tid) == micros, "\(tid)")
            #expect(TID.parts(of: tid)?.clockId == clock & 0x3ff, "\(tid)")
        }
        #expect(TID.micros(of: "kzzzzzzzzzzzz") == nil, "its top bit is set")
        for bad in ["", "self", "3mycljfew222", "3mycljfew222bb", "3mycljfew2220", "3MYCLJFEW222B"] { #expect(TID.micros(of: bad) == nil, "\(bad)") }
    }

    @Test func fromMatchesEncode() {
        for (micros, clock, want) in Self.fromRows where want != nil {
            #expect(TID.from(micros: micros, clockId: clock)
                == TID.encode(micros: UInt64(micros), clockId: UInt16(clock & 0x3ff)))
            #expect(TID.from(micros: Double(micros), clockId: Double(clock)) == want, "\(micros), \(clock) as doubles")
            let first = want!.utf8.first!
            #expect((0x32 ... 0x37).contains(first) || first == UInt8(ascii: "a") || first == UInt8(ascii: "b"))
        }
    }

    @Test func fromDouble() {
        #expect(TID.from(micros: -0.0) == "2222222222222")
        for bad in [1.5, .nan, .infinity, -.infinity, -1, 9_007_199_254_740_992] {
            #expect(TID.from(micros: bad) == nil, "\(bad)")
        }
        let clocks: [(Double, String)] = [
            (1.7, "2222222222223"), (2.9, "2222222222224"), (-1.5, "22222222222zz"), (-0.5, "2222222222222"),
            (1e20, "2222222222222"), (.infinity, "2222222222222"), (-.infinity, "2222222222222"), (.nan, "2222222222222"),
            // Node
            (2_147_483_648, "2222222222222"), (-2_147_483_648, "2222222222222"), (4_294_968_319, "22222222222zz"),
            (1e300, "2222222222222"), (-1e300, "2222222222222"),
            // 2^53 + 5 as JS reads it (the literal is 2^53 + 4 as a double in both).
            (9_007_199_254_740_996, "2222222222226"),
        ]
        for (clock, want) in clocks {
            #expect(TID.from(micros: 0, clockId: clock) == want, "clock \(clock)")
        }
    }

    @Test func ordering() {
        let a = TID.from(micros: 1_792_497_600_000_000, clockId: 1023)
        let b = TID.from(micros: 1_792_497_600_000_001, clockId: 0)
        #expect(a == "3mycljfew22zz")
        #expect(b == "3mycljfew2322")
        #expect(a! < b!)
    }

    /// 09 `route.importRkey`'s three rows: `tidFrom(startedAtMs * 1000, hash32(sourceId) & 0x3ff)`.
    @Test func importRkeys() {
        let micros = 1_792_479_600_000_000                     // 2026-10-20T07:00:00Z
        #expect(TID.from(micros: micros, clockId: 0) == "3myc2qxaj2222")
        #expect(TID.from(micros: micros, clockId: 122_858_431 & 0x3ff) == "3myc2qxaj22xz")
        #expect(TID.from(micros: micros, clockId: 3_087_981_409 & 0x3ff) == "3myc2qxaj22v3")
        #expect(TID.from(micros: micros, clockId: 4_245_442_695 & 0x3ff) == "3myc2qxaj226b")
        let hashes: [Int] = [122_858_431, 3_087_981_409, 4_245_442_695]
        let clocks = hashes.map { $0 & 0x3ff }
        #expect(clocks == [959, 865, 135])
    }

    // MARK: the generator

    @Test func generatorIsMonotonic() {
        let gen = TIDGenerator(clockId: 7)
        #expect(gen.next(now: Self.noon) == "3mycljfew222b")
        #expect(gen.next(now: Self.noon) == "3mycljfew232b")
        #expect(gen.next(now: Self.noon.addingTimeInterval(-1)) == "3mycljfew242b")
        // Node: the clock moving on again
        #expect(gen.next(now: Date(timeIntervalSince1970: 1_792_497_600.001)) == "3mycljfewzc2b")
        #expect(gen.next(now: Date(timeIntervalSince1970: 1_792_497_600.002)) == "3mycljfexyk2b")
    }

    @Test func generatorMatchesFrom() {
        for ms in [0, 1, 1_700_000_000_000, 1_792_497_600_000, 1_797_233_400_123] {
            let gen = TIDGenerator(clockId: 7)
            let now = Date(timeIntervalSince1970: Double(ms) / 1000)
            let want = ms == 0 ? TID.from(micros: 1, clockId: 7) : TID.from(micros: ms * 1000, clockId: 7)
            #expect(gen.next(now: now) == want, "\(ms)")
        }
    }

    /// Node: a clock before 1970 starts from `_lastMicros = 0`, so 1, 2, ….
    @Test func generatorBefore1970() {
        let gen = TIDGenerator(clockId: 7)
        #expect(gen.next(now: Date(timeIntervalSince1970: -5)) == "222222222232b")
        #expect(gen.next(now: Date(timeIntervalSince1970: -5)) == "222222222242b")
    }

    @Test func generatorClockId() {
        #expect(TIDGenerator(clockId: 7).clockId == 7)
        #expect(TIDGenerator(clockId: 2000).clockId == 976)
        #expect((0 ..< 1024).contains(TIDGenerator().clockId))
        #expect((0 ..< 1024).contains(TIDGenerator.shared.clockId))
    }

    @Test func generateTidIncreases() {
        var last = generateTid()
        #expect(Self.isTid(last))
        for _ in 0 ..< 1000 {
            let next = generateTid()
            #expect(Self.isTid(next))
            #expect(last < next)
            last = next
        }
        #expect(Self.isTid(generateRkey()))
        #expect(last < generateRkey())
    }

    @Test func generatorAcrossTasks() async {
        let gen = TIDGenerator(clockId: 1)
        let all = await withTaskGroup(of: [String].self) { group in
            for _ in 0 ..< 8 {
                group.addTask { (0 ..< 200).map { _ in gen.next(now: Self.noon) } }
            }
            var all: [String] = []
            for await chunk in group { all += chunk }
            return all
        }
        #expect(Set(all).count == 1600)
    }
}
