// A game's own part of its page (docs/ios/port/12-screens-trackers.md §8.4;
// `GameParts.jsx`, `Scorecard.jsx`): a match and the record read for the
// screen. The figures and words are `Scorecard`'s; the writes are
// `MatchActions`'.

import SwiftUI
import TrackerKit

extension TrackerPageViewModel {
    private var scorecard: Scorecard { Scorecard(locale: clock.locale) }

    private func since(_ session: EntryRef) -> String { DateWords(locale: clock.locale, cal: clock.cal).hhmm(session.entry.startedAt) }

    func matchMeta(_ t: TrackerRef, _ session: EntryRef) -> String { Scorecard.meta(t, session.entry, since: since(session)) }

    /// The match in the inspector's one line.
    func matchLine(_ t: TrackerRef, _ session: EntryRef) -> String { scorecard.line(t, session.entry, since: since(session)) }

    /// What a match's sheet is called: "vs Sam, Saturday 17 October".
    func matchTitle(_ t: TrackerRef, _ session: EntryRef) -> String {
        "\(Scorecard.matchHead(t, session.entry)), \(TrackerPageLog.longDay(session.entry.date, cal: clock.cal, locale: clock.locale))"
    }

    func endWords(_ t: TrackerRef, _ session: EntryRef) -> String { scorecard.endWords(t, session.entry) }

    /// One side of the score.
    struct MatchTotal: Hashable {
        var who: String
        var figure: String
        /// Cricket's "3 of 7 closed".
        var note: String?
        var isMine: Bool
    }

    func matchTotals(_ t: TrackerRef, _ session: EntryRef) -> [MatchTotal] {
        let totals = scorecard.matchTotals(t, session.entry)
        let grid = Scorecard.isCricket(t) ? Scorecard.cricketGrid(session.entry, pending: [:]) : nil
        func side(_ who: String, _ text: String, _ closed: Int?, isMine: Bool) -> MatchTotal {
            MatchTotal(who: who, figure: text.isEmpty ? "0" : text, note: closed.map { "\($0) of \(Cricket.keys.count) closed" }, isMine: isMine)
        }
        let mine = side("You", totals.mineText, grid?.mine.closed, isMine: true)
        guard Scorecard.isVersus(t) else { return [mine] }
        return [mine, side(Scorecard.oppName(session.entry), totals.oppText, grid?.opp.closed, isMine: false)]
    }

    func rounds(_ t: TrackerRef, _ session: EntryRef) -> [RoundRow] { scorecard.roundRows(t, session.entry) }

    func record(_ t: TrackerRef, _ entries: [EntryRef]) -> [RecordRow] { scorecard.recordRows(t, entries) }

    func headToHead(_ t: TrackerRef, _ entries: [EntryRef]) -> [RecordRow] { scorecard.headToHeadRows(t, entries) }
}
