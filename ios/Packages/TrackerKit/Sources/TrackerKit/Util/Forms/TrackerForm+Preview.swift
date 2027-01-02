// Ideas, the preview and a goal's words (docs/ios/port/05-utils-trackers.md
// §2.3.8 to §2.3.13; `src/utils/trackerForm.js`): a typed idea as a draft,
// "How it will look" as plain values, and a draft's goal in one line.

import Foundation

/// `shapeOf(draft)`: what a draft would save, as the goal editor and the
/// preview read it: stored shapes, figures scaled. A measured amount's `unit`
/// is its base one; `Figures.figureUnit` gives the owner's.
public struct DraftShape: Sendable, Hashable {
    public var substrate: Substrate?
    public var inputMethod: InputMethod?
    public var name: String
    public var unit: String
    public var scale: Int
    public var rating: RatingDef?
    /// A form's columns, or a game's round columns.
    public var fields: [FieldDef]
    public var rollups: [RollupDef]
    public var presets: [Preset]
    public var categories: [String]
    public var vocabulary: [String]
    public var milestones: [Milestone]
    public var connection: ConnectionConfig?
    /// What a counter's one tap adds.
    public var step: Double
    /// What a measured amount measures, and the owner's pin (D-24).
    public var dimension: String?
    public var unitOverride: String?
    /// `workout` for a workout, nil for everything else, with its sport.
    public var entryMode: String?
    public var sport: String?
    /// The tracker's own, which a goal counting from its start with no start
    /// of its own counts from (`GoalEngine.countFromDay`).
    public var createdAt: String?

    public init(substrate: Substrate? = nil, inputMethod: InputMethod? = nil, name: String = "", unit: String = "",
                scale: Int = 0, rating: RatingDef? = nil, fields: [FieldDef] = [], rollups: [RollupDef] = [],
                presets: [Preset] = [], categories: [String] = [], vocabulary: [String] = [],
                milestones: [Milestone] = [], connection: ConnectionConfig? = nil, step: Double = 1,
                dimension: String? = nil, unitOverride: String? = nil, entryMode: String? = nil, sport: String? = nil) {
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
        self.dimension = dimension
        self.unitOverride = unitOverride
        self.entryMode = entryMode
        self.sport = sport
    }

    /// The shape as a tracker's value, for the readers of one.
    public var value: JSONObject {
        var o: JSONObject = ["name": .string(name), "unit": .string(unit), "scale": .int(scale)]
        if let inputMethod { o["inputMethod"] = .string(inputMethod.rawValue) }
        if !fields.isEmpty { o["fields"] = .array(fields.map(\.json)) }
        if !rollups.isEmpty { o["rollups"] = .array(rollups.map(\.json)) }
        if !vocabulary.isEmpty { o["vocabulary"] = .array(vocabulary.map(JSONValue.string)) }
        if let connection { o["connection"] = connection.json }
        for (key, word) in [("dimension", dimension), ("unitOverride", unitOverride), ("entryMode", entryMode), ("sport", sport),
                            ("createdAt", createdAt)] {
            if let word { o[key] = .string(word) }
        }
        return o
    }

    /// The shape as a tracker with no address.
    var tracker: TrackerRef { Self.tracker(substrate, value) }

    static func tracker(_ substrate: Substrate?, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "", rkey: "", collection: substrate?.collection.nsid ?? "", value: value)
    }

    var isWorkout: Bool { Workout.isWorkout(workout) }
    var workout: WorkoutSubject { WorkoutSubject(substrate: substrate?.rawValue, holder: value) }

    /// The column a goal is on.
    func field(_ key: JSONValue?) -> FieldDef? { fields.first { Units.jsSame($0.raw["key"], key) } }
}

/// `previewModel(draft)`: the card a check-in will show, the row in the list
/// and the tile on the board, as plain values.
public struct PreviewModel: Sendable, Hashable {
    /// The check-in's card. Each kind fills in the parts it draws.
    public struct Card: Sendable, Hashable {
        public enum Kind: String, Sendable, Hashable {
            case yesno, count, amount, auto, rating, time, note, choice, form, game, project
        }

