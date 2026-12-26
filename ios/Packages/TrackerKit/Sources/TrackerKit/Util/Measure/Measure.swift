// A measure (docs/ios/port/07-utils-units-metrics.md §2.1.5, §2.1.6, §2.1.3,
// §2.1.7, §3.3; `src/utils/units.js`): what a tracker or a column measures,
// whose unit a reader reads it in, and the stored and display numbers.
//
// `measureOf` takes `base` and `scale` from the dimension, never from the
// record (fact 1). The owner of a record is its URI's author: a public URI's
// authority when it is a DID, a space record's DID after the skey (fact 4).
// Where the JS reads its module viewer, Swift takes `viewer:` (C-156);
// `opts.system` and `opts.owner` still win when given.

import Foundation

/// `measureOf`'s object. `base`/`scale` are the dimension's (fact 1).
public struct Measure: Sendable, Hashable {
    public var dimension: MeasureDimension
    /// The owner's pin, only a unit of the dimension.
    public var override: MeasureUnit?
    public var ownerDid: String?
    /// A swim's or a row's distance column only (SPORT_DISTANCE_UNITS).
    public var reads: SportUnits?
    /// A workout's distance column only: its figures drop trailing zeros.
    public var trim: Bool

    public var base: String { dimension.base }
    public var scale: Int { dimension.scale }

    public init(dimension: MeasureDimension, override: MeasureUnit? = nil, ownerDid: String? = nil,
                reads: SportUnits? = nil, trim: Bool = false) {
        self.dimension = dimension
        self.override = override
        self.ownerDid = ownerDid
        self.reads = reads
        self.trim = trim
    }
}

/// What the JS passes as `tracker`: a store record (`{ uri, value }`), a bare
/// value, or a draft spec.
public struct FigureHolder: Sendable, Hashable {
    public var uri: String?
    /// JS `tracker.did` (a draft, a bare spec).
    public var did: String?
    public var value: JSONObject

    public init(uri: String?, did: String? = nil, value: JSONObject) {
        self.uri = uri
        self.did = did
        self.value = value
    }

    /// A store record: its `uri` and `value`.
    public init(_ record: RepoRecord) {
        self.init(uri: record.uri, did: nil, value: record.value)
    }

    /// The JS shape test (`tracker.value && typeof tracker.value === 'object'
    /// ? tracker.value : tracker`): an object `value` is the value (an array
    /// `value` reads as `{}`: no key of it is ever read); else the object is
    /// its own value. `uri` and `did` are read only as strings.
    public init(jsObject o: JSONObject) {
        let value: JSONObject
        switch o["value"] {
        case .object(let v)?: value = v
        case .array?: value = [:]
        default: value = o
        }
        self.init(uri: o["uri"]?.stringValue, did: o["did"]?.stringValue, value: value)
    }
}

/// `opts.field`: a column key or `{ rollup: key }`. `.column("")` is no field
/// (JS falsy); `.rollup("")` measures nothing.
public enum FieldRef: Sendable, Hashable {
    case column(String)
    case rollup(String)
}

/// The JS opts bag. nil = the key absent.
public struct FigureOpts: Sendable, Hashable {
    public var field: FieldRef?
    /// nil: the viewer's system.
    public var system: UnitSystem?
    /// nil: `measure.ownerDid == viewer.did` (with an owner).
    public var owner: Bool?
    /// Force a unit where units.js honours it (fact 12).
    public var unit: MeasureUnit?
    /// nil: the measure's own trim.
    public var trim: Bool?
    public var bare: Bool

    public init(field: FieldRef? = nil, system: UnitSystem? = nil, owner: Bool? = nil,
                unit: MeasureUnit? = nil, trim: Bool? = nil, bare: Bool = false) {
        self.field = field
        self.system = system
        self.owner = owner
        self.unit = unit
        self.trim = trim
        self.bare = bare
    }

    /// JS `{ ...self, ...other }` for the keys `other` sets: its non-nil
    /// values, and `bare` when it is true.
    public func merged(with other: FigureOpts) -> FigureOpts {
        FigureOpts(field: other.field ?? field, system: other.system ?? system, owner: other.owner ?? owner,
                   unit: other.unit ?? unit, trim: other.trim ?? trim, bare: other.bare || bare)
    }
}

extension Units {
    // MARK: A measure (2.1.5)

