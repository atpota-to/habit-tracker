// The next check-in in the few words the shell has room for: the sidebar's
// "6 to go", Home's Space key, a widget (docs/ios/port/11-screens-home-checkin.md
// §2.3, §16; `src/hooks/useNextCheckin.js#nextCheckinSummary`).

import Foundation

public struct NextCheckin: Sendable, Hashable {
    public var checkin: CheckinDef
    public var next: SlotState
    /// "Evening check-in".
    public var name: String
    /// "6 to go", "Next at 20:30", "Not yet" or "One is waiting".
    public var text: String
    /// "20:30", where `text` names it.
    public var time: String?
    public var toGo: Int
    public var total: Int

    /// Nil when there is nothing to start.
    ///
    /// - Parameters:
    ///   - checkins: the setup, with its pause.
    ///   - records: the occurrences, with last night's let go read as finished
    ///     (`HomeLetGo.withLetGo`), so it never offers one back.
    ///   - health: `HealthDeviceStore`'s entries, by tracker URI: one that
    ///     fills in here is never asked.
    ///   - later: the trackers put off, for a check-in on a day.
    public static func summary(_ checkins: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord],
                               trackers: [TrackerRef], health: [String: HealthDeviceEntry],
                               entriesByTracker: [String: [EntryRef]], now: Date, cal: JSCalendar,
                               later: (_ id: String, _ date: String) -> [String] = { _, _ in [] }) -> NextCheckin? {
        var reader = NextCheckinReader(checkins, devices: devices, records: records, now: now, cal: cal)
        return withoutActuallyEscaping(later) { later in
            reader.next(at: now, NextCheckinReader.Asked(trackers, health: health, entriesByTracker: entriesByTracker, later: later))
        }
    }

    /// The times after `now` at which `summary` may say something else with
    /// nothing more logged, soonest first: an occurrence opens, reads as due or
    /// closes, a day begins, a pause ends. A widget is drawn again at them.
    ///
    /// - Parameter days: how far ahead; a week holds every day a schedule names.
    public static func changes(_ checkins: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date,
                               days: Int = 7, cal: JSCalendar) -> [Date] {
        var reader = NextCheckinReader(checkins, devices: devices, records: records, now: now, cal: cal)
        return reader.changes(after: now, days: days)
    }
}

/// The next check-in at any number of moments from a day on: what they share,
/// the setup and the occurrences first of all, is read once.
struct NextCheckinReader {
    /// What a check-in can ask, and what has been logged of it.
    struct Asked {
        let trackers: [String: TrackerRef]
        let hasEntry: (_ uri: String, _ date: String) -> Bool
        let later: (_ id: String, _ date: String) -> [String]
    }

    private struct Place: Hashable {
        var checkin: Int
        var day: Int
        var slot: Int
    }

    private let model: CheckinModel
    private let checkins: CheckinsValue
    /// Each check-in with a valid id, in the setup's order.
    private var ahead: [CheckinDays]
    /// How far along each occurrence asked about is, which no moment changes.
    private var progress: [Place: QueueProgress] = [:]

    /// - Parameter now: the first of the moments. Nothing looks further back
    ///   than its last night's week.
    init(_ checkins: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date, cal: JSCalendar) {
        let model = CheckinModel(cal: cal), options = CheckinOptions(pausedUntil: checkins.pausedUntil, pauses: checkins.pauses)
        self.model = model
        self.checkins = checkins
        let read = model.occurrences(in: records, since: Self.since(now, cal: cal))
        ahead = (checkins.checkins ?? []).compactMap { checkin in
            guard let id = checkin.id, isValidCheckinId(id) else { return nil }
            return CheckinDays(model, checkin, id, devices?[id], read[id] ?? [], options)
        }
    }

    /// The first day that matters to what is next at `now` or after it.
    static func since(_ now: Date, cal: JSCalendar) -> String {
        CheckinModel.number(ofDay: cal.dayKey(now)).map(CheckinModel.earliest) ?? ""
    }

