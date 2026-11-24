// hooks/useCricketTurn.js (12 §8.4, §13): the turn in progress on a darts
// Cricket scorecard, as a value. Who is throwing, and the marks pressed this
// turn by target; scoring the turn hands the store the marks as a round's
// cells, then the turn clears and the darts change hands. And the words
// `Scorecard.jsx#CricketBoard` prints around it, so the view composes none.
//
// The app's `CricketTurnViewModel` holds one, calls `follow` whenever the
// match it shows changes, passes the match's `busy` to `bump` and `write`,
// and calls `scored()` when the write did not answer `{ ok: false }`.
//
// The marks keep the order `Object.entries` gives the JS's `pending` object,
// because that order is the order of the round's cells, which a round's
// words read (`20 ×1 · Bull ×1`): keys that are array indices ("20") first,
// by number, then the rest in the order they were first pressed. A target's
// key is told apart by code unit. Narrower than the JS, on purpose, and met
// by no target the grid offers: a key that is a member of `Object.prototype`
// (`constructor`, `__proto__`) starts at 0 here, where the JS reads the
// member and adds 1 to it.

/// The marks pressed on one target this turn.
public struct CricketMark: Sendable, Hashable {
    /// The target's key (`n20`, `bull`).
    public var key: String
    public var marks: Int

    public init(key: String, marks: Int) {
        self.key = key
        self.marks = marks
    }

    /// The cell a round holds for it: `{ key, value }`.
    public var cell: FieldValue {
        FieldValue(raw: ["key": .string(key), "value": .int(marks)])
    }
}

/// A turn to score: who threw, and the marks as the round the store adds
/// (`addGameRound(t, session, round)`).
public struct CricketTurnWrite: Sendable, Hashable {
    public var thrower: MatchSide
    /// `fieldValues`: `[{ key, value }]`, in the turn's order.
    public var fieldValues: [FieldValue]

    public init(thrower: MatchSide, fieldValues: [FieldValue]) {
        self.thrower = thrower
        self.fieldValues = fieldValues
    }

    /// `{ fields }` for your turn, `{ fields: [], oppFields }` for theirs.
    public var round: GameRound {
        let cells = JSONValue.array(fieldValues.map { .object($0.raw) })
        return GameRound(raw: thrower == .mine ? ["fields": cells] : ["fields": .array([]), "oppFields": cells])
    }
}

public struct CricketTurn: Sendable, Hashable {
    /// Who is throwing (`thrower`): you to begin with.
    public private(set) var thrower: MatchSide = .mine
    /// The marks pressed this turn, in `Object.entries` order.
    public private(set) var marks: [CricketMark] = []
    /// The match the turn is on: its record key, nil for none (or an empty
    /// one, as the JS's `session?.rkey || null`).
    public private(set) var rkey: String?

    /// A fresh turn on `session`.
    public init(session: EntryRef? = nil) {
        rkey = Self.key(of: session)
    }

    // MARK: - The turn

    /// `pending`: the marks this turn by target, as `Scorecard.cricketGrid`
    /// and `pendingWords` read them. Two keys a Swift `String` holds equal
    /// (two spellings of `é`) are summed here; `marks` keeps them apart.
    public var pending: [String: Int] {
        Dictionary(marks.map { ($0.key, $0.marks) }, uniquingKeysWith: +)
    }

    /// `pendingCount`: how many marks this turn.
    public var pendingCount: Int {
        marks.reduce(0) { $0 + $1.marks }
    }

    /// The effect on `[rkey]`: a turn on another match starts afresh, with
    /// you throwing. The same match keeps the turn.
    public mutating func follow(_ session: EntryRef?) {
        let next = Self.key(of: session)
        switch (rkey, next) {
        case (nil, nil): return
        case let (a?, b?) where JSText.utf8Equal(a, b): return
        default: break
        }
        self = CricketTurn(session: session)
    }

    /// `setThrower(side)`.
    public mutating func setThrower(_ side: MatchSide) {
        thrower = side
    }

