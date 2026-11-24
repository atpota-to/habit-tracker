import Foundation

// utils/game.js (04 §1.17, §2.19.2): the match in play, a game tracker's
// record (won, lost, drew, best), how one match reads, and how the
// scorecard's end button reads. The scoring itself is `GameAnalytics` and
// `Cricket`. A score reads "121–98", with an en dash (spec §7).
//
// How a record is read, as the JS reads it: the tracker's `format`,
// `entryMode`, `scoring.aggregation` and `scoring.direction`, and an
// entry's `result`, are compared as the strings they are (`format !==
// 'solo'` is true for a tracker with none); `scoring.key` and an entry's
// `endedAt`, `result`, `date` and `createdAt` count by truthiness; a round
// column is found by its `key` with `===`, so a tracker with no `scoring`
// finds a column with no key. A tracker's `scoring` that is no object has
// no key.
//
// Narrower than the JS, on purpose, and met in no record this app writes:
// - an entry's `result` is looked up in `RESULT_WORD` by its text, as the
//   JS looks it up, but `constructor` and the other members of
//   `Object.prototype` read as themselves (the JS finds a function there).
// - `rounds` that is not a list counts no rounds (the JS counts a string's
//   characters).
// And where the JS throws (a round column that is no object), the item is
// passed over.

/// A game tracker's record over its finished matches.
public struct MatchRecord: Sendable, Hashable {
    /// Every match given, finished or not.
    public var played: Int
    /// The matches given that are not finished.
    public var unfinished: Int
    public var wins: Int
    public var losses: Int
    public var draws: Int
    /// Wins and losses.
    public var decisive: Int
    /// Wins over decisive matches, as a whole percentage; nil when none was
    /// decisive.
    public var winPct: Int?
    /// The best total of a finished match: the lowest when the lower total
    /// wins, else the highest. nil with no scoring key or no total.
    public var best: Double?
    /// `best` in words with the unit the score is read in (`301 score`),
    /// or `""`.
    public var bestText: String
    /// The finished matches by opponent, those with no name left out.
    public var headToHead: [HeadToHeadRow]

    public init(played: Int, unfinished: Int, wins: Int, losses: Int, draws: Int, decisive: Int, winPct: Int?, best: Double?,
                bestText: String, headToHead: [HeadToHeadRow]) {
        self.played = played
        self.unfinished = unfinished
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.decisive = decisive
        self.winPct = winPct
        self.best = best
        self.bestText = bestText
        self.headToHead = headToHead
    }
}

/// What the end button records, the JS `result`: the pick (a string), none
/// until there is one (`null`), or what the scores give, the store's to
/// work out (`undefined`).
public enum EndResult: Sendable, Hashable {
    case picked(GameResult)
    case needsPick
    case byGame
}

/// The scorecard's end button.
public struct EndButton: Sendable, Hashable {
    public var label: String
    public var disabled: Bool
    public var result: EndResult

    public init(label: String, disabled: Bool, result: EndResult) {
        self.label = label
        self.disabled = disabled
        self.result = result
    }
}

/// utils/game.js. The functions that print a number are instance methods,
/// in one locale; the rest are static.
public struct GameModel: Sendable {
    public let locale: Locale

    public init(locale: Locale) {
        self.locale = locale
    }

    /// `RESULT_WORD`: a finished match's result in words.
    public static let resultWord: [GameResult: String] = [.win: "Won", .loss: "Lost", .draw: "Drew"]

    /// `END_WORD`: the result the end button names, as a phrase.
    private static let endWord: [GameResult: String] = [.win: "a win", .loss: "a loss", .draw: "a draw"]

    /// `liveMatchRkey`: the one match in play, the most recent with no
    /// result and no end, by its day then the moment it was made. Of two
    /// that tie, the later in the list. Its record key, or nil when there
    /// is none (or its key is empty).
    public static func liveMatchRkey(_ e: [EntryRef]) -> String? {
        var best: (key: String, rkey: String)?
        for entry in e {
            if jsTruthy(entry.value["endedAt"]) || jsTruthy(entry.value["result"]) { continue }
            // `${date || ''}T${createdAt || ''}`, compared as JS compares strings.
            let key = "\(jsTruthyText(entry.value["date"]) ?? "")T\(jsTruthyText(entry.value["createdAt"]) ?? "")"
            if let found = best, !jsTextAtLeast(key, found.key) { continue }
            best = (key, entry.rkey)
        }
        guard let rkey = best?.rkey, !rkey.isEmpty else { return nil }
        return rkey
    }

