// One check-in's days, laid out once and asked about at any number of moments
// (docs/ios/port/04-utils-core.md §2.1; `src/utils/checkin.js`): which slots a
// day has, the record that fills each, when it opens and when it closes don't
// depend on the time, so only what a slot is just then is worked out for each
// moment. `CheckinModel`'s calls ask one of these a single time; the widgets'
// week asks it at every moment something may change (`CheckinsAhead`).

import Foundation

struct CheckinDays {
    /// A slot of a day at a moment: where it is in its day, and what the hero
    /// ranks it by.
    struct Found {
        /// Its day, as days since 1970-01-01.
        var day: Int
        /// Its place in the day's slots.
        var index: Int
        var state: OccurrenceState
        var catchUp: Bool
        var rank: Int
        /// The moment it sorts by: its time, else when it opens or closes.
        var key: Int

        /// The hero's order, whether of one check-in's slots or of several's.
        func comes(before other: Found) -> Bool { (rank, key) < (other.rank, other.key) }
    }

    /// When a slot is open, in epoch ms, and what it is then and after.
    private struct Hours {
        /// `.min` for one beyond the plan, which has a record and so never waits.
        var opens: Int
        var closes: Int
        /// A record fills it, so neither a pause nor its opening counts.
        var isAnswered: Bool
        var within: OccurrenceState
        var past: OccurrenceState
        var number: Int
        var key: Int

        func state(at t: Int, paused: Bool) -> OccurrenceState {
            if !isAnswered {
                if paused { return .paused }
                if t < opens { return .upcoming }
            }
            return t < closes ? within : past
        }
    }

    private struct Day {
        var hours: [Hours] = []
        /// The same slots in full, each to be told what it is.
        var slots: [SlotState] = []
        /// When the next day begins, in epoch ms.
        var ends: Int
    }

    let checkin: CheckinDef
    let id: String
    private let model: CheckinModel
    private let device: CheckinDevice?
    private let schedule: NormalizedSchedule
    /// Its occurrences, oldest first; those before the days asked about may be
    /// left out.
    private let mine: [ReadOccurrence]
    private let pauses: [PauseSpan]
    private let isHeld: Bool
    /// In epoch ms.
    private let pausedUntil: Double?
    private var days: [Int: Day] = [:]

    init(_ model: CheckinModel, _ checkin: CheckinDef, _ id: String, _ device: CheckinDevice?, _ mine: [ReadOccurrence], _ opts: CheckinOptions) {
        self.model = model
        self.checkin = checkin
        self.id = id
        self.device = device
        self.mine = mine
        schedule = CheckinModel.normalizeSchedule(checkin.schedule)
        pauses = model.pauseSpans(checkin.pauses) + model.pauseSpans(opts.pauses)
        isHeld = checkin.paused == true
        pausedUntil = JSDate.parseMs(opts.pausedUntil, cal: model.cal)
    }

    // MARK: Asking

    /// A day's slots (a weekly count's whole week's) at a moment, those beyond
    /// the plan last.
    mutating func states(_ day: Int, at t: Int) -> [SlotState] {
        let paused = isPaused(at: t), laid = self.day(day)
        return laid.hours.indices.map { slot(found(laid, day, $0, laid.hours[$0].state(at: t, paused: paused), t)) }
    }

    /// `nextOccurrence` at a moment of the day `today`.
    mutating func next(at t: Int, today: Int) -> Found? {
        let paused = isPaused(at: t)
        var best: Found?, number = 0
        func offer(_ found: Found, _ other: Int) {
            if let held = best, (held.rank, held.key, number) <= (found.rank, found.key, other) { return }
            (best, number) = (found, other)
        }
        if schedule.kind == .times, var last = lastNight(at: t, today: today, paused: paused) {
            last.rank = CheckinModel.catchUpRank
            offer(last, day(last.day).hours[last.index].number)
        }
        for n in schedule.kind == .random ? [today - 1, today] : [today] {
            let laid = day(n)
            for i in laid.hours.indices {
                let state = laid.hours[i].state(at: t, paused: paused)
                // A window past midnight keeps last night's late moments.
                guard state.rank != nil, n == today || state == .waiting || state == .inProgress else { continue }
                offer(found(laid, n, i, state, t), laid.hours[i].number)
            }
        }
        if best != nil || paused { return best }
        for n in today + 1 ... today + 14 {
            let laid = day(n)
            if let i = laid.hours.firstIndex(where: { $0.state(at: t, paused: false) == .upcoming }) { return found(laid, n, i, .upcoming, t) }
        }
        return nil
    }

    /// `catchUpFor` at a moment of the day `today`. `later`: yesterday's.
    mutating func catchUp(at t: Int, today: Int, later: [String]?) -> CatchUp? {
        guard schedule.kind == .times else { return nil }
        let date = CheckinModel.text(ofDay: today - 1)
        if let open = lastNight(at: t, today: today, paused: isPaused(at: t)) {
            let last = slot(open)
            return CatchUp(occurrence: last, date: date, until: last.closesAt, reason: .unfinished)
        }
        let put = CheckinModel.unique(later ?? [])
        let until = model.close(id, schedule, device, today - 1)
        guard !put.isEmpty, let done = states(today - 1, at: t).last(where: { $0.state == .done }), t < JSEpoch.ms(until) else { return nil }
        return CatchUp(occurrence: done, date: date, until: until, reason: .later, later: put)
    }

    /// The slot in full.
    mutating func slot(_ found: Found) -> SlotState {
        var out = day(found.day).slots[found.index]
        out.state = found.state
        out.catchUp = found.catchUp
        return out
    }

    /// Every time one of a day's slots opens or closes.
    mutating func times(_ day: Int) -> [(at: Date?, closes: Date)] {
        self.day(day).slots.map { ($0.slot.at, $0.closesAt) }
    }

