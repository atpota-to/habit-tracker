import Foundation

// utils/gameScorecard.js (04 §1.17, §2.19.3): what a game tracker's page,
// its foot and its settings read.
//
// - The round form: one input per round column, for the player and, in a
//   match against someone, for the other side; typed words in, the
//   lexicon's round out (`{ fields: [{ key, value | text | choice }],
//   oppFields? }`, numbers as scaled integers at the column's own scale).
// - A match as it reads: its totals, and its rounds as table rows.
// - Cricket: the grid of 20 down to 15 and the bull, both sides' marks, and
//   the turn in progress.
// - The record: played, won-lost-drew, the share won, the best, head to
//   head; the opponents named before, most recent first.
// - What is fixed in a game's settings once matches exist.
// The scoring is `GameAnalytics` and `Cricket`, the record and the end
// button `GameModel`.
//
// How a record is read, as the JS reads it: a column's `type` is compared as
// the string it is, so a column with none (or one this app does not know)
// is read as a number at scale 0, and is checked as no number is; a cell's
// `value` through `Number(x) || 0`; a column's `scale` as `Scale.clamp`
// reads it; text that is printed or trimmed is `String(x)` of a truthy
// value.
//
// Narrower than the JS, on purpose, and met in no record this app writes:
// - a round column's `key` is a non-empty string: `roundFields(_:)` leaves
//   out a column whose key is anything else (the JS keeps any truthy key),
//   and a column with no such key reads no cell and makes none.
// - a round's `index` that is not a whole number (text, `true`) is its
//   place in play order in `RoundRow.index`, where the JS hands the value on
//   as it is; the order of the rounds is `Cricket`'s.
// - two rounds are the same in `restoreRoundOps` when their JSON texts are,
//   byte for byte, as the JS compares them, but with each object's keys in
//   one order: the JS keeps the record's order, so cells with the same keys
//   in another order differ there and are written again, unchanged.
// And where the JS throws (`rounds`, `fields` or `oppFields` that are not
// lists), they are read as empty.

/// A choice with the words it shows: a result, a result mode, a score
/// column.
public struct GameOption<Value: Hashable & Sendable>: Sendable, Hashable, Identifiable {
    public var value: Value
    public var label: String
    public var id: Value { value }

    public init(value: Value, label: String) {
        self.value = value
        self.label = label
    }
}

/// The round form: what is typed for each column, by key, on each side.
public struct RoundDraft: Sendable, Hashable {
    public var mine: [String: RowDraftValue]
    public var opp: [String: RowDraftValue]

    public init(mine: [String: RowDraftValue] = [:], opp: [String: RowDraftValue] = [:]) {
        self.mine = mine
        self.opp = opp
    }
}

/// The columns of each side whose typed value is not a number.
public struct RoundErrors: Sendable, Hashable {
    public var mine: [String]
    public var opp: [String]

    public init(mine: [String], opp: [String]) {
        self.mine = mine
        self.opp = opp
    }
}

/// One round of a match as a table row.
public struct RoundRow: Sendable, Hashable, Identifiable {
    /// The round's own `index`, or its place in play order when it has none.
    public var index: Int
    /// Its place in play order, from 1.
    public var n: Int
    /// Each side's cells in words, `""` for none.
    public var mine: String
    public var opp: String
    /// The round as the record holds it.
    public var round: GameRound
    public var id: Int { n }

    public init(index: Int, n: Int, mine: String, opp: String, round: GameRound) {
        self.index = index
        self.n = n
        self.mine = mine
        self.opp = opp
        self.round = round
    }
}

/// A match's totals: real numbers, nil where there is nothing to add up.
///
/// A total is the JS's number, so it can be NaN (an infinity among the
/// cells meeting its opposite), which reads `0`. `==` and `hash(into:)`
/// call NaN equal to NaN, so that totals are equal to themselves.
public struct MatchTotals: Sendable, Hashable {
    public var mine: Double?
    public var opp: Double?
    /// `formatNum` of each, `""` for none.
    public var mineText: String
    public var oppText: String
    /// `112 to 98`, `112` (solo, or with no total of theirs), or `""`.
    public var line: String