        public var kind: Kind
        /// The figure it opens on; nil for a card with none.
        public var value: String?
        public var unit = ""
        /// Quick picks, categories or words.
        public var picks: [String] = []
        /// A rating's answers, least to most.
        public var words: [String] = []
        /// A form's or a game's columns, or a project's next steps.
        public var rows: [String] = []
        /// The records an automatic one counts, "Bluesky posts".
        public var source = ""
    }

    public struct Row: Sendable, Hashable {
        public var subtitle: String
        /// The words on its one tap; "" for none.
        public var action: String
    }

    public struct BoardTile: Sendable, Hashable {
        public enum Chart: String, Sendable, Hashable { case bars, boxes, ring, line, quote, session, steps, none }

        public var value: String
        public var unit: String
        public var note: String?
        public var chart: Chart
        /// A ring's target, the day's.
        public var max: Double?
        public var steps: Int?
        public var done: Int?
    }

    public var name: String
    /// A label id, `grey` for none.
    public var color: String
    public var question: String
    public var card: Card
    public var row: Row
    public var tile: BoardTile
}

/// `autoPreviewTile(facts)`: the tile and the row of one that will log
/// itself, from its connection's preview.
public struct AutoPreviewTile: Sendable, Hashable {
    public var value: String
    public var unit: String
    public var note: String
    /// The last seven days; nil for one with nothing, or not counted.
    public var values: [Double?]
    public var subtitle: String
    public var summary: String
}

extension TrackerForm {
    // MARK: - Ideas (2.3.8)

    /// `norm(s)`: lower case, no accents, as UTF-16.
    private static func norm(_ s: String) -> [UInt16] {
        Array(s.lowercased().decomposedStringWithCompatibilityMapping.utf16.filter { !(0x300 ... 0x36F).contains($0) })
    }

    private static func contains(_ s: [UInt16], _ q: [UInt16]) -> Bool {
        s.count >= q.count && (0 ... s.count - q.count).contains { s[$0...].starts(with: q) }
    }

    /// `searchIdeas(query, presets, limit)`: presets matching a typed idea,
    /// best first: a name that starts with it, one with a word that does, one
    /// that contains it, then a match in the unit, the blurb, the categories
    /// or the words. Each name appears once.
    public static func searchIdeas(_ q: String, _ presets: [OnboardingPreset], limit: Int = 6) -> [OnboardingPreset] {
        let query = Array(JSText.trim(String(decoding: norm(q), as: UTF16.self)).utf16)
        if query.count < 2 { return [] }
        func isWordUnit(_ u: UInt16) -> Bool { (0x30 ... 0x39).contains(u) || (0x61 ... 0x7A).contains(u) }
        var seen: Set<[UInt16]> = []
        var scored: [(preset: OnboardingPreset, score: Int)] = []
        for p in presets where !p.name.isEmpty {
            let name = norm(p.name)
            if seen.contains(name) { continue }
            let score: Int
            if name.starts(with: query) {
                score = 4
            } else if name.split(whereSeparator: { !isWordUnit($0) }).contains(where: { $0.starts(with: query) }) {
                score = 3
            } else if contains(name, query) {
                score = 2
            } else {
                let lists = ["categories", "vocabulary"].flatMap { p.raw[$0]?.arrayValue ?? [] }
                let rest = (["unit", "blurb", "description"].map { p.raw[$0] } + lists).filter { jsTruthy($0) }.map { jsString($0) }
                score = contains(norm(rest.joined(separator: " ")), query) ? 1 : 0
            }
            if score == 0 { continue }
            seen.insert(name)
            scored.append((p, score))
        }
        return scored.stableSorted { a, b in
            if a.score != b.score { return a.score > b.score }
            let lengths = (a.preset.name.utf16.count, b.preset.name.utf16.count)
            return lengths.0 != lengths.1 ? lengths.0 < lengths.1 : jsLocaleCompare(a.preset.name, b.preset.name) < 0
        }.prefix(limit).map(\.preset)
    }

    /// `draftFromIdea(preset, { now })`: an idea as a draft to carry on from.
    public static func draftFromIdea(_ p: OnboardingPreset?, now: Date, viewer: UnitsViewer, cal: JSCalendar) -> TrackerDraft? {
        Drafts.draftFromPreset(p, now: now, system: viewer.system, cal: cal).map(seedConfig)
    }

