// The next check-in as the store has it now (docs/ios/port/11-screens-home-checkin.md
// §2.3; `src/hooks/useNextCheckin.js#useNextCheckin`): this device's times and
// Later, with last night's let go read as finished.

import Foundation

public extension TrackerStore {
    /// `health` is `HealthDeviceStore`'s entries, by tracker URI.
    func nextCheckin(now: Date, health: [String: HealthDeviceEntry]) -> NextCheckin? {
        guard let r = checkinReading(now: now) else { return nil }
        return NextCheckin.summary(r.checkins, devices: r.devices, records: r.records, trackers: trackers, health: health,
                                   entriesByTracker: effectiveEntriesByTracker, now: now, cal: clock.cal) { self.device.later(for: $0, date: $1) }
    }

    /// The next check-in now and at each time it is another one, or says
    /// something else, with nothing more logged: soonest first, for a week.
    /// What it is now is from the day's start, so that a day's are the same
    /// whenever they are asked for. Empty before any check-in has been set up.
    internal func checkinMoments(now: Date, health: [String: HealthDeviceEntry]) -> [CheckinMoment] {
        guard var r = checkinReading(now: now) else { return [] }
        let model = CheckinModel(cal: clock.cal), today = clock.cal.dayKey(now)
        // Asked some dozens of times, so what can't change the answer is left out
        // first. Nothing looks further back than last night's week.
        let since = model.addDays(today, -1).flatMap(model.weekStart) ?? today
        r.records = r.records.filter { model.readOccurrence($0).map { !Analytics.precedes($0.date, since) } ?? false }
        let asked = Set((r.checkins.checkins ?? []).flatMap { $0.trackers ?? [] })
        let trackers = trackers.filter { asked.contains($0.uri) }
        let entries = effectiveEntriesByTracker.filter { asked.contains($0.key) }.mapValues { list in
            list.filter { $0.value["date"]?.stringValue.map { !Analytics.precedes($0, since) } ?? false }
        }
        func next(_ at: Date) -> NextCheckinSnapshot? {
            NextCheckin.summary(r.checkins, devices: r.devices, records: r.records, trackers: trackers, health: health,
                                entriesByTracker: entries, now: at, cal: clock.cal) { self.device.later(for: $0, date: $1) }
                .flatMap(NextCheckinSnapshot.init)
        }
        var out = [CheckinMoment(from: clock.cal.startOfDay(now), checkin: next(now))]
        for at in NextCheckin.changes(r.checkins, devices: r.devices, records: r.records, now: now, cal: clock.cal) {
            let checkin = next(at)
            if checkin != out.last?.checkin { out.append(CheckinMoment(from: at, checkin: checkin)) }
        }
        return out
    }

    private func checkinReading(now: Date) -> (checkins: CheckinsValue, devices: CheckinDeviceLookup, records: [OccurrenceRecord])? {
        guard let checkins = checkins?.checkins else { return nil }
        let ids = Set((checkins.checkins ?? []).compactMap(\.id))
        let devices = Dictionary(uniqueKeysWithValues: ids.map { ($0, device.settings(for: $0)) })
        return (checkins, .map(devices),
                HomeLetGo.withLetGo(checkinRecords.map(OccurrenceRecord.init), letGo: device.letGoSet, now: now, cal: clock.cal))
    }
}
