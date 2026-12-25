// Home's check-ins at a moment (docs/ios/port/05-utils-trackers.md §2.10.2 to
// §2.10.4; `src/utils/homeModel.js#homeCheckins`; vectors §5.8): the one due
// soonest as the hero, the others with something to answer now as rows, last
// night's leftovers as cards, and which trackers a check-in will still ask
// today.
//
// "Let it go" changes only which check-in comes first: streaks and last
// night's card read the real records (`HomeLetGo`).

import Foundation

public enum CheckinHeroState: String, Sendable, Hashable, CaseIterable {
    case due
    /// Last night's, open until noon.
    case catchup
    /// A random moment has come.
    case waiting
    /// Some of the day's or the week's are done.
    case partial
    /// Nothing to answer yet.
    case upcoming
    case anytime
}

/// A tracker the hero lists, in the order it will ask.
public struct HomeQueueChip: Sendable, Hashable, Identifiable {
    /// The tracker's URI.
    public var id: String
    public var name: String
    public var color: TrackerLabel

    public init(id: String, name: String, color: TrackerLabel) {
        self.id = id
        self.name = name
        self.color = color
    }
}

/// One check-in as Home shows it now.
public struct DescribedCheckin: Sendable, Hashable, Identifiable {
    public var id: String
    public var checkin: CheckinDef
    /// "Evening check-in".
    public var name: String
    public var kind: ScheduleKind
    public var state: CheckinHeroState
    /// It can take the hero: there is something to answer now.
    public var actionable: Bool
    /// Upcoming, but within the hour.
    public var soon = false
    public var catchUp = false
    /// It asks about today; an anytime one never says so.
    public var today = false
    /// The day it is about.
    public var date: String
    public var n: Int?
    public var rkey: String?
    /// When it asks, or asked.
    public var at: Date?
    /// Moments waiting for a random one, else trackers to go.
    public var remaining = 0
    /// Slots for a count or a random one, else trackers.
    public var done = 0
    public var total = 0
    public var toGo = 0
    /// Its big line, where that isn't the count: "Next at 20:30".
    public var headline: String?
    public var line = ""
    /// The line where there is room for more.
    public var lineDesktop = ""
    /// "Continue" or "Start"; nil leaves it to the hero.
    public var startLabel: String?
    public var startable: Bool
    /// The line under its name as a row.
    public var subtitle: String
    public var queue: [HomeQueueChip] = []
    /// The trackers it will still ask, as URIs.
    public var pending: [String] = []
    /// "23-day streak", "" for none; only on the one that leads the page.
    public var streak = ""
    /// The last finished occurrence, which the streak opens.
    public var streakRkey: String?
}

/// Last night's leftovers from one check-in, a card until noon.
public struct CatchUpCardModel: Sendable, Hashable, Identifiable {
    /// The occurrence's key for Let it go (`HomeLetGo.letGoKey`).
    public var key: String
    /// The check-in's id.
    public var checkinId: String
    /// "Evening check-in".
    public var name: String
    public var date: String
    public var n: Int?
    public var rkey: String?
    public var reason: CatchUpReason
    /// "3 left from last night".
    public var title: String
    /// "Garden log is open until noon, and will be dated Sunday."
    public var text: String
    /// The first leftover's.
    public var color: TrackerLabel
    public var uris: [String]
    public var names: [String]

    public var id: String { key }
}

/// Before noon, the check-in finished last night.
public struct LastNight: Sendable, Hashable, Identifiable {
    /// The check-in's id.
    public var id: String
    public var date: String
    public var n: Int
    public var rkey: String
    public var title: String
    /// "Evening check-in · 5 answered · 21:14".
    public var subtitle: String
}

/// Everything Home says about check-ins.
public struct HomeCheckins: Sendable, Hashable {
    /// Any set up at all.
    public var hasCheckins = false
    public var hero: DescribedCheckin?
    /// With nothing to answer now, the next one.
    public var upcoming: DescribedCheckin?
    public var others: [DescribedCheckin] = []
    public var catchUps: [CatchUpCardModel] = []
    public var lastNight: LastNight?
    /// The trackers still to come today, as URIs.
    public var pending: Set<String> = []
    /// When each is asked; nil for no set time.
    public var pendingAt: [String: Date?] = [:]
    /// "tonight" when all of it comes in the evening, else "today".
    public var pendingWord = "tonight"
    public var allPaused = false

