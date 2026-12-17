// Units (docs/ios/port/07-utils-units-metrics.md §1.1, §2.1, §3.2;
// `src/utils/units.js`, D-24, D-25): the tables, the systems, the
// conversions, printing, pace and speed, a measured record's fields and a
// typed unit. The measure half (`measureOf`, `displayUnit`, the stored and
// display numbers, `formatMeasure`) is `Measure.swift`.
//
// The arithmetic is the JS's, operation by operation (07 §0 fact 2): a linear
// unit converts `x * f` to its base and `x / f` back (never `x * (1 / f)`),
// km/h's factor is the double `1 / 3.6`, °F is `((f - 32) * 5) / 9`. Never
// Foundation's `Measurement` (C-161): its factors differ, so stored integers
// would drift from the web's. Every printed figure is en-US (C-159) through
// 06's `JSLocaleNumber.fixed`.
//
// No registry (C-156): where the JS falls back to its module viewer, Swift
// takes `viewer: UnitsViewer` or `system: UnitSystem` without a default.
// `UnitSystem`, `MeasureDimension` and `MeasureUnit` are 01's
// (`Model/Enums.swift`, C-109); this file only extends them (C-157).
//
// A unit or dimension id is looked up as the JS looks up an object's OWN key
// (C-179): the exact code units of a known id, never a prototype name.

import Foundation

// MARK: - The systems

extension UnitSystem {
    /// SYSTEM_WORDS: "Metric", "Imperial".
    public var words: String {
        switch self {
        case .metric: "Metric"
        case .imperial: "Imperial"
        }
    }
}

// MARK: - The dimensions

extension MeasureDimension {
    /// DIMENSION_ORDER: the Measures picker's order (`allCases` is the JS key order).
    public static let pickerOrder: [MeasureDimension] = [.distance, .mass, .volume, .length, .elevation, .temperature, .speed]

    /// The dimension's label; mass is "Weight" ("Measure as weight").
    public var label: String {
        switch self {
        case .distance: "Distance"
        case .elevation: "Elevation"
        case .length: "Length"
        case .mass: "Weight"
        case .volume: "Volume"
        case .temperature: "Temperature"
        case .speed: "Speed"
        }
    }

    /// The base unit a record stores: "m", "m", "m", "g", "ml", "°C", "m/s".
    /// Speed's `m/s` is no `MeasureUnit`, so this is a `String`.
    public var base: String {
        switch self {
        case .distance, .elevation, .length: "m"
        case .mass: "g"
        case .volume: "ml"
        case .temperature: "°C"
        case .speed: "m/s"
        }
    }

    /// The fixed scale a record stores at: 3, 3, 4, 1, 1, 2, 3.
    public var scale: Int {
        switch self {
        case .distance, .elevation, .speed: 3
        case .length: 4
        case .mass, .volume: 1
        case .temperature: 2
        }
    }

    /// `dim.metric` / `dim.imperial`: the unit a system reads with no pin.
    public func unit(_ system: UnitSystem) -> MeasureUnit {
        switch (self, system) {
        case (.distance, .metric): .km
        case (.distance, .imperial): .mi
        case (.elevation, .metric): .m
        case (.elevation, .imperial): .ft
        case (.length, .metric): .cm
        case (.length, .imperial): .inch
        case (.mass, .metric): .kg
        case (.mass, .imperial): .lb
        case (.volume, .metric): .ml
        case (.volume, .imperial): .flOz
        case (.temperature, .metric): .celsius
        case (.temperature, .imperial): .fahrenheit
        case (.speed, .metric): .kmh
        case (.speed, .imperial): .mph
        }
    }

    /// The pins an owner may choose, in picker order.
    public var units: [MeasureUnit] {
        switch self {
        case .distance: [.km, .mi, .m, .yd]
        case .elevation: [.m, .ft]
        case .length: [.cm, .inch, .mm, .m, .ft]
        case .mass: [.kg, .lb, .g, .oz]
        case .volume: [.ml, .litre, .flOz]
        case .temperature: [.celsius, .fahrenheit]
        case .speed: [.kmh, .mph]
        }
    }

    /// `dim.counterpart[unit]`: the unit a reader on the other system reads a
    /// pin as (yards read as metres on metric); nil for a unit not of this dimension.
    public func counterpart(_ unit: MeasureUnit) -> MeasureUnit? {
        switch (self, unit) {
        case (.distance, .km): .mi
        case (.distance, .mi): .km
        case (.distance, .m): .yd
        case (.distance, .yd): .m
        case (.elevation, .m): .ft
        case (.elevation, .ft): .m
        case (.length, .cm): .inch
        case (.length, .inch): .cm
        case (.length, .mm): .inch
        case (.length, .m): .ft
        case (.length, .ft): .m
        case (.mass, .kg): .lb
        case (.mass, .lb): .kg
        case (.mass, .g): .oz
        case (.mass, .oz): .g
        case (.volume, .ml): .flOz
        case (.volume, .litre): .flOz
        case (.volume, .flOz): .ml
        case (.temperature, .celsius): .fahrenheit
        case (.temperature, .fahrenheit): .celsius
        case (.speed, .kmh): .mph
        case (.speed, .mph): .kmh
        default: nil
        }
    }

