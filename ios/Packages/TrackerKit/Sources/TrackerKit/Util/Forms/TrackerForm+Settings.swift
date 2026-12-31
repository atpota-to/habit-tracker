// A stored tracker in the form (docs/ios/port/05-utils-trackers.md §2.3.16 to
// §2.3.22; `src/utils/trackerForm.js`): read back as a draft, what is fixed
// once it is logged, and the one patch its Save writes. The patch holds only
// what the person changed, so a field another device wrote meanwhile is never
// put back.

import Foundation

/// `locksFor(tracker, count)`: what is fixed once a tracker has entries.
public struct Locks: Sendable, Hashable {
    /// How many entries fix them.
    public var count: Int
    public var inputMethod: Bool
    /// A number's precision.
    public var scale: Bool
    public var ratingRange: Bool
    /// A game with matches keeps its format, a cricket scorecard, its scored
    /// column and its stored columns' type and precision
    /// (`GameScorecard.locks`).
    public var game: Bool
    /// A form's mode (a workout's), fixed when it is made.
    public var entryMode: Bool
    /// What a number measures. The unit it is read in stays open.
    public var dimension: Bool
    /// The columns that hold data: their type, precision and measure.
    public var fieldKeys: Set<String>

    public init(count: Int = 0, inputMethod: Bool = false, scale: Bool = false, ratingRange: Bool = false, game: Bool = false,
                entryMode: Bool = false, dimension: Bool = false, fieldKeys: Set<String> = []) {
        self.count = count
        self.inputMethod = inputMethod
        self.scale = scale
        self.ratingRange = ratingRange
        self.game = game
        self.entryMode = entryMode
        self.dimension = dimension
        self.fieldKeys = fieldKeys
    }
}

/// What a tracker's settings lock while it fills in from Apple Health.
public struct HealthFormLocks: Sendable, Hashable {
    /// How it's logged.
    public var howLogged: Bool
    /// A free-text unit and its precision.
    public var unit: Bool
    /// What it measures. The unit it is read in stays open (D-25).
    public var dimension: Bool
    /// A workout's sport; its columns and routes stay open.
    public var sport: Bool

    public init(howLogged: Bool = false, unit: Bool = false, dimension: Bool = false, sport: Bool = false) {
        self.howLogged = howLogged
        self.unit = unit
        self.dimension = dimension
        self.sport = sport
    }
}

extension TrackerForm {
    // MARK: - A tracker as a draft (2.3.16)