    public init() {}
}

public extension HomeModel {
    /// `hasCheckins(config)`.
    static func hasCheckins(_ config: CheckinsValue?) -> Bool { !list(config).isEmpty }

    /// `homeCheckins(input)`.
    ///
    /// - Parameters:
    ///   - devices: this device's times, window and reminder for each check-in.
    ///   - health: `HealthDeviceStore`'s entries, by tracker URI: one that
    ///     fills in here is never asked.
    ///   - laterFor: what this device put off till later, for a check-in on a
    ///     day.
    ///   - letGo: the occurrences this device let go (`HomeLetGo.letGoKey`).
    ///   - remindersLive: reminders can reach this device now; without it no
    ///     words promise one.
    static func homeCheckins(_ config: CheckinsValue?, devices: CheckinDeviceLookup? = nil, records: [OccurrenceRecord] = [],
                             trackers: [TrackerRef] = [], health: [String: HealthDeviceEntry], entriesByTracker: [String: [EntryRef]] = [:],
                             laterFor: @escaping @Sendable (_ id: String, _ date: String) -> [String] = { _, _ in [] },
                             letGo: Set<String> = [], remindersLive: Bool = true, now: Date, cal: JSCalendar) -> HomeCheckins {
        let list = list(config)
        guard !list.isEmpty else { return HomeCheckins() }
        let model = CheckinModel(cal: cal), recent = model.recent(records, now: now)
        return CheckinReader(list: list, opts: CheckinOptions(pausedUntil: config?.pausedUntil, pauses: config?.pauses), devices: devices,
                             records: records, recent: recent, ranking: HomeLetGo.withLetGo(recent, letGo: letGo, now: now, cal: cal),
                             trackers: CheckinModel.byUri(CheckinModel.askable(trackers, health: health)), entriesByTracker: entriesByTracker,
                             laterFor: HomeLetGo.laterWithLetGo(laterFor, letGo: letGo), letGo: letGo, remindersLive: remindersLive,
                             now: now, model: model).home()
    }

    /// `lastFinishedRkey(records, checkinId)`: a check-in's newest finished
    /// occurrence.
    static func lastFinishedRkey(_ records: [OccurrenceRecord], _ checkinId: String, cal: JSCalendar) -> String? {
        let model = CheckinModel(cal: cal)
        var best: ReadOccurrence?
        // The newest are the store's last: read from there, hardly any other is
        // read whole.
        for r in records.reversed() {
            guard let at = CheckinModel.place(r), JSText.utf8Equal(at.id, checkinId) else { continue }
            if let b = best, !(Analytics.precedes(b.date, at.date) || at.date == b.date && at.n > b.n) { continue }
            if let o = model.readOccurrence(r), o.finished { best = o }
        }
        return best?.rkey
    }

    /// `whenAsked(pendingAt, uri)`: "Tonight" for a tracker asked in the
    /// evening, "Today" for any other still to come, "" for the rest.
    static func whenAsked(_ pendingAt: [String: Date?], _ uri: String, cal: JSCalendar) -> String {
        guard let at = pendingAt[uri] else { return "" }
        return at.map { minutes($0, cal) >= eveningMinutes } ?? false ? "Tonight" : "Today"
    }
}

// MARK: - Reading them

private struct CheckinReader {
    let list: [CheckinDef]
    let opts: CheckinOptions
    let devices: CheckinDeviceLookup?
    /// The real records, for the streak.
    let records: [OccurrenceRecord]
    /// Last night's, this week's and today's.
    let recent: [OccurrenceRecord]
    /// The same with the let go ones read as finished.
    let ranking: [OccurrenceRecord]
    let trackers: [String: TrackerRef]
    let entriesByTracker: [String: [EntryRef]]
    let laterFor: @Sendable (String, String) -> [String]
    let letGo: Set<String>
    let remindersLive: Bool
    let now: Date
    let model: CheckinModel

    var cal: JSCalendar { model.cal }

    func queue(_ c: CheckinDef, _ record: OccurrenceRecord?, _ day: String) -> [QueueItem] {
        model.queueFor(c, occurrence: record, trackers: trackers, entriesByTracker: entriesByTracker, later: laterFor(c.id ?? "", day), day: day)
    }

    func progress(_ c: CheckinDef, _ record: OccurrenceRecord?, _ day: String) -> QueueProgress {
        model.progressFor(c, occurrence: record, trackers: trackers, entriesByTracker: entriesByTracker, later: laterFor(c.id ?? "", day), day: day)
    }

