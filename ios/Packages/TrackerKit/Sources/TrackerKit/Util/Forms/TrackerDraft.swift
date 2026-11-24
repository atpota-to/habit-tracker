import Foundation

// utils/trackerDraft.js (05 §1.2, §2.2): New tracker's draft, the kinds it
// starts from, and `buildFields`, THE producer of a tracker record's fields
// (05 fact 1). New tracker, first run (through `presetFields`) and a
// settings Save (which diffs two `buildFields` answers) all go through it.
//
// A draft is not a record (fact 2). `TrackerDraft.config` holds what the
// editors hold: a quick pick's figure as the text typed (`"2.5"`), rows with
// ids for columns, totals and steps, a counter's step as a real number, and
// `polarity`, which is never stored. Figures become scaled whole numbers only
// inside `buildFields`. The goal is the exception: it is held as the record
// stores it, already scaled.
//
// `graphemesOf` and `clampText` are `JSText.graphemes` and `JSText.clampText`
// (00 §5): a grapheme is a cluster as `Intl.Segmenter` cuts it, which is not
// always a Swift `Character` (fact 9).
//
// Where this is narrower than the JS, on purpose (none is met by a draft an
// editor, a pasted spec or the preset catalogue makes):
// - a draft's `scale` is a whole number (fact 3: the JS's `clamp6` here does
//   not cut `'1.5'` to 1; 05 open question 1);
// - a draft holds the input methods, colours, game settings and visibility
//   this app knows: an unknown `entryMode` or `resultMode`, or an input
//   method of no substrate, cannot be held, so it is not written back;
// - where the JS would throw (a `unit`, `name` or step title that is a number,
//   a list of columns that is not a list), a value that is not text reads as
//   none;
// - a project's `targetDate` that is no `YYYY-MM-DD` day (the JS throws a
//   RangeError on the Invalid Date it makes) is left out, and so is an
//   impossible day such as `2026-04-31`, which V8 rolls into the next month
//   (`JSDate.parse`, 01 §3.6);
// - a counter's step that is no finite number writes no `entry`.

// MARK: - The draft

/// A quick pick as the editor holds it (`{ id, label, value, op, note? }`).
public struct PresetRow: Sendable, Hashable, Identifiable {
    /// `""` for a row with none yet: `serializePresets` gives it one.
    public var id: String
    /// As typed.
    public var label: String
    /// The REAL figure as typed (`"2.5"`); `""` is blank.
    public var value: String
    public var op: PresetOp
    /// nil is the key left out.
    public var note: String?

    public init(id: String, label: String = "", value: String = "", op: PresetOp = .set, note: String? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.op = op
        self.note = note
    }
}

/// A rating as the editor holds it. A bound is nil where the JS's would be
/// no number (`Number(undefined)`), which `cleanRating` treats as no rating.
public struct RatingDraft: Sendable, Hashable {
    public var min: Double?
    public var max: Double?
    /// A step's word, by place; `""` holds a place with none.
    public var labels: [String]?

    public init(min: Double? = nil, max: Double? = nil, labels: [String]? = nil) {
        self.min = min
        self.max = max
        self.labels = labels
    }
}

/// A project step as the editor holds it.
public struct MilestoneRow: Sendable, Hashable, Identifiable {
    /// `""` for a row with none yet: `serializeMilestones` gives it one.
    public var id: String
    public var title: String
    /// nil (or `""`) is a manual step; a linked step's completion is read
    /// from the tracker it names, never stored (fact 12).
    public var trackerUri: String?
    public var done: Bool?
    public var doneAt: String?
    public var order: Int?

    public init(id: String, title: String = "", trackerUri: String? = nil, done: Bool? = nil, doneAt: String? = nil, order: Int? = nil) {
        self.id = id
        self.title = title
        self.trackerUri = trackerUri
        self.done = done
        self.doneAt = doneAt
        self.order = order
    }
}

/// A yes-or-no's direction: something to do or something to break. Never
/// stored; it picks the goal a yes-or-no starts on (`withDefaultGoal`).
public enum Polarity: String, Sendable, CaseIterable {
    case good, bad
}

/// The editors' settings of a draft (05 §2.2.1). Every member is optional,
/// and nil is the JS key left out.
public struct DraftConfig: Sendable, Hashable {
    public var unit: String?
    /// Decimal places, a whole number (fact 3); `buildFields` holds it to 0...6.
    public var scale: Int?
    /// A counter's step, as a real number.
    public var step: Double?
    public var presets: [PresetRow]?
    public var rating: RatingDraft?
    /// A yes-or-no's direction; never stored.
    public var polarity: Polarity?
    public var categories: [String]?
    public var vocabulary: [String]?
    /// A dataset's columns.
    public var fields: [FieldDraftRow]?
    /// A dataset's or a game's totals. A stored unit and scale ride along.
    public var rollups: [RollupDraftRow]?
    public var format: GameFormat?
    public var entryMode: GameEntryMode?
    /// A game's round columns.
    public var roundFields: [FieldDraftRow]?
    public var scoring: ScoringRule?
    public var resultMode: GameResultMode?
    public var milestones: [MilestoneRow]?
    /// A project's finish-by day, `YYYY-MM-DD`.
    public var targetDate: String?
    /// The stored guardrails a settings draft may carry. `buildFields` does
    /// not read it: a counter's `entry` is made from `step`.
    public var entry: EntryConfig?

    public init(unit: String? = nil, scale: Int? = nil, step: Double? = nil, presets: [PresetRow]? = nil, rating: RatingDraft? = nil,
                polarity: Polarity? = nil, categories: [String]? = nil, vocabulary: [String]? = nil, fields: [FieldDraftRow]? = nil,
                rollups: [RollupDraftRow]? = nil, format: GameFormat? = nil, entryMode: GameEntryMode? = nil,
                roundFields: [FieldDraftRow]? = nil, scoring: ScoringRule? = nil, resultMode: GameResultMode? = nil,
                milestones: [MilestoneRow]? = nil, targetDate: String? = nil, entry: EntryConfig? = nil) {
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
        self.roundFields = roundFields
        self.scoring = scoring
        self.resultMode = resultMode
        self.milestones = milestones
        self.targetDate = targetDate
        self.entry = entry
    }
}

