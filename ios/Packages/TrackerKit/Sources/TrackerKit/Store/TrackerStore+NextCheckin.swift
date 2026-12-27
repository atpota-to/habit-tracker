// The next check-in as the store has it now (docs/ios/port/11-screens-home-checkin.md
// §2.3; `src/hooks/useNextCheckin.js#useNextCheckin`): this device's times and
// Later, with last night's let go read as finished.

import Foundation

public extension TrackerStore {
    /// `health` is `HealthDeviceStore`'s entries, by tracker URI.
    func nextCheckin(now: Date, health: [String: HealthDeviceEntry]) -> NextCheckin? {
        guard var reader = nextCheckinReader(from: now) else { return nil }
        return reader.next(at: now, askedByCheckins(health, from: now))
    }

    /// The next check-in now and at each time it is another one, or says
    /// something else, with nothing more logged: soonest first, for a week.
    /// What it is now is from the day's start, so that a day's are the same
    /// whenever they are asked for. Empty before any check-in has been set up.
    internal func checkinMoments(now: Date, health: [String: HealthDeviceEntry]) -> [CheckinMoment] {
        guard var reader = nextCheckinReader(from: now) else { return [] }
        let asked = askedByCheckins(health, from: now)
        func next(_ at: Date) -> NextCheckinSnapshot? { reader.next(at: at, asked).flatMap(NextCheckinSnapshot.init) }
        var out = [CheckinMoment(from: clock.cal.startOfDay(now), checkin: next(now))]
        for at in reader.changes(after: now) {
            let checkin = next(at)
            if checkin != out.last?.checkin { out.append(CheckinMoment(from: at, checkin: checkin)) }
        }
        return out
    }

    /// The check-ins from `now` on, as this device has them; nil before the
    /// first is set up.
    private func nextCheckinReader(from now: Date) -> NextCheckinReader? {
        guard let checkins = checkins?.checkins else { return nil }
        let ids = Set((checkins.checkins ?? []).compactMap(\.id)), cal = clock.cal
        let devices = Dictionary(uniqueKeysWithValues: ids.map { ($0, device.settings(for: $0)) })
        let since = NextCheckinReader.since(now, cal: cal)
        let recent = checkinRecords.lazy.filter { !CheckinModel.isOlder($0.value, key: $0.rkey, than: since) }.map(OccurrenceRecord.init)
        return NextCheckinReader(checkins, devices: .map(devices),
                                 records: HomeLetGo.withLetGo(Array(recent), letGo: device.letGoSet, now: now, cal: cal), now: now, cal: cal)
    }

    /// What they can ask, and what has been logged of it.
    private func askedByCheckins(_ health: [String: HealthDeviceEntry], from now: Date) -> NextCheckinReader.Asked {
        let asked = Set((checkins?.checkins.checkins ?? []).flatMap { $0.trackers ?? [] })
        let since = NextCheckinReader.since(now, cal: clock.cal), entries = effectiveEntriesByTracker, glance = glance
        return NextCheckinReader.Asked(trackers: CheckinModel.byUri(CheckinModel.askable(trackers.filter { asked.contains($0.uri) }, health: health)),
                                       hasEntry: { uri, date in glance.days(of: uri, entries[uri], since: since)[date] != nil },
                                       later: device.laterReading)
    }
}
