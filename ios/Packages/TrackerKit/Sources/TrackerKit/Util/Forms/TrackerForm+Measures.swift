// What a figure measures (docs/ios/port/05-utils-trackers.md §2.3.2, §2.3.23;
// `src/utils/trackerForm.js`, D-24, P8.1): an amount's precision, the Measures
// control over an amount and over a form's column, and the goal and metric
// targets that move with it, so what they read stays what they read.
//
// A draft's goal is in the stored shape: on an amount at the tracker's scale
// or in its base unit, on a column at the column's, on a total at 0. A metric's
// target (P8.2) is stored like the goal it would be, so whatever moves the
// goal moves it too; a count's never moves, and a ratio's goes when a column
// it divides becomes something else.

import Foundation

/// What an amount or a form's column measures, and the unit its owner types.
public struct DraftMeasureState: Sendable, Hashable {
    public var dimension: String
    /// Their pick, else their system's.
    public var unit: String
    /// The base scale the record stores at.
    public var scale: Int
    public var measure: Measure

    public init(dimension: String, unit: String, scale: Int, measure: Measure) {
        self.dimension = dimension
        self.unit = unit
        self.scale = scale
        self.measure = measure
    }

    init(_ dimension: MeasureDimension, _ unit: MeasureUnit) {
        self.init(dimension: dimension.rawValue, unit: unit.rawValue, scale: dimension.scale,
                  measure: Measure(dimension: dimension))
    }
}

/// How a stored figure is re-written so it reads the same; nil leaves it.
typealias FigureMove = (Double) -> Double?

extension TrackerForm {
    // MARK: Precision (2.3.2)

    /// `precisionOptions(current)`: "5", "5.2", "5.25", and a finer one a
    /// tracker already has.
    public static func precisionOptions(current: Int = 0, locale: Locale) -> [PrecisionOption] {
        var out = [PrecisionOption(value: 0, label: "5"), PrecisionOption(value: 1, label: JSFormat.formatNum(5.2, locale: locale)),
                   PrecisionOption(value: 2, label: JSFormat.formatNum(5.25, locale: locale))]
        let s = Scale.clamp(current)
        if s > 2 { out.append(PrecisionOption(value: s, label: JSFormat.formatFixed(5.25, s, locale: locale))) }
        return out
    }

    /// `setPrecision(draft, scale)`: the quick picks stay as typed; the goal
    /// and the metrics on the amount are re-written to read the same (a count
    /// of entries stays). A measured one's are in its base unit, so only the
    /// hidden free-text precision moves.
    public static func setPrecision(_ d: TrackerDraft, _ scale: Int, viewer: UnitsViewer) -> TrackerDraft {
        let from = Scale.clamp(d.config.scale), to = Scale.clamp(scale)
        if from == to { return d }
        var out = d
        out.config.scale = to
        if draftMeasure(d, system: viewer.system) != nil { return out }
        out.goal = moveGoal(d.goal, rescale(from, to))
        out.metrics = moveTargets(d.metrics, onAmount) { _ in rescale(from, to) }
        return out
    }

    /// `rescaleGoal(goal, from, to)`: a goal's figures read at `from` decimals
    /// and written at `to`, a checkpoint's too.
    public static func rescaleGoal(_ g: Goal?, from: Int, to: Int) -> Goal? {
        from == to ? g : GoalPace.mapGoalFigures(g, rescale(from, to))
    }

    static func rescale(_ from: Int, _ to: Int) -> FigureMove {
        { Drafts.storedNumber(fromStored($0, scale: from), scale: to) }
    }

    // MARK: Moving figures

    /// `moveGoal(goal, fn)`: a count of rows never moves.
    static func moveGoal(_ g: Goal?, _ move: FigureMove?) -> Goal? {
        guard let move, let g, jsTruthy(g.raw["type"]), !Units.isString(g.raw["basis"], "count") else { return g }
        return GoalPace.mapGoalFigures(g, move)
    }

    static func onAmount(_ m: JSONObject) -> Bool { Units.isString(m["basis"], "value") }

    static func isOnColumn(_ m: JSONObject, _ key: String) -> Bool {
        Units.isString(m["basis"], "field") && Units.isString(m["field"], key)
    }

