// A game's scorecard (docs/ios/port/04-utils-core.md §2.19.3, §3.9; vectors
// §5.18), ported from `src/utils/gameScorecard.js`: what a game tracker's
// page, its foot and its settings read.
//
// - the round form: one input per round column, for you and, in a match
//   against someone, for them: typed words in, the lexicon's round out;
// - a match as it reads: its totals, its rounds as table rows;
// - cricket's grid of 20 down to 15 and the bull, with the turn in progress;
// - the record, head to head, and the opponents named before;
// - what is fixed in a game's settings once matches exist, and why;
// - the writes that put a deleted round back.
//
// The scoring is `GameAnalytics` and `Cricket`, the record's figures and the
// end button `GameModel`. Records are read from their raw JSON, as the JS
// reads them.

import Foundation

/// The round form: each side's inputs by column key, `""` or off when blank.
public struct RoundDraft: Sendable, Hashable {
    public var mine: [String: RowDraftValue]
    public var opp: [String: RowDraftValue]

    public init(mine: [String: RowDraftValue] = [:], opp: [String: RowDraftValue] = [:]) {
        self.mine = mine
        self.opp = opp
    }
}

/// The columns whose typed value isn't a number, by side.
public struct RoundErrors: Sendable, Hashable {
    public var mine: [String]
    public var opp: [String]

    public init(mine: [String] = [], opp: [String] = []) {
        self.mine = mine
        self.opp = opp
    }
}

/// One round (or cricket turn) of a match as a table row.
public struct RoundRow: Sendable, Hashable {
    /// Its stored index, which the store's edits and deletes name it by.
    public var index: Int
    /// Its place in the table, from 1.
    public var n: Int
    public var mine: String
    public var opp: String
    public var round: GameRound

    public init(index: Int, n: Int, mine: String, opp: String, round: GameRound) {
        self.index = index
        self.n = n
        self.mine = mine
        self.opp = opp
        self.round = round
    }
}

/// `matchTotals(...)`: a match's score, real numbers and words; a side with
/// nothing to add up is nil and "".
public struct MatchTotals: Sendable, Hashable {
    public var mine: Double?
    public var opp: Double?
    public var mineText: String
    public var oppText: String
    /// `112 to 98`, `112`, or "".
    public var line: String

    public init(mine: Double?, opp: Double?, mineText: String, oppText: String, line: String) {
        self.mine = mine
        self.opp = opp
        self.mineText = mineText
        self.oppText = oppText
        self.line = line
    }
}

/// `cricketGrid(...)`: a row per target, and each side's points.
public struct CricketGrid: Sendable, Hashable {
    /// One side's marks on one target.
    public struct Cell: Sendable, Hashable {
        public var marks: Int
        public var glyph: String
        public var closed: Bool
        /// `No marks`, `1 mark`, `2 marks`, `Closed`.
        public var words: String

        public init(marks: Int, glyph: String, closed: Bool, words: String) {
            self.marks = marks
            self.glyph = glyph
            self.closed = closed
            self.words = words
        }
    }

    public struct Row: Sendable, Hashable, Identifiable {
        public var key: String
        /// `20` … `15`, `Bull`.
        public var label: String
        public var mine: Cell
        public var opp: Cell
        /// This turn's marks on it so far.
        public var pending: Int
        /// The side not throwing is still open on it, so marks past the
        /// thrower's third score.
        public var scores: Bool

        public var id: String { key }

        public init(key: String, label: String, mine: Cell, opp: Cell, pending: Int, scores: Bool) {
            self.key = key
            self.label = label
            self.mine = mine
            self.opp = opp
            self.pending = pending
            self.scores = scores
        }
    }

    /// One side over the whole grid.
    public struct Side: Sendable, Hashable {
        public var points: Int
        /// How many targets it has closed.
        public var closed: Int
        public var allClosed: Bool

