import Foundation

// utils/trackerForm.js (05 §1.3, §2.3): what New tracker and a tracker's
// settings share, around the draft of `TrackerDraft.swift`. `Drafts` writes a
// draft as a record's fields (`buildFields`, 05 fact 1); this is the rest: the
// kinds New tracker offers in words, how picking one shapes the draft, the
// four steps, the ideas search, the live preview, a goal in one line, and on
// the settings page a stored tracker as a draft, what is fixed once logged,
// the `updateTracker` patch an edit makes (05 fact 13) and the tracker that
// patch would leave.
//
// Every id, time and calendar comes from a parameter (00 §3.8, C-31). A
// function whose JS mints a record key (`generateRkey()`: a form's first
// column, a project's first step, a game's columns, a quick pick or a step
// with none) takes `newId`; one that reads a local day takes `cal`, and one
// that writes a figure in words `locale`. Three JS functions read the real
// clock only for what they then ignore (`shapeOf`'s and `ideaWords`'s
// `buildFields`/`draftFromPreset`, a project's `startDate` and a connection's
// `connectedAt`): here they read none, so a `DraftShape` holds no
// `connectedAt` and a quick pick or a step that had no id has `""` for one.
//
// No function of trackerForm.js calls `hasConnection`: a draft's own
// `connection` makes it the "From another app" kind (`kindOf`), so nothing
// here takes the device's Health state (00 C-8).
//
// Where this is narrower than the JS, on purpose (none is met by a record or
// a draft this app writes):
// - a kind, a step, a polarity, a note style and a goal type are enums: the
//   JS's answer for an unknown one (the draft as it is, `'kind'`, `'good'`,
//   none) has no input here. `kindById` of an inherited name (`toString`) is
//   none, and so is a goal period of one (`PERIOD_A.constructor`);
// - a stored value read into a draft that is not text where the draft holds
//   text (a `unit`, `name`, `entryMode`, a rating's word) reads as none, where
//   the JS keeps it and then throws on `.trim()` in `buildFields`;
// - a project step's stored link that is not text (`trackerUri: 5`) reads as
//   none, so the step reads unlinked and not done (its `done` is not read, as
//   the JS reads none for a linked step), where the JS keeps the link: a row's
//   link is a `String?`. `buildFields` then writes the step with `done: false`
//   and no link, and `previewTracker` merges it as a step you tick;
// - a stored list the draft spreads (`categories`, `vocabulary`, a rating's
//   `labels`) that is neither a list nor text reads as empty, where the JS
//   throws (a list's items and a string's characters are read as the JS
//   reads them);
// - a stored column with no key whose name is blank is left out of
//   `removedParts`' names, where the JS lists `undefined`.

// MARK: - The kinds

/// A kind New tracker offers (`KINDS`, then `AUTO_KIND`), in the order the
/// list draws them, then the app's own `health` (00 §3.14, 25 §3.2: the
/// *From Apple Health* card and `?kind=health`, drawn by the screen from
/// `HealthWords.newTrackerCard` only where Apple Health is available). The
/// web has no `health` kind, so here it is what the JS makes of an id it
/// does not know: `kind(_:)` has no row for it, `kindOf` never answers it
/// and `pickKind` leaves the draft as it is.
///
/// `Codable` is declared here because it rides `FlowRoute.newTracker`
/// (00 §3.14); it encodes as its raw value.
public enum KindID: String, Sendable, Hashable, Codable, CaseIterable {
    case yesno, count, amount, rating, time, notes, form, project, game, auto, health
}

/// A kind in words (`KINDS`' rows and `AUTO_KIND`).
public struct KindDef: Sendable, Hashable, Identifiable {
    public let id: KindID
    public let title: String
    public let sub: String
    /// A DesignSystem icon name (10-design-system.md).
    public let icon: String
    /// The `Drafts` preset a pick applies; nil for `auto`, which is an
    /// amount with a connection.
    public let presetId: String?

    public init(id: KindID, title: String, sub: String, icon: String, presetId: String?) {
        self.id = id
        self.title = title
        self.sub = sub
        self.icon = icon
        self.presetId = presetId
    }
}

/// How a list is written (`NOTE_STYLES`): a line, a page, or a word from its
/// own list.
public enum NoteStyle: String, Sendable, CaseIterable {
    case note, composer, choice

    public var label: String {
        switch self {
        case .note: "A line"
        case .composer: "A page"
        case .choice: "Pick a word"
        }
    }

    public var inputMethod: InputMethod {
        switch self {
        case .note: .note
        case .composer: .composer
        case .choice: .choice
        }
    }
}

/// A number input in words (`NUMBER_INPUTS`), for a tracker's settings.
public struct NumberInputDef: Sendable, Hashable {
    public let value: InputMethod
    public let label: String

    public init(value: InputMethod, label: String) {
        self.value = value
        self.label = label
    }
}

/// One choice of "How precise" (`precisionOptions`).
public struct PrecisionOption: Sendable, Hashable {
    public let value: Int
    public let label: String

    public init(value: Int, label: String) {
        self.value = value
        self.label = label
    }
}

// MARK: - The steps

/// New tracker's four steps (`STEPS`). The one page with every setting is
/// `TrackerForm.onePage` (`"all"`), kept as a string.
public enum FormStep: String, Sendable, CaseIterable {
    case kind, details, goal, who
}

/// A step's row (`STEPS`): the path under `/trackers/new`, and its words.
public struct StepDef: Sendable, Hashable {
    public let id: FormStep
    public let path: String
    public let title: String
    public let hint: String

    public init(id: FormStep, path: String, title: String, hint: String) {
        self.id = id
        self.path = path
        self.title = title
        self.hint = hint
    }
}

// MARK: - Settings

/// The stored columns and totals a settings Save would remove, by name.
public struct RemovedParts: Sendable, Hashable {
    public var columns: [String]
    public var totals: [String]

    public init(columns: [String] = [], totals: [String] = []) {
        self.columns = columns
        self.totals = totals
    }
}

/// A JS `Set` of column keys (`locksFor`'s `fieldKeys`, `settingsBlocker`'s
/// `storedKeys`): two keys are one only when their code units are, so "é"
/// and "e" + U+0301 are two keys, as the JS tells them apart (a
/// `Set<String>` would join them). Two sets are equal when they hold the
/// same keys, in any order.
public struct ColumnKeys: Sendable, Hashable, ExpressibleByArrayLiteral {
    /// The keys, each once, in the order they were first added.
    public private(set) var keys: [String] = []
    private var members: Set<OrderedJSON.ExactKey> = []

    public init(_ keys: [String] = []) {
        for key in keys { insert(key) }
    }

    public init(arrayLiteral keys: String...) {
        self.init(keys)
    }

    public var isEmpty: Bool { keys.isEmpty }
    public var count: Int { keys.count }

    /// `set.has(key)`, by code unit.
    public func contains(_ key: String) -> Bool {
        members.contains(OrderedJSON.ExactKey(key))
    }

    /// `set.add(key)`.
    public mutating func insert(_ key: String) {
        if members.insert(OrderedJSON.ExactKey(key)).inserted { keys.append(key) }
    }

    public static func == (a: ColumnKeys, b: ColumnKeys) -> Bool {
        a.members == b.members
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(members)
    }
}

/// What is fixed once a tracker has entries (`locksFor`).
public struct Locks: Sendable, Hashable {
    /// How many entries fix them; 0 frees everything.
    public var count: Int
    public var inputMethod: Bool
    /// A number's precision.
    public var scale: Bool
    /// A rating's range.
    public var ratingRange: Bool
    /// A game's format and Cricket scorecard.
    public var game: Bool
    /// The keys of the stored columns that hold data (a game's round
    /// columns), whose type and precision stay as stored. A stored key that
    /// is not text is left out: no row's key (always text) could match it.
    public var fieldKeys: ColumnKeys

    public init(count: Int = 0, inputMethod: Bool = false, scale: Bool = false, ratingRange: Bool = false, game: Bool = false,
                fieldKeys: ColumnKeys = []) {
        self.count = count
        self.inputMethod = inputMethod
        self.scale = scale
        self.ratingRange = ratingRange
        self.game = game
        self.fieldKeys = fieldKeys
    }
}

/// One of the three ways to say who can see a tracker (`VISIBILITY`, spec
/// §7).
public struct VisibilityChoice: Sendable, Hashable {
    public let title: String
    public let description: String

    public init(title: String, description: String) {
        self.title = title
        self.description = description
    }
}

// MARK: - What the editors and the preview read

/// A draft as `buildFields` writes it, as the goal editor and the preview
/// read it (`shapeOf`): stored shapes, scaled quick picks.
///
/// A shape made by hand (the goal editor's, `{ substrate, scale, unit }`)
/// leaves the rest at its default, as the JS leaves them out.
public struct DraftShape: Sendable, Hashable {
    public var substrate: Substrate?
    public var inputMethod: InputMethod?
    public var name: String
    public var unit: String
    public var scale: Int
    /// `cleanRating`'s answer, or `{ min: 1, max: 5 }` for a rating that has
    /// none.
    public var rating: JSONObject?
    /// A dataset's columns, or a game's round columns.
    public var fields: [FieldDef]
    public var rollups: [RollupDef]
    public var presets: [Preset]
    public var categories: [String]
    public var vocabulary: [String]
    public var milestones: [Milestone]
    /// The stored connection, with no `connectedAt` (no clock is read).
    public var connection: ConnectionConfig?
    /// A counter's step.
    public var step: Double

    public init(substrate: Substrate? = nil, inputMethod: InputMethod? = nil, name: String = "", unit: String = "", scale: Int = 0,
                rating: JSONObject? = nil, fields: [FieldDef] = [], rollups: [RollupDef] = [], presets: [Preset] = [],
                categories: [String] = [], vocabulary: [String] = [], milestones: [Milestone] = [], connection: ConnectionConfig? = nil,
                step: Double = 1) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.name = name
        self.unit = unit
        self.scale = scale
        self.rating = rating
        self.fields = fields
        self.rollups = rollups
        self.presets = presets
        self.categories = categories
        self.vocabulary = vocabulary
        self.milestones = milestones
        self.connection = connection
        self.step = step
    }
}