    /// `scoreScale`: the decimals a game's score is read at: 0 for a count
    /// of rounds or with no scoring key, else the scored round column's
    /// `scale`, as `Scale.clamp` reads it (the JS hands the record's
    /// `scale || 0` on as it is, and each reader clamps it so).
    public static func scoreScale(_ t: TrackerRef) -> Int {
        let scoring = scoringObject(t)
        guard jsTruthy(scoring?["key"]), scoring?["aggregation"]?.stringValue != "count" else { return 0 }
        return Scale.clamp(scoredColumn(t)?.raw["scale"])
    }

    /// `resultModeOf`: how a match's result is decided: the tracker's own
    /// `resultMode` (its text, whatever it says), else `derived` for a game
    /// against someone and `none` solo.
    public static func resultModeOf(_ t: TrackerRef) -> String {
        jsTruthyText(t.value["resultMode"]) ?? (isSolo(t) ? "none" : "derived")
    }

    /// `scoreWord`: the unit a best score is read in: `rounds` for a count,
    /// else the scored column's unit, its name in lower case, or `""`.
    public static func scoreWord(_ t: TrackerRef) -> String {
        if scoringObject(t)?["aggregation"]?.stringValue == "count" { return "rounds" }
        let column = scoredColumn(t)
        if let unit = jsTruthyText(column?.raw["unit"]) { return unit }
        return jsTruthyText(column?.raw["label"]).map(JSText.lowercased) ?? ""
    }

    /// `matchRecord`: the record over the finished matches of `e` (`played`
    /// and `unfinished` count them all).
    public func matchRecord(_ t: TrackerRef, _ e: [EntryRef]) -> MatchRecord {
        let scoring = Self.scoringRule(t)
        let scale = Self.scoreScale(t)
        let finished = e.filter { GameAnalytics.isFinishedMatch($0.entry) }
        let results = finished.map { $0.value["result"]?.stringValue }
        let wins = results.count { $0 == "win" }
        let losses = results.count { $0 == "loss" }
        let draws = results.count { $0 == "draw" }
        let decisive = wins + losses

        var totals: [Double] = []
        if jsTruthy(scoring?.raw["key"]) {
            totals = finished.compactMap { GameAnalytics.sessionTotal($0.entry, scoring: scoring, side: .mine, scale: scale) }
                .filter(\.isFinite)
        }
        // Math.min(...totals) or Math.max(...totals): finite numbers, so the
        // first of equals (0 and -0 never meet: a total is never -0).
        let low = scoring?.raw["direction"]?.stringValue == "low"
        let best = low ? totals.min() : totals.max()
        let word = Self.scoreWord(t)
        let bestText = best.map { JSFormat.formatNum($0, locale: locale) + (word.isEmpty ? "" : " \(word)") } ?? ""

        return MatchRecord(
            played: e.count, unfinished: e.count - finished.count, wins: wins, losses: losses, draws: draws, decisive: decisive,
            winPct: decisive > 0 ? Int(jsRound(Double(wins) / Double(decisive) * 100)) : nil,
            best: best, bestText: bestText,
            headToHead: GameAnalytics.headToHead(finished).filter { !$0.opponent.isEmpty })
    }

    /// `recordLine`: won, lost and, when any, drew: `3–1`, `3–1–2`.
    public static func recordLine(_ w: Int, _ l: Int, _ d: Int = 0) -> String {
        "\(w)\u{2013}\(l)" + (d != 0 ? "\u{2013}\(d)" : "")
    }

    /// `matchReading` (alias `readingOf`): one match as it reads in a list.
    /// Its result (`Won`), else the score so far (`121–98`, `121` solo,
    /// a cricket match's points), the match in play tagged as such
    /// (`In play · 73–73`, or `In play` before a score), else `Unfinished`.
    public func matchReading(_ t: TrackerRef, _ e: EntryRef, liveRkey: String? = nil) -> String {
        let result = e.value["result"]
        if jsTruthy(result) {
            // RESULT_WORD[r] || r: the table is looked up by `String(r)`.
            let text = jsString(result)
            return GameResult(rawValue: text).flatMap { Self.resultWord[$0] } ?? text
        }
        let live = !e.rkey.isEmpty && liveRkey.map { JSText.utf8Equal(e.rkey, $0) } == true
        let versus = !Self.isSolo(t)
        let mine: Double?
        let opp: Double?
        if Self.isCricketGame(t) {
            let state = Cricket.state(e.entry)
            (mine, opp) = (state.mine.points, state.opp.points)
        } else {
            let scoring = Self.scoringRule(t)
            let scored = jsTruthy(scoring?.raw["key"])
            let scale = Self.scoreScale(t)
            mine = scored ? GameAnalytics.sessionTotal(e.entry, scoring: scoring, side: .mine, scale: scale) : nil
            opp = scored && versus ? GameAnalytics.sessionTotal(e.entry, scoring: scoring, side: .opp, scale: scale) : nil
        }
        guard let mine else { return live ? "In play" : "Unfinished" }
        var score = JSFormat.formatNum(mine, locale: locale)
        if versus, let opp { score += "\u{2013}" + JSFormat.formatNum(opp, locale: locale) }
        return live ? "In play \u{B7} \(score)" : score
    }

