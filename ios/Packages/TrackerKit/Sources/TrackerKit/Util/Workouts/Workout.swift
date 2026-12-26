// Workouts: runs, rides, swims, walks, hikes and rows. `src/utils/workout.js`
// (docs/ios/port/09-utils-workouts-routes.md §2.5, §3.6).
//
// A workout is a FORM, not a kind of its own: a `to.atpota.tracker.dataset`
// with `entryMode: 'workout'` and a `sport`. Its columns are the KNOWN
// workout fields, with fixed keys, types and units, each optional. The sport
// sets the words ("Did you run today?", "3 runs"), whether a row reads a pace
// or a speed, what a pace is per, and the units a distance reads in (07's
// `Units.sportDistanceUnits`, the same table as `distanceDisplay` here). It
// never changes a stored figure.
//
// Everything computes on record numbers (metres, seconds) and prints in the
// viewer's units. Routes are off unless the owner turns them on (`routes:
// { visibility }`); `routesOf` reads it, `cleanRoutes` is the write's
// backstop, `importFields` maps an import's figures onto the columns.
//
// Pure. It calls only `toStored`/`fromStored`, `JSFormat.formatNum`,
// `DurationText`, `Units`, `Figures`, the plain types and `JSText`; never
// 07's `TrackerMetrics`, 04's `DatasetSchema`, 05's drafts and forms or 08's
// `Areas`, which build on it (09 §3.1's dependency rule 2).

import Foundation

/// WORKOUT_KEYS, in order (= allCases).
public enum WorkoutKey: String, Sendable, Hashable, CaseIterable, Codable {
    case distance, moving, elevation, hr, hrMax, cadence, calories
}

/// What a workout row reads: a pace or a speed.
public enum WorkoutFigureKind: String, Sendable, Hashable { case pace, speed }

/// workout.js's `t` (C-183): the object `modeHolder` reads, and the top-level
/// substrate `isWorkout` checks.
public struct WorkoutSubject: Sendable, Hashable {
    /// `t.substrate` (`""` or nil = unsaid); a store record's from its collection.
    public var substrate: String?
    public var uri: String?
    public var did: String?
    /// `modeHolder(t)`: `entryMode`, `sport`, `fields`, `routes` live here.
    public var holder: JSONObject

    public init(substrate: String? = nil, uri: String? = nil, did: String? = nil, holder: JSONObject) {
        self.substrate = substrate
        self.uri = uri
        self.did = did
        self.holder = holder
    }

    /// A store record: its collection's substrate, its `uri`, its value.
    public init(_ record: TrackerRef) {
        self.init(substrate: record.substrate?.rawValue, uri: record.uri, did: nil, holder: record.value)
    }

    /// The JS object as it is (a store record's JSON, a bare value, a draft
    /// `{ substrate, config }` or a feed item's holder), by `modeHolder`'s
    /// rule: an object `value` is the holder; else an object `config` that
    /// has an `entryMode` key (`null` counts) is; else the object itself.
    /// `uri` and `did` read only as strings. A truthy `substrate` that is not
    /// a string is kept as its `String(x)` (an array that would print `""` or
    /// `"dataset"` as `"[object Array]"`), so it is never read as unsaid or
    /// as a dataset, as in the JS.
    public init(jsObject o: JSONObject) {
        let holder: JSONObject
        if case .object(let v)? = o["value"] {
            holder = v
        } else if case .object(let c)? = o["config"], c["entryMode"] != nil {
            holder = c
        } else {
            holder = o
        }
        let substrate: String?
        switch o["substrate"] {
        case .string(let s)?: substrate = s
        case let v? where jsTruthy(v):
            let text = jsString(v)
            substrate = text.isEmpty || text == "dataset" ? "[object Array]" : text
        default: substrate = nil
        }
        self.init(substrate: substrate, uri: o["uri"]?.stringValue, did: o["did"]?.stringValue, holder: holder)
    }

    /// workoutImport's `reader`: the same subject with `holder["sport"] = sport`.
    public func readingSport(_ sport: String) -> WorkoutSubject {
        var copy = self
        copy.holder["sport"] = .string(sport)
        return copy
    }
}

public enum Workout {
    // MARK: Types

    /// What a pace is read per: `{ unit, count }` ("per 100 m" is m, 100).
    public struct PaceDistance: Sendable, Hashable {
        public let unit: MeasureUnit
        public let count: Int
        public init(unit: MeasureUnit, count: Int) {
            self.unit = unit
            self.count = count
        }
    }

    /// A value per unit system.
    public struct PerSystem<T: Sendable & Hashable>: Sendable, Hashable {
        public let metric: T
        public let imperial: T
        public init(metric: T, imperial: T) {
            self.metric = metric
            self.imperial = imperial
        }

        public subscript(_ s: UnitSystem) -> T {
            switch s {
            case .metric: metric
            case .imperial: imperial
            }
        }
    }

    /// A SPORTS entry or WORKOUT_FALLBACK (id nil). The stored value is 01's `SportID`.
    public struct Sport: Sendable, Hashable {
        public let id: SportID?
        public let label: String
        public let name: String
        public let noun: String
        public let plural: String
        public let past: String?
        public let question: String
        public let none: String
        public let figure: WorkoutFigureKind
        public let paceDistance: PerSystem<PaceDistance>
        /// Equals `Units.sportDistanceUnits` for swim and row.
        public let distanceDisplay: SportUnits
        /// nil: no cadence column (a swim).
        public let cadenceUnit: CadenceUnit?
        public let defaultColumns: [WorkoutKey]
        /// A weekly distance worth suggesting, in `distanceDisplay`'s unit.
        public let weekly: PerSystem<Double>

        public var known: Bool { id != nil }