/// New tracker's (and a tracker's settings') draft: `EMPTY_DRAFT`'s keys.
///
/// A plain value. The screen holds it in the app's `TrackerDraftViewModel`
/// (00 C-30).
public struct TrackerDraft: Sendable, Hashable {
    public var substrate: Substrate?
    public var inputMethod: InputMethod?
    /// The catalogue preset the kind was picked from (`PresetTile.id`).
    public var presetId: String?
    public var name: String
    public var description: String
    /// The question a check-in asks (D-1); blank leaves it off the record.
    public var prompt: String
    /// An emoji, which only picks the glyph.
    public var icon: String
    /// A label id, or `""` for none.
    public var color: String
    /// nil is left off the record, so `createTracker` stamps the account's
    /// default (D-6).
    public var visibility: TrackerVisibility?
    /// `""` is none: the account's default for new trackers.
    public var engagement: String
    /// The space it is made in, fixed at create; nil is the public repo.
    public var space: String?
    public var config: DraftConfig
    /// Where it counts from, as the connection editor holds it.
    public var connection: ConnectionDraft?
    /// Import the past once made: what the person asked for, never written.
    public var connectionBackfill: Bool
    /// The goal as the record stores it (scaled), unknown keys kept.
    public var goal: Goal?

    public init(substrate: Substrate? = nil, inputMethod: InputMethod? = nil, presetId: String? = nil, name: String = "",
                description: String = "", prompt: String = "", icon: String = "", color: String = "",
                visibility: TrackerVisibility? = nil, engagement: String = "", space: String? = nil,
                config: DraftConfig = DraftConfig(), connection: ConnectionDraft? = nil, connectionBackfill: Bool = false,
                goal: Goal? = nil) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.presetId = presetId
        self.name = name
        self.description = description
        self.prompt = prompt
        self.icon = icon
        self.color = color
        self.visibility = visibility
        self.engagement = engagement
        self.space = space
        self.config = config
        self.connection = connection
        self.connectionBackfill = connectionBackfill
        self.goal = goal
    }

    /// `EMPTY_DRAFT`.
    public static let empty = TrackerDraft()
}

/// A kind New tracker offers (`OPTION_GROUPS`' options): its words and the
/// catalogue preset a pick applies.
public struct DraftOption: Sendable, Hashable, Identifiable {
    /// The preset's id in the catalogue.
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

/// The kinds of one substrate (`OPTION_GROUPS`).
public struct DraftOptionGroup: Sendable, Hashable {
    public let name: String
    public let options: [DraftOption]

    public init(name: String, options: [DraftOption]) {
        self.name = name
        self.options = options
    }
}

/// The lexicon's limits on a tracker's lists (fact 11): a record past them
/// is refused by the PDS, and a refused write is dropped for good.
public enum DraftLimits {
    /// `MAX_RATING_LABELS`.
    public static let maxRatingLabels = 16
    /// `RATING_LABEL_MAX_GRAPHEMES`.
    public static let ratingLabelMaxGraphemes = 20
    /// `RATING_LABEL_MAX_BYTES`.
    public static let ratingLabelMaxBytes = 40
    /// `MAX_CATEGORIES`: a time tracker's categories, and a choice list's words.
    public static let maxCategories = 64
    /// `CATEGORY_MAX_CHARS`: graphemes, never cut inside one.
    public static let categoryMaxChars = 40
    /// `CATEGORY_MAX_BYTES`: UTF-8 bytes (the lexicon item's `maxLength`).
    public static let categoryMaxBytes = 80
    /// A step title's two limits (`serializeMilestones`).
    static let milestoneTitleMaxGraphemes = 200
    static let milestoneTitleMaxBytes = 400
}

// MARK: - trackerDraft.js

/// utils/trackerDraft.js. A function that makes a record key for a row with
/// none (the JS's `generateRkey()`) takes `newId`; one that reads a local day
/// takes `cal`, and one that writes a figure in words `locale` (00 §3.8).
public enum Drafts {
    private static let separator = " \u{B7} "

    // MARK: Quick picks

    /// emptyPreset: a blank quick-pick row.
    public static func emptyPreset(id: String) -> PresetRow {
        PresetRow(id: id, label: "", value: "", op: .set)
    }

    /// deserializePresets: stored presets (scaled whole numbers) as editor
    /// rows of real figures in text (`25` at scale 1 is `"2.5"`). A row with
    /// no id gets one from `newId`.
    public static func deserializePresets(_ presets: [Preset]?, scale: Int = 0, newId: () -> String) -> [PresetRow] {
        (presets ?? []).map { p in
            let raw = p.raw
            // p.value == null ? '' : String(fromStored(p.value, scale))
            let value = raw["value"].flatMap { $0.isNull ? nil : $0 }
                .map { jsNumberString(fromStored(jsNumber($0), scale: scale)) } ?? ""
            return PresetRow(id: nonEmpty(raw["id"]?.stringValue) ?? newId(), label: raw["label"]?.stringValue ?? "",
                             value: value, op: raw["op"] == .string("add") ? .add : .set, note: raw["note"]?.stringValue)
        }
    }

    /// serializePresets: editor rows as the record's `presets`, each figure
    /// scaled; a row whose figure is blank or no number is dropped. nil when
    /// none is left: write no `presets` key.
    ///
    /// A figure is read as `Number` reads text (`" 3 "` is 3, `"0x10"` 16).
    public static func serializePresets(_ rows: [PresetRow]?, scale: Int = 0, newId: () -> String) -> [JSONValue]? {
        var out: [JSONValue] = []
        for r in rows ?? [] {
            guard !JSText.trim(r.value).isEmpty else { continue }
            let figure = jsNumber(.string(r.value))
            guard figure.isFinite else { continue }
            // toStored(Number(r.value), scale)
            var p: JSONObject = ["id": .string(r.id.isEmpty ? newId() : r.id),
                                 "value": jsRound(figure * Scale.pow10[Scale.clamp(scale)]).json,
                                 "op": r.op == .add ? "add" : "set"]
            let label = JSText.trim(r.label)
            if !label.isEmpty { p["label"] = .string(label) }
            if let note = r.note.map(JSText.trim), !note.isEmpty { p["note"] = .string(note) }
            out.append(.object(p))
        }
        return out.isEmpty ? nil : out
    }

    // MARK: Ratings, steps, categories

    /// cleanRating: a rating as a record stores it: whole bounds, the top at
    /// least the bottom, and its words only when one is set (at most 16, each
    /// at most 20 graphemes and 40 bytes; a blank keeps its place). nil when
    /// the range cannot be used.
    public static func cleanRating(_ rating: RatingDraft?) -> JSONObject? {
        guard let rating else { return nil }
        // Math.floor(Number(rating.min)): a bound that is no number is NaN.
        let low = (rating.min ?? .nan).rounded(.down)
        let high = (rating.max ?? .nan).rounded(.down)
        guard low.isFinite, high.isFinite, high >= low else { return nil }
        let labels = (rating.labels ?? []).prefix(DraftLimits.maxRatingLabels).map { word in
            JSText.trim(JSText.clampText(JSText.trim(word), graphemes: DraftLimits.ratingLabelMaxGraphemes,
                                         bytes: DraftLimits.ratingLabelMaxBytes))
        }
        var out: JSONObject = ["min": low.json, "max": high.json]
        if labels.contains(where: { !$0.isEmpty }) { out["labels"] = .array(labels.map(JSONValue.string)) }
        return out
    }