    /// `matchWho`: who and how long, for a match's line: `vs Sam · 3
    /// rounds` (a cricket match counts turns), `Solo`, or `""`. The
    /// opponent's name is not trimmed here.
    public static func matchWho(_ t: TrackerRef, _ e: EntryRef) -> String {
        let rounds = e.value["rounds"]?.arrayValue?.count ?? 0
        let (one, many) = isCricketGame(t) ? ("turn", "turns") : ("round", "rounds")
        var parts: [String] = []
        if let opponent = jsTruthyText(e.value["opponent"]) {
            parts.append("vs \(opponent)")
        } else if isSolo(t) {
            parts.append("Solo")
        }
        if rounds > 0 { parts.append("\(rounds) \(rounds == 1 ? one : many)") }
        return parts.joined(separator: " \u{B7} ")
    }

    /// `derivedResult`: the result a started match would end on by itself,
    /// or nil. A cricket match's from `Cricket`; a game against someone with
    /// a scoring key from the two totals; anything else has none.
    public static func derivedResult(_ t: TrackerRef, _ s: EntryValue?) -> GameResult? {
        guard let s else { return nil }
        if isCricketGame(t) { return Cricket.deriveResult(s) }
        let scoring = scoringRule(t)
        if !isSolo(t), jsTruthy(scoring?.raw["key"]) { return GameAnalytics.deriveResult(s, scoring: scoring, scale: scoreScale(t)) }
        return nil
    }

    /// `endButton`: a manual result needs a pick first (`Pick a result`,
    /// disabled), then names it (`End as a draw`); a derived one names what
    /// the scores give (`End as a win`); else `End the match`.
    ///
    /// `resultMode` is `resultModeOf`'s text; only `manual` and `derived`
    /// mean anything here.
    public static func endButton(resultMode: String, picked: GameResult?, derived: GameResult?) -> EndButton {
        if resultMode == "manual" {
            guard let picked else { return EndButton(label: "Pick a result", disabled: true, result: .needsPick) }
            return EndButton(label: "End as \(endWord[picked] ?? picked.rawValue)", disabled: false, result: .picked(picked))
        }
        if resultMode == "derived", let derived {
            return EndButton(label: "End as \(endWord[derived] ?? derived.rawValue)", disabled: false, result: .byGame)
        }
        return EndButton(label: "End the match", disabled: false, result: .byGame)
    }

    // MARK: - Reading the tracker

    /// `v.format !== 'solo'`, the other way round.
    static func isSolo(_ t: TrackerRef) -> Bool {
        t.value["format"]?.stringValue == "solo"
    }

    /// `v.entryMode === 'cricket'`.
    static func isCricketGame(_ t: TrackerRef) -> Bool {
        t.value["entryMode"]?.stringValue == "cricket"
    }

    /// `v.scoring || null`, as the object it must be for a key to be read
    /// from it.
    static func scoringObject(_ t: TrackerRef) -> JSONObject? {
        t.value["scoring"]?.objectValue
    }

    /// The same as the lens `GameAnalytics` reads.
    static func scoringRule(_ t: TrackerRef) -> ScoringRule? {
        scoringObject(t).map(ScoringRule.init(raw:))
    }

    /// `(v.roundFields || []).find((f) => f.key === scoring?.key)`: the
    /// first round column whose key is the scoring key, `===` as the JS has
    /// it (with no key on either side, a column with none).
    static func scoredColumn(_ t: TrackerRef) -> FieldDef? {
        let key = scoringObject(t)?["key"]
        return (t.tracker.roundFields ?? []).first { jsStrictEquals($0.raw["key"], key) }
    }
}