/// New tracker's "How it will look" (`previewModel`): the check-in's card,
/// the row in your list and the tile on your board.
public struct PreviewModel: Sendable, Hashable {
    public var name: String
    /// A label id, or `grey`.
    public var color: String
    public var question: String
    public var card: Card
    public var row: Row
    public var tile: Tile

    public init(name: String, color: String, question: String, card: Card, row: Row, tile: Tile) {
        self.name = name
        self.color = color
        self.question = question
        self.card = card
        self.row = row
        self.tile = tile
    }

    /// The check-in's card. Each member the JS leaves out is nil.
    public struct Card: Sendable, Hashable {
        public enum Kind: String, Sendable, CaseIterable {
            case yesno, count, amount, auto, rating, time, choice, note, form, game, project
        }

        public var kind: Kind
        public var value: String?
        public var unit: String?
        /// The quick picks in words, a time tracker's categories, a choice
        /// list's words.
        public var picks: [String]?
        /// A rating's answers.
        public var words: [String]?
        /// A form's or a game's column names, a project's next steps.
        public var rows: [String]?
        /// Where one that logs itself counts from, by name.
        public var source: String?

        public init(kind: Kind, value: String? = nil, unit: String? = nil, picks: [String]? = nil, words: [String]? = nil,
                    rows: [String]? = nil, source: String? = nil) {
            self.kind = kind
            self.value = value
            self.unit = unit
            self.picks = picks
            self.words = words
            self.rows = rows
            self.source = source
        }
    }

    /// The row in your list: the line under the name, and the button.
    public struct Row: Sendable, Hashable {
        public var subtitle: String
        public var action: String

        public init(subtitle: String, action: String) {
            self.subtitle = subtitle
            self.action = action
        }
    }

    /// The tile on your board.
    public struct Tile: Sendable, Hashable {
        public enum Chart: String, Sendable, CaseIterable {
            case bars, boxes, ring, line, quote, session, steps, none
        }

        public var value: String
        public var unit: String
        public var note: String?
        public var chart: Chart
        /// A count's ring: the day's target.
        public var max: Double?
        /// A project's steps, and how many are done.
        public var steps: Int?
        public var done: Int?

        public init(value: String, unit: String, note: String? = nil, chart: Chart, max: Double? = nil, steps: Int? = nil, done: Int? = nil) {
            self.value = value
            self.unit = unit
            self.note = note
            self.chart = chart
            self.max = max
            self.steps = steps
            self.done = done
        }
    }
}

/// The tile and row of one that will log itself, from its connection's
/// preview (`autoPreviewTile`).
public struct AutoPreviewTile: Sendable, Hashable {
    /// Today's figure.
    public var value: String
    public var unit: String
    public var note: String
    /// The last seven days, oldest first; nil is a day with no bar.
    public var values: [Double?]
    /// The row's line: `2 posts today · automatic`.
    public var subtitle: String
    public var summary: String

    public init(value: String, unit: String, note: String, values: [Double?], subtitle: String, summary: String) {
        self.value = value
        self.unit = unit
        self.note = note
        self.values = values
        self.subtitle = subtitle
        self.summary = summary
    }
}

// MARK: - trackerForm.js

/// utils/trackerForm.js.
public enum TrackerForm {
    // MARK: Kinds

    /// KINDS: what New tracker offers, in the words D7 draws. The substrate
    /// and input method stay behind them.
    public static let kinds: [KindDef] = [
        KindDef(id: .yesno, title: "Yes or no", sub: "Meditated, vitamins", icon: "yesNo", presetId: "yesno"),
        KindDef(id: .count, title: "A count", sub: "Glasses of water, pages", icon: "count", presetId: "counter"),
        KindDef(id: .amount, title: "An amount", sub: "Km run, kg, money", icon: "amount", presetId: "measurement"),
        KindDef(id: .rating, title: "A rating", sub: "Mood, energy, pain", icon: "rating", presetId: "rating"),
        KindDef(id: .time, title: "Time spent", sub: "Sleep, practice, a clock", icon: "time", presetId: "stopwatch"),
        KindDef(id: .notes, title: "Notes", sub: "A garden log, a journal", icon: "notes", presetId: "note"),
        KindDef(id: .form, title: "A form", sub: "Workouts, meals", icon: "form", presetId: "multifield"),
        KindDef(id: .project, title: "A project", sub: "Steps to a finish line", icon: "project", presetId: "project"),
        KindDef(id: .game, title: "A game", sub: "Darts, tennis, golf", icon: "trophy", presetId: "game"),
    ]

    /// AUTO_KIND: a number tracker that counts records from another app.
    public static let autoKind = KindDef(id: .auto, title: "From another app", sub: "Logs itself from Bluesky posts or teal.fm plays",
                                         icon: "plug", presetId: nil)

    /// kindById: a kind by id, or nil.
    public static func kind(byId id: String?) -> KindDef? {
        kind(id.flatMap(KindID.init(rawValue:)))
    }

    /// The same for a `KindID`. `health` has no row (the web's lists have
    /// none; its card's words are `HealthWords.newTrackerCard`).
    public static func kind(_ id: KindID?) -> KindDef? {
        guard let id else { return nil }
        return id == .auto ? autoKind : kinds.first { $0.id == id }
    }

    /// kindOf: which kind a draft is, or nil with no substrate. A number
    /// with a connection is `auto`; a number input this app does not offer
    /// (the retired `timer`, none) is an amount.
    public static func kindOf(_ d: TrackerDraft) -> KindID? {
        guard let substrate = d.substrate else { return nil }
        switch substrate {
        case .number:
            if d.connection != nil { return .auto }
            switch d.inputMethod {
            case .toggle?: return .yesno
            case .counter?: return .count
            case .rating?: return .rating
            default: return .amount
            }
        case .time: return .time
        case .list: return .notes
        case .dataset: return .form
        case .project: return .project
        case .game: return .game
        }
    }

    /// pickKind: pick a kind. The kind already chosen keeps the draft as it
    /// is (`==` it), so coming back to step 1 never loses what was typed;
    /// another re-seeds the kind's settings and drops a goal or a connection
    /// tuned for the old one, keeping the name, colour and question. `auto`
    /// is an amount a day with a connection to fill in. `newId` names a
    /// form's first column, a project's first step and a game's columns.
    /// `health` keeps the draft as it is, as the JS keeps it for an id with
    /// no row.
    public static func pickKind(_ d: TrackerDraft, _ id: KindID, newId: () -> String) -> TrackerDraft {
        if kindOf(d) == id { return d }
        // HOOK(N6.3b): 25 §3.2 seeds the draft from `HealthMapping` once step 2
        // picks what it reads; picking the card itself changes nothing here.
        if id == .health { return d }
        if id == .auto {
            // Counting records is an amount a day, whatever the draft was before.
            var base = d
            if !(d.substrate == .number && d.inputMethod == .value), let amount = Drafts.preset(for: .number, .value) {
                base = Drafts.applyPreset(d, amount)
            }
            return Drafts.withConnection(base)
        }
        guard let presetId = kind(id)?.presetId, let preset = presetById(presetId) else { return d }
        return seedConfig(Drafts.applyPreset(d, preset), newId: newId)
    }

    /// presetById (private): a kind's catalogue preset, by the substrate and
    /// input method it stands for.
    private static func presetById(_ id: String) -> PresetTile? {
        let pairs: [String: (Substrate, InputMethod?)] = [
            "yesno": (.number, .toggle), "counter": (.number, .counter), "measurement": (.number, .value), "rating": (.number, .rating),
            "stopwatch": (.time, .clock), "note": (.list, .note), "multifield": (.dataset, .form), "project": (.project, nil),
            "game": (.game, .scorecard),
        ]
        return pairs[id].flatMap { Drafts.preset(for: $0.0, $0.1) }
    }

    /// seedConfig (private): a form starts with one column to fill in, a
    /// project with one step, and a game's columns become editor rows (the
    /// catalogue's defaults are stored-shape, with no id).
    static func seedConfig(_ d: TrackerDraft, newId: () -> String) -> TrackerDraft {
        var out = d
        if d.substrate == .dataset, (d.config.fields ?? []).isEmpty { out.config.fields = [blankField(id: newId())] }
        if d.substrate == .game { out.config.roundFields = draftRows(d.config.roundFields ?? [], newId: newId) }
        if d.substrate == .project, (d.config.milestones ?? []).isEmpty { out.config.milestones = [MilestoneRow(id: newId(), title: "")] }
        return out
    }

    /// blankField (private): `{ id, key: '', label: '', type: 'number',
    /// unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] },
    /// vocabulary: [], required: false }`.
    static func blankField(id: String) -> FieldDraftRow {
        FieldDraftRow(id: id)
    }

    /// gamePresets.js#toDraftRoundFields over rows the editor already holds:
    /// a row with no id gets one, a blank type is `number` and a scale that
    /// is not truthy is 0; the rest (a row's rating is always an object) is
    /// kept. (`GamePresets.toDraftRoundFields` reads stored columns.)
    static func draftRows(_ rows: [FieldDraftRow], newId: () -> String) -> [FieldDraftRow] {
        rows.map { row in
            var r = row
            if r.id.isEmpty { r.id = newId() }
            if r.type.isEmpty { r.type = "number" }
            if !jsTruthy(r.scale) { r.scale = 0 }
            return r
        }
    }

    /// NOTE_STYLES, in order.
    public static let noteStyles: [NoteStyle] = NoteStyle.allCases

    /// setNoteStyle: switch a list between a line, a page and a word,
    /// keeping its choices (a choice list with none gets an empty one). Any
    /// other draft, or an input a list does not offer, comes back as it is.
    public static func setNoteStyle(_ d: TrackerDraft, _ m: InputMethod) -> TrackerDraft {
        guard d.substrate == .list, (Kinds.inputMethods[.list] ?? []).contains(m) else { return d }
        var out = d
        if m == .choice, out.config.vocabulary == nil { out.config.vocabulary = [] }
        out.inputMethod = m
        out.presetId = Drafts.preset(for: .list, m)?.id ?? d.presetId
        return out
    }