        public init(id: SportID?, label: String, name: String, noun: String, plural: String, past: String?,
                    question: String, none: String, figure: WorkoutFigureKind, paceDistance: PerSystem<PaceDistance>,
                    distanceDisplay: SportUnits, cadenceUnit: CadenceUnit?, defaultColumns: [WorkoutKey],
                    weekly: PerSystem<Double>) {
            self.id = id
            self.label = label
            self.name = name
            self.noun = noun
            self.plural = plural
            self.past = past
            self.question = question
            self.none = none
            self.figure = figure
            self.paceDistance = paceDistance
            self.distanceDisplay = distanceDisplay
            self.cadenceUnit = cadenceUnit
            self.defaultColumns = defaultColumns
            self.weekly = weekly
        }
    }

    /// A WORKOUT_FIELDS entry (not 01's `FieldDef`, the `#field` lens).
    public struct KnownField: Sendable, Hashable {
        public let key: WorkoutKey
        public let label: String
        public let type: FieldType
        public let dimension: MeasureDimension?
        /// nil for cadence: the sport's (`workoutField`).
        public let unit: String?
        public let scale: Int

        public init(key: WorkoutKey, label: String, type: FieldType, dimension: MeasureDimension?, unit: String?,
                    scale: Int) {
            self.key = key
            self.label = label
            self.type = type
            self.dimension = dimension
            self.unit = unit
            self.scale = scale
        }

        /// The `#field` object: `{ key, label, type, dimension?, unit, scale }` (cadence's unit `null`).
        public var record: JSONObject {
            var out: JSONObject = ["key": .string(key.rawValue), "label": .string(label), "type": .string(type.rawValue)]
            if let dimension { out["dimension"] = .string(dimension.rawValue) }
            out["unit"] = unit.map { .string($0) } ?? .null
            out["scale"] = .int(scale)
            return out
        }
    }

    // MARK: The vocabulary (2.5.1)

    /// ENTRY_MODES.
    public static let entryModes: [FormEntryMode] = [.generic, .workout]
    /// WORKOUT_KEYS.
    public static let keys: [WorkoutKey] = WorkoutKey.allCases

    private static let kmMi = PerSystem(metric: PaceDistance(unit: .km, count: 1),
                                        imperial: PaceDistance(unit: .mi, count: 1))
    private static let kmMiDisplay = SportUnits(metric: .km, imperial: .mi)

    /// SPORTS, in picker order.
    public static let sports: [Sport] = [
        Sport(id: .run, label: "Run", name: "Running", noun: "run", plural: "runs", past: "Ran",
              question: "Did you run today?", none: "No run today", figure: .pace, paceDistance: kmMi,
              distanceDisplay: kmMiDisplay, cadenceUnit: .spm, defaultColumns: [.distance, .moving, .elevation, .hr],
              weekly: PerSystem(metric: 20, imperial: 12)),
        Sport(id: .ride, label: "Ride", name: "Cycling", noun: "ride", plural: "rides", past: "Rode",
              question: "Did you ride today?", none: "No ride today", figure: .speed, paceDistance: kmMi,
              distanceDisplay: kmMiDisplay, cadenceUnit: .rpm,
              defaultColumns: [.distance, .moving, .elevation, .hr, .cadence],
              weekly: PerSystem(metric: 100, imperial: 60)),
        Sport(id: .swim, label: "Swim", name: "Swimming", noun: "swim", plural: "swims", past: "Swam",
              question: "Did you swim today?", none: "No swim today", figure: .pace,
              paceDistance: PerSystem(metric: PaceDistance(unit: .m, count: 100),
                                      imperial: PaceDistance(unit: .yd, count: 100)),
              distanceDisplay: SportUnits(metric: .m, imperial: .yd), cadenceUnit: nil,
              defaultColumns: [.distance, .moving], weekly: PerSystem(metric: 5000, imperial: 5000)),
        Sport(id: .walk, label: "Walk", name: "Walking", noun: "walk", plural: "walks", past: "Walked",
              question: "Did you walk today?", none: "No walk today", figure: .pace, paceDistance: kmMi,
              distanceDisplay: kmMiDisplay, cadenceUnit: .spm, defaultColumns: [.distance, .moving],
              weekly: PerSystem(metric: 20, imperial: 12)),
        Sport(id: .hike, label: "Hike", name: "Hiking", noun: "hike", plural: "hikes", past: "Hiked",
              question: "Did you hike today?", none: "No hike today", figure: .pace, paceDistance: kmMi,
              distanceDisplay: kmMiDisplay, cadenceUnit: .spm, defaultColumns: [.distance, .moving, .elevation],
              weekly: PerSystem(metric: 20, imperial: 12)),
        Sport(id: .row, label: "Row", name: "Rowing", noun: "row", plural: "rows", past: "Rowed",
              question: "Did you row today?", none: "No row today", figure: .pace,
              paceDistance: PerSystem(metric: PaceDistance(unit: .m, count: 500),
                                      imperial: PaceDistance(unit: .m, count: 500)),
              distanceDisplay: SportUnits(metric: .m, imperial: .yd), cadenceUnit: .spm,
              defaultColumns: [.distance, .moving, .hr], weekly: PerSystem(metric: 20000, imperial: 20000)),
    ]

    /// SPORT_IDS, in order.
    public static let sportIds: [String] = sports.compactMap { $0.id?.rawValue }

    /// WORKOUT_FALLBACK: a sport this app doesn't know, or none.
    public static let fallback = Sport(
        id: nil, label: "Workout", name: "Workout", noun: "workout", plural: "workouts", past: nil,
        question: "Did you work out today?", none: "No workout today", figure: .pace, paceDistance: kmMi,
        distanceDisplay: kmMiDisplay, cadenceUnit: .spm, defaultColumns: [.distance, .moving],
        weekly: PerSystem(metric: 20, imperial: 12))