    /// The dimension an id names: an own key of the JS `DIMENSIONS`, matched
    /// by its exact code units (C-179).
    static func named(_ id: String?) -> MeasureDimension? {
        guard let id, let d = MeasureDimension(rawValue: id), d.rawValue.utf8.elementsEqual(id.utf8) else { return nil }
        return d
    }
}

// MARK: - The units

extension MeasureUnit {
    /// km/h's factor: the double `1 / 3.6` (0.2777777777777778), computed once.
    private static let kmhFactor = 1.0 / 3.6

    /// The unit's family (its base): "m", "g", "ml", "C" or "mps".
    var family: String {
        switch self {
        case .km, .m, .cm, .mm, .mi, .yd, .ft, .inch: "m"
        case .kg, .g, .lb, .oz: "g"
        case .ml, .litre, .flOz: "ml"
        case .celsius, .fahrenheit: "C"
        case .kmh, .mph: "mps"
        }
    }

    public var system: UnitSystem {
        switch self {
        case .km, .m, .cm, .mm, .kg, .g, .ml, .litre, .celsius, .kmh: .metric
        case .mi, .yd, .ft, .inch, .lb, .oz, .flOz, .fahrenheit, .mph: .imperial
        }
    }

    /// How many places a figure in this unit shows.
    public var decimals: Int {
        switch self {
        case .km, .mi, .litre: 2
        case .m, .yd, .ft, .g, .ml: 0
        case .cm, .mm, .inch, .kg, .lb, .oz, .flOz, .celsius, .fahrenheit, .kmh, .mph: 1
        }
    }

    /// One nudge of a picker in this unit.
    public var step: Double {
        switch self {
        case .km, .mi, .kg, .lb, .oz, .litre, .celsius, .fahrenheit, .kmh, .mph: 0.1
        case .m, .yd, .ft, .g, .flOz: 1
        case .cm, .mm, .inch: 0.5
        case .ml: 10
        }
    }

    /// The unit's words for a screen reader or a settings row.
    public var words: String {
        switch self {
        case .km: "kilometres"
        case .m: "metres"
        case .cm: "centimetres"
        case .mm: "millimetres"
        case .mi: "miles"
        case .yd: "yards"
        case .ft: "feet"
        case .inch: "inches"
        case .kg: "kilograms"
        case .g: "grams"
        case .lb: "pounds"
        case .oz: "ounces"
        case .ml: "millilitres"
        case .litre: "litres"
        case .flOz: "fluid ounces"
        case .celsius: "degrees Celsius"
        case .fahrenheit: "degrees Fahrenheit"
        case .kmh: "kilometres an hour"
        case .mph: "miles an hour"
        }
    }

    /// `lin(f)`'s f; nil for °F, which is affine.
    public var factor: Double? {
        switch self {
        case .km, .kg, .litre: 1000
        case .m, .g, .ml, .celsius: 1
        case .cm: 0.01
        case .mm: 0.001
        case .mi: 1609.344
        case .yd: 0.9144
        case .ft: 0.3048
        case .inch: 0.0254
        case .lb: 453.59237
        case .oz: 28.349523125
        case .flOz: 29.5735295625
        case .kmh: MeasureUnit.kmhFactor
        case .mph: 0.44704
        case .fahrenheit: nil
        }
    }

    /// A figure in this unit to its base: `x * f`; °F `((x - 32) * 5) / 9`.
    public func toBase(_ x: Double) -> Double {
        guard let f = factor else { return ((x - 32) * 5) / 9 }
        return x * f
    }

    /// A base figure in this unit: `x / f`; °F `(x * 9) / 5 + 32`.
    public func fromBase(_ x: Double) -> Double {
        guard let f = factor else { return (x * 9) / 5 + 32 }
        return x / f
    }

    /// The unit an id names: an own key of the JS `UNITS`, matched by its
    /// exact code units (C-179).
    static func named(_ id: String?) -> MeasureUnit? {
        guard let id, let u = MeasureUnit(rawValue: id), u.rawValue.utf8.elementsEqual(id.utf8) else { return nil }
        return u
    }
}

// MARK: - Small value types

/// A workout sport's own distance units (`SPORT_DISTANCE_UNITS[sport]`).
public struct SportUnits: Sendable, Hashable {
    public let metric: MeasureUnit
    public let imperial: MeasureUnit

