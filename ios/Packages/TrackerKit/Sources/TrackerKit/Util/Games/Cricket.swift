// utils/cricket.js (04 §1.17, §2.19.1): standard darts Cricket, worked out
// from a match's turns.
//
// A Cricket match is a game entry (the tracker's `entryMode` is `cricket`)
// whose `rounds` are turns, in `index` order. A turn is one side's: the
// player's marks ride `fields`, the opponent's `oppFields`, each cell a
// target and the marks added on it that turn (`{ key: "n20", value: 2 }`).
// The targets are 20 down to 15 and the bull. Three marks close a target. A
// mark past the third scores the target's face value (the bull 25), but only
// while the other side has not closed it too. A side wins once it has closed
// all seven with at least the other's points.
//
// How a record is read, as the JS reads it: a cell's marks through
// `Math.max(0, Math.floor(Number(x) || 0))`, a round's place through
// `index ?? 0` read as a number (`"2"` is 2), and the rounds sorted by it,
// ties kept in the order they came. Within a round the player's turn is
// worked before the opponent's.
//
// Narrower than the JS, on purpose, and met in no record this app writes:
// - a cell's `key` is a string. (The JS asks `key in marks`, which reads
//   `["n20"]` as `n20`, and finds `constructor` and the other members of
//   `Object.prototype` there too; those change no figure, only what the JS
//   leaves behind in `marks`.)
// - a round whose `index` is no number (NaN once the JS has read it) sorts
//   as 0, as a round with none does. The JS comparator answers NaN there,
//   which V8's sort takes as a tie with whatever it meets, so its order then
//   follows the sort's own steps.
// - `rounds`, `fields` and `oppFields` that are not lists are empty. (The
//   JS spreads a string's characters, and throws on the rest.)

/// One side's state in a Cricket match.
public struct CricketSide: Sendable, Hashable {
    /// The marks on each of the seven targets (`Cricket.keys`), 0...3.
    public var marks: [String: Int]
    /// Points scored. A real number, as the JS holds it: a cell's marks are
    /// a record's integer, so marks past the third times a face value can
    /// pass what an `Int` holds, and a cell of `"Infinity"` scores infinity.
    /// Never NaN.
    public var points: Double
    /// How many of the seven targets are closed.
    public var closedCount: Int
    /// All seven are closed.
    public var allClosed: Bool

    public init(marks: [String: Int], points: Double, closedCount: Int, allClosed: Bool) {
        self.marks = marks
        self.points = points
        self.closedCount = closedCount
        self.allClosed = allClosed
    }
}

/// Both sides of a Cricket match, and the targets in the order they are
/// shown.
public struct CricketState: Sendable, Hashable {
    public var mine: CricketSide
    public var opp: CricketSide
    /// `Cricket.keys`.
    public var keys: [String]

    public init(mine: CricketSide, opp: CricketSide, keys: [String]) {
        self.mine = mine
        self.opp = opp
        self.keys = keys
    }
}

/// utils/cricket.js.
public enum Cricket {
    /// `CRICKET_TARGETS`: the numbers, high to low.
    public static let targets = [20, 19, 18, 17, 16, 15]
    /// `CRICKET_KEYS`: the round columns, the numbers then the bull.
    public static let keys = ["n20", "n19", "n18", "n17", "n16", "n15", "bull"]
    /// `MARKS_TO_CLOSE`.
    public static let marksToClose = 3

    /// `faceValue`: what a mark past the third scores on a target. 25 for
    /// `bull`, else the number after an `n` (`n17` is 17), read as `Number`
    /// reads text, and 0 when that is no finite number. A real number,
    /// as the JS answers it: `n2.5` is 2.5 (no target's key is).
    public static func faceValue(_ key: String) -> Double {
        if key == "bull" { return 25 }
        // String(key).replace(/^n/, ''): the first code unit, not the first
        // character (an `n` with a combining mark after it is still cut).
        let digits = key.unicodeScalars.first == "n" ? String(key.unicodeScalars.dropFirst()) : key
        let n = jsNumber(.string(digits))
        return n.isFinite ? n : 0
    }

    /// `cricketState`: both sides after every turn of the match, in order.
    public static func state(_ s: EntryValue) -> CricketState {
        var mine = Tally()
        var opp = Tally()
        for round in roundsInPlayOrder(s.raw["rounds"]?.arrayValue ?? []) {
            let turn = round.objectValue
            if let cells = turn?["fields"]?.arrayValue, !cells.isEmpty { mine.apply(cells, against: opp) }
            if let cells = turn?["oppFields"]?.arrayValue, !cells.isEmpty { opp.apply(cells, against: mine) }
        }
        return CricketState(mine: mine.side, opp: opp.side, keys: keys)
    }

