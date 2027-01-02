// Figure helpers (docs/ios/port/07-utils-units-metrics.md §2.3, §3.4;
// `src/utils/figureHelpers.js`, P8.1): the shapes several screens build over
// the figures adapter, kept in one place so a measured tracker reads the same
// way on every screen. Every helper returns nil (or `""` for an input's text)
// for a free-text tracker, so a caller keeps its own formatting for it:
//
//     FigureHelpers.measuredOf(t, cur, target, viewer: v) ?? "<the old text>"
//
// Pass the record whenever there is one, so its owner reads their pin and
// everyone else its counterpart (D-25).
//
// `statusFigureOpts` reads a derived goal status's `type` and `unit`: the
// public overloads take 04's `GoalStatus` (`Util/Goals/GoalEngine.swift`),
// each one line over the internal form over those two strings.

import Foundation

/// `measuredChange`'s `{ zero, sign, text, display }`.
public struct MeasuredChange: Sendable, Hashable {
    /// True when the change prints as nothing at the reader's places.
    public var zero: Bool
    /// "+" or "−" (U+2212).
    public var sign: String
    /// The magnitude with its unit: "5.90 km".
    public var text: String
    /// The raw difference of display numbers.
    public var display: Double

    public init(zero: Bool, sign: String, text: String, display: Double) {
        self.zero = zero
        self.sign = sign
        self.text = text
        self.display = display
    }
}

/// A `typedToStored` seed: `{ stored, display? }`.
public struct FigureSeed: Sendable, Hashable {
    /// Used only when a JS integer.
    public var stored: JSONValue?
    /// nil or `.null`: `storedToDisplayNumber(stored)`.
    public var display: JSONValue?

    public init(stored: JSONValue?, display: JSONValue? = nil) {
        self.stored = stored
        self.display = display
    }
}

/// The feed item's denormalised tracker fields (06 `FeedItem.figureFields`,
/// C-160). nil is the JS key absent (or null).
public struct FigureItemFields: Sendable, Hashable {
    public var tracker: RepoRecord?
    public var trackerUri: String?
    public var uri: String?
    public var inputMethod: String?
    public var unit: String?
    public var scale: Int?
    public var dimension: String?
    public var unitOverride: String?
    /// The tracker's raw `#field` objects.
    public var fieldSchema: [JSONValue]?
    public var entryMode: String?
    public var sport: String?
    /// What a tracker that counts itself counts (`#connection`).
    public var connection: JSONObject?

    public init(tracker: RepoRecord? = nil, trackerUri: String? = nil, uri: String? = nil,
                inputMethod: String? = nil, unit: String? = nil, scale: Int? = nil, dimension: String? = nil,
                unitOverride: String? = nil, fieldSchema: [JSONValue]? = nil, entryMode: String? = nil,
                sport: String? = nil, connection: JSONObject? = nil) {
        self.tracker = tracker
        self.trackerUri = trackerUri
        self.uri = uri
        self.inputMethod = inputMethod
        self.unit = unit
        self.scale = scale
        self.dimension = dimension
        self.unitOverride = unitOverride
        self.fieldSchema = fieldSchema
        self.entryMode = entryMode
        self.sport = sport
        self.connection = connection
    }
}

public enum FigureHelpers {
    /// U+2212, `measuredChange`'s sign for a negative change.
    public static let minusSign = "\u{2212}"

    /// `finite(x)`: `x != null && x !== '' && Number.isFinite(Number(x))`
    /// (`""` is not finite, `" "` is: it reads 0).
    static func finite(_ x: JSONValue?) -> Bool {
        if Units.isNullish(x) || Units.isString(x, "") { return false }
        return jsNumber(x).isFinite
    }

    // MARK: Figures against a target