    public init(metric: MeasureUnit, imperial: MeasureUnit) {
        self.metric = metric
        self.imperial = imperial
    }

    public subscript(_ system: UnitSystem) -> MeasureUnit {
        switch system {
        case .metric: metric
        case .imperial: imperial
        }
    }
}

/// `recogniseUnit`'s `{ dimension, unit }`.
public struct RecognisedUnit: Sendable, Hashable {
    public let dimension: MeasureDimension
    public let unit: MeasureUnit

    public init(dimension: MeasureDimension, unit: MeasureUnit) {
        self.dimension = dimension
        self.unit = unit
    }
}

/// Who is reading, and in which system (C-156): the JS registry as a value.
/// Built by 02's `TrackerStore.unitsViewer`; tests build their own.
public struct UnitsViewer: Sendable, Hashable {
    /// Resolved: `preferences.units`, else the device's region.
    public var system: UnitSystem
    /// The signed-in DID; nil signed out. `""` is stored as nil, as the JS
    /// registry stores it (`typeof did === 'string' && did ? did : null`).
    public var did: String?

    public init(system: UnitSystem, did: String?) {
        self.system = system
        self.did = did?.isEmpty == false ? did : nil
    }
}

// MARK: - Units

public enum Units {
    /// SYSTEMS, in order.
    public static let systems: [UnitSystem] = [.metric, .imperial]

    /// SPORT_DISTANCE_UNITS, keyed by the raw sport ("swim", "row"): a swim's
    /// and a row's distance read in metres or yards. 09's `Workout.SPORTS`
    /// `distanceDisplay` must agree (09's tests assert it).
    public static let sportDistanceUnits: [String: SportUnits] = [
        "swim": SportUnits(metric: .m, imperial: .yd),
        "row": SportUnits(metric: .m, imperial: .yd),
    ]

    /// IMPERIAL_REGIONS: the US, Liberia, Myanmar, and the US territories.
    public static let imperialRegions: Set<String> = ["US", "LR", "MM", "PR", "GU", "VI", "AS", "MP", "UM"]

    /// The one print locale (C-159).
    public static let enUS = Locale(identifier: "en_US")

    /// `isDimension(id)`: a string naming a dimension (own key).
    public static func isDimension(_ id: String?) -> Bool {
        MeasureDimension.named(id) != nil
    }

    /// `isUnitOf(unitId, dimension)`: the unit is one of the dimension's pins.
    public static func isUnitOf(_ unit: String?, _ dimension: String?) -> Bool {
        guard let d = MeasureDimension.named(dimension), let u = MeasureUnit.named(unit) else { return false }
        return d.units.contains(u)
    }

    /// `unitsForDimension(dimension)`: its pins in picker order; `[]` for anything else.
    public static func unitsForDimension(_ dimension: String?) -> [MeasureUnit] {
        MeasureDimension.named(dimension)?.units ?? []
    }

    // MARK: Systems (2.1.4)

    /// `defaultSystem(locale)`: the region a BCP 47 tag names, against
    /// IMPERIAL_REGIONS. As the JS: a tag `Intl.Locale` accepts (structurally
    /// valid, `LocaleTag.parse`) reads its region subtag, canonicalized
    /// (`en-840` and `en-BU` read US and MM, `cal-582` MP), else its likely
    /// region (`Locale.Language.maximalIdentifier` of the language, a
    /// deprecated code read as its replacement: `en` → US, `bur` → `my` → MM,
    /// a language with no likely region gives none); a tag it refuses (`en_US`,
    /// `en_GB@rg=uszzzz`) reads the first `-` or `_` followed by two ASCII
    /// letters and a word boundary. Empty after JS trim: metric.
    public static func defaultSystem(identifier: String?) -> UnitSystem {
        let tag = JSText.trim(identifier ?? "")
        if tag.isEmpty { return .metric }
        let region: String
        if let parsed = LocaleTag.parse(tag) {
            let likely = {
                let max = Locale.Language(identifier: parsed.languageAndScript).maximalIdentifier
                return Locale.Language(identifier: max).region.map { LocaleTag.canonicalRegion($0.identifier) }
            }
            if let r = parsed.region {
                region = LocaleTag.canonicalRegion(r, likely: likely)
            } else {
                region = likely() ?? ""
            }
        } else {
            region = LocaleTag.fallbackRegion(tag) ?? ""
        }
        return imperialRegions.contains(region.uppercased()) ? .imperial : .metric
    }