    /// `cricketDecided`: has a side met the win condition (every target
    /// closed, and at least the other's points)? Asked to offer the end of
    /// the match.
    public static func decided(_ s: EntryValue) -> Bool {
        let state = state(s)
        let (mine, opp) = (state.mine, state.opp)
        return (mine.allClosed && mine.points >= opp.points) || (opp.allClosed && opp.points >= mine.points)
    }

    /// `deriveCricketResult`: the match's result for the player. A side that
    /// has met the win condition wins (both: by points, a draw when level).
    /// When neither has (a match called early), the points leader takes
    /// it, and level points are a draw. nil when nothing has been scored:
    /// no target closed and no points, so a match with only two marks on
    /// 20 has no result yet.
    public static func deriveResult(_ s: EntryValue) -> GameResult? {
        let state = state(s)
        let (mine, opp) = (state.mine, state.opp)
        let anyPlay = mine.closedCount != 0 || opp.closedCount != 0 || mine.points != 0 || opp.points != 0
        guard anyPlay else { return nil }

        let mineWins = mine.allClosed && mine.points >= opp.points
        let oppWins = opp.allClosed && opp.points >= mine.points
        if mineWins, !oppWins { return .win }
        if oppWins, !mineWins { return .loss }
        // Both have, or neither has: the points decide.
        if mine.points > opp.points { return .win }
        if opp.points > mine.points { return .loss }
        return .draw
    }

    /// `markGlyph`: a target's marks as Cricket draws them: none `""`, one
    /// `╱`, two `✕`, and three or more (closed) `⊘`.
    public static func markGlyph(_ count: Int) -> String {
        let c = max(0, count)
        if c <= 0 { return "" }
        if c == 1 { return "\u{2571}" }
        if c == 2 { return "\u{2715}" }
        return "\u{2298}"
    }

    // MARK: - The tally

    /// One side while the turns are worked: the JS `blankSide()`.
    private struct Tally {
        var marks: [String: Int] = Dictionary(uniqueKeysWithValues: Cricket.keys.map { ($0, 0) })
        var points: Double = 0

        /// `applyTurn`: one turn's cells for this side, a mark past the
        /// third scoring against `other` as it stood before the turn (a
        /// turn never changes the other side).
        mutating func apply(_ cells: [JSONValue], against other: Tally) {
            for cell in cells {
                guard let key = cell.objectValue?["key"]?.stringValue, let current = marks[key] else { continue }
                // Math.max(0, Math.floor(Number(fv.value) || 0))
                let thrown = max(0, jsNumberOrZero(cell.objectValue?["value"]).rounded(.down))
                if thrown == 0 { continue }
                let toClose = max(0, min(thrown, Double(Cricket.marksToClose - current)))
                marks[key] = current + Int(toClose)
                let overflow = thrown - toClose
                if overflow > 0, (other.marks[key] ?? 0) < Cricket.marksToClose {
                    points += overflow * Cricket.faceValue(key)
                }
            }
        }

        /// The JS `decorate`: the side with its closed count.
        var side: CricketSide {
            let closed = Cricket.keys.count { (marks[$0] ?? 0) >= Cricket.marksToClose }
            return CricketSide(marks: marks, points: points, closedCount: closed, allClosed: closed == Cricket.keys.count)
        }
    }
}

// MARK: - The order of a match's rounds

/// A match's rounds in play order: `[...rounds].sort((a, b) => (a?.index ??
/// 0) - (b?.index ?? 0))`, as `cricket.js` and `gameScorecard.js` sort them.
/// Rounds with one place keep the order they came in. A place is the
/// round's `index` read as a number (`"2"` is 2, `true` is 1); a round with
/// none, with `null`, that is no object, or whose index is no number is at
/// 0 (the file's header says why the last differs from the JS).
func roundsInPlayOrder(_ rounds: [JSONValue]) -> [JSONValue] {
    let places = rounds.map { round -> Double in
        guard let index = round.objectValue?["index"], !index.isNull else { return 0 }
        let place = jsNumber(index)
        return place.isNaN ? 0 : place
    }
    return Array(rounds.indices).stableSorted { places[$0] < places[$1] }.map { rounds[$0] }
}