        public init(points: Int, closed: Int, allClosed: Bool) {
            self.points = points
            self.closed = closed
            self.allClosed = allClosed
        }
    }

    public var rows: [Row]
    public var mine: Side
    public var opp: Side

    public init(rows: [Row], mine: Side, opp: Side) {
        self.rows = rows
        self.mine = mine
        self.opp = opp
    }
}

/// A line of the record or of head to head.
public struct RecordRow: Sendable, Hashable {
    public var label: String
    public var value: String
    /// Matches against that opponent; nil on the record's own rows.
    public var games: Int?

    public init(label: String, value: String, games: Int? = nil) {
        self.label = label
        self.value = value
        self.games = games
    }
}

/// `gameLocks(...)`: what a game's settings can't change once it is played.
public struct GameLocks: Sendable, Hashable {
    public var count: Int
    public var format: Bool
    public var cricket: Bool
    /// Why, in one line; "" while nothing is fixed.
    public var words: String

    public init(count: Int, format: Bool, cricket: Bool, words: String) {
        self.count = count
        self.format = format
        self.cricket = cricket
        self.words = words
    }
}

/// One write of `restoreRoundOps`.
public enum RoundRestoreOp: Sendable, Hashable {
    /// Rewrite the round at `index` in place.
    case edit(index: Int, round: GameRound)
    /// Append a round.
    case add(round: GameRound)
}

/// `utils/gameScorecard.js`. Pure; the locale groups the figures.
public struct Scorecard: Sendable {
    public let game: GameModel
    public let locale: Locale

    public init(locale: Locale) {
        game = GameModel(locale: locale)
        self.locale = locale
    }

    // MARK: The tracker

    /// The three results a match can be given.
    public static let results: [(value: GameResult, label: String)] = [(.win, "Won"), (.loss, "Lost"), (.draw, "Drew")]

    /// `resultModes(format)`: who decides a result, as a setting. The labels
    /// fit a third of a phone's row.
    public static func resultModes(format: String) -> [(value: String, label: String)] {
        let byHand = [(value: "manual", label: "I pick it"), (value: "none", label: "No result")]
        return JSText.utf8Equal(format, "solo") ? byHand : [(value: "derived", label: "The scores")] + byHand
    }

    /// Is it played against someone?
    public static func isVersus(_ t: TrackerRef) -> Bool { GameModel.isVersus(t) }

    /// Is it a darts cricket scorecard?
    public static func isCricket(_ t: TrackerRef) -> Bool { GameModel.isCricket(t) }

    /// `roundFieldsOf(tracker)`: the columns a round asks for, those with a
    /// key.
    public static func roundFields(_ t: TrackerRef) -> [FieldDef] {
        (t.value["roundFields"]?.arrayValue ?? []).compactMap { field in
            field.objectValue.flatMap { jsTruthy($0["key"]) ? FieldDef(raw: $0) : nil }
        }
    }

    // MARK: The round form

    /// `blankRound(fields)`.
    public static func blankRound(_ f: [FieldDef]) -> RoundDraft {
        var side: [String: RowDraftValue] = [:]
        for field in f { side[keyText(field)] = hasType(field, "toggle") ? .flag(false) : .text("") }
        return RoundDraft(mine: side, opp: side)
    }

    /// `parseNumber(raw, { locale, places })`: `12`, `7.5` or `7,5` as a
    /// number, read as the viewer's `locale` writes it at the column's
    /// `places` (`TypedNumber`); nil for anything else, an exponent and a plus
    /// sign included.
    public static func parseNumber(_ raw: RowDraftValue?, locale: Locale?, places: Int? = nil) -> Double? {
        guard case .text(let typed)? = raw else { return nil }
        let s = TypedNumber.text(typed, locale: locale, places: places)
        // `/^-?\d*\.?\d+$/`
        var digits = s.utf8[...]
        if digits.first == UInt8(ascii: "-") { digits = digits.dropFirst() }
        let halves = digits.split(separator: UInt8(ascii: "."), maxSplits: 1, omittingEmptySubsequences: false)
        guard let last = halves.last, !last.isEmpty,
              halves.allSatisfy({ $0.allSatisfy { (UInt8(ascii: "0") ... UInt8(ascii: "9")).contains($0) } })
        else { return nil }
        let n = jsNumber(string: s)
        return n.isFinite ? n : nil
    }

