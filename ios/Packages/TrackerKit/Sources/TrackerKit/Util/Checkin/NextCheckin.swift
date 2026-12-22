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
        var text = "\(progress.toGo) to go"
        if next.state == .upcoming, !model.dueSoon(top.checkin, next, now: now) {
            text = model.hhmm(next.slot.at).map { "Next at \($0)" } ?? "Not yet"
        } else if next.state == .waiting {
            text = "One is waiting"
        }
        let own = top.checkin.name.flatMap { $0.isEmpty ? nil : $0 }
        return NextCheckin(checkin: top.checkin, next: next, name: "\(own ?? "Your") check-in", text: text, toGo: progress.toGo,
                           total: progress.total)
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
