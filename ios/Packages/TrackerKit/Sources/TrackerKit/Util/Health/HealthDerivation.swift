// What Apple Health's figures become in a tracker (docs/ios/port/
// 20-healthkit.md §5.2, §6.4, §7.2, §7.3; 25-health-opt-in.md §9.5 steps 2, 3
// and 8): the entry each one makes, how those entries and the stored ones are
// read together on this device, and what this app saves so that a day adds up
// to what was typed. Pure: the store asks Apple Health, then this.
//
// ONE ENTRY, WHEREVER IT IS KEPT. An entry worked out here has the same key,
// day and fields whether it stays on this device or is copied into the
// tracker, so a day copied later replaces the one that showed before it, and
// is never counted twice.
//
// WHAT WAS LOGGED BY HAND STANDS. A stored entry of someone's own is never
// replaced, and where a tracker keeps one entry a day, neither is its day.

import Foundation

public enum HealthDerivation {
    /// The key of the entry one sample makes, so that a sample read again is
    /// the same entry and one deleted names its own.
    public static func eventRkey(trackerURI: String, uuid: String) -> String {
        deterministicRkey("\(trackerURI)|hk|\(uuid)")
    }

    /// How a day's samples become its figure: what the link says, else the
    /// type's own.
    public static func aggregation(_ link: HealthLink) -> HealthAggregation? {
        link.aggregation ?? link.metric.flatMap(HealthMetric.init(rawValue:))?.defaultAggregation
    }

    /// Do more samples make a day's figure bigger?
    static func addsUp(_ link: HealthLink) -> Bool {
        switch aggregation(link) {
        case .sum, .count, .any: true
        case .mean, .latest, .min, .max, nil: false
        }
    }

    // MARK: A day's figure

    /// `HealthSource.dailyValues`' figure as the tracker stores it; nil for one
    /// it has no entry for. A sum or a count of nothing is no entry, as a day
    /// not logged is none: a zero would say the person had logged one.
    public static func stored(_ value: Double, _ link: HealthLink, of tracker: TrackerRef) -> Int? {
        guard value.isFinite else { return nil }
        let t = tracker.tracker
        if t.inputMethod == .toggle { return value > 0 ? 1 : nil }
        if addsUp(link), value <= 0 { return nil }
        if link.metric == HealthMetric.stateOfMind.rawValue, t.inputMethod == .rating {
            return MoodMapping.rating(valence: value, lo: t.rating?.min ?? 1, hi: t.rating?.max ?? 5)
        }
        if let measure = Units.measureOf(FigureHolder(tracker)) { return Units.baseToStored(value, measure) }
        return toStored(value, scale: t.effectiveScale)
    }

    /// The entry of each day that has a figure, under the key a day logged by
    /// hand has.
    public static func entries(_ values: [HealthDayValue], _ link: HealthLink, of tracker: TrackerRef) -> [AutoEntryDiff.Derived] {
        values.compactMap { day in
            stored(day.value, link, of: tracker).map {
                AutoEntryDiff.Derived(rkey: deterministicEntryRkey(trackerUri: tracker.uri, date: day.day), date: day.day,
                                      fields: ["value": .int($0)])
            }
        }
    }

    // MARK: An entry

    /// The record of a derived entry, off your profile whatever the tracker
    /// says (25 §2.2). It is dated by its own start, or by its day's noon.
    public static func record(_ entry: AutoEntryDiff.Derived, of tracker: TrackerRef, backfill: Bool = false) -> JSONObject {
        var value: JSONObject = [
            "$type": .string(TrackerCollection.entry.nsid),
            "tracker": .string(tracker.uri),
            "trackerKind": .string((tracker.substrate ?? .number).rawValue),
            "date": .string(entry.date),
            "visibility": .string(TrackerVisibility.unlisted.rawValue),
            "auto": .bool(true),
            "createdAt": .string(entry.fields["startedAt"]?.stringValue ?? "\(entry.date)T12:00:00.000Z"),
        ]
        value.merge(entry.fields) { _, derived in derived }
        if backfill { value["backfill"] = .bool(true) }
        return value
    }

    // MARK: Read together

    /// A tracker's entries as this device shows them (25 §9.5 step 3): the
    /// stored ones, a day's copied figure as Apple Health has it now, and what
    /// was never copied. A copied session is shown as stored: its owner may
    /// have written on it, or changed its times. One that starts at the same
    /// moment as a copy is that session, saved in Apple Health again. In
    /// entry-time order.
    public static func view(stored: [EntryRef], overlay: [EntryRef], of tracker: TrackerRef) -> [EntryRef] {
        guard !overlay.isEmpty else { return stored }
        let read = Dictionary(overlay.map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        let oneADay = tracker.substrate?.usesDayRkey == true
        var held: Set<String> = [], days: Set<String> = [], starts: Set<String> = []
        var rows = stored.map { entry in
            held.insert(entry.rkey)
            if jsTruthy(entry.value["auto"]) {
                if oneADay { return read[entry.rkey] ?? entry }
                if let start = entry.value["startedAt"]?.stringValue { starts.insert(start) }
                return entry
            }
            // Another client may have logged the day under a key of its own.
            if oneADay, let day = entry.value["date"]?.stringValue { days.insert(day) }
            return entry
        }
        // In the order they are in, so that years of them aren't sorted anew.
        rows += overlay.compactMap { held.insert($0.rkey).inserted ? read[$0.rkey] : nil }.filter {
            !days.contains($0.value["date"]?.stringValue ?? "") && !starts.contains($0.value["startedAt"]?.stringValue ?? "")
        }
        return rows.inEntryOrder()
    }

    // MARK: Saving a day (20 §7.2, invariant 5)

    /// What this app's own sample for a day must hold so that the day comes to
    /// `typed`, all three stored figures. `day` is every app's samples
    /// together, `ours` among them. nil when the others alone come to more.
    ///
    /// A type that doesn't add up takes the typed figure itself.
    public static func contribution(typed: Int, day: Int, ours: Int, addsUp: Bool) -> Int? {
        guard addsUp else { return typed }
        let (others, over) = day.subtractingReportingOverflow(ours)
        let (left, under) = typed.subtractingReportingOverflow(max(0, others))
        return over || under || left < 0 ? nil : left
    }
}