    /// `roundFromDraft(fields, draft, { versus, locale })`: the round a form
    /// makes, numbers at each column's own scale, or nil when nothing was typed.
    /// Their side is left out solo and when it is empty.
    public static func roundFromDraft(_ f: [FieldDef], _ d: RoundDraft, versus: Bool = true, locale: Locale) -> GameRound? {
        let mine = sideValues(f, d.mine, locale)
        let opp = versus ? sideValues(f, d.opp, locale) : []
        if mine.isEmpty, opp.isEmpty { return nil }
        var round: JSONObject = ["fields": .array(mine)]
        if !opp.isEmpty { round["oppFields"] = .array(opp) }
        return GameRound(raw: round)
    }

    /// `roundErrors(fields, draft, { versus, locale })`: the columns typed with
    /// something that isn't a number.
    public static func roundErrors(_ f: [FieldDef], _ d: RoundDraft, versus: Bool = true, locale: Locale) -> RoundErrors {
        func wrong(_ values: [String: RowDraftValue]) -> [String] {
            f.filter { field in
                let raw = values[keyText(field)]
                return ["number", "rating", "duration"].contains(field.raw["type"]?.stringValue) && !isBlank(raw)
                    && parseNumber(raw, locale: locale, places: scale(field)) == nil
            }.map(keyText)
        }
        return RoundErrors(mine: wrong(d.mine), opp: versus ? wrong(d.opp) : [])
    }

    /// `roundToDraft(fields, round)`: a stored round back in the form.
    public static func roundToDraft(_ f: [FieldDef], _ r: GameRound?) -> RoundDraft {
        RoundDraft(mine: sideDraft(f, r?.raw["fields"]), opp: sideDraft(f, r?.raw["oppFields"]))
    }

    private static func sideValues(_ fields: [FieldDef], _ values: [String: RowDraftValue], _ locale: Locale) -> [JSONValue] {
        fields.compactMap { field in
            let raw = values[keyText(field)]
            var out: JSONObject = [:]
            out["key"] = field.raw["key"]
            if hasType(field, "toggle") {
                guard raw == .flag(true) else { return nil }
                out["value"] = 1
            } else if isBlank(raw) {
                return nil
            } else if hasType(field, "text") {
                out["text"] = .string(JSText.utf16Prefix(JSText.trim(typedText(raw)), 300))
            } else if hasType(field, "choice") {
                out["choice"] = .string(typedText(raw))
            } else {
                let scale = scale(field)
                guard let n = parseNumber(raw, locale: locale, places: scale) else { return nil }
                out["value"] = toStored(n, scale: scale).map(JSONValue.int) ?? .double(jsRound(n * Scale.pow10[scale]))
            }
            return .object(out)
        }
    }

    private static func sideDraft(_ fields: [FieldDef], _ bag: JSONValue?) -> [String: RowDraftValue] {
        var out: [String: RowDraftValue] = [:]
        for field in fields {
            let cell = cell(field, in: bag)
            let key = keyText(field)
            if hasType(field, "toggle") {
                out[key] = .flag(cell.map { jsNumber($0["value"]) >= 1 } ?? false)
            } else if hasType(field, "text") {
                out[key] = .text(Analytics.truthyString(cell?["text"]) ?? "")
            } else if hasType(field, "choice") {
                out[key] = .text(Analytics.truthyString(cell?["choice"]) ?? "")
            } else {
                out[key] = .text(real(field, cell?["value"]).map(jsNumberString) ?? "")
            }
        }
        return out
    }