    /// Swift only (C-158): the device's system from the Region setting. A
    /// locale with a region (the `rg` extension honoured: `en_GB@rg=uszzzz`
    /// is US) reads it against IMPERIAL_REGIONS; one with none
    /// (`en`) reads `defaultSystem(identifier:)`. Never `Locale.measurementSystem`.
    public static func deviceSystem(locale: Locale) -> UnitSystem {
        if let region = locale.region?.identifier {
            return imperialRegions.contains(region.uppercased()) ? .imperial : .metric
        }
        return defaultSystem(identifier: locale.identifier)
    }

    /// `resolveSystem(pref, locale)`: a valid preference, else the tag's system.
    public static func resolveSystem(_ pref: String?, identifier: String?) -> UnitSystem {
        system(named: pref) ?? defaultSystem(identifier: identifier)
    }

    /// `systemFromPreference(pref)`: a valid preference, else the device's (C-158).
    public static func systemFromPreference(_ pref: String?, locale: Locale) -> UnitSystem {
        system(named: pref) ?? deviceSystem(locale: locale)
    }

    /// `SYSTEMS.includes(pref) ? pref : nil`.
    static func system(named pref: String?) -> UnitSystem? {
        guard let pref, let s = UnitSystem(rawValue: pref), s.rawValue.utf8.elementsEqual(pref.utf8) else { return nil }
        return s
    }

    // MARK: Conversions (2.1.3)

    /// `toDisplay(realBase, unitId)`: a real base figure in the unit; nil for
    /// an unknown unit or a non-finite `Number(realBase)` (`.null` is 0, nil NaN).
    public static func toDisplay(_ realBase: JSONValue?, _ unit: String?) -> Double? {
        let n = jsNumber(realBase)
        guard let u = MeasureUnit.named(unit), n.isFinite else { return nil }
        return u.fromBase(n)
    }

    public static func toDisplay(_ realBase: Double, _ unit: String?) -> Double? {
        toDisplay(.double(realBase), unit)
    }

    /// `toBase(realDisplay, unitId)`: a real figure in the unit, to base.
    public static func toBase(_ realDisplay: JSONValue?, _ unit: String?) -> Double? {
        let n = jsNumber(realDisplay)
        guard let u = MeasureUnit.named(unit), n.isFinite else { return nil }
        return u.toBase(n)
    }

    public static func toBase(_ realDisplay: Double, _ unit: String?) -> Double? {
        toBase(.double(realDisplay), unit)
    }

    /// `decimalsFor(unitId)`: the unit's places; 0 for an unknown unit.
    public static func decimalsFor(_ unit: String?) -> Int {
        MeasureUnit.named(unit)?.decimals ?? 0
    }

    /// `stepFor(unitId)`: the unit's nudge; 1 for an unknown unit.
    public static func stepFor(_ unit: String?) -> Double {
        MeasureUnit.named(unit)?.step ?? 1
    }

    /// `unitWords(unitId)`: the unit's words, else the id, else `""`.
    public static func unitWords(_ unit: String?) -> String {
        MeasureUnit.named(unit)?.words ?? unit ?? ""
    }

    // MARK: Printing (2.1.7)

    /// `formatNumberIn(realDisplay, unitId, { trim })`: grouped en-US at the
    /// unit's places (0 for an unknown unit), half away from zero on the
    /// shortest decimal; `trim` drops trailing zeros when there is a `.`; a
    /// lone `-0`, `-0.0`… loses its minus. `""` for nil, `.null` or a
    /// non-finite number.
    public static func formatNumberIn(_ realDisplay: JSONValue?, _ unit: String?, trim: Bool = false) -> String {
        let n = jsNumber(realDisplay)
        if isNullish(realDisplay) || !n.isFinite { return "" }
        var s = groupNumber(n, decimalsFor(unit))
        if trim { s = trimZeros(s) }
        return dropNegativeZero(s)
    }

    public static func formatNumberIn(_ realDisplay: Double, _ unit: String?, trim: Bool = false) -> String {
        formatNumberIn(.double(realDisplay), unit, trim: trim)
    }

    /// `groupNumber(n, d)`: `n.toLocaleString('en-US', { min/max d })` (C-159).
    static func groupNumber(_ n: Double, _ decimals: Int) -> String {
        JSLocaleNumber.fixed(n, digits: decimals, locale: enUS)
    }

