// What the Challenge standing widget shows
// (docs/ios/port/13-screens-social-you.md §18): where you stand, on the day it
// is drawn. The app last read the board; the days go on without it.

import Foundation

public struct ChallengeGlance: Sendable, Hashable {
    public var id: String
    public var name: String
    /// "3rd of 6"; nil off a board.
    public var place: String?
    /// "47.6 km", or "47.6 of 100 km" off a board; "" with nothing to read.
    public var figure: String
    /// "4.4 km to 2nd", "Starts Sunday 1 November", "Ended", or its rule while
    /// there is nothing nearer to say; "" when there is none of those.
    public var line: String
    public var labelID: TrackerLabel

    public init(id: String, name: String, place: String? = nil, figure: String, line: String, labelID: TrackerLabel = .grey) {
        self.id = id
        self.name = name
        self.place = place
        self.figure = figure
        self.line = line
        self.labelID = labelID
    }

    public init(_ s: ChallengeStandingSnapshot, now: Date, cal: JSCalendar) {
        let day = cal.dayKey(now)
        let hasStarted = s.startsOn.map { !Analytics.precedes(day, $0) } ?? true, hasEnded = s.endsOn.map { Analytics.precedes($0, day) } ?? false
        self.init(id: s.challenge.id, name: s.challenge.name, place: s.place, figure: s.figure,
                  line: hasEnded ? "Ended" : (hasStarted ? s.gapLine : s.startsLine) ?? s.challenge.ruleLine, labelID: s.labelID)
    }
}

public extension ChallengeStandingSnapshot {
    /// "3rd of 6"; nil off a board.
    var place: String? {
        guard let rank, let of else { return nil }
        return "\(Groups.ordinal(Double(rank))) of \(of)"
    }

    /// The days after `now` its words change on by themselves: its first, and
    /// the one after its last.
    func changes(after now: Date, cal: JSCalendar) -> [Date] {
        let model = CheckinModel(cal: cal)
        return [startsOn.flatMap { model.parseDay($0) }, endsOn.flatMap { model.addDays($0, 1) }.flatMap { model.parseDay($0) }]
            .compactMap(\.self).filter { $0 > now }.sorted()
    }
}
