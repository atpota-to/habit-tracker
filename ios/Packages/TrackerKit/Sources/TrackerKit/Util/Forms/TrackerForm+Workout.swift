// A workout in the form (docs/ios/port/05-utils-trackers.md §2.3.24;
// `src/utils/trackerForm.js`, D-28, P8.5): its sport, picked in New tracker's
// step 1 and changed in Details, and the known columns turned on and off. The
// sports, the columns and the default metrics are 09's `Workout`.

import Foundation

/// One known column as a workout's editor lists it.
public struct WorkoutColumnChoice: Sendable, Hashable, Identifiable {
    public var key: String
    public var label: String
    public var on: Bool
    public var id: String { key }

    public init(key: String, label: String, on: Bool) {
        self.key = key
        self.label = label
        self.on = on
    }
}

extension TrackerForm {
    /// `pickSport(draft, sport)`: New tracker's sport: its template's columns,
    /// measured in `system`'s units, and its default metrics. A blank name, or
    /// another sport's, becomes this one's, and so does the emoji; a typed
    /// name stays, as do a picked emoji, the question, the description and a
    /// colour. A goal stays while what it is
    /// on is still a column. Its heart rate waits to be asked about (D-35).
    public static func pickSport(_ d: TrackerDraft, _ sport: String, system: UnitSystem) -> TrackerDraft {
        guard d.isWorkout, let entry = Workout.getSport(sport), !isSport(d, sport),
              // The template's goal is never read, so when and where don't matter.
              let seeded = Drafts.draftFromPreset(OnboardingPresets.preset("workout-\(sport)"), now: noTime,
                                                  system: system, cal: noZone) else { return d }
        let fields = seeded.config.fields ?? []
        var out = d
        if let g = d.goal?.raw {
            let onColumn = Units.isString(g["basis"], "field") || Units.isString(g["basis"], "rollup")
            if jsTruthy(g["type"]), onColumn, !fields.contains(where: { Units.isString(g["key"], $0.key) }) { out.goal = nil }
        }
        let name = JSText.trim(d.name)
        if name.isEmpty || Workout.sports.contains(where: { JSText.utf8Equal($0.name, name) }) { out.name = seeded.name }
        // Its template's emoji, unless the person picked their own (D-37).
        out.icon = seededIcon(d, seeded.icon.isEmpty ? TrackerGlyph.sportEmoji(sport) ?? "" : seeded.icon)
        if d.color.isEmpty { out.color = seeded.color }
        out.config = DraftConfig(fields: HealthData.askHeart(fields), rollups: [], entryMode: "workout", sport: sport)
        out.metrics = Workout.defaultMetrics(entry).map(MetricDef.init(raw:))
        return out
    }

    private static func isSport(_ d: TrackerDraft, _ sport: String) -> Bool {
        d.config.sport.map { JSText.utf8Equal($0, sport) } ?? false
    }

    /// `setSport(draft, sport, { locks })`: a workout's sport in its settings.
    /// The words follow it and no stored figure moves: a cadence not logged
    /// yet takes the sport's unit, and metrics still exactly the old sport's
    /// defaults become the new one's.
    public static func setSport(_ d: TrackerDraft, _ sport: String, locks: Locks? = nil) -> TrackerDraft {
        guard d.isWorkout, let entry = Workout.getSport(sport), !isSport(d, sport) else { return d }
        var out = d
        if let unit = entry.cadenceUnit?.rawValue, !(locks?.fieldKeys.contains("cadence") ?? false),
           let rows = d.config.fields {
            out.config.fields = rows.map { row in
                guard row.key == "cadence", row.type.isEmpty || row.type == "number", row.unit != unit else { return row }
                var out = row
                out.unit = unit
                return out
            }
        }
        out.config.sport = sport
        out.metrics = d.metrics.map { metrics in
            Workout.metricsForSport(metrics.map(\.json), from: Workout.sportEntry(d.config.sport), to: entry)
                .compactMap(MetricDef.init(json:))
        }
        return out
    }

    /// `workoutColumnChoices(draft, { storedKeys })`: the columns its editor
    /// lists, in their fixed order and words: those the sport offers, and any
    /// other that is on or stored, so it can be turned off and stays there
    /// once it is. Another client's columns are not listed; a save keeps them.
    public static func workoutColumnChoices(_ d: TrackerDraft, storedKeys: Set<String>? = nil) -> [WorkoutColumnChoice] {
        guard d.isWorkout else { return [] }
        let on = Set((d.config.fields ?? []).map(\.key))
        let offered = Set(Workout.columnsOffered(Workout.sportEntry(d.config.sport)))
        return Workout.fields.compactMap { field in
            let key = field.key.rawValue
            guard offered.contains(field.key) || on.contains(key) || storedKeys?.contains(key) == true else { return nil }
            return WorkoutColumnChoice(key: key, label: field.label, on: on.contains(key))
        }
    }

    /// `setWorkoutColumn(draft, key, on, opts)`: a known column turned on, at
    /// its place in the fixed order, or off. In settings one stored comes back
    /// as it was stored (`storedFields`, else its `storedVisibility`), so off
    /// then on saves nothing, and metrics are never touched. In New tracker
    /// (`create`) the metrics are the sport's defaults less those the columns
    /// now break.
    public static func setWorkoutColumn(_ d: TrackerDraft, _ key: String, on: Bool, create: Bool = false,
                                        storedVisibility: [String: FieldVisibility] = [:], storedFields: [FieldDef] = [],
                                        locks: Locks? = nil, system: UnitSystem) -> TrackerDraft {
        guard d.isWorkout, Workout.isWorkoutKey(key) else { return d }
        let sport = Workout.sportEntry(d.config.sport)
        var rows = d.config.fields ?? []
        guard on != rows.contains(where: { $0.key == key }) else { return d }
        if on {
            let stored = storedFields.first { Units.isString($0.raw["key"], key) }
            guard let column = stored ?? Workout.workoutField(key, sport).map(FieldDef.init(raw:)),
                  var row = DatasetSchema.fieldsToRows([column], makeId: { generateRkey() }, system: system).first
            else { return d }
            if key == "cadence", stored != nil, !(locks?.fieldKeys.contains(key) ?? false),
               let unit = Workout.getSport(d.config.sport)?.cadenceUnit?.rawValue { row.unit = unit }
            if stored == nil {
                if let was = storedVisibility[key] {
                    if was != .public { row.visibility = was.rawValue }
                } else {
                    // A heart rate column that isn't stored has no answer yet (D-35).
                    row = HealthData.askHeart([row])[0]
                }
            }
            let place = rank(key)
            rows.insert(row, at: rows.firstIndex { rank($0.key) > place } ?? rows.count)
        } else {
            rows.removeAll { $0.key == key }
        }
        var out = setColumns(d, rows, system: system)
        guard create else { return out }
        out.metrics = nil
        let holder = TrackerRef(uri: "", rkey: "", collection: Substrate.dataset.collection.nsid,
                                value: Drafts.buildFields(out, now: noTime, system: system, cal: noZone))
        out.metrics = Workout.defaultMetrics(sport).map(MetricDef.init(raw:))
            .filter { !TrackerMetrics.isBrokenMetric(holder, $0) }
        return out
    }

    /// A column's place in the fixed order, another client's last.
    private static func rank(_ key: String) -> Int {
        Workout.keys.firstIndex { $0.rawValue == key } ?? Workout.keys.count
    }

    // What `buildFields` is given where neither the time nor the zone is read
    // (only a connection's stamp and a project's days read them).
    static let noTime = Date(timeIntervalSince1970: 0)
    static let noZone = JSCalendar(timeZone: .gmt)
}
