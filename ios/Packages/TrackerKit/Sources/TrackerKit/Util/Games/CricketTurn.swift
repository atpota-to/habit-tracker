// The turn in progress on a darts Cricket scorecard
// (docs/ios/port/12-screens-trackers.md §8.6, §13;
// `src/hooks/useCricketTurn.js`): who is throwing and the marks they have
// added so far. The committed marks and points are `Cricket.state`'s; the
// app's view model holds this and writes what `commit` returns.

import Foundation

public struct CricketTurn: Sendable, Hashable {
    /// A target's marks this turn, in the order it was first pressed.
    public struct Marks: Sendable, Hashable {
        public var key: String
        public var count: Int

        public init(key: String, count: Int) {
            self.key = key
            self.count = count
        }
    }

    /// A turn to write as a round: `thrower`'s marks.
    public struct Score: Sendable, Hashable {
        public let rkey: String?
        public let thrower: MatchSide
        public let fields: [FieldValue]

        public init(rkey: String?, thrower: MatchSide, fields: [FieldValue]) {
            self.rkey = rkey
            self.thrower = thrower
            self.fields = fields
        }

        /// The round the store adds: the thrower's side holds the marks.
        public var round: GameRound {
            var round = GameRound()
            round.fields = thrower == .mine ? fields : []
            if thrower == .opp { round.oppFields = fields }
            return round
        }
    }

    /// The match the turn belongs to.
    public private(set) var rkey: String?
    public var thrower: MatchSide = .mine
    public private(set) var marks: [Marks] = []

    public init(rkey: String? = nil) {
        self.rkey = rkey
    }

    /// Marks by target key, as `Scorecard.cricketGrid` and `pendingWords`
    /// take them.
    public var pending: [String: Int] {
        Dictionary(marks.map { ($0.key, $0.count) }) { $0 + $1 }
    }

    public var pendingCount: Int { marks.reduce(0) { $0 + $1.count } }

    /// Another match starts over: your throw, no marks.
    public mutating func show(_ rkey: String?) {
        guard rkey != self.rkey else { return }
        self = CricketTurn(rkey: rkey)
    }

    /// `bump(key)`: one more mark on a target; none while a write runs.
    public mutating func bump(_ key: String, busy: Bool) {
        guard !busy else { return }
        if let i = marks.firstIndex(where: { JSText.utf8Equal($0.key, key) }) {
            marks[i].count += 1
        } else {
            marks.append(Marks(key: key, count: 1))
        }
    }

    /// `clear()`: drop the turn in progress.
    public mutating func clear() { marks = [] }

    /// `commit`: the turn to write, nil while a write runs or with no marks.
    /// The marks stay until `settled`.
    public func commit(busy: Bool) -> Score? {
        guard !busy, pendingCount > 0 else { return nil }
        return Score(rkey: rkey, thrower: thrower, fields: marks.map { mark in
            var field = FieldValue()
            field.key = mark.key
            field.value = mark.count
            return field
        })
    }

    /// The write came back: scored, the turn clears and the darts change
    /// hands; refused, it stays as it was. A match shown since keeps its own.
    public mutating func settled(_ score: Score, ok: Bool) {
        guard ok, score.rkey == rkey else { return }
        marks = []
        thrower = thrower == .mine ? .opp : .mine
    }
}