    /// `ideaWords(preset)`: "An amount · km": what an idea is, with the unit
    /// its owner will type, never a base one.
    public static func ideaWords(_ p: OnboardingPreset, viewer: UnitsViewer) -> String {
        guard let d = Drafts.draftFromPreset(p, now: noTime, system: viewer.system, cal: noZone) else { return "" }
        let kind = kindOf(d).flatMap(Self.kind)?.title ?? ""
        let unit = draftMeasure(d, system: viewer.system)?.unit ?? JSText.trim(d.config.unit ?? "")
        return unit.isEmpty ? kind : "\(kind) · \(unit)"
    }

    /// `ideaLine(preset, { now, kind })`: what an idea will be, in a line
    /// (D-60): its kind and its goal, "A count · 8 times a day", "A workout ·
    /// 120 km in all by 31 Dec", "Kept in Bookhive · 24 books from 1 Jan to
    /// 31 Dec" (Books and Films say where they are kept: their records are
    /// public there whatever else is picked). With no goal it is `ideaWords`
    /// ("An amount · kg", "Notes"). `kind: false` leaves the kind out, under a
    /// heading that names it: "8 times a day", and "" with no goal, where the
    /// row says what the idea is for instead (its `blurb`). `now` dates a goal
    /// for the year.
    public static func ideaLine(_ p: OnboardingPreset?, now: Date, kind: Bool = true, viewer: UnitsViewer, cal: JSCalendar,
                                locale: Locale) -> String {
        guard let p, let d = Drafts.draftFromPreset(p, now: now, system: viewer.system, cal: cal) else { return "" }
        let goal = d.goal.map {
            goalLine(for: $0, shape: shapeOf(d, system: viewer.system), viewer: viewer, now: now, cal: cal, locale: locale)
        } ?? ""
        if goal.isEmpty { return kind ? ideaWords(p, viewer: viewer) : "" }
        guard kind else { return goal }
        let def = kindOf(d).flatMap(Self.kind)
        let lead = def.map { $0.library == nil ? $0.title : $0.sub } ?? ""
        return lead.isEmpty ? goal : "\(lead) · \(goal)"
    }

    /// Which of New tracker's kinds a catalogue preset is, without building it.
    private static func presetKind(_ p: OnboardingPreset) -> KindID? {
        let input = p.raw["inputMethod"]?.stringValue
        switch p.substrate {
        case .number:
            if let connection = p.raw["connection"], jsTruthy(connection) {
                return Library.libraryOf(substrate: "number", connection: connection).flatMap { KindID(rawValue: $0.rawValue) } ?? .auto
            }
            return input == "toggle" ? .yesno : input == "counter" ? .count : input == "rating" ? .rating : .amount
        case .time: return .time
        case .list: return .notes
        case .dataset: return Units.isString(p.raw["entryMode"], "workout") ? .workout : .form
        case .project: return .project
        case .game: return .game
        }
    }

    /// `IDEAS_SHOWN`: how many of a kind's ideas New tracker lists before
    /// "Show n more".
    public static let ideasShown = 5

    /// `ideasForKind(kindId, presets)`: the catalogue's ideas of a kind
    /// (D-60), for New tracker to list under the kind picked: `presets`
    /// (`OnboardingPresets.searchPresets`) of that kind, in the catalogue's
    /// order, each name once. None for a kind that lists none: a workout asks
    /// its sport, and Books and Films are one tracker each.
    public static func ideasForKind(_ kind: KindID?, _ presets: [OnboardingPreset]) -> [OnboardingPreset] {
        guard let kind, kind != .workout, kind != .books, kind != .films else { return [] }
        var seen: Set<[UInt16]> = []
        return presets.filter { p in
            guard !p.name.isEmpty, presetKind(p) == kind else { return false }
            return seen.insert(norm(p.name)).inserted
        }
    }

    /// `kindIdeasTitle(kindId)`: "Ideas for a count": the heading over a
    /// kind's ideas.
    public static func kindIdeasTitle(_ kind: KindID?) -> String {
        guard let kind, let def = Self.kind(kind) else { return "Ideas" }
        if kind == .auto { return "Ideas that log themselves" }
        // The title's first word in lower case, where it is an article or
        // the whole of a name ("A count", "Yes or no", "Time spent", "Notes").
        let title = def.title
        for word in ["An", "A", "Yes", "Time", "Notes"] where title.hasPrefix(word) {
            let rest = title.dropFirst(word.count)
            if rest.isEmpty || rest.hasPrefix(" ") { return "Ideas for \(word.lowercased())\(rest)" }
        }
        return "Ideas for \(title)"
    }