    /// `s.includes('.') ? s.replace(/\.?0+$/, '') : s`.
    static func trimZeros(_ s: String) -> String {
        guard s.utf8.contains(UInt8(ascii: ".")) else { return s }
        var bytes = Array(s.utf8)
        var zeros = 0
        while let last = bytes.last, last == UInt8(ascii: "0") {
            bytes.removeLast()
            zeros += 1
        }
        guard zeros > 0 else { return s }
        if bytes.last == UInt8(ascii: ".") { bytes.removeLast() }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// `/^-0(\.0+)?$/.test(s) ? s.slice(1) : s`.
    static func dropNegativeZero(_ s: String) -> String {
        let b = Array(s.utf8)
        guard b.count >= 2, b[0] == UInt8(ascii: "-"), b[1] == UInt8(ascii: "0") else { return s }
        if b.count == 2 { return String(s.dropFirst()) }
        guard b.count >= 4, b[2] == UInt8(ascii: "."), b[3...].allSatisfy({ $0 == UInt8(ascii: "0") }) else { return s }
        return String(s.dropFirst())
    }

    // MARK: Pace and speed (2.1.8)

    /// `paceUnit(system)`: what a pace is read per, km or mi.
    public static func paceUnit(_ system: UnitSystem) -> MeasureUnit {
        system == .imperial ? .mi : .km
    }

    /// `formatPace(seconds, metres, { per, count, bare, system })`: "5:30 /km",
    /// "1:52 /100 m". `""` unless both are finite and above zero. `per`
    /// defaults to the system's pace unit; a `count` that is not above zero
    /// (or nil) reads per 1. The clock is 04's `clockText` of
    /// `s / (m / (per.toBase(1) * count))`, `"0:00"` when that rounds to nothing.
    public static func formatPace(seconds: JSONValue?, metres: JSONValue?, per: MeasureUnit? = nil,
                                  count: Double? = nil, bare: Bool = false, system: UnitSystem) -> String {
        let s = jsNumber(seconds)
        let m = jsNumber(metres)
        guard s.isFinite, m.isFinite, s > 0, m > 0 else { return "" }
        let unit = per ?? paceUnit(system)
        let c = count.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 1
        let text = DurationText.clockText(s / (m / (unit.toBase(1) * c)))
        let clock = text.isEmpty ? "0:00" : text
        if bare { return clock }
        return "\(clock) /\(c != 1 ? "\(jsNumberString(c)) " : "")\(unit.rawValue)"
    }

    public static func formatPace(seconds: Double, metres: Double, per: MeasureUnit? = nil,
                                  count: Double? = nil, bare: Bool = false, system: UnitSystem) -> String {
        formatPace(seconds: .double(seconds), metres: .double(metres), per: per, count: count, bare: bare, system: system)
    }

    /// `formatSpeed(seconds, metres, { trim, bare, system })`: "30.0 km/h",
    /// always in the system's speed unit. `""` unless both are finite, the
    /// seconds above zero and the metres not below it.
    public static func formatSpeed(seconds: JSONValue?, metres: JSONValue?, trim: Bool? = nil,
                                   bare: Bool = false, system: UnitSystem) -> String {
        let s = jsNumber(seconds)
        let m = jsNumber(metres)
        guard s.isFinite, m.isFinite, s > 0, m >= 0 else { return "" }
        let speed = Measure(dimension: .speed)
        let opts = FigureOpts(unit: MeasureDimension.speed.unit(system), trim: trim, bare: bare)
        // A forced unit never reads the viewer.
        return formatMeasure(.double(m / s), speed, opts, viewer: UnitsViewer(system: system, did: nil))
    }

    public static func formatSpeed(seconds: Double, metres: Double, trim: Bool? = nil,
                                   bare: Bool = false, system: UnitSystem) -> String {
        formatSpeed(seconds: .double(seconds), metres: .double(metres), trim: trim, bare: bare, system: system)
    }

    // MARK: Record fields (2.1.9)

    /// `measureFields(dimension, picked, system)`: the record patch for a
    /// measured tracker or column: `dimension`, the base `unit`, the `scale`
    /// (`.int`), and `unitOverride` only when `picked` is a unit of the
    /// dimension other than the system's own. nil for an unknown dimension.
    public static func measureFields(_ dimension: String?, picked: String?, system: UnitSystem) -> JSONObject? {
        guard let d = MeasureDimension.named(dimension) else { return nil }
        var out: JSONObject = ["dimension": .string(d.rawValue), "unit": .string(d.base), "scale": .int(d.scale)]
        if let p = picked, !p.isEmpty, let u = MeasureUnit.named(p), d.units.contains(u), u != d.unit(system) {
            out["unitOverride"] = .string(u.rawValue)
        }
        return out
    }

    /// `pickedUnit(spec, system)`: the unit an owner sees picked (their pin,
    /// else their system's); nil when the spec measures nothing.
    public static func pickedUnit(_ spec: JSONObject?, system: UnitSystem) -> MeasureUnit? {
        guard let spec, let d = MeasureDimension.named(spec["dimension"]?.stringValue) else { return nil }
        if let pin = spec["unitOverride"]?.stringValue, let u = MeasureUnit.named(pin), d.units.contains(u) { return u }
        return d.unit(system)
    }

    // MARK: Typed units (2.1.10)

    /// UNIT_WORDS, in the JS order.
    static let unitWordTable: [(MeasureUnit, [String])] = [
        (.km, ["km", "kms", "kilometer", "kilometers", "kilometre", "kilometres"]),
        (.mi, ["mi", "mile", "miles"]),
        (.m, ["m", "meter", "meters", "metre", "metres"]),
        (.yd, ["yd", "yds", "yard", "yards"]),
        (.ft, ["ft", "foot", "feet"]),
        (.cm, ["cm", "cms", "centimeter", "centimeters", "centimetre", "centimetres"]),
        (.mm, ["mm", "millimeter", "millimeters", "millimetre", "millimetres"]),
        (.inch, ["in", "inch", "inches"]),
        (.kg, ["kg", "kgs", "kilo", "kilos", "kilogram", "kilograms"]),
        (.g, ["g", "gram", "grams", "gramme", "grammes"]),
        (.lb, ["lb", "lbs", "pound", "pounds"]),
        (.oz, ["oz", "ounce", "ounces"]),
        (.ml, ["ml", "milliliter", "milliliters", "millilitre", "millilitres"]),
        (.litre, ["l", "liter", "liters", "litre", "litres"]),
        (.flOz, ["fl oz", "floz", "fl. oz", "fluid ounce", "fluid ounces"]),
        (.celsius, ["°c", "celsius", "degc", "deg c"]),
        (.fahrenheit, ["°f", "fahrenheit", "degf", "deg f"]),
        (.kmh, ["km/h", "kmh", "kph", "kmph"]),
        (.mph, ["mph", "mi/h"]),
    ]

    /// WORD_TO_UNIT, keyed by each word's UTF-8 bytes (a JS `Map` key matches
    /// code units, not canonically equivalent text).
    static let wordToUnit: [[UInt8]: MeasureUnit] = {
        var out: [[UInt8]: MeasureUnit] = [:]
        for (unit, words) in unitWordTable {
            for w in words { out[Array(w.utf8)] = unit }
        }
        return out
    }()

    /// FAMILY_DIMENSION: a metre-family unit's one obvious dimension.
    static let familyDimension: [MeasureUnit: MeasureDimension] = [
        .km: .distance, .mi: .distance, .yd: .distance, .m: .distance,
        .ft: .elevation, .cm: .length, .mm: .length, .inch: .length,
    ]

    /// `recogniseUnit(text, hint)`: a typed unit the app converts, as `{
    /// dimension, unit }`. The key is the text JS-trimmed, lowercased, then
    /// each run of JS whitespace one space, matched whole against the word
    /// table. A hint wins when the unit belongs to it ("m" with hint
    /// elevation); else "m" and the other metre words read their family's
    /// dimension ("ft" elevation, "in", "cm", "mm" length).
    public static func recogniseUnit(_ text: String?, hint: String? = nil) -> RecognisedUnit? {
        let key = JSText.collapseWS(JSText.trim(text ?? "").lowercased())
        guard !key.isEmpty, let unit = wordToUnit[Array(key.utf8)] else { return nil }
        if let hint, !hint.isEmpty, let d = MeasureDimension.named(hint), d.units.contains(unit) {
            return RecognisedUnit(dimension: d, unit: unit)
        }
        let dimension: MeasureDimension
        switch unit.family {
        case "m": dimension = familyDimension[unit] ?? .distance
        case "g": dimension = .mass
        case "ml": dimension = .volume
        case "C": dimension = .temperature
        default: dimension = .speed
        }
        return dimension.units.contains(unit) ? RecognisedUnit(dimension: dimension, unit: unit) : nil
    }

    // MARK: Helpers shared by the measured-figure files

    /// JS `x == null`: undefined (nil) or null.
    static func isNullish(_ v: JSONValue?) -> Bool {
        switch v {
        case nil, .null?: true
        default: false
        }
    }

    /// JS `a === b` on two JSON values: strings by code units, numbers by
    /// value (NaN never), `null`, booleans; an array or an object is never
    /// `===` another decoded one (identity).
    static func jsSame(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        switch (a, b) {
        case (nil, nil), (.null?, .null?): return true
        case let (.bool(x)?, .bool(y)?): return x == y
        case let (.string(x)?, .string(y)?): return x.utf8.elementsEqual(y.utf8)
        case (.int?, .int?), (.int?, .double?), (.double?, .int?), (.double?, .double?):
            return jsNumber(a) == jsNumber(b)
        default: return false
        }
    }

    /// JS `v === 'text'`.
    static func isString(_ v: JSONValue?, _ text: String) -> Bool {
        if case .string(let s)? = v { return s.utf8.elementsEqual(text.utf8) }
        return false
    }

    /// JS `s.startsWith(prefix)` on code units.
    static func hasPrefix(_ s: String, _ prefix: String) -> Bool {
        s.utf8.starts(with: prefix.utf8)
    }
}

// MARK: - BCP 47 tags, as `Intl.Locale` reads them

/// What `defaultSystem` needs of `new Intl.Locale(tag)`: whether V8 accepts
/// the tag (ECMA-402 IsStructurallyValidLanguageTag: a Unicode BCP 47 locale
/// identifier, `-` separators only, no duplicate singleton or variant), its
/// region subtag, and the region aliases that canonicalization maps into
/// IMPERIAL_REGIONS. The likely region of a tag with none is Foundation's
/// (ICU's likely subtags, as V8's `maximize()`).
enum LocaleTag {
    struct Parsed: Sendable, Hashable {
        /// `language[-script]`, lowercased, with a deprecated language code
        /// replaced (`languageAliases`), for the likely subtags.
        var languageAndScript: String
        /// The region subtag as written (2 letters or 3 digits), or nil.
        var region: String?
    }

