// A tracker before it is saved (docs/ios/port/05-utils-trackers.md §2.2,
// §3.3; vectors §5.2; `src/utils/trackerDraft.js`): what New tracker, a
// tracker's settings, a pasted spec and a preset all fill in, and
// `Drafts.buildFields`, the one producer that turns it into a record's keys.
//
// - A draft holds REAL figures as they are typed ("2.5"); the record holds
//   scaled integers. The goal is the exception: a draft's goal is in the
//   stored shape already, so a change of precision or of unit re-writes it.
// - A preset (`draftFromPreset`), a spec (`draftFromSpec`) and a stored
//   tracker (`TrackerForm.draftFromTracker`) become drafts, and everything
//   goes back through `buildFields`: no second writer.
// - Measured amounts (P8.1): the draft holds the dimension and the unit its
//   owner picked; the record holds the dimension, its base unit and scale,
//   and a pin only when the pick isn't their system's own unit.
// - A workout (P8.5) is a form with `entryMode: "workout"` and a sport; its
//   routes (P8.6) are written last and never in a space, a column's Who can
//   see it (P8.3) only outside one.
//
// What `buildFields` returns is a `JSONObject`: which keys are there matters
// (a project has no input method, a counter no `presets` when none has a
// figure), so it is never a synthesized `Codable`.
//
// The JS defaults `system` to its module's viewer and `now` to the clock.
// Here `system:`/`viewer:`, `now:`, `cal:` and `locale:` are always given
// (C-31, C-142). Limits: `DraftLimits`.

import Foundation

// MARK: - The draft

/// A quick pick as it is typed.
public struct PresetRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String
    /// The real figure, in the unit the tracker is typed in; "" is blank.
    public var value: String
    public var op: PresetOp
    public var note: String?

    public init(id: String, label: String = "", value: String = "", op: PresetOp = .set, note: String? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.op = op
        self.note = note
    }
}

/// A rating's range and step names as they are edited; a name may be "".
public struct RatingDraft: Sendable, Hashable {
    public var min: Double?
    public var max: Double?
    public var labels: [String]?

    public init(min: Double? = nil, max: Double? = nil, labels: [String]? = nil) {
        self.min = min
        self.max = max
        self.labels = labels
    }
}

/// A project's step as it is edited, `ProjectSteps`' own row, so its add,
/// rename, move and link work on a draft's steps as they are. A row whose
/// link is `unchanged` (the JS row with no `trackerUri` key) leaves a stored
/// step's link as it was when a settings Save merges it.
public typealias MilestoneRow = StepDraft

/// A yes or no to do, or one to avoid. It only picks the default goal.
public enum Polarity: String, Sendable, Hashable, CaseIterable { case good, bad }

/// The per-kind settings as the editors hold them. nil is a key the JS
/// draft doesn't have.
public struct DraftConfig: Sendable, Hashable {
    public var unit: String?
    /// Decimal places, 0 to 6.
    public var scale: Int?
    /// A counter's step, a real number.
    public var step: Double?
    public var presets: [PresetRow]?
    public var rating: RatingDraft?
    /// Never stored.
    public var polarity: Polarity?
    public var categories: [String]?
    public var vocabulary: [String]?
    public var fields: [FieldDraftRow]?
    public var rollups: [RollupDraftRow]?
    public var format: GameFormat?
    /// A game's `generic` or `cricket`, a form's `generic` or `workout`.
    public var entryMode: String?
    /// What an amount measures; nil is a unit in free text. `unit` and
    /// `scale` stay as they were while it measures, hidden.
    public var dimension: String?
    /// The unit its owner types and reads, set with `dimension`.
    public var unitPick: String?
    /// A workout's sport, another client's included.
    public var sport: String?
    /// A workout's routes; nil is off.
    public var routes: RouteVisibility?
    public var roundFields: [FieldDraftRow]?
    public var scoring: ScoringRule?
    public var resultMode: GameResultMode?
    /// The game its scorecard started from (`GameEditor.start`). Never stored.
    public var templateId: String?
    public var milestones: [MilestoneRow]?
    /// "YYYY-MM-DD".
    public var targetDate: String?