    // MARK: A match as it reads

    /// `sideWords(fields, bag)`: one side of a round in words: `24`, `24 pts`
    /// (one column), `Hole 3 · Strokes 4.5 · In the water`, or "".
    public func sideWords(_ f: [FieldDef], _ bag: [FieldValue]?) -> String {
        sideWords(f, bag: bag.map { .array($0.map { .object($0.raw) }) })
    }

    private func sideWords(_ fields: [FieldDef], bag: JSONValue?) -> String {
        var parts: [String] = []
        for field in fields {
            guard let cell = Self.cell(field, in: bag) else { continue }
            let toggle = Self.hasType(field, "toggle")
            let words: String
            if Self.hasType(field, "text") {
                words = Self.text(cell["text"])
            } else if Self.hasType(field, "choice") {
                words = Self.text(cell["choice"])
            } else if toggle {
                words = jsNumber(cell["value"]) >= 1 ? Self.text(field.raw["label"]) : ""
            } else {
                // `Number(fv.value) || 0`: a cell with no value reads 0.
                words = figure(Self.real(field, cell["value"]) ?? 0)
            }
            if words.isEmpty { continue }
            let unit = fields.count == 1 ? Analytics.truthyString(field.raw["unit"]) : nil
            if fields.count == 1 || toggle {
                parts.append(words + (unit.map { " \($0)" } ?? ""))
            } else {
                parts.append("\(jsString(field.raw["label"])) \(words)")
            }
        }
        return parts.joined(separator: " · ")
    }

    /// `roundRows(tracker, session)`: the match's rounds in play order; a
    /// cricket turn reads its marks.
    public func roundRows(_ t: TrackerRef, _ s: EntryValue?) -> [RoundRow] {
        let fields = Self.roundFields(t)
        let cricket = Self.isCricket(t)
        func words(_ bag: JSONValue?) -> String {
            cricket ? Self.turnWords(bag) : sideWords(fields, bag: bag)
        }
        return Cricket.inPlayOrder(s?.raw["rounds"]).enumerated().map { i, round in
            let raw = round.objectValue ?? [:]
            let index = Units.isNullish(raw["index"]) ? nil : Int(exactly: jsNumber(raw["index"]))
            return RoundRow(index: index ?? i, n: i + 1, mine: words(raw["fields"]), opp: words(raw["oppFields"]),
                            round: GameRound(raw: raw))
        }
    }

    /// `matchTotals(tracker, session)`: cricket's points, else the totals by
    /// the tracker's scoring (theirs only against someone).
    public func matchTotals(_ t: TrackerRef, _ s: EntryValue?) -> MatchTotals {
        let match = s ?? EntryValue(raw: [:])
        let versus = Self.isVersus(t)
        let scoring = GameModel.scoring(t)
        var mine: Double?, opp: Double?
        if Self.isCricket(t) {
            let state = Cricket.state(match)
            (mine, opp) = (Double(state.mine.points), Double(state.opp.points))
        } else if GameModel.hasKey(scoring) || GameModel.counts(scoring) {
            let scale = GameModel.scoreScale(t)
            mine = GameAnalytics.sessionTotal(match, scoring: scoring, side: .mine, scale: scale)
            opp = versus ? GameAnalytics.sessionTotal(match, scoring: scoring, side: .opp, scale: scale) : nil
        }
        let mineText = mine.map(figure) ?? ""
        let oppText = opp.map(figure) ?? ""
        let line = !mineText.isEmpty && versus && !oppText.isEmpty ? "\(mineText) to \(oppText)" : mineText
        return MatchTotals(mine: mine, opp: opp, mineText: mineText, oppText: oppText, line: line)
    }

    /// `totalUnit(tracker)`: what a total is counted in: `points`, `rounds`,
    /// or the scored column's unit or name.
    public static func totalUnit(_ t: TrackerRef) -> String {
        if isCricket(t) { return "points" }
        if GameModel.counts(GameModel.scoring(t)) { return "rounds" }
        return GameModel.scoredFieldWord(t) ?? "points"
    }

