// The words round a match's scorecard (docs/ios/port/12-screens-trackers.md
// §8.4; `GameParts.jsx`, `GameFoot.jsx`, `MatchSheet.jsx`, `Scorecard.jsx`).
// The scores themselves are `Scorecard`'s.

import Foundation

extension Scorecard {
    /// Beside "Match in play": "vs Jonas · since 20:05".
    public static func meta(_ t: TrackerRef, _ s: EntryValue?, since: String) -> String {
        joined([matchHead(t, s), sinceWords(since)])
    }

    /// The board's inspector has the match in one line: "vs Sam · 73 to 73 ·
    /// since 19:40".
    public func line(_ t: TrackerRef, _ s: EntryValue?, since: String) -> String {
        Self.joined([Self.matchHead(t, s), matchTotals(t, s).line, Self.sinceWords(since)])
    }

    /// Under "How did it end?": "112 to 98 against Sam".
    public func endWords(_ t: TrackerRef, _ s: EntryValue?) -> String {
        let opponent = JSText.trim(Analytics.truthyString(s?.raw["opponent"]) ?? "")
        return [matchTotals(t, s).line, opponent.isEmpty ? "" : "against \(opponent)"].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Said when a match starts: "A match against Sam is in play."
    public static func playingWords(_ s: EntryValue?) -> String {
        let name = oppName(s)
        return "A match \(name == unnamed ? "" : "against \(name) ")is in play."
    }

    /// A round as one thing to hear: "Round 3. You 12. Sam 9."
    public static func spoken(_ row: RoundRow, opponent: String?, isCricket: Bool) -> String {
        var words = ["\(isCricket ? "Turn" : "Round") \(row.n).", "You \(row.mine.isEmpty ? "nothing" : row.mine)."]
        if let opponent { words.append("\(opponent) \(row.opp.isEmpty ? "nothing" : row.opp).") }
        return words.joined(separator: " ")
    }

    // MARK: Cricket

    /// What a target's button does: "20: a mark for you, 2 this turn".
    public static func targetWords(_ row: CricketGrid.Row, thrower: MatchSide, opponent: String) -> String {
        "\(row.label): a mark for \(thrower == .mine ? "you" : opponent)\(row.pending > 0 ? ", \(row.pending) this turn" : "")\(row.isDead ? ", closed by both" : "")"
    }

    /// How each side stands on it: "You: 2 marks. Jonas: closed."
    public static func standingWords(_ row: CricketGrid.Row, opponent: String) -> String {
        "You: \(row.mine.words.lowercased()). \(opponent): \(row.opp.words.lowercased())."
    }

    /// Under the grid: the turn so far, or what to do next.
    public static func turnWords(_ s: EntryValue?, pending: [String: Int], thrower: MatchSide, opponent: String) -> String {
        let words = pendingWords(pending)
        if !words.isEmpty { return "This turn: \(words)" }
        if Cricket.decided(s ?? EntryValue(raw: [:])) { return "Everything is closed with the lead. End the match when you are ready." }
        return "Press the numbers \(thrower == .mine ? "you" : opponent) hit, then score the turn."
    }

    /// `oppName` of an opponent without one.
    private static var unnamed: String { "Them" }
    private static func sinceWords(_ since: String) -> String { since.isEmpty ? "" : "since \(since)" }
    private static func joined(_ words: [String]) -> String { words.filter { !$0.isEmpty }.joined(separator: " · ") }
}

extension CricketGrid.Row {
    /// Closed by both sides: marks there no longer count.
    public var isDead: Bool { mine.closed && opp.closed }
}