    public init(unit: String? = nil, scale: Int? = nil, step: Double? = nil, presets: [PresetRow]? = nil,
                rating: RatingDraft? = nil, polarity: Polarity? = nil, categories: [String]? = nil,
                vocabulary: [String]? = nil, fields: [FieldDraftRow]? = nil, rollups: [RollupDraftRow]? = nil,
                format: GameFormat? = nil, entryMode: String? = nil, dimension: String? = nil, unitPick: String? = nil,
                sport: String? = nil, routes: RouteVisibility? = nil, roundFields: [FieldDraftRow]? = nil,
                scoring: ScoringRule? = nil, resultMode: GameResultMode? = nil, milestones: [MilestoneRow]? = nil,
                targetDate: String? = nil) {
        self.unit = unit
        self.scale = scale
        self.step = step
        self.presets = presets
        self.rating = rating
        self.polarity = polarity
        self.categories = categories
        self.vocabulary = vocabulary
        self.fields = fields
        self.rollups = rollups
        self.format = format
        self.entryMode = entryMode
        self.dimension = dimension
        self.unitPick = unitPick
        self.sport = sport
        self.routes = routes
        self.roundFields = roundFields
        self.scoring = scoring
        self.resultMode = resultMode
        self.milestones = milestones
        self.targetDate = targetDate
    }

    /// A catalogue tile's defaults (`Kinds.presetCatalog`), their columns as
    /// rows to edit.
    init(defaults o: JSONObject) {
        func strings(_ v: JSONValue?) -> [String]? { v?.arrayValue.map { $0.compactMap(\.stringValue) } }
        scale = o["scale"]?.intValue
        step = o["step"]?.doubleValue
        polarity = o["polarity"]?.stringValue.flatMap(Polarity.init(rawValue:))
        if let r = o["rating"]?.objectValue {
            rating = RatingDraft(min: r["min"]?.doubleValue, max: r["max"]?.doubleValue, labels: strings(r["labels"]))
        }
        categories = strings(o["categories"])
        vocabulary = strings(o["vocabulary"])
        func rows(_ v: JSONValue?) -> [FieldDraftRow]? {
            v?.arrayValue.map {
                GamePresets.toDraftRoundFields($0.compactMap(FieldDef.init(json:)), makeId: generateRkey)
            }
        }
        fields = rows(o["fields"])
        roundFields = rows(o["roundFields"])
        rollups = o["rollups"]?.arrayValue.map {
            DatasetSchema.rollupsToRows($0.compactMap(RollupDef.init(json:)), makeId: generateRkey)
        }
        format = o["format"].flatMap(GameFormat.init(json:))
        scoring = o["scoring"].flatMap(ScoringRule.init(json:))
        resultMode = o["resultMode"].flatMap(GameResultMode.init(json:))
        milestones = o["milestones"].map { _ in [] }
    }
}

/// `EMPTY_DRAFT` and everything a draft may gain. nil and "" stand for the
/// JS's `null`, `undefined` and "".
public struct TrackerDraft: Sendable, Hashable {
    public var substrate: Substrate?
    public var inputMethod: InputMethod?
    /// The tile it was started from.
    public var presetId: String?
    public var name = ""
    public var description = ""
    /// Its check-in question; blank reads the kind's own (D-1).
    public var prompt = ""
    /// An emoji: what the glyph is picked from, never drawn.
    public var icon = ""
    /// A label's id; "" or `grey` is none.
    public var color = ""
    /// nil leaves the account's default to the store (D-6).
    public var visibility: TrackerVisibility?
    /// "" is the default's.
    public var engagement = ""
    /// The space it goes to, fixed at create; nil is the public repo.
    public var space: String?
    public var config = DraftConfig()
    /// Another app's records to count, half filled while it is edited.
    public var connection: ConnectionConfig?
    /// Bring the past in once it is made. Never written.
    public var connectionBackfill = false
    /// Its connection is being set up in From another app's form, not picked
    /// as Books or Films. Never written.
    public var connectionByHand = false
    /// What Apple Health is to fill it in with; nil for one logged any other
    /// way. Never written: the link is made with the tracker.
    public var health: DraftHealth?
    /// In the stored shape: its figures are scaled integers.
    public var goal: Goal?
    /// nil is no `metrics` key; only a settings draft and a workout have one.
    public var metrics: [MetricDef]?

