// A draft read back in words (05 §2.2.13; `src/utils/trackerDraft.js`):
// a pasted spec's lines to check, the one-line summary, and the goal under a
// preview's name. Measured figures read in the owner's picked unit, trimmed
// ("100", "62.14"); the rest through `JSFormat.formatNum` in `locale`.

import Foundation

extension Drafts {
    /// `specReadBack(draft)`: a pasted spec read back, line by line.
    public static func specReadBack(_ d: TrackerDraft, viewer: UnitsViewer, cal: JSCalendar,
                                    locale: Locale) -> [(key: String, value: String)] {
        let config = d.config
        let m = amountMeasure(d, system: viewer.system)
        let scale = m?.dimension.scale ?? Scale.clamp(config.scale)
        let unit = JSText.trim(config.unit ?? "")
        let method = d.inputMethod.flatMap { Kinds.inputMethodMeta[$0]?.label }
        var out: [(key: String, value: String)] = [
            ("name", d.name.isEmpty ? "Unnamed" : d.name),
            ("kind", (d.substrate?.rawValue ?? "null") + (method.map { " · \($0.lowercased())" } ?? "")),
        ]
        if let m {
            out.append(("unit", "\(m.pick.rawValue) · \(m.dimension.label.lowercased())"))
        } else if !unit.isEmpty || scale > 0 {
            let step = scale > 0 ? " · step \(JSFormat.formatFixed(1 / Scale.pow10[scale], scale, locale: locale))" : ""
            out.append(("unit", (unit.isEmpty ? "none" : unit) + step))
        }
        let measured = m.map { (measure: $0.measure, unit: $0.pick) }
        if let picks = serializePresets(config.presets, scale: scale, measured: measured) {
            let figures = picks.map { pick -> String in
                let value = pick.objectValue?["value"]
                if let measured {
                    let adds = Units.isString(pick.objectValue?["op"], "add")
                    return Units.formatNumberIn(shownPick(jsNumber(value), adds: adds, measured), measured.unit.rawValue, trim: true,
                                                locale: locale)
                }
                return JSFormat.formatNum(fromStored(jsNumber(value), scale: scale), locale: locale)
            }
            out.append(("quick picks", figures.joined(separator: " · ")))
        }
        if let categories = config.categories, !categories.isEmpty {
            out.append(("categories", categories.joined(separator: " · ")))
        }
        if let words = config.vocabulary, !words.isEmpty { out.append(("choices", words.joined(separator: " · "))) }
        let columns = DatasetSchema.serializeFields(config.fields ?? [], system: viewer.system)
        if !columns.isEmpty { out.append(("columns", columns.compactMap(\.label).joined(separator: " · "))) }
        if let goal = d.goal {
            let text = GoalText(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: viewer)
            out.append(("goal", text.goalLine(goal, scale: scale, substrate: d.substrate)))
        }
        if let connection = d.connection?.raw, jsTruthy(connection["collection"]) {
            let metric = jsTruthy(connection["metric"]) ? jsString(connection["metric"]) : "count"
            out.append(("connection", "\(jsString(connection["collection"])) · \(metric)"))
        }
        out.append(("colour", TrackerLabels.labelName(TrackerLabels.labelOf(d.color))))
        let who = switch d.visibility {
        case .public?: "Public"
        case .unlisted?: "Off your profile"
        case nil: "Your default"
        }
        out.append(("who sees it", who))
        return out
    }

    // MARK: - The goal's period and pace

    private static let periodDays: [String: Double] = [
        "day": 1, "daily": 1, "week": 7, "weekly": 7, "month": 30, "monthly": 30, "year": 365, "yearly": 365,
    ]
    private static let periodWord: [String: String] = [
        "day": "a day", "daily": "a day", "week": "a week", "weekly": "a week",
        "month": "a month", "monthly": "a month", "year": "a year", "yearly": "a year",
    ]

    /// `draftGoalPeriod(goal)`: what a draft's goal counts over; nil for an
    /// all-time total, which has no pace and is never "a week".
    public static func draftGoalPeriod(_ goal: Goal?) -> String? {
        guard let g = goal?.raw else { return nil }
        if jsTruthy(g["period"]) { return jsString(g["period"]) }
        if Units.isString(g["type"], "streak") || Units.isString(g["type"], "limit") { return frequency(g) }
        if Units.isString(g["type"], "reach"), Units.isString(g["aggregation"], "mean") { return "week" }
        return nil
    }