    /// NUMBER_INPUTS: the four number inputs, in words.
    public static let numberInputs: [NumberInputDef] = [
        NumberInputDef(value: .toggle, label: "Yes or no"),
        NumberInputDef(value: .counter, label: "A count"),
        NumberInputDef(value: .value, label: "An amount"),
        NumberInputDef(value: .rating, label: "A rating"),
    ]

    /// inputWords: "How it's logged" in words, for a read-only settings row.
    public static func inputWords(_ d: TrackerDraft) -> String {
        let k = kindOf(d)
        if k == .notes { return noteStyles.first { $0.inputMethod == d.inputMethod }?.label ?? "A line" }
        if k == .auto { return "Counted from another app" }
        return kind(k)?.title ?? "A tracker"
    }

    // MARK: Precision

    /// precisionOptions: "How precise" as D8 draws it, 5 | 5.2 | 5.25, and
    /// a stored precision past 2 (`5.250`) so it stays offered.
    public static func precisionOptions(current: Int = 0) -> [PrecisionOption] {
        var options = [PrecisionOption(value: 0, label: "5"), PrecisionOption(value: 1, label: "5.2"), PrecisionOption(value: 2, label: "5.25")]
        let s = Scale.clamp(current)
        if s > 2 { options.append(PrecisionOption(value: s, label: jsToFixed(5.25, s))) }
        return options
    }

    /// setPrecision: change an amount's precision. The quick picks are real
    /// figures in text, so they stay as typed; the goal is stored scaled, so
    /// it is rescaled to read the same figure. The same precision keeps the
    /// draft as it is.
    public static func setPrecision(_ d: TrackerDraft, _ scale: Int) -> TrackerDraft {
        let from = Scale.clamp(d.config.scale)
        let to = Scale.clamp(scale)
        if from == to { return d }
        var out = d
        out.goal = d.goal.flatMap { rescaleGoal($0, from: from, to: to) }
        out.config.scale = to
        return out
    }

    /// rescaleGoal: a goal's scaled figures (`targetValue`, `min`, `max`,
    /// `startValue`) read at `from` decimals and written at `to`. A figure
    /// that is no finite number is left as it is.
    public static func rescaleGoal(_ g: Goal?, from: Int, to: Int) -> Goal? {
        guard let g, from != to else { return g }
        var raw = g.raw
        for key in ["targetValue", "min", "max", "startValue"] {
            guard let value = raw[key], !value.isNull else { continue }
            let n = jsNumber(value)
            guard n.isFinite else { continue }
            // toStored(fromStored(Number(v), from), to)
            raw[key] = jsRound(fromStored(n, scale: from) * Scale.pow10[Scale.clamp(to)]).json
        }
        return Goal(raw: raw)
    }

    // MARK: What stops Next

    /// createBlocker: what stops the tracker being created, in words for the
    /// button, or `""`: where one that logs itself counts from (asked first,
    /// in the connection form's words), `Drafts.blocker(for:)`, a rating
    /// whose top is not above its bottom, a form's total that no longer
    /// works out, and a goal bound to a column or a total that is gone.
    public static func createBlocker(_ d: TrackerDraft) -> String {
        if kindOf(d) == .auto {
            let why = ConnectionForm.connectionBlocker(d.connection ?? ConnectionDraft())
            if !why.isEmpty { return "\(why) to continue" }
        }
        let base = Drafts.blocker(for: d)
        if !base.isEmpty { return base }
        if d.substrate == .number, d.inputMethod == .rating, let rating = d.config.rating, Drafts.cleanRating(rating) == nil {
            return "Make the top of the range higher than the bottom"
        }
        if d.substrate == .dataset {
            let rows = d.config.fields ?? []
            let keys = DatasetSchema.numericFieldKeys(rows)
            // A total that no longer works out would be dropped without a word.
            for r in d.config.rollups ?? [] {
                let label = JSText.trim(r.label)
                let expr = JSText.trim(r.expr)
                if label.isEmpty, expr.isEmpty { continue }
                if expr.isEmpty || !DatasetSchema.isValidExpr(expr, fieldKeys: keys) {
                    return "Fix how \(label.isEmpty ? "the total" : label) is worked out, or remove it"
                }
            }
            // A goal bound to a column or a total that is gone measures nothing.
            if let g = d.goal?.raw, jsTruthy(g["type"]), g["basis"] == "field" || g["basis"] == "rollup" {
                let live = g["basis"] == "field"
                    ? keys
                    : (DatasetSchema.serializeRollups(d.config.rollups ?? [], fieldKeys: keys) ?? []).compactMap { $0.raw["key"]?.stringValue }
                let key = g["key"]?.stringValue
                if !live.contains(where: { one in key.map { JSText.utf8Equal(one, $0) } ?? false }) { return "Choose what the goal measures" }
            }
        }
        return ""
    }

    /// settingsBlocker: what stops Save on a tracker's settings, or `""`: a
    /// name, a stored column (`storedKeys`) left without a name (a blank one
    /// would delete it, and what it holds), then the create rules worded
    /// for saving.
    public static func settingsBlocker(_ d: TrackerDraft, storedKeys: ColumnKeys = []) -> String {
        if JSText.trim(d.name).isEmpty { return "Name it to save" }
        let rows = d.substrate == .dataset ? d.config.fields ?? [] : d.substrate == .game ? d.config.roundFields ?? [] : []
        if rows.contains(where: { !$0.key.isEmpty && storedKeys.contains($0.key) && JSText.trim($0.label).isEmpty }) {
            return "Name every column that holds data"
        }
        let why = createBlocker(d)
        // .replace(/ to continue$/, ' to save'): the suffix is ASCII, so a
        // character at a time is a code unit at a time.
        let suffix = " to continue"
        return why.hasSuffix(suffix) ? String(why.dropLast(suffix.count)) + " to save" : why
    }

    /// removedParts: the stored columns and totals a settings Save would
    /// remove, by name (a name, else the key). A total goes when it is
    /// removed or when a column it is worked out from goes. A game's
    /// removed score columns are named too (matches scored in one keep it,
    /// but it shows nowhere); a game has no totals here.
    public static func removedParts(_ t: TrackerRef?, _ d: TrackerDraft) -> RemovedParts {
        let v = t?.value ?? [:]
        func name(_ item: JSONObject) -> String? {
            // f.label || f.key
            jsTruthyText(item["label"]) ?? item["key"].flatMap { $0.isNull ? nil : jsString($0) }
        }
        if d.substrate == .game {
            let keys = DatasetSchema.serializeFields(d.config.roundFields ?? []).compactMap { $0.raw["key"]?.stringValue }
            let columns = objects(v["roundFields"]).filter { f in
                jsTruthy(f["key"]) && !(f["key"]?.stringValue.map { key in keys.contains { JSText.utf8Equal($0, key) } } ?? false)
            }
            return RemovedParts(columns: columns.compactMap(name), totals: [])
        }
        guard d.substrate == .dataset else { return RemovedParts() }
        let rows = d.config.fields ?? []
        let keys = DatasetSchema.serializeFields(rows).compactMap { $0.raw["key"]?.stringValue }
        let totals = (DatasetSchema.serializeRollups(d.config.rollups ?? [], fieldKeys: DatasetSchema.numericFieldKeys(rows)) ?? [])
            .compactMap { $0.raw["key"]?.stringValue }
        func gone(_ item: JSONObject, from live: [String]) -> Bool {
            !(item["key"]?.stringValue.map { key in live.contains { JSText.utf8Equal($0, key) } } ?? false)
        }
        return RemovedParts(columns: objects(v["fields"]).filter { gone($0, from: keys) }.compactMap(name),
                            totals: objects(v["rollups"]).filter { gone($0, from: totals) }.compactMap(name))
    }

    /// setColumns: new columns for a form, keeping what points at them. A
    /// new column's key follows its name, so when one is renamed the totals
    /// worked out from it and a goal bound to it follow the new key (a
    /// stored column keeps its key: the editor holds it in `key`).
    public static func setColumns(_ d: TrackerDraft, _ rows: [FieldDraftRow]) -> TrackerDraft {
        let before = keysById((d.config.fields ?? []).map { ($0.id, $0.key, $0.label) })
        var moved = JSStringMap<String>()
        for r in rows {
            let now = keyOf(r.key, r.label)
            if let was = before[r.id], !was.isEmpty, !now.isEmpty, !JSText.utf8Equal(was, now) { moved.set(was, now) }
        }
        var out = d
        out.config.fields = rows
        if moved.count > 0 {
            if let rollups = out.config.rollups {
                out.config.rollups = rollups.map { r in
                    var r = r
                    r.expr = renamingIdentifiers(r.expr, moved)
                    return r
                }
            }
            if var g = out.goal?.raw, g["basis"] == "field", let key = g["key"]?.stringValue, let next = moved[key] {
                g["key"] = .string(next)
                out.goal = Goal(raw: g)
            }
        }
        return out
    }

    /// setTotals: new totals for a form; a goal bound to a renamed new total
    /// follows its key.
    public static func setTotals(_ d: TrackerDraft, _ rows: [RollupDraftRow]) -> TrackerDraft {
        let before = keysById((d.config.rollups ?? []).map { ($0.id, $0.key, $0.label) })
        var out = d
        if var g = d.goal?.raw, g["basis"] == "rollup" {
            for r in rows {
                let now = keyOf(r.key, r.label)
                // was === goal.key, against the key as each row moves it.
                guard let was = before[r.id], !was.isEmpty, let key = g["key"]?.stringValue, JSText.utf8Equal(was, key),
                      !now.isEmpty, !JSText.utf8Equal(now, was) else { continue }
                g["key"] = .string(now)
            }
            out.goal = Goal(raw: g)
        }
        out.config.rollups = rows
        return out
    }

    /// `(r.key || '').trim() || slug(r.label)`.
    private static func keyOf(_ key: String, _ label: String) -> String {
        let k = JSText.trim(key)
        return k.isEmpty ? DatasetSchema.slug(label) : k
    }