    public init() {}

    /// `EMPTY_DRAFT`.
    public static let empty = TrackerDraft()
}

extension TrackerDraft: GlyphDraft {
    public var entryModeName: String? { config.entryMode }
    public var sportName: String? { config.sport }
}

extension TrackerDraft: ConnectableDraft {
    public var connectionUnit: String? {
        get { config.unit }
        set { config.unit = newValue }
    }
}

/// What a new challenge counts (06 §3.6).
extension TrackerDraft: TemplateDraft {}

extension TrackerDraft {
    /// What `workout.js` reads of a draft: its kind, mode and sport.
    var workoutSubject: WorkoutSubject {
        var holder: JSONObject = [:]
        if let mode = config.entryMode { holder["entryMode"] = .string(mode) }
        if let sport = config.sport { holder["sport"] = .string(sport) }
        return WorkoutSubject(substrate: substrate?.rawValue, holder: holder)
    }

    /// `workout.isWorkout(draft)`.
    var isWorkout: Bool { Workout.isWorkout(workoutSubject) }
}

/// The lexicon's limits on what a draft's lists hold.
public enum DraftLimits {
    /// The most step names a rating has, and each one's graphemes and bytes.
    public static let maxRatingLabels = 16, ratingLabelMaxGraphemes = 20, ratingLabelMaxBytes = 40
    /// The most categories (or choices), and each one's graphemes and bytes.
    public static let maxCategories = 64, categoryMaxChars = 40, categoryMaxBytes = 80
}

// MARK: - The kinds to start from

/// One way to start a tracker: a tile in New tracker's words.
public struct DraftOption: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let sub: String
    public let preset: PresetTile

    public init(id: String, name: String, sub: String, preset: PresetTile) {
        self.id = id
        self.name = name
        self.sub = sub
        self.preset = preset
    }
}

/// The options of one kind of record.
public struct DraftOptionGroup: Sendable, Hashable, Identifiable {
    public let name: String
    public let options: [DraftOption]
    public var id: String { name }

    public init(name: String, options: [DraftOption]) {
        self.name = name
        self.options = options
    }
}

public enum Drafts {
    /// `NOTE_PRESET`: a list of lines has no catalogue tile, so New tracker
    /// carries its own.
    public static let notePreset = PresetTile(id: "note", label: "Note", blurb: "Quick lines", substrate: .list,
                                              inputMethod: .note, defaults: [:])

    /// `OPTION_GROUPS`.
    public static let optionGroups: [DraftOptionGroup] = {
        func option(_ id: String, _ name: String, _ sub: String) -> DraftOption? {
            let tile = id == notePreset.id ? notePreset : Kinds.presetCatalog.first { $0.id == id }
            return tile.map { DraftOption(id: id, name: name, sub: sub, preset: $0) }
        }
        let groups: [(String, [DraftOption?])] = [
            ("Number", [option("yesno", "Yes or no", "Meditated, vitamins"),
                        option("counter", "A count", "Glasses of water, pages"),
                        option("measurement", "An amount", "Km run, kg, money"),
                        option("rating", "A rating", "Mood, energy, pain")]),
            ("Time", [option("stopwatch", "Time spent", "Sleep, practice, a clock")]),
            ("List", [option("note", "Notes", "A garden log, a journal"),
                      option("choice", "Pick from a list", "One of your own words, like what you cooked")]),
            ("Dataset", [option("multifield", "A form", "Workouts, meals")]),
            ("Games", [option("game", "Scores", "A match at a time: darts, tennis, golf")]),
            ("Project", [option("project", "A project", "Steps to a finish line")]),
        ]
        return groups.map { DraftOptionGroup(name: $0, options: $1.compactMap { $0 }) }.filter { !$0.options.isEmpty }
    }()

    /// `optionForPreset(presetId)`: the option whose tile was picked.
    public static func option(forPreset id: String) -> DraftOption? {
        optionGroups.lazy.flatMap(\.options).first { $0.preset.id == id }
    }