    /// `goal.cadence?.frequency || 'daily'`.
    private static func frequency(_ g: JSONObject) -> String {
        let f = g["cadence"]?.objectValue?["frequency"]
        return jsTruthy(f) ? jsString(f) : "daily"
    }

    /// `previewPace(goal, scale, unit, substrate)`: what a reach or a limit
    /// asks of a day, "2.9 km a day" or "30m a day"; nil when it asks nothing
    /// of one (no goal, a streak, a range, an all-time total, no target).
    public static func previewPace(_ goal: Goal?, scale: Int = 0, unit: String = "", substrate: String = "",
                                   locale: Locale) -> (pace: Double, label: String)? {
        guard let g = goal?.raw, Units.isString(g["type"], "reach") || Units.isString(g["type"], "limit"),
              !Units.isNullish(g["targetValue"]) else { return nil }
        let target = fromStored(jsNumber(g["targetValue"]), scale: scale)
        guard target.isFinite, target > 0, let period = draftGoalPeriod(goal) else { return nil }
        let per = target / (Units.isString(g["aggregation"], "mean") ? 1 : periodDays[period] ?? 7)
        if substrate == "time" { return (per, "\(DurationText.formatDurationPadded(jsRound(per))) a day") }
        let figure = JSFormat.formatNum(jsRound(per * 10) / 10, locale: locale)
        return (per, "\(figure)\(unit.isEmpty ? "" : " \(unit)") a day")
    }

    // MARK: - The read-backs

    /// What a draft goal's figures measure: the unit its owner reads and the
    /// scale the goal is stored at (an amount's and a column's its
    /// dimension's, a total's 0).
    private struct GoalMeasure {
        let measure: Measure
        let unit: MeasureUnit
        let scale: Int
    }

    /// `measuredGoal(draft, system)`.
    private static func measuredGoal(_ d: TrackerDraft, viewer: UnitsViewer) -> GoalMeasure? {
        if let m = amountMeasure(d, system: viewer.system) {
            return GoalMeasure(measure: m.measure, unit: m.pick, scale: m.dimension.scale)
        }
        guard d.substrate == .dataset, let g = d.goal?.raw, let key = g["key"]?.stringValue else { return nil }
        let rows = d.config.fields ?? []
        func isBound(_ rowKey: String, _ label: String) -> Bool {
            let k = JSText.trim(rowKey)
            return JSText.utf8Equal(k.isEmpty ? DatasetSchema.slug(label) : k, key)
        }
        if Units.isString(g["basis"], "field") {
            guard let row = rows.first(where: { isBound($0.key, $0.label) }), row.type.isEmpty || row.type == "number",
                  let dimension = MeasureDimension.named(row.dimension) else { return nil }
            // A workout's distance reads in its sport's units, the owner's pin winning.
            if d.config.entryMode == "workout" {
                let fields = DatasetSchema.serializeFields(rows, system: viewer.system)
                let holder = FigureHolder(uri: nil, value: [
                    "entryMode": "workout", "sport": d.config.sport.map { .string($0) } ?? .null,
                    "fields": .array(fields.map(\.json)),
                ])
                if let measure = Units.measureOf(holder, field: .column(key)),
                   let unit = Units.displayUnit(measure, FigureOpts(system: viewer.system, owner: true), viewer: viewer) {
                    return GoalMeasure(measure: measure, unit: unit, scale: measure.scale)
                }
            }
            let unit = picked(row.unitPick, of: dimension) ?? dimension.unit(viewer.system)
            return GoalMeasure(measure: Measure(dimension: dimension), unit: unit, scale: dimension.scale)
        }
        if Units.isString(g["basis"], "rollup") {
            guard let total = (d.config.rollups ?? []).first(where: { isBound($0.key, $0.label) }),
                  let dimension = MeasureDimension.named(DatasetSchema.inferRollupDimension(total.expr, fields: rows))
            else { return nil }
            return GoalMeasure(measure: Measure(dimension: dimension), unit: dimension.unit(viewer.system), scale: 0)
        }
        return nil
    }

    /// `goalFigure(draft, value)`: a target in the draft's words, without its unit.
    private static func goalFigure(_ d: TrackerDraft, _ value: Double, viewer: UnitsViewer, locale: Locale) -> String {
        if d.substrate == .time { return DurationText.formatDurationPadded(value) }
        if let m = measuredGoal(d, viewer: viewer) {
            return Units.formatMeasure(fromStored(value, scale: m.scale), m.measure,
                                       FigureOpts(unit: m.unit, trim: true, bare: true), viewer: viewer)
        }
        return JSFormat.formatNum(fromStored(value, scale: d.substrate == .number ? d.config.scale : 0), locale: locale)
    }

