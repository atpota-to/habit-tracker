// Where you stand in a challenge, for a widget and for Siri
// (docs/ios/port/13-screens-social-you.md §18; 21-appintents-siri.md §10.3): the
// figures of the board its own page draws, worded as Home's card words them.
// Ranks, and never who else is in it.

import Foundation

public extension ChallengeSnapshot {
    init(_ challenge: ChallengeRef, words: DateWords, viewer: UnitsViewer) {
        let v = challenge.challenge
        self.init(id: challenge.uri, name: v.name.isEmpty ? "Challenge" : v.name,
                  ruleLine: Groups.ruleLine(v, words: words, cal: words.cal, viewer: viewer))
    }
}

public extension ChallengeStandingSnapshot {
    /// - Parameters:
    ///   - board: the challenge page's, `status` your own progress in it. With
    ///     nobody else on it yet, and until it has been read, your own figure
    ///     stands.
    ///   - tracker: yours that counts for it, whose colour it may wear.
    init(_ challenge: ChallengeRef, board: ChallengeBoard, tracker: TrackerRef? = nil, now: Date, words: DateWords, viewer: UnitsViewer) {
        self.init(reading: challenge, board: board, now: now, words: words, viewer: viewer)
        let v = challenge.challenge, days = (Groups.startDay(v), Groups.endDay(v))
        startsOn = days.0.isEmpty ? nil : days.0
        endsOn = days.1.isEmpty ? nil : days.1
        labelID = TrackerLabel(rawValue: Groups.challengeColor(challenge, tracker: tracker)) ?? .grey
    }

    private init(reading challenge: ChallengeRef, board: ChallengeBoard, now: Date, words: DateWords, viewer: UnitsViewer) {
        let v = challenge.challenge, named = ChallengeSnapshot(challenge, words: words, viewer: viewer)
        let ends = JSDate.parse(Analytics.truthyString(v.raw["endDate"]), cal: words.cal)
        guard Groups.phaseOf(v, now: now, cal: words.cal) != .upcoming else {
            self.init(challenge: named, figure: "", startsLine: "Starts \(Groups.longDay(Groups.startDay(v), words: words, cal: words.cal))",
                      endsAt: ends)
            return
        }
        let alone = SpaceURI.isSpace(challenge.uri) || !(challenge.space ?? "").isEmpty ? 0 : 1
        guard let you = board.you, board.ranked.count > alone else {
            let format = ChallengeReadings.readingFormat(v, status: board.status, locale: words.locale, viewer: viewer)
            self.init(challenge: named, figure: ChallengeReadings.readingText(board.status, format: format), endsAt: ends)
            return
        }
        let isDays = board.measure == .days || Units.isString(v.raw["goal"]?.objectValue?["type"], "streak")
        let amount = Groups.fmtFor(v, kind: "reach", locale: words.locale, viewer: viewer)
        let fmt: (Double?) -> String = { isDays ? HomeModel.daysFmt($0) : amount($0) }
        let unit = isDays ? "" : Groups.challengeUnit(v, viewer: viewer)
        let gap = Groups.gapWords(board.ranked, v, fmt: fmt, unit: unit, locale: words.locale, viewer: viewer)
        self.init(challenge: named, rank: you.rank, of: board.ranked.count,
                  figure: [fmt(you.current), unit].filter { !$0.isEmpty }.joined(separator: " "), gapLine: gap.isEmpty ? nil : gap, endsAt: ends)
    }
}