    /// `presetFor(substrate, inputMethod)`: the tile for a kind of record and
    /// how it is logged, else the first for the kind of record.
    public static func preset(for substrate: Substrate?, _ input: InputMethod?) -> PresetTile? {
        guard let substrate else { return nil }
        let tiles = optionGroups.flatMap(\.options).map(\.preset).filter { $0.substrate == substrate }
        return tiles.first { $0.inputMethod == input } ?? tiles.first
    }

    /// `applyPreset(d, preset)`: the kind's own settings afresh, with no goal
    /// and no connection tuned for the old one; what was typed stays.
    public static func applyPreset(_ d: TrackerDraft, _ p: PresetTile) -> TrackerDraft {
        var out = d
        out.substrate = p.substrate
        out.inputMethod = p.inputMethod
        out.presetId = p.id
        out.config = DraftConfig(defaults: p.defaults)
        out.connection = nil
        out.connectionBackfill = false
        out.connectionByHand = false
        out.goal = nil
        return out
    }

    /// `pickPreset(d, preset)`: the tile already picked keeps the draft as it is.
    public static func pickPreset(_ d: TrackerDraft, _ p: PresetTile) -> TrackerDraft {
        d.presetId == p.id ? d : applyPreset(d, p)
    }

    /// `withConnection(d)`: a draft that counts another app's records: a
    /// number (an amount when it was something else), with a connection to
    /// fill in. A connected tracker measures nothing, so a measured amount
    /// goes back to free text in the unit it was read in, and its goal, kept
    /// in the base unit, moves to that unit's figures.
    public static func withConnection(_ d: TrackerDraft, viewer: UnitsViewer) -> TrackerDraft {
        var out = d
        if d.substrate != .number, let amount = preset(for: .number, .value) { out = applyPreset(d, amount) }
        out.connection = d.connection
            ?? ConnectionConfig(raw: ["metric": "count", "dateField": "createdAt"])
        guard out.config.dimension != nil || out.config.unitPick != nil else { return out }
        let dimension = MeasureDimension.named(out.config.dimension), unitPick = out.config.unitPick
        out.config.dimension = nil
        out.config.unitPick = nil
        guard let dimension else { return out }
        let pick = picked(unitPick, of: dimension) ?? dimension.unit(viewer.system)
        if JSText.trim(out.config.unit ?? "").isEmpty { out.config.unit = pick.rawValue }
        let to = Scale.clamp(out.config.scale ?? Units.decimalsFor(pick.rawValue))
        out.config.scale = to
        if let goal = out.goal, jsTruthy(goal.raw["type"]), !Units.isString(goal.raw["basis"], "count") {
            let measure = Measure(dimension: dimension)
            out.goal = GoalPace.mapGoalFigures(goal) { v in
                Units.storedToDisplay(v, measure, FigureOpts(unit: pick), viewer: viewer)
                    .flatMap { storedNumber($0, scale: to) }
            }
        }
        return out
    }

    // MARK: - Figures

    /// A computed number as the JSON holds it: a whole one as an `.int`.
    static func number(_ d: Double) -> JSONValue {
        JSONValue.safeInt(d).map(JSONValue.int) ?? .double(d)
    }

    /// `toStored(real, scale)` as the JS's number; nil where it isn't finite.
    static func storedNumber(_ real: Double, scale: Int) -> Double? {
        let n = jsRound(real * Scale.pow10[Scale.clamp(scale)])
        return n.isFinite ? n : nil
    }

    /// The unit a draft picked, when it is one of the dimension's.
    static func picked(_ unit: String?, of dimension: MeasureDimension) -> MeasureUnit? {
        MeasureUnit.named(unit).flatMap { dimension.units.contains($0) ? $0 : nil }
    }

    /// What a measuring amount reads: `pick`, the unit its owner types, is
    /// their system's own when none was `pinned`.
    struct AmountMeasure {
        let dimension: MeasureDimension
        let pinned: MeasureUnit?
        let pick: MeasureUnit
        var measure: Measure { Measure(dimension: dimension) }
    }