    private static let byId: [String: Sport] = Dictionary(
        uniqueKeysWithValues: sports.compactMap { s in s.id.map { ($0.rawValue, s) } })

    /// Is this a sport the app knows (exactly one of the six ids)?
    public static func isSport(_ id: String?) -> Bool {
        getSport(id) != nil
    }

    /// The sport with this id, or nil.
    public static func getSport(_ id: String?) -> Sport? {
        guard let id else { return nil }
        return byId[id]
    }

    /// `getSport(id) ?? fallback`.
    public static func sportEntry(_ id: String?) -> Sport {
        getSport(id) ?? fallback
    }

    /// `sportOf(t) ?? fallback`.
    public static func sportEntry(of t: WorkoutSubject?) -> Sport {
        sportOf(t) ?? fallback
    }

    /// Is this tracker a workout: a substrate unsaid or `dataset`, and a
    /// holder whose `entryMode` is exactly `workout`?
    public static func isWorkout(_ t: WorkoutSubject?) -> Bool {
        guard let t else { return false }
        if let s = t.substrate, !s.isEmpty, s != "dataset" { return false }
        return t.holder["entryMode"] == .string(FormEntryMode.workout.rawValue)
    }

    /// A workout's sport (the fallback for one the app doesn't know or none); nil for a non-workout.
    public static func sportOf(_ t: WorkoutSubject?) -> Sport? {
        guard let t, isWorkout(t) else { return nil }
        return getSport(t.holder["sport"]?.stringValue) ?? fallback
    }