    /// serializeMilestones: the draft's steps as the record's `milestones`,
    /// in order. A row with no title and no link is dropped, and a title is
    /// held to 200 graphemes and 400 bytes (`Milestone` when blank). A
    /// manual step stores `done: false`; a linked step never carries `done`
    /// (fact 12). A row with no id gets one from `newId`.
    public static func serializeMilestones(_ rows: [MilestoneRow], newId: () -> String) -> [JSONValue] {
        let kept = rows.filter { !JSText.trim($0.title).isEmpty || nonEmpty($0.trackerUri) != nil }
        return kept.enumerated().map { index, m in
            let title = JSText.trim(JSText.clampText(JSText.trim(m.title), graphemes: DraftLimits.milestoneTitleMaxGraphemes,
                                                     bytes: DraftLimits.milestoneTitleMaxBytes))
            var step: JSONObject = ["id": .string(m.id.isEmpty ? newId() : m.id),
                                    "title": .string(title.isEmpty ? "Milestone" : title), "order": .int(index)]
            if let uri = nonEmpty(m.trackerUri) {
                step["trackerUri"] = .string(uri)
            } else {
                step["done"] = false
            }
            return .object(step)
        }
    }

    /// clampCategory: a category or a choice held to 40 graphemes and 80
    /// UTF-8 bytes, cut between graphemes.
    public static func clampCategory(_ s: String) -> String {
        JSText.clampText(s, graphemes: DraftLimits.categoryMaxChars, bytes: DraftLimits.categoryMaxBytes)
    }

    /// addCategory: the list with a typed category added, or nil when it
    /// cannot go in: blank, already there (compared exactly) or the list is
    /// full.
    public static func addCategory(_ list: [String]?, _ text: String) -> [String]? {
        let items = list ?? []
        let t = JSText.trim(clampCategory(JSText.trim(text)))
        if t.isEmpty || items.contains(where: { JSText.utf8Equal($0, t) }) || items.count >= DraftLimits.maxCategories { return nil }
        return items + [t]
    }

    /// cleanCategories: a list ready to store: each trimmed and clamped, no
    /// blanks, no repeats, at most 64.
    public static func cleanCategories(_ list: [String]?) -> [String] {
        var out: [String] = []
        for c in list ?? [] {
            let t = JSText.trim(clampCategory(JSText.trim(c)))
            if !t.isEmpty, !out.contains(where: { JSText.utf8Equal($0, t) }) { out.append(t) }
            if out.count >= DraftLimits.maxCategories { break }
        }
        return out
    }

    /// cleanChoices: a choice list's words take the category rules; the JS
    /// exports the same function under both names.
    public static func cleanChoices(_ list: [String]?) -> [String] {
        cleanCategories(list)
    }

    // MARK: The fields

    /// buildFields: the draft as the fields of `createTracker(substrate,
    /// fields, space:)`: the shared fields, the input method, the kind's
    /// settings and the goal, every figure a scaled whole number and every
    /// list held to the lexicon's limits.
    ///
    /// Which keys are there matters (fact 1): no `visibility` lets
    /// `createTracker` stamp the account's default, and `inputMethod` is
    /// written as `null` for a draft with none. A project gets no goal, no
    /// connection and no input method. `now` dates a project's start and a
    /// connection's `connectedAt`; `cal` reads `targetDate` as a local
    /// midnight; `newId` names a quick pick or a step that has no id.
    public static func buildFields(_ d: TrackerDraft, now: Date, cal: JSCalendar, newId: () -> String) -> JSONObject {
        let c = d.config
        let scale = Scale.clamp(c.scale)
        var base: JSONObject = ["name": .string(JSText.trim(d.name))]
        if let visibility = d.visibility { base["visibility"] = .string(visibility.rawValue) }
        let description = JSText.trim(d.description)
        if !description.isEmpty { base["description"] = .string(description) }
        // The store holds it to the lexicon's 120 (trackerStore.cleanPrompt).
        let prompt = JSText.trim(d.prompt)
        if !prompt.isEmpty { base["prompt"] = .string(prompt) }
        if !d.icon.isEmpty { base["icon"] = .string(d.icon) }
        // As written: `grey` is no colour, anything else is kept for labelOf to read.
        if !d.color.isEmpty, !JSText.utf8Equal(d.color, "grey") { base["color"] = .string(d.color) }
        if !d.engagement.isEmpty { base["engagement"] = .string(d.engagement) }

        if d.substrate == .project {
            base["milestones"] = .array(serializeMilestones(c.milestones ?? [], newId: newId))
            base["startDate"] = .string(ISOTime.string(now))
            // new Date(`${targetDate}T00:00:00`): the day's local midnight.
            if let day = nonEmpty(c.targetDate), let midnight = JSDate.parse(day + "T00:00:00", cal: cal) {
                base["targetDate"] = .string(ISOTime.string(midnight))
            }
            return base
        }

        // Written even when there is none, as JSON null.
        base["inputMethod"] = d.substrate == .dataset ? "form" : d.inputMethod.map { JSONValue.string($0.rawValue) } ?? .null

        if d.substrate.isConnectable, let connection = d.connection, let clean = Connections.cleanConnection(connection.config) {
            var stored = clean.raw
            stored["connectedAt"] = .string(ISOTime.string(now))
            base["connection"] = .object(stored)
        }

        switch d.substrate {
        case .number?:
            switch d.inputMethod {
            case .toggle?:
                base["scale"] = 0
            case .counter?:
                base["scale"] = 0
                if let unit = trimmed(c.unit) { base["unit"] = .string(unit) }
                // Math.max(1, Math.floor(Number(config.step) || 1))
                let step = max(1, jsNumberOrOne(c.step ?? .nan).rounded(.down))
                if step > 1, step.isFinite { base["entry"] = ["step": step.json] }
                if let presets = serializePresets(c.presets, scale: 0, newId: newId) { base["presets"] = .array(presets) }
            case .value?:
                if let unit = trimmed(c.unit) { base["unit"] = .string(unit) }
                base["scale"] = .int(scale)
                if let presets = serializePresets(c.presets, scale: scale, newId: newId) { base["presets"] = .array(presets) }
            case .rating?:
                base["scale"] = 0
                if let rating = cleanRating(c.rating) { base["rating"] = .object(rating) }
            default:
                // The retired `timer`, or none: nothing more.
                break
            }
        case .time?:
            base["categories"] = .array(cleanCategories(c.categories).map(JSONValue.string))
        case .list?:
            if d.inputMethod == .choice {
                let vocabulary = cleanChoices(c.vocabulary)
                if !vocabulary.isEmpty { base["vocabulary"] = .array(vocabulary.map(JSONValue.string)) }
            }
        case .dataset?:
            let fields = DatasetSchema.serializeFields(c.fields ?? [])
            base["fields"] = .array(fields.map(\.json))
            if let rollups = DatasetSchema.serializeRollups(c.rollups ?? [], fieldKeys: numericKeys(fields)) {
                base["rollups"] = .array(rollups.map(\.json))
            }
        case .game?:
            base["format"] = c.format == .solo ? "solo" : "versus"
            if let mode = c.entryMode, mode != .generic { base["entryMode"] = .string(mode.rawValue) }
            let roundFields = DatasetSchema.serializeFields(c.roundFields ?? [])
            base["roundFields"] = .array(roundFields.map(\.json))
            if let rollups = DatasetSchema.serializeRollups(c.rollups ?? [], fieldKeys: numericKeys(roundFields)) {
                base["rollups"] = .array(rollups.map(\.json))
            }
            if let scoring = c.scoring?.raw, let key = truthy(scoring["key"]) {
                base["scoring"] = ["key": key, "aggregation": truthy(scoring["aggregation"]) ?? "sum",
                                   "direction": truthy(scoring["direction"]) ?? "high"]
            }
            if let mode = c.resultMode { base["resultMode"] = .string(mode.rawValue) }
        case .project?, nil:
            break
        }

        if let goal = d.goal, jsTruthy(goal.raw["type"]) { base["goal"] = .object(goal.raw) }
        return base
    }