    /// `draftMeasure(draft, system)`: an amount's measure; nil for anything
    /// else, and while the draft counts another app's records.
    static func amountMeasure(_ d: TrackerDraft, system: UnitSystem) -> AmountMeasure? {
        guard d.substrate == .number, d.inputMethod == .value, d.connection == nil,
              let dimension = MeasureDimension.named(d.config.dimension) else { return nil }
        let pinned = picked(d.config.unitPick, of: dimension)
        return AmountMeasure(dimension: dimension, pinned: pinned, pick: pinned ?? dimension.unit(system))
    }

    // MARK: - Quick picks

    /// `emptyPreset(id)`: a blank pick.
    public static func emptyPreset(id: String = generateRkey()) -> PresetRow {
        PresetRow(id: id)
    }

    /// A measured quick pick's figure in the unit its owner types it in. One
    /// that adds is a difference, so it converts from the unit's 0 ("+1 °F" is
    /// 0.56 °C more, not 1 °F); `storedPick` is the way back.
    static func shownPick(_ stored: Double, adds: Bool, _ measured: (measure: Measure, unit: MeasureUnit)) -> Double {
        func read(_ n: Double) -> Double { measured.unit.fromBase(n / Scale.pow10[measured.measure.scale]) }
        return adds ? read(stored) - read(0) : read(stored)
    }

    private static func storedPick(_ real: Double, adds: Bool, _ measured: (measure: Measure, unit: MeasureUnit)) -> Double? {
        func write(_ n: Double) -> Double? { storedNumber(measured.unit.toBase(n), scale: measured.measure.scale) }
        guard adds else { return write(real) }
        return write(real).flatMap { n in write(0).map { n - $0 } }
    }

    /// `deserializePresets(presets, scale, measured)`: stored picks as rows,
    /// their figures real: at the tracker's scale, or for a `measured` one in
    /// the unit its owner types, at full precision (so an untouched pick
    /// saves as the integer it was).
    public static func deserializePresets(_ p: [Preset]?, scale: Int = 0,
                                          measured: (measure: Measure, unit: MeasureUnit)? = nil) -> [PresetRow] {
        (p ?? []).map { preset in
            var value = ""
            if let raw = preset.raw["value"], !raw.isNull {
                if let measured {
                    let shown = shownPick(jsNumber(raw), adds: preset.op == .add, measured)
                    value = shown.isFinite ? jsNumberString(shown) : "null"
                } else {
                    value = jsNumberString(fromStored(jsNumber(raw), scale: scale))
                }
            }
            return PresetRow(id: nonBlank(preset.id) ?? generateRkey(), label: preset.label ?? "", value: value,
                             op: preset.op == .add ? .add : .set, note: preset.note)
        }
    }

    /// `serializePresets(rows, scale, measured)`: rows as the record's
    /// `#preset[]`, one without a figure dropped; nil when none is left.
    public static func serializePresets(_ rows: [PresetRow]?, scale: Int = 0,
                                        measured: (measure: Measure, unit: MeasureUnit)? = nil) -> [JSONValue]? {
        var out: [JSONValue] = []
        for row in rows ?? [] {
            let real = jsNumber(string: row.value)
            guard !JSText.trim(row.value).isEmpty, real.isFinite else { continue }
            let stored: Double?
            if let measured {
                stored = storedPick(real, adds: row.op == .add, measured)
            } else {
                stored = storedNumber(real, scale: scale)
            }
            var o: JSONObject = ["id": .string(nonBlank(row.id) ?? generateRkey()),
                                 "value": stored.map(number) ?? .null, "op": .string(row.op.rawValue)]
            let label = JSText.trim(row.label), note = JSText.trim(row.note ?? "")
            if !label.isEmpty { o["label"] = .string(label) }
            if !note.isEmpty { o["note"] = .string(note) }
            out.append(.object(o))
        }
        return out.isEmpty ? nil : out
    }

