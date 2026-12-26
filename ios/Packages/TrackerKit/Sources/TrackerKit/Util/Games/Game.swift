// Games in words (docs/ios/port/04-utils-core.md §2.19.2, §3.9; vectors
// §5.18), ported from `src/utils/game.js`: the match in play, a game
// tracker's record, how one match reads in a list, and what the scorecard's
// end button says. The scoring is `GameAnalytics` and `Cricket`.
//
// Records are read as the JS reads them, from the raw JSON: a result, an
// opponent or a scoring rule of another shape reads as JS reads it.

import Foundation

/// `matchRecord(tracker, entries)`: a game tracker's all-time record.
public struct MatchRecord: Sendable, Hashable {
    /// Every match given, finished or not.
    public var played: Int
    public var unfinished: Int
    public var wins: Int
    public var losses: Int
    public var draws: Int
    /// Wins and losses.
    public var decisive: Int
    /// Wins over decisive matches, whole; nil when there are none.
    public var winPct: Int?
    /// The best total, by the scoring's direction (the lowest in golf); nil
    /// when nothing totals.
    public var best: Double?
    /// `301 score`, or "".
    public var bestText: String
    /// Named opponents only, most played first.
    public var headToHead: [HeadToHeadRow]

    public init(played: Int, unfinished: Int, wins: Int, losses: Int, draws: Int, decisive: Int, winPct: Int?,
                best: Double?, bestText: String, headToHead: [HeadToHeadRow]) {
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

/// What ending a match records: the JS button's `result`.
public enum EndResult: Sendable, Hashable {
    /// A result picked by hand.
    case picked(GameResult)
    /// `null`: a pick is needed first, so the button is off.
    case needsPick
    /// `undefined`: whatever the game's own rule gives.
    case byGame
}

/// `endButton(...)`: the scorecard's end button.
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

/// `utils/game.js`. Pure; the locale groups the figures.
public struct GameModel: Sendable {
    public let locale: Locale

    public init(locale: Locale) {
        self.locale = locale
    }

    /// A finished match's result in words.
    public static let resultWord: [GameResult: String] = [.win: "Won", .loss: "Lost", .draw: "Drew"]
    /// The same as a phrase, for the end button.
    private static let endWord: [GameResult: String] = [.win: "a win", .loss: "a loss", .draw: "a draw"]

    // MARK: The tracker

    /// `liveMatchRkey(entries)`: the match "Resume the match" means, the
    /// newest one with no result and no end (the last of a tie), or nil.
    public static func liveMatchRkey(_ e: [EntryRef]) -> String? {
        var best: (key: String, rkey: String)?
        for entry in e where !GameAnalytics.isFinishedMatch(EntryValue(raw: entry.value)) {
            let day = Analytics.truthyString(entry.value["date"]) ?? ""
            let key = "\(day)T\(Analytics.truthyString(entry.value["createdAt"]) ?? "")"
            if let held = best, Analytics.precedes(key, held.key) { continue }
            best = (key, entry.rkey)
        }
        return best.flatMap { $0.rkey.isEmpty ? nil : $0.rkey }
    }

    /// `scoreScale(tracker)`: the decimals a score is read at: none for a
    /// round count, else the scored column's own.
    public static func scoreScale(_ t: TrackerRef) -> Int {
        let scoring = scoring(t)
        guard hasKey(scoring), !counts(scoring) else { return 0 }
        return Scale.clamp(scoredField(t)?["scale"])
    }

    /// `resultModeOf(tracker)`: how a match's result is decided: the
    /// tracker's own `resultMode` as stored, else `derived` against someone
    /// and `none` solo.
    public static func resultModeOf(_ t: TrackerRef) -> String {
        Analytics.truthyString(t.value["resultMode"]) ?? (isVersus(t) ? "derived" : "none")
    }

    /// `scoreWord(tracker)`: what a best score is counted in: `rounds`, else
    /// the scored column's unit, or its name in lower case, or "".
    public static func scoreWord(_ t: TrackerRef) -> String {
        if counts(scoring(t)) { return "rounds" }
        return scoredFieldWord(t) ?? ""
    }

    // MARK: The record

    /// `matchRecord(tracker, entries)`: over the finished matches, each
    /// total worked out from its rounds (never the stored `value`).
    public func matchRecord(_ t: TrackerRef, _ e: [EntryRef]) -> MatchRecord {
        let scoring = Self.scoring(t)
        let scale = Self.scoreScale(t)
        let finished = e.filter { GameAnalytics.isFinishedMatch(EntryValue(raw: $0.value)) }
        func count(_ result: GameResult) -> Int {
            finished.count { Units.isString($0.value["result"], result.rawValue) }
        }
        let wins = count(.win), losses = count(.loss), draws = count(.draw)
        let decisive = wins + losses
        let totals = !Self.isScored(scoring) ? [] : finished
            .compactMap { GameAnalytics.sessionTotal(EntryValue(raw: $0.value), scoring: scoring, scale: scale) }
            .filter(\.isFinite)
        let best = Units.isString(scoring?.raw["direction"], "low") ? totals.min() : totals.max()
        let word = Self.scoreWord(t)
        return MatchRecord(
            played: e.count, unfinished: e.count - finished.count, wins: wins, losses: losses, draws: draws,
            decisive: decisive,
            winPct: decisive == 0 ? nil : Int(jsRound(Double(wins) / Double(decisive) * 100)),
            best: best,
            bestText: best.map { figure($0) + (word.isEmpty ? "" : " \(word)") } ?? "",
            headToHead: GameAnalytics.headToHead(finished).filter { !$0.opponent.isEmpty })
    }

    /// `recordLine(wins, losses, draws)`: `3–1`, or `3–1–2` with draws.
    public static func recordLine(_ w: Int, _ l: Int, _ d: Int = 0) -> String {
        "\(w)–\(l)" + (d == 0 ? "" : "–\(d)")
    }

    // MARK: One match

    /// `matchReading(tracker, entry, { liveRkey })`: a match in a list: its
    /// result, else the score so far (`121–98`, or `121` solo), tagged when
    /// it is the one in play (`In play · 73–73`; `In play` before a score),
    /// else `Unfinished`.
    public func matchReading(_ t: TrackerRef, _ e: EntryRef, liveRkey: String? = nil) -> String {
        if let result = Analytics.truthyString(e.value["result"]) {
            return GameResult(rawValue: result).flatMap { Self.resultWord[$0] } ?? result
        }
        let live = !e.rkey.isEmpty && liveRkey.map { JSText.utf8Equal(e.rkey, $0) } == true
        let match = EntryValue(raw: e.value)
        let versus = Self.isVersus(t)
        let mine: Double?, opp: Double?
        if Self.isCricket(t) {
            let state = Cricket.state(match)
            (mine, opp) = (Double(state.mine.points), Double(state.opp.points))
        } else {
            let scoring = Self.scoring(t), scale = Self.scoreScale(t)
            func total(_ side: MatchSide) -> Double? {
                GameAnalytics.sessionTotal(match, scoring: scoring, side: side, scale: scale)
            }
            mine = Self.isScored(scoring) ? total(.mine) : nil
            opp = Self.isScored(scoring) && versus ? total(.opp) : nil
        }
        guard let mine else { return live ? "In play" : "Unfinished" }
        let score = figure(mine) + (versus ? opp.map { "–\(figure($0))" } ?? "" : "")
        return live ? "In play · \(score)" : score
    }

    /// `matchWho(tracker, entry)`: `vs Sam · 3 rounds` (cricket counts
    /// turns), `Solo`, or "".
    public static func matchWho(_ t: TrackerRef, _ e: EntryRef) -> String {
        let who = Analytics.truthyString(e.value["opponent"]).map { "vs \($0)" } ?? (isVersus(t) ? nil : "Solo")
        let rounds = jsTruthy(e.value["rounds"]) ? GameAnalytics.length(of: e.value["rounds"]) ?? 0 : 0
        let word = isCricket(t) ? "turn" : "round"
        let long = rounds == 0 ? nil : "\(jsNumberString(rounds)) \(word)\(rounds == 1 ? "" : "s")"
        return [who, long].compactMap(\.self).joined(separator: " · ")
    }

    /// `derivedResult(tracker, session)`: how a match would end by the
    /// game's own rule; nil when it can't be told yet, and solo.
    public static func derivedResult(_ t: TrackerRef, _ s: EntryValue?) -> GameResult? {
        guard let s else { return nil }
        if isCricket(t) { return Cricket.deriveResult(s) }
        let scoring = scoring(t)
        guard isVersus(t), hasKey(scoring) else { return nil }
        return GameAnalytics.deriveResult(s, scoring: scoring, scale: scoreScale(t))
    }

    /// `endButton(resultMode, picked, derived)`: a manual result needs a
    /// pick first, and a derived one names what it will record.
    public static func endButton(resultMode: String, picked: GameResult?, derived: GameResult?) -> EndButton {
        func ends(_ r: GameResult) -> String { "End as \(endWord[r] ?? r.rawValue)" }
        if JSText.utf8Equal(resultMode, "manual") {
            guard let picked else { return EndButton(label: "Pick a result", disabled: true, result: .needsPick) }
            return EndButton(label: ends(picked), disabled: false, result: .picked(picked))
        }
        if JSText.utf8Equal(resultMode, "derived"), let derived {
            return EndButton(label: ends(derived), disabled: false, result: .byGame)
        }
        return EndButton(label: "End the match", disabled: false, result: .byGame)
    }

    // MARK: Pieces

    static func isVersus(_ t: TrackerRef) -> Bool { !Units.isString(t.value["format"], "solo") }

    static func isCricket(_ t: TrackerRef) -> Bool { Units.isString(t.value["entryMode"], "cricket") }

    /// The tracker's `scoring` rule, nil without one.
    static func scoring(_ t: TrackerRef) -> ScoringRule? {
        t.value["scoring"]?.objectValue.map(ScoringRule.init(raw:))
    }

    static func hasKey(_ scoring: ScoringRule?) -> Bool { jsTruthy(scoring?.raw["key"]) }

    /// Has a match a score: a column to add up, or its rounds counted (which
    /// needs none)?
    static func isScored(_ scoring: ScoringRule?) -> Bool { hasKey(scoring) || counts(scoring) }

    static func counts(_ scoring: ScoringRule?) -> Bool { Units.isString(scoring?.raw["aggregation"], "count") }

    /// `f?.unit || (f?.label ? String(f.label).toLowerCase() : …)`: what the
    /// scored column is counted in; nil for the caller's own word.
    static func scoredFieldWord(_ t: TrackerRef) -> String? {
        let f = scoredField(t)
        return Analytics.truthyString(f?["unit"]) ?? Analytics.truthyString(f?["label"]).map(GoalText.jsLowerCase)
    }

    /// The first round column the scoring's key names.
    private static func scoredField(_ t: TrackerRef) -> JSONObject? {
        let key = scoring(t)?.raw["key"]
        return t.value["roundFields"]?.arrayValue?.lazy.compactMap(\.objectValue).first { Units.jsSame($0["key"], key) }
    }

    private func figure(_ n: Double) -> String { JSFormat.formatNum(n, locale: locale) }
}