    /// `matchHead(tracker, session)`: `vs Sam`, `Against someone` or `Solo`.
    public static func matchHead(_ t: TrackerRef, _ s: EntryValue?) -> String {
        let opponent = opponent(s?.raw)
        if !opponent.isEmpty { return "vs \(opponent)" }
        return isVersus(t) ? "Against someone" : "Solo"
    }

    /// `oppName(session)`: the other side's column head.
    public static func oppName(_ s: EntryValue?) -> String {
        let opponent = opponent(s?.raw)
        return opponent.isEmpty ? "Them" : opponent
    }

    // MARK: Cricket

    /// `cricketTurnWords(bag)`: a turn's marks: `20 ×2 · Bull ×1`, "" for an
    /// empty turn.
    public static func cricketTurnWords(_ bag: [FieldValue]?) -> String {
        turnWords(bag.map { .array($0.map { .object($0.raw) }) })
    }

    private static func turnWords(_ bag: JSONValue?) -> String {
        (Analytics.rowFields(bag) ?? []).compactMap { item in
            guard let cell = item.objectValue, case .string(let key)? = cell["key"], Cricket.keys.contains(key)
            else { return nil }
            let marks = jsNumber(cell["value"])
            return marks > 0 ? "\(targetLabel(key)) ×\(jsNumberString(marks.rounded(.down)))" : nil
        }.joined(separator: " · ")
    }

    /// `marksWords(n)`.
    public static func marksWords(_ n: Int) -> String {
        switch n {
        case ..<1: "No marks"
        case 1: "1 mark"
        case ..<Cricket.marksToClose: "\(n) marks"
        default: "Closed"
        }
    }

    /// `cricketGrid(session, pending, thrower)`: `pending` is the turn in
    /// progress, marks by target key, for `thrower`.
    public static func cricketGrid(_ s: EntryValue?, pending: [String: Int],
                                   thrower: MatchSide = .mine) -> CricketGrid {
        let state = Cricket.state(s ?? EntryValue(raw: [:]))
        func cell(_ side: CricketSide, _ key: String) -> CricketGrid.Cell {
            let marks = side.marks[key, default: 0]
            return CricketGrid.Cell(marks: marks, glyph: Cricket.markGlyph(marks),
                                    closed: marks >= Cricket.marksToClose, words: marksWords(marks))
        }
        func side(_ side: CricketSide) -> CricketGrid.Side {
            CricketGrid.Side(points: side.points, closed: side.closedCount, allClosed: side.allClosed)
        }
        let other = thrower == .mine ? state.opp : state.mine
        return CricketGrid(rows: Cricket.keys.map { key in
            CricketGrid.Row(key: key, label: targetLabel(key), mine: cell(state.mine, key), opp: cell(state.opp, key),
                            pending: max(0, pending[key, default: 0]),
                            scores: other.marks[key, default: 0] < Cricket.marksToClose)
        }, mine: side(state.mine), opp: side(state.opp))
    }

    /// `pendingWords(pending)`: the turn in progress, for the button that
    /// scores it: `20 ×2 and Bull ×1`.
    public static func pendingWords(_ pending: [String: Int]) -> String {
        let parts = Cricket.keys.compactMap { key in
            pending[key].flatMap { $0 > 0 ? "\(targetLabel(key)) ×\($0)" : nil }
        }
        guard parts.count > 1, let last = parts.last else { return parts.first ?? "" }
        return "\(parts.dropLast().joined(separator: ", ")) and \(last)"
    }

    private static func targetLabel(_ key: String) -> String {
        key == "bull" ? "Bull" : String(Cricket.faceValue(key))
    }

    // MARK: The record

