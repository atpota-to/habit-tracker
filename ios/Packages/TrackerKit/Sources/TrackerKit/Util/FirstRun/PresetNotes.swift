// What an idea will be, in a few words for its chip (D-60;
// docs/ios/port/05-utils-trackers.md §2.33.0; `src/utils/presetNotes.js`;
// vectors `Fixtures/ideas.json`).
//
// First run's chips are names: "Water", "Books", "Sleep". A name doesn't say
// what pressing it makes: a count toward eight a day, a tracker kept in
// Bookhive with a goal for the year, a reading to hold between seven and nine
// hours. The note is that, short enough to sit under the name:
//
//   a habit             "every day", "8 a day", "3 a week"
//   a goal for the year "24 a year", "500 km a year", "150 hours a year"
//   an average          "8,000 a day"
//   a total per period  "10 hours a week", "100 km a month"
//   a total in all      "100 pages in all"
//   a range             "7 to 9 hrs"
//   a limit             "under 7 a week", "under 2 hours a day", "not once"
//   one that counts another app's records   "counts itself"
//   no goal, by what it is   "yes or no", "a count", "1 to 5", "kg", "a clock",
//                            "a journal", "a form", "a workout", "a scorecard",
//                            "5 steps"; nothing where the name says it
//
// A goal for the year is said as the year's figure, whatever the date: what
// the tracker is asked for by 31 December (`YearGoal`) is said where the
// tracker is set up (`TrackerForm.ideaLine`). A measured figure is in its
// reader's unit, rounded as the goal will be.

import Foundation

public enum PresetNotes {
    /// `COUNTS_ITSELF`: the note when it counts another app's records.
    public static let countsItself = "counts itself"

    private static let per = [
        "daily": "a day", "weekly": "a week", "monthly": "a month", "yearly": "a year",
        "day": "a day", "week": "a week", "month": "a month", "year": "a year",
    ]
    private static let every = ["daily": "every day", "weekly": "every week", "monthly": "every month", "yearly": "every year"]

    /// `presetNote(p, { system })`: a preset's note for its chip, "" for
    /// nothing to say. `system`: whose units a measure is said in.
    public static func note(_ p: OnboardingPreset?, system: UnitSystem, locale: Locale) -> String {
        guard let p else { return "" }
        if p.substrate == .project {
            let n = (p.raw["milestones"]?.arrayValue ?? []).count
            return n > 0 ? "\(n) \(n == 1 ? "step" : "steps")" : ""
        }
        // One of ours kept in another app (Books, Films) is said by its goal;
        // any other that counts records says that first: nothing is logged by hand.
        let connection = p.raw["connection"].flatMap { jsTruthy($0) ? $0 : nil }
        if let connection, Library.libraryOfConnection(connection) == nil { return countsItself }
        let goal = goalNote(p, system: system, locale: locale)
        if !goal.isEmpty || connection != nil { return goal.isEmpty ? countsItself : goal }
        // "Journal · a journal" says nothing: a kind the name already names is left out.
        let kind = kindNote(p, system: system)
        guard let last = kind.components(separatedBy: " ").last, !last.isEmpty else { return "" }
        let word = Array(GoalText.jsLowerCase(last).utf16)
        func isWordUnit(_ u: UInt16) -> Bool { (0x30 ... 0x39).contains(u) || (0x61 ... 0x7A).contains(u) }
        let named = GoalText.jsLowerCase(p.name).utf16.split(whereSeparator: { !isWordUnit($0) }).contains { Array($0) == word }
        return named ? "" : kind
    }

    // What a measured goal's figures are in: the preset's own metric unit and
    // the one its reader will type ("km" and "mi"), for an amount or the form
    // column the goal reads. nil for anything not measured.
    private static func measure(_ p: OnboardingPreset, system: UnitSystem) -> (metric: MeasureUnit, pick: MeasureUnit)? {
        let g = p.raw["goal"]?.objectValue ?? [:]
        let spec: JSONObject?
        switch p.substrate {
        case .dataset:
            spec = Units.isString(g["basis"], "field")
                ? (p.raw["fields"]?.arrayValue ?? []).lazy.compactMap(\.objectValue).first { $0["key"] == g["key"] } : nil
        case .number: spec = p.raw
        default: spec = nil
        }
        guard let spec, let dimension = MeasureDimension.named(spec["dimension"]?.stringValue) else { return nil }
        func own(_ v: JSONValue?) -> MeasureUnit? {
            MeasureUnit.named(v?.stringValue).flatMap { dimension.units.contains($0) ? $0 : nil }
        }
        let metric = own(spec["unit"]) ?? own(g["unit"]) ?? dimension.unit(.metric)
        var typed = spec
        typed["unit"] = .string(metric.rawValue)
        return (metric, MeasureUnit.named(OnboardingPresets.pickedUnit(typed, system: system)) ?? metric)
    }

