// Figures (docs/ios/port/07-utils-units-metrics.md §2.2, §3.4;
// `src/utils/figures.js`): a tracker's (or a form column's) numbers as its
// reader reads them, and a typed number back into what the record stores
// (D-24, D-25, P8.1). The one adapter every screen and model uses between a
// record and a person.
//
// Three kinds of number meet here; never mix them:
//
//   stored   the integer in the record: realValue * 10^scale.
//   record   stored / 10^scale; for a measured tracker the BASE unit.
//   display  the number a person reads or types; for a free-text tracker it
//            is the record number unchanged.
//
// A free-text tracker is untouched (fact 7): `isMeasured` is false, the
// display number IS the record number, and `measuredFigure` is nil so the
// caller keeps its own formatting. `opts.unit` is honoured only where
// units.js honours it (fact 12): `displayToStoredNumber`, `measuredFigure`
// and `measuredFigureStored`.

import Foundation

public enum Figures {
    /// `holderOf(t, field)`: the column, the rollup or the value itself; `{}`
    /// for a column or rollup not there.
    static func holderOf(_ t: FigureHolder?, _ field: FieldRef?) -> JSONObject {
        let v = t?.value ?? [:]
        switch field {
        case .rollup(let key)? where !key.isEmpty:
            return Units.findByKey(v["rollups"], key) ?? [:]
        case .rollup?:
            // `{ rollup: '' }` is a truthy object key that no column's key equals.
            return [:]
        case .column(let key)? where !key.isEmpty:
            return Units.findByKey(v["fields"], key) ?? [:]
        default:
            return v
        }
    }

    /// `measureFor(t, opts)`: `measureOf(t, opts.field || null)`.
    public static func measureFor(_ t: FigureHolder?, _ opts: FigureOpts = .init()) -> Measure? {
        Units.measureOf(t, field: opts.field)
    }

    /// Is this tracker (or column) measured, so its figures convert?
    public static func isMeasured(_ t: FigureHolder?, _ opts: FigureOpts = .init()) -> Bool {
        measureFor(t, opts) != nil
    }

    /// `recordScale(t, opts)`: the dimension's scale for a measured one, else
    /// `Number(holder.scale)` truncated and held to 0…6 (a scale `"2"` reads
    /// 2 and `true` 1, unlike `Scale.clamp`); NaN and ±∞ read 0.
    public static func recordScale(_ t: FigureHolder?, _ opts: FigureOpts = .init()) -> Int {
        if let m = measureFor(t, opts) { return m.scale }
        let s = jsNumber(holderOf(t, opts.field)["scale"])
        guard s.isFinite else { return 0 }
        return Int(max(0, min(6, s.rounded(.towardZero))))
    }

