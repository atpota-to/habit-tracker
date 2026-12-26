// How far back Apple Health fills a tracker in, and which past workouts come
// in (docs/ios/port/26-health-history.md §3): what is kept of the answer, and
// the step that asks, as it stands.
//
// DAYS ARE LOCAL DAY KEYS. A range is its first day, never "12 months": a day
// once shown isn't taken away by a year going by. A workout is its rkey
// (`HealthWorkouts.rkey`), which is the same whatever tracker it goes in.
//
// THE CONTRACT FIRST (§6.1). The step's rules answer nothing here, and
// `HealthLinkFlow.wantsPast` is false, so no sheet opens on it.

import Foundation

/// How far back a tracker of days or sessions fills in, on this device.
public enum HealthHistory: Sendable, Hashable, Codable {
    case all
    case from(String)

    /// No day of Apple Health's is before it.
    public static let dawn = "1970-01-01"

    /// Today and the 364 days before it.
    public static func standard(today: String, cal: JSCalendar) -> HealthHistory {
        .from(CheckinModel(cal: cal).addDays(today, -364) ?? today)
    }

    /// `.all`: `dawn`.
    public var firstDay: String {
        switch self {
        case .all: Self.dawn
        case .from(let day): day
        }
    }
}

extension HealthHistory {
    /// As the device file has it: `all`, or the first day.
    var text: String {
        switch self {
        case .all: "all"
        case .from(let day): day
        }
    }

    /// nil for what is neither.
    init?(text: String) {
        if text == "all" { self = .all } else if LocalDay.isValid(text) { self = .from(text) } else { return nil }
    }

    public init(from decoder: any Decoder) throws {
        guard let history = Self(text: try decoder.singleValueContainer().decode(String.self)) else {
            throw DecodingError.notHealthObject(decoder)
        }
        self = history
    }

    public func encode(to encoder: any Encoder) throws {
        var out = encoder.singleValueContainer()
        try out.encode(text)
    }
}

/// What the step settled.
public enum HealthPastChoice: Sendable, Hashable {
    case days(HealthHistory)
    /// Every earlier workout brought in here, by rkey; empty: none.
    case workouts(Set<String>)
}

/// The step's cards (§1.2).
public enum HealthPastRange: String, Sendable, Hashable, CaseIterable { case now, start, year, all, day }

public struct HealthPastCard: Sendable, Hashable {
    public var range: HealthPastRange
    public var firstDay: String
    public var isDefault: Bool

    public init(range: HealthPastRange, firstDay: String, isDefault: Bool = false) {
        self.range = range
        self.firstDay = firstDay
        self.isDefault = isDefault
    }
}

/// A workout from before the start, as the list has it.
public struct HealthPastWorkout: Sendable, Hashable, Identifiable {
    /// `elsewhere`: the name of the other tracker that holds it.
    public enum Standing: Sendable, Hashable { case offered, deletedHere, here, elsewhere(String) }

    public var rkey: String
    public var date: String
    /// "Sat 9 Feb 2013"
    public var label: String
    /// "9.9 km · 36:20 · 3:40 /km"
    public var figure: String
    public var standing: Standing

    public init(rkey: String, date: String, label: String, figure: String, standing: Standing) {
        self.rkey = rkey
        self.date = date
        self.label = label
        self.figure = figure
        self.standing = standing
    }

    public var id: String { rkey }
    public var canTick: Bool { standing == .offered }
}

/// The step as it stands. `HealthLinkFlow.past`.
public struct HealthPastStep: Sendable, Hashable {
    /// What was so when it opened, on a later change. A copy still waiting to
    /// be sent counts as not made: it shows only here.
    public struct Was: Sendable, Hashable {
        /// Days: the range's. Workouts: the earliest picked one's day, or the start.
        public var firstDay: String
        /// Workouts.
        public var picked: Set<String>
        /// Those of `picked` the tracker holds.
        public var stored: Set<String>
        /// Days, sessions: the day of each copy from before the start.
        public var copiedDays: [String]
        /// The same of each figure that shows only here, but one typed
        /// through Apple Health (§3.2).
        public var shownDays: [String]