    /// `moreIdeasWords(n)`: "Show 12 more": the button under a kind's first
    /// ideas.
    public static func moreIdeasWords(_ n: Int) -> String { "Show \(n) more" }

    // MARK: - The shape and the question (2.3.9)

    /// `shapeOf(draft)`. A connection's stamp and a project's days aren't part
    /// of a shape, so it needs no clock; `system` decides an amount's pin.
    public static func shapeOf(_ d: TrackerDraft, system: UnitSystem) -> DraftShape {
        guard let substrate = d.substrate else { return DraftShape() }
        let v = Drafts.buildFields(d, now: noTime, system: system, cal: noZone)
        func objects(_ key: String) -> [JSONValue]? { v[key]?.arrayValue }
        func words(_ key: String) -> [String] { (objects(key) ?? []).compactMap(\.stringValue) }
        let workout = Units.isString(v["entryMode"], "workout")
        var connection = v["connection"].flatMap(ConnectionConfig.init(json:))
        connection?.connectedAt = nil
        return DraftShape(
            substrate: substrate,
            inputMethod: substrate == .dataset ? .form : d.inputMethod,
            name: v["name"]?.stringValue ?? "",
            unit: v["unit"]?.stringValue ?? "",
            scale: v["scale"]?.intValue ?? 0,
            rating: v["rating"].flatMap(RatingDef.init(json:))
                ?? (d.inputMethod == .rating ? RatingDef(raw: ["min": 1, "max": 5]) : nil),
            fields: (objects("fields") ?? objects("roundFields") ?? []).compactMap(FieldDef.init(json:)),
            rollups: (objects("rollups") ?? []).compactMap(RollupDef.init(json:)),
            presets: (objects("presets") ?? []).compactMap(Preset.init(json:)),
            categories: words("categories"),
            vocabulary: words("vocabulary"),
            milestones: (objects("milestones") ?? []).compactMap(Milestone.init(json:)),
            connection: connection,
            step: v["entry"]?.objectValue?["step"]?.doubleValue ?? 1,
            dimension: v["dimension"]?.stringValue,
            unitOverride: v["unitOverride"]?.stringValue,
            entryMode: workout ? "workout" : nil,
            sport: workout ? v["sport"]?.stringValue : nil)
    }

    /// `questionFor(shape)`: what a check-in asks when the tracker has no
    /// question of its own, in the card's own words (`CheckinFlow.question`).
    public static func questionFor(_ s: DraftShape, viewer: UnitsViewer) -> String {
        let name = JSText.trim(s.name)
        var value: JSONObject = ["name": .string(name.isEmpty ? "It" : name)]
        // A measured amount asks in its owner's unit ("How many km today?").
        value["unit"] = .string(Figures.figureUnit(FigureHolder(uri: nil, value: s.value), FigureOpts(owner: true), viewer: viewer))
        value["inputMethod"] = s.inputMethod.map { .string($0.rawValue) }
        value["vocabulary"] = .array(s.vocabulary.map(JSONValue.string))
        if s.entryMode == "workout" {
            value["entryMode"] = "workout"
            value["sport"] = s.sport.map(JSONValue.string)
        }
        return CheckinFlow.question(DraftShape.tracker(s.substrate, value), viewer: viewer)
    }

    /// `workoutDistanceUnit(shape)`: a workout's distance unit as its owner
    /// reads it, whether or not that column is on.
    private static func workoutDistanceUnit(_ s: DraftShape, viewer: UnitsViewer) -> String {
        var fields = s.fields.map(\.raw)
        if !fields.contains(where: { Units.isString($0["key"], "distance") }),
           let distance = Workout.workoutField("distance", Workout.sportEntry(s.sport)) { fields.append(distance) }
        var value: JSONObject = ["entryMode": "workout", "fields": .array(fields.map(JSONValue.object))]
        value["sport"] = s.sport.map(JSONValue.string)
        return Figures.figureUnit(FigureHolder(uri: nil, value: value), FigureOpts(field: .column("distance"), owner: true),
                                  viewer: viewer)
    }

    // MARK: - How it will look (2.3.10)