    /// `new Map(rows.filter((r) => r.id).map((r) => [r.id, key]))`.
    private static func keysById(_ rows: [(id: String, key: String, label: String)]) -> JSStringMap<String> {
        var map = JSStringMap<String>()
        for r in rows where !r.id.isEmpty { map.set(r.id, keyOf(r.key, r.label)) }
        return map
    }

    /// `String(expr).replace(/[A-Za-z_][A-Za-z0-9_]*/g, (w) => moved.get(w) || w)`.
    static func renamingIdentifiers(_ expr: String, _ moved: JSStringMap<String>) -> String {
        func starts(_ u: UInt16) -> Bool { (0x41...0x5A).contains(u) || (0x61...0x7A).contains(u) || u == 0x5F }
        func continues(_ u: UInt16) -> Bool { starts(u) || (0x30...0x39).contains(u) }
        let units = Array(expr.utf16)
        var out: [UInt16] = []
        var i = 0
        while i < units.count {
            guard starts(units[i]) else {
                out.append(units[i])
                i += 1
                continue
            }
            var end = i + 1
            while end < units.count, continues(units[end]) { end += 1 }
            let word = String(decoding: units[i..<end], as: UTF16.self)
            out.append(contentsOf: (moved[word].flatMap { $0.isEmpty ? nil : $0 } ?? word).utf16)
            i = end
        }
        return String(decoding: out, as: UTF16.self)
    }

    /// setPolarity: a yes or no's direction, something to do or to stop. It
    /// is not stored; it seeds the habit goal, so a goal still at either
    /// direction's default (or none yet) moves with it: a daily streak to
    /// do, a daily limit of 0 to stop. A goal of the person's own is kept.
    public static func setPolarity(_ d: TrackerDraft, _ p: Polarity) -> TrackerDraft {
        var out = d
        out.config.polarity = p
        let defaults = [Polarity.good, .bad].map { x -> Goal? in
            var probe = d
            probe.goal = nil
            probe.config.polarity = x
            return Drafts.withDefaultGoal(probe).goal
        }
        guard let goal = d.goal else {
            out.goal = nil
            return Drafts.withDefaultGoal(out)
        }
        if defaults.contains(where: { $0.map { sameValue(.object($0.raw), .object(goal.raw)) } ?? false }) {
            out.goal = nil
            return Drafts.withDefaultGoal(out)
        }
        return out
    }

    /// copyName: a copy's name, "Run copy", held to the lexicon's 100
    /// graphemes and 200 bytes. A blank name copies as "Tracker copy".
    public static func copyName(_ name: String) -> String {
        let trimmed = JSText.trim(name)
        let base = trimmed.isEmpty ? "Tracker" : trimmed
        return JSText.trimEnd(JSText.clampText(base, graphemes: 95, bytes: 195)) + " copy"
    }

    /// folderChoices: the folders a tracker can be filed in: the account's
    /// own, in the same repo, never a group's descriptor folder (it names a
    /// space). A tracker in a space has none (a public folder must never
    /// list one); New tracker passes `inSpace`.
    public static func folderChoices(_ folders: [FolderRef], tracker: TrackerRef? = nil, inSpace: Bool = false) -> [FolderRef] {
        if inSpace || nonEmpty(tracker?.space) != nil { return [] }
        return folders.filter { f in !f.uri.isEmpty && nonEmpty(f.space) == nil && SpaceURI.sameRepo(f.space, tracker?.space) }
    }

    // MARK: The steps

    /// STEPS: the four steps (DD4's StepList; the bar's "2 of 4" on a phone).
    public static let steps: [StepDef] = [
        StepDef(id: .kind, path: "", title: "What kind", hint: ""),
        StepDef(id: .details, path: "details", title: "Details", hint: ""),
        StepDef(id: .goal, path: "goal", title: "Goal", hint: "Optional"),
        StepDef(id: .who, path: "who", title: "When and who", hint: "Check-in and sharing"),
    ]

    /// ONE_PAGE: the one page with every setting (D-15).
    public static let onePage = "all"

    /// stepForPath: the step a `/trackers/new/<rest>` path is on (slashes
    /// at either end dropped): a `FormStep` raw value, `"all"`, or nil.
    public static func step(forPath rest: String) -> String? {
        var units = Array(rest.utf16)
        while units.first == 0x2F { units.removeFirst() }
        while units.last == 0x2F { units.removeLast() }
        let r = String(decoding: units, as: UTF16.self)
        if JSText.utf8Equal(r, onePage) { return onePage }
        return steps.first { JSText.utf8Equal($0.path, r) }?.id.rawValue
    }

    /// pathForStep: the path under `/trackers/new` for a step id (`""` for
    /// the first, and for an id that is none).
    public static func path(for step: String) -> String {
        if JSText.utf8Equal(step, onePage) { return onePage }
        return steps.first { JSText.utf8Equal($0.id.rawValue, step) }?.path ?? ""
    }

    /// stepBlocker: what stops a step's Next, or `""`. The goal and the last
    /// step never block.
    public static func stepBlocker(_ s: FormStep, _ d: TrackerDraft) -> String {
        switch s {
        case .kind: d.substrate == nil ? "Pick a kind to continue" : ""
        case .details: createBlocker(d)
        case .goal, .who: ""
        }
    }

    /// reachableStep: the furthest step a draft may open: the first before
    /// `s` whose Next is blocked, so a cold link to the goal step with no
    /// kind chosen starts at the beginning.
    public static func reachableStep(_ s: FormStep, _ d: TrackerDraft) -> FormStep {
        for step in steps.prefix(while: { $0.id != s }) where !stepBlocker(step.id, d).isEmpty { return step.id }
        return s
    }

    /// stepValue: the words under a done step: "An amount", "Run", "20 km a
    /// week, in total" or "No goal", "Off your profile" or "A private space".
    /// `visibility` and `space` are the who step's own choices, over the
    /// draft's.
    public static func stepValue(_ s: FormStep, _ d: TrackerDraft, visibility: TrackerVisibility? = nil, space: String? = nil,
                                 locale: Locale) -> String {
        switch s {
        case .kind:
            return kind(kindOf(d))?.title ?? ""
        case .details:
            return JSText.trim(d.name)
        case .goal:
            guard let goal = d.goal, jsTruthy(goal.raw["type"]) else { return "No goal" }
            return goalLine(for: goal, shape: shapeOf(d), locale: locale)
        case .who:
            if nonEmpty(space) != nil { return "A private space" }
            return self.visibility[(visibility ?? d.visibility ?? .unlisted).rawValue]?.title ?? ""
        }
    }

    // MARK: Ideas

    /// norm (the ideas'): lower-cased, then NFKD with the combining marks
    /// U+0300 to U+036F taken out, so "Café" finds "cafe".
    static func norm(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in JSText.lowercased(s).decomposedStringWithCompatibilityMapping.unicodeScalars
        where !(0x300...0x36F).contains(scalar.value) {
            out.append(scalar)
        }
        return String(out)
    }

    /// searchIdeas: the presets matching a typed idea ("water", "sleep",
    /// "guitar"), best first: a name that starts with it, then one with a
    /// word that does, then one that holds it, then a match in its unit,
    /// blurb, description, categories or words. Shorter names first among
    /// equals. A name is offered once, and a query under two characters
    /// finds nothing.
    public static func searchIdeas(_ query: String, _ presets: [OnboardingPreset], limit: Int = 6) -> [OnboardingPreset] {
        let q = JSText.trim(norm(query))
        if JSText.utf16Count(q) < 2 { return [] }
        var seen = JSStringMap<Bool>()
        var scored: [(preset: OnboardingPreset, name: String, score: Int)] = []
        for p in presets {
            guard let rawName = jsTruthyText(p.raw["name"]) else { continue }
            let name = norm(rawName)
            if seen[name] != nil { continue }
            var score = 0
            if name.utf16.starts(with: q.utf16) {
                score = 4
            } else if asciiWords(name).contains(where: { $0.utf16.starts(with: q.utf16) }) {
                score = 3
            } else if JSText.includes(name, q) {
                score = 2
            } else {
                let raw = p.raw
                let parts = [raw["unit"], raw["blurb"], raw["description"]] + (raw["categories"]?.arrayValue ?? []).map(Optional.some)
                    + (raw["vocabulary"]?.arrayValue ?? []).map(Optional.some)
                let rest = norm(parts.compactMap { jsTruthyText($0) }.joined(separator: " "))
                if JSText.includes(rest, q) { score = 1 }
            }
            if score == 0 { continue }
            seen.set(name, true)
            scored.append((p, rawName, score))
        }
        let sorted = scored.stableSorted { a, b in
            if a.score != b.score { return a.score > b.score }
            let la = JSText.utf16Count(a.name)
            let lb = JSText.utf16Count(b.name)
            if la != lb { return la < lb }
            return jsLocaleCompare(a.name, b.name) < 0
        }
        return sorted.prefix(max(0, limit)).map(\.preset)
    }

    /// `name.split(/[^a-z0-9]+/)`, the empty pieces left out (no query of
    /// two characters starts one).
    private static func asciiWords(_ s: String) -> [String] {
        var words: [String] = []
        var current: [UInt16] = []
        for u in s.utf16 {
            if (0x61...0x7A).contains(u) || (0x30...0x39).contains(u) {
                current.append(u)
            } else if !current.isEmpty {
                words.append(String(decoding: current, as: UTF16.self))
                current = []
            }
        }
        if !current.isEmpty { words.append(String(decoding: current, as: UTF16.self)) }
        return words
    }

    /// draftFromIdea: an idea as a draft to carry on from (its name, colour,
    /// settings and goal), seeded as a picked kind is. nil without a
    /// preset. `now` dates a goal's deadline; `newId` names each row.
    public static func draftFromIdea(_ p: OnboardingPreset?, now: Date, newId: () -> String) -> TrackerDraft? {
        Drafts.draftFromPreset(p, now: now, newId: newId).map { seedConfig($0, newId: newId) }
    }

    /// ideaWords: what an idea is, in the kinds' words, for its row: "A count
    /// · glasses". `""` without a preset.
    public static func ideaWords(_ p: OnboardingPreset?) -> String {
        // The kind and the unit read neither the clock nor an id.
        guard let d = Drafts.draftFromPreset(p, now: epoch, newId: { "" }) else { return "" }
        let kind = kind(kindOf(d))?.title ?? ""
        let unit = JSText.trim(d.config.unit ?? "")
        return unit.isEmpty ? kind : "\(kind) \u{B7} \(unit)"
    }