    // MARK: The page

    func home() -> HomeCheckins {
        let today = model.dayKey(now)
        let ranked = model.rankCheckins(list, devices: devices, records: ranking, now: now, opts: opts)
        let described = ranked.compactMap { describe($0, today) }
        var out = HomeCheckins()
        out.hasCheckins = true
        let hero = described.firstIndex(where: \.actionable)
        let lead = hero ?? described.firstIndex { $0.state == .upcoming }
        // Rows: what can be answered now, and the anytime ones. One later today
        // stays off the page, but its trackers are still to come; last night's
        // are cards.
        func isRow(_ d: DescribedCheckin) -> Bool { !d.catchUp && (d.actionable || d.state == .anytime) }
        let rest = described.indices.filter { $0 != lead }
        let others = rest.filter { isRow(described[$0]) }
        let laterToday = rest.filter { !isRow(described[$0]) && described[$0].state == .upcoming && described[$0].today }
        out.others = others.map { described[$0] }
        if let lead {
            var d = described[lead]
            var streakOpts = opts
            streakOpts.device = devices?[d.id]
            d.streak = HomeModel.streakText(model.streak(d.checkin, records: records, now: now, opts: streakOpts))
            d.streakRkey = d.streak.isEmpty ? nil : HomeModel.lastFinishedRkey(records, d.id, cal: cal)
            if hero == nil { out.upcoming = d } else { out.hero = d }
        }
        stillToCome((lead.map { [$0] } ?? []) + others + laterToday, described, ranked, today, &out)
        out.catchUps = catchUps(hero: out.hero, today)
        out.lastNight = lastNight(today)
        out.allPaused = list.allSatisfy { model.isPaused($0, now: now, pausedUntil: opts.pausedUntil) }
        return out
    }

    /// The trackers a check-in will still ask today: every one's but last
    /// night's, whose answers are dated yesterday. A check-in whose place in
    /// the order went to last night's still asks today too.
    private func stillToCome(_ shown: [Int], _ described: [DescribedCheckin], _ ranked: [RankedCheckin], _ today: String,
                             _ out: inout HomeCheckins) {
        var early = false
        func add(_ uris: [String], _ at: Date?, to out: inout HomeCheckins) {
            for uri in uris where out.pending.insert(uri).inserted { out.pendingAt[uri] = .some(at) }
            if at.map({ HomeModel.minutes($0, cal) < HomeModel.eveningMinutes }) ?? true { early = true }
        }
        for d in shown.lazy.map({ described[$0] }) where d.today && !d.catchUp && d.state != .anytime { add(d.pending, d.at, to: &out) }
        for r in ranked {
            guard let next = r.next, next.catchUp || next.rank == CheckinModel.catchUpRank,
                  CheckinModel.normalizeSchedule(r.checkin.schedule).kind != .anytime else { continue }
            let states = model.occurrenceStates(r.checkin, device: r.checkin.id.flatMap { devices?[$0] }, records: ranking, day: today, now: now,
                                                opts: opts)
            for o in states {
                switch o.state {
                case .upcoming, .due, .waiting, .open, .inProgress: break
                default: continue
                }
                if let date = o.slot.date, date != today { continue }
                let queue = queue(r.checkin, o.record, today)
                if !queue.isEmpty { add(queue.map(\.uri), o.slot.at, to: &out) }
            }
        }
        out.pendingWord = early ? "today" : "tonight"
    }