    /// `moveMetricGoals(metrics, test, fn)`: the targets of the metrics `test`
    /// picks, each through the move it is given. A count's stays.
    static func moveTargets(_ metrics: [MetricDef]?, _ test: (JSONObject) -> Bool,
                            _ move: (JSONObject) -> FigureMove?) -> [MetricDef]? {
        metrics?.map { m in
            let counts = Units.isString(m.raw["basis"], "count") || Units.isString(m.raw["aggregation"], "count")
            guard !counts, test(m.raw), var goal = m.raw["goal"]?.objectValue, let raw = goal["targetValue"],
                  !raw.isNull, raw != "", case let target = jsNumber(raw), target.isFinite,
                  let next = move(m.raw)?(target), next.isFinite, next != target else { return m }
            goal["targetValue"] = Drafts.number(next)
            var out = m
            out.raw["goal"] = .object(goal)
            return out
        }
    }

    /// `dropMetricGoals(metrics, test)`: without the targets of the metrics
    /// `test` picks.
    static func dropTargets(_ metrics: [MetricDef]?, _ test: (JSONObject) -> Bool) -> [MetricDef]? {
        metrics?.map { m in
            guard m.raw["goal"] != nil, test(m.raw) else { return m }
            var out = m
            out.raw["goal"] = nil
            return out
        }
    }

    /// `moveTotalGoal`: how a goal on a total moves when what the total
    /// measures goes from `was` to `now`; nil when it doesn't. It is stored at
    /// scale 0, the total itself for free text and its base unit once it
    /// measures, and reads in the owner's system.
    static func totalMove(from was: String?, to now: String?, system: UnitSystem) -> FigureMove? {
        let before = MeasureDimension.named(was)?.unit(system), after = MeasureDimension.named(now)?.unit(system)
        if was == now { return nil }
        return { v in
            let read = before?.fromBase(v) ?? v
            return jsRound(after?.toBase(read) ?? read)
        }
    }

    /// A form's columns and totals, before or after an edit.
    typealias FormSide = (rollups: [RollupDraftRow], fields: [FieldDraftRow])

    /// `moveRollupGoal`: the move for a goal on the total `key`, its measure
    /// changed by a column's or by its own expression.
    static func rollupMove(_ key: JSONValue?, before: FormSide, after: FormSide, system: UnitSystem) -> FigureMove? {
        func measured(_ side: FormSide) -> String?? {
            side.rollups.first { Units.isString(key, rowKey($0)) }
                .map { DatasetSchema.inferRollupDimension($0.expr, fields: side.fields) }
        }
        guard let was = measured(before), let now = measured(after) else { return nil }
        return totalMove(from: was, to: now, system: system)
    }

    /// `rowKey(row)`: a row's key, else the one its name will give it.
    static func rowKey(_ r: FieldDraftRow) -> String { rowKey(r.key, r.label) }
    static func rowKey(_ r: RollupDraftRow) -> String { rowKey(r.key, r.label) }

    private static func rowKey(_ key: String, _ label: String) -> String {
        let k = JSText.trim(key)
        return k.isEmpty ? DatasetSchema.slug(label) : k
    }

    // MARK: What it measures (2.3.23)

    /// `measureState(spec, system)`: nil for free text.
    private static func state(_ dimension: String?, _ pick: String?, _ system: UnitSystem) -> (dimension: MeasureDimension, unit: MeasureUnit)? {
        MeasureDimension.named(dimension).map { ($0, Drafts.picked(pick, of: $0) ?? $0.unit(system)) }
    }

    /// `draftMeasure(d, { system })`: what an amount measures; nil for free
    /// text and for anything that isn't an amount logged by hand.
    public static func draftMeasure(_ d: TrackerDraft, system: UnitSystem) -> DraftMeasureState? {
        guard measures(d) else { return nil }
        return state(d.config.dimension, d.config.unitPick, system).map { DraftMeasureState($0.dimension, $0.unit) }
    }

    private static func measures(_ d: TrackerDraft) -> Bool {
        d.substrate == .number && d.inputMethod == .value && d.connection == nil
    }

    /// `columnMeasure(row, { system })`: the same for a form's number column.
    public static func columnMeasure(_ row: FieldDraftRow, system: UnitSystem) -> DraftMeasureState? {
        guard row.type.isEmpty || row.type == "number" else { return nil }
        return state(row.dimension, row.unitPick, system).map { DraftMeasureState($0.dimension, $0.unit) }
    }

    /// What the Measures control edits: an amount's settings or a column's
    /// row. Its typed unit and precision stay, hidden, while it measures.
    struct MeasureSpec {
        var unit: String?
        var scale: JSONValue?
        var dimension: String?
        var unitPick: String?
    }

