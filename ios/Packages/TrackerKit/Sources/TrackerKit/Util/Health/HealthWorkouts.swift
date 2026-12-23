// Workouts from Apple Health (docs/ios/port/20-healthkit.md §7.6): how one is
// keyed, which tracker reads a sport on this device (C-232), and how the rows it
// makes are read with the stored ones (C-209). What becomes of each workout is
// `HealthWorkouts+Plan.swift`. The row is the one a file import writes, so a
// Health workout, a GPX and a FIT of one run compare alike.

import Foundation

public enum HealthWorkouts {
    public static let sourcePrefix = "healthkit:"

    /// `uuid` as `uuidString` gives it: in lower case it is another key.
    public static func sourceID(_ uuid: String) -> String { sourcePrefix + uuid }

    /// The key of its row, on every device; nil for one that started before 1970.
    public static func rkey(_ w: HealthWorkout, cal: JSCalendar) -> String? {
        WorkoutRoute.importRkey(sourceID(w.uuid), startedAt: w.startedAt, cal: cal)
    }

    /// Its figures as they may be copied: without its heart rate (I-81).
    public static func copySummary(_ s: WorkoutSummary) -> WorkoutSummary {
        var s = s
        s.hr = nil
        s.hrMax = nil
        return s
    }

    /// The workout tracker that reads Apple Health for `sport` on this device,
    /// so two of one sport never show the same workouts: of the trackers whose
    /// link reads workouts, the one linked first, then the first by URI. A
    /// link with no `linkedAt` goes after every dated one. `links` holds the
    /// links in force here (`HealthGate.effectiveLink`) by tracker URI; leave
    /// out a tracker this device doesn't sync, and an archived one.
    public static func reader(sport: SportID, trackers: [TrackerRef], links: [String: HealthLink]) -> String? {
        var first: (linkedAt: String?, uri: String)?
        for t in trackers {
            guard Workout.storedSportOf(t) == sport.rawValue, let link = links[t.uri],
                  link.metric == HealthMetric.workout.rawValue, link.direction == .read || link.direction == .both
            else { continue }
            let next = (linkedAt: link.linkedAt, uri: t.uri)
            if let f = first, !isBefore(next, f) { continue }
            first = next
        }
        return first?.uri
    }

    /// `linkedAt` is `Date#toISOString`'s text, so byte order is time order.
    private static func isBefore(_ a: (linkedAt: String?, uri: String), _ b: (linkedAt: String?, uri: String)) -> Bool {
        let (x, y) = (a.linkedAt ?? "~", b.linkedAt ?? "~")
        if !JSText.utf8Equal(x, y) { return x.utf8.lexicographicallyPrecedes(y.utf8) }
        return a.uri.utf8.lexicographicallyPrecedes(b.uri.utf8)
    }

    // MARK: Read together

    /// A workout tracker's rows as this device shows them (C-209): the stored
    /// ones as they are stored, since one may have been edited or written on,
    /// with the heart rate Apple Health has for them; and the workouts no row
    /// is. In entry-time order.
    public static func view(stored: [EntryRef], overlay: [EntryRef], heartRate: [String: [JSONValue]],
                            ledger: HealthWorkoutLedger.Entry) -> [EntryRef] {
        let rows = stored.map { row in heartRate[row.rkey].map { adding($0, to: row) } ?? row }
        let new = unheld(overlay, stored: stored, ledger: ledger)
        return new.isEmpty ? rows : (rows + new).inEntryOrder()
    }

    /// The same for what is read without unlocking: no heart rate or route of
    /// Apple Health's.
    static func glance(stored: [EntryRef], overlay: [EntryRef], ledger: HealthWorkoutLedger.Entry) -> [EntryRef] {
        let new = unheld(overlay, stored: stored, ledger: ledger).compactMap { row -> EntryRef? in
            let fields = row.value["fields"]?.arrayValue ?? [], beats = heartRate(in: fields)
            let left = fields.filter { !beats.contains($0) }
            guard !left.isEmpty else { return nil }
            var row = row
            row.value["fields"] = .array(left)
            row.value["route"] = nil
            return row
        }
        return new.isEmpty ? stored : (stored + new).inEntryOrder()
    }

    private static func unheld(_ overlay: [EntryRef], stored: [EntryRef], ledger: HealthWorkoutLedger.Entry) -> [EntryRef] {
        guard !overlay.isEmpty else { return [] }
        let gone = Set(stored.map(\.rkey)).union(ledger.copied)
        return overlay.filter { !gone.contains($0.rkey) && ledger.sameAs[$0.rkey] == nil }
    }

    private static func adding(_ cells: [JSONValue], to row: EntryRef) -> EntryRef {
        let fields = row.value["fields"]?.arrayValue ?? []
        let new = cells.filter { cell in !fields.contains { $0.objectValue?["key"] == cell.objectValue?["key"] } }
        guard !new.isEmpty else { return row }
        var row = row
        row.value["fields"] = .array(fields + new)
        return row
    }
}