    /// `didOfUri(uri)`: whose record a URI names. A public URI's authority
    /// when it is a DID; a space record's author (the segment after the skey),
    /// never the space's authority; nil for anything else.
    public static func didOfUri(_ uri: String?) -> String? {
        guard let s = uri, hasPrefix(s, "at://") else { return nil }
        if SpaceURI.isSpace(s) {
            let author = SpaceURI.parse(s)?.did ?? ""
            return hasPrefix(author, "did:") ? author : nil
        }
        let rest = s.utf8.dropFirst(5)
        let authority = String(decoding: rest.prefix { $0 != UInt8(ascii: "/") }, as: UTF8.self)
        return hasPrefix(authority, "did:") ? authority : nil
    }

    /// The first object in `list` whose `key` is `===` the key.
    static func findByKey(_ list: JSONValue?, _ key: String) -> JSONObject? {
        guard case .array(let items)? = list else { return nil }
        for item in items {
            if case .object(let o) = item, isString(o["key"], key) { return o }
        }
        return nil
    }

    /// `measureOf(tracker, fieldKey)`: what a tracker (or one of its form
    /// columns, or a rollup) measures, or nil for a free-text unit. A column
    /// measures only as a number (its `type` falsy or `number`); the tracker
    /// itself only as an amount (`inputMethod` falsy or `value`) and never
    /// while connected. A workout's distance column adds `trim`, and a swim's
    /// or a row's `reads`.
    public static func measureOf(_ t: FigureHolder?, field: FieldRef? = nil) -> Measure? {
        guard let t else { return nil }
        let value = t.value
        let ownerDid = didOfUri(t.uri) ?? t.did
        switch field {
        case .rollup(let key)? where !key.isEmpty:
            return measureOfSpec(findByKey(value["rollups"], key), ownerDid: ownerDid)
        case .rollup?:
            // `{ rollup: '' }` is a truthy object key: the column branch finds nothing.
            return nil
        case .column(let key)? where !key.isEmpty:
            let holder = findByKey(value["fields"], key)
            if let type = holder?["type"], jsTruthy(type), !isString(type, "number") { return nil }
            guard var m = measureOfSpec(holder, ownerDid: ownerDid) else { return nil }
            if m.dimension == .distance, isString(value["entryMode"], "workout") {
                m.reads = sportDistanceUnits[jsString(value["sport"])]
                m.trim = true
            }
            return m
        default:
            if jsTruthy(value["inputMethod"]), !isString(value["inputMethod"], "value") { return nil }
            if jsTruthy(value["connection"]) { return nil }
            return measureOfSpec(value, ownerDid: ownerDid)
        }
    }

    /// `measureOfSpec(spec, ownerDid)`: the same for a bare spec carrying
    /// `dimension` and `unitOverride` (a field, a rollup, a challenge's
    /// template, a draft). A pin that is not a unit of the dimension is no
    /// pin; `""` as the owner is nil.
    public static func measureOfSpec(_ spec: JSONObject?, ownerDid: String? = nil) -> Measure? {
        guard let spec, let d = MeasureDimension.named(spec["dimension"]?.stringValue) else { return nil }
        let pin = MeasureUnit.named(spec["unitOverride"]?.stringValue).flatMap { d.units.contains($0) ? $0 : nil }
        return Measure(dimension: d, override: pin, ownerDid: ownerDid?.isEmpty == false ? ownerDid : nil)
    }

    // MARK: Whose unit (2.1.6)