    // MARK: The shape the editors and the preview read

    /// The moment `settingsPatch` and `draftChanged` build at (`new Date(0)`),
    /// so a project's `startDate` and a connection's `connectedAt` compare
    /// equal; and where nothing reads the moment.
    static let epoch = Date(timeIntervalSince1970: 0)

    /// The calendar of a `buildFields` whose `targetDate` nothing reads.
    private static let anyCalendar = JSCalendar(timeZone: TimeZone(identifier: "UTC") ?? .gmt)

    /// shapeOf: what a draft serializes to, as the goal editor and the
    /// preview read it. A draft with no substrate has none of it.
    ///
    /// The JS builds it at the real clock and mints an id for a row with
    /// none, then reads neither: here no clock is read, the connection has
    /// no `connectedAt`, and a quick pick or a step with no id has `""`.
    public static func shapeOf(_ d: TrackerDraft) -> DraftShape {
        guard let substrate = d.substrate else { return DraftShape() }
        let v = Drafts.buildFields(d, now: epoch, cal: anyCalendar, newId: { "" })
        func list(_ key: String) -> [JSONValue] { v[key]?.arrayValue ?? [] }
        var connection = v["connection"].flatMap(ConnectionConfig.init(json:))
        connection?.raw["connectedAt"] = nil
        // v.entry?.step || 1
        let step = v["entry"]?.objectValue?["step"]
        return DraftShape(
            substrate: substrate,
            inputMethod: substrate == .dataset ? .form : d.inputMethod,
            name: v["name"]?.stringValue ?? "",
            unit: v["unit"]?.stringValue ?? "",
            scale: v["scale"]?.intValue ?? 0,
            rating: v["rating"]?.objectValue ?? (d.inputMethod == .rating ? ["min": 1, "max": 5] : nil),
            fields: (v["fields"]?.arrayValue ?? list("roundFields")).map { FieldDef(json: $0) ?? FieldDef() },
            rollups: list("rollups").map { RollupDef(json: $0) ?? RollupDef() },
            presets: list("presets").map { Preset(json: $0) ?? Preset() },
            categories: list("categories").compactMap(\.stringValue),
            vocabulary: list("vocabulary").compactMap(\.stringValue),
            milestones: list("milestones").map { Milestone(json: $0) ?? Milestone() },
            connection: connection,
            step: jsTruthy(step) ? jsNumber(step) : 1)
    }

    /// questionFor: the question a check-in asks when the tracker has no
    /// prompt of its own, in the card's own words
    /// (`CheckinFlow.question`), so the preview says what the card will. A
    /// shape with no name is "It".
    public static func questionFor(_ s: DraftShape) -> String {
        let name = JSText.trim(s.name)
        var value: JSONObject = ["name": .string(name.isEmpty ? "It" : name), "unit": .string(s.unit),
                                 "vocabulary": .array(s.vocabulary.map(JSONValue.string))]
        if let method = s.inputMethod { value["inputMethod"] = .string(method.rawValue) }
        let t = RepoRecord(uri: "", rkey: "", collection: s.substrate?.collection.nsid ?? "", value: value)
        return CheckinFlow.question(t)
    }

    /// previewModel: the live preview (DD4 "How it will look"): the card the
    /// check-in will show, the row in your list and the tile on your board.
    /// `subtitle` is the row's line (the goal in words, from the caller).
    public static func previewModel(_ d: TrackerDraft, subtitle: String = "No goal yet", locale: Locale) -> PreviewModel {
        let s = shapeOf(d)
        let name = s.name.isEmpty ? "Your tracker" : s.name
        let color = TrackerLabels.labelOf(d.color)?.rawValue ?? "grey"
        let prompt = JSText.trim(d.prompt)
        var named = s
        named.name = name
        let question = prompt.isEmpty ? questionFor(named) : prompt
        let unit = s.unit
        let withUnit = { (figure: String) in unit.isEmpty ? figure : "\(figure) \(unit)" }
        let pickWords = s.presets.prefix(2).map { p in
            withUnit(JSFormat.formatNum(fromStored(jsNumber(p.raw["value"]), scale: s.scale), locale: locale))
        }
        var card = PreviewModel.Card(kind: .yesno)
        var action = "Log"
        var tile = PreviewModel.Tile(value: "0", unit: "this week", chart: .bars)
        switch kindOf(d) {
        case .yesno?:
            card = PreviewModel.Card(kind: .yesno)
            action = "Done"
            tile = PreviewModel.Tile(value: "0", unit: "days in a row", chart: .boxes)
        case .count?:
            card = PreviewModel.Card(kind: .count, value: "0", unit: unit, picks: pickWords)
            action = "+" + jsNumberString(jsNumberOrOne(s.step))
            // The board's rule (boardTiles.tileModel): a ring against the day's
            // target when the goal sets one, else the week's bars.
            var value: JSONObject = ["inputMethod": "counter", "scale": .int(s.scale)]
            if let goal = d.goal, jsTruthy(goal.raw["type"]) { value["goal"] = .object(goal.raw) }
            let target = Kept.paceFor(RepoRecord(uri: "", rkey: "", collection: TrackerCollection.number.nsid, value: value))
            let today = unit.isEmpty ? "today" : "\(unit) today"
            if let target, target != 0, !target.isNaN {
                tile = PreviewModel.Tile(value: "0", unit: today, chart: .ring, max: jsRound(target * 10) / 10)
            } else {
                tile = PreviewModel.Tile(value: "0", unit: today, chart: .bars)
            }
        case .auto?:
            let collection = s.connection?.raw["collection"]
            card = PreviewModel.Card(kind: .auto, source: jsTruthy(collection) ? ConnectionForm.sourceOf(jsString(collection)).name : "")
            action = ""
            // One that counts records has nothing to show until it is made and
            // has read them (the connection's own preview has the figures).
            tile = PreviewModel.Tile(value: "", unit: "", note: "Fills in once it\u{2019}s made", chart: .bars)
        case .amount?:
            let zero = jsToFixed(0, Scale.clamp(s.scale))
            card = PreviewModel.Card(kind: .amount, value: zero, unit: unit, picks: pickWords)
            tile = PreviewModel.Tile(value: zero, unit: unit.isEmpty ? "this week" : "\(unit) this week", chart: .bars)
        case .rating?:
            let r = s.rating ?? [:]
            let low = jsNumber(present(r["min"]) ?? 1)
            let high = jsNumber(present(r["max"]) ?? 5)
            let labels = r["labels"]?.arrayValue ?? []
            var words: [String] = []
            var n = low
            while n <= high, words.count < 10 {
                let index = n - low
                let word = index >= 0 && index < Double(labels.count) && index == index.rounded() ? jsTruthyText(labels[Int(index)]) : nil
                words.append(word ?? jsNumberString(n))
                n += 1
            }
            card = PreviewModel.Card(kind: .rating, words: words)
            action = "Rate"
            tile = PreviewModel.Tile(value: "\u{2013}", unit: "this week", chart: .line)
        case .time?:
            card = PreviewModel.Card(kind: .time, value: "0:00", picks: Array(s.categories.prefix(2)))
            action = "Start"
            tile = PreviewModel.Tile(value: "0m", unit: "this week", chart: .bars)
        case .notes?:
            card = d.inputMethod == .choice ? PreviewModel.Card(kind: .choice, picks: Array(s.vocabulary.prefix(3))) : PreviewModel.Card(kind: .note)
            tile = PreviewModel.Tile(value: "", unit: "Nothing written yet", chart: .quote)
        case .form?:
            card = PreviewModel.Card(kind: .form, rows: s.fields.prefix(4).map { jsString($0.raw["label"]) })
            tile = PreviewModel.Tile(value: "0", unit: "this week", chart: .session)
        case .game?:
            card = PreviewModel.Card(kind: .game, rows: s.fields.prefix(3).map { jsString($0.raw["label"]) })
            action = "Open"
            tile = PreviewModel.Tile(value: "0", unit: "played", chart: .none)
        case .project?:
            let steps = draftSteps(d)
            let done = steps.count { $0.done == true }
            // What is next, not the first three: done steps are behind you.
            card = PreviewModel.Card(kind: .project, rows: steps.filter { $0.done != true }.prefix(3).map(\.title))
            action = "Open"
            // No steps yet: the board's own empty tile, never "0 of 0".
            tile = steps.isEmpty
                ? PreviewModel.Tile(value: "", unit: "", note: "No steps yet", chart: .none)
                : PreviewModel.Tile(value: String(done), unit: "of \(steps.count) steps", chart: .steps, steps: steps.count, done: done)
        case nil, .health?:
            // kindOf never answers `health` (the app's own card, 25 §3.2).
            break
        }
        return PreviewModel(name: name, color: color, question: question, card: card, row: PreviewModel.Row(subtitle: subtitle, action: action),
                            tile: tile)
    }

    /// autoPreviewTile: New tracker's tile and row for one that will log
    /// itself, from its connection's preview (`ConnectionForm.previewFacts`):
    /// today's figure, the last seven days as bars, and the row's line ("2
    /// posts today · automatic"). Without `importPast` it starts counting
    /// today, so only today's bar is drawn and the note says so. nil with no
    /// facts yet, or nothing that counts (the tile then says it fills in
    /// once it's made).
    public static func autoPreviewTile(_ facts: PreviewFacts?, connection: ConnectionDraft?, unit: String = "", importPast: Bool = false,
                                       locale: Locale) -> AutoPreviewTile? {
        guard let facts, facts.records != 0, facts.days != 0 else { return nil }
        let metric = nonEmpty(connection?.metric) ?? "count"
        let source = ConnectionForm.sourceOf(connection?.collection)
        func words(_ n: Double) -> String {
            metric == "count"
                ? ConnectionForm.recordsWords(n, source, locale: locale)
                : JSFormat.formatNum(n, locale: locale) + (unit.isEmpty ? "" : " \(unit)")
        }
        let today = jsNumberOrZero(facts.today)
        let last = facts.last7.count - 1
        let values: [Double?] = facts.last7.enumerated().map { i, v in importPast || i == last ? v.map { jsNumberOrZero($0) } : nil }
        let week = values.reduce(0) { $0 + ($1 ?? 0) }
        let todayWords = words(today)
        return AutoPreviewTile(
            value: JSFormat.formatNum(today, locale: locale),
            unit: droppingLeadingFigure(todayWords),
            note: importPast ? "Today. \(words(week)) in the last 7 days" : "Today, its first day",
            values: values,
            subtitle: "\(todayWords) today \u{B7} automatic",
            summary: importPast ? "\(todayWords) today, \(words(week)) in the last 7 days" : "\(todayWords) today")
    }