    // "500 km", "310 mi", "150 hours", "24": a goal's figure as a chip says
    // it. `unit` adds a free-text unit ("7 to 9 hrs"); a measure and hours
    // always carry theirs.
    private static func figure(_ p: OnboardingPreset, _ real: JSONValue?, system: UnitSystem, locale: Locale,
                               unit: Bool = false) -> String {
        let n = numberOr0(real)
        func said(_ x: Double) -> String { JSFormat.formatNum(x, locale: locale) }
        if p.substrate == .time { return "\(said(n)) \(n == 1 ? "hour" : "hours")" }
        if let m = measure(p, system: system) {
            let shown = m.pick == m.metric ? n : YearGoal.roundFigure(m.pick.fromBase(m.metric.toBase(n)))
            return "\(said(shown)) \(m.pick.rawValue)"
        }
        let word = unit ? JSText.trim(p.raw["unit"]?.stringValue ?? "") : ""
        return word.isEmpty ? said(n) : "\(said(n)) \(word)"
    }

    private static func goalNote(_ p: OnboardingPreset, system: UnitSystem, locale: Locale) -> String {
        guard let g = p.raw["goal"]?.objectValue, jsTruthy(g["type"]), p.substrate != .project else { return "" }
        func word(_ v: JSONValue?, or fallback: String) -> String { jsTruthy(v) ? v?.stringValue ?? fallback : fallback }
        func amount(_ v: JSONValue?, unit: Bool = false) -> String { figure(p, v, system: system, locale: locale, unit: unit) }
        if Units.isString(g["type"], "streak") {
            let freq = word(g["frequency"], or: "daily")
            let t = numberOr0(g["timesPerPeriod"]), times = t == 0 ? 1 : t
            return times > 1 ? "\(JSFormat.formatNum(times, locale: locale)) \(per[freq] ?? "a day")" : every[freq] ?? "every day"
        }
        if Units.isString(g["type"], "range") {
            return "\(JSFormat.formatNum(numberOr0(g["min"]), locale: locale)) to \(amount(g["max"], unit: true))"
        }
        if Units.isString(g["type"], "limit") {
            if numberOr0(g["targetValue"]) == 0 { return "not once" }
            return "under \(amount(g["targetValue"])) \(per[word(g["frequency"], or: "daily")] ?? "a day")"
        }
        guard Units.isString(g["type"], "reach") else { return "" }
        if let perYear = g["perYear"], !perYear.isNull { return "\(amount(perYear)) a year" }
        guard let target = g["targetValue"], !target.isNull else { return "" }
        if word(g["aggregation"], or: "sum") == "mean" { return "\(amount(target)) a day" }
        if jsTruthy(g["period"]), let period = g["period"]?.stringValue.flatMap({ per[$0] }) { return "\(amount(target)) \(period)" }
        return "\(amount(target, unit: true)) in all"
    }

    // With no goal, what it is.
    private static func kindNote(_ p: OnboardingPreset, system: UnitSystem) -> String {
        let input = p.raw["inputMethod"]?.stringValue
        switch p.substrate {
        case .time: return "a clock"
        case .game: return "a scorecard"
        case .dataset: return Units.isString(p.raw["entryMode"], "workout") ? "a workout" : "a form"
        case .list: return input == "choice" ? "from a list" : input == "note" ? "notes" : "a journal"
        case .project: return ""
        case .number:
            if input == "toggle" { return "yes or no" }
            if input == "counter" { return "a count" }
            if input == "rating" {
                let rating = p.raw["rating"]?.objectValue
                func end(_ key: String, _ fallback: String) -> String {
                    rating?[key].flatMap { $0.isNull ? nil : jsString($0) } ?? fallback
                }
                return "\(end("min", "1")) to \(end("max", "5"))"
            }
            if MeasureDimension.named(p.raw["dimension"]?.stringValue) != nil,
               let unit = OnboardingPresets.pickedUnit(p.raw, system: system), !unit.isEmpty { return unit }
            let unit = JSText.trim(p.raw["unit"]?.stringValue ?? "")
            return unit.isEmpty ? "an amount" : unit
        }
    }

    /// `Number(v) || 0`.
    private static func numberOr0(_ v: JSONValue?) -> Double {
        let n = jsNumber(v)
        return n.isNaN ? 0 : n
    }
}