    /// `measuredOf(t, cur, target, opts)`: "14.10 of 20 km", the current bare
    /// and the target trimmed; nil for free text. A nil current prints
    /// `" of 20 km"`.
    public static func measuredOf(_ t: FigureHolder?, _ cur: JSONValue?, _ target: JSONValue?,
                                  _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String? {
        guard Figures.isMeasured(t, opts) else { return nil }
        var bare = opts
        bare.bare = true
        var trimmed = opts
        trimmed.trim = true
        let a = Figures.measuredFigure(t, cur, bare, viewer: viewer) ?? ""
        let b = Figures.measuredFigure(t, target, trimmed, viewer: viewer) ?? ""
        return "\(a) of \(b)"
    }

    public static func measuredOf(_ t: FigureHolder?, _ cur: Double, _ target: Double,
                                  _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String? {
        measuredOf(t, .double(cur), .double(target), opts, viewer: viewer)
    }

    /// `measuredChange(t, from, to, opts)`: the change of DISPLAY numbers (a
    /// °F change is right), its magnitude at the reader's places with the
    /// unit, the sign U+2212 for a negative and "+" otherwise; nil for free text.
    public static func measuredChange(_ t: FigureHolder?, from: JSONValue?, to: JSONValue?,
                                      _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> MeasuredChange? {
        guard Figures.isMeasured(t, opts) else { return nil }
        // `to ?? 0`, `from ?? 0`: null and undefined read 0.
        let toValue = Units.isNullish(to) ? JSONValue.int(0) : to
        let fromValue = Units.isNullish(from) ? JSONValue.int(0) : from
        let display = (Figures.recordToDisplay(t, toValue, opts, viewer: viewer) ?? 0)
            - (Figures.recordToDisplay(t, fromValue, opts, viewer: viewer) ?? 0)
        let mag = Figures.displayNumberText(t, .double(abs(display)), opts, viewer: viewer)
        let zero = mag == Figures.displayNumberText(t, 0, opts, viewer: viewer)
        return MeasuredChange(zero: zero, sign: display < 0 ? minusSign : "+",
                              text: "\(mag) \(Figures.figureUnit(t, opts, viewer: viewer))", display: display)
    }

    public static func measuredChange(_ t: FigureHolder?, from: Double, to: Double,
                                      _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> MeasuredChange? {
        measuredChange(t, from: .double(from), to: .double(to), opts, viewer: viewer)
    }

    // MARK: A feed item's holder

    /// `itemTracker(item)`: the item's tracker record when it carries one,
    /// else a holder built from its denormalised fields under the TRACKER's
    /// URI (whose DID is the owner). `unit` is always a string, `scale`
    /// always a number; `inputMethod: ""` is dropped; `fields` is kept even
    /// when empty; `entryMode` and `sport` appear only for a workout, and
    /// `connection` only for a tracker that counts itself.
    public static func itemTracker(_ item: FigureItemFields?) -> FigureHolder {
        if let tracker = item?.tracker { return FigureHolder(tracker) }
        let uri = [item?.trackerUri, item?.uri].compactMap { $0 }.first { !$0.isEmpty }
        var value: JSONObject = [:]
        if let inputMethod = item?.inputMethod, !inputMethod.isEmpty { value["inputMethod"] = .string(inputMethod) }
        value["unit"] = .string(item?.unit ?? "")
        value["scale"] = .int(item?.scale ?? 0)
        if let dimension = item?.dimension { value["dimension"] = .string(dimension) }
        if let pin = item?.unitOverride { value["unitOverride"] = .string(pin) }
        if let fields = item?.fieldSchema { value["fields"] = .array(fields) }
        if let mode = item?.entryMode, JSText.utf8Equal(mode, "workout") {
            value["entryMode"] = .string("workout")
            if let sport = item?.sport, !sport.isEmpty { value["sport"] = .string(sport) }
        }
        if let connection = item?.connection { value["connection"] = .object(connection) }
        return FigureHolder(uri: uri, value: value)
    }

    // MARK: Goals

    /// `goalFigureOpts(t)`: the goal is `t.value.goal` (the JS default argument).
    public static func goalFigureOpts(_ t: FigureHolder?) -> FigureOpts? {
        goalFigureOpts(t, goal: t?.value["goal"]?.objectValue)
    }

    /// `goalFigureOpts(t, goal)`: the figures opts for a goal's figures, or
    /// nil when they don't convert: no goal, a streak, a count of rows, or a
    /// free-text basis. A field basis reads that column, a rollup basis the
    /// rollup, any other basis the tracker. A goal `key` that is not a string
    /// names no column Swift can address (`FieldRef` holds strings): a
    /// truthy one gives nil, a falsy one the tracker level, as in the JS.
    public static func goalFigureOpts(_ t: FigureHolder?, goal: JSONObject?) -> FigureOpts? {
        guard let goal else { return nil }
        let type = goal["type"]
        guard Units.isString(type, "reach") || Units.isString(type, "range") || Units.isString(type, "limit") else {
            return nil
        }
        let basis = goal["basis"]
        if Units.isString(basis, "count") { return nil }
        var opts = FigureOpts()
        if Units.isString(basis, "field") {
            switch goal["key"] {
            case .string(let key)?: opts.field = key.isEmpty ? nil : .column(key)
            case let key where jsTruthy(key): return nil
            default: break
            }
        } else if Units.isString(basis, "rollup") {
            guard case .string(let key)? = goal["key"] else { return nil }
            opts.field = .rollup(key)
        }
        return Figures.isMeasured(t, opts) ? opts : nil
    }

    /// `statusFigureOpts(t, status, goal)` over the status's `type` and
    /// `unit` (nil: no status): nil for a streak, the limit-0 "days clean"
    /// shape and a project's percentage, whose figures are never in the
    /// tracker's unit. 04's `GoalStatus?` overloads call this.
    static func statusFigureOpts(_ t: FigureHolder?, status: (type: String, unit: String)?,
                                 goal: JSONObject?) -> FigureOpts? {
        guard let status, !JSText.utf8Equal(status.type, "streak") else { return nil }
        if JSText.utf8Equal(status.unit, "days") || JSText.utf8Equal(status.unit, "%") { return nil }
        return goalFigureOpts(t, goal: goal)
    }

    /// The same with the tracker's own goal (the JS default argument).
    static func statusFigureOpts(_ t: FigureHolder?, status: (type: String, unit: String)?) -> FigureOpts? {
        statusFigureOpts(t, status: status, goal: t?.value["goal"]?.objectValue)
    }

    /// `statusFigureOpts(t, status)`: the figures opts for a derived goal
    /// status's figures, with the tracker's own goal; nil for no status, a
    /// streak, the limit-0 "days clean" shape and a percentage.
    public static func statusFigureOpts(_ t: FigureHolder?, status: GoalStatus?) -> FigureOpts? {
        statusFigureOpts(t, status: status.map { (type: $0.type, unit: $0.unit) })
    }

    /// `statusFigureOpts(t, status, goal)`: the same for the goal given.
    public static func statusFigureOpts(_ t: FigureHolder?, status: GoalStatus?, goal: JSONObject?) -> FigureOpts? {
        statusFigureOpts(t, status: status.map { (type: $0.type, unit: $0.unit) }, goal: goal)
    }

    /// `goalStoredScale(t, goal)`, clamped as every caller clamps it: a field
    /// basis at that column's scale, a count or a rollup at 0, else the
    /// tracker's (`Scale.clamp`: a string scale is 0).
    public static func goalStoredScale(_ t: FigureHolder?, goal: JSONObject?) -> Int {
        let v = t?.value ?? [:]
        let basis = goal?["basis"]
        if Units.isString(basis, "field"), let key = goal?["key"], jsTruthy(key) {
            guard case .array(let fields)? = v["fields"] else { return 0 }
            for case .object(let f) in fields where Units.jsSame(f["key"], key) {
                return jsTruthy(f["scale"]) ? Scale.clamp(f["scale"]) : 0
            }
            return 0
        }
        if Units.isString(basis, "count") || Units.isString(basis, "rollup") { return 0 }
        return jsTruthy(v["scale"]) ? Scale.clamp(v["scale"]) : 0
    }

    /// `goalFigure(t, goal, raw, opts)`: a goal's stored figure (targetValue,
    /// min, max) as its reader reads it, stored at `goalStoredScale`
    /// (`Number(raw) || 0`); nil for a free-text goal. The caller's opts win.
    public static func goalFigure(_ t: FigureHolder?, goal: JSONObject?, raw: JSONValue?,
                                  _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String? {
        guard let o = goalFigureOpts(t, goal: goal) else { return nil }
        let n = jsNumber(raw)
        let stored = n.isNaN || n == 0 ? 0 : n
        let record = fromStored(stored, scale: goalStoredScale(t, goal: goal))
        return Figures.measuredFigure(t, .double(record), o.merged(with: opts), viewer: viewer)
    }

    public static func goalFigure(_ t: FigureHolder?, goal: JSONObject?, raw: Double,
                                  _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String? {
        goalFigure(t, goal: goal, raw: .double(raw), opts, viewer: viewer)
    }

    /// `goalTyped(t, goal, display, opts)`: a goal figure typed in display
    /// units to the integer the goal stores; nil for a free-text goal or
    /// nothing typed.
    public static func goalTyped(_ t: FigureHolder?, goal: JSONObject?, display: JSONValue?,
                                 _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int? {
        guard let o = goalFigureOpts(t, goal: goal) else { return nil }
        guard let record = Figures.displayToRecord(t, finite(display) ? display : nil, o.merged(with: opts),
                                                   viewer: viewer) else { return nil }
        return toStored(record, scale: goalStoredScale(t, goal: goal))
    }

    public static func goalTyped(_ t: FigureHolder?, goal: JSONObject?, display: Double,
                                 _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int? {
        goalTyped(t, goal: goal, display: .double(display), opts, viewer: viewer)
    }

    // MARK: Typed figures

    /// `inputText(t, display, opts)`: a display number as an input field's
    /// text, at the reader's places and ungrouped: `toFixed` (the binary
    /// value: 1.005 is "1"), then `Number`, then `String` ("-0.001" is "0",
    /// 1e21 "1e+21"). `""` for nothing.
    public static func inputText(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                 viewer: UnitsViewer) -> String {
        guard finite(display) else { return "" }
        let fixed = jsToFixed(jsNumber(display), Figures.figureDecimals(t, opts, viewer: viewer))
        return jsNumberString(jsNumber(string: fixed))
    }

    public static func inputText(_ t: FigureHolder?, _ display: Double, _ opts: FigureOpts = .init(),
                                 viewer: UnitsViewer) -> String {
        inputText(t, .double(display), opts, viewer: viewer)
    }

    /// `Number.isInteger(x)`: a finite integral number (`.int`, or an
    /// integral `.double`, past `Int` too).
    static func isJSInteger(_ x: JSONValue?) -> Bool {
        switch x {
        case .int?: return true
        case .double(let d)?: return d.isFinite && d.rounded(.towardZero) == d
        default: return false
        }
    }

    /// `typedToStored(t, display, { seeds, ...opts })`: a typed display
    /// number to the stored integer, keeping the first seed whose printed
    /// text is the typed text (5230 m read as 3.25 mi and saved unchanged
    /// stays 5230000). A seed counts only when `stored` is a JS integer; one
    /// past `Int` that matches gives nil (the JS figure has no `Int`), never
    /// the next seed or a figure worked out from the text.
    public static func typedToStored(_ t: FigureHolder?, _ display: JSONValue?, seeds: [FigureSeed?] = [],
                                     _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int? {
        guard finite(display) else { return nil }
        let typed = inputText(t, display, opts, viewer: viewer)
        for seed in seeds {
            guard let seed, isJSInteger(seed.stored) else { continue }
            let shown: JSONValue? = Units.isNullish(seed.display)
                ? Figures.storedToDisplayNumber(t, seed.stored, opts, viewer: viewer).map(JSONValue.double)
                : seed.display
            if JSText.utf8Equal(inputText(t, shown, opts, viewer: viewer), typed) {
                switch seed.stored {
                case .int(let i)?: return i
                case .double(let d)?: return Int(exactly: d)
                default: return nil
                }
            }
        }
        return Figures.displayToStoredNumber(t, display, opts, viewer: viewer)
    }

    public static func typedToStored(_ t: FigureHolder?, _ display: Double, seeds: [FigureSeed?] = [],
                                     _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int? {
        typedToStored(t, .double(display), seeds: seeds, opts, viewer: viewer)
    }

    /// `storedDelta(t, display, opts)`: a typed amount to ADD as a stored
    /// delta, the difference from zero (so +1 °F is +56 at scale 2). nil for
    /// nothing typed, or where either side or the difference is past `Int`.
    /// The difference is the JS one, of two doubles: past 2^53 it rounds as
    /// the JS does (`a - b` exact in `Int` would differ in the low bits).
    public static func storedDelta(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                   viewer: UnitsViewer) -> Int? {
        guard finite(display),
              let a = Figures.displayToStoredNumber(t, display, opts, viewer: viewer),
              let b = Figures.displayToStoredNumber(t, .int(0), opts, viewer: viewer) else { return nil }
        // Both came from a rounded double, so each `Double` is exact.
        let d = Double(a) - Double(b)
        guard d >= -0x1p63, d < 0x1p63 else { return nil }
        return Int(d)
    }

    public static func storedDelta(_ t: FigureHolder?, _ display: Double, _ opts: FigureOpts = .init(),
                                   viewer: UnitsViewer) -> Int? {
        storedDelta(t, .double(display), opts, viewer: viewer)
    }

    /// `storedZero(t, opts)`: the stored integer a reader's 0 is: 0, but for a
    /// unit that starts elsewhere (0 °F is -17.78 °C).
    public static func storedZero(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double {
        Figures.displayToStoredNumber(t, .int(0), opts, viewer: viewer).map(Double.init) ?? 0
    }

    /// `pickReading(t, pick, opts)`: a quick pick's stored figure as the reading
    /// its figure prints from. An add pick stores a difference, so it is
    /// counted from the reader's own 0: "+1 °F" reads 1 °F, never the 33 °F its
    /// half a degree Celsius would be.
    public static func pickReading(_ t: FigureHolder?, _ pick: JSONObject, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double {
        let stored = Analytics.numberOr0(pick["value"])
        return Units.isString(pick["op"], "add") ? stored + storedZero(t, opts, viewer: viewer) : stored
    }
}
