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
        let model = CheckinModel(cal: cal)
        guard let top = model.soonestCheckin(checkins, devices: devices, records: records, now: now), let next = top.next else { return nil }
        let id = top.checkin.id ?? "", day = next.slot.date
        let progress = model.progressFor(top.checkin, occurrence: next.record, trackers: CheckinModel.askable(trackers, health: health),
                                         entriesByTracker: entriesByTracker, later: later(id, day ?? ""), day: day)
        guard progress.toGo > 0 else { return nil }
        var text = "\(progress.toGo) to go", time: String?
        if next.state == .upcoming, !model.dueSoon(top.checkin, next, now: now) {
            time = model.hhmm(next.slot.at)
            text = time.map { "Next at \($0)" } ?? "Not yet"
        } else if next.state == .waiting {
            text = "One is waiting"
        }
        let own = top.checkin.name.flatMap { $0.isEmpty ? nil : $0 }
        return NextCheckin(checkin: top.checkin, next: next, name: "\(own ?? "Your") check-in", text: text, time: time,
                           toGo: progress.toGo, total: progress.total)
    }

    /// The times after `now` at which `summary` may say something else with
    /// nothing more logged, soonest first: an occurrence opens, reads as due or
    /// closes, a day begins, a pause ends. A widget is drawn again at them.
    ///
    /// - Parameter days: how far ahead; a week holds every day a schedule names.
    public static func changes(_ checkins: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date,
                               days: Int = 7, cal: JSCalendar) -> [Date] {
        let model = CheckinModel(cal: cal), today = cal.dayKey(now)
        let options = CheckinOptions(pausedUntil: checkins.pausedUntil, pauses: checkins.pauses)
        var out: Set<Date> = []
        // Last night's is open into today.
        for ahead in -1 ... days {
            guard let day = model.addDays(today, Double(ahead)) else { continue }
            if let begins = model.parseDay(day) { out.insert(begins) }
            for checkin in checkins.checkins ?? [] {
                let device = checkin.id.flatMap { devices?[$0] }
                for slot in model.occurrenceStates(checkin, device: device, records: records, day: day, now: now, opts: options) {
                    out.insert(slot.closesAt)
                    guard let at = slot.slot.at else { continue }
                    out.formUnion([at, at.addingTimeInterval(-CheckinModel.soonMinutes * 60)])
                }
            }
        }
        let paused = (checkins.pauses ?? []) + (checkins.checkins ?? []).flatMap { $0.pauses ?? [] }
        for said in [checkins.pausedUntil] + paused.flatMap({ [$0.start, $0.end] }) {
            if let at = JSDate.parse(said, cal: cal) { out.insert(at) }
        }
        let end = model.addDays(today, Double(days)).flatMap { model.parseDay($0) } ?? now
        return out.filter { $0 > now && $0 <= end }.sorted()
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
