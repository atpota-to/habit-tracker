// A scorecard's writes, one at a time, and the discarded match's Undo
// (docs/ios/port/12-screens-trackers.md §8.6, §13;
// `src/hooks/useGameMatch.js`). The app's view model makes the store's calls
// between `begin` and `finish`; the words of its toasts are here.

import Foundation

public struct GameMatchState: Sendable, Hashable {
    /// A write is running: another is refused (`{ ok: false }`).
    public private(set) var busy = false

    public init() {}

    /// Start a write; false while one runs.
    public mutating func begin() -> Bool {
        guard !busy else { return false }
        busy = true
        return true
    }

    public mutating func finish() { busy = false }

    // MARK: The toasts

    /// How long the end's words are up.
    public static let endedTTL: Duration = .milliseconds(3500)

    /// `end`'s toast: "Won 112 to 98 against Sam", "Match over, 72", "Match
    /// over". `match` is the match as it stands once ended.
    public static func endedWords(_ tracker: TrackerRef, _ match: EntryValue?, locale: Locale) -> String {
        let score = Scorecard(locale: locale).matchTotals(tracker, match).line
        let opponent = JSText.trim(Analytics.truthyString(match?.raw["opponent"]) ?? "")
        let ended = jsTruthy(match?.raw["result"])
        // A result the app doesn't know has no word, so it is left out.
        let result = match?.raw["result"]?.stringValue.flatMap(GameResult.init(rawValue:))
        let how = ended ? result.flatMap { GameModel.resultWord[$0] } ?? "" : "Match over\(score.isEmpty ? "" : ",")"
        return [how, score, !opponent.isEmpty && ended ? "against \(opponent)" : ""]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// `deleteRound`'s toast, with Undo (`Scorecard.restoreRoundOps`).
    public static func roundDeletedWords(index: Int) -> String { "Round \(index + 1) deleted" }

    /// The round `deleteRound` takes: the match's rounds in play order.
    public static func round(_ match: EntryValue?, at index: Int) -> GameRound? {
        let rounds = Cricket.inPlayOrder(match?.raw["rounds"])
        guard rounds.indices.contains(index), let raw = rounds[index].objectValue else { return nil }
        return GameRound(raw: raw)
    }

    public static let discardedWords = "Match discarded"
}

/// The open "Match discarded · Undo" toasts, by tracker
/// (`useGameMatch.js#discardToasts`), one app-wide. Starting a match, or
/// opening its sheet, moves on from the discarded one: an Undo after that
/// would bring a second match into play, over the sheet's own words. Each
/// call returns the toast to dismiss.
public struct HeldDiscards: Sendable, Hashable {
    private var toasts: [String: Int] = [:]

    public init() {}

    /// The Undo on offer for a tracker's match, if any.
    public func toast(for uri: String?) -> Int? { uri.flatMap { toasts[$0] } }

    /// `forgetDiscard(uri)`: a match starts, or its sheet opens.
    public mutating func forget(_ uri: String?) -> Int? { uri.flatMap { toasts.removeValue(forKey: $0) } }

    /// A match was discarded and `toast` offers its Undo; the last one goes.
    public mutating func hold(_ toast: Int, for uri: String) -> Int? {
        let last = toasts[uri]
        toasts[uri] = toast
        return last == toast ? nil : last
    }

    /// Undo was pressed, or the toast's 6 seconds are up: `toast` is held no
    /// more (a later one stays).
    public mutating func release(_ toast: Int, for uri: String) {
        if toasts[uri] == toast { toasts[uri] = nil }
    }
}