    /// blockerFor: what stops Create, in words for the button, or `""`: a
    /// name, and for a dataset or a game at least one named column.
    public static func blocker(for d: TrackerDraft) -> String {
        if JSText.trim(d.name).isEmpty { return "Name it to continue" }
        let c = d.config
        if d.substrate == .dataset, DatasetSchema.serializeFields(c.fields ?? []).isEmpty {
            return (c.fields ?? []).isEmpty ? "Add a column to continue" : "Name your column to continue"
        }
        if d.substrate == .game, DatasetSchema.serializeFields(c.roundFields ?? []).isEmpty {
            return (c.roundFields ?? []).isEmpty ? "Add a score column to continue" : "Name your score column to continue"
        }
        return ""
    }

    /// withDefaultGoal: a yes-or-no with no goal yet gets a habit goal when
    /// the goal step opens: a daily streak, or a daily limit of 0 for
    /// something to break. Any other draft comes back as it is.
    public static func withDefaultGoal(_ d: TrackerDraft) -> TrackerDraft {
        if d.goal != nil || d.substrate != .number || d.inputMethod != .toggle { return d }
        var out = d
        out.goal = (d.config.polarity ?? .good) == .bad
            ? Goal(raw: ["type": "limit", "targetValue": 0, "direction": "decrease", "cadence": ["frequency": "daily"]])
            : Goal(raw: ["type": "streak", "cadence": ["frequency": "daily"]])
        return out
    }

    // MARK: The kinds to start from

    /// NOTE_PRESET: `list · note` has no catalogue tile, so New tracker
    /// carries its own. (The JS's also names a `PenLine` icon, which nothing
    /// reads and `PresetTile` has no place for.)
    public static let notePreset = PresetTile(id: "note", label: "Note", blurb: "Quick lines", substrate: .list, inputMethod: .note, defaults: [:])

    /// OPTION_GROUPS: the kinds New tracker offers, by substrate, each with
    /// the catalogue preset a pick applies.
    public static let optionGroups: [DraftOptionGroup] = {
        // PRESET_FOR: the catalogue's preset for each option, and NOTE_PRESET.
        let presetFor: (String) -> PresetTile? = { id in
            id == "note" ? notePreset : Kinds.presetCatalog.first { $0.id == id }
        }
        let groups: [(String, [(id: String, name: String, sub: String)])] = [
            ("Number", [
                ("yesno", "Yes or no", "Meditated, vitamins"),
                ("counter", "A count", "Glasses of water, pages"),
                ("measurement", "An amount", "Km run, kg, money"),
                ("rating", "A rating", "Mood, energy, pain"),
            ]),
            ("Time", [("stopwatch", "Time spent", "Sleep, practice, a clock")]),
            ("List", [
                ("note", "Notes", "A garden log, a journal"),
                ("choice", "Pick from a list", "One of your own words, like what you cooked"),
            ]),
            ("Dataset", [("multifield", "A form", "Workouts, meals")]),
            ("Games", [("game", "Scores", "A match at a time: darts, tennis, golf")]),
            ("Project", [("project", "A project", "Steps to a finish line")]),
        ]
        return groups.compactMap { name, options in
            let kept = options.compactMap { o in presetFor(o.id).map { DraftOption(id: o.id, name: o.name, sub: o.sub, preset: $0) } }
            return kept.isEmpty ? nil : DraftOptionGroup(name: name, options: kept)
        }
    }()

    /// optionForPreset: the option whose preset this is, or nil.
    public static func option(forPreset presetId: String?) -> DraftOption? {
        guard let presetId else { return nil }
        for group in optionGroups {
            for option in group.options where JSText.utf8Equal(option.preset.id, presetId) { return option }
        }
        return nil
    }

    /// presetFor: the preset for a substrate and an input method, else the
    /// substrate's first, else nil. (`textlog` is not offered, so a
    /// composer list finds `note`.)
    public static func preset(for substrate: Substrate?, _ inputMethod: InputMethod?) -> PresetTile? {
        let options = optionGroups.flatMap(\.options)
        if let o = options.first(where: { $0.preset.substrate == substrate && $0.preset.inputMethod == inputMethod }) { return o.preset }
        return options.first { $0.preset.substrate == substrate }?.preset
    }

    /// applyPreset: a kind applied. The settings are seeded from its
    /// defaults, a goal or a connection tuned for the old kind is dropped,
    /// and what was typed (name, colour, question) is kept.
    ///
    /// A game's default columns are in their stored shape, so they come as
    /// rows with no id yet (`""`), as the JS's have none until
    /// `TrackerForm` seeds them.
    public static func applyPreset(_ d: TrackerDraft, _ p: PresetTile) -> TrackerDraft {
        var out = d
        out.substrate = p.substrate
        out.inputMethod = p.inputMethod
        out.presetId = p.id
        out.config = DraftConfig(json: p.defaults)
        out.connection = nil
        out.connectionBackfill = false
        out.goal = nil
        return out
    }

    /// pickPreset: the kind already picked keeps the draft as it is (`==`
    /// it); another is applied.
    public static func pickPreset(_ d: TrackerDraft, _ p: PresetTile) -> TrackerDraft {
        if let id = d.presetId, JSText.utf8Equal(id, p.id) { return d }
        return applyPreset(d, p)
    }