    /// `remeasure`'s answer. `move` re-writes the figures of a goal on it,
    /// `repick` the units its quick picks move between, and `places` the
    /// free-text precision they come back at.
    struct Remeasured {
        var spec: MeasureSpec
        var move: FigureMove?
        var repick: (from: MeasureUnit, to: MeasureUnit)?
        var places: Int?
    }

    /// `remeasure(spec, dimension, unit, system)`: set to measure `dimension`
    /// in `unit`, or back to Something else for a dimension the app doesn't
    /// know. nil when nothing changes.
    static func remeasure(_ spec: MeasureSpec, _ dimension: String, _ unit: String?, _ system: UnitSystem) -> Remeasured? {
        let old = state(spec.dimension, spec.unitPick, system)
        var out = spec
        guard let next = MeasureDimension.named(dimension) else {
            if old == nil, spec.dimension == nil, spec.unitPick == nil { return nil }
            out.dimension = nil
            out.unitPick = nil
            guard let old else { return Remeasured(spec: out) }
            // The unit typed before it measured comes back, unless it names
            // another unit than the figures are now in.
            let typed = JSText.trim(spec.unit ?? "")
            let known = typed.isEmpty ? nil : Units.recogniseUnit(typed)
            if typed.isEmpty || (known != nil && known?.unit != old.unit) { out.unit = old.unit.rawValue }
            let kept = spec.scale.flatMap { $0.isNull ? nil : jsNumber($0) }
            let places = clamp6(kept ?? Double(old.unit.decimals))
            out.scale = .int(places)
            let read = reader(old.dimension, old.unit)
            return Remeasured(spec: out, move: { Drafts.storedNumber(read($0), scale: places) }, places: places)
        }
        if let old, old.dimension == next {
            // The same quantity in another unit: figures are in the base unit
            // and stay; only the picks, typed in the old one, move.
            let pick = Drafts.picked(unit, of: next) ?? old.unit
            if pick == old.unit { return nil }
            out.unitPick = pick.rawValue
            return Remeasured(spec: out, repick: (old.unit, pick))
        }
        let pick = Drafts.picked(unit, of: next) ?? next.unit(system)
        out.dimension = next.rawValue
        out.unitPick = pick.rawValue
        // What a figure read before is the number it reads in the new unit.
        let places = clamp6(spec.scale.map { jsNumber($0) } ?? 0)
        let read = old.map { reader($0.dimension, $0.unit) } ?? { fromStored($0, scale: places) }
        return Remeasured(spec: out, move: { Drafts.storedNumber(pick.toBase(read($0)), scale: next.scale) })
    }

    /// A stored figure as the number `unit` reads.
    private static func reader(_ dimension: MeasureDimension, _ unit: MeasureUnit) -> (Double) -> Double {
        { unit.fromBase(fromStored($0, scale: dimension.scale)) }
    }

    /// `clamp6(n)`: truncated, held to 0…6, and 0 for no number.
    private static func clamp6(_ n: Double) -> Int { n.isNaN ? 0 : Int(max(0, min(6, n.rounded(.towardZero)))) }

    /// `setMeasure(d, dimension, unit)`: an amount set to measure `dimension`
    /// in `unit` (the system's when none), or with "" back to Something else.
    /// Never applied without a choice: a typed unit is only offered.
    public static func setMeasure(_ d: TrackerDraft, _ dimension: String, unit: String? = nil,
                                  system: UnitSystem) -> TrackerDraft {
        guard measures(d) else { return d }
        let spec = MeasureSpec(unit: d.config.unit, scale: d.config.scale.map(JSONValue.int), dimension: d.config.dimension,
                               unitPick: d.config.unitPick)
        guard let r = remeasure(spec, dimension, unit, system) else { return d }
        var out = d
        out.config.unit = r.spec.unit
        out.config.scale = r.spec.scale?.intValue
        out.config.dimension = r.spec.dimension
        out.config.unitPick = r.spec.unitPick
        if let (from, to) = r.repick {
            out.config.presets = d.config.presets.map { repick($0, from: from, to: to) }
        } else if let places = r.places {
            out.config.presets = d.config.presets.map { round($0, places: places) }
        }
        out.goal = moveGoal(d.goal, r.move)
        out.metrics = moveTargets(d.metrics, onAmount) { _ in r.move }
        return out
    }