    /// `previewModel(draft, { subtitle })`.
    public static func previewModel(_ d: TrackerDraft, subtitle: String = "No goal yet", viewer: UnitsViewer,
                                    locale: Locale) -> PreviewModel {
        typealias Card = PreviewModel.Card
        typealias Tile = PreviewModel.BoardTile
        var s = shapeOf(d, system: viewer.system)
        if s.name.isEmpty { s.name = "Your tracker" }
        let prompt = JSText.trim(d.prompt)
        let holder = FigureHolder(uri: nil, value: s.value), owner = FigureOpts(owner: true)
        let unit = Figures.figureUnit(holder, owner, viewer: viewer)
        // A pick the owner named reads its name, as the real card does.
        func pickWords() -> [String] {
            s.presets.prefix(2).map { p in
                if let name = Figures.pickName(holder, label: p.raw["label"], owner) { return name }
                let value = fromStored(FigureHelpers.pickReading(holder, p.raw, owner, viewer: viewer), scale: s.scale)
                return Figures.measuredFigure(holder, value, FigureOpts(owner: true, trim: true), viewer: viewer)
                    ?? "\(JSFormat.formatNum(value, locale: locale))\(unit.isEmpty ? "" : " \(unit)")"
            }
        }
        func over(_ span: String) -> String { unit.isEmpty ? span : "\(unit) \(span)" }

        var card = Card(kind: .yesno), action = "Log"
        var tile = Tile(value: "0", unit: "this week", chart: .bars)
        let kind = kindOf(d)
        switch kind {
        case .yesno?:
            action = "Done"
            tile = Tile(value: "0", unit: "day streak", chart: .boxes)
        case .count?:
            card = Card(kind: .count, value: "0", unit: unit, picks: pickWords())
            action = "+\(JSFormat.formatNum(s.step, locale: locale))"
            // The board's rule: a ring against the day's target when the goal
            // sets one, else the week's bars.
            var value: JSONObject = ["inputMethod": "counter", "scale": .int(s.scale)]
            if let goal = d.goal, jsTruthy(goal.raw["type"]) { value["goal"] = goal.json }
            tile = Tile(value: "0", unit: over("today"), chart: .bars)
            if let target = Kept.paceFor(DraftShape.tracker(.number, value)), target != 0, !target.isNaN {
                tile.chart = .ring
                tile.max = jsRound(target * 10) / 10
            }
        case .amount?:
            let places = Figures.isMeasured(holder) ? Figures.figureDecimals(holder, owner, viewer: viewer) : Scale.clamp(s.scale)
            let open = JSFormat.formatFixed(0, places, locale: viewer.locale)
            card = Card(kind: .amount, value: open, unit: unit, picks: pickWords())
            tile = Tile(value: open, unit: over("this week"), chart: .bars)
        case .auto?, .books?, .films?:
            let collection = s.connection?.raw["collection"]?.stringValue ?? ""
            card = Card(kind: .auto, source: collection.isEmpty ? "" : ConnectionForm.sourceOf(connection: s.connection?.raw).name)
            // A library is logged through its sheet; its tile is the year's
            // count, no chart. One that counts records has nothing to show
            // until it is made and has read them.
            action = kind == .books ? "Add" : kind == .films ? "Log" : ""
            tile = Tile(value: "", unit: "", note: "Fills in once it’s made", chart: kind == .auto ? .bars : .none)
        case .rating?:
            let low = s.rating.map { rating in Units.isNullish(rating.raw["min"]) ? 1 : jsNumber(rating.raw["min"]) } ?? 1
            let high = s.rating.map { rating in Units.isNullish(rating.raw["max"]) ? 5 : jsNumber(rating.raw["max"]) } ?? 5
            let labels = s.rating?.raw["labels"]?.arrayValue ?? []
            var words: [String] = []
            var n = low
            while n <= high, words.count < 10 {
                let label = labels.indices.contains(words.count) ? labels[words.count] : .null
                words.append(jsTruthy(label) ? jsString(label) : jsNumberString(n))
                n += 1
            }
            card = Card(kind: .rating, words: words)
            action = "Rate"
            tile = Tile(value: "–", unit: "this week", chart: .line)
        case .time?:
            card = Card(kind: .time, value: "0:00", picks: Array(s.categories.prefix(2)))
            action = "Start"
            tile = Tile(value: "0m", unit: "this week", chart: .bars)
        case .notes?:
            card = d.inputMethod == .choice ? Card(kind: .choice, picks: Array(s.vocabulary.prefix(3))) : Card(kind: .note)
            tile = Tile(value: "", unit: "Nothing written yet", chart: .quote)
        case .form?:
            card = Card(kind: .form, rows: s.fields.prefix(4).map { $0.label ?? "" })
            tile = Tile(value: "0", unit: "this week", chart: .session)
        case .workout?:
            // Its columns in the order every screen draws them; the board
            // reads the week's distance in the sport's units.
            card = Card(kind: .form, rows: Workout.orderedColumns(s.workout).prefix(4).map { $0["label"]?.stringValue ?? "" })
            tile = Tile(value: "0", unit: "\(workoutDistanceUnit(s, viewer: viewer)) this week", chart: .bars)
        case .game?:
            card = Card(kind: .game, rows: s.fields.prefix(3).map { $0.label ?? "" })
            action = "Open"
            tile = Tile(value: "0", unit: "played", chart: .none)
        case .project?:
            let steps = namedSteps(d), done = steps.filter(\.done).count
            // What is next, not the first three: done steps are behind you.
            card = Card(kind: .project, rows: steps.filter { !$0.done }.prefix(3).map(\.title))
            action = "Open"
            // No steps yet: the board's own empty tile, never "0 of 0".
            tile = steps.isEmpty ? Tile(value: "", unit: "", note: "No steps yet", chart: .none)
                : Tile(value: "\(done)", unit: "of \(steps.count) steps", chart: .steps, steps: steps.count, done: done)
        case .health?, nil:
            break
        }
        // Apple Health fills it in; only a workout is logged by hand too.
        if let preset = healthPreset(d), preset.sport == nil { action = "" }
        return PreviewModel(name: s.name, color: TrackerLabels.labelOf(d.color)?.rawValue ?? "grey",
                            question: prompt.isEmpty ? questionFor(s, viewer: viewer) : prompt,
                            card: card, row: .init(subtitle: subtitle, action: action), tile: tile)
    }