    /// withConnection: start counting a collection. The draft becomes a
    /// number amount (a number draft keeps its input and settings), with
    /// its own connection or one to fill in (`count`, by `createdAt`).
    public static func withConnection(_ d: TrackerDraft) -> TrackerDraft {
        var base = d
        if d.substrate != .number, let amount = preset(for: .number, .value) { base = applyPreset(d, amount) }
        base.connection = d.connection ?? ConnectionDraft(metric: "count", dateField: "createdAt")
        return base
    }

    // MARK: A pasted spec

    /// draftFromSpec: a parsed spec (`Spec.parse`) as a draft to edit:
    /// figures back to real text, columns back to editor rows. nil without
    /// a substrate.
    ///
    /// An input method the substrate does not offer takes its first. Only
    /// a counter's `step` comes from the spec's `entry` (its bounds do not,
    /// data-map §7.1); the spec's `config.color` is not read, and a game's
    /// totals are its scorecard defaults'.
    public static func draftFromSpec(_ res: SpecParse?, newId: () -> String) -> TrackerDraft? {
        guard let v = res?.value, let substrate = v.substrate else { return nil }
        let methods = Kinds.inputMethods[substrate] ?? []
        let typed = v.inputMethod.flatMap(InputMethod.init(rawValue:))
        let inputMethod = typed.flatMap { methods.contains($0) ? $0 : nil } ?? methods.first
        let c = v.config
        let raw = c.raw
        let scale = Scale.clamp(c.scale)

        var config = DraftConfig()
        if let unit = nonEmpty(c.unit) { config.unit = unit }
        if scale != 0 { config.scale = scale }
        if let rating = raw["rating"]?.objectValue {
            // { ...c.rating, labels: c.rating.labels || [] }
            config.rating = RatingDraft(json: rating)
            if config.rating?.labels == nil { config.rating?.labels = [] }
        }
        if let categories = raw["categories"]?.arrayValue { config.categories = texts(categories) }
        if let vocabulary = raw["vocabulary"]?.arrayValue { config.vocabulary = texts(vocabulary) }
        if let presets = raw["presets"]?.arrayValue {
            config.presets = deserializePresets(presets.map { Preset(json: $0) ?? Preset() }, scale: scale, newId: newId)
        }
        if let step = raw["entry"]?.objectValue?["step"], !step.isNull {
            // Math.max(1, Math.round(fromStored(c.entry.step, scale)))
            let real = jsMathMax(1, jsRound(fromStored(jsNumber(step), scale: scale)))
            if !real.isNaN { config.step = real }
        }
        let columns = (raw["fields"]?.arrayValue ?? []).map { FieldDef(json: $0) ?? FieldDef() }
        if substrate == .dataset {
            config.fields = GamePresets.toDraftRoundFields(columns, makeId: newId)
            config.rollups = (raw["rollups"]?.arrayValue ?? []).map { totalRow($0, newId: newId) }
        }
        if substrate == .game {
            // Object.assign(config, presetFor('game', 'scorecard').defaults)
            let defaults = DraftConfig(json: preset(for: .game, .scorecard)?.defaults ?? [:])
            config.format = defaults.format
            config.scoring = defaults.scoring
            config.resultMode = defaults.resultMode
            config.rollups = defaults.rollups
            config.roundFields = columns.isEmpty
                ? (defaults.roundFields ?? []).map { row in var row = row; if row.id.isEmpty { row.id = newId() }; return row }
                : GamePresets.toDraftRoundFields(columns, makeId: newId)
        }
        if substrate == .project { config.milestones = [] }

        return TrackerDraft(
            substrate: substrate, inputMethod: inputMethod, presetId: preset(for: substrate, inputMethod)?.id,
            name: v.name, description: v.description, color: v.color?.rawValue ?? "",
            // No visibility line leaves it unset, as a typed draft does (D-6).
            visibility: v.visibility, engagement: v.engagement?.rawValue ?? "", config: config,
            connection: ConnectionDraft(c.connection), goal: v.goal)
    }

    /// specReadBack: a pasted spec read back as `[key, value]` pairs for the
    /// person to check. `cal` and `locale` are the goal line's and the
    /// quick picks' (`GoalText.goalLine`, `JSFormat.formatNum`).
    public static func specReadBack(_ d: TrackerDraft, cal: JSCalendar, locale: Locale) -> [(key: String, value: String)] {
        let c = d.config
        let scale = Scale.clamp(c.scale)
        let unit = JSText.trim(c.unit ?? "")
        let method = d.inputMethod.flatMap { Kinds.inputMethodMeta[$0]?.label }
        var out: [(key: String, value: String)] = [
            ("name", d.name.isEmpty ? "Unnamed" : d.name),
            // `${d.substrate}`: a draft with none reads "null".
            ("kind", (d.substrate?.rawValue ?? "null") + (method.map { separator + JSText.lowercased($0) } ?? "")),
        ]
        if !unit.isEmpty || scale != 0 {
            out.append(("unit", (unit.isEmpty ? "none" : unit) + (scale != 0 ? separator + "step " + jsNumberString(1 / Scale.pow10[scale]) : "")))
        }
        if let presets = serializePresets(c.presets, scale: scale, newId: { "" }) {
            let figures = presets.map { JSFormat.formatNum(fromStored(jsNumber($0.objectValue?["value"]), scale: scale), locale: locale) }
            out.append(("quick picks", figures.joined(separator: separator)))
        }
        if let categories = c.categories, !categories.isEmpty { out.append(("categories", categories.joined(separator: separator))) }
        if let vocabulary = c.vocabulary, !vocabulary.isEmpty { out.append(("choices", vocabulary.joined(separator: separator))) }
        let columns = DatasetSchema.serializeFields(c.fields ?? [])
        if !columns.isEmpty { out.append(("columns", columns.map { $0.label ?? "" }.joined(separator: separator))) }
        if let goal = d.goal { out.append(("goal", GoalText(cal: cal, locale: locale).goalLine(goal, scale: scale, substrate: d.substrate))) }
        if let connection = d.connection, let collection = nonEmpty(connection.collection) {
            out.append(("connection", collection + separator + (nonEmpty(connection.metric) ?? "count")))
        }
        out.append(("colour", TrackerLabels.labelOf(d.color).map { TrackerLabels.labelName($0) } ?? "None"))
        let who = switch d.visibility {
        case .public?: "Public"
        case .unlisted?: "Off your profile"
        case nil: "Your default"
        }
        out.append(("who sees it", who))
        return out
    }

    // MARK: Onboarding presets