    /// The tag's language, script and region when V8's `Intl.Locale` accepts
    /// it, else nil (V8 throws a RangeError).
    static func parse(_ tag: String) -> Parsed? {
        let subtags = tag.split(separator: "-", omittingEmptySubsequences: false).map { Array($0.utf8) }
        guard subtags.allSatisfy({ !$0.isEmpty && $0.allSatisfy(isAlnum) }) else { return nil }
        var i = 0
        let n = subtags.count
        func lower(_ b: [UInt8]) -> String { String(decoding: b.map(lowerByte), as: UTF8.self) }

        // unicode_language_id: language (script)? (region)? (variant)*
        guard isLanguage(subtags[0]) else { return nil }
        let language = lower(subtags[0])
        var head = languageAliases[language] ?? language
        i = 1
        if i < n, isScript(subtags[i]) {
            head += "-" + lower(subtags[i])
            i += 1
        }
        var region: String?
        if i < n, isRegion(subtags[i]) {
            region = String(decoding: subtags[i].map(upperByte), as: UTF8.self)
            i += 1
        }
        var variants = Set<String>()
        while i < n, isVariant(subtags[i]) {
            guard variants.insert(lower(subtags[i])).inserted else { return nil }
            i += 1
        }

        // extensions* pu_extensions?
        var singletons = Set<UInt8>()
        while i < n {
            let s = subtags[i]
            guard s.count == 1 else { return nil }
            let key = lowerByte(s[0])
            i += 1
            if key == UInt8(ascii: "x") {
                guard i < n else { return nil }
                while i < n {
                    guard subtags[i].count <= 8 else { return nil }
                    i += 1
                }
                break
            }
            guard singletons.insert(key).inserted else { return nil }
            switch key {
            case UInt8(ascii: "u"):
                guard parseUnicodeExtension(subtags, &i) else { return nil }
            case UInt8(ascii: "t"):
                guard parseTransformedExtension(subtags, &i) else { return nil }
            default:
                var count = 0
                while i < n, subtags[i].count >= 2, subtags[i].count <= 8 {
                    i += 1
                    count += 1
                }
                guard count > 0 else { return nil }
            }
        }
        return Parsed(languageAndScript: head, region: region)
    }