    /// `displayUnit(measure, opts)`: the unit a measure is read in. The owner
    /// reads their pin; anyone else reads the pin when it is of their system,
    /// else its counterpart; with no pin, a workout sport's own unit or the
    /// system's.
    public static func displayUnit(_ m: Measure?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> MeasureUnit? {
        guard let m else { return nil }
        return unitFor(m, opts, viewer: viewer)
    }

    static func unitFor(_ m: Measure, _ opts: FigureOpts, viewer: UnitsViewer) -> MeasureUnit {
        let system = opts.system ?? viewer.system
        let owner: Bool
        if let o = opts.owner {
            owner = o
        } else if let mine = m.ownerDid, !mine.isEmpty, let did = viewer.did {
            owner = mine.utf8.elementsEqual(did.utf8)
        } else {
            owner = false
        }
        if let pin = m.override, owner { return pin }
        let own = m.reads?[system] ?? m.dimension.unit(system)
        if let pin = m.override {
            return pin.system == system ? pin : m.dimension.counterpart(pin) ?? own
        }
        return own
    }

    /// `opts.unit || displayUnit(measure, opts)`.
    static func forcedUnit(_ m: Measure, _ opts: FigureOpts, viewer: UnitsViewer) -> MeasureUnit {
        opts.unit ?? unitFor(m, opts, viewer: viewer)
    }

    // MARK: Stored and display numbers (2.1.3)

    /// `storedToDisplay(stored, measure, opts)`: a stored integer (base unit,
    /// the dimension's scale) to a REAL figure in the reader's unit (or
    /// `opts.unit`).
    public static func storedToDisplay(_ stored: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double? {
        guard let m else { return nil }
        let n = jsNumber(stored)
        guard n.isFinite else { return nil }
        return forcedUnit(m, opts, viewer: viewer).fromBase(n / Scale.pow10[m.scale])
    }

    public static func storedToDisplay(_ stored: Double, _ m: Measure?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double? {
        storedToDisplay(.double(stored), m, opts, viewer: viewer)
    }

    /// `displayToStored(realDisplay, measure, opts)`: a REAL figure typed in
    /// the reader's unit (or `opts.unit`) to the stored integer,
    /// `Math.round(base * 10^scale)`; nil for nothing typed, a non-finite
    /// figure or one past `Int`.
    public static func displayToStored(_ realDisplay: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Int? {
        guard let m else { return nil }
        guard let base = toBase(realDisplay, forcedUnit(m, opts, viewer: viewer).rawValue) else { return nil }
        return toStored(base, scale: m.scale)
    }

    public static func displayToStored(_ realDisplay: Double, _ m: Measure?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Int? {
        displayToStored(.double(realDisplay), m, opts, viewer: viewer)
    }

    /// `storedToBase(stored, measure)`: a stored integer to a REAL base figure.
    public static func storedToBase(_ stored: JSONValue?, _ m: Measure?) -> Double? {
        let n = jsNumber(stored)
        guard let m, n.isFinite else { return nil }
        return n / Scale.pow10[m.scale]
    }

    public static func storedToBase(_ stored: Double, _ m: Measure?) -> Double? {
        storedToBase(.double(stored), m)
    }

    /// Swift only, no JS twin: a REAL base figure (metres, grams, ml, °C,
    /// m/s) to the stored integer, `jsRound(realBase * 10^scale)`; nil when
    /// not finite or past `Int`. Equal to `displayToStored(.double(x), m,
    /// FigureOpts(unit: base))` wherever the base is a `MeasureUnit`; speed's
    /// m/s is none, hence this (C-161).
    public static func baseToStored(_ realBase: Double, _ m: Measure) -> Int? {
        toStored(realBase, scale: m.scale)
    }

    // MARK: Printing (2.1.7)

    /// `formatMeasure(realBase, measure, opts)`: a REAL base figure as the
    /// reader reads it ("5.23 km", "3.25 mi"). `opts.unit` forces a unit;
    /// `opts.trim` wins over the measure's own; `opts.bare` drops the unit.
    /// `""` for no measure, nothing, or a non-finite figure.
    public static func formatMeasure(_ realBase: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                     viewer: UnitsViewer) -> String {
        guard let m, !isNullish(realBase), jsNumber(realBase).isFinite else { return "" }
        let unit = forcedUnit(m, opts, viewer: viewer)
        let trim = opts.trim ?? m.trim
        let display = toDisplay(realBase, unit.rawValue)
        let s = formatNumberIn(display.map(JSONValue.double), unit.rawValue, trim: trim, locale: viewer.locale)
        return opts.bare ? s : "\(s) \(unit.rawValue)"
    }

    public static func formatMeasure(_ realBase: Double, _ m: Measure?, _ opts: FigureOpts = .init(),
                                     viewer: UnitsViewer) -> String {
        formatMeasure(.double(realBase), m, opts, viewer: viewer)
    }

    /// `formatStoredMeasure(stored, measure, opts)`: a stored integer as the
    /// reader reads it.
    public static func formatStoredMeasure(_ stored: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                           viewer: UnitsViewer) -> String {
        formatMeasure(storedToBase(stored, m).map(JSONValue.double), m, opts, viewer: viewer)
    }

    public static func formatStoredMeasure(_ stored: Double, _ m: Measure?, _ opts: FigureOpts = .init(),
                                           viewer: UnitsViewer) -> String {
        formatStoredMeasure(.double(stored), m, opts, viewer: viewer)
    }
}