    /// draftFromPreset: an onboarding preset (REAL figures; its dataset and
    /// game columns in their stored shape) as a New tracker draft, so it is
    /// written by `buildFields` like a tracker made by hand. A list's or a
    /// game's reach counts entries; a dataset goal's target is scaled by the
    /// bound column's `scale`; a game's result is derived unless it says.
    /// nil without a preset. `now` dates a goal's deadline; `newId` names
    /// each quick pick, column, total and step.
    public static func draftFromPreset(_ p: OnboardingPreset?, now: Date, newId: () -> String) -> TrackerDraft? {
        guard let p else { return nil }
        let raw = p.raw
        let substrate = p.substrate
        // Math.trunc(Number(p.scale) || 0), held to 0...6; a rating has none.
        let scale = substrate == .number && raw["inputMethod"] != .string("rating") ? wholeScale(raw["scale"]) : 0
        var config = DraftConfig()
        var inputMethod = p.inputMethod

        switch substrate {
        case .number:
            if let unit = truthyText(raw["unit"]) { config.unit = unit }
            if scale != 0 { config.scale = scale }
            if raw["inputMethod"] == .string("rating"), jsTruthy(raw["rating"]) {
                // { min: r.min ?? 1, max: r.max ?? 5, labels: r.labels || [] }
                let r = raw["rating"]?.objectValue ?? [:]
                config.rating = RatingDraft(min: figure(present(r["min"]) ?? 1), max: figure(present(r["max"]) ?? 5),
                                            labels: r["labels"]?.arrayValue.map(words) ?? [])
            }
            if let presets = raw["presets"]?.arrayValue, !presets.isEmpty {
                config.presets = deserializePresets(presets.map { Preset(json: $0) ?? Preset() }, scale: scale, newId: newId)
            }
        case .time:
            inputMethod = .clock
            config.categories = texts(raw["categories"]?.arrayValue ?? [])
        case .list:
            inputMethod = p.inputMethod ?? .composer
            if let vocabulary = raw["vocabulary"]?.arrayValue, !vocabulary.isEmpty { config.vocabulary = texts(vocabulary) }
        case .dataset:
            inputMethod = .form
            config.fields = GamePresets.toDraftRoundFields(columns(raw["fields"]), makeId: newId)
            config.rollups = (raw["rollups"]?.arrayValue ?? []).map { totalRow($0, newId: newId) }
        case .game:
            inputMethod = .scorecard
            config.format = raw["format"] == .string("solo") ? .solo : .versus
            if let mode = truthyText(raw["entryMode"]) { config.entryMode = GameEntryMode(rawValue: mode) }
            config.roundFields = GamePresets.toDraftRoundFields(columns(raw["roundFields"]), makeId: newId)
            config.rollups = (raw["rollups"]?.arrayValue ?? []).map { totalRow($0, newId: newId) }
            if let scoring = raw["scoring"]?.objectValue, jsTruthy(scoring["key"]) { config.scoring = ScoringRule(raw: scoring) }
            // p.resultMode || 'derived'
            if let mode = truthyText(raw["resultMode"]) {
                config.resultMode = GameResultMode(rawValue: mode)
            } else {
                config.resultMode = .derived
            }
        case .project:
            inputMethod = nil
            config.milestones = (raw["milestones"]?.arrayValue ?? []).map { MilestoneRow(id: newId(), title: $0.stringValue ?? "") }
        }

        let goalScale = substrate == .number ? scale : substrate == .dataset ? wholeScale(raw["goal"]?.objectValue?["scale"]) : 0
        var goal = substrate == .project ? nil : OnboardingPresets.presetGoal(raw["goal"], scale: goalScale, now: now)
        if goal?["type"] == .string("reach"), substrate == .list || substrate == .game { goal?["basis"] = "count" }

        return TrackerDraft(
            substrate: substrate, inputMethod: inputMethod, presetId: preset(for: substrate, inputMethod)?.id,
            name: truthyText(raw["name"]) ?? "", description: substrate == .list ? truthyText(raw["description"]) ?? "" : "",
            icon: truthyText(raw["icon"]) ?? "", color: truthyText(raw["color"]) ?? "", config: config,
            connection: substrate == .number && jsTruthy(raw["connection"]) ? ConnectionDraft(raw["connection"].flatMap(ConnectionConfig.init(json:))) : nil,
            goal: goal.map(Goal.init(raw:)))
    }

    /// presetFields: an onboarding preset's `createTracker` fields through
    /// the one producer, `buildFields(draftFromPreset(p))`. What the legacy
    /// `buildPresetFields` wrote, with a yes-or-no's `scale: 0` and a manual
    /// step's `done: false` written out and the list limits applied. No
    /// visibility: `createTracker` stamps the account's default.
    public static func presetFields(_ p: OnboardingPreset?, now: Date, cal: JSCalendar, newId: () -> String) -> JSONObject? {
        draftFromPreset(p, now: now, newId: newId).map { buildFields($0, now: now, cal: cal, newId: newId) }
    }

    // MARK: Read-backs

    /// PERIOD_DAYS.
    static let periodDays: [String: Double] = [
        "day": 1, "daily": 1, "week": 7, "weekly": 7, "month": 30, "monthly": 30, "year": 365, "yearly": 365,
    ]
    /// PERIOD_WORD.
    static let periodWord: [String: String] = [
        "day": "a day", "daily": "a day", "week": "a week", "weekly": "a week",
        "month": "a month", "monthly": "a month", "year": "a year", "yearly": "a year",
    ]

    /// draftGoalPeriod: the period a draft's goal counts over, or nil for
    /// none. A sum or a latest reach with no `period` is an all-time total:
    /// it has no pace, and nothing may call it "a week".
    public static func draftGoalPeriod(_ goal: Goal?) -> String? {
        guard let goal else { return nil }
        let raw = goal.raw
        if let period = jsTruthyText(raw["period"]) { return period }
        let type = raw["type"]?.stringValue
        if type == "streak" || type == "limit" { return jsTruthyText(raw["cadence"]?.objectValue?["frequency"]) ?? "daily" }
        if type == "reach", raw["aggregation"] == .string("mean") { return "week" }
        return nil
    }

    /// previewPace: the figure a day a reach or a limit asks for, with its
    /// words (`2.9 km a day`, `30m a day`), or nil where there is none: no
    /// goal, a streak, a range, an all-time total, no real target. A mean is
    /// already a day's; a sum is spread over its period (a week when the
    /// period is one this does not know).
    public static func previewPace(_ goal: Goal?, scale: Int = 0, unit: String = "", substrate: Substrate? = nil,
                                   locale: Locale) -> (pace: Double, label: String)? {
        guard let goal else { return nil }
        let raw = goal.raw
        let type = raw["type"]?.stringValue
        guard type == "reach" || type == "limit" else { return nil }
        guard let target = present(raw["targetValue"]) else { return nil }
        let real = fromStored(jsNumber(target), scale: scale)
        guard real.isFinite, real > 0, let period = draftGoalPeriod(goal) else { return nil }
        let days = raw["aggregation"] == .string("mean") ? 1 : periodDays[period] ?? 7
        let per = real / days
        let label = substrate == .time
            ? DurationText.formatDurationPadded(jsRound(per)) + " a day"
            : JSFormat.formatNum(jsRound(per * 10) / 10, locale: locale) + (unit.isEmpty ? "" : " " + unit) + " a day"
        return (pace: per, label: label)
    }