    /// `figureUnit(t, opts)`: the reader's unit for a measured one ("km",
    /// "mi"), else the holder's own unit when truthy, else `""`.
    public static func figureUnit(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String {
        if let m = measureFor(t, opts) { return Units.unitFor(m, opts, viewer: viewer).rawValue }
        let unit = holderOf(t, opts.field)["unit"]
        return jsTruthy(unit) ? jsString(unit) : ""
    }

    /// `figureDecimals(t, opts)`: the reader's unit's places, else the
    /// record scale's (at most 3).
    public static func figureDecimals(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int {
        if let m = measureFor(t, opts) { return Units.unitFor(m, opts, viewer: viewer).decimals }
        return min(recordScale(t, opts), 3)
    }

    /// `figureStep(t, opts)`: one nudge of a picker in display units; for
    /// free text `1 / 10^scale` (a division).
    public static func figureStep(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double {
        if let m = measureFor(t, opts) { return Units.unitFor(m, opts, viewer: viewer).step }
        return 1 / Scale.pow10[recordScale(t, opts)]
    }

    /// `recordToDisplay(t, record, opts)`: identity for free text; nil for
    /// nothing or a non-finite number. Ignores `opts.unit`.
    public static func recordToDisplay(_ t: FigureHolder?, _ record: JSONValue?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double? {
        let n = jsNumber(record)
        guard !Units.isNullish(record), n.isFinite else { return nil }
        guard let m = measureFor(t, opts) else { return n }
        return Units.unitFor(m, opts, viewer: viewer).fromBase(n)
    }

    public static func recordToDisplay(_ t: FigureHolder?, _ record: Double, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double? {
        recordToDisplay(t, .double(record), opts, viewer: viewer)
    }

    /// `displayToRecord(t, display, opts)`: identity for free text. Ignores `opts.unit`.
    public static func displayToRecord(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double? {
        let n = jsNumber(display)
        guard !Units.isNullish(display), n.isFinite else { return nil }
        guard let m = measureFor(t, opts) else { return n }
        return Units.unitFor(m, opts, viewer: viewer).toBase(n)
    }

    public static func displayToRecord(_ t: FigureHolder?, _ display: Double, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double? {
        displayToRecord(t, .double(display), opts, viewer: viewer)
    }

    /// `storedToDisplayNumber(t, stored, opts)`: a stored integer to the
    /// display number, through `fromStored` at `recordScale`.
    public static func storedToDisplayNumber(_ t: FigureHolder?, _ stored: JSONValue?, _ opts: FigureOpts = .init(),
                                             viewer: UnitsViewer) -> Double? {
        let n = jsNumber(stored)
        guard !Units.isNullish(stored), n.isFinite else { return nil }
        return recordToDisplay(t, .double(fromStored(n, scale: recordScale(t, opts))), opts, viewer: viewer)
    }

    public static func storedToDisplayNumber(_ t: FigureHolder?, _ stored: Double, _ opts: FigureOpts = .init(),
                                             viewer: UnitsViewer) -> Double? {
        storedToDisplayNumber(t, .double(stored), opts, viewer: viewer)
    }

    /// `displayToStoredNumber(t, display, opts)`: the ONE way a typed figure
    /// enters a record (fact 8). Measured: `Units.displayToStored` (honouring
    /// `opts.unit`); free text: `toStored` at `recordScale`. nil for nothing
    /// typed, a non-finite number, or a result past `Int`.
    public static func displayToStoredNumber(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                             viewer: UnitsViewer) -> Int? {
        let n = jsNumber(display)
        guard !Units.isNullish(display), n.isFinite else { return nil }
        if let m = measureFor(t, opts) { return Units.displayToStored(.double(n), m, opts, viewer: viewer) }
        return toStored(n, scale: recordScale(t, opts))
    }

    public static func displayToStoredNumber(_ t: FigureHolder?, _ display: Double, _ opts: FigureOpts = .init(),
                                             viewer: UnitsViewer) -> Int? {
        displayToStoredNumber(t, .double(display), opts, viewer: viewer)
    }

    /// `measuredFigure(t, record, opts)`: "5.23 km"; nil for free text.
    public static func measuredFigure(_ t: FigureHolder?, _ record: JSONValue?, _ opts: FigureOpts = .init(),
                                      viewer: UnitsViewer) -> String? {
        guard let m = measureFor(t, opts) else { return nil }
        return Units.formatMeasure(record, m, opts, viewer: viewer)
    }

    public static func measuredFigure(_ t: FigureHolder?, _ record: Double, _ opts: FigureOpts = .init(),
                                      viewer: UnitsViewer) -> String? {
        measuredFigure(t, .double(record), opts, viewer: viewer)
    }

    /// `measuredFigureStored(t, stored, opts)`: the same from a stored integer.
    public static func measuredFigureStored(_ t: FigureHolder?, _ stored: JSONValue?, _ opts: FigureOpts = .init(),
                                            viewer: UnitsViewer) -> String? {
        guard let m = measureFor(t, opts) else { return nil }
        return Units.formatStoredMeasure(stored, m, opts, viewer: viewer)
    }

    public static func measuredFigureStored(_ t: FigureHolder?, _ stored: Double, _ opts: FigureOpts = .init(),
                                            viewer: UnitsViewer) -> String? {
        measuredFigureStored(t, .double(stored), opts, viewer: viewer)
    }

    /// `pickName(t, pick, opts)`: a quick pick's own words, or nil when the
    /// caller should print its figure. `label` is `pick.label` raw (`pick?.label
    /// || ''`, then `String`, then JS trim). Free text keeps any label; a
    /// measured tracker keeps only a name, never a label that is just a figure.
    public static func pickName(_ t: FigureHolder?, label: JSONValue?, _ opts: FigureOpts = .init()) -> String? {
        let text = jsTruthy(label) ? JSText.trim(jsString(label)) : ""
        if text.isEmpty { return nil }
        if !isMeasured(t, opts) { return text }
        return isFigureText(text) ? nil : text
    }

    /// FIGURE_TEXT, `/^[+\-−]?\s*\d[\d.,]*\s*[^\s\d]*$/u`, as a scan: an
    /// optional sign (U+002B, U+002D, U+2212), JS whitespace, one ASCII digit,
    /// `[0-9.,]*`, JS whitespace, then nothing that is JS whitespace or an
    /// ASCII digit to the end. The greedy scan is exact: the classes overlap
    /// only where either choice leads to the same result.
    static func isFigureText(_ label: String) -> Bool {
        let s = Array(label.unicodeScalars)
        var i = 0
        func isDigit(_ c: Unicode.Scalar) -> Bool { c.value >= 0x30 && c.value <= 0x39 }
        if i < s.count, s[i] == "+" || s[i] == "-" || s[i] == "\u{2212}" { i += 1 }
        while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
        guard i < s.count, isDigit(s[i]) else { return false }
        i += 1
        while i < s.count, isDigit(s[i]) || s[i] == "." || s[i] == "," { i += 1 }
        while i < s.count, JSText.isWhitespace(s[i]) { i += 1 }
        while i < s.count {
            if JSText.isWhitespace(s[i]) || isDigit(s[i]) { return false }
            i += 1
        }
        return true
    }

    /// `displayNumberText(t, display, opts)`: a display number at the
    /// reader's places, no unit. Measured: `formatNumberIn` with the
    /// measure's trim unless `opts.trim` says otherwise (a lone `-0` loses
    /// its minus). Free text: en-US at `figureDecimals` places, trimmed when
    /// `opts.trim`, and no minus fix (`"-0.0"`). `""` for nothing.
    public static func displayNumberText(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                         viewer: UnitsViewer) -> String {
        let n = jsNumber(display)
        guard !Units.isNullish(display), n.isFinite else { return "" }
        if let m = measureFor(t, opts) {
            let trim = m.trim && opts.trim == nil ? true : opts.trim ?? false
            return Units.formatNumberIn(.double(n), Units.unitFor(m, opts, viewer: viewer).rawValue, trim: trim)
        }
        let d = figureDecimals(t, opts, viewer: viewer)
        var s = JSLocaleNumber.fixed(n, digits: d, locale: Units.enUS)
        if opts.trim == true { s = Units.trimZeros(s) }
        return s
    }

    public static func displayNumberText(_ t: FigureHolder?, _ display: Double, _ opts: FigureOpts = .init(),
                                         viewer: UnitsViewer) -> String {
        displayNumberText(t, .double(display), opts, viewer: viewer)
    }
}
