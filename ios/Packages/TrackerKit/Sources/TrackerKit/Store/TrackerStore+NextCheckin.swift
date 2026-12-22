// The next check-in as the store has it now (docs/ios/port/11-screens-home-checkin.md
// §2.3; `src/hooks/useNextCheckin.js#useNextCheckin`): this device's times and
// Later, with last night's let go read as finished.

import Foundation

public extension TrackerStore {
    /// `health` is `HealthDeviceStore`'s entries, by tracker URI.
    func nextCheckin(now: Date, health: [String: HealthDeviceEntry]) -> NextCheckin? {
        guard let checkins = checkins?.checkins else { return nil }
        let ids = Set((checkins.checkins ?? []).compactMap(\.id))
        let devices = Dictionary(uniqueKeysWithValues: ids.map { ($0, device.settings(for: $0)) })
        let records = HomeLetGo.withLetGo(checkinRecords.map(OccurrenceRecord.init), letGo: device.letGoSet, now: now, cal: clock.cal)
        return NextCheckin.summary(checkins, devices: .map(devices), records: records, trackers: trackers, health: health,
                                   entriesByTracker: effectiveEntriesByTracker, now: now, cal: clock.cal) { self.device.later(for: $0, date: $1) }
    }
}