    /// `draftFromTracker(tracker)`: a stored tracker as a draft the editors
    /// can work on: figures as typed, columns as rows. Its `buildFields` reads
    /// back the tracker's own settings. A measured amount opens in its owner's
    /// unit: their pin, else their system's.
    public static func draftFromTracker(_ t: TrackerRef, viewer: UnitsViewer, cal: JSCalendar) -> TrackerDraft {
        guard let substrate = t.substrate else { return .empty }
        let v = t.value
        func text(_ key: String) -> String { Analytics.truthyString(v[key]) ?? "" }
        func strings(_ key: String) -> [String] { (v[key]?.arrayValue ?? []).map { $0.isNull ? "" : jsString($0) } }
        func objects<T: LexiconObject>(_ key: String) -> [T] { (v[key]?.arrayValue ?? []).compactMap(T.init(json:)) }
        let methods = Kinds.inputMethods[substrate] ?? []
        let input: InputMethod? = switch substrate {
        case .dataset: .form
        case .project: nil
        default: v["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)).flatMap { methods.contains($0) ? $0 : nil }
            ?? methods.first
        }

        var config = DraftConfig()
        func columns(_ key: String) -> [FieldDraftRow] {
            DatasetSchema.fieldsToRows(objects(key), makeId: { generateRkey() }, system: viewer.system)
        }
        func totals() -> [RollupDraftRow] { DatasetSchema.rollupsToRows(objects("rollups"), makeId: { generateRkey() }) }
        switch substrate {
        case .number:
            let scale = Scale.clamp(v["scale"])
            let measure = input == .value && Figures.isMeasured(FigureHolder(t)) ? Units.measureOfSpec(v) : nil
            if let measure, let pick = Units.pickedUnit(v, system: viewer.system) {
                config.dimension = measure.dimension.rawValue
                config.unitPick = pick.rawValue
                // What Something else would give back starts as the pick's.
                config.unit = ""
                config.scale = pick.decimals
                config.presets = Drafts.deserializePresets(objects("presets"), scale: measure.scale, measured: (measure, pick))
            } else {
                config.unit = Analytics.truthyString(v["unit"])
                config.scale = scale
                config.presets = Drafts.deserializePresets(objects("presets"), scale: scale)
            }
            if let step = v["entry"]?.objectValue?["step"], !step.isNull {
                let n = Analytics.numberOr0(step)
                config.step = max(1, jsRound(n == 0 ? 1 : n))
            }
            if input == .rating {
                let r = v["rating"]?.objectValue ?? [:]
                func end(_ key: String, _ fallback: Double) -> Double { Units.isNullish(r[key]) ? fallback : jsNumber(r[key]) }
                config.rating = RatingDraft(min: end("min", 1), max: end("max", 5),
                                            labels: (r["labels"]?.arrayValue ?? []).map { $0.isNull ? "" : jsString($0) })
            }
        case .time:
            config.categories = strings("categories")
        case .list:
            config.vocabulary = strings("vocabulary")
        case .dataset:
            if Units.isString(v["entryMode"], "workout") {
                config.entryMode = "workout"
                config.sport = Drafts.nonBlank(v["sport"]?.stringValue)
                // One this app doesn't know rides through a save untouched.
                config.routes = v["routes"]?.objectValue?["visibility"]?.stringValue.flatMap(RouteVisibility.init(rawValue:))
            }
            config.fields = columns("fields")
            config.rollups = totals()
        case .game:
            config.format = Units.isString(v["format"], "solo") ? .solo : .versus
            config.entryMode = Analytics.truthyString(v["entryMode"])
            config.roundFields = columns("roundFields")
            config.rollups = totals()
            if jsTruthy(v["scoring"]?.objectValue?["key"]) { config.scoring = v["scoring"].flatMap(ScoringRule.init(json:)) }
            config.resultMode = v["resultMode"].flatMap(GameResultMode.init(json:))
        case .project:
            config.milestones = ProjectModel.stepsInOrder(objects("milestones") as [Milestone], order: { $0.raw["order"] }).map { m in
                // Every row names its link, none too, so a changed one shows.
                let link: StepLink = m.isLinked ? .linked(jsString(m.raw["trackerUri"])) : .unlinked
                return MilestoneRow(id: Analytics.truthyString(m.raw["id"]) ?? "", title: Analytics.truthyString(m.raw["title"]) ?? "",
                                    done: m.isLinked ? nil : jsTruthy(m.raw["done"]), link: link)
            }
            let dates = Dates(cal: cal, words: DateWords(locale: Units.enUS, cal: cal))
            config.targetDate = dates.isoToDate(v["targetDate"]?.stringValue)
        }

        var d = TrackerDraft.empty
        d.substrate = substrate
        d.inputMethod = input
        d.presetId = Drafts.preset(for: substrate, input)?.id
        d.name = text("name")
        d.description = text("description")
        d.prompt = text("prompt")
        d.icon = text("icon")
        d.color = TrackerLabels.labelOf(v["color"]?.stringValue)?.rawValue ?? ""
        d.visibility = Units.isString(v["visibility"], "public") ? .public : .unlisted
        d.engagement = text("engagement")
        d.space = Drafts.nonBlank(t.space)
        d.config = config
        d.connection = v["connection"].flatMap(ConnectionConfig.init(json:))
        d.goal = v["goal"].flatMap(Goal.init(json:))
        d.metrics = objects("metrics")
        return d
    }

    /// `keepRowIds(prev, next)`: a draft read again from the same tracker with
    /// each column row that `prev` showed keeping its id, by its stored key,
    /// so another device's edit never remounts the rows it didn't touch.
    public static func keepRowIds(_ prev: TrackerDraft?, _ next: TrackerDraft) -> TrackerDraft {
        guard let prev else { return next }
        func kept<Row>(_ was: [Row]?, _ now: [Row]?, key: (Row) -> String, id: WritableKeyPath<Row, String>) -> [Row]? {
            guard let was, let now else { return now }
            var ids: [CodeUnits: String] = [:]
            for row in was where !key(row).isEmpty && !row[keyPath: id].isEmpty { ids[CodeUnits(key(row))] = row[keyPath: id] }
            return now.map { row in
                guard !key(row).isEmpty, let old = ids[CodeUnits(key(row))] else { return row }
                var out = row
                out[keyPath: id] = old
                return out
            }
        }
        var out = next
        out.config.fields = kept(prev.config.fields, next.config.fields, key: \.key, id: \.id)
        out.config.roundFields = kept(prev.config.roundFields, next.config.roundFields, key: \.key, id: \.id)
        out.config.rollups = kept(prev.config.rollups, next.config.rollups, key: \.key, id: \.id)
        return out
    }

    // MARK: - What is fixed (2.3.17)

    /// `locksFor(tracker, count)`: 0 entries free everything but a form's
    /// mode.
    public static func locks(for t: TrackerRef, count: Int = 0) -> Locks {
        let on = count > 0
        let number = t.substrate == .number, game = t.substrate == .game, form = t.substrate == .dataset
        var out = Locks(count: max(0, count), inputMethod: on, scale: on && number,
                        ratingRange: on && number && Units.isString(t.value["inputMethod"], "rating"), game: on && game,
                        entryMode: form, dimension: on && number)
        if on, form || game {
            out.fieldKeys = Set((t.value[game ? "roundFields" : "fields"]?.arrayValue ?? [])
                .compactMap { $0.objectValue?["key"]?.stringValue })
        }
        return out
    }

    /// 25 §3.3: a tracker filling in from Apple Health on this device keeps how
    /// it's logged, its unit and what it measures; a workout whose link reads
    /// keeps only its sport.
    public static func healthLocks(_ t: TrackerRef?, device: HealthDeviceEntry?) -> HealthFormLocks {
        guard let t, let link = HealthGate.effectiveLink(record: t.tracker.health, device: device)?.link,
              link.direction == .read || link.direction == .both else { return HealthFormLocks() }
        if Workout.isWorkout(t) { return HealthFormLocks(sport: true) }
        return HealthFormLocks(howLogged: true, unit: true, dimension: true)
    }

    // MARK: - What a Save writes (2.3.18)

    /// `sameValue(a, b)`: the same once serialized: key order doesn't count, a
    /// list's does, and an absent value isn't `null`.
    public static func sameValue(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        // What is still to compare is kept here, not on the call stack: a
        // Darwin secondary thread has 512 KB, too little for a deep value.
        var open = [(a, b)]
        while let pair = open.popLast() {
            switch pair {
            case (.object(let x)?, .object(let y)?):
                guard x.count == y.count else { return false }
                for (key, value) in x {
                    guard let other = y[key] else { return false }
                    open.append((value, other))
                }
            case (.array(let x)?, .array(let y)?):
                guard x.count == y.count else { return false }
                for (value, other) in zip(x, y) { open.append((value, other)) }
            default:
                guard Units.jsSame(pair.0, pair.1) else { return false }
            }
        }
        return true
    }

    /// The settings a draft saves, by key: what `settingsPatch` and
    /// `draftChanged` compare.
    private static func built(_ d: TrackerDraft, _ system: UnitSystem, _ cal: JSCalendar) -> JSONObject {
        Drafts.buildFields(d, now: noTime, system: system, cal: cal)
    }

    /// Handled by their own setters, or by the project's step actions.
    private static let notInPatch: Set<String> = [
        "goal", "visibility", "engagement", "connection", "milestones", "startDate",
    ]

    /// `settingsPatch(initial, draft, tracker, locks)`: the fields an edited
    /// draft makes against the draft it was opened from (`initial`). A key the
    /// edit clears is removed. What is locked is held to the record, a
    /// counter's step keeps the guardrails stored beside it, and a name is
    /// never cleared. Quick picks, metrics' targets and the entry bounds are
    /// written at the precision and measure the record is left with
    /// (`settle`).
    public static func settingsPatch(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, _ locks: Locks? = nil,
                                     system: UnitSystem, cal: JSCalendar) -> RecordPatch {
        let locks = locks ?? Self.locks(for: t)
        let settled = settle(initial, d, t, locks, goalBase: initial.goal, system: system, cal: cal)
        let a = built(settled.base, system, cal), b = built(settled.draft, system, cal), cur = t.value
        func measures(_ o: JSONObject) -> Bool { Units.isDimension(o["dimension"]?.stringValue) }
        let curMeasured = measures(cur)

        /// What it measures is fixed once logged (D-24): a measured record
        /// keeps its dimension, its base unit and scale (its pin stays open); a
        /// free-text one keeps its unit and never takes a pin.
        func heldByMeasure(_ key: String) -> Bool {
            guard locks.dimension else { return false }
            switch key {
            case "dimension": return true
            // Picks are stored in the record's own unit.
            case "presets": return curMeasured != measures(b)
            case "unit": return curMeasured || measures(b)
            case "scale": return curMeasured
            case "unitOverride": return !curMeasured
            default: return false
            }
        }
        func isHeld(_ key: String) -> Bool {
            switch key {
            case "format": locks.game
            case "entryMode": locks.game || locks.entryMode
            case "inputMethod": locks.inputMethod
            case "scale": locks.scale || heldByMeasure(key)
            default: heldByMeasure(key)
            }
        }

        var patch = RecordPatch()
        for key in Set(a.keys).union(b.keys)
        where !notInPatch.contains(key) && !isHeld(key) && !sameValue(a[key], b[key]) {
            patch.setJSON(key, b[key])
        }
        if patch.touches("name"), JSText.trim(patch.values["name"]?.stringValue ?? "").isEmpty { patch["name"] = nil }
        let bounds = moveEntry(cur["entry"], settled.carry)
        if !patch.touches("entry") {
            if !sameValue(bounds, cur["entry"]) { patch.setJSON("entry", bounds) }
        } else {
            var entry = bounds?.objectValue ?? [:]
            entry["step"] = nil
            entry.merge(patch.values["entry"]?.objectValue ?? [:]) { $1 }
            patch.setJSON("entry", entry.isEmpty ? nil : .object(entry))
        }
        if patch.touches("rating"), locks.ratingRange, let stored = cur["rating"]?.objectValue {
            var rating = patch.values["rating"]?.objectValue ?? [:]
            rating["min"] = stored["min"]
            rating["max"] = stored["max"]
            patch.setJSON("rating", .object(rating))
        }
        if !locks.fieldKeys.isEmpty {
            for list in ["fields", "roundFields"] where patch.touches(list) {
                var stored: [CodeUnits: JSONObject] = [:]
                for column in (cur[list]?.arrayValue ?? []).compactMap(\.objectValue) {
                    if let key = column["key"]?.stringValue { stored[CodeUnits(key)] = column }
                }
                patch.setJSON(list, .array((patch.values[list]?.arrayValue ?? []).map { column in
                    guard let new = column.objectValue, let key = new["key"]?.stringValue, locks.fieldKeys.contains(key),
                          let old = stored[CodeUnits(key)] else { return column }
                    return .object(held(new, to: old))
                }))
            }
        }
        // A game with matches keeps the column its score adds up and how:
        // every match stores its total from it. Who wins stays open.
        if patch.touches("scoring"), locks.game, let stored = cur["scoring"]?.objectValue, jsTruthy(stored["key"]) {
            var scoring = patch.values["scoring"]?.objectValue ?? stored
            scoring["key"] = stored["key"]
            scoring["aggregation"] = stored["aggregation"]
            if sameValue(.object(scoring), .object(stored)) {
                patch["scoring"] = nil
            } else {
                patch.setJSON("scoring", .object(scoring))
            }
        }
        return patch
    }

    /// A column that holds data, as edited: its type, its precision, a
    /// rating's range and what it measures are the stored one's. The owner's pin is the draft's, since
    /// it never changes a stored figure.
    private static func held(_ new: JSONObject, to old: JSONObject) -> JSONObject {
        func present(_ key: String) -> JSONValue? { Units.isNullish(old[key]) ? nil : old[key] }
        var out = new
        out["type"] = old["type"]
        out["scale"] = present("scale")
        // Its rows are answers within this range (its answers' words stay open).
        if Units.isString(old["type"], "rating") { for end in ["min", "max"] { out[end] = present(end) } }
        if Units.isDimension(old["dimension"]?.stringValue) {
            out["dimension"] = old["dimension"]
            if let unit = present("unit") { out["unit"] = unit }
            let pin = Units.jsSame(new["dimension"], old["dimension"]) ? new["unitOverride"] : old["unitOverride"]
            out["unitOverride"] = jsTruthy(pin) ? pin : nil
        } else {
            // A free-text column stays free text, with its own unit.
            if Units.isDimension(new["dimension"]?.stringValue) { out["unit"] = present("unit") }
            out["dimension"] = nil
            out["unitOverride"] = nil
        }
        return out
    }

    /// `previewTracker(tracker, draft, fields)`: the tracker as Save would
    /// leave it: `settingsPatch`'s fields over the record, and what has its
    /// own setter (the goal, who sees it, a project's steps) from the draft.
    public static func previewTracker(_ t: TrackerRef, _ d: TrackerDraft, fields: RecordPatch = .init()) -> TrackerRef {
        previewTracker(t, d, fields: fields, goal: d.goal, opened: nil)
    }

    /// The same with the goal the Save writes (`settingsGoal`), and a
    /// project's steps as the page opened (`mergeMilestones`).
    public static func previewTracker(_ t: TrackerRef, _ d: TrackerDraft, fields: RecordPatch, goal: Goal?, opened: [MilestoneRow]?) -> TrackerRef {
        var out = t
        out.value = fields.applied(to: t.value)
        out.value["goal"] = goal.flatMap { jsTruthy($0.raw["type"]) ? $0.json : nil }
        let chosen = (d.visibility ?? .unlisted).rawValue
        if Drafts.nonBlank(t.space) == nil, chosen != Analytics.truthyString(t.value["visibility"]) ?? "unlisted" {
            out.value["visibility"] = .string(chosen)
        }
        if t.substrate == .project {
            let stored = (t.value["milestones"]?.arrayValue ?? []).compactMap(Milestone.init(json:))
            out.value["milestones"] = .array(mergeMilestones(stored: stored, rows: d.config.milestones ?? [], opened: opened).map(\.json))
        }
        return out
    }

    /// `draftChanged(initial, draft)`: does a draft differ from the one it was
    /// opened from in anything a Save would write?
    public static func draftChanged(_ initial: TrackerDraft, _ d: TrackerDraft, system: UnitSystem) -> Bool {
        let a = built(initial, system, noZone), b = built(d, system, noZone)
        return Set(a.keys).union(b.keys).contains { key in
            !["startDate", "milestones", "connection"].contains(key) && !sameValue(a[key], b[key])
        }
    }

    // MARK: - A project's steps (2.3.21)

    /// `mergeMilestones(stored, rows, opened)`: a project's edited steps as
    /// the record's: a stored step keeps everything it had with its new title
    /// and place, a new one starts not done, a blank new one is dropped. A row
    /// that names another link, or none, is relinked and loses any `done`.
    ///
    /// `opened` is the rows as the page opened them: then only what the person
    /// changed since is written over what is stored now, step by step. A step
    /// linked, renamed, added, moved or removed elsewhere meanwhile stays so,
    /// unless they changed the same thing of it here.
    public static func mergeMilestones(stored: [Milestone], rows: [MilestoneRow], opened: [MilestoneRow]? = nil) -> [Milestone] {
        var byId: [CodeUnits: Milestone] = [:], before: [CodeUnits: MilestoneRow] = [:]
        for step in stored { if let id = Drafts.nonBlank(step.raw["id"]?.stringValue) { byId[CodeUnits(id)] = step } }
        for row in opened ?? [] where !row.id.isEmpty { before[CodeUnits(row.id)] = row }
        func text(_ row: MilestoneRow) -> String { JSText.trim(row.title) }
        func renamed(_ row: MilestoneRow) -> Bool { before[CodeUnits(row.id)].map { !JSText.utf8Equal(text($0), text(row)) } ?? true }
        func relinked(_ row: MilestoneRow) -> Bool {
            guard row.link != .unchanged else { return false }
            return before[CodeUnits(row.id)].map { !JSText.utf8Equal($0.link.uri ?? "", row.link.uri ?? "") } ?? true
        }
        let kept = rows.filter { row in
            if byId[CodeUnits(row.id)] != nil { return true }
            // One removed elsewhere comes back only when it was changed here.
            if before[CodeUnits(row.id)] != nil, !renamed(row), !relinked(row) { return false }
            return !text(row).isEmpty || row.link.uri != nil
        }
        return (opened.map { mergedRows(stored, rows, kept, before: $0) } ?? kept).enumerated().map { i, row in
            let title = ProjectSteps.clampStepTitle(row.title)
            guard let old = byId[CodeUnits(row.id)] else {
                var o: JSONObject = ["id": .string(Drafts.nonBlank(row.id) ?? generateRkey()),
                                     "title": .string(title.isEmpty ? "Milestone" : title), "order": .int(i)]
                if let uri = row.link.uri { o["trackerUri"] = .string(uri) } else { o["done"] = false }
                return Milestone(raw: o)
            }
            var o = old.raw
            let link = row.link.uri.map(JSONValue.string)
            if relinked(row), !Units.jsSame(link, old.isLinked ? o["trackerUri"] : nil) {
                o["done"] = link == nil ? false : nil
                o["doneAt"] = nil
                o["trackerUri"] = link
            }
            if renamed(row), !title.isEmpty { o["title"] = .string(title) } else if !jsTruthy(o["title"]) { o["title"] = "Milestone" }
            o["order"] = .int(i)
            return Milestone(raw: o)
        }
    }

    /// The rows a Save leaves a project's steps as, in order: those stored
    /// now, as drawn, less the ones removed here and with each new one after
    /// the row it follows; or, when the person moved any, their own order with
    /// each step added elsewhere after the one it follows.
    private static func mergedRows(_ stored: [Milestone], _ rows: [MilestoneRow], _ kept: [MilestoneRow], before: [MilestoneRow]) -> [MilestoneRow] {
        var listed: [CodeUnits: MilestoneRow] = [:]
        for row in rows where !row.id.isEmpty { listed[CodeUnits(row.id)] = row }
        let had = before.map(\.id).filter { !$0.isEmpty }.map(CodeUnits.init), hadSet = Set(had)
        let there = ProjectModel.stepsInOrder(stored) { $0.raw["order"] }.compactMap { step -> MilestoneRow? in
            guard let id = Drafts.nonBlank(step.raw["id"]?.stringValue) else { return nil }
            if let row = listed[CodeUnits(id)] { return row }
            return hadSet.contains(CodeUnits(id)) ? nil : MilestoneRow(id: id, title: step.raw["title"]?.stringValue ?? "")
        }
        let now = kept.map { CodeUnits($0.id) }.filter(hadSet.contains), left = Set(now)
        return now == had.filter(left.contains) ? woven(there, kept) : woven(kept, there)
    }

    /// `list` with each row only `other` has set after the one it follows
    /// there.
    private static func woven(_ list: [MilestoneRow], _ other: [MilestoneRow]) -> [MilestoneRow] {
        var out = list
        func place(_ row: MilestoneRow) -> Int? { out.firstIndex { JSText.utf8Equal($0.id, row.id) } }
        for (i, row) in other.enumerated() where place(row) == nil {
            out.insert(row, at: i == 0 ? 0 : (place(other[i - 1]) ?? -1) + 1)
        }
        return out
    }
}
