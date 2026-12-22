// Drafts from a pasted spec and from a preset (05 §2.2.9 to §2.2.12;
// `src/utils/trackerDraft.js`). Both become an editable draft, so what they
// write goes through `Drafts.buildFields` like a tracker made by hand; the
// web's `buildPresetFields` is not ported.

import Foundation

extension Drafts {
    // MARK: - A pasted spec

    /// `draftFromSpec(parsed, { system })`: a parsed spec as a draft: figures
    /// real again, columns as rows. nil when it says no kind of tracker. One
    /// that measures is typed in its owner's unit: its pin, else `system`'s.
    public static func draftFromSpec(_ r: SpecParse, system: UnitSystem) -> TrackerDraft? {
        let v = r.value
        guard let substrate = v.substrate else { return nil }
        let methods = Kinds.inputMethods[substrate] ?? []
        let input = v.inputMethod.flatMap(InputMethod.init(rawValue:)).flatMap { methods.contains($0) ? $0 : nil } ?? methods.first
        let c = v.config
        let scale = Scale.clamp(c.raw["scale"])
        let dimension = substrate == .number && input == .value && !jsTruthy(c.raw["connection"])
            ? MeasureDimension.named(c.raw["dimension"]?.stringValue) : nil

        var config = DraftConfig()
        let presets = c.presets
        if let dimension {
            let pick = picked(c.raw["unitOverride"]?.stringValue, of: dimension) ?? dimension.unit(system)
            config.dimension = dimension.rawValue
            config.unitPick = pick.rawValue
            config.scale = places(pick)
            config.presets = presets.map {
                deserializePresets($0, scale: dimension.scale, measured: (Measure(dimension: dimension), pick))
            }
        } else {
            config.unit = nonBlank(c.unit)
            if scale > 0 { config.scale = scale }
            config.presets = presets.map { deserializePresets($0, scale: scale) }
        }
        if let rating = c.rating {
            config.rating = RatingDraft(min: rating.raw["min"].map(jsNumber), max: rating.raw["max"].map(jsNumber),
                                        labels: rating.labels ?? [])
        }
        config.categories = c.categories
        config.vocabulary = c.vocabulary
        if let step = c.entryConfig?.raw["step"], !step.isNull {
            config.step = Swift.max(1, jsRound(fromStored(jsNumber(step), scale: scale)))
        }
        let fields = c.fields ?? []
        switch substrate {
        case .dataset:
            config.fields = measuredRows(fields.map(\.raw)) { Units.pickedUnit($0, system: system) }
            config.rollups = rollupRows((c.rollups ?? []).map(\.raw))
        case .game:
            // A spec can't say a scorecard, so it takes the tile's.
            if let tile = preset(for: .game, .scorecard) {
                let card = DraftConfig(defaults: tile.defaults)
                config.format = card.format
                config.scoring = card.scoring
                config.resultMode = card.resultMode
                config.rollups = card.rollups
                config.roundFields = fields.isEmpty
                    ? card.roundFields : GamePresets.toDraftRoundFields(fields, makeId: generateRkey)
            }
        case .project:
            config.milestones = []
        default:
            break
        }

        var d = TrackerDraft()
        d.substrate = substrate
        d.inputMethod = input
        d.presetId = preset(for: substrate, input)?.id
        d.name = v.name
        d.description = v.description
        d.color = v.color
        d.visibility = v.visibility
        d.engagement = v.engagement?.rawValue ?? ""
        d.config = config
        d.connection = c.connection
        d.goal = v.goal
        return d
    }

    /// A unit's places, nil for none (the JS leaves `scale` off).
    private static func places(_ unit: MeasureUnit) -> Int? {
        let n = Units.decimalsFor(unit.rawValue)
        return n > 0 ? n : nil
    }

    /// Stored columns as rows, a measuring one in the unit `pick` gives: its
    /// typed unit blank and its step that unit's places.
    private static func measuredRows(_ columns: [JSONObject], pick: (JSONObject) -> MeasureUnit?) -> [FieldDraftRow] {
        let rows = GamePresets.toDraftRoundFields(columns.map(FieldDef.init(raw:)), makeId: generateRkey)
        return zip(rows, columns).map { row, column in
            guard let dimension = columnDimension(column), let unit = pick(column) else { return row }
            var out = row
            out.dimension = dimension.rawValue
            out.unitPick = unit.rawValue
            out.unit = ""
            out.scale = .int(Units.decimalsFor(unit.rawValue))
            return out
        }
    }

    /// What a stored column measures: only a number one does.
    private static func columnDimension(_ column: JSONObject) -> MeasureDimension? {
        guard !jsTruthy(column["type"]) || Units.isString(column["type"], "number") else { return nil }
        return MeasureDimension.named(column["dimension"]?.stringValue)
    }