    /// Last night's leftovers, unless the hero is that very occurrence.
    private func catchUps(hero: DescribedCheckin?, _ today: String) -> [CatchUpCardModel] {
        let yesterday = model.addDays(today, -1) ?? ""
        return list.compactMap { c in
            let id = c.id ?? ""
            var opts = opts
            opts.later = laterFor(id, yesterday)
            guard let cu = model.catchUpFor(c, device: devices?[id], records: ranking, now: now, opts: opts) else { return nil }
            if let hero, hero.catchUp, JSText.utf8Equal(hero.id, id), hero.date == cu.date { return nil }
            let slot = cu.occurrence.slot
            let key = HomeLetGo.letGoKey(id, cu.date, slot.n ?? 0)
            if cu.reason == .unfinished, letGo.contains(key) { return nil }
            let queue = queue(c, cu.occurrence.record, cu.date)
            let byUri = Dictionary(queue.map { ($0.uri, $0.tracker) }, uniquingKeysWith: { _, last in last })
            let uris = cu.reason == .later ? cu.later.filter { byUri[$0] != nil } : queue.map(\.uri)
            guard let first = uris.first else { return nil }
            let names = uris.map { HomeModel.name(byUri[$0]) }, n = uris.count
            let title = HomeModel.checkinTitle(c)
            let subject = n <= 3 ? HomeModel.listWords(names) : title
            let until = HomeModel.untilWords(cu.until, cal), day = HomeModel.weekdayOf(cu.date, cal: cal)
            return CatchUpCardModel(
                key: key, checkinId: id, name: title, date: cu.date, n: slot.n, rkey: slot.rkey, reason: cu.reason,
                title: n == 1 ? "One left from last night" : "\(n) left from last night",
                text: "\(subject) \(n == 1 || n > 3 ? "is" : "are") open until \(until), and will be dated \(day).",
                color: TrackerLabels.colorIdOf(byUri[first]), uris: uris, names: names)
        }
    }

    /// Before noon, yesterday's check-in finished last and in the evening.
    private func lastNight(_ today: String) -> LastNight? {
        guard cal.parts(of: now).hour < 12, let yesterday = model.addDays(today, -1) else { return nil }
        var best: (o: ReadOccurrence, c: CheckinDef, ms: Double)?
        for r in recent {
            guard let o = model.readOccurrence(r), o.date == yesterday, o.finished,
                  let c = list.first(where: { $0.id.map { JSText.utf8Equal($0, o.checkin) } ?? false }),
                  let ms = JSDate.parseMs(o.finishedAt, cal: cal) else { continue }
            if best.map({ ms > $0.ms }) ?? true { best = (o, c, ms) }
        }
        guard let best, case let at = Date(timeIntervalSince1970: best.ms / 1000), HomeModel.minutes(at, cal) >= HomeModel.eveningMinutes else {
            return nil
        }
        return LastNight(id: best.o.checkin, date: best.o.date, n: best.o.n, rkey: best.o.rkey, title: "Last night",
                         subtitle: "\(HomeModel.checkinTitle(best.c)) · \(best.o.answered.count) answered · \(model.hhmm(at) ?? "")")
    }

    // MARK: One check-in

    /// `describe(r, ctx)`: nil for one with nothing to show: paused, done for
    /// the day, or nothing left to ask.
    private func describe(_ r: RankedCheckin, _ today: String) -> DescribedCheckin? {
        let c = r.checkin, id = c.id ?? "", device = devices?[id]
        let schedule = CheckinModel.normalizeSchedule(c.schedule)
        let startable = model.startTarget(c, device: device, records: ranking, now: now, opts: opts) != nil
        guard let next = r.next else {
            guard schedule.kind == .anytime, startable, !model.isPaused(c, now: now, pausedUntil: opts.pausedUntil) else { return nil }
            let progress = progress(c, nil, today)
            guard progress.total > 0 else { return nil }
            return DescribedCheckin(id: id, checkin: c, name: HomeModel.checkinTitle(c), kind: schedule.kind, state: .anytime,
                                    actionable: false, date: today, startLabel: "Start", startable: startable,
                                    subtitle: "\(HomeModel.pageCount(progress.total, "tracker", "trackers")) · start any time")
        }
        let day = next.slot.date ?? today
        let progress = progress(c, next.record, day)
        guard progress.toGo > 0 else { return nil }
        let slots = schedule.kind == .random || schedule.kind == .count
            ? model.slotProgress(c, device: device, records: ranking, day: day, now: now, opts: opts) : nil
        guard let words = words(c, next, day, today, schedule, device, progress, slots, startable) else { return nil }
        let queue = queue(c, next.record, day)
        return DescribedCheckin(
            id: id, checkin: c, name: HomeModel.checkinTitle(c), kind: schedule.kind, state: words.state, actionable: words.actionable,
            soon: words.soon, catchUp: words.state == .catchup, today: day == today, date: day, n: next.slot.n, rkey: next.slot.rkey,
            at: next.slot.at, remaining: words.state == .waiting ? max(1, slots?.waiting ?? 1) : progress.toGo,
            done: slots?.done ?? progress.done, total: slots?.total ?? progress.total, toGo: progress.toGo, headline: words.headline,
            line: words.line, lineDesktop: words.lineDesktop ?? words.line, startLabel: next.state == .inProgress ? "Continue" : nil,
            startable: startable, subtitle: words.subtitle,
            queue: queue.map { HomeQueueChip(id: $0.uri, name: HomeModel.name($0.tracker), color: TrackerLabels.colorIdOf($0.tracker)) },
            pending: queue.map(\.uri))
    }