    /// summaryLine: the draft in one line: `Run · km · Brick · reach 20 a week`.
    /// With no name it starts with `substrateLabel`, when there is one.
    public static func summaryLine(_ d: TrackerDraft, substrateLabel: String = "", locale: Locale) -> String {
        var parts: [String] = []
        let name = JSText.trim(d.name)
        if !name.isEmpty { parts.append(name) } else if !substrateLabel.isEmpty { parts.append(substrateLabel) }
        let unit = JSText.trim(d.config.unit ?? "")
        if !unit.isEmpty { parts.append(unit) }
        if let label = TrackerLabels.labelOf(d.color) { parts.append(TrackerLabels.labelName(label)) }
        let raw = d.goal?.raw
        let type = raw?["type"]?.stringValue
        let target = realTarget(d.goal)
        if type == "streak" {
            let frequency = jsTruthyText(raw?["cadence"]?.objectValue?["frequency"]) ?? "daily"
            parts.append("streak " + (periodWord[frequency] ?? "a day"))
        } else if type == "reach", let target {
            if raw?["aggregation"] == .string("mean") {
                parts.append("average \(goalFigure(d, target, locale: locale)) a day")
            } else {
                let per = draftGoalPeriod(d.goal).flatMap { periodWord[$0] }
                parts.append("reach " + goalFigure(d, target, locale: locale) + (per.map { " " + $0 } ?? ""))
            }
        } else if type == "limit", let target {
            parts.append("under " + goalFigure(d, target, locale: locale))
        } else if type == "range" {
            parts.append("a range")
        }
        return parts.joined(separator: separator)
    }

    /// previewReading: the line a preview prints under the name, the goal as
    /// the tracker will read it (`20 km a week`, `Every day`, `8 a day on
    /// average`), or `No goal yet`.
    public static func previewReading(_ d: TrackerDraft, locale: Locale) -> String {
        let unit = JSText.trim(d.config.unit ?? "")
        guard let raw = d.goal?.raw, jsTruthy(raw["type"]) else { return "No goal yet" }
        let type = raw["type"]?.stringValue
        if type == "streak" {
            let cadence = raw["cadence"]?.objectValue
            let every = periodWord[jsTruthyText(cadence?["frequency"]) ?? "daily"] ?? "a day"
            // Number(timesPerPeriod) || 1
            let times = jsNumberOrOne(jsNumber(cadence?["timesPerPeriod"]))
            // every.replace(/^an? /, '')
            let bare = every.hasPrefix("an ") ? String(every.dropFirst(3)) : every.hasPrefix("a ") ? String(every.dropFirst(2)) : every
            return times > 1 ? "\(jsNumberString(times)) times \(every)" : "Every \(bare)"
        }
        if type == "reach" || type == "limit", let target = realTarget(d.goal) {
            let figure = goalFigure(d, target, locale: locale)
            let u = d.substrate == .time || unit.isEmpty ? "" : " " + unit
            if type == "reach", raw["aggregation"] == .string("mean") { return "\(figure)\(u) a day on average" }
            let per = draftGoalPeriod(d.goal).flatMap { periodWord[$0] }
            return (type == "limit" ? "Under " : "") + figure + u + (per.map { " " + $0 } ?? "")
        }
        if type == "range" { return unit.isEmpty ? "Inside a range" : "Inside a range" + separator + unit }
        return "No goal yet"
    }

    /// NAME_PLACEHOLDER.
    static let namePlaceholders: [InputMethod: String] = [
        .toggle: "Floss", .counter: "Water", .value: "Run", .rating: "Mood", .clock: "Reading",
        .note: "Garden log", .composer: "Journal", .choice: "Workout", .form: "Strength", .scorecard: "Darts",
    ]

    /// namePlaceholder: the example name the Name field offers for a kind
    /// (`Run`, `Garden log`).
    public static func namePlaceholder(_ substrate: Substrate?, _ inputMethod: InputMethod?) -> String {
        inputMethod.flatMap { namePlaceholders[$0] } ?? (substrate == .project ? "Kitchen reno" : "Tracker")
    }

    // MARK: Inside

    /// goalFigure: a goal figure in its substrate's words; a time target is
    /// seconds, read as a duration.
    private static func goalFigure(_ d: TrackerDraft, _ value: Double, locale: Locale) -> String {
        if d.substrate == .time { return DurationText.formatDurationPadded(value) }
        let scale = d.substrate == .number ? Scale.clamp(d.config.scale) : 0
        return JSFormat.formatNum(fromStored(value, scale: scale), locale: locale)
    }

    /// realTarget: a target counts only once it is a real figure above 0.
    private static func realTarget(_ goal: Goal?) -> Double? {
        guard let target = present(goal?.raw["targetValue"]) else { return nil }
        let v = jsNumber(target)
        return v.isFinite && v > 0 ? v : nil
    }

    /// The keys of the numeric columns, from serialized columns.
    private static func numericKeys(_ fields: [FieldDef]) -> [String] {
        fields.compactMap { field in
            guard let type = field.raw["type"]?.stringValue, DatasetSchema.numericFieldTypes.contains(type) else { return nil }
            return field.raw["key"]?.stringValue
        }
    }

    /// `{ id: generateRkey(), key: r.key || '', label: r.label || '', expr: r.expr || '' }`:
    /// a total as a fresh row; a stored unit and scale are not carried.
    private static func totalRow(_ item: JSONValue, newId: () -> String) -> RollupDraftRow {
        let r = item.objectValue ?? [:]
        return RollupDraftRow(id: newId(), key: r["key"]?.stringValue ?? "", label: r["label"]?.stringValue ?? "",
                              expr: r["expr"]?.stringValue ?? "")
    }

    /// A preset's `fields` or `roundFields` (`p.fields || []`), each column
    /// an object (one that is not reads as a column with nothing set).
    private static func columns(_ value: JSONValue?) -> [FieldDef] {
        (value?.arrayValue ?? []).map { FieldDef(json: $0) ?? FieldDef() }
    }

    /// `clamp6(Math.trunc(Number(n) || 0))`: a number written as text
    /// counts, and an infinity is held to 0...6 like any other figure
    /// (`'Infinity'` is 6), where `Scale.clamp` reads it as 0.
    static func wholeScale(_ value: JSONValue?) -> Int {
        Int(max(0, min(6, jsNumberOrZero(value).rounded(.towardZero))))
    }