    /// `s.replace(/^[\d,.\s]+/, '')`: ASCII digits, commas, points and JS
    /// whitespace (which takes in U+00A0 and U+202F, a locale's group
    /// separators) at the start.
    private static func droppingLeadingFigure(_ s: String) -> String {
        let scalars = s.unicodeScalars
        let start = scalars.firstIndex { c in !(("0"..."9").contains(c) || c == "," || c == "." || JSText.isWhitespace(c)) } ?? scalars.endIndex
        return String(scalars[start...])
    }

    /// draftSteps (private): the draft's own step rows with a title, each
    /// title trimmed (the draft's `done` is read, so a done step from
    /// `draftFromTracker` counts).
    private static func draftSteps(_ d: TrackerDraft) -> [MilestoneRow] {
        (d.config.milestones ?? []).map { m in
            var m = m
            m.title = JSText.trim(m.title)
            return m
        }.filter { !$0.title.isEmpty }
    }

    /// projectStepsWords: a project's line in your list: "9 steps", "5 of 9
    /// steps done", "No steps yet" (its goal is its steps).
    public static func projectStepsWords(_ d: TrackerDraft) -> String {
        let steps = draftSteps(d)
        if steps.isEmpty { return "No steps yet" }
        let done = steps.count { $0.done == true }
        return done > 0 ? "\(done) of \(steps.count) steps done" : "\(steps.count) \(steps.count == 1 ? "step" : "steps")"
    }

    // MARK: Goals

    /// PERIOD_A.
    static let periodA: [String: String] = [
        "day": "a day", "week": "a week", "month": "a month", "year": "a year",
        "daily": "a day", "weekly": "a week", "monthly": "a month", "yearly": "a year",
    ]

    /// `PERIOD_A[x]`: a value is a key as its text.
    private static func periodA(_ value: JSONValue?) -> String? {
        value.flatMap { periodA[jsString($0)] }
    }

    /// goalLineFor: a goal in one line, for its card (D9 "20 km a week, in
    /// total") and the step list: "Every day", "3 times a week", "8 hrs a
    /// day on average", "71.5 kg, the latest one", "8 glasses a day" (a
    /// count's latest), "100 km in all", "7 to 9 hrs", "Under 2 coffees a
    /// day", "Not once a day", "10 entries in all". `""` without a goal.
    /// Figures are the goal's stored ones read at the shape's scale (a
    /// dataset's at the bound column's; a time tracker's are seconds).
    /// A goal of a type this app does not know reads as a reach, as in the
    /// JS, and an absent aggregation as a total ("in all").
    public static func goalLine(for goal: Goal?, shape: DraftShape = DraftShape(), locale: Locale) -> String {
        guard let g = goal?.raw, jsTruthy(g["type"]) else { return "" }
        let time = shape.substrate == .time
        let scale = shape.substrate == .dataset
            ? TrackerSettings.goalScaleOf(TrackerValue(raw: ["fields": .array(shape.fields.map(\.json))]), goal)
            : g["basis"] == "count" ? 0 : shape.scale
        var unit = time ? "" : shape.unit
        if shape.substrate == .dataset, g["basis"] == "field" {
            unit = shape.fields.first { jsStrictEquals($0.raw["key"], g["key"]) }.flatMap { jsTruthyText($0.raw["unit"]) } ?? ""
        }
        func bare(_ raw: JSONValue?) -> String {
            if time { return DurationText.formatDurationPadded(max(0, jsRound(jsNumberOrZero(raw)))) }
            return JSFormat.formatNum(jsRound(fromStored(jsNumberOrZero(raw), scale: scale) * 1000) / 1000, locale: locale)
        }
        func fig(_ raw: JSONValue?) -> String {
            unit.isEmpty ? bare(raw) : "\(bare(raw)) \(unit)"
        }
        let cadence = g["cadence"]?.objectValue
        switch g["type"]?.stringValue {
        case "streak"?:
            let times = jsNumberOrOne(jsNumber(cadence?["timesPerPeriod"]))
            let per = periodA[jsTruthyText(cadence?["frequency"]) ?? "daily"] ?? "a day"
            // per.replace(/^an? /, '')
            let every = per.hasPrefix("an ") ? String(per.dropFirst(3)) : per.hasPrefix("a ") ? String(per.dropFirst(2)) : per
            return times > 1 ? "\(jsNumberString(times)) times \(per)" : "Every \(every)"
        case "range"?:
            return "\(bare(present(g["min"]) ?? 0)) to \(fig(present(g["max"]) ?? 0))"
        case "limit"?:
            let per = periodA[jsTruthyText(cadence?["frequency"]) ?? "daily"] ?? "a day"
            // A cap of 0 is breaking a habit: "Not once a day", not "Under 0 a day".
            let cap = jsNumber(g["targetValue"])
            if cap == 0 || cap.isNaN { return "Not once \(per)" }
            return "Under \(fig(present(g["targetValue"]) ?? 0)) \(per)"
        default:
            break
        }
        // reach
        if g["basis"] == "count" || shape.substrate == .list || shape.substrate == .game {
            let n = max(0, jsNumberOrZero(g["targetValue"]).rounded(.down))
            let noun = shape.substrate == .game ? (n == 1 ? "game" : "games") : shape.substrate == .dataset ? (n == 1 ? "row" : "rows")
                : (n == 1 ? "entry" : "entries")
            return "\(JSFormat.formatNum(n, locale: locale)) \(noun) in all"
        }
        let t = fig(present(g["targetValue"]) ?? 0)
        if g["aggregation"] == "mean" { return "\(t) a day on average" }
        if g["aggregation"] == "latest" {
            // The latest reading against a target: a count's reading is the
            // day's own ("8 glasses a day"), as is one stored with a cadence or
            // a period; a measurement's is just the latest one.
            let per = periodA(g["period"]) ?? periodA(cadence?["frequency"]) ?? (shape.inputMethod == .counter ? "a day" : "")
            return per.isEmpty ? "\(t), the latest one" : "\(t) \(per)"
        }
        if jsTruthy(g["period"]), let per = periodA(g["period"]) { return "\(t) \(per), in total" }
        return "\(t) in all"
    }