    /// `-u`: `(attribute)+ (keyword)*` or `(keyword)+`; attribute
    /// alphanum{3,8}; keyword = key (alphanum alpha) then types alphanum{3,8}.
    private static func parseUnicodeExtension(_ subtags: [[UInt8]], _ i: inout Int) -> Bool {
        let n = subtags.count
        var parts = 0
        var sawKey = false
        while i < n, subtags[i].count > 1 {
            let s = subtags[i]
            if s.count == 2 {
                guard isAlpha(s[1]) else { return false }
                sawKey = true
            } else if s.count <= 8 {
                // An attribute before the first key, else a key's type.
                _ = sawKey
            } else {
                return false
            }
            parts += 1
            i += 1
        }
        return parts > 0
    }

    /// `-t`: `tlang (tfield)*` or `(tfield)+`; tlang = language (script)?
    /// (region)? (variant)*; tfield = tkey (alpha digit) then tvalue+
    /// (alphanum{3,8}).
    private static func parseTransformedExtension(_ subtags: [[UInt8]], _ i: inout Int) -> Bool {
        let n = subtags.count
        var parts = 0
        if i < n, isLanguage(subtags[i]) {
            i += 1
            parts += 1
            if i < n, isScript(subtags[i]) { i += 1 }
            if i < n, isRegion(subtags[i]) { i += 1 }
            var variants = Set<[UInt8]>()
            while i < n, isVariant(subtags[i]) {
                guard variants.insert(subtags[i].map(lowerByte)).inserted else { return false }
                i += 1
            }
        }
        while i < n, subtags[i].count == 2 {
            let k = subtags[i]
            guard isAlpha(k[0]), isDigit(k[1]) else { return false }
            i += 1
            var values = 0
            while i < n, subtags[i].count >= 3, subtags[i].count <= 8 {
                i += 1
                values += 1
            }
            guard values > 0 else { return false }
            parts += 1
        }
        return parts > 0 && (i == n || subtags[i].count == 1)
    }