    // MARK: Internals

    /// Yesterday's still open after its day ended: one started first, then the
    /// latest.
    private mutating func lastNight(at t: Int, today: Int, paused: Bool) -> Found? {
        let laid = day(today - 1)
        guard t >= laid.ends else { return nil }
        var best: (found: Found, order: (Int, Int))?
        for i in laid.hours.indices {
            let state = laid.hours[i].state(at: t, paused: paused)
            guard state == .due || state == .inProgress else { continue }
            let order = (state == .inProgress ? 0 : 1, -laid.hours[i].number)
            if best.map({ order < $0.order }) ?? true { best = (found(laid, today - 1, i, state, t), order) }
        }
        return best?.found
    }

    private func isPaused(at t: Int) -> Bool { isHeld || pausedUntil.map { $0 > Double(t) } ?? false }

    private func found(_ laid: Day, _ day: Int, _ index: Int, _ state: OccurrenceState, _ t: Int) -> Found {
        Found(day: day, index: index, state: state, catchUp: schedule.kind == .times && (state == .due || state == .inProgress) && t >= laid.ends,
              rank: state.rank ?? CheckinModel.noRank, key: laid.hours[index].key)
    }

    private mutating func day(_ n: Int) -> Day {
        if let known = days[n] { return known }
        let made = lay(n)
        days[n] = made
        return made
    }

    /// A day's slots merged with its records. A `times` slot closes when the
    /// day's next timed one opens, the last one with the catch-up.
    private func lay(_ day: Int) -> Day {
        let date = CheckinModel.text(ofDay: day), plan = model.plan(id, schedule, device, day)
        let dayClose = model.close(id, schedule, device, day)
        var out = Day(ends: JSEpoch.ms(model.midnight(day + 1)))
        func add(_ slot: CheckinSlot, _ o: ReadOccurrence?, opensAt: Date?, closesAt: Date, extra: Bool) {
            var filled = slot
            if let o { (filled.date, filled.n, filled.rkey) = (o.date, o.n, o.rkey) }
            let opens = opensAt.map(JSEpoch.ms), closes = JSEpoch.ms(closesAt)
            let within: OccurrenceState, past: OccurrenceState
            if let o {
                (within, past) = o.finished ? (.done, .done) : (.inProgress, .missed)
            } else {
                within = slot.at == nil ? .open : schedule.kind == .random ? .waiting : .due
                // Closed unanswered: a pause that touched its window explains it.
                past = PauseSpan.overlap(pauses, opens, closes) ? .paused : .missed
            }
            out.hours.append(Hours(opens: opens ?? .min, closes: closes, isAnswered: o != nil, within: within, past: past, number: slot.slot,
                                   key: JSEpoch.ms(slot.at ?? opensAt ?? closesAt)))
            out.slots.append(SlotState(slot: filled, record: o?.record, occurrence: o, finished: o?.finished ?? false, opensAt: opensAt,
                                       closesAt: closesAt, extra: extra, state: within))
        }

        switch schedule.kind {
        case .count, .anytime:
            // Unscheduled: records fill the slots in the order they happened.
            let first = schedule.isWeekly ? CheckinModel.monday(of: day) : day
            let period = (0 ..< (schedule.isWeekly ? 7 : 1)).map { CheckinModel.text(ofDay: first + $0) }
            let inPeriod = mine.filter { period.contains($0.date) }
            var free = CheckinModel.nextN(mine, date)
            for (i, planned) in plan.enumerated() {
                let o = i < inPeriod.count ? inPeriod[i] : nil
                var slot = planned
                if o == nil, !schedule.isWeekly {
                    slot.n = free
                    slot.rkey = occurrenceRkey(checkinId: id, date: date, n: free)
                    free = free.flatMap { $0 < CheckinModel.maxN ? $0 + 1 : nil }
                }
                add(slot, o, opensAt: model.midnight(first), closesAt: dayClose, extra: false)
            }
            for o in inPeriod.dropFirst(plan.count) {
                let slot = CheckinModel.slot(id, schedule.kind, out.slots.count + 1, date: o.date, n: o.n, period: schedule.isWeekly ? .week : .day,
                                             periodStart: period[0])
                add(slot, o, opensAt: nil, closesAt: dayClose, extra: true)
            }
        case .times, .random:
            // Slot n is record n.
            let today = mine.filter { $0.date == date }
            for (i, slot) in plan.enumerated() {
                let o = today.first { $0.n == slot.n }
                let nextTimed = plan[(i + 1)...].lazy.compactMap(\.at).first
                var closes = slot.at == nil ? dayClose : nextTimed ?? dayClose
                if let o, !o.finished { closes = startedClose(o, closes, dayClose) }
                add(slot, o, opensAt: slot.at ?? model.midnight(day), closesAt: closes, extra: false)
            }
            for o in today where !plan.contains(where: { $0.n == o.n }) {
                let slot = CheckinModel.slot(id, schedule.kind, o.n, date: date, n: o.n, period: .day, periodStart: date)
                add(slot, o, opensAt: nil, closesAt: dayClose, extra: true)
            }
        }
        return out
    }

    /// A started occurrence's close: a `times` slot's own, or
    /// `startedGraceMinutes` after it was started if later, never past the
    /// day's; a random one's is the day's.
    private func startedClose(_ o: ReadOccurrence, _ natural: Date, _ dayClose: Date) -> Date {
        guard schedule.kind == .times else { return dayClose }
        guard let began = JSDate.parseMs(o.startedAt, cal: model.cal) else { return natural }
        return min(dayClose, max(natural, JSEpoch.date(ms: Int(began) + CheckinModel.startedGraceMinutes * 60_000)))
    }
}
