// The darts Cricket engine (docs/ios/port/04-utils-core.md §2.19.1, §3.9;
// vectors §5.18), ported from `src/utils/cricket.js`.
//
// A Cricket match is a game entry on a tracker whose `entryMode` is
// `cricket`, and its `rounds[]` are turns in index order. A turn belongs to
// one side: yours rides `round.fields` (`[{ key: "n20", value: 2 }, …]`, the
// marks that turn added), the opponent's `round.oppFields`.
//
// - The targets are 20 down to 15 and the bull. Three marks close one.
// - A mark past the third scores the target's face value (the bull 25), but
//   only while the other side hasn't closed it too.
// - A side wins once it has closed every target with at least the other's
//   points.
//
// Rounds are read from the raw record, as the JS reads them.

import Foundation

/// One side of a Cricket match.
public struct CricketSide: Sendable, Hashable {
    /// Marks by target key, 0 to 3.
    public var marks: [String: Int]
    public var points: Int
    /// How many targets have three marks.
    public var closedCount: Int
    public var allClosed: Bool

    public init(marks: [String: Int], points: Int, closedCount: Int, allClosed: Bool) {
        self.marks = marks
        self.points = points
        self.closedCount = closedCount
        self.allClosed = allClosed
    }
}

/// `cricketState(session)`: both sides after every turn.
public struct CricketState: Sendable, Hashable {
    public var mine: CricketSide
    public var opp: CricketSide
    /// The targets in the order they are drawn: `Cricket.keys`.
    public var keys: [String]

    public init(mine: CricketSide, opp: CricketSide, keys: [String]) {
        self.mine = mine
        self.opp = opp
        self.keys = keys
    }
}

public enum Cricket {
    /// The numbers in play, high to low.
    public static let targets = [20, 19, 18, 17, 16, 15]
    /// The targets' column keys, the bull last. They are stored: a cricket
    /// tracker's `roundFields` have these keys.
    public static let keys = ["n20", "n19", "n18", "n17", "n16", "n15", "bull"]
    public static let marksToClose = 3

    /// `faceValue(key)`: what one mark past the third scores (`n20` is 20,
    /// `bull` 25), 0 for a key that isn't a target.
    public static func faceValue(_ key: String) -> Int {
        if JSText.utf8Equal(key, "bull") { return 25 }
        let digits = key.utf8.first == UInt8(ascii: "n") ? String(key.dropFirst()) : key
        return Int(exactly: jsNumber(string: digits)) ?? 0
    }

    /// `cricketState(session)`: the match's rounds folded, in play order,
    /// into both sides. In a round with both sides' marks yours land first.
    public static func state(_ s: EntryValue) -> CricketState {
        var mine = blankSide()
        var opp = blankSide()
        for round in inPlayOrder(s.raw["rounds"]) {
            apply(round.objectValue?["fields"], to: &mine, against: opp)
            apply(round.objectValue?["oppFields"], to: &opp, against: mine)
        }
        return CricketState(mine: decorated(mine), opp: decorated(opp), keys: keys)
    }

    /// `cricketDecided(session)`: one side has closed everything and isn't
    /// behind, so the match can end.
    public static func decided(_ s: EntryValue) -> Bool {
        let state = state(s)
        return hasWon(state.mine, against: state.opp) || hasWon(state.opp, against: state.mine)
    }

    /// `deriveCricketResult(session)`: how the match ends for you. A match
    /// called before either side has won goes to whoever leads on points.
    /// nil until a target is closed or a point scored.
    public static func deriveResult(_ s: EntryValue) -> GameResult? {
        let state = state(s)
        let mine = state.mine, opp = state.opp
        guard mine.closedCount > 0 || opp.closedCount > 0 || mine.points > 0 || opp.points > 0 else { return nil }
        let mineWins = hasWon(mine, against: opp)
        let oppWins = hasWon(opp, against: mine)
        if mineWins != oppWins { return mineWins ? .win : .loss }
        if mine.points == opp.points { return .draw }
        return mine.points > opp.points ? .win : .loss
    }

    /// `markGlyph(count)`: a mark count as it is drawn on a scoreboard.
    public static func markGlyph(_ count: Int) -> String {
        switch count {
        case ..<1: ""
        case 1: "╱"
        case 2: "✕"
        default: "⊘"
        }
    }

    // MARK: Pieces

    /// `[...rounds].sort((a, b) => (a?.index ?? 0) - (b?.index ?? 0))`: a
    /// match's rounds as played; none where `rounds` isn't a list.
    static func inPlayOrder(_ rounds: JSONValue?) -> [JSONValue] {
        guard case .array(let list)? = rounds else { return [] }
        func index(_ round: JSONValue) -> Double {
            let i = round.objectValue?["index"]
            return Units.isNullish(i) ? 0 : jsNumber(i)
        }
        return list.map { (index($0), $0) }.stableSorted { $0.0 < $1.0 }.map(\.1)
    }

    /// `Math.max(0, Math.floor(Number(v) || 0))`, held to a trillion so the
    /// points it scores always fit an `Int`.
    static func wholeMarks(_ v: JSONValue?) -> Int {
        Int(max(0, min(1e12, Analytics.numberOr0(v).rounded(.down))))
    }

    private static func blankSide() -> CricketSide {
        CricketSide(marks: Dictionary(uniqueKeysWithValues: keys.map { ($0, 0) }), points: 0, closedCount: 0,
                    allClosed: false)
    }

    /// `applyTurn(side, other, fieldValues)`: one turn's marks for `side`.
    private static func apply(_ turn: JSONValue?, to side: inout CricketSide, against other: CricketSide) {
        guard case .array(let bag)? = turn else { return }
        for item in bag {
            guard let field = item.objectValue, case .string(let key)? = field["key"], let held = side.marks[key]
            else { continue }
            let marks = wholeMarks(field["value"])
            let closing = min(marks, marksToClose - held)
            side.marks[key] = held + closing
            if marks > closing, other.marks[key, default: 0] < marksToClose {
                // A record holds any number of turns.
                side.points = min(1_000_000_000_000_000, side.points + (marks - closing) * faceValue(key))
            }
        }
    }

    private static func decorated(_ side: CricketSide) -> CricketSide {
        var side = side
        side.closedCount = keys.count { side.marks[$0, default: 0] >= marksToClose }
        side.allClosed = side.closedCount == keys.count
        return side
    }

    private static func hasWon(_ side: CricketSide, against other: CricketSide) -> Bool {
        side.allClosed && side.points >= other.points
    }
}