    private struct Words {
        var state: CheckinHeroState
        var actionable = true
        var soon = false
        var headline: String?
        var line: String
        var lineDesktop: String?
        var subtitle: String
    }

    private func words(_ c: CheckinDef, _ next: SlotState, _ day: String, _ today: String, _ schedule: NormalizedSchedule,
                       _ device: CheckinDevice?, _ progress: QueueProgress, _ slots: SlotProgress?, _ startable: Bool) -> Words? {
        let time = HomeModel.timeWords(progress.seconds), clock = model.hhmm(next.slot.at)
        let due = Words(state: .due, line: time, subtitle: "\(progress.toGo) to go")
        switch next.state {
        case .inProgress, .due:
            guard next.catchUp || next.rank == CheckinModel.catchUpRank else { return due }
            return Words(state: .catchup,
                         line: "Open until \(HomeModel.untilWords(next.closesAt, cal)), and dated \(HomeModel.weekdayOf(day, cal: cal)).",
                         subtitle: "Left from last night")
        case .waiting:
            let waiting = slots?.waiting ?? 0
            return Words(state: .waiting, line: clock.map { "A moment came at \($0). \(time)." } ?? "\(time).",
                         subtitle: waiting > 1 ? "\(waiting) are waiting" : "One is waiting")
        case .open:
            // A set time this device has no time for: due all day.
            guard schedule.kind == .count else { return due }
            let period = schedule.isWeekly ? "this week" : "today"
            let done = "\(slots?.done ?? 0) of \(slots?.total ?? 0) \(period)"
            return Words(state: .partial, headline: done, line: "\(time). Any time \(period).", subtitle: done)
        case .upcoming:
            let isToday = next.slot.date == today
            // Only then may the words say this device reminds you.
            let reminds = HomeModel.remindsHere(c, device: device, live: remindersLive)
            let tomorrow = next.slot.date == model.addDays(today, 1)
            if schedule.kind == .random {
                let (from, to) = HomeModel.randomStretch(device?.window, count: schedule.count, k: next.slot.slot)
                let between = "between \(from) and \(to)"
                if isToday, let slots, slots.done > 0 {
                    return Words(state: .partial,
                                 line: reminds ? "This device reminds you next \(between), or answer now."
                                     : "The next moment comes \(between), or answer now.",
                                 subtitle: "\(slots.done) of \(slots.total) today")
                }
                let line = switch (reminds, isToday) {
                case (true, true): "This device reminds you \(between), or answer now."
                case (true, false): "This device reminds you \(between)."
                case (false, true): "The first moment comes \(between), or answer now."
                case (false, false): "Between \(from) and \(to)."
                }
                return Words(state: .upcoming, actionable: false,
                             headline: isToday ? "Later today" : tomorrow ? "Tomorrow" : HomeModel.weekdayOf(next.slot.date, cal: cal),
                             line: line, subtitle: "Between \(from) and \(to)")
            }
            if model.dueSoon(c, next, now: now), let clock {
                return Words(state: .due, soon: true, line: time, lineDesktop: "\(time). It asks at \(clock), or start now.",
                             subtitle: "At \(clock) · \(progress.toGo) to go")
            }
            let headline = if isToday {
                clock.map { "Next at \($0)" } ?? "Later today"
            } else {
                [tomorrow ? "Tomorrow" : HomeModel.weekdayOf(next.slot.date, cal: cal), clock].compactMap { $0 }.joined(separator: " at ")
            }
            let early = isToday && startable
            let tail = reminds ? (early ? " This device will remind you, or start it early." : " This device will remind you.")
                : early ? " You can start it early." : ""
            let lower = time.prefix(1).lowercased() + time.dropFirst()
            // A weekly count's day is unset, so there is nothing to name.
            return Words(state: .upcoming, actionable: false, headline: headline.isEmpty ? nil : headline,
                         line: "\(HomeModel.pageCount(progress.toGo, "tracker", "trackers")), \(lower).\(tail)", subtitle: headline)
        default: return nil
        }
    }
}