    /// JS `s || undefined`.
    static func nonBlank(_ s: String?) -> String? {
        s.flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: - Ratings, steps and categories

    /// `graphemesOf(s)`: what a person counts as characters; a joined emoji is one.
    public static func graphemes(_ s: String) -> [Character] { Array(s) }

    /// `cleanRating(rating)`: the range as the record's `#rating`: whole
    /// ends, its names trimmed to the lexicon's limits and written only when
    /// one says something. nil for a range that isn't one.
    public static func cleanRating(_ r: RatingDraft?) -> JSONObject? {
        guard let r, let min = r.min?.rounded(.down), let max = r.max?.rounded(.down),
              min.isFinite, max.isFinite, max >= min else { return nil }
        var out: JSONObject = ["min": number(min), "max": number(max)]
        let labels = (r.labels ?? []).prefix(DraftLimits.maxRatingLabels).map {
            JSText.trim(JSText.clampText(JSText.trim($0), graphemes: DraftLimits.ratingLabelMaxGraphemes,
                                         bytes: DraftLimits.ratingLabelMaxBytes))
        }
        if labels.contains(where: { !$0.isEmpty }) { out["labels"] = .array(labels.map(JSONValue.string)) }
        return out
    }

    /// `serializeMilestones(rows)`: a project's steps as the record's
    /// `#milestone[]`: blank ones dropped, in order, at most 200 graphemes
    /// and 400 bytes each. A step by hand starts `done: false`; a linked one
    /// never says it is done, since its tracker's goal does.
    public static func serializeMilestones(_ rows: [MilestoneRow]) -> [JSONValue] {
        rows.filter { !JSText.trim($0.title).isEmpty || $0.link.uri != nil }
            .enumerated()
            .map { i, row in
                let title = JSText.trim(JSText.clampText(JSText.trim(row.title), graphemes: 200, bytes: 400))
                var o: JSONObject = ["id": .string(nonBlank(row.id) ?? generateRkey()),
                                     "title": .string(title.isEmpty ? "Milestone" : title), "order": .int(i)]
                if let uri = row.link.uri { o["trackerUri"] = .string(uri) } else { o["done"] = false }
                return .object(o)
            }
    }

    /// `clampCategory(s)`: a category's (or a choice's) name at the lexicon's limits.
    public static func clampCategory(_ s: String) -> String {
        JSText.clampText(s, graphemes: DraftLimits.categoryMaxChars, bytes: DraftLimits.categoryMaxBytes)
    }

    private static func cleanCategory(_ s: String) -> String {
        JSText.trim(clampCategory(JSText.trim(s)))
    }

    /// `addCategory(list, text)`: the list with the typed one last; nil when
    /// it can't go in: blank, already there, or the list is full.
    public static func addCategory(_ list: [String], _ text: String) -> [String]? {
        let typed = cleanCategory(text)
        guard !typed.isEmpty, list.count < DraftLimits.maxCategories,
              !list.contains(where: { JSText.utf8Equal($0, typed) }) else { return nil }
        return list + [typed]
    }

    /// `cleanCategories(list)`: ready to store: trimmed, clamped, no blanks,
    /// no repeats, at most 64.
    public static func cleanCategories(_ list: [String]?) -> [String] {
        var out: [String] = []
        for c in list ?? [] {
            let name = cleanCategory(c)
            if !name.isEmpty, !out.contains(where: { JSText.utf8Equal($0, name) }) { out.append(name) }
            if out.count >= DraftLimits.maxCategories { break }
        }
        return out
    }

    /// `cleanChoices(list)`: a word list's words, held to a category's limits.
    public static func cleanChoices(_ list: [String]?) -> [String] { cleanCategories(list) }

    // MARK: - The record

    /// `buildFields(draft, { now, system })`: the draft as the keys a create
    /// writes. `now` dates a project's start and a connection; `system` is
    /// its owner's, what a measured pick is a pin against; `cal` reads a
    /// project's finish day as its local midnight.
    public static func buildFields(_ d: TrackerDraft, now: Date, system: UnitSystem, cal: JSCalendar) -> JSONObject {
        let config = d.config
        var base: JSONObject = ["name": .string(JSText.trim(d.name))]
        if let visibility = d.visibility { base["visibility"] = .string(visibility.rawValue) }
        put(&base, "description", JSText.trim(d.description))
        put(&base, "prompt", JSText.trim(d.prompt))
        put(&base, "icon", d.icon)
        if d.color != "grey" { put(&base, "color", d.color) }
        put(&base, "engagement", d.engagement)

        if d.substrate == .project {
            base["milestones"] = .array(serializeMilestones(config.milestones ?? []))
            base["startDate"] = .string(ISOTime.string(now))
            if let day = nonBlank(config.targetDate), let date = cal.parseLocal(day: day) {
                base["targetDate"] = .string(ISOTime.string(date))
            }
            return base
        }

        base["inputMethod"] = d.substrate == .dataset
            ? .string(InputMethod.form.rawValue) : d.inputMethod.map { .string($0.rawValue) } ?? .null

        if d.substrate == .number, var connection = Connections.cleanConnection(d.connection) {
            connection.connectedAt = ISOTime.string(now)
            base["connection"] = connection.json
        }

        let inSpace = nonBlank(d.space) != nil
        switch d.substrate {
        case .number?:
            base.merge(numberFields(d, system: system)) { $1 }
        case .time?:
            base["categories"] = .array(cleanCategories(config.categories).map(JSONValue.string))
        case .list?:
            if d.inputMethod == .choice {
                let words = cleanChoices(config.vocabulary)
                if !words.isEmpty { base["vocabulary"] = .array(words.map(JSONValue.string)) }
            }
        case .dataset?:
            if config.entryMode == "workout" {
                base["entryMode"] = "workout"
                let sport = JSText.trim(config.sport ?? "")
                if isSportId(sport) { base["sport"] = .string(sport) }
            }
            // In a space every column is private already, so none says so.
            let fields = DatasetSchema.serializeFields(config.fields ?? [], system: system, withVisibility: !inSpace)
            base["fields"] = .array(fields.map(\.json))
            let rollups = DatasetSchema.serializeRollups(config.rollups ?? [], fieldKeys: numericKeys(fields), fields: fields)
            if let rollups { base["rollups"] = .array(rollups.map(\.json)) }
        case .game?:
            base["format"] = .string(config.format == .solo ? "solo" : "versus")
            if let mode = nonBlank(config.entryMode), mode != "generic" { base["entryMode"] = .string(mode) }
            let columns = DatasetSchema.serializeFields(config.roundFields ?? [], system: system)
            base["roundFields"] = .array(columns.map(\.json))
            let none: [FieldDef] = []
            let rollups = DatasetSchema.serializeRollups(config.rollups ?? [], fieldKeys: numericKeys(columns), fields: none)
            if let rollups { base["rollups"] = .array(rollups.map(\.json)) }
            if let scoring = config.scoring?.raw, jsTruthy(scoring["key"]) {
                base["scoring"] = [
                    "key": scoring["key"] ?? "",
                    "aggregation": truthy(scoring["aggregation"]) ?? "sum",
                    "direction": truthy(scoring["direction"]) ?? "high",
                ]
            }
            if let mode = config.resultMode { base["resultMode"] = .string(mode.rawValue) }
        case .project?, nil:
            break
        }

        if let goal = d.goal, jsTruthy(goal.raw["type"]) { base["goal"] = goal.json }
        let metrics = draftMetrics(d, base)
        if !metrics.isEmpty { base["metrics"] = .array(metrics.map(\.json)) }
        if base["entryMode"] == "workout", !inSpace, let routes = config.routes {
            base["routes"] = ["visibility": .string(routes.rawValue)]
        }
        return base
    }

    /// The keys that depend on how a number is logged.
    private static func numberFields(_ d: TrackerDraft, system: UnitSystem) -> JSONObject {
        let config = d.config
        var out: JSONObject = [:]
        func putPresets(_ rows: [JSONValue]?) { if let rows { out["presets"] = .array(rows) } }
        switch d.inputMethod {
        case .toggle?:
            out["scale"] = 0
        case .counter?:
            out["scale"] = 0
            put(&out, "unit", JSText.trim(config.unit ?? ""))
            let typed = config.step.map { $0.isNaN || $0 == 0 ? 1 : $0 } ?? 1
            let step = Swift.max(1, typed.rounded(.down))
            if step > 1 { out["entry"] = ["step": number(step)] }
            putPresets(serializePresets(config.presets))
        case .value?:
            if let m = amountMeasure(d, system: system) {
                out = Units.measureFields(m.dimension.rawValue, picked: m.pinned?.rawValue, system: system) ?? [:]
                putPresets(serializePresets(config.presets, scale: m.dimension.scale, measured: (m.measure, m.pick)))
            } else {
                let scale = Scale.clamp(config.scale)
                put(&out, "unit", JSText.trim(config.unit ?? ""))
                out["scale"] = .int(scale)
                putPresets(serializePresets(config.presets, scale: scale))
            }
        case .rating?:
            out["scale"] = 0
            if let rating = cleanRating(config.rating) { out["rating"] = .object(rating) }
        default:
            break
        }
        return out
    }

    /// Sets a key to a text, unless it is blank.
    private static func put(_ o: inout JSONObject, _ key: String, _ text: String) {
        if !text.isEmpty { o[key] = .string(text) }
    }

    /// JS `v || undefined`.
    private static func truthy(_ v: JSONValue?) -> JSONValue? { jsTruthy(v) ? v : nil }

    /// The columns a total can read.
    private static func numericKeys(_ fields: [FieldDef]) -> [String] {
        fields.filter { DatasetSchema.numericFieldTypes.contains($0.raw["type"]?.stringValue ?? "") }
            .compactMap(\.key)
    }

    /// `/^[a-z][a-z0-9-]{0,31}$/`: what a sport's id looks like, a known one
    /// or another client's.
    private static func isSportId(_ s: String) -> Bool {
        let bytes = Array(s.utf8)
        func letter(_ b: UInt8) -> Bool { b >= UInt8(ascii: "a") && b <= UInt8(ascii: "z") }
        guard let first = bytes.first, letter(first), bytes.count <= 32 else { return false }
        return bytes.allSatisfy { letter($0) || ($0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9")) || $0 == UInt8(ascii: "-") }
    }

    /// `draftMetrics(draft, base)`: the draft's metrics as the record takes
    /// them, one with no name given the name it offers over the keys just
    /// built.
    private static func draftMetrics(_ d: TrackerDraft, _ base: JSONObject) -> [MetricDef] {
        guard let substrate = d.substrate, TrackerMetrics.substrates.contains(substrate),
              let metrics = d.metrics, !metrics.isEmpty else { return [] }
        let holder = TrackerRef(uri: "", rkey: "", collection: substrate.collection.nsid, value: base)
        let named = metrics.map { m -> JSONValue in
            let label = m.raw["label"]
            guard Units.isNullish(label) || JSText.trim(jsString(label)).isEmpty else { return m.json }
            var out = m
            out.label = TrackerMetrics.suggestedLabel(holder, m)
            return out.json
        }
        return TrackerMetrics.cleanMetrics(named, keepUnknown: true)
    }

    /// `blockerFor(draft)`: what stops it being made, "" when nothing does: a
    /// name, then a column for a form or a game.
    public static func blocker(for d: TrackerDraft) -> String {
        if JSText.trim(d.name).isEmpty { return "Name it to continue" }
        func named(_ rows: [FieldDraftRow]) -> Bool { rows.contains { !JSText.trim($0.label).isEmpty } }
        if d.substrate == .dataset, case let rows = d.config.fields ?? [], !named(rows) {
            return rows.isEmpty ? "Add a column to continue" : "Name your column to continue"
        }
        if d.substrate == .game, case let rows = d.config.roundFields ?? [], !named(rows) {
            return rows.isEmpty ? "Add a score column to continue" : "Name your score column to continue"
        }
        return ""
    }

    /// `withDefaultGoal(draft)`: a yes or no with no goal yet gets one as its
    /// goal step opens: every day, or none a day for one to avoid.
    public static func withDefaultGoal(_ d: TrackerDraft) -> TrackerDraft {
        guard d.goal == nil, d.substrate == .number, d.inputMethod == .toggle else { return d }
        var out = d
        out.goal = d.config.polarity == .bad
            ? Goal(raw: ["type": "limit", "targetValue": 0, "direction": "decrease", "cadence": ["frequency": "daily"]])
            : Goal(raw: ["type": "streak", "cadence": ["frequency": "daily"]])
        return out
    }
}