    public init(mine: Double?, opp: Double?, mineText: String, oppText: String, line: String) {
        self.mine = mine
        self.opp = opp
        self.mineText = mineText
        self.oppText = oppText
        self.line = line
    }

    public static func == (a: MatchTotals, b: MatchTotals) -> Bool {
        FigureEquality.same(a.mine, b.mine) && FigureEquality.same(a.opp, b.opp)
            && a.mineText == b.mineText && a.oppText == b.oppText && a.line == b.line
    }

    public func hash(into hasher: inout Hasher) {
        FigureEquality.hash(mine, into: &hasher)
        FigureEquality.hash(opp, into: &hasher)
        hasher.combine(mineText)
        hasher.combine(oppText)
        hasher.combine(line)
    }
}

/// The cricket grid: a row per target, and each side's points and closed
/// count.
public struct CricketGrid: Sendable, Hashable {
    /// One side's marks on one target.
    public struct Marks: Sendable, Hashable {
        public var marks: Int
        /// `Cricket.markGlyph`.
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

    /// One target.
    public struct Row: Sendable, Hashable, Identifiable {
        public var key: String
        /// `20` … `15`, `Bull`.
        public var label: String
        public var mine: Marks
        public var opp: Marks
        /// The marks the thrower has added on it this turn.
        public var pending: Int
        /// Marks past the third still score here: the side not throwing has
        /// not closed it.
        public var scores: Bool
        public var id: String { key }