    /// `autoPreviewTile(facts, { connection, unit, importPast })`: today's
    /// figure, the last seven days, and the row's line ("2 posts today ·
    /// automatic"). Without an import it starts counting today, so only
    /// today's bar is drawn and the note says so. nil with nothing to count.
    public static func autoPreviewTile(_ f: PreviewFacts?, connection: ConnectionConfig?, unit: String = "",
                                       importPast: Bool = false, locale: Locale) -> AutoPreviewTile? {
        guard let f, f.records != 0, f.days != 0 else { return nil }
        let metric = connection?.raw["metric"], source = ConnectionForm.sourceOf(connection?.raw["collection"]?.stringValue)
        let counts = !jsTruthy(metric) || Units.isString(metric, "count")
        func words(_ n: Double) -> String {
            counts ? ConnectionForm.recordsWords(n, source, locale: locale)
                : "\(JSFormat.formatNum(n, locale: locale))\(unit.isEmpty ? "" : " \(unit)")"
        }
        let today = f.today ?? 0
        let values = f.last7.enumerated().map { importPast || $0.offset == f.last7.count - 1 ? $0.element : nil }
        let week = values.reduce(0) { $0 + ($1 ?? 0) }
        let todayWords = words(today)
        let value = JSFormat.formatNum(today, locale: locale)
        return AutoPreviewTile(
            value: value, unit: JSText.trim(String(todayWords.dropFirst(value.count))),
            note: importPast ? "Today. \(words(week)) in the last 7 days" : "Today, its first day", values: values,
            subtitle: "\(todayWords) today · automatic",
            summary: importPast ? "\(todayWords) today, \(words(week)) in the last 7 days" : "\(todayWords) today")
    }

    /// `draftSteps(draft)`: the draft's own named steps, which keep what
    /// serializing drops (that they are done).
    private static func namedSteps(_ d: TrackerDraft) -> [(title: String, done: Bool)] {
        (d.config.milestones ?? []).compactMap { step in
            let title = JSText.trim(step.title)
            return title.isEmpty ? nil : (title, step.done ?? false)
        }
    }