    /// defaultGoal: the goal a kind starts on when it is picked (so a fresh
    /// "Reach an amount" reads 10 km, not 0), its figures stored at the
    /// shape's scale. nil where the goal form sets its own (a rating's reach
    /// and range start at its bounds) or the kind has none of that type.
    public static func defaultGoal(_ type: GoalType, shape: DraftShape = DraftShape()) -> Goal? {
        let sub = shape.substrate
        let scale = sub == .number ? shape.scale : 0
        let isRating = sub == .number && shape.inputMethod == .rating
        let counter = shape.inputMethod == .counter
        let toggle = shape.inputMethod == .toggle
        func real(_ n: Double) -> JSONValue { jsRound(n * Scale.pow10[Scale.clamp(scale)]).json }
        switch type {
        case .streak:
            return Goal(raw: ["type": "streak", "cadence": ["frequency": sub == .dataset || sub == .game ? "weekly" : "daily"]])
        case .reach:
            if sub == .list || sub == .game { return Goal(raw: ["type": "reach", "basis": "count", "targetValue": 10]) }
            if sub == .time {
                return Goal(raw: ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": .int(5 * 3600), "period": "week",
                                  "scope": "current"])
            }
            if isRating { return nil }
            if toggle {
                return Goal(raw: ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 5, "period": "week",
                                  "scope": "current"])
            }
            if sub == .dataset { return nil }
            return Goal(raw: ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": real(counter ? 8 : 10),
                              "period": counter ? "day" : "week", "scope": "current"])
        case .range:
            if isRating || sub == .dataset { return nil }
            return Goal(raw: ["type": "range", "min": real(1), "max": real(10)])
        case .limit:
            if sub == .time { return Goal(raw: ["type": "limit", "targetValue": 3600, "direction": "decrease", "cadence": ["frequency": "daily"]]) }
            if isRating || sub == .dataset { return nil }
            return Goal(raw: ["type": "limit", "targetValue": real(toggle ? 0 : 2), "direction": "decrease", "cadence": ["frequency": "daily"]])
        }
    }

    // MARK: Who can see it

    /// VISIBILITY: the three words (spec §7), by `public`, `unlisted` and
    /// `space`.
    public static let visibility: [String: VisibilityChoice] = [
        "public": VisibilityChoice(title: "Public", description: "On your profile and in the feed. Like a Bluesky post, anyone can read it."),
        "unlisted": VisibilityChoice(title: "Off your profile",
                                     description: "Kept out of the feed and off your profile. Still public data, like an unlisted link."),
        "space": VisibilityChoice(title: "A private space", description: "Only you, or a group you pick. It can't be moved out later."),
    ]

    // MARK: Check-ins

    /// checkinsWith: the ids of the check-ins that ask about `uri`, in the
    /// person's order. A check-in with no id is passed over.
    public static func checkinsWith(_ checkins: [CheckinDef], _ uri: String) -> [String] {
        if uri.isEmpty { return [] }
        return checkins.filter { c in
            (c.raw["trackers"]?.arrayValue ?? []).contains { $0.stringValue.map { JSText.utf8Equal($0, uri) } ?? false }
        }.compactMap(\.id)
    }

    /// membershipToggles: the check-ins whose membership must flip to go from
    /// `before` to `after`: the added, then the dropped, each in the order
    /// given.
    public static func membershipToggles(before: [String] = [], after: [String] = []) -> [String] {
        func has(_ list: [String], _ id: String) -> Bool { list.contains { JSText.utf8Equal($0, id) } }
        return after.filter { !has(before, $0) } + before.filter { !has(after, $0) }
    }

    /// checkinTitle: "Evening check-in", or "Check-in" for one with no name.
    public static func checkinTitle(_ c: CheckinDef) -> String {
        let name = JSText.trim(jsTruthyText(c.raw["name"]) ?? "")
        return name.isEmpty ? "Check-in" : "\(name) check-in"
    }

    /// checkinWhen: when a check-in asks, as the row beside it says (D10
    /// "20:30"): this device's times for a `times` one ("Times not set here"
    /// on a device with none, D-1), its window for a `random` one, the count
    /// for a `count` one ("Twice a week"), "When you start it" for
    /// `anytime`, and "Paused" for one paused. The count here is the
    /// record's own, held to 1 and above but not to 24.
    public static func checkinWhen(_ c: CheckinDef, device: CheckinDevice = CheckinDevice()) -> String {
        let schedule = c.raw["schedule"]?.objectValue ?? [:]
        let kindText = schedule["kind"]?.stringValue ?? ""
        let kind = ["anytime", "times", "random", "count"].first { JSText.utf8Equal($0, kindText) } ?? "anytime"
        // Math.max(1, Math.trunc(Number(sc.count) || 1))
        let count = max(1, jsNumberOrOne(jsNumber(schedule["count"])).rounded(.towardZero))
        let howMany = count == 1 ? "Once" : count == 2 ? "Twice" : "\(jsNumberString(count)) times"
        if jsTruthy(c.raw["paused"]) { return "Paused" }
        switch kind {
        case "times":
            let times = device.times ?? []
            return times.isEmpty ? "Times not set here" : times.joined(separator: " \u{B7} ")
        case "random":
            if let from = nonEmpty(device.window?.from), let to = nonEmpty(device.window?.to) { return "\(howMany) between \(from) and \(to)" }
            return "\(howMany) a day"
        case "count":
            return "\(howMany) a \(schedule["period"] == "week" ? "week" : "day")"
        default:
            return "When you start it"
        }
    }

    // MARK: Settings

    /// draftFromTracker: a stored tracker as a draft the editors work on:
    /// figures back to real text, columns to editor rows, a project's
    /// finish-by day as a local day (`cal`). `buildFields` of it reads back
    /// the tracker's own settings.
    ///
    /// A number input the substrate does not offer (the retired `timer`)
    /// reads as its first, `toggle`; who sees it is always set (public or
    /// off your profile), and the colour is a label id (a legacy hex reads
    /// as its nearest label). Each column, total and quick pick is given an
    /// id by `newId`; `keepRowIds` keeps the ones a screen already shows.
    public static func draftFromTracker(_ t: TrackerRef, cal: JSCalendar, newId: () -> String) -> TrackerDraft {
        guard let substrate = t.substrate else { return .empty }
        let v = t.value
        let methods = Kinds.inputMethods[substrate] ?? []
        let stored = v["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:))
        let inputMethod: InputMethod? = substrate == .dataset ? .form
            : substrate == .project ? nil
            : stored.flatMap { methods.contains($0) ? $0 : nil } ?? methods.first
        // trackerForm.js's clamp6, which reads a number written as text.
        let scale = OnboardingPresets.clampScale(v["scale"])
        var config = DraftConfig()
        switch substrate {
        case .number:
            if let unit = nonEmpty(v["unit"]?.stringValue) { config.unit = unit }
            config.scale = scale
            if let step = v["entry"]?.objectValue?["step"], !step.isNull {
                // Math.max(1, Math.round(Number(v.entry.step) || 1))
                config.step = max(1, jsRound(jsNumberOrOne(jsNumber(step))))
            }
            config.presets = Drafts.deserializePresets(objects(v["presets"]).map(Preset.init(raw:)), scale: scale, newId: newId)
            if inputMethod == .rating {
                let r = v["rating"]?.objectValue ?? [:]
                // { min: r.min ?? 1, max: r.max ?? 5, labels: [...(r.labels || [])] }
                config.rating = RatingDraft(min: bound(r["min"], else: 1), max: bound(r["max"], else: 5),
                                            labels: Drafts.words(spread(r["labels"])))
            }
        case .time:
            config.categories = Drafts.texts(spread(v["categories"]))
        case .list:
            config.vocabulary = Drafts.texts(spread(v["vocabulary"]))
        case .dataset:
            config.fields = DatasetSchema.fieldsToRows(objects(v["fields"]).map(FieldDef.init(raw:)), makeId: newId)
            config.rollups = DatasetSchema.rollupsToRows(objects(v["rollups"]).map(RollupDef.init(raw:)), makeId: newId)
        case .game:
            config.format = v["format"] == "solo" ? .solo : .versus
            if let mode = jsTruthyText(v["entryMode"]) { config.entryMode = GameEntryMode(rawValue: mode) }
            config.roundFields = DatasetSchema.fieldsToRows(objects(v["roundFields"]).map(FieldDef.init(raw:)), makeId: newId)
            config.rollups = DatasetSchema.rollupsToRows(objects(v["rollups"]).map(RollupDef.init(raw:)), makeId: newId)
            if let scoring = v["scoring"]?.objectValue, jsTruthy(scoring["key"]) { config.scoring = ScoringRule(raw: scoring) }
            if let mode = jsTruthyText(v["resultMode"]) { config.resultMode = GameResultMode(rawValue: mode) }
        case .project:
            config.milestones = (v["milestones"]?.arrayValue ?? []).map { item in
                let m = item.objectValue ?? [:]
                // { id, title: m.title || '', trackerUri, done: m.trackerUri ? undefined : !!m.done }
                return MilestoneRow(id: m["id"]?.stringValue ?? "", title: jsTruthyText(m["title"]) ?? "", trackerUri: m["trackerUri"]?.stringValue,
                                    done: jsTruthy(m["trackerUri"]) ? nil : jsTruthy(m["done"]))
            }
            // isoToDate: the local day of the stored instant, '' for none.
            config.targetDate = v["targetDate"]?.stringValue.flatMap { iso in
                iso.isEmpty ? nil : JSDate.parse(iso, cal: cal).map(cal.dayKey)
            } ?? ""
        }
        return TrackerDraft(
            substrate: substrate, inputMethod: inputMethod, presetId: Drafts.preset(for: substrate, inputMethod)?.id,
            name: v["name"]?.stringValue ?? "", description: v["description"]?.stringValue ?? "", prompt: v["prompt"]?.stringValue ?? "",
            icon: v["icon"]?.stringValue ?? "", color: storedLabel(v["color"])?.rawValue ?? "",
            visibility: v["visibility"] == "public" ? .public : .unlisted, engagement: v["engagement"]?.stringValue ?? "",
            space: nonEmpty(t.space), config: config,
            connection: v["connection"].flatMap { jsTruthy($0) ? ConnectionConfig(json: $0) : nil }.map(ConnectionDraft.init),
            goal: v["goal"].flatMap { jsTruthy($0) ? Goal(json: $0) : nil })
    }

    /// keepRowIds: `next`, a draft read again from the same tracker, with
    /// each column and total row that `prev` showed keeping its id, matched
    /// by its stored key, so a stored change (another device's edit, a
    /// reverted write) never remounts the rows it did not touch, nor takes
    /// the focus out of one. A row `prev` did not have keeps its new id, and
    /// a row of `prev` with no key is passed over; nothing else changes, so
    /// `buildFields` of the answer is `buildFields` of `next`.
    public static func keepRowIds(_ prev: TrackerDraft?, _ next: TrackerDraft) -> TrackerDraft {
        guard let prev else { return next }
        var out = next
        func kept<Row>(_ was: [Row]?, _ now: [Row]?, _ key: KeyPath<Row, String>, _ id: WritableKeyPath<Row, String>) -> [Row]? {
            guard let was, let now else { return nil }
            var ids = JSStringMap<String>()
            for r in was where !r[keyPath: key].isEmpty && !r[keyPath: id].isEmpty { ids.set(r[keyPath: key], r[keyPath: id]) }
            if ids.count == 0 { return nil }
            return now.map { r in
                guard !r[keyPath: key].isEmpty, let known = ids[r[keyPath: key]] else { return r }
                var r = r
                r[keyPath: id] = known
                return r
            }
        }
        if let rows = kept(prev.config.fields, next.config.fields, \.key, \.id) { out.config.fields = rows }
        if let rows = kept(prev.config.roundFields, next.config.roundFields, \.key, \.id) { out.config.roundFields = rows }
        if let rows = kept(prev.config.rollups, next.config.rollups, \.key, \.id) { out.config.rollups = rows }
        return out
    }

    /// locksFor: what is fixed once a tracker has entries (spec §7 "fixed
    /// once you log"): the input method, a number's precision, a rating's
    /// range, the type and precision of a column that holds data, and a
    /// game's format. `count` is how many entries; 0 frees everything.
    public static func locks(for t: TrackerRef, count: Int = 0) -> Locks {
        let n = max(0, count)
        let on = n > 0
        let substrate = t.substrate
        var keys = ColumnKeys()
        if on, substrate == .dataset || substrate == .game {
            for f in objects(t.value[substrate == .game ? "roundFields" : "fields"]) {
                if let key = f["key"]?.stringValue { keys.insert(key) }
            }
        }
        return Locks(count: n, inputMethod: on, scale: on && substrate == .number,
                     ratingRange: on && substrate == .number && t.value["inputMethod"] == "rating", game: on && substrate == .game,
                     fieldKeys: keys)
    }

    /// sameValue: are two values the same once serialized, with key order
    /// ignored (05 §2.0.2)? Compared by code unit, as the JS compares the
    /// two texts. nil is a value left out.
    public static func sameValue(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        JSText.utf8Equal(TrackerSettings.stableKey(a, absent: "undefined"), TrackerSettings.stableKey(b, absent: "undefined"))
    }

    /// NOT_IN_PATCH: what has its own setter, or the project's step actions.
    private static let notInPatch: Set<String> = ["goal", "visibility", "engagement", "connection", "milestones", "startDate"]
    /// GAME_KEYS: what a game's first match fixes.
    private static let gameKeys: Set<String> = ["format", "entryMode"]

    /// settingsPatch: the `updateTracker` fields an edited draft makes,
    /// against the draft it was opened from (`initial`): only what the
    /// person changed, so a field another device wrote meanwhile is never
    /// put back (05 fact 13). A key the edit removes is a removal. Locked
    /// settings are held to the stored record `t`, the counter's step keeps
    /// the guardrails stored beside it in `entry`, and a name is never
    /// cleared. The goal, who sees it, the connection and a project's steps
    /// have their own setters and are left out. `locks` defaults to
    /// `locks(for: t)` (nothing fixed).
    ///
    /// Both drafts are built at the epoch, so a project's start and a
    /// connection's moment compare equal; `cal` reads `targetDate` and
    /// `newId` names a quick pick that has no id in each of the two builds
    /// (the editors give every row one).
    public static func settingsPatch(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, _ locks: Locks? = nil, cal: JSCalendar,
                                     newId: () -> String) -> RecordPatch {
        let locks = locks ?? self.locks(for: t, count: 0)
        let a = Drafts.buildFields(initial, now: epoch, cal: cal, newId: newId)
        let b = Drafts.buildFields(d, now: epoch, cal: cal, newId: newId)
        let cur = t.value
        var patch = RecordPatch()
        for k in Set(a.keys).union(b.keys) {
            if notInPatch.contains(k) { continue }
            if locks.game, gameKeys.contains(k) { continue }
            if sameValue(a[k], b[k]) { continue }
            if k == "inputMethod", locks.inputMethod { continue }
            if k == "scale", locks.scale { continue }
            patch.setJSON(k, b[k])
        }
        if patch.touches("name"), JSText.trim(jsTruthyText(patch.values["name"]) ?? "").isEmpty { patch["name"] = nil }
        if patch.touches("entry") {
            var next = cur["entry"]?.objectValue ?? [:]
            next["step"] = nil
            for (key, value) in patch.values["entry"]?.objectValue ?? [:] { next[key] = value }
            patch.setJSON("entry", next.isEmpty ? nil : .object(next))
        }
        if patch.touches("rating"), locks.ratingRange, jsTruthy(cur["rating"]) {
            let stored = cur["rating"]?.objectValue ?? [:]
            var rating = patch.values["rating"]?.objectValue ?? [:]
            rating["min"] = stored["min"]
            rating["max"] = stored["max"]
            patch.setJSON("rating", .object(rating))
        }
        for k in ["fields", "roundFields"] where patch.touches(k) && !locks.fieldKeys.isEmpty {
            var stored = JSStringMap<JSONObject>()
            for f in objects(cur[k]) { if let key = f["key"]?.stringValue { stored.set(key, f) } }
            let fields: [JSONValue] = (patch.values[k]?.arrayValue ?? []).map { item in
                guard var f = item.objectValue, let key = f["key"]?.stringValue, locks.fieldKeys.contains(key), let old = stored[key] else {
                    return item
                }
                f["type"] = old["type"]
                f["scale"] = present(old["scale"])
                return .object(f)
            }
            patch.setJSON(k, .array(fields))
        }
        // A game with matches keeps the column its score adds up and how:
        // every match stores its total from it. Who wins stays open.
        if patch.touches("scoring"), locks.game, let stored = cur["scoring"]?.objectValue, jsTruthy(stored["key"]) {
            var next = patch.values["scoring"]?.objectValue ?? stored
            next["key"] = stored["key"]
            next["aggregation"] = stored["aggregation"]
            if sameValue(.object(next), .object(stored)) {
                patch["scoring"] = nil
            } else {
                patch.setJSON("scoring", .object(next))
            }
        }
        return patch
    }

    /// previewTracker: the tracker as Save would leave it, for the settings
    /// preview's row and tile: the stored record with `fields` (the
    /// `settingsPatch`) over it, the draft's goal (none without a type), who
    /// sees it when the draft changed it (never for a tracker in a space),
    /// and a project's steps merged as `mergeMilestones` merges them
    /// (`newId` names a new step).
    public static func previewTracker(_ t: TrackerRef, _ d: TrackerDraft, fields: RecordPatch = RecordPatch(), newId: () -> String) -> TrackerRef {
        let stored = t.value
        var value = fields.applied(to: stored)
        if let goal = d.goal, jsTruthy(goal.raw["type"]) {
            value["goal"] = .object(goal.raw)
        } else {
            value["goal"] = nil
        }
        let drafted = d.visibility?.rawValue ?? "unlisted"
        let was = jsTruthyText(stored["visibility"]) ?? "unlisted"
        if nonEmpty(t.space) == nil, !JSText.utf8Equal(drafted, was) { value["visibility"] = .string(d.visibility == .public ? "public" : "unlisted") }
        if t.substrate == .project {
            let steps = objects(stored["milestones"]).map(Milestone.init(raw:))
            value["milestones"] = .array(mergeMilestones(stored: steps, rows: d.config.milestones ?? [], newId: newId).map(\.json))
        }
        var out = t
        out.value = value
        return out
    }

    /// draftChanged: does a draft differ from the one it was opened from in
    /// anything `settingsPatch` or the goal, who sees it or who can reply
    /// would save? A project's steps and the connection are left out.
    public static func draftChanged(_ initial: TrackerDraft, _ d: TrackerDraft, cal: JSCalendar, newId: () -> String) -> Bool {
        let a = Drafts.buildFields(initial, now: epoch, cal: cal, newId: newId)
        let b = Drafts.buildFields(d, now: epoch, cal: cal, newId: newId)
        for k in Set(a.keys).union(b.keys) where k != "startDate" && k != "milestones" && k != "connection" {
            if !sameValue(a[k], b[k]) { return true }
        }
        return false
    }

    /// mergeMilestones: a project's edited steps as the stored ones. A step
    /// that was there keeps everything it had (done, doneAt, a link, its
    /// weight and due date) with its new title and place; a new step starts
    /// not done; a blank new step is dropped. A row that names another link
    /// than its stored step (a tracker, or nil to unlink) is relinked,
    /// losing `done` and `doneAt`, or becomes a step you tick, not done. A
    /// title is held to 200 graphemes and 400 bytes; a cleared one keeps the
    /// old. `newId` names a new step that has no id.
    ///
    /// A row's nil `trackerUri` is read as the JS's key there with no link
    /// (05 §2.3.21, Build corrections), so a nil on a row of a linked step
    /// unlinks it.
    public static func mergeMilestones(stored: [Milestone] = [], rows: [MilestoneRow] = [], newId: () -> String) -> [Milestone] {
        var byId = JSStringMap<Milestone>()
        for m in stored { if let id = nonEmpty(m.raw["id"]?.stringValue) { byId.set(id, m) } }
        let kept = rows.filter { r in byId[r.id] != nil || !JSText.trim(r.title).isEmpty || nonEmpty(r.trackerUri) != nil }
        return kept.enumerated().map { i, r in
            let old = byId[r.id]
            // The lexicon's two limits (200 graphemes, 400 bytes), or the PDS refuses the project.
            let title = JSText.trim(JSText.clampText(JSText.trim(r.title), graphemes: DraftLimits.milestoneTitleMaxGraphemes,
                                                     bytes: DraftLimits.milestoneTitleMaxBytes))
            let link = nonEmpty(r.trackerUri)
            if let old {
                // title || old.title || 'Milestone'
                let named: JSONValue = !title.isEmpty ? .string(title) : old.raw["title"].flatMap { jsTruthy($0) ? $0 : nil } ?? "Milestone"
                let oldLink = old.raw["trackerUri"].flatMap { jsTruthy($0) ? $0 : nil } ?? .null
                if !jsStrictEquals(link.map(JSONValue.string) ?? .null, oldLink) {
                    var base = old.raw
                    for key in ["done", "doneAt", "trackerUri"] { base[key] = nil }
                    base["title"] = named
                    base["order"] = .int(i)
                    if let link { base["trackerUri"] = .string(link) } else { base["done"] = false }
                    return Milestone(raw: base)
                }
                var same = old.raw
                same["title"] = named
                same["order"] = .int(i)
                return Milestone(raw: same)
            }
            var m: JSONObject = ["id": .string(r.id.isEmpty ? newId() : r.id), "title": .string(title.isEmpty ? "Milestone" : title), "order": .int(i)]
            if let link { m["trackerUri"] = .string(link) } else { m["done"] = false }
            return Milestone(raw: m)
        }
    }

    // MARK: Inside

    /// A record's list of objects (`(v.x || [])`), each item that is not an
    /// object passed over.
    private static func objects(_ value: JSONValue?) -> [JSONObject] {
        (value?.arrayValue ?? []).compactMap(\.objectValue)
    }

    /// `[...(x || [])]`: a list's items, and a string's characters one code
    /// point at a time (`[...'abc']` is `['a', 'b', 'c']`). Any other truthy
    /// value is not iterable and the JS throws; here it reads as none.
    static func spread(_ value: JSONValue?) -> [JSONValue] {
        switch value {
        case .array(let items)?: items
        case .string(let text)?: text.unicodeScalars.map { .string(String($0)) }
        default: []
        }
    }

    /// labels.js#labelOf(v.color): a stored colour that is text is read as
    /// one; anything else is read as labels.js reads a tracker
    /// (`x?.value?.color`), so a number or a list is none.
    static func storedLabel(_ color: JSONValue?) -> TrackerLabel? {
        switch color {
        case .string(let text)?:
            return TrackerLabels.labelOf(text)
        case .object(let object)?:
            guard let inner = object["value"]?.objectValue?["color"], !inner.isNull else { return nil }
            return TrackerLabels.labelOf(jsString(inner))
        default:
            return nil
        }
    }

    /// `Number(x ?? fallback)` of a rating's bound: nil where that is NaN,
    /// which `cleanRating` reads as no range.
    private static func bound(_ value: JSONValue?, else fallback: Double) -> Double? {
        guard let value = present(value) else { return fallback }
        return Drafts.figure(value)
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
}