    /// `NextCheckin.summary` at a moment.
    mutating func next(at now: Date, _ asked: Asked) -> NextCheckin? {
        guard let today = CheckinModel.number(ofDay: model.dayKey(now)) else { return nil }
        let t = JSEpoch.ms(now)
        var top: (index: Int, found: CheckinDays.Found)?
        for i in ahead.indices {
            guard let found = ahead[i].next(at: t, today: today), top.map({ found.comes(before: $0.found) }) ?? true else { continue }
            top = (i, found)
        }
        guard let top else { return nil }
        let checkin = ahead[top.index].checkin, id = ahead[top.index].id
        var next = ahead[top.index].slot(top.found)
        next.rank = top.found.rank
        let place = Place(checkin: top.index, day: top.found.day, slot: top.found.index), day = next.slot.date
        let progress = progress[place] ?? CheckinModel.progress(
            model.standing(checkin, next.occurrence, asked.trackers, day, hasEntry: asked.hasEntry), asked.later(id, day ?? ""))
        self.progress[place] = progress
        guard progress.toGo > 0 else { return nil }
        var text = "\(progress.toGo) to go", time: String?
        if next.state == .upcoming, !model.dueSoon(checkin, next, now: now) {
            time = model.hhmm(next.slot.at)
            text = time.map { "Next at \($0)" } ?? "Not yet"
        } else if next.state == .waiting {
            text = "One is waiting"
        }
        let own = checkin.name.flatMap { $0.isEmpty ? nil : $0 }
        return NextCheckin(checkin: checkin, next: next, name: "\(own ?? "Your") check-in", text: text, time: time,
                           toGo: progress.toGo, total: progress.total)
    }

    /// `NextCheckin.changes`.
    mutating func changes(after now: Date, days: Int = 7) -> [Date] {
        guard let today = CheckinModel.number(ofDay: model.dayKey(now)) else { return [] }
        var out: Set<Date> = []
        // Last night's is open into today.
        for day in today - 1 ... today + days {
            out.insert(model.midnight(day))
            for i in ahead.indices {
                for (at, closes) in ahead[i].times(day) {
                    out.insert(closes)
                    guard let at else { continue }
                    out.formUnion([at, at.addingTimeInterval(-CheckinModel.soonMinutes * 60)])
                }
            }
        }
        let paused = (checkins.pauses ?? []) + (checkins.checkins ?? []).flatMap { $0.pauses ?? [] }
        for said in [checkins.pausedUntil] + paused.flatMap({ [$0.start, $0.end] }) {
            if let at = JSDate.parse(said, cal: model.cal) { out.insert(at) }
        }
        let end = model.midnight(today + days)
        return out.filter { $0 > now && $0 <= end }.sorted()
    }
}

extension NextCheckinReader.Asked {
    /// - Parameter health: one that fills in here is never asked.
    init(_ trackers: [TrackerRef], health: [String: HealthDeviceEntry], entriesByTracker: [String: [EntryRef]],
         later: @escaping (_ id: String, _ date: String) -> [String]) {
        self.init(trackers: CheckinModel.byUri(CheckinModel.askable(trackers, health: health)), hasEntry: { uri, date in
            entriesByTracker[uri]?.contains { $0.value["date"]?.stringValue.map { JSText.utf8Equal($0, date) } ?? false } ?? false
        }, later: later)
    }
}

public extension CheckinModel {
    /// `SOON_MINUTES`.
    static let soonMinutes = 60.0

    /// `homeModel.js#dueSoon`: whether an upcoming occurrence reads as due now,
    /// which a set time within the hour does and a random moment never does.
    /// Home's hero and the sidebar ask the same question
    /// (05-utils-trackers.md §2.10.1).
    func dueSoon(_ checkin: CheckinDef?, _ next: SlotState?, now: Date) -> Bool {
        guard let next, next.state == .upcoming, let at = next.slot.at, Self.normalizeSchedule(checkin?.schedule).kind != .random else { return false }
        return next.slot.date == dayKey(now) && at.timeIntervalSince(now) / 60 <= Self.soonMinutes
    }
}