    /// `projectStepsWords(draft)`: a project's line in the list, since its goal
    /// is its steps: "9 steps", "5 of 9 steps done", "No steps yet".
    public static func projectStepsWords(_ d: TrackerDraft) -> String {
        let steps = namedSteps(d), done = steps.filter(\.done).count
        if steps.isEmpty { return "No steps yet" }
        if done > 0 { return "\(done) of \(steps.count) steps done" }
        return "\(steps.count) \(steps.count == 1 ? "step" : "steps")"
    }

    // MARK: - A goal in one line (2.3.12)

    private static let periodWords = [
        "day": "a day", "week": "a week", "month": "a month", "year": "a year",
        "daily": "a day", "weekly": "a week", "monthly": "a month", "yearly": "a year",
    ]

    private static func per(_ period: JSONValue?) -> String? { period?.stringValue.flatMap { periodWords[$0] } }

    /// `goalLineFor(goal, shape)`: a goal as its card and the step list say
    /// it: "Every day", "20 km a week, in total", "8 hrs a day on average",
    /// "7 to 9 hrs", "Under 2 a day", "24 books in all by Dec 31"; "" without
    /// one. Measured figures read in the owner's unit, a workout's moving time
    /// as a time.
    public static func goalLine(for goal: Goal?, shape: DraftShape = .init(), viewer: UnitsViewer, now: Date,
                                cal: JSCalendar, locale: Locale) -> String {
        guard let goal, jsTruthy(goal.raw["type"]) else { return "" }
        let g = goal.raw
        let onColumn = Units.isString(g["basis"], "field"), onTotal = Units.isString(g["basis"], "rollup")
        let time = shape.substrate == .time, dataset = shape.substrate == .dataset
        let value = shape.value
        let scale = dataset ? GoalText.goalScaleOf(TrackerValue(raw: value), goal)
            : Units.isString(g["basis"], "count") ? 0 : shape.scale
        let column = onColumn ? shape.field(g["key"]) : nil
        let unit = time ? "" : dataset && onColumn ? column?.unit ?? "" : shape.unit
        let moving = onColumn && shape.isWorkout && Workout.isMovingField(shape.workout, column?.raw)
        let measures = shape.substrate == .number || dataset && (onColumn || onTotal)
        // A goal on a total reads the totals alone, never a sport's units.
        let holder = FigureHolder(uri: nil, value: onTotal && dataset ? ["rollups": .array(shape.rollups.map(\.json))] : value)

        func measured(_ raw: JSONValue, bare: Bool) -> String? {
            guard measures else { return nil }
            return FigureHelpers.goalFigure(holder, goal: g, raw: raw, FigureOpts(owner: true, trim: true, bare: bare), viewer: viewer)
        }
        func bare(_ raw: JSONValue) -> String {
            let n = Analytics.numberOr0(raw)
            if time || moving { return DurationText.formatDurationPadded(max(0, jsRound(n))) }
            return measured(raw, bare: true) ?? JSFormat.formatNum(jsRound(fromStored(n, scale: scale) * 1000) / 1000, locale: locale)
        }
        func figure(_ raw: JSONValue) -> String {
            if moving { return bare(raw) }
            if let said = measured(raw, bare: false) { return said }
            // One of what a source counts reads singular ("1 post a week").
            let word = shape.connection == nil ? unit : Connections.unitFor(shape.tracker, fromStored(Analytics.numberOr0(raw), scale: scale))
            return word.isEmpty ? bare(raw) : "\(bare(raw)) \(word)"
        }
        func end(_ key: String) -> JSONValue { g[key].flatMap { $0.isNull ? nil : $0 } ?? 0 }

        let cadence = g["cadence"]?.objectValue
        let each = jsTruthy(cadence?["frequency"]) ? per(cadence?["frequency"]) ?? "a day" : "a day"
        if Units.isString(g["type"], "streak") {
            let read = Analytics.numberOr0(cadence?["timesPerPeriod"]), times = read == 0 ? 1 : read
            return times > 1 ? "\(jsNumberString(times)) times \(each)" : "Every \(each.dropFirst(2))"
        }
        if Units.isString(g["type"], "range") { return "\(bare(end("min"))) to \(figure(end("max")))" }
        if Units.isString(g["type"], "limit") {
            // A cap of 0 is breaking a habit: never "Under 0 a day".
            return Analytics.numberOr0(g["targetValue"]) == 0 ? "Not once \(each)" : "Under \(figure(end("targetValue"))) \(each)"
        }

        // A reach: one that builds over time ends with when it runs (D-30).
        let counts = Units.isString(g["basis"], "count") || shape.substrate == .list || shape.substrate == .game
        let adds = jsTruthy(g["aggregation"]) ? jsString(g["aggregation"]) : nil
        let words = GoalText(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: viewer)
        let span = words.goalSpan(shape.tracker, goal, agg: counts ? "sum" : adds ?? "latest", now: now)
        // Counting from its start, "in all" goes: "24 books from Jan 1 to Dec 31".
        let from = GoalEngine(cal: cal, viewer: viewer).countFromDay(goal, agg: counts ? "sum" : adds, tracker: shape.tracker)
        let counted = !span.isEmpty && !GoalPace.dayText(from, now: now, cal: cal, locale: locale).isEmpty
        let all = counted ? "" : " in all"

        /// `reachLine`: its words before the date.
        func reach() -> String {
            if counts {
                let n = max(0, Analytics.numberOr0(g["targetValue"]).rounded(.down))
                if shape.isWorkout { return "\(Workout.countWords(n, Workout.sportEntry(shape.sport), locale: locale))\(all)" }
                return "\(GoalText.countText(n, shape.tracker, locale: locale))\(all)"
            }
            let target = figure(end("targetValue"))
            if adds == "mean" { return "\(target) a day on average" }
            if adds == "latest" {
                // A count's reading is the day's own ("8 glasses a day"); a
                // measurement's just the latest one, which a date replaces.
                if let per = per(g["period"]) ?? per(cadence?["frequency"]) ?? (shape.inputMethod == .counter ? "a day" : nil) {
                    return "\(target) \(per)"
                }
                return span.isEmpty ? "\(target), the latest one" : target
            }
            return per(g["period"]).map { "\(target) \($0), in total" } ?? "\(target)\(all)"
        }
        return span.isEmpty ? reach() : "\(reach()) \(span)"
    }