    /// A spec's or a preset's totals as rows: a typed unit is never carried.
    private static func rollupRows(_ rollups: [JSONObject]) -> [RollupDraftRow] {
        rollups.map { r in
            RollupDraftRow(id: generateRkey(), key: r["key"]?.stringValue ?? "", label: r["label"]?.stringValue ?? "",
                           expr: r["expr"]?.stringValue ?? "")
        }
    }

    // MARK: - A preset

    /// `presetGoal(goal, scale, now, storeTarget)`: a preset's goal, whose
    /// figures are real, in the stored shape. A plan (`dueInDays`) ends that
    /// many days from `now` and starts today, as day stamps.
    private static func presetGoal(_ g: JSONObject?, now: Date, cal: JSCalendar, store: (Double) -> Double?) -> Goal? {
        guard let g else { return nil }
        if Units.isString(g["type"], "streak") {
            var cadence: JSONObject = ["frequency": truthyValue(g["frequency"]) ?? "daily"]
            if let times = g["timesPerPeriod"], jsNumber(times) > 1 { cadence["timesPerPeriod"] = times }
            if let rate = g["rate"], !rate.isNull { cadence["rate"] = rate }
            return Goal(raw: ["type": "streak", "cadence": .object(cadence)])
        }
        guard Units.isString(g["type"], "reach") else { return nil }
        let basis = truthyValue(g["basis"]) ?? "value"
        var goal: JSONObject = ["type": "reach", "basis": basis, "aggregation": truthyValue(g["aggregation"]) ?? "sum",
                                "direction": truthyValue(g["direction"]) ?? "increase"]
        goal["key"] = truthyValue(g["key"])
        if let target = g["targetValue"], !target.isNull {
            let real = jsNumber(target)
            goal["targetValue"] = (basis == "count" ? jsRound(real) : store(real)).map(number)
        }
        goal["period"] = truthyValue(g["period"])
        goal["scope"] = truthyValue(g["scope"])
        if let days = g["dueInDays"], jsTruthy(days) {
            let due = now.addingTimeInterval(jsNumber(days) * 86400)
            goal["deadline"] = Dates.dayStamp(cal.dayKey(due)).map(JSONValue.string)
            goal["startDate"] = Dates.dayStamp(cal.dayKey(now)).map(JSONValue.string)
        }
        return Goal(raw: goal)
    }

    private static func truthyValue(_ v: JSONValue?) -> JSONValue? { jsTruthy(v) ? v : nil }