        public init(firstDay: String, picked: Set<String> = [], stored: Set<String> = [], copiedDays: [String] = [],
                    shownDays: [String] = []) {
            self.firstDay = firstDay
            self.picked = picked
            self.stored = stored
            self.copiedDays = copiedDays
            self.shownDays = shownDays
        }
    }

    /// What the tracker has with nothing earlier chosen: today, or the first
    /// day of a workout tracker's window.
    public var start: String
    /// The first day shared, when it is before the start.
    public var first: String?
    /// Set when Apple Health shares only from there.
    public var limitedFrom: String?
    /// A workout tracker's; nil for the rest.
    public var sport: String?
    /// nil on a first link.
    public var was: Was?

    public var range: HealthPastRange
    /// The date row's day.
    public var day: String
    /// What was ticked or unticked by hand, by rkey.
    public var ticks: [String: Bool] = [:]
    /// Every workout from before the start; nil until read.
    public var found: [HealthPastWorkout]?
    /// The list is wanted and isn't in: the sheet reads it.
    public var isReading: Bool
    public var hasFailed = false
    public var copyPast = false

    /// With the card selected that is so now, or the default; `isReading` where
    /// that card has a list.
    public init(start: String, first: String?, limitedFrom: String?, sport: String?, was: Was?, today: String, cal: JSCalendar) {
        self.start = start
        self.first = first
        self.limitedFrom = limitedFrom
        self.sport = sport
        self.was = was
        range = .start
        day = start
        isReading = false
    }

    public func cards(today: String, cal: JSCalendar) -> [HealthPastCard] { [] }

    /// The first day of what is chosen.
    public func firstDay(today: String, cal: JSCalendar) -> String { start }

    /// Those of the chosen days, newest first; `start`: none.
    public func listed(today: String, cal: JSCalendar) -> [HealthPastWorkout] { [] }

    public func isTicked(_ w: HealthPastWorkout) -> Bool { false }

    /// Listed, ticked and not brought in before.
    public func added(today: String, cal: JSCalendar) -> [HealthPastWorkout] { [] }

    /// How many show only here and won't any more; 0 on a first link.
    public func leaving(today: String, cal: JSCalendar) -> Int { 0 }

    /// How many copies are from before what is chosen, when that is narrower
    /// than it was; else 0.
    public func staying(today: String, cal: JSCalendar) -> Int { 0 }

    /// nil: neither the range nor a tick is different.
    public func choice(today: String, cal: JSCalendar) -> HealthPastChoice? { nil }

    /// What the box is about: earlier days, or the workouts now chosen, that
    /// `consent` doesn't cover.
    public func uncovered(by consent: CopyConsent, today: String, cal: JSCalendar) -> (from: String, picked: Set<String>)? { nil }
}

/// Where a linked tracker's past stands here (§1.4). `HealthStanding.past` and
/// `HealthActiveLink.past`; nil when it reads nothing here.
public struct HealthPastStanding: Sendable, Hashable {
    /// Never before what is shared.
    public var firstDay: String
    public var isAll: Bool
    /// Days: the range begins before a limited window. Workouts: there is one.
    public var isCut: Bool
    /// Earlier workouts here, copied ones among them.
    public var picked: Int
    /// Days or sessions older than the newest slice are still to read, and
    /// Apple Health gives them.
    public var isReading: Bool
    /// Past copies are agreed and not all made.
    public var isCopying: Bool
    /// Picked workouts still to show; once there are none, rows to copy. 0
    /// while `isReading`.
    public var left: Int
    /// `left` is of the first kind.
    public var isBringingIn: Bool
    /// The host's pause ends then; nil without one.
    public var resumesAt: Date?

    public init(firstDay: String, isAll: Bool = false, isCut: Bool = false, picked: Int = 0, isReading: Bool = false,
                isCopying: Bool = false, left: Int = 0, isBringingIn: Bool = false, resumesAt: Date? = nil) {
        self.firstDay = firstDay
        self.isAll = isAll
        self.isCut = isCut
        self.picked = picked
        self.isReading = isReading
        self.isCopying = isCopying
        self.left = left
        self.isBringingIn = isBringingIn
        self.resumesAt = resumesAt
    }
}