    /// `bump(key)`: one more mark on a target this turn. Nothing while a
    /// write runs.
    public mutating func bump(_ key: String, busy: Bool = false) {
        if busy { return }
        if let at = marks.firstIndex(where: { JSText.utf8Equal($0.key, key) }) {
            marks[at].marks += 1
            return
        }
        guard let index = Self.arrayIndex(key) else {
            marks.append(CricketMark(key: key, marks: 1))
            return
        }
        // An array index goes before every other key, in number order.
        let at = marks.firstIndex { mark in Self.arrayIndex(mark.key).map { $0 > index } ?? true } ?? marks.count
        marks.insert(CricketMark(key: key, marks: 1), at: at)
    }

    /// `clear()`: drops the turn in progress (the thrower stays).
    public mutating func clear() {
        marks = []
    }

    /// `commit`'s question: the turn to score, or nil when there is nothing
    /// to (a write is running, or no mark was pressed). The caller writes
    /// it, then calls `scored()` unless the write answered `{ ok: false }`.
    public func write(busy: Bool = false) -> CricketTurnWrite? {
        guard !busy, pendingCount != 0 else { return nil }
        return CricketTurnWrite(thrower: thrower, fieldValues: marks.filter { $0.marks > 0 }.map(\.cell))
    }

    /// The turn was scored: it clears, and the darts change hands.
    public mutating func scored() {
        marks = []
        thrower = thrower == .mine ? .opp : .mine
    }

    /// `state`: `cricketState(session)`, both sides' marks and points.
    public static func state(_ session: EntryRef?) -> CricketState {
        Cricket.state(session?.entry ?? EntryValue())
    }

    // MARK: - The board's words (Scorecard.jsx#CricketBoard)

    /// The grid with this turn's marks on it: `cricketGrid(session, pending,
    /// thrower)`.
    public func grid(_ session: EntryRef?) -> CricketGrid {
        Scorecard.cricketGrid(session?.entry, pending: pending, thrower: thrower)
    }

    /// The `Who is throwing` choice: `You throw`, `{Sam} throws` (`Them
    /// throws` unnamed).
    public static func throwerOptions(_ session: EntryRef?) -> [GameOption<MatchSide>] {
        [GameOption(value: .mine, label: "You throw"), GameOption(value: .opp, label: "\(Scorecard.oppName(session?.entry)) throws")]
    }

    /// A target button's label: `20: a mark for you`, `, 2 this turn` while
    /// any are pressed, `, closed by both` once both sides have closed it.
    public func targetLabel(_ row: CricketGrid.Row, _ session: EntryRef?) -> String {
        var label = "\(row.label): a mark for \(who(session))"
        if row.pending != 0 { label += ", \(row.pending) this turn" }
        if row.mine.closed, row.opp.closed { label += ", closed by both" }
        return label
    }

    /// The status line under the grid (announced): `This turn: 20 ×2 and
    /// Bull ×1`; with nothing pressed and the match decided, `Everything is
    /// closed with the lead. End the match when you are ready.`; else
    /// `Press the numbers you hit, then score the turn.` (`Sam hit`).
    public func statusLine(_ session: EntryRef?) -> String {
        let words = Scorecard.pendingWords(pending)
        if !words.isEmpty { return "This turn: \(words)" }
        if Cricket.decided(session?.entry ?? EntryValue()) {
            return "Everything is closed with the lead. End the match when you are ready."
        }
        return "Press the numbers \(who(session)) hit, then score the turn."
    }

    /// Who throws, in a sentence: `you`, or the opponent's name.
    private func who(_ session: EntryRef?) -> String {
        thrower == .mine ? "you" : Scorecard.oppName(session?.entry)
    }

    // MARK: - Inside

    /// `session?.rkey || null`.
    private static func key(of session: EntryRef?) -> String? {
        guard let rkey = session?.rkey, !rkey.isEmpty else { return nil }
        return rkey
    }

    /// The number of a key that is a JS array index (`"0"`, `"20"`, up to
    /// 2^32 - 2, with no sign, point or leading zero), which an object
    /// lists before its other keys; nil for any other key.
    static func arrayIndex(_ key: String) -> UInt32? {
        let digits = Array(key.utf8)
        guard !digits.isEmpty, digits.count <= 10, digits.allSatisfy({ (0x30...0x39).contains($0) }) else { return nil }
        if digits.count > 1, digits[0] == 0x30 { return nil }
        let value = digits.reduce(UInt64(0)) { $0 * 10 + UInt64($1 - 0x30) }
        return value <= 4_294_967_294 ? UInt32(value) : nil
    }
}
