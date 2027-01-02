// The challenge you're in, on the iPad's rail (docs/ios/port/
// 11-screens-home-checkin.md §3.8; `src/screens/home/HomeChallenge.jsx`; DD1):
// its name and how long it has left, the standings (the top three, you among
// them) and the gap in ranks, not names. The board is the challenge page's own,
// so the two never disagree.

import Foundation

public struct HomeChallengeCard: Sendable, Hashable, Identifiable {
    /// One line of the standings.
    public struct Standing: Sendable, Hashable, Identifiable {
        public var id: String
        public var rank: Int
        public var name: String
        /// "47.6"; "" for a figure that couldn't be read.
        public var value: String
        /// Read after the value: the unit, or "day" and "days" on a board of
        /// days, which prints neither.
        public var unit: String?
        /// How far along the leader's bar, 0 to 1; nil for one with no figure.
        public var fraction: Double?
        public var isYou: Bool

        public init(id: String, rank: Int, name: String, value: String, unit: String? = nil, fraction: Double?, isYou: Bool) {
            self.id = id
            self.rank = rank
            self.name = name
            self.value = value
            self.unit = unit
            self.fraction = fraction
            self.isYou = isYou
        }
    }

    /// What stands under the name.
    public enum Figures: Sendable, Hashable {
        case standings([Standing])
        /// The board is being read, with nothing ranked yet.
        case loading
        /// Nobody to stand beside yet: "47.6 km".
        case you(String)
        /// It counts nothing of yours, or not any more.
        case nothing
    }

    /// The challenge's URI.
    public var id: String
    public var name: String
    /// "Circle challenge · 13 days left".
    public var meta: String
    public var color: TrackerLabel
    public var figures: Figures
    /// The read didn't come back: said, with a try again.
    public var failed: Bool
    /// The gap or why there is none, your pace, and whether today counts; ""
    /// while the board loads.
    public var note: String
    public var isInSpace: Bool

    public init(id: String, name: String, meta: String, color: TrackerLabel, figures: Figures, failed: Bool, note: String, isInSpace: Bool) {
        self.id = id
        self.name = name
        self.meta = meta
        self.color = color
        self.figures = figures
        self.failed = failed
        self.note = note
        self.isInSpace = isInSpace
    }
}

public extension HomeChallengeCard {
    /// - Parameters:
    ///   - tracker: yours that counts for it.
    ///   - board: the challenge page's, `status` your own progress in it.
    ///   - configured: there is an AppView to read a public board from.
    ///   - live: it has answered with something this session, so an empty
    ///     answer means nobody (`AppViewTrust`).
    ///   - pendingAt: when each tracker still to be asked today is asked
    ///     (`HomeCheckins.pendingAt`).
    /// `kind`: which shared space it is in, where it is in one.
    init(_ challenge: ChallengeRef, kind: GroupKind? = nil, tracker: TrackerRef?, board: ChallengeBoard, online: Bool, configured: Bool, live: Bool,
         pendingAt: [String: Date?], now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) {
        let v = challenge.challenge, status = board.status, lifecycle = ChallengeLifecycle(Groups.phaseOf(v, now: now, cal: cal))
        let space = SpaceURI.isSpace(challenge.uri) || !(challenge.space ?? "").isEmpty
        let reading = ChallengeReadings.readingFormat(v, status: status, locale: locale, viewer: viewer)
        let streak = Units.isString(v.raw["goal"]?.objectValue?["type"], "streak")
        // Your figure on a streak is days; else in the template's unit, a
        // measured one's the viewer's even before your status reads.
        let unit = streak ? "" : reading.unit
            ?? (Groups.challengeMeasured(v) ? Groups.challengeUnit(v, viewer: viewer)
                : [status?.unit, v.raw["template"]?.objectValue?["unit"]?.stringValue].compactMap { $0 }.first { !$0.isEmpty } ?? "")
        let stopped = Challenge.stoppedWords(status, trackerName: tracker?.tracker.name)

        let boardDays = board.measure == .days || streak
        let boardFmt = Groups.fmtFor(v, kind: boardDays ? "streak" : "reach", locale: locale, viewer: viewer)
        let rows = Self.standings(board.ranked, Groups.boardRows(board.ranked, v, days: boardDays, locale: locale, viewer: viewer)) { current in
            boardDays ? jsRound(current) == 1 ? "day" : "days" : unit.isEmpty ? nil : unit
        }

        // Nothing ranked yet on a board that is read.
        let reads = rows.isEmpty && (space || configured && board.measure != nil)
        let loading = reads && online && board.loading
        failed = reads && online && !loading && board.failed
        figures = if rows.count > (space ? 0 : 1) {
            .standings(rows)
        } else if loading {
            .loading
        } else if stopped.isEmpty, let status, !status.indeterminate, let current = status.current, current.isFinite {
            .you(streak ? HomeModel.daysFmt(current) : [reading.fmt(current), unit].filter { !$0.isEmpty }.joined(separator: " "))
        } else {
            .nothing
        }

        let gap = if rows.isEmpty {
            ""
        } else if boardDays {
            HomeModel.rankLine(board.ranked, v, fmt: HomeModel.daysFmt, locale: locale, viewer: viewer)
        } else {
            HomeModel.rankLine(board.ranked, v, fmt: boardFmt, unit: unit, locale: locale, viewer: viewer)
        }
        let waiting = if reads, !online {
            "The standings load when you’re online."
        } else if space || !rows.isEmpty || failed || loading {
            ""
        } else if !reads || (board.answered && !live) {
            "Standings come online soon."
        } else {
            board.answered ? "Nobody else has logged anything for it yet." : ""
        }
        let pace = stopped.isEmpty && !boardDays
            ? ChallengeReadings.paceLine(v, status: status, lifecycle: lifecycle, now: now, withTarget: true, cal: cal, locale: locale, viewer: viewer)
            : ""
        // The name as typed: a possessive made from it reads wrong
        // ("Tonight’s autumn kilometres counts").
        let asked = tracker.map { HomeModel.whenAsked(pendingAt, $0.uri, cal: cal) } ?? "", counted = tracker?.tracker.name ?? ""
        let counts = asked.isEmpty ? "" : "\(asked)’s check-in asks for \(counted.isEmpty ? "it" : counted), and it counts."
        note = loading ? "" : [gap.isEmpty ? waiting : gap, pace, stopped.isEmpty ? counts : stopped].filter { !$0.isEmpty }.joined(separator: " ")

        id = challenge.uri
        name = v.name.isEmpty ? "Challenge" : v.name
        let what = space ? (kind ?? .circle).challenge : Units.isString(v.raw["visibility"], "public") ? "Public challenge" : "Challenge"
        meta = [what, Groups.whenWords(v, now: now, cal: cal)].filter { !$0.isEmpty }.joined(separator: " · ")
        color = TrackerLabel(rawValue: Groups.challengeColor(challenge, tracker: tracker)) ?? .grey
        isInSpace = space
    }

    /// The top three, yours in place of the third when you're lower.
    private static func standings(_ ranked: [RankedRow], _ rows: [GroupBoardRow], unit: (Double) -> String?) -> [Standing] {
        var top = Array(zip(ranked, rows).prefix(3))
        if let you = zip(ranked, rows).dropFirst(3).first(where: { $0.0.you }) { top[2] = you }
        return top.map { read, row in
            Standing(id: row.id, rank: row.rank, name: row.name, value: row.value,
                     unit: row.value.isEmpty ? nil : unit(read.current ?? 0), fraction: row.fraction, isYou: row.you)
        }
    }
}