    /// `recordRows(tracker, entries)`: the Record section, over the finished
    /// matches (one in play isn't played yet); empty when there are none.
    public func recordRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow] {
        let finished = Self.finished(e)
        if finished.isEmpty { return [] }
        let r = game.matchRecord(t, finished)
        var rows = [RecordRow(label: "Played", value: String(finished.count))]
        if r.wins + r.losses + r.draws > 0 {
            rows.append(RecordRow(label: r.draws > 0 ? "Won, lost, drew" : "Won, lost",
                                  value: GameModel.recordLine(r.wins, r.losses, r.draws)))
            if let pct = r.winPct { rows.append(RecordRow(label: "Won", value: "\(pct)%")) }
        }
        if !r.bestText.isEmpty {
            let low = Units.isString(GameModel.scoring(t)?.raw["direction"], "low")
            rows.append(RecordRow(label: low ? "Best (lowest)" : "Best", value: r.bestText))
        }
        return rows
    }

    /// `headToHeadRows(tracker, entries)`: `vs Ada`, `1–1`, the most played
    /// first.
    public func headToHeadRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow] {
        game.matchRecord(t, Self.finished(e)).headToHead.map {
            RecordRow(label: "vs \($0.opponent)", value: GameModel.recordLine($0.wins, $0.losses, $0.draws),
                      games: $0.games)
        }
    }

    /// `recentOpponents(entries, limit)`: the opponents named before, the
    /// latest match's first, each once whatever its case.
    public static func recentOpponents(_ e: [EntryRef], limit: Int = 4) -> [String] {
        func when(_ entry: EntryRef) -> String {
            Analytics.truthyString(entry.value["startedAt"]) ?? Analytics.truthyString(entry.value["createdAt"]) ?? ""
        }
        var out: [String] = []
        for (_, entry) in e.map({ (when($0), $0) }).stableSorted(by: { jsLocaleCompare($1.0, $0.0) < 0 }) {
            let name = opponent(entry.value)
            let folded = GoalText.jsLowerCase(name)
            if !name.isEmpty, !out.contains(where: { JSText.utf8Equal(GoalText.jsLowerCase($0), folded) }) {
                out.append(name)
            }
            if out.count >= limit { break }
        }
        return out
    }

    // MARK: Settings

    /// `gameLocks(tracker, count)`: with `count` matches logged, the format
    /// and a cricket scorecard are fixed, as those matches were played that
    /// way.
    public static func gameLocks(_ t: TrackerRef, count: Int) -> GameLocks {
        let n = max(0, count)
        return GameLocks(
            count: n, format: n > 0, cricket: n > 0 && isCricket(t),
            words: n > 0 ? "Fixed once you play: \(n) \(n == 1 ? "match is" : "matches are") scored this way." : "")
    }

    /// `scoreFieldOptions(rows)`: the columns a score can add up, by the key
    /// each will be stored under.
    public static func scoreFieldOptions(_ rows: [FieldDraftRow]) -> [(value: String, label: String)] {
        // The unit system changes no key and no label.
        DatasetSchema.serializeFields(rows, system: .metric)
            .filter { ["number", "rating", "duration"].contains($0.raw["type"]?.stringValue) }
            .map { (keyText($0), $0.label ?? "") }
    }

    /// `draftResultMode(config)`: the mode a draft shows: its own where its
    /// format has it, else the format's default.
    public static func draftResultMode(format: String?, resultMode: String?) -> String {
        let solo = format.map { JSText.utf8Equal($0, "solo") } == true
        let modes = resultModes(format: solo ? "solo" : "versus").map(\.value)
        let mode = resultMode.flatMap { $0.isEmpty ? nil : $0 } ?? (solo ? "none" : "derived")
        return modes.first { JSText.utf8Equal($0, mode) } ?? modes[0]
    }

    // MARK: Undoing a deleted round

    /// `restoreRoundOps(current, removed, index)`: the writes that put a
    /// deleted round back at `index` in a match whose rounds are now
    /// `current`. The store edits a round in place and adds at the end, so
    /// the rounds from `index` on are rewritten and the last one added;
    /// rounds logged since stay after it. Empty with nothing to restore.
    public static func restoreRoundOps(current: [GameRound], removed: GameRound?,
                                       index: Int?) -> [RoundRestoreOp] {
        guard let removed else { return [] }
        let now = Cricket.inPlayOrder(.array(current.map { .object($0.raw) })).compactMap(\.objectValue)
        let at = max(0, min(now.count, index ?? now.count))
        let target = now[..<at] + [removed.raw] + now[at...]
        return target.enumerated().compactMap { k, round in
            let body = roundBody(round)
            guard k < now.count else { return .add(round: GameRound(raw: body)) }
            return sameBody(roundBody(now[k]), body) ? nil : .edit(index: k, round: GameRound(raw: body))
        }
    }

    /// `roundBody(round)`: a round as the store takes it: its two bags,
    /// theirs only when it holds something, and no index.
    private static func roundBody(_ round: JSONObject) -> JSONObject {
        func bag(_ key: String) -> [JSONValue] {
            (round[key]?.arrayValue ?? []).filter { !Units.isNullish($0.objectValue?["key"]) }
        }
        var out: JSONObject = ["fields": .array(bag("fields"))]
        let opp = bag("oppFields")
        if !opp.isEmpty { out["oppFields"] = .array(opp) }
        return out
    }

    /// The JS compares `JSON.stringify` text; `encode` orders the members,
    /// so two cells that differ only in that order are the same here.
    private static func sameBody(_ a: JSONObject, _ b: JSONObject) -> Bool {
        (try? TrackerJSON.encode(.object(a))) == (try? TrackerJSON.encode(.object(b)))
    }

    // MARK: Pieces

    private static func keyText(_ field: FieldDef) -> String { jsString(field.raw["key"]) }

    private static func hasType(_ field: FieldDef, _ type: String) -> Bool { Units.isString(field.raw["type"], type) }

    /// A number's and a duration's own decimals; a rating is stored whole.
    private static func scale(_ field: FieldDef) -> Int {
        hasType(field, "number") || hasType(field, "duration") ? Scale.clamp(field.raw["scale"]) : 0
    }

    /// The side's first cell for a column.
    private static func cell(_ field: FieldDef, in bag: JSONValue?) -> JSONObject? {
        (Analytics.rowFields(bag) ?? []).lazy.compactMap(\.objectValue)
            .first { Units.jsSame($0["key"], field.raw["key"]) }
    }

    /// A stored cell as a real number, nil when it has none.
    private static func real(_ field: FieldDef, _ stored: JSONValue?) -> Double? {
        Units.isNullish(stored) ? nil : fromStored(Analytics.numberOr0(stored), scale: scale(field))
    }

    /// A value in words; "" for none.
    private static func text(_ v: JSONValue?) -> String { Units.isNullish(v) ? "" : jsString(v) }

    /// `v == null || String(v).trim() === ''`.
    private static func isBlank(_ v: RowDraftValue?) -> Bool {
        switch v {
        case nil: true
        case .text(let s)?: JSText.trim(s).isEmpty
        case .flag?: false
        }
    }

    /// `String(raw)`.
    private static func typedText(_ v: RowDraftValue?) -> String {
        switch v {
        case nil: ""
        case .text(let s)?: s
        case .flag(let on)?: on ? "true" : "false"
        }
    }

    private static func opponent(_ match: JSONObject?) -> String {
        JSText.trim(Analytics.truthyString(match?["opponent"]) ?? "")
    }

    private static func finished(_ e: [EntryRef]) -> [EntryRef] {
        e.filter { GameAnalytics.isFinishedMatch(EntryValue(raw: $0.value)) }
    }

    private func figure(_ n: Double) -> String { JSFormat.formatNum(n, locale: locale) }
}