    /// `defaultGoal(type, shape)`: the goal a kind starts on when it is
    /// picked, so a fresh Reach reads 10 km, not 0: a measured amount's in its
    /// owner's unit. nil where the goal form starts it itself.
    public static func defaultGoal(_ type: GoalType, shape: DraftShape = .init(), viewer: UnitsViewer) -> Goal? {
        let number = shape.substrate == .number, dataset = shape.substrate == .dataset
        let isRating = number && shape.inputMethod == .rating
        let counter = shape.inputMethod == .counter, toggle = shape.inputMethod == .toggle
        let holder = FigureHolder(uri: nil, value: shape.value)
        func real(_ n: Double) -> JSONValue {
            let record = number && Figures.isMeasured(holder)
                ? Figures.displayToRecord(holder, n, FigureOpts(owner: true), viewer: viewer) ?? n : n
            return toStored(record, scale: number ? shape.scale : 0).map(JSONValue.int) ?? .null
        }
        func reach(_ target: JSONValue, _ period: String) -> Goal {
            Goal(raw: ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": target,
                       "period": .string(period), "scope": "current"])
        }
        func limit(_ target: JSONValue) -> Goal {
            Goal(raw: ["type": "limit", "targetValue": target, "direction": "decrease", "cadence": ["frequency": "daily"]])
        }
        switch type {
        case .streak:
            return Goal(raw: ["type": "streak",
                              "cadence": ["frequency": dataset || shape.substrate == .game ? "weekly" : "daily"]])
        case .reach:
            if shape.substrate == .list || shape.substrate == .game {
                return Goal(raw: ["type": "reach", "basis": "count", "targetValue": 10])
            }
            if shape.substrate == .time { return reach(.int(5 * 3600), "week") }
            if isRating { return nil }
            if toggle { return reach(5, "week") }
            if dataset {
                // A workout with a distance: a weekly one in its owner's units.
                guard shape.isWorkout, shape.field("distance") != nil else { return nil }
                return Goal(raw: Workout.weeklyDistanceGoal(Workout.sportEntry(shape.sport), system: viewer.system))
            }
            return reach(real(counter ? 8 : 10), counter ? "day" : "week")
        case .range:
            return isRating || dataset ? nil : Goal(raw: ["type": "range", "min": real(1), "max": real(10)])
        case .limit:
            if shape.substrate == .time { return limit(3600) }
            return isRating || dataset ? nil : limit(real(toggle ? 0 : 2))
        }
    }
}