    /// `draftUnit(draft)`: a measured amount's pick, else the unit typed.
    private static func draftUnit(_ d: TrackerDraft, viewer: UnitsViewer) -> String {
        amountMeasure(d, system: viewer.system)?.pick.rawValue ?? JSText.trim(d.config.unit ?? "")
    }

    /// `realTarget(goal)`: a target counts once it is more than nothing.
    private static func realTarget(_ goal: Goal?) -> Double? {
        guard let raw = goal?.raw["targetValue"], !raw.isNull else { return nil }
        let v = jsNumber(raw)
        return v.isFinite && v > 0 ? v : nil
    }

    /// `summaryLine(draft, { substrateLabel })`: the draft in one line, "Run ·
    /// km · Brick · reach 20 a week".
    public static func summaryLine(_ d: TrackerDraft, substrateLabel: String = "", viewer: UnitsViewer,
                                   locale: Locale) -> String {
        var parts: [String] = []
        let name = JSText.trim(d.name)
        parts.append(name.isEmpty ? substrateLabel : name)
        parts.append(draftUnit(d, viewer: viewer))
        if let label = TrackerLabels.labelOf(d.color) { parts.append(TrackerLabels.labelName(label)) }
        if let goal = d.goal, let type = goal.typeRaw {
            func figure(_ v: Double) -> String { goalFigure(d, v, viewer: viewer, locale: locale) }
            let target = realTarget(goal)
            switch (type, target) {
            case ("streak", _):
                parts.append("streak \(periodWord[frequency(goal.raw)] ?? "a day")")
            case ("reach", let target?):
                if Units.isString(goal.raw["aggregation"], "mean") {
                    parts.append("average \(figure(target)) a day")
                } else {
                    let per = draftGoalPeriod(goal).flatMap { periodWord[$0] }
                    parts.append("reach \(figure(target))\(per.map { " \($0)" } ?? "")")
                }
            case ("limit", let target?):
                parts.append("under \(figure(target))")
            case ("range", _):
                parts.append("a range")
            default:
                break
            }
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// `previewReading(draft)`: the goal as the tracker will read it, "20 km
    /// a week", "Every day", or "No goal yet".
    public static func previewReading(_ d: TrackerDraft, viewer: UnitsViewer, locale: Locale) -> String {
        guard let goal = d.goal, let type = goal.typeRaw else { return "No goal yet" }
        let unit = measuredGoal(d, viewer: viewer)?.unit.rawValue ?? draftUnit(d, viewer: viewer)
        if type == "streak" {
            let every = periodWord[frequency(goal.raw)] ?? "a day"
            let times = goal.raw["cadence"]?.objectValue?["timesPerPeriod"]
            let n = Units.isNullish(times) ? 1 : jsNumber(times)
            // "a week" → "Every week".
            return n > 1 ? "\(jsNumberString(n)) times \(every)" : "Every \(every.dropFirst(2))"
        }
        if type == "reach" || type == "limit", let target = realTarget(goal) {
            let figure = goalFigure(d, target, viewer: viewer, locale: locale)
            let named = d.substrate == .time || unit.isEmpty ? "" : " \(unit)"
            if type == "reach", Units.isString(goal.raw["aggregation"], "mean") { return "\(figure)\(named) a day on average" }
            let per = draftGoalPeriod(goal).flatMap { periodWord[$0] }.map { " \($0)" } ?? ""
            return "\(type == "limit" ? "Under " : "")\(figure)\(named)\(per)"
        }
        if type == "range" { return unit.isEmpty ? "Inside a range" : "Inside a range · \(unit)" }
        return "No goal yet"
    }

    private static let namePlaceholders: [InputMethod: String] = [
        .toggle: "Floss", .counter: "Water", .value: "Run", .rating: "Mood", .clock: "Reading", .note: "Garden log",
        .composer: "Journal", .choice: "Workout", .form: "Strength", .scorecard: "Darts",
    ]

    /// `namePlaceholder(substrate, inputMethod)`: a name for the empty field
    /// to suggest, "Run" or "Garden log".
    public static func namePlaceholder(_ s: Substrate?, _ m: InputMethod?) -> String {
        m.flatMap { namePlaceholders[$0] } ?? (s == .project ? "Kitchen reno" : "Tracker")
    }
}