    /// `setMeasureUnit(d, unit)`: the owner's unit on a measured amount.
    public static func setMeasureUnit(_ d: TrackerDraft, _ unit: String, system: UnitSystem) -> TrackerDraft {
        guard let now = draftMeasure(d, system: system), Units.isUnitOf(unit, now.dimension), unit != now.unit else { return d }
        return setMeasure(d, now.dimension, unit: unit, system: system)
    }

    /// A quick pick's figure, as the picks' editor wrote it (`QuickPicksState`
    /// read what was typed); nil for none.
    private static func figure(_ p: PresetRow) -> Double? {
        let text = JSText.trim(p.value)
        guard !text.isEmpty else { return nil }
        let n = jsNumber(string: text)
        return n.isFinite ? n : nil
    }

    /// `repickPresets`: typed in `from`, now in `to` at full precision. A pick
    /// that adds is a step, so it moves as a difference (a °F step is right).
    private static func repick(_ rows: [PresetRow], from: MeasureUnit, to: MeasureUnit) -> [PresetRow] {
        rows.map { p in
            guard let n = figure(p) else { return p }
            var v = to.fromBase(from.toBase(n))
            if p.op == .add { v -= to.fromBase(from.toBase(0)) }
            var out = p
            out.value = jsNumberString(v)
            return out
        }
    }

    /// `roundPresets`: a measured amount's come back at a precision.
    private static func round(_ rows: [PresetRow], places: Int) -> [PresetRow] {
        rows.map { p in
            guard let n = figure(p) else { return p }
            var out = p
            out.value = jsNumberString(jsRound(n * Scale.pow10[places]) / Scale.pow10[places])
            return out
        }
    }

    /// `setColumnMeasure(d, rowId, dimension, unit)`: the same for a form's
    /// number column, with a goal and metrics on it, or on a total worked out
    /// from it, moving too. A ratio dividing it loses its target when what it
    /// measures changes: a pace is no longer a pace.
    public static func setColumnMeasure(_ d: TrackerDraft, rowId: String, _ dimension: String, unit: String? = nil,
                                        system: UnitSystem) -> TrackerDraft {
        let rows = d.config.fields ?? []
        guard let i = rows.firstIndex(where: { JSText.utf8Equal($0.id, rowId) }) else { return d }
        let row = rows[i]
        guard row.type.isEmpty || row.type == "number",
              let r = remeasure(MeasureSpec(row), dimension, unit, system) else { return d }
        var changed = row
        changed.apply(r.spec)
        var out = d
        out.config.fields?[i] = changed
        let key = rowKey(row)
        let before: FormSide = (d.config.rollups ?? [], rows), after: FormSide = (d.config.rollups ?? [], out.config.fields ?? [])
        if let g = d.goal?.raw {
            if Units.isString(g["basis"], "field"), !key.isEmpty, Units.isString(g["key"], key) {
                out.goal = moveGoal(d.goal, r.move)
            } else if Units.isString(g["basis"], "rollup") {
                out.goal = moveGoal(d.goal, rollupMove(g["key"], before: before, after: after, system: system))
            }
        }
        if !key.isEmpty { out.metrics = moveTargets(out.metrics, { isOnColumn($0, key) }) { _ in r.move } }
        out.metrics = moveTotals(out.metrics, before: before, after: after, system: system)
        if !key.isEmpty, columnMeasure(row, system: system)?.dimension != columnMeasure(changed, system: system)?.dimension {
            out.metrics = dropTargets(out.metrics) { isRatio($0, over: [key]) }
        }
        return out
    }

    /// The metrics on a total, each moved as a goal on it would be.
    static func moveTotals(_ metrics: [MetricDef]?, before: FormSide, after: FormSide, system: UnitSystem) -> [MetricDef]? {
        moveTargets(metrics, { Units.isString($0["basis"], "rollup") }) {
            rollupMove($0["field"], before: before, after: after, system: system)
        }
    }

    /// A ratio that divides one of these columns, or by one.
    static func isRatio(_ m: JSONObject, over keys: [String]) -> Bool {
        Units.isString(m["basis"], "ratio")
            && keys.contains { Units.isString(m["field"], $0) || Units.isString(m["over"], $0) }
    }
}

extension TrackerForm.MeasureSpec {
    init(_ row: FieldDraftRow) {
        self.init(unit: row.unit, scale: row.scale, dimension: row.dimension, unitPick: row.unitPick)
    }
}

extension FieldDraftRow {
    mutating func apply(_ spec: TrackerForm.MeasureSpec) {
        unit = spec.unit ?? ""
        scale = spec.scale ?? 0
        dimension = spec.dimension
        unitPick = spec.unitPick
    }
}
