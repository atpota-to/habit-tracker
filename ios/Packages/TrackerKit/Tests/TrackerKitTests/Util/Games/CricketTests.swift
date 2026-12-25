// The darts Cricket engine: `src/utils/cricket.js`
// (docs/ios/port/04-utils-core.md §2.19.1, §3.9, vectors §5.18;
// check-timeprojgame's cricket group). The rows marked Node were computed by
// Node 22 from the web module as it is (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CricketTests {
    static func cells(_ marks: [(String, JSONValue)]) -> JSONValue {
        .array(marks.map { ["key": .string($0.0), "value": $0.1] })
    }
    /// A turn of mine, or theirs with `opp`.
    static func turn(_ index: JSONValue, _ marks: [(String, JSONValue)], opp: [(String, JSONValue)] = []) -> JSONValue {
        ["index": index, "fields": cells(marks), "oppFields": cells(opp)]
    }
    static func match(_ rounds: JSONValue...) -> EntryValue { EntryValue(raw: ["rounds": .array(rounds)]) }
    /// Three marks on every target.
    static let everything: [(String, JSONValue)] = Cricket.keys.map { ($0, 3) }

    /// The bench's match: a fourth mark on 20 while they are open on it.
    static let bench = match(turn(0, [("n20", 3), ("n19", 1)]), turn(1, [], opp: [("n20", 2)]), turn(2, [("n20", 1)]))

    @Test func theBenchMatch() {
        let s = Cricket.state(Self.bench)
        #expect(s.keys == ["n20", "n19", "n18", "n17", "n16", "n15", "bull"])
        #expect(s.mine.marks == ["n20": 3, "n19": 1, "n18": 0, "n17": 0, "n16": 0, "n15": 0, "bull": 0])
        #expect(s.mine.points == 20 && s.mine.closedCount == 1 && !s.mine.allClosed)
        #expect(s.opp.marks["n20"] == 2 && s.opp.points == 0 && s.opp.closedCount == 0)
        #expect(Cricket.deriveResult(Self.bench) == .win)
        #expect(!Cricket.decided(Self.bench))
    }

    @Test func tooEarlyToCall() {
        #expect(Cricket.deriveResult(Self.match(Self.turn(0, [("n20", 2)]))) == nil)
        #expect(Cricket.deriveResult(EntryValue(raw: [:])) == nil)
        #expect(!Cricket.decided(EntryValue(raw: [:])))
        let blank = Cricket.state(EntryValue(raw: ["rounds": "x"]))
        #expect(blank.mine == blank.opp && blank.mine.marks.count == 7)
    }

    @Test func marksAndFaces() {
        #expect([0, 1, 2, 3, 7, -1].map(Cricket.markGlyph) == ["", "╱", "✕", "⊘", "⊘", ""])
        #expect(["n17", "bull", "x", "n20", "n", ""].map(Cricket.faceValue) == [17, 25, 0, 20, 0, 0])
        #expect(Cricket.marksToClose == 3 && Cricket.targets == [20, 19, 18, 17, 16, 15])
        #expect(Cricket.targets.map { "n\($0)" } + ["bull"] == Cricket.keys)
    }

    /// Node: all seven closed with the points to match wins; both closed and
    /// level is a draw; closing everything while behind wins nothing.
    @Test func ending() {
        let mine = Self.match(Self.turn(0, Self.everything))
        #expect(Cricket.decided(mine) && Cricket.deriveResult(mine) == .win)
        let theirs = Self.match(Self.turn(0, [], opp: Self.everything))
        #expect(Cricket.decided(theirs) && Cricket.deriveResult(theirs) == .loss)
        let both = Self.match(Self.turn(0, Self.everything), Self.turn(1, [], opp: Self.everything))
        #expect(Cricket.decided(both) && Cricket.deriveResult(both) == .draw)
        let behind = Self.match(Self.turn(0, [], opp: [("n20", 5)]), Self.turn(1, Self.everything))
        #expect(Cricket.state(behind).opp.points == 40 && Cricket.state(behind).mine.allClosed)
        #expect(!Cricket.decided(behind) && Cricket.deriveResult(behind) == .loss)
    }

    /// Node: turns count in index order, and within a round yours first.
    @Test func turnOrder() {
        // The fourth mark comes after they closed 20 too, so it scores nothing.
        let shuffled = Self.match(Self.turn(2, [("n20", 1)]), Self.turn(0, [("n20", 3)]), Self.turn(1, [], opp: [("n20", 3)]))
        #expect(Cricket.state(shuffled).mine.points == 0)
        let one = Cricket.state(Self.match(Self.turn(0, [("n20", 4)], opp: [("n20", 4)])))
        #expect(one.mine.points == 20 && one.opp.points == 0)
        #expect(Cricket.state(Self.match(Self.turn(0, [("bull", 5)]))).mine.points == 50)
    }

    /// Node: a mark that is text is read, part marks round down, and a
    /// target that isn't one, a loss of marks or a cell of nothing is skipped.
    @Test func oddCells() {
        let bag: JSONValue = [["key": "n20", "value": "2"], ["key": "n14", "value": 3], ["key": "n19", "value": -2],
                              ["key": "n18", "value": 2.9], .null, ["value": 3], "n17"]
        let mine = Cricket.state(Self.match(["fields": bag], .null)).mine
        #expect(mine.marks == ["n20": 2, "n19": 0, "n18": 2, "n17": 0, "n16": 0, "n15": 0, "bull": 0])
        // A figure past any match never overflows.
        let huge = Cricket.state(Self.match(Self.turn(0, [("n20", 1e300)]), Self.turn(1, [("n20", 9_007_199_254_740_991)])))
        #expect(huge.mine.marks["n20"] == 3 && huge.mine.points > 0)
    }

    /// Nor does a record with more turns than anyone plays.
    @Test func endlessTurns() {
        let turn: JSONValue = ["key": "n20", "value": 1e12]
        let match = Self.match(["index": 0, "fields": .array(Array(repeating: turn, count: 480_000))])
        #expect(Cricket.state(match).mine.points == 1_000_000_000_000_000)
    }
}
