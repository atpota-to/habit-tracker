// How far back Apple Health fills a tracker in, and which past workouts come
// in (docs/ios/port/26-health-history.md §3): what is kept of the answer, and
// the step that asks, as it stands.
//
// DAYS ARE LOCAL DAY KEYS. A range is its first day, never "12 months": a day
// once shown isn't taken away by a year going by. A workout is its rkey
// (`HealthWorkouts.rkey`), which is the same whatever tracker it goes in.
//
// `HealthPast` has the rules the store goes by: which days are read next, what
// a consent becomes when the range does, and which past workouts there are to
// offer. All pure: the store asks Apple Health, then this.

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

    /// nil for what is neither, a day no calendar has among them.
    init?(text: String) {
        if text == "all" { self = .all } else if CheckinModel.number(ofDay: text) != nil { self = .from(text) } else { return nil }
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

    /// The day it opened on. What its cards say stays so past midnight.
    let today: String
    let cal: JSCalendar

    /// With the card selected that is so now, or the default; `isReading` where
    /// that card has a list.
    public init(start: String, first: String?, limitedFrom: String?, sport: String?, was: Was?, today: String, cal: JSCalendar) {
        self.start = start
        self.first = first
        self.limitedFrom = limitedFrom
        self.sport = sport
        self.was = was
        self.today = today
        self.cal = cal
        range = .start
        day = start
        isReading = false
        guard let first else { return }

        day = clamped(HealthPast.later(HealthHistory.standard(today: today, cal: cal).firstDay, first), cal: cal)
        // The ones above are off already where there is nothing earlier.
        let cards = cards(today: today, cal: cal).filter { $0.range != .day }
        if let was {
            range = if sport == nil {
                cards.first { $0.range == .now }?.range ?? cards.first { $0.firstDay == HealthPast.later(was.firstDay, first) }?.range ?? .start
            } else {
                // So that every one brought in is listed; the last, when one is
                // from before what is shared now.
                (cards.first { !Analytics.precedes(was.firstDay, $0.firstDay) } ?? cards.last)?.range ?? .start
            }
        } else {
            range = cards.first(where: \.isDefault)?.range ?? .start
        }
        isReading = sport != nil && range != .start
    }

    /// Everything as it stands on the day it opened.
    var firstDay: String { firstDay(today: today, cal: cal) }
    var listed: [HealthPastWorkout] { listed(today: today, cal: cal) }
    var choice: HealthPastChoice? { choice(today: today, cal: cal) }
    func uncovered(by consent: CopyConsent) -> (from: String, picked: Set<String>)? {
        uncovered(by: consent, today: today, cal: cal)
    }

    /// The card chosen has a list, and it isn't in.
    var wantsList: Bool { sport != nil && range != .start && found == nil }

    /// A day the date row can hold: from the first shared to the one before the start.
    func clamped(_ day: String, cal: JSCalendar) -> String {
        let last = CheckinModel(cal: cal).addDays(start, -1) ?? start
        return Analytics.precedes(last, day) ? last : HealthPast.later(day, first ?? last)
    }

    // MARK: The cards (§3.3)

    /// `start` alone when nothing earlier is shared.
    public func cards(today: String, cal: JSCalendar) -> [HealthPastCard] {
        let isNew = was == nil
        var out = [HealthPastCard(range: .start, firstDay: start, isDefault: isNew && sport != nil)]
        guard let first, Analytics.precedes(first, start) else { return out }
        let year = HealthPast.later(HealthHistory.standard(today: today, cal: cal).firstDay, first)
        if Analytics.precedes(year, start) { out.append(HealthPastCard(range: .year, firstDay: year, isDefault: isNew && sport == nil)) }
        if Analytics.precedes(first, out[out.count - 1].firstDay) { out.append(HealthPastCard(range: .all, firstDay: first)) }
        if let was, sport == nil {
            let now = HealthPast.later(was.firstDay, first)
            if !out.contains(where: { $0.firstDay == now }) { out.insert(HealthPastCard(range: .now, firstDay: now), at: 0) }
        }
        // With one earlier day there is no day to pick.
        if first != CheckinModel(cal: cal).addDays(start, -1) { out.append(HealthPastCard(range: .day, firstDay: day)) }
        return out
    }

    /// The first day of what is chosen.
    public func firstDay(today: String, cal: JSCalendar) -> String {
        cards(today: today, cal: cal).first { $0.range == range }?.firstDay ?? start
    }

    // MARK: The list (§3.4)

    /// Those of the chosen days, newest first; `start`: none.
    public func listed(today: String, cal: JSCalendar) -> [HealthPastWorkout] {
        guard range != .start, let found else { return [] }
        let first = firstDay(today: today, cal: cal)
        return found.filter { !Analytics.precedes($0.date, first) && Analytics.precedes($0.date, start) }
    }

    public func isTicked(_ w: HealthPastWorkout) -> Bool {
        w.canTick && (ticks[w.rkey] ?? was.map { $0.picked.contains(w.rkey) } ?? true)
    }

    /// Listed, ticked and not brought in before.
    public func added(today: String, cal: JSCalendar) -> [HealthPastWorkout] {
        listed(today: today, cal: cal).filter { isTicked($0) && was?.picked.contains($0.rkey) != true }
    }

    /// Every earlier workout that would be here, by rkey.
    private func picks(today: String, cal: JSCalendar) -> Set<String> {
        guard range != .start else { return was?.stored ?? [] }
        var out = was?.picked ?? []
        for w in listed(today: today, cal: cal) where w.canTick {
            if isTicked(w) { out.insert(w.rkey) } else { out.remove(w.rkey) }
        }
        return out
    }

    // MARK: What it comes to

    /// How many show only here and won't any more; 0 on a first link.
    public func leaving(today: String, cal: JSCalendar) -> Int {
        guard let was, let choice = choice(today: today, cal: cal) else { return 0 }
        switch choice {
        case .workouts(let picked):
            // One that was copied and deleted in the app isn't here to leave.
            return was.picked.subtracting(picked).subtracting((found ?? []).filter { !$0.canTick }.map(\.rkey)).count
        case .days:
            let first = firstDay(today: today, cal: cal)
            return was.shownDays.count { Analytics.precedes($0, first) }
        }
    }

    /// How many copies are from before what is chosen, when that is narrower
    /// than it was; else 0.
    public func staying(today: String, cal: JSCalendar) -> Int {
        guard let was else { return 0 }
        guard sport == nil else { return range == .start ? was.stored.count : 0 }
        let first = firstDay(today: today, cal: cal)
        guard Analytics.precedes(shared(was.firstDay), first) else { return 0 }
        return was.copiedDays.count { Analytics.precedes($0, first) }
    }

    /// nil: neither the range nor a tick is different.
    public func choice(today: String, cal: JSCalendar) -> HealthPastChoice? {
        if was != nil, first == nil { return nil }
        if sport != nil {
            let picked = picks(today: today, cal: cal)
            return picked == was?.picked ? nil : .workouts(picked)
        }
        let history: HealthHistory
        switch range {
        case .now: return nil
        case .start: history = .from(start)
        // Its own first day rather than the first shared: a day shared later
        // comes in by itself.
        case .year: history = .standard(today: today, cal: cal)
        case .all: history = .all
        case .day: history = .from(day)
        }
        if let was, shared(was.firstDay) == shared(history.firstDay) { return nil }
        return .days(history)
    }

    /// A range's first day as Apple Health shares it.
    private func shared(_ day: String) -> String { HealthPast.later(day, first ?? start) }

    /// What the box is about: earlier days, or the workouts now chosen, that
    /// `consent` doesn't cover.
    public func uncovered(by consent: CopyConsent, today: String, cal: JSCalendar) -> (from: String, picked: Set<String>)? {
        guard range != .start else { return nil }
        let past = consent.copyPast ? consent.pastFrom : nil
        /// Is this day of its past agreed to already, or of its future?
        func isCovered(_ day: String) -> Bool {
            !Analytics.precedes(day, consent.from) || past.map { !Analytics.precedes(day, $0) } ?? false
        }
        guard sport != nil else {
            let first = firstDay(today: today, cal: cal)
            return isCovered(first) ? nil : (first, [])
        }
        let chosen = picks(today: today, cal: cal).subtracting(was?.stored ?? []).subtracting(consent.picked ?? [])
        let asked = (found ?? []).filter { $0.canTick && chosen.contains($0.rkey) && !isCovered($0.date) }
        guard let first = asked.map(\.date).min(by: Analytics.precedes) else { return nil }
        return (first, Set(asked.map(\.rkey)))
    }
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

/// What a tracker holds of Apple Health's from before the day new figures are
/// copied from (§1.4): what its section says is copied in goes back that far.
public struct HealthPastCopies: Sendable, Hashable {
    public var firstDay: String
    /// Entries: days, sessions or workouts.
    public var count: Int

    public init(firstDay: String, count: Int) {
        self.firstDay = firstDay
        self.count = count
    }

    /// - Parameter days: every copy's. nil when none is from before `since`.
    public init?(_ days: some Sequence<String>, before since: String) {
        let earlier = days.filter { Analytics.precedes($0, since) }
        guard let first = earlier.min(by: Analytics.precedes) else { return nil }
        self.init(firstDay: first, count: earlier.count)
    }
}

/// The rules of the past that the store goes by.
public enum HealthPast {
    /// The later of two days.
    static func later(_ a: String, _ b: String) -> String { Analytics.precedes(a, b) ? b : a }

    // MARK: The window (§3.2)

    /// What an entry's range is: its own, or the year up to the day this device
    /// asked Apple Health, which is what a version that never asked had read
    /// (§2.2).
    public static func history(of entry: HealthDeviceEntry, linkedAt: String?, today: String, cal: JSCalendar) -> HealthHistory {
        if let history = entry.history { return history }
        let asked = [entry.receipt?.requestedAt, linkedAt].lazy.compactMap { JSDate.parse($0, cal: cal) }.first.map(cal.dayKey)
        return .standard(today: asked ?? today, cal: cal)
    }

    /// The first day a tracker of days or sessions shows: its range's, or an
    /// earlier one still to be copied, and never one Apple Health doesn't share.
    public static func windowFirst(_ history: HealthHistory, consent: CopyConsent?, limitedFrom: String?) -> String {
        var first = history.firstDay
        if let consent, consent.copyPast, consent.pastCopiedAt == nil, let past = consent.pastFrom, Analytics.precedes(past, first) { first = past }
        return limitedFrom.map { later(first, $0) } ?? first
    }

    // MARK: Reading (§3.5)

    /// The longest a slice is, and how far back a change is read at once.
    static let sliceDays = 365

    /// The days to read next, oldest first: at most a year of them, up to where
    /// the reading has come. nil: it is all read.
    public static func slice(first: String, readFrom: String?, today: String, cal: JSCalendar) -> [String]? {
        guard let last = next(readFrom, today: today, cal: cal), let lastDay = CheckinModel.number(ofDay: last),
              let firstDay = CheckinModel.number(ofDay: first), firstDay <= lastDay else { return nil }
        return (max(firstDay, lastDay - sliceDays + 1) ... lastDay).map(CheckinModel.text(ofDay:))
    }

    /// How far back every day has been read once `days` are; nil when they
    /// don't go on from where it had come.
    public static func reached(_ days: Set<String>, readFrom: String?, today: String, cal: JSCalendar) -> String? {
        guard let last = next(readFrom, today: today, cal: cal), var day = CheckinModel.number(ofDay: last), days.contains(last) else { return nil }
        while days.contains(CheckinModel.text(ofDay: day - 1)) { day -= 1 }
        return CheckinModel.text(ofDay: day)
    }

    /// The day the reading goes on from, downwards.
    private static func next(_ readFrom: String?, today: String, cal: JSCalendar) -> String? {
        guard let readFrom, !Analytics.precedes(today, readFrom) else { return today }
        return CheckinModel(cal: cal).addDays(readFrom, -1)
    }

    /// Days a change named: those to read now, and `readFrom` as the older ones
    /// leave it.
    public static func named(_ days: Set<String>, readFrom: String?, today: String, cal: JSCalendar) -> (now: Set<String>, readFrom: String?) {
        let model = CheckinModel(cal: cal), year = model.addDays(today, Double(1 - sliceDays)) ?? today
        let now = days.filter { !Analytics.precedes($0, year) }
        guard let readFrom, let newest = days.subtracting(now).max(by: Analytics.precedes), !Analytics.precedes(newest, readFrom)
        else { return (now, readFrom) }
        return (now, model.addDays(newest, 1) ?? readFrom)
    }

    // MARK: The consent (§4)

    /// What a consent becomes when the range or the ticks do: never more. One
    /// that covers nothing outside them stays word for word.
    public static func cut(_ consent: CopyConsent, to choice: HealthPastChoice) -> CopyConsent {
        var out = consent
        switch choice {
        case .days(let history):
            guard consent.copyPast, let past = consent.pastFrom, Analytics.precedes(past, history.firstDay) else { return consent }
            out.pastDone = done(consent)
            out.pastFrom = history.firstDay
            if !Analytics.precedes(history.firstDay, consent.from) {
                out.copyPast = false
                out.pastFrom = nil
            }
        case .workouts(let picked):
            out.picked = consent.picked.map { $0.intersection(picked) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        return out
    }

    /// The box, ticked: the same agreement for days from `from` on, or for a
    /// workout tracker's `picked` too.
    public static func renewed(_ consent: CopyConsent, from: String, picked: Set<String>, confirmedAt: String) -> CopyConsent {
        var out = consent
        out.confirmedAt = confirmedAt
        out.pastDone = done(consent)
        out.pastCopiedAt = nil
        if consent.sport == nil {
            out.copyPast = true
            out.pastFrom = from
        } else if !picked.isEmpty {
            out.picked = (consent.picked ?? []).union(picked)
        }
        return out
    }

    /// Its past stopped: what is copied stays agreed.
    public static func stopped(_ consent: CopyConsent, stored: Set<String>) -> CopyConsent {
        var out = consent
        out.pastDone = done(consent)
        out.copyPast = false
        out.pastFrom = nil
        out.picked = consent.picked.map { $0.intersection(stored) }.flatMap { $0.isEmpty ? nil : $0 }
        return out
    }

    /// Queued copies of these days were taken out unsent, so they and all
    /// before them are still to do (§4.5).
    public static func unsent(_ consent: CopyConsent, _ days: some Sequence<String>, cal: JSCalendar) -> CopyConsent {
        guard let done = consent.pastDone, let newest = days.max(by: Analytics.precedes), !Analytics.precedes(newest, done),
              let after = CheckinModel(cal: cal).addDays(newest, 1) else { return consent }
        var out = consent
        out.pastDone = after
        return out
    }

    /// `pastDone`, which a receipt from before it was kept says by having
    /// finished. A workout's copies are remembered by key instead.
    private static func done(_ consent: CopyConsent) -> String? {
        guard consent.sport == nil, consent.pastDone == nil, consent.pastCopiedAt != nil else { return consent.pastDone }
        return consent.pastFrom
    }

    /// The newest rows still to copy, newest first: `limit` of them and what is
    /// left of the last one's day, so that no day is ever left half done.
    ///
    /// - Parameters:
    ///   - held: the rkeys the tracker has, or had.
    ///   - day: only days before it.
    ///   - agrees: may a copy of this day, under this rkey, be made?
    public static func toCopy(_ shown: [EntryRef], held: Set<String>, before day: String, limit: Int,
                              agrees: (_ day: String, _ rkey: String) -> Bool) -> [EntryRef] {
        guard limit > 0 else { return [] }
        let rows = shown.filter { row in
            guard let date = row.value["date"]?.stringValue else { return false }
            return Analytics.precedes(date, day) && !held.contains(row.rkey) && agrees(date, row.rkey)
        }.inEntryOrder().reversed()
        guard let last = rows.prefix(limit).last?.value["date"] else { return [] }
        return Array(rows.prefix(limit)) + rows.dropFirst(limit).prefix { $0.value["date"] == last }
    }
}