    /// The sport id a workout names as stored, trimmed (a known one or another
    /// client's); nil for none, a blank one, or a non-workout.
    public static func storedSportOf(_ t: WorkoutSubject?) -> String? {
        guard let t, isWorkout(t), case .string(let s)? = t.holder["sport"] else { return nil }
        let trimmed = JSText.trim(s)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// "3 runs", "1 ride", "0 swims": a count (rounded, at least 0) in the sport's nouns.
    public static func countWords(_ n: Double?, _ sport: Sport, locale: Locale) -> String {
        let raw = n.flatMap { $0.isNaN || $0 == 0 ? nil : $0 } ?? 0
        let k = WorkoutRoute.jsMax(0, jsRound(raw))
        return "\(JSFormat.formatNum(k, locale: locale)) \(k == 1 ? sport.noun : sport.plural)"
    }

    // MARK: The columns (2.5.2)

    /// WORKOUT_FIELDS, in WORKOUT_KEYS order (cadence's unit nil).
    public static let fields: [KnownField] = [
        KnownField(key: .distance, label: "Distance", type: .number, dimension: .distance, unit: "m", scale: 3),
        KnownField(key: .moving, label: "Moving time", type: .duration, dimension: nil, unit: "s", scale: 0),
        KnownField(key: .elevation, label: "Elevation gain", type: .number, dimension: .elevation, unit: "m", scale: 3),
        KnownField(key: .hr, label: "Average heart rate", type: .number, dimension: nil, unit: "bpm", scale: 0),
        KnownField(key: .hrMax, label: "Maximum heart rate", type: .number, dimension: nil, unit: "bpm", scale: 0),
        KnownField(key: .cadence, label: "Cadence", type: .number, dimension: nil, unit: nil, scale: 0),
        KnownField(key: .calories, label: "Calories", type: .number, dimension: nil, unit: "kcal", scale: 0),
    ]

    private static let fieldByKey: [String: KnownField] = Dictionary(
        uniqueKeysWithValues: fields.map { ($0.key.rawValue, $0) })

    /// The longest moving time a workout takes (99:59:59).
    public static let maxMoving = 100 * 3600 - 1

    /// ROUTE_VISIBILITIES.
    public static let routeVisibilities: [RouteVisibility] = [.public, .private]

    /// Is this one of the workout's column keys?
    public static func isWorkoutKey(_ key: String?) -> Bool {
        guard let key else { return false }
        return fieldByKey[key] != nil
    }

    /// The column keys a sport offers, in order: every one, but no cadence for a swim.
    public static func columnsOffered(_ sport: Sport) -> [WorkoutKey] {
        keys.filter { $0 != .cadence || sport.cadenceUnit != nil }
    }

    /// One workout column for a sport as the record writes it (`{ key, label,
    /// type, dimension?, unit, scale }`, cadence's unit the sport's), or nil
    /// for an unknown key or a swim's cadence.
    public static func workoutField(_ key: String?, _ sport: Sport) -> JSONObject? {
        guard let key, let def = fieldByKey[key] else { return nil }
        if def.key == .cadence && sport.cadenceUnit == nil { return nil }
        var out: JSONObject = ["key": .string(def.key.rawValue), "label": .string(def.label),
                               "type": .string(def.type.rawValue)]
        if let dimension = def.dimension { out["dimension"] = .string(dimension.rawValue) }
        let unit = def.key == .cadence ? sport.cadenceUnit?.rawValue : def.unit
        out["unit"] = unit.map { .string($0) } ?? .null
        out["scale"] = .int(def.scale)
        return out
    }

    /// A sport's columns as the record writes them, in WORKOUT_KEYS order: its
    /// `defaultColumns`, or the `keys` given (unknown ones and ones the sport
    /// doesn't offer left out).
    public static func workoutColumns(_ sport: Sport, keys wanted: [String]? = nil) -> [JSONObject] {
        let want = Set(wanted ?? sport.defaultColumns.map(\.rawValue))
        return keys.filter { want.contains($0.rawValue) }.compactMap { workoutField($0.rawValue, sport) }
    }

    /// The holder's columns that are objects.
    private static func ownColumns(_ holder: JSONObject) -> [JSONObject] {
        guard case .array(let items)? = holder["fields"] else { return [] }
        return items.compactMap { $0.objectValue }
    }

    /// A workout's columns in screen order: the first column of each known key
    /// in WORKOUT_KEYS order, then every other column in record order. A form
    /// that isn't a workout gets its columns as they are.
    public static func orderedColumns(_ t: WorkoutSubject?) -> [JSONObject] {
        let cols = ownColumns(t?.holder ?? [:])
        guard isWorkout(t) else { return cols }
        let known = keys.compactMap { k in cols.first { $0["key"] == .string(k.rawValue) } }
        return known + cols.filter { !isWorkoutKey($0["key"]?.stringValue) }
    }

    /// Is this column a workout's moving time (a `moving` column typed `duration`)?
    public static func isMovingField(_ t: WorkoutSubject?, _ field: JSONObject?) -> Bool {
        guard isWorkout(t), let field else { return false }
        return field["key"] == .string(WorkoutKey.moving.rawValue) && field["type"] == .string(FieldType.duration.rawValue)
    }

    // MARK: Moving time (2.5.3)

    private static let secondsPerWord: [String: Int] = {
        var out: [String: Int] = [:]
        for w in ["h", "hr", "hrs", "hour", "hours"] { out[w] = 3600 }
        for w in ["m", "min", "mins", "minute", "minutes"] { out[w] = 60 }
        for w in ["s", "sec", "secs", "second", "seconds"] { out[w] = 1 }
        return out
    }()

    /// Seconds in a duration's unit word ("min" and "m" → 60, "Hrs." → 3600:
    /// case, spaces and one trailing "." ignored); nil for a word that isn't a
    /// time unit, or a blank one.
    public static func timeUnitSeconds(_ word: String?) -> Int? {
        var k = JSText.trim(word ?? "").lowercased()
        if k.hasSuffix(".") { k.removeLast() }
        if k.isEmpty { return nil }
        return secondsPerWord[k]
    }

    /// Seconds per stored unit of a workout's moving column: its unit word's, else 1.
    public static func movingUnitSeconds(_ column: JSONObject?) -> Int {
        let word: String?
        switch column?["unit"] {
        case nil, .null?: word = nil
        case .string(let s)?: word = s
        case let v?: word = jsString(v)
        }
        return timeUnitSeconds(word) ?? 1
    }

    private static func isDigit(_ u: Unicode.Scalar) -> Bool { u.value >= 0x30 && u.value <= 0x39 }
    private static func isLower(_ u: Unicode.Scalar) -> Bool { u.value >= 0x61 && u.value <= 0x7A }

    /// One match of `/\d+(?:\.\d+)?\s*[a-z]+/` at `i` (its end, its number,
    /// its word), or nil. Greedy, which is the regular expression's match:
    /// no shorter run of digits, space or letters can match where the longest
    /// failed.
    private static func movingPart(_ s: [Unicode.Scalar], at start: Int) -> (end: Int, number: String, word: String)? {
        var i = start
        while i < s.count, isDigit(s[i]) { i += 1 }
        if i == start { return nil }
        if i + 1 < s.count, s[i] == ".", isDigit(s[i + 1]) {
            i += 1
            while i < s.count, isDigit(s[i]) { i += 1 }
        }
        let numberEnd = i
        while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
        let wordStart = i
        while i < s.count, isLower(s[i]) { i += 1 }
        if i == wordStart { return nil }
        var number = String.UnicodeScalarView()
        number.append(contentsOf: s[start..<numberEnd])
        var word = String.UnicodeScalarView()
        word.append(contentsOf: s[wordStart..<i])
        return (i, String(number), String(word))
    }

    /// A typed moving time → whole seconds, or nil when it doesn't read:
    /// whole or decimal minutes ("52", "52.5"), m:ss, mm:ss or h:mm:ss, or
    /// words ("1h 05m", "52 min", "45s"). Refused: nothing, zero, a negative,
    /// seconds or minutes past 59 after a colon, a unit twice or out of
    /// order, anything longer than `maxMoving`.
    public static func parseMoving(_ text: String?) -> Int? {
        let s = JSText.trim(text ?? "").lowercased()
        if s.isEmpty { return nil }
        var secs: Double? = DurationText.parseClock(s).map(Double.init)
        let scalars = Array(s.unicodeScalars)
        if secs == nil && scalars.contains(where: isLower) {
            var parts: [(number: String, word: String)] = []
            var joined = ""
            var i = 0
            while i < scalars.count {
                if let m = movingPart(scalars, at: i) {
                    parts.append((m.number, m.word))
                    var whole = String.UnicodeScalarView()
                    whole.append(contentsOf: scalars[i..<m.end])
                    joined += String(whole)
                    i = m.end
                } else {
                    i += 1
                }
            }
            if parts.isEmpty || JSText.removeAllWhitespace(joined) != JSText.removeAllWhitespace(s) { return nil }
            var total = 0.0
            var last = Int.max
            for part in parts {
                guard let per = timeUnitSeconds(part.word), per < last else { return nil }
                last = per
                total += jsNumber(string: part.number) * Double(per)
            }
            let rounded = jsRound(total)
            if !(rounded > 0) { return nil }
            secs = rounded
        }
        guard let secs, secs.isFinite, secs > 0, secs <= Double(maxMoving) else { return nil }
        return Int(secs)
    }

    /// Whole seconds as a moving time's text ("52:10", "1:02:05"); `""` for none.
    public static func movingText(_ seconds: Double?) -> String {
        DurationText.clockText(seconds)
    }

    // MARK: Pace and speed (2.5.4)

    /// What a pace is read per for a sport and a system (`paceDistanceFor`).
    public static func paceDistance(_ sport: Sport, system: UnitSystem) -> PaceDistance {
        sport.paceDistance[system]
    }

    /// "/km", "/100 m", "/500 m".
    public static func paceUnitText(_ sport: Sport, system: UnitSystem) -> String {
        let p = paceDistance(sport, system: system)
        return "/" + (p.count != 1 ? "\(p.count) " : "") + p.unit.rawValue
    }

    /// A pace from record numbers (seconds, metres) in `system`: "5:07 /km",
    /// "1:52 /100 m"; `""` when either is missing, zero or negative.
    public static func paceOf(seconds: Double?, metres: Double?, sport: Sport = Workout.fallback,
                              system: UnitSystem, bare: Bool = false, locale: Locale = Units.enUS) -> String {
        let p = paceDistance(sport, system: system)
        return Units.formatPace(seconds: seconds.map { .double($0) }, metres: metres.map { .double($0) },
                                per: p.unit, count: Double(p.count), bare: bare, system: system, locale: locale)
    }

    /// A speed from record numbers: "24.3 km/h", "15.1 mph"; `""` when either is missing.
    public static func speedOf(seconds: Double?, metres: Double?, system: UnitSystem, bare: Bool = false,
                               trim: Bool = false, locale: Locale = Units.enUS) -> String {
        guard let seconds, let metres else { return "" }
        return Units.formatSpeed(seconds: seconds, metres: metres, trim: trim ? true : nil, bare: bare, system: system,
                                 locale: locale)
    }

    // MARK: Reading a row (2.5.5)

    public struct ReadingOther: Sendable, Hashable {
        public let key: WorkoutKey
        public let label: String
        /// "148 bpm", "85 m".
        public let text: String
        public init(key: WorkoutKey, label: String, text: String) {
            self.key = key
            self.label = label
            self.text = text
        }
    }

    public struct RowReading: Sendable, Hashable {
        /// Metres; nil when the row doesn't carry it.
        public let distance: Double?
        /// Seconds; nil when the row doesn't carry it.
        public let moving: Double?
        /// The sport's, when the row carries both above zero.
        public let figure: WorkoutFigureKind?
        public let distanceText: String
        public let movingText: String
        public let figureText: String
        public let others: [ReadingOther]
        /// `rowFigure`'s line.
        public let text: String
        public init(distance: Double?, moving: Double?, figure: WorkoutFigureKind?, distanceText: String,
                    movingText: String, figureText: String, others: [ReadingOther], text: String) {
            self.distance = distance
            self.moving = moving
            self.figure = figure
            self.distanceText = distanceText
            self.movingText = movingText
            self.figureText = figureText
            self.others = others
            self.text = text
        }
    }

    public struct Longest: Sendable, Hashable {
        public let metres: Double
        public let text: String
        public let date: String?
        public let entry: EntryRef?
        public init(metres: Double, text: String, date: String?, entry: EntryRef?) {
            self.metres = metres
            self.text = text
            self.date = date
            self.entry = entry
        }
    }

    public struct Fastest: Sendable, Hashable {
        public let figure: WorkoutFigureKind
        public let text: String
        public let date: String?
        public let entry: EntryRef?
        public init(figure: WorkoutFigureKind, text: String, date: String?, entry: EntryRef?) {
            self.figure = figure
            self.text = text
            self.date = date
            self.entry = entry
        }
    }

    public struct Bests: Sendable, Hashable {
        public let longest: Longest?
        public let fastest: Fastest?
        public init(longest: Longest?, fastest: Fastest?) {
            self.longest = longest
            self.fastest = fastest
        }
    }

    /// The tracker as the figures read it, every known column present (its
    /// own where it has one, so its owner's pin reads; else the workout's).
    private static func holderOf(_ t: WorkoutSubject, _ sport: Sport) -> FigureHolder {
        let own = ownColumns(t.holder)
        var cols = own.map { JSONValue.object($0) }
        for k in keys where !own.contains(where: { $0["key"] == .string(k.rawValue) }) {
            if let f = workoutField(k.rawValue, sport) ?? workoutField(k.rawValue, sports[0]) { cols.append(.object(f)) }
        }
        var value = t.holder
        value["entryMode"] = .string(FormEntryMode.workout.rawValue)
        value["fields"] = .array(cols)
        return FigureHolder(uri: t.uri, did: t.did, value: value)
    }

    private static func columnIn(_ holder: FigureHolder, _ key: WorkoutKey) -> JSONObject? {
        ownColumns(holder.value).first { $0["key"] == .string(key.rawValue) }
    }

    /// The first `#fieldValue` with the key: its `value` as JS `Number` when not null and finite.
    private static func storedOf(_ fields: [JSONValue], _ key: String) -> Double? {
        for item in fields {
            guard case .object(let o) = item, o["key"] == .string(key) else { continue }
            guard let v = o["value"], v != .null else { return nil }
            let n = jsNumber(v)
            return n.isFinite ? n : nil
        }
        return nil
    }

    private static func plainText(_ col: JSONObject?, _ stored: Double, locale: Locale) -> String {
        let real = fromStored(stored, scale: Scale.clamp(col?["scale"]))
        let unit = col?["unit"]
        let suffix = unit.map(jsTruthy) == true ? " " + jsString(unit) : ""
        return JSFormat.formatNum(jsRound(real * 100) / 100, locale: locale) + suffix
    }

    /// A row's `#fieldValue`s from an entry (`value.fields`), else none.
    private static func fieldsOfRow(_ row: EntryRef) -> [JSONValue] {
        row.value["fields"]?.arrayValue ?? []
    }

    /// A workout row read: its distance (metres) and moving time (seconds),
    /// the sport's figure when it carries both, each as text, the other
    /// columns it carries, and the line. `system` and `owner` nil: the
    /// viewer's and the owner test of 07. nil for a tracker that isn't a workout.
    /// `locale` groups the columns with no measure ("1,200 kcal"), which only
    /// `others`, and the line of a row holding nothing else, print.
    public static func rowReading(_ t: WorkoutSubject?, fields: [JSONValue], system: UnitSystem? = nil,
                                  owner: Bool? = nil, locale: Locale = Units.enUS, viewer: UnitsViewer) -> RowReading? {
        guard let t, isWorkout(t) else { return nil }
        let sport = sportOf(t) ?? fallback
        let h = holderOf(t, sport)
        let sys = system ?? viewer.system
        let dStored = storedOf(fields, WorkoutKey.distance.rawValue)
        let distance = dStored.map { fromStored($0, scale: 3) }
        let movingCol = columnIn(h, .moving)
        let moving = storedOf(fields, WorkoutKey.moving.rawValue).map {
            fromStored($0, scale: Scale.clamp(movingCol?["scale"])) * Double(movingUnitSeconds(movingCol))
        }
        let distanceText = dStored.flatMap {
            Figures.measuredFigureStored(h, $0, FigureOpts(field: .column("distance"), system: system, owner: owner),
                                         viewer: viewer)
        } ?? ""
        let movingTxt = moving.map { JSFormat.readerDigits(DurationText.clockText($0), locale: viewer.locale) } ?? ""
        var figure: WorkoutFigureKind?
        var figureText = ""
        if let distance, distance > 0, let moving, moving > 0 {
            figure = sport.figure
            figureText = sport.figure == .speed
                ? speedOf(seconds: moving, metres: distance, system: sys, locale: viewer.locale)
                : paceOf(seconds: moving, metres: distance, sport: sport, system: sys, locale: viewer.locale)
        }
        var others: [ReadingOther] = []
        for k in keys where k != .distance && k != .moving {
            guard let stored = storedOf(fields, k.rawValue) else { continue }
            let col = columnIn(h, k)
            let text: String
            if jsTruthy(col?["dimension"]) {
                text = Figures.measuredFigureStored(h, stored, FigureOpts(field: .column(k.rawValue), system: system,
                                                                          owner: owner), viewer: viewer) ?? ""
            } else {
                text = plainText(col, stored, locale: locale)
            }
            guard !text.isEmpty else { continue }
            let label = col?["label"].flatMap { jsTruthy($0) ? jsString($0) : nil } ?? k.rawValue
            others.append(ReadingOther(key: k, label: label, text: text))
        }
        let lead = [distanceText, movingTxt, figureText].filter { !$0.isEmpty }
        let text = lead.isEmpty
            ? others.map { "\($0.label) \($0.text)" }.joined(separator: " · ")
            : lead.joined(separator: " · ")
        return RowReading(distance: distance, moving: moving, figure: figure, distanceText: distanceText,
                          movingText: movingTxt, figureText: figureText, others: others, text: text)
    }

    /// `rowReading` of an entry (its `value.fields`).
    public static func rowReading(_ t: WorkoutSubject?, _ row: EntryRef, system: UnitSystem? = nil,
                                  owner: Bool? = nil, locale: Locale = Units.enUS, viewer: UnitsViewer) -> RowReading? {
        rowReading(t, fields: fieldsOfRow(row), system: system, owner: owner, locale: locale, viewer: viewer)
    }

    /// A workout row as one line ("10.2 km · 52:10 · 5:07 /km"); `""` for an
    /// empty row; nil for a tracker that isn't a workout.
    public static func rowFigure(_ t: WorkoutSubject?, fields: [JSONValue], system: UnitSystem? = nil,
                                 owner: Bool? = nil, locale: Locale, viewer: UnitsViewer) -> String? {
        rowReading(t, fields: fields, system: system, owner: owner, locale: locale, viewer: viewer)?.text
    }

    /// `rowFigure` of an entry.
    public static func rowFigure(_ t: WorkoutSubject?, _ row: EntryRef, system: UnitSystem? = nil,
                                 owner: Bool? = nil, locale: Locale, viewer: UnitsViewer) -> String? {
        rowReading(t, row, system: system, owner: owner, locale: locale, viewer: viewer)?.text
    }

    /// `rowReading`'s `distance` alone (metres, always at scale 3; no viewer): what `rowShape` reads.
    public static func rowDistance(fields: [JSONValue]) -> Double? {
        storedOf(fields, WorkoutKey.distance.rawValue).map { fromStored($0, scale: 3) }
    }

    /// A workout's bests over its rows: the first row with the greatest
    /// distance, and the first with the most metres a second. nil for a
    /// tracker that isn't a workout.
    public static func workoutBests(_ t: WorkoutSubject?, _ entries: [EntryRef], system: UnitSystem? = nil,
                                    owner: Bool? = nil, viewer: UnitsViewer) -> Bests? {
        guard isWorkout(t) else { return nil }
        var longest: Longest?
        var fastest: Fastest?
        var fastestMps = 0.0
        for e in entries {
            guard let r = rowReading(t, e, system: system, owner: owner, viewer: viewer) else { continue }
            let date: String? = e.value["date"].flatMap { jsTruthy($0) ? jsString($0) : nil }
            if let d = r.distance, d > 0, longest.map({ d > $0.metres }) ?? true {
                longest = Longest(metres: d, text: r.distanceText, date: date, entry: e)
            }
            if let figure = r.figure, let d = r.distance, let m = r.moving {
                let mps = d / m
                if fastest == nil || mps > fastestMps {
                    fastest = Fastest(figure: figure, text: r.figureText, date: date, entry: e)
                    fastestMps = mps
                }
            }
        }
        return Bests(longest: longest, fastest: fastest)
    }

    // MARK: Metrics and the weekly goal (2.5.6)

    /// The four metrics a new workout of this sport carries (`#metric` objects,
    /// fresh each call): this week's distance, the pace (a ride's speed) this
    /// month, the longest, the count this week.
    public static func defaultMetrics(_ sport: Sport) -> [JSONObject] {
        let figure: JSONObject = sport.figure == .speed
            ? ["key": "speed-this-month", "label": "Speed this month", "basis": "ratio", "field": "distance",
               "over": "moving", "aggregation": "sum", "period": "month"]
            : ["key": "pace-this-month", "label": "Pace this month", "basis": "ratio", "field": "moving",
               "over": "distance", "aggregation": "sum", "period": "month"]
        let plural = sport.plural.prefix(1).uppercased() + sport.plural.dropFirst()
        return [
            ["key": "this-weeks-distance", "label": "This week\u{2019}s distance", "basis": "field", "field": "distance",
             "aggregation": "sum", "period": "week"],
            figure,
            ["key": .string("longest-\(sport.noun)"), "label": .string("Longest \(sport.noun)"), "basis": "field",
             "field": "distance", "aggregation": "max", "period": "all"],
            ["key": .string("\(sport.plural)-this-week"), "label": .string("\(plural) this week"), "basis": "count",
             "aggregation": "count", "period": "week"],
        ]
    }

    private static let shapeKeys = ["basis", "field", "over", "aggregation", "period"]

    private static func sameShape(_ a: JSONObject, _ b: JSONObject) -> Bool {
        shapeKeys.allSatisfy { k in
            let x = a[k] == .null ? nil : a[k]
            let y = b[k] == .null ? nil : b[k]
            return x == y
        }
    }

    /// A workout's metrics after its sport changes: each one still exactly a
    /// default of `from` (shape and label, no target) becomes the same default
    /// of `to`, keeping its key; every other item is kept as it is.
    public static func metricsForSport(_ metrics: [JSONValue], from: Sport, to: Sport) -> [JSONValue] {
        let before = defaultMetrics(from)
        let after = defaultMetrics(to)
        return metrics.map { item in
            guard case .object(let m) = item else { return item }
            if let goal = m["goal"], goal != .null { return item }
            let label: String = {
                guard let l = m["label"], l != .null else { return "" }
                return jsString(l)
            }()
            guard let i = before.firstIndex(where: { sameShape($0, m) && $0["label"] == .string(label) })
            else { return item }
            var next = after[i]
            if let key = m["key"], key != .null { next["key"] = key }
            return .object(next)
        }
    }

    /// A weekly distance goal for a sport in a system: a reach on the distance
    /// column's sum over the current week, its target in metres at scale 3.
    public static func weeklyDistanceGoal(_ sport: Sport, system: UnitSystem) -> JSONObject {
        let metres = Units.toBase(sport.weekly[system], sport.distanceDisplay[system].rawValue) ?? 0
        return [
            "type": "reach", "basis": "field", "key": "distance", "aggregation": "sum", "direction": "increase",
            "period": "week", "scope": "current", "targetValue": .int(toStored(metres, scale: 3) ?? 0),
        ]
    }

    // MARK: Routes and imports (2.5.7)

    /// A workout's stored routes setting; nil for off, one this app doesn't
    /// know, or a non-workout. Spaces are not its business.
    public static func routesOf(_ t: WorkoutSubject?) -> RouteVisibility? {
        guard let t, isWorkout(t), case .object(let r)? = t.holder["routes"],
              case .string(let v)? = r["visibility"] else { return nil }
        return RouteVisibility(rawValue: v)
    }

    /// A tracker record's `routes` made fit to write (deletes only): kept on a
    /// workout (dataset, `entryMode` workout) outside a space with a known
    /// visibility, as exactly `{ visibility }`; dropped everywhere else. The
    /// same record when there is nothing to drop.
    public static func cleanRoutes(substrate: String?, _ record: JSONObject, inSpace: Bool = false) -> JSONObject {
        guard let routes = record["routes"] else { return record }
        if case .object(let r) = routes, case .string(let v)? = r["visibility"], RouteVisibility(rawValue: v) != nil,
           substrate == "dataset", record["entryMode"] == .string(FormEntryMode.workout.rawValue), !inSpace {
            if r.count == 1 { return record }
            var out = record
            out["routes"] = .object(["visibility": .string(v)])
            return out
        }
        var out = record
        out.removeValue(forKey: "routes")
        return out
    }

    /// The import sheet's line under a workout from a file of another sport:
    /// "This is a ride.", or "This isn’t a run." for a sport the file names
    /// that the app has no words for; nil when it is the tracker's sport,
    /// names none, or the tracker's own sport is one the app doesn't know.
    public static func importSportLine(_ t: WorkoutSubject?, _ summary: WorkoutSummary?) -> String? {
        guard let own = getSport(storedSportOf(t)), let summary else { return nil }
        if let other = summary.sport.flatMap({ getSport($0.rawValue) }) {
            return other.id == own.id ? nil : "This is a \(other.noun)."
        }
        return summary.sportNamed ? "This isn\u{2019}t a \(own.noun)." : nil
    }

    private static func isTodayOrYesterday(_ s: String) -> Bool {
        let lower = String(String.UnicodeScalarView(s.unicodeScalars.map { u in
            (0x41...0x5A).contains(u.value) ? Unicode.Scalar(u.value + 32)! : u
        }))
        return lower == "today" || lower == "yesterday"
    }

    /// A route drawing's accessible name: "Route of the run on Saturday, 10.2 km",
    /// "Route of the ride today".
    public static func routeLabel(_ sport: Sport, day: String? = nil, distance: String? = nil) -> String {
        let d = JSText.trim(day ?? "")
        let km = JSText.trim(distance ?? "")
        let when = d.isEmpty ? "" : isTodayOrYesterday(d) ? " " + d.lowercased() : " on " + d
        return "Route of the \(sport.noun)\(when)" + (km.isEmpty ? "" : ", " + km)
    }

    /// One imported figure for a column, as the record stores it, or nil.
    private static func importValue(_ key: WorkoutKey, _ col: JSONObject, _ s: WorkoutSummary) -> Int? {
        guard let def = fieldByKey[key.rawValue] else { return nil }
        let type: String?
        switch col["type"] {
        case .string(let t)? where !t.isEmpty: type = t
        case let v? where jsTruthy(v): type = nil
        default: type = FieldType.number.rawValue
        }
        guard type == def.type.rawValue else { return nil }
        let scale: Int
        switch col["scale"] {
        case .int(let n)?: scale = n
        case .double(let d)? where d.isFinite && d.rounded(.towardZero) == d: scale = Scale.clamp(d)
        default: scale = def.scale
        }
        let unit = key == .cadence ? s.cadenceUnit?.rawValue : def.unit
        guard let unit, col["unit"] == .string(unit) else { return nil }
        let figure: Double?
        switch key {
        case .distance: figure = s.distance
        case .moving: figure = s.moving
        case .elevation: figure = s.elevation
        case .hr: figure = s.hr
        case .hrMax: figure = s.hrMax
        case .cadence: figure = s.cadence
        case .calories: figure = s.calories
        }
        guard let real = figure, real.isFinite else { return nil }
        if key == .elevation ? real < 0 : !(real > 0) { return nil }
        if key == .moving {
            let secs = jsRound(real)
            return secs > 0 && secs <= Double(maxMoving) ? toStored(secs, scale: scale) : nil
        }
        return toStored(real, scale: scale)
    }

    /// An imported workout's row (`#fieldValue` items `{ key, value: .int }`,
    /// in WORKOUT_KEYS order, C-184): only the columns the tracker has on,
    /// each at its stored scale, a moving time over `maxMoving` dropped, a
    /// cadence only into a column of its unit, nothing the summary doesn't
    /// hold. Never a `value` key on the row. `[]` for a tracker that isn't a workout.
    public static func importFields(_ t: WorkoutSubject?, _ summary: WorkoutSummary?) -> [JSONValue] {
        guard let t, isWorkout(t), let summary else { return [] }
        let cols = ownColumns(t.holder)
        var out: [JSONValue] = []
        for key in keys {
            guard let col = cols.first(where: { $0["key"] == .string(key.rawValue) }),
                  let v = importValue(key, col, summary) else { continue }
            out.append(.object(["key": .string(key.rawValue), "value": .int(v)]))
        }
        return out
    }

    // MARK: TrackerRef overloads (the store's records)

    private static func subject(_ t: TrackerRef?) -> WorkoutSubject? {
        t.map { WorkoutSubject($0) }
    }

    public static func sportEntry(of t: TrackerRef?) -> Sport { sportEntry(of: subject(t)) }
    public static func isWorkout(_ t: TrackerRef?) -> Bool { isWorkout(subject(t)) }
    public static func sportOf(_ t: TrackerRef?) -> Sport? { sportOf(subject(t)) }
    public static func storedSportOf(_ t: TrackerRef?) -> String? { storedSportOf(subject(t)) }
    public static func orderedColumns(_ t: TrackerRef?) -> [JSONObject] { orderedColumns(subject(t)) }
    public static func isMovingField(_ t: TrackerRef?, _ field: JSONObject?) -> Bool {
        isMovingField(subject(t), field)
    }

    public static func rowReading(_ t: TrackerRef?, fields: [JSONValue], system: UnitSystem? = nil,
                                  owner: Bool? = nil, locale: Locale = Units.enUS, viewer: UnitsViewer) -> RowReading? {
        rowReading(subject(t), fields: fields, system: system, owner: owner, locale: locale, viewer: viewer)
    }

    public static func rowReading(_ t: TrackerRef?, _ row: EntryRef, system: UnitSystem? = nil,
                                  owner: Bool? = nil, locale: Locale = Units.enUS, viewer: UnitsViewer) -> RowReading? {
        rowReading(subject(t), row, system: system, owner: owner, locale: locale, viewer: viewer)
    }

    public static func rowFigure(_ t: TrackerRef?, fields: [JSONValue], system: UnitSystem? = nil,
                                 owner: Bool? = nil, locale: Locale, viewer: UnitsViewer) -> String? {
        rowFigure(subject(t), fields: fields, system: system, owner: owner, locale: locale, viewer: viewer)
    }

    public static func rowFigure(_ t: TrackerRef?, _ row: EntryRef, system: UnitSystem? = nil,
                                 owner: Bool? = nil, locale: Locale, viewer: UnitsViewer) -> String? {
        rowFigure(subject(t), row, system: system, owner: owner, locale: locale, viewer: viewer)
    }

    public static func workoutBests(_ t: TrackerRef?, _ entries: [EntryRef], system: UnitSystem? = nil,
                                    owner: Bool? = nil, viewer: UnitsViewer) -> Bests? {
        workoutBests(subject(t), entries, system: system, owner: owner, viewer: viewer)
    }

    public static func routesOf(_ t: TrackerRef?) -> RouteVisibility? { routesOf(subject(t)) }
    public static func importSportLine(_ t: TrackerRef?, _ summary: WorkoutSummary?) -> String? {
        importSportLine(subject(t), summary)
    }

    public static func importFields(_ t: TrackerRef?, _ summary: WorkoutSummary?) -> [JSONValue] {
        importFields(subject(t), summary)
    }
}