    /// The region canonicalization can change the outcome of: the deprecated
    /// codes and the numeric codes CLDR aliases into IMPERIAL_REGIONS
    /// (`en-BU` and `en-104` are MM, `en-840` US, `en-JT` UM), and the two
    /// aliases with several replacements one of which is in the table
    /// (`582` and `PC`, the Pacific Islands trust territory: FM, MH, MP or
    /// PW), which take the language's likely region when it is one of them,
    /// else the first (`cal-582` is MP, `en-582` FM). Any other alias maps to
    /// a region outside the table, as its code already is.
    static func canonicalRegion(_ region: String, likely: () -> String? = { nil }) -> String {
        let r = region.uppercased()
        if r == "582" || r == "PC" {
            if let l = likely(), ["FM", "MH", "MP", "PW"].contains(l) { return l }
            return "FM"
        }
        return regionAliases[r] ?? r
    }

    /// The deprecated language codes (CLDR's languageAlias, which
    /// `Intl.Locale` applies before `maximize`) whose replacement's likely
    /// region is in IMPERIAL_REGIONS while the code itself has none in
    /// Foundation's data (`bur`, the ISO 639-2/B code for Burmese, reads
    /// `my`, so MM). Every other alias reads the same system either way
    /// (checked over every two- and three-letter code against Node 22).
    static let languageAliases: [String: String] = [
        "ayx": "nun", "bur": "my", "ccq": "rki", "cka": "cmr", "cmk": "xch", "esk": "ik", "gbo": "grb",
        "kdv": "zkd", "kpp": "jkm", "mof": "xnt", "umu": "del", "xpe": "kpe", "ybd": "rki",
    ]

    private static let regionAliases: [String: String] = [
        "BU": "MM", "JT": "UM", "MI": "UM", "PU": "UM", "WK": "UM",
        "840": "US", "430": "LR", "104": "MM", "630": "PR", "316": "GU",
        "850": "VI", "016": "AS", "580": "MP", "581": "UM",
    ]

    /// The JS fallback for a tag `Intl.Locale` refuses:
    /// `/[-_]([A-Za-z]{2})\b/.exec(tag)?.[1]`.
    static func fallbackRegion(_ tag: String) -> String? {
        let b = Array(tag.utf8)
        var i = 0
        while i + 2 < b.count {
            if b[i] == UInt8(ascii: "-") || b[i] == UInt8(ascii: "_"), isAlpha(b[i + 1]), isAlpha(b[i + 2]),
               i + 3 == b.count || !isWordByte(b[i + 3]) {
                return String(decoding: b[(i + 1)...(i + 2)], as: UTF8.self)
            }
            i += 1
        }
        return nil
    }

    // MARK: Subtag shapes (ASCII, case-insensitive)

    private static func isLanguage(_ s: [UInt8]) -> Bool {
        (s.count == 2 || s.count == 3 || (5...8).contains(s.count)) && s.allSatisfy(isAlpha)
    }

    private static func isScript(_ s: [UInt8]) -> Bool {
        s.count == 4 && s.allSatisfy(isAlpha)
    }

    private static func isRegion(_ s: [UInt8]) -> Bool {
        (s.count == 2 && s.allSatisfy(isAlpha)) || (s.count == 3 && s.allSatisfy(isDigit))
    }

    private static func isVariant(_ s: [UInt8]) -> Bool {
        (5...8).contains(s.count) || (s.count == 4 && isDigit(s[0]))
    }

    private static func isAlpha(_ b: UInt8) -> Bool {
        (0x41...0x5A).contains(b) || (0x61...0x7A).contains(b)
    }

    private static func isDigit(_ b: UInt8) -> Bool {
        (0x30...0x39).contains(b)
    }

    private static func isAlnum(_ b: UInt8) -> Bool {
        isAlpha(b) || isDigit(b)
    }

    /// A JS regex word character: `[A-Za-z0-9_]`.
    private static func isWordByte(_ b: UInt8) -> Bool {
        isAlnum(b) || b == UInt8(ascii: "_")
    }

    private static func lowerByte(_ b: UInt8) -> UInt8 {
        (0x41...0x5A).contains(b) ? b + 0x20 : b
    }

    private static func upperByte(_ b: UInt8) -> UInt8 {
        (0x61...0x7A).contains(b) ? b - 0x20 : b
    }
}
