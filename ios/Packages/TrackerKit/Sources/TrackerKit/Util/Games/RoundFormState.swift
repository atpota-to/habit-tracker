// The form that scores one round of a match (docs/ios/port/
// 12-screens-trackers.md §8.4; `Scorecard.jsx#RoundForm`): what is typed for
// each side, and what is wrong with it once it has been tried. The page adds a
// round with it, and a sheet corrects one.

import Foundation

public struct RoundFormState: Sendable, Hashable {
    /// One of its inputs.
    public struct Input: Sendable, Hashable {
        public var side: MatchSide
        public var key: String

        public init(side: MatchSide, key: String) {
            self.side = side
            self.key = key
        }
    }

    public private(set) var draft: RoundDraft
    /// It has been tried, so its errors show.
    public private(set) var tried = false
    /// It was tried with nothing typed.
    public private(set) var isBlank = false

    /// The next round, or `round` to correct.
    public init(_ t: TrackerRef, correcting round: GameRound? = nil) {
        let fields = Scorecard.roundFields(t)
        draft = round.map { Scorecard.roundToDraft(fields, $0) } ?? Scorecard.blankRound(fields)
    }

    public func text(_ input: Input) -> String {
        if case .text(let text)? = side(input.side)[input.key] { text } else { "" }
    }

    public func isOn(_ input: Input) -> Bool { side(input.side)[input.key] == .flag(true) }

    public mutating func set(_ input: Input, _ value: RowDraftValue) {
        isBlank = false
        switch input.side {
        case .mine: draft.mine[input.key] = value
        case .opp: draft.opp[input.key] = value
        }
    }

    public static func notANumber(_ locale: Locale) -> String { "A number, like 12 or \(JSFormat.formatNum(7.5, locale: locale))" }
    public static let typeAScore = "Type a score first."
    public static let noFields = "This game has no score columns yet. Add one in its settings."

    /// What is wrong with an input, once the form has been tried.
    public func error(_ input: Input, of t: TrackerRef, locale: Locale) -> String? {
        guard tried else { return nil }
        let errors = Scorecard.roundErrors(Scorecard.roundFields(t), draft, versus: Scorecard.isVersus(t), locale: locale)
        return (input.side == .mine ? errors.mine : errors.opp).contains(input.key) ? Self.notANumber(locale) : nil
    }

    /// The round to write, or nil with what is wrong now said.
    public mutating func submit(_ t: TrackerRef, locale: Locale) -> GameRound? {
        tried = true
        let fields = Scorecard.roundFields(t), versus = Scorecard.isVersus(t)
        let errors = Scorecard.roundErrors(fields, draft, versus: versus, locale: locale)
        guard errors.mine.isEmpty, errors.opp.isEmpty else { return nil }
        let round = Scorecard.roundFromDraft(fields, draft, versus: versus, locale: locale)
        isBlank = round == nil
        return round
    }

    private func side(_ side: MatchSide) -> [String: RowDraftValue] { side == .mine ? draft.mine : draft.opp }
}