        public init(key: String, label: String, mine: Marks, opp: Marks, pending: Int, scores: Bool) {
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
        /// `CricketSide.points`.
        public var points: Double
        /// How many targets are closed.
        public var closed: Int
        public var allClosed: Bool

        public init(points: Double, closed: Int, allClosed: Bool) {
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

/// A row of the Record section, or of head to head.
public struct RecordRow: Sendable, Hashable {
    public var label: String
    public var value: String
    /// Head to head: the matches against that opponent. nil in the record.
    public var games: Int?

    public init(label: String, value: String, games: Int? = nil) {
        self.label = label
        self.value = value
        self.games = games
    }
}

/// What a game's settings hold fixed once matches exist, and why.
public struct GameLocks: Sendable, Hashable {
    /// The number of matches, at least 0.
    public var count: Int
    /// The format is fixed.
    public var format: Bool
    /// A cricket scorecard is fixed.
    public var cricket: Bool
    /// The reason, or `""` when nothing is fixed.
    public var words: String

    public init(count: Int, format: Bool, cricket: Bool, words: String) {
        self.count = count
        self.format = format
        self.cricket = cricket
        self.words = words
    }
}

/// One write that puts a deleted round back: the store edits a round in
/// place by its place in the match, and appends at the end.
public enum RoundRestoreOp: Sendable, Hashable {
    case edit(index: Int, round: GameRound)
    case add(round: GameRound)
}

/// utils/gameScorecard.js. The functions that print a number are instance
/// methods, in one locale; the rest are static.
public struct Scorecard: Sendable {
    public let game: GameModel
    public let locale: Locale

    public init(locale: Locale) {
        self.locale = locale
        self.game = GameModel(locale: locale)
    }

    // MARK: - Results and formats

    /// `RESULTS`: the three results in words.
    public static let results: [GameOption<GameResult>] = [
        GameOption(value: .win, label: "Won"),
        GameOption(value: .loss, label: "Lost"),
        GameOption(value: .draw, label: "Drew"),
    ]

    /// `resultModes`: who decides a match's result, as a setting, for a
    /// format. Solo has no result from the scores. Each label fits a third
    /// of a phone's row.
    public static func resultModes(format: String = "versus") -> [GameOption<String>] {
        if format == "solo" {
            return [GameOption(value: "manual", label: "I pick it"), GameOption(value: "none", label: "No result")]
        }
        return [
            GameOption(value: "derived", label: "The scores"),
            GameOption(value: "manual", label: "I pick it"),
            GameOption(value: "none", label: "No result"),
        ]
    }

    /// `isVersus`: played against someone (any `format` but `solo`).
    public static func isVersus(_ t: TrackerRef) -> Bool {
        !GameModel.isSolo(t)
    }

    /// `isCricket`: a darts Cricket scorecard.
    public static func isCricket(_ t: TrackerRef) -> Bool {
        GameModel.isCricketGame(t)
    }

    /// `roundFieldsOf`: the round columns a round asks for, those with a
    /// key.
    public static func roundFields(_ t: TrackerRef) -> [FieldDef] {
        (t.tracker.roundFields ?? []).filter { key(of: $0) != nil }
    }

    // MARK: - The round form

    /// `blankRound`: the form with nothing typed: `""` for each column, and
    /// no for a yes or no. Of two columns with one key, the later's.
    public static func blankRound(_ f: [FieldDef]) -> RoundDraft {
        var side: [String: RowDraftValue] = [:]
        for field in f {
            guard let key = key(of: field) else { continue }
            side[key] = type(of: field) == "toggle" ? .flag(false) : .text("")
        }
        return RoundDraft(mine: side, opp: side)
    }

    /// `parseNumber`: typed words as a number, or nil. `12`, `7.5`, `.5`,
    /// `-3`, and `7,5` (the first comma is a decimal point); not `1e3`,
    /// `+2`, `1.` or a number with a thousands separator. Whitespace at
    /// either end is dropped. A yes or no is no number.
    public static func parseNumber(_ raw: RowDraftValue?) -> Double? {
        // String(raw ?? '').trim().replace(',', '.')
        var text = JSText.trim(draftText(raw) ?? "")
        if let comma = text.firstIndex(of: ",") { text.replaceSubrange(comma...comma, with: ".") }
        guard plainDecimal(text) else { return nil }
        let n = jsNumber(.string(text))
        return n.isFinite ? n : nil
    }

    /// `roundFromDraft`: the round a form makes, or nil when nothing was
    /// typed: `{ fields }`, with `oppFields` against someone when that side
    /// has any. Text is trimmed and cut to 300 UTF-16 units, a yes is 1 (a
    /// no is left out), a choice is kept as it is, and a number is stored
    /// at its column's scale (a rating's as the whole number it is). A
    /// number that is not one is left out (`roundErrors` names it).
    public static func roundFromDraft(_ f: [FieldDef], _ d: RoundDraft, versus: Bool = true) -> GameRound? {
        let mine = sideValues(f, d.mine)
        let opp = versus ? sideValues(f, d.opp) : []
        if mine.isEmpty, opp.isEmpty { return nil }
        var round: JSONObject = ["fields": .array(mine)]
        if !opp.isEmpty { round["oppFields"] = .array(opp) }
        return GameRound(raw: round)
    }

    /// `roundErrors`: the columns of each side (the other only against
    /// someone) that are a number, a rating or a duration, have something
    /// typed, and are not a number.
    public static func roundErrors(_ f: [FieldDef], _ d: RoundDraft, versus: Bool = true) -> RoundErrors {
        func bad(_ values: [String: RowDraftValue]) -> [String] {
            f.compactMap { field in
                guard let key = key(of: field), ["number", "rating", "duration"].contains(type(of: field)) else { return nil }
                let raw = values[key]
                return !isBlank(raw) && parseNumber(raw) == nil ? key : nil
            }
        }
        return RoundErrors(mine: bad(d.mine), opp: versus ? bad(d.opp) : [])
    }

    /// `roundToDraft`: a stored round back into the form, to edit it. Each
    /// column reads the first cell of its key: a yes or no is yes from 1
    /// up; text and a choice are what the cell holds (`""` for none); a
    /// number is its real value as JS prints it (`4.5`), `""` with none.
    public static func roundToDraft(_ f: [FieldDef], _ r: GameRound?) -> RoundDraft {
        RoundDraft(mine: sideDraft(f, r?.raw["fields"]), opp: sideDraft(f, r?.raw["oppFields"]))
    }

    /// `sideWords`: one side of a round in words: `24`, `24 points` (one
    /// column, with its unit), `Hole 3 · Strokes 4.5 · In the water` (each
    /// with its name, a yes by its name alone), or `""`.
    public func sideWords(_ f: [FieldDef], _ bag: [FieldValue]?) -> String {
        let cells = (bag ?? []).map(\.raw)
        var parts: [String] = []
        for field in f {
            guard let key = Self.key(of: field), let cell = Self.cell(key, in: cells) else { continue }
            let type = Self.type(of: field)
            let words: String?
            switch type {
            case "text": words = Self.printed(cell["text"])
            case "choice": words = Self.printed(cell["choice"])
            case "toggle": words = jsNumber(cell["value"]) >= 1 ? Self.printed(field.raw["label"]) : nil
            default:
                let real = fromStored(jsNumberOrZero(cell["value"]), scale: Self.storedScale(field, type))
                words = JSFormat.formatNum(real, locale: locale)
            }
            // v == null || v === '': a value that prints as nothing (`[]`) is still a part.
            guard let words else { continue }
            if f.count == 1 || type == "toggle" {
                let unit = f.count == 1 ? jsTruthyText(field.raw["unit"]) : nil
                parts.append(words + (unit.map { " \($0)" } ?? ""))
            } else {
                parts.append("\(jsString(field.raw["label"])) \(words)")
            }
        }
        return parts.joined(separator: " \u{B7} ")
    }

    // MARK: - A match

    /// `roundRows`: a match's rounds as table rows, in play order. A cricket
    /// turn reads its marks (`20 ×2 · Bull ×1`).
    public func roundRows(_ t: TrackerRef, _ s: EntryValue?) -> [RoundRow] {
        let fields = Self.roundFields(t)
        let cricket = Self.isCricket(t)
        func words(_ round: GameRound, _ side: String) -> String {
            let bag = round.cells(side)
            return cricket ? Self.cricketTurnWords(bag) : sideWords(fields, bag)
        }
        return roundsInPlayOrder(s?.raw["rounds"]?.arrayValue ?? []).enumerated().map { place, raw in
            let round = GameRound(raw: raw.objectValue ?? [:])
            // r?.index ?? i
            let index = round.raw["index"].flatMap { $0.isNull ? nil : $0.intValue } ?? place
            return RoundRow(index: index, n: place + 1, mine: words(round, "fields"), opp: words(round, "oppFields"), round: round)
        }
    }

    /// `matchTotals`: a match's totals. A cricket match's points; else, with
    /// a scoring key or a count of rounds, each side's total (theirs only
    /// against someone); else none.
    public func matchTotals(_ t: TrackerRef, _ s: EntryValue?) -> MatchTotals {
        let versus = Self.isVersus(t)
        let session = s ?? EntryValue()
        var mine: Double?
        var opp: Double?
        if Self.isCricket(t) {
            let state = Cricket.state(session)
            (mine, opp) = (state.mine.points, state.opp.points)
        } else {
            let scoring = GameModel.scoringRule(t)
            if jsTruthy(scoring?.raw["key"]) || scoring?.raw["aggregation"]?.stringValue == "count" {
                let scale = GameModel.scoreScale(t)
                mine = GameAnalytics.sessionTotal(session, scoring: scoring, side: .mine, scale: scale)
                opp = versus ? GameAnalytics.sessionTotal(session, scoring: scoring, side: .opp, scale: scale) : nil
            }
        }
        let mineText = mine.map { JSFormat.formatNum($0, locale: locale) } ?? ""
        let oppText = opp.map { JSFormat.formatNum($0, locale: locale) } ?? ""
        let line = !mineText.isEmpty && versus && !oppText.isEmpty ? "\(mineText) to \(oppText)" : mineText
        return MatchTotals(mine: mine, opp: opp, mineText: mineText, oppText: oppText, line: line)
    }

    /// `totalUnit`: what a total is counted in: `points` for cricket,
    /// `rounds` for a count, else the scored column's unit, its name in
    /// lower case, or `points`.
    public static func totalUnit(_ t: TrackerRef) -> String {
        if isCricket(t) { return "points" }
        if GameModel.scoringObject(t)?["aggregation"]?.stringValue == "count" { return "rounds" }
        let column = GameModel.scoredColumn(t)
        if let unit = jsTruthyText(column?.raw["unit"]) { return unit }
        return jsTruthyText(column?.raw["label"]).map(JSText.lowercased) ?? "points"
    }

    // MARK: - Cricket

    /// `CRICKET_LABEL`: `Bull`, or the target's number.
    static func cricketLabel(_ key: String) -> String {
        key == "bull" ? "Bull" : jsNumberString(Cricket.faceValue(key))
    }

    /// `cricketTurnWords`: a turn's marks in words, `20 ×2 · Bull ×1`, in
    /// the order of its cells (`""` for an empty turn). Cells for no target,
    /// or with no marks, are left out.
    public static func cricketTurnWords(_ bag: [FieldValue]?) -> String {
        (bag ?? []).compactMap { cell -> String? in
            guard let key = cell.raw["key"]?.stringValue, Cricket.keys.contains(key) else { return nil }
            let marks = jsNumber(cell.raw["value"])
            guard marks > 0 else { return nil }
            return "\(cricketLabel(key)) \u{D7}\(jsNumberString(marks.rounded(.down)))"
        }.joined(separator: " \u{B7} ")
    }

    /// `marksWords`: `No marks`, `1 mark`, `2 marks`, `Closed` (three or
    /// more).
    public static func marksWords(_ n: Int) -> String {
        let c = max(0, n)
        if c >= Cricket.marksToClose { return "Closed" }
        if c == 0 { return "No marks" }
        return "\(c) \(c == 1 ? "mark" : "marks")"
    }

    /// `cricketGrid`: a row per target, 20 down to the bull, with both
    /// sides' marks, the thrower's marks this turn (`pending`, by key), and
    /// whether a mark past the third still scores there (the side not
    /// throwing is open on it); and each side's points and closed count.
    public static func cricketGrid(_ s: EntryValue?, pending: [String: Int] = [:], thrower: MatchSide = .mine) -> CricketGrid {
        let state = Cricket.state(s ?? EntryValue())
        func marks(_ side: CricketSide, _ key: String) -> CricketGrid.Marks {
            let count = side.marks[key] ?? 0
            return CricketGrid.Marks(marks: count, glyph: Cricket.markGlyph(count), closed: count >= Cricket.marksToClose,
                                     words: marksWords(count))
        }
        let other = thrower == .mine ? state.opp : state.mine
        let rows = Cricket.keys.map { key in
            CricketGrid.Row(key: key, label: cricketLabel(key), mine: marks(state.mine, key), opp: marks(state.opp, key),
                            pending: max(0, pending[key] ?? 0), scores: (other.marks[key] ?? 0) < Cricket.marksToClose)
        }
        func side(_ s: CricketSide) -> CricketGrid.Side {
            CricketGrid.Side(points: s.points, closed: s.closedCount, allClosed: s.allClosed)
        }
        return CricketGrid(rows: rows, mine: side(state.mine), opp: side(state.opp))
    }

    /// `pendingWords`: the turn in progress in words, for the button that
    /// scores it: `20 ×2`, `20 ×2 and Bull ×1`, `20 ×2, 19 ×1 and Bull ×1`,
    /// in the grid's order, or `""`.
    public static func pendingWords(_ pending: [String: Int] = [:]) -> String {
        let parts = Cricket.keys.compactMap { key -> String? in
            guard let n = pending[key], n > 0 else { return nil }
            return "\(cricketLabel(key)) \u{D7}\(n)"
        }
        guard let last = parts.last else { return "" }
        return parts.count == 1 ? last : "\(parts.dropLast().joined(separator: ", ")) and \(last)"
    }

    // MARK: - The record

    /// `recordRows`: the Record section over finished matches only (a match
    /// in play is not played yet): `Played`; `Won, lost` (`Won, lost, drew`
    /// when any was drawn) and `Won` as a percentage, once any has a
    /// result; `Best` (`Best (lowest)` when the lower total wins) when there
    /// is one. Empty when nothing is finished.
    public func recordRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow] {
        let finished = e.filter { GameAnalytics.isFinishedMatch($0.entry) }
        guard !finished.isEmpty else { return [] }
        let record = game.matchRecord(t, finished)
        var rows = [RecordRow(label: "Played", value: String(finished.count))]
        if record.wins + record.losses + record.draws > 0 {
            rows.append(RecordRow(label: record.draws != 0 ? "Won, lost, drew" : "Won, lost",
                                  value: GameModel.recordLine(record.wins, record.losses, record.draws)))
            if let pct = record.winPct { rows.append(RecordRow(label: "Won", value: "\(pct)%")) }
        }
        if !record.bestText.isEmpty {
            let low = GameModel.scoringObject(t)?["direction"]?.stringValue == "low"
            rows.append(RecordRow(label: low ? "Best (lowest)" : "Best", value: record.bestText))
        }
        return rows
    }

    /// `headToHeadRows`: `vs Ada` with `1–1` and the number of matches,
    /// the most played first, for each opponent with a name.
    public func headToHeadRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow] {
        let finished = e.filter { GameAnalytics.isFinishedMatch($0.entry) }
        return game.matchRecord(t, finished).headToHead.map {
            RecordRow(label: "vs \($0.opponent)", value: GameModel.recordLine($0.wins, $0.losses, $0.draws), games: $0.games)
        }
    }

    /// `recentOpponents`: the opponents named before, the match begun (or
    /// made) last first, each once whatever its case, trimmed, at most
    /// `limit`. The JS asks for more only after it has looked at a match,
    /// so a `limit` of 0 or less still gives the first match's opponent.
    public static func recentOpponents(_ e: [EntryRef], limit: Int = 4) -> [String] {
        // String(startedAt || createdAt || '')
        func when(_ entry: EntryRef) -> String {
            jsTruthyText(entry.value["startedAt"]) ?? jsTruthyText(entry.value["createdAt"]) ?? ""
        }
        let sorted = e.stableSorted { jsLocaleCompare(when($1), when($0)) < 0 }
        var out: [String] = []
        for entry in sorted {
            let opponent = trimmedOpponent(entry.entry)
            if !opponent.isEmpty {
                let lower = JSText.lowercased(opponent)
                if !out.contains(where: { JSText.utf8Equal(JSText.lowercased($0), lower) }) { out.append(opponent) }
            }
            if out.count >= limit { break }
        }
        return out
    }

    /// `matchHead`: `vs Sam` for a match with a named opponent, else
    /// `Against someone` for a game against someone and `Solo`.
    public static func matchHead(_ t: TrackerRef, _ s: EntryValue?) -> String {
        let opponent = trimmedOpponent(s)
        if !opponent.isEmpty { return "vs \(opponent)" }
        return isVersus(t) ? "Against someone" : "Solo"
    }

    /// `oppName`: the other side's name in a table head: the opponent's,
    /// else `Them`.
    public static func oppName(_ s: EntryValue?) -> String {
        let opponent = trimmedOpponent(s)
        return opponent.isEmpty ? "Them" : opponent
    }

    // MARK: - Settings

    /// `gameLocks`: once a game has a match, its format is fixed, and so is
    /// a cricket scorecard; the reason in words.
    public static func gameLocks(_ t: TrackerRef, count: Int = 0) -> GameLocks {
        let n = max(0, count)
        let on = n > 0
        return GameLocks(count: n, format: on, cricket: on && isCricket(t),
                         words: on ? "Fixed once you play: \(n) \(n == 1 ? "match is" : "matches are") scored this way." : "")
    }

    /// `scoreFieldOptions`: the columns a score can be added up from: those
    /// of the editor's rows, as `DatasetSchema.serializeFields` stores
    /// them, that are a number, a rating or a duration.
    public static func scoreFieldOptions(_ rows: [FieldDraftRow]) -> [GameOption<String>] {
        DatasetSchema.serializeFields(rows).compactMap { field in
            guard let type = field.raw["type"]?.stringValue, ["number", "rating", "duration"].contains(type),
                  let key = field.raw["key"]?.stringValue else { return nil }
            return GameOption(value: key, label: field.raw["label"]?.stringValue ?? "")
        }
    }

    /// `draftResultMode`: the result mode a draft shows: its own when the
    /// format offers it, else the format's default (`derived` against
    /// someone, `none` solo) when that is offered, else the format's first.
    /// A `format` that is not `solo` is against someone; an empty
    /// `resultMode` is none.
    public static func draftResultMode(format: String?, resultMode: String?) -> String {
        let format = format == "solo" ? "solo" : "versus"
        let valid = resultModes(format: format).map(\.value)
        let mode = resultMode.flatMap { $0.isEmpty ? nil : $0 } ?? (format == "solo" ? "none" : "derived")
        return valid.contains { JSText.utf8Equal($0, mode) } ? mode : valid[0]
    }

    // MARK: - Undoing a deleted round

    /// `restoreRoundOps`: the writes that put a deleted round back at
    /// `index` in a match whose rounds are now `current` (rounds added
    /// since stay after it): the in-place edits from `index` on, where a
    /// round differs, then the appends. Empty with nothing to put back. An
    /// `index` past the end, or nil, puts it last. Each round written is
    /// its cells alone (those with a key), with no `index`: the store
    /// numbers it.
    public static func restoreRoundOps(current: [GameRound], removed: GameRound?, index: Int?) -> [RoundRestoreOp] {
        guard let removed else { return [] }
        let now = roundsInPlayOrder(current.map(\.json)).map { GameRound(raw: $0.objectValue ?? [:]) }
        let at = max(0, min(now.count, index ?? now.count))
        let target = Array(now[..<at]) + [removed] + Array(now[at...])
        var ops: [RoundRestoreOp] = []
        for (k, round) in target.enumerated() {
            let body = roundBody(round)
            if k < now.count {
                if !sameRound(roundBody(now[k]), body) { ops.append(.edit(index: k, round: body)) }
            } else {
                ops.append(.add(round: body))
            }
        }
        return ops
    }

    /// `roundBody`: `{ fields, oppFields? }`, the cells that are objects
    /// with a key that is not `null`, `oppFields` only when it has any.
    private static func roundBody(_ r: GameRound) -> GameRound {
        func kept(_ side: String) -> [JSONValue] {
            (r.raw[side]?.arrayValue ?? []).filter { cell in
                guard let key = cell.objectValue?["key"] else { return false }
                return !key.isNull
            }
        }
        var body: JSONObject = ["fields": .array(kept("fields"))]
        let opp = kept("oppFields")
        if !opp.isEmpty { body["oppFields"] = .array(opp) }
        return GameRound(raw: body)
    }

    /// `sameRound`: `JSON.stringify(a) === JSON.stringify(b)` of two round
    /// bodies, so strings and keys are compared by their bytes, numbers as
    /// JS writes them. `JSONValue`'s `==` calls `é` and `e` + U+0301 the
    /// same, which left a neighbour in the deleted round's spelling. The
    /// texts order each object's keys (`OrderedJSON(_:)`), where the JS's
    /// keep the order the record has.
    private static func sameRound(_ a: GameRound, _ b: GameRound) -> Bool {
        JSText.utf8Equal(OrderedJSON(a.json).stringify(), OrderedJSON(b.json).stringify())
    }

    // MARK: - Reading

    /// A round column's key, when it is a non-empty string.
    private static func key(of field: FieldDef) -> String? {
        guard let key = field.raw["key"]?.stringValue, !key.isEmpty else { return nil }
        return key
    }

    /// A round column's `type`, as the string it is (`""` for none).
    private static func type(of field: FieldDef) -> String {
        field.raw["type"]?.stringValue ?? ""
    }

    /// The scale a column's number is stored at: its own for a number or a
    /// duration, 0 for anything else (a rating is a whole number).
    private static func storedScale(_ field: FieldDef, _ type: String) -> Int {
        type == "number" || type == "duration" ? Scale.clamp(field.raw["scale"]) : 0
    }

    /// `(bag || []).find((x) => x?.key === f.key)`: the first cell of a key.
    private static func cell(_ key: String, in cells: [JSONObject]) -> JSONObject? {
        cells.first { jsStrictEquals($0["key"], .string(key)) }
    }

    /// `String(raw)` of what the form holds: the text, or `true` / `false`.
    private static func draftText(_ raw: RowDraftValue?) -> String? {
        switch raw {
        case .text(let text)?: text
        case .flag(let flag)?: flag ? "true" : "false"
        case nil: nil
        }
    }

    /// `v == null || String(v).trim() === ''`.
    private static func isBlank(_ raw: RowDraftValue?) -> Bool {
        guard let text = draftText(raw) else { return true }
        return JSText.trim(text).isEmpty
    }

    /// `/^-?\d*\.?\d+$/`: an optional minus, ASCII digits, at most one point,
    /// and a digit last.
    private static func plainDecimal(_ text: String) -> Bool {
        var scalars = Substring(text).unicodeScalars
        if scalars.first == "-" { scalars.removeFirst() }
        let parts = scalars.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let last = parts.last, !last.isEmpty else { return false }
        return parts.allSatisfy { $0.allSatisfy { ("0"..."9").contains($0) } }
    }

    /// `sideValues`: one side of the form as the round's cells.
    private static func sideValues(_ f: [FieldDef], _ values: [String: RowDraftValue]) -> [JSONValue] {
        var out: [JSONValue] = []
        for field in f {
            guard let key = key(of: field) else { continue }
            let raw = values[key]
            let type = type(of: field)
            if type == "toggle" {
                if raw == .flag(true) { out.append(.object(["key": .string(key), "value": .int(1)])) }
                continue
            }
            if isBlank(raw) { continue }
            let text = draftText(raw) ?? ""
            switch type {
            case "text":
                // String(raw).trim().slice(0, 300)
                out.append(.object(["key": .string(key), "text": .string(JSText.utf16Prefix(JSText.trim(text), 300))]))
            case "choice":
                out.append(.object(["key": .string(key), "choice": .string(text)]))
            default:
                guard let n = parseNumber(raw) else { continue }
                // toStored(n, scale): Math.round(n * 10 ** scale), as the
                // JS holds it (a figure past `Int` is the double it is).
                let stored = jsRound(n * Scale.pow10[storedScale(field, type)])
                out.append(.object(["key": .string(key), "value": stored.json]))
            }
        }
        return out
    }

    /// `sideDraft`: one side of a stored round back into the form.
    private static func sideDraft(_ f: [FieldDef], _ bag: JSONValue?) -> [String: RowDraftValue] {
        let cells = (bag?.arrayValue ?? []).compactMap(\.objectValue)
        var out: [String: RowDraftValue] = [:]
        for field in f {
            guard let key = key(of: field) else { continue }
            let found = cell(key, in: cells)
            let type = type(of: field)
            if type == "toggle" {
                // !!fv && Number(fv.value) >= 1
                out[key] = .flag(found.map { jsNumber($0["value"]) >= 1 } ?? false)
                continue
            }
            guard let found else {
                out[key] = .text("")
                continue
            }
            switch type {
            case "text": out[key] = .text(jsTruthyText(found["text"]) ?? "")
            case "choice": out[key] = .text(jsTruthyText(found["choice"]) ?? "")
            default:
                // fv.value == null ? '' : String(fromStored(Number(fv.value) || 0, scale))
                guard let value = found["value"], !value.isNull else {
                    out[key] = .text("")
                    continue
                }
                out[key] = .text(jsNumberString(fromStored(jsNumberOrZero(value), scale: storedScale(field, type))))
            }
        }
        return out
    }

    /// What a cell holds, printed: nil for none, `null` and `""` (the JS's
    /// `v == null || v === ''`), else `String(x)`.
    private static func printed(_ value: JSONValue?) -> String? {
        guard let value, !value.isNull, value != .string("") else { return nil }
        return jsString(value)
    }

    /// `String(opponent || '').trim()`.
    private static func trimmedOpponent(_ s: EntryValue?) -> String {
        JSText.trim(jsTruthyText(s?.raw["opponent"]) ?? "")
    }
}

private extension GameRound {
    /// The cells of one side (`fields` or `oppFields`), those that are
    /// objects; nil when the side is not a list.
    func cells(_ side: String) -> [FieldValue]? {
        raw[side]?.arrayValue.map { $0.compactMap(\.objectValue).map(FieldValue.init(raw:)) }
    }
}