    /// A list's items as the JS's `String(c ?? '')` reads them, and as
    /// `join` writes them: a null is `""`, anything else its text.
    static func texts(_ list: [JSONValue]) -> [String] {
        list.map { $0.isNull ? "" : jsString($0) }
    }

    /// A list's words where each is to be text: one that is not reads `""`.
    static func words(_ list: [JSONValue]) -> [String] {
        list.map { $0.stringValue ?? "" }
    }

    /// `Number(x)`, nil where that is NaN (a bound or a step that is no
    /// number reads as none).
    static func figure(_ value: JSONValue?) -> Double? {
        let n = jsNumber(value)
        return n.isNaN ? nil : n
    }

    /// JS `x || undefined`, of a value.
    private static func truthy(_ value: JSONValue?) -> JSONValue? {
        jsTruthy(value) ? value : nil
    }

    /// JS `x || ''` where `x` is to be text: a truthy string, else nil.
    private static func truthyText(_ value: JSONValue?) -> String? {
        nonEmpty(value?.stringValue)
    }

    /// JS `x ?? undefined`: the value unless it is missing or `null`.
    private static func present(_ value: JSONValue?) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return value
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    /// `(x || '').trim()`, nil when that is empty.
    private static func trimmed(_ s: String?) -> String? {
        nonEmpty(s.map(JSText.trim))
    }
}

// MARK: - Reading the JS's shapes

extension DraftConfig {
    /// A config as the JS holds one (a catalogue preset's `defaults`, a
    /// draft written out as JSON): each key in the editors' shape. A
    /// column or a total keeps its `id`, or has `""` where it has none (the
    /// catalogue's are in their stored shape). A scale is cut to a whole
    /// number (fact 3), a figure that is no number is none, and a list's
    /// items are read as the JS's `String(c ?? '')` reads them.
    init(json raw: JSONObject) {
        self.init()
        unit = raw["unit"]?.stringValue
        if let scale = raw["scale"], !scale.isNull { self.scale = jsInt(saturating: jsNumberOrZero(scale).rounded(.towardZero)) }
        step = raw["step"].flatMap { $0.isNull ? nil : Drafts.figure($0) }
        presets = raw["presets"]?.arrayValue?.map { item in
            let p = item.objectValue ?? [:]
            // String(r.value): what serializePresets reads; none and null are blank.
            let value = p["value"].flatMap { $0.isNull ? nil : $0 }.map { $0.stringValue ?? jsString($0) } ?? ""
            return PresetRow(id: p["id"]?.stringValue ?? "", label: p["label"]?.stringValue ?? "", value: value,
                             op: p["op"] == .string("add") ? .add : .set, note: p["note"]?.stringValue)
        }
        rating = raw["rating"]?.objectValue.map(RatingDraft.init(json:))
        polarity = raw["polarity"]?.stringValue.flatMap(Polarity.init(rawValue:))
        categories = raw["categories"]?.arrayValue.map(Drafts.texts)
        vocabulary = raw["vocabulary"]?.arrayValue.map(Drafts.texts)
        fields = raw["fields"]?.arrayValue.map(Self.rows)
        rollups = raw["rollups"]?.arrayValue?.map { item in
            let id = item.objectValue?["id"]?.stringValue ?? ""
            return DatasetSchema.rollupsToRows([RollupDef(json: item) ?? RollupDef()], makeId: { id })[0]
        }
        format = raw["format"]?.stringValue.flatMap(GameFormat.init(rawValue:))
        entryMode = raw["entryMode"]?.stringValue.flatMap(GameEntryMode.init(rawValue:))
        roundFields = raw["roundFields"]?.arrayValue.map(Self.rows)
        scoring = raw["scoring"].flatMap(ScoringRule.init(json:))
        resultMode = raw["resultMode"]?.stringValue.flatMap(GameResultMode.init(rawValue:))
        milestones = raw["milestones"]?.arrayValue?.map { item in
            let m = item.objectValue ?? [:]
            return MilestoneRow(id: m["id"]?.stringValue ?? "", title: m["title"]?.stringValue ?? "", trackerUri: m["trackerUri"]?.stringValue,
                                done: m["done"]?.boolValue, doneAt: m["doneAt"]?.stringValue, order: m["order"]?.intValue)
        }
        targetDate = raw["targetDate"]?.stringValue
        entry = raw["entry"].flatMap(EntryConfig.init(json:))
    }

    /// Columns as editor rows, each keeping its own id (`""` for none).
    private static func rows(_ list: [JSONValue]) -> [FieldDraftRow] {
        GamePresets.toDraftRoundFields(list.map { FieldDef(json: $0) ?? FieldDef() }, makeId: { "" })
    }
}

extension RatingDraft {
    /// A rating as the JS holds one: a bound is `Number(x)` (a null is 0),
    /// none where it is missing or no number; a word that is not text is `""`.
    init(json raw: JSONObject) {
        self.init(min: raw["min"].flatMap(Drafts.figure), max: raw["max"].flatMap(Drafts.figure),
                  labels: raw["labels"]?.arrayValue.map(Drafts.words))
    }
}

// MARK: - The connection editor over a whole draft

public extension ConnectionForm {
    /// connectionForm.js#withSource over a whole draft: the source chosen,
    /// and a known app's name and unit filled in unless they were typed.
    /// `withSource(name:unit:connection:collection:newId:)` is the rule.
    static func withSource(_ d: TrackerDraft, _ collection: String?, newId: () -> String) -> TrackerDraft {
        let change = withSource(name: d.name, unit: d.config.unit, connection: d.connection, collection: collection, newId: newId)
        return applying(change, to: d)
    }

    /// connectionForm.js#withMetric over a whole draft: a count's unit
    /// follows the source while it was the one filled in for it.
    static func withMetric(_ d: TrackerDraft, _ metric: String?, newId: () -> String) -> TrackerDraft {
        applying(withMetric(unit: d.config.unit, connection: d.connection, metric: metric, newId: newId), to: d)
    }

    /// `{ ...d, connection, name?, config: { ...config, unit }? }`.
    private static func applying(_ change: ConnectionDraftChange, to d: TrackerDraft) -> TrackerDraft {
        var out = d
        out.connection = change.connection
        if let name = change.name { out.name = name }
        if let unit = change.unit { out.config.unit = unit }
        return out
    }
}

// MARK: - The glyph of a draft

public extension TrackerGlyph {
    /// draftAsTracker: the tracker a draft would save as, as far as the
    /// glyph rule reads it (05 §2.7.4). nil without a draft or a substrate.
    static func draftAsTracker(_ d: TrackerDraft?) -> GlyphSubject? {
        guard let d else { return nil }
        return draftAsTracker(substrate: d.substrate, name: d.name, icon: d.icon, inputMethod: d.inputMethod, connection: d.connection?.config)
    }
}