    /// `datasetGoalStore(preset, fields)`: how a form's goal stores its
    /// target when what it reads measures: a column's at its dimension's
    /// scale, a total's in the base unit alone. nil when it doesn't measure.
    private static func datasetGoalStore(_ p: JSONObject) -> ((Double) -> Double?)? {
        guard let g = p["goal"]?.objectValue, let key = g["key"] else { return nil }
        func named(_ list: String) -> JSONObject? {
            (p[list]?.arrayValue ?? []).lazy.compactMap(\.objectValue).first { $0["key"] == key }
        }
        let dimension: MeasureDimension, scale: Int
        if Units.isString(g["basis"], "field") {
            guard let column = named("fields"), let measured = columnDimension(column) else { return nil }
            (dimension, scale) = (measured, measured.scale)
        } else if Units.isString(g["basis"], "rollup") {
            let fields = (p["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
            guard let total = named("rollups"),
                  let measured = MeasureDimension.named(
                    DatasetSchema.inferRollupDimension(total["expr"]?.stringValue, fields: fields)) else { return nil }
            (dimension, scale) = (measured, 0)
        } else {
            return nil
        }
        let unit = picked(g["unit"]?.stringValue, of: dimension) ?? dimension.unit(.metric)
        return { real in
            let n = jsRound(unit.toBase(real) * Scale.pow10[scale])
            return n.isFinite ? n : nil
        }
    }

    /// `draftFromPreset(preset, { now, system })`: a preset as a New tracker
    /// draft. A measuring one is typed in its owner's unit (its own on
    /// metric, the counterpart on imperial) with its target in the base unit;
    /// its picks' names stay as written.
    public static func draftFromPreset(_ p: OnboardingPreset?, now: Date, system: UnitSystem,
                                       cal: JSCalendar) -> TrackerDraft? {
        guard let p else { return nil }
        let raw = p.raw, substrate = p.substrate
        let presetInput = p.inputMethod
        let isNumber = substrate == .number
        let measured = isNumber && presetInput == .value && !jsTruthy(raw["connection"])
            ? MeasureDimension.named(raw["dimension"]?.stringValue) : nil
        let scale = isNumber && presetInput != .rating && measured == nil ? Scale.clamp(raw["scale"]) : 0
        var config = DraftConfig()
        var input = presetInput
        var store: ((Double) -> Double?)?
        let picks = (raw["presets"]?.arrayValue ?? []).compactMap(Preset.init(json:))

        switch substrate {
        case .number:
            if let measured {
                let own = picked(raw["unit"]?.stringValue, of: measured) ?? measured.unit(.metric)
                let pick = MeasureUnit.named(OnboardingPresets.pickedUnit(raw, system: system)) ?? own
                config.dimension = measured.rawValue
                config.unitPick = pick.rawValue
                config.scale = places(pick)
                if !picks.isEmpty {
                    config.presets = picks.map { q in
                        let real = q.raw["value"].flatMap { $0.isNull ? nil : jsNumber($0) }
                        // Real figures here, never a stored integer's.
                        return PresetRow(id: nonBlank(q.id) ?? generateRkey(), label: q.label ?? "",
                                         value: real.map { jsNumberString(pick.fromBase(own.toBase($0))) } ?? "",
                                         op: q.op == .add ? .add : .set, note: q.note)
                    }
                }
                store = { Double(OnboardingPresets.baseStored($0, spec: raw)) }
            } else {
                config.unit = nonBlank(raw["unit"]?.stringValue)
                if scale > 0 { config.scale = scale }
                if presetInput == .rating, let r = raw["rating"]?.objectValue {
                    config.rating = RatingDraft(min: r["min"]?.doubleValue ?? 1, max: r["max"]?.doubleValue ?? 5,
                                                labels: (r["labels"]?.arrayValue ?? []).compactMap(\.stringValue))
                }
                if !picks.isEmpty { config.presets = deserializePresets(picks, scale: scale) }
            }
        case .time:
            input = .clock
            config.categories = (raw["categories"]?.arrayValue ?? []).compactMap(\.stringValue)
        case .list:
            input = presetInput ?? .composer
            let words = (raw["vocabulary"]?.arrayValue ?? []).compactMap(\.stringValue)
            if !words.isEmpty { config.vocabulary = words }
        case .dataset:
            input = .form
            if Units.isString(raw["entryMode"], "workout") {
                config.entryMode = "workout"
                config.sport = nonBlank(raw["sport"]?.stringValue)
            }
            config.fields = measuredRows((raw["fields"]?.arrayValue ?? []).compactMap(\.objectValue)) {
                MeasureUnit.named(OnboardingPresets.pickedUnit($0, system: system))
            }
            config.rollups = rollupRows((raw["rollups"]?.arrayValue ?? []).compactMap(\.objectValue))
            store = datasetGoalStore(raw)
        case .game:
            input = .scorecard
            config.format = Units.isString(raw["format"], "solo") ? .solo : .versus
            config.entryMode = nonBlank(raw["entryMode"]?.stringValue)
            config.roundFields = GamePresets.toDraftRoundFields(
                (raw["roundFields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:)), makeId: generateRkey)
            config.rollups = rollupRows((raw["rollups"]?.arrayValue ?? []).compactMap(\.objectValue))
            if let scoring = raw["scoring"]?.objectValue, jsTruthy(scoring["key"]) { config.scoring = ScoringRule(raw: scoring) }
            config.resultMode = raw["resultMode"].flatMap(GameResultMode.init(json:)) ?? .derived
        case .project:
            input = nil
            config.milestones = (raw["milestones"]?.arrayValue ?? []).compactMap(\.stringValue).map {
                MilestoneRow(id: generateRkey(), title: $0)
            }
        }

        let goalScale = isNumber ? scale : substrate == .dataset ? Scale.clamp(raw["goal"]?.objectValue?["scale"]) : 0
        var goal: Goal?
        if substrate != .project {
            goal = presetGoal(raw["goal"]?.objectValue, now: now, cal: cal) { real in
                store.map { $0(real) } ?? storedNumber(real, scale: goalScale)
            }
        }
        // A list's and a game's target counts what was written.
        if substrate == .list || substrate == .game, goal?.type == .reach { goal?.basis = .count }

        var d = TrackerDraft()
        d.substrate = substrate
        d.inputMethod = input
        d.presetId = preset(for: substrate, input)?.id
        d.name = p.name
        if substrate == .list { d.description = raw["description"]?.stringValue ?? "" }
        d.icon = p.icon ?? ""
        d.color = p.color
        d.config = config
        if isNumber { d.connection = raw["connection"].flatMap(ConnectionConfig.init(json:)) }
        d.goal = goal
        if let metrics = raw["metrics"]?.arrayValue, !metrics.isEmpty {
            d.metrics = metrics.compactMap(MetricDef.init(json:))
        }
        return d
    }

    /// `presetFields(preset, { now, system })`: what a preset writes, through
    /// the one producer. It says nothing of who sees it, so the account's
    /// default answers.
    public static func presetFields(_ p: OnboardingPreset?, now: Date, system: UnitSystem, cal: JSCalendar) -> JSONObject? {
        draftFromPreset(p, now: now, system: system, cal: cal).map { buildFields($0, now: now, system: system, cal: cal) }
    }
}
