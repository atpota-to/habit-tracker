// The tracker form (docs/ios/port/05-utils-trackers.md §2.3, §3.3; vectors
// §5.3; `src/utils/trackerForm.js`): New tracker and a tracker's settings, as
// plain functions over a `TrackerDraft`. This file holds the types, the
// kinds, the steps and what stops each; its extensions hold a workout's sport
// and columns (`TrackerForm+Workout`), precision and measures
// (`+Measures`), a form's columns and totals (`+Columns`), who can see a
// column and a workout's routes (`+Privacy`), the ideas, the preview and the
// goal's words (`+Preview`), and a stored tracker as a draft with its locks
// and its patch (`+Settings`). Which folders are areas, and whether a tracker
// may join one, are `Areas`' rules.

import Foundation

/// What New tracker makes: `KINDS` in order, then `AUTO_KIND` (From another
/// app) and the app's own From Apple Health (25 §3.2). It rides New tracker's
/// route (`?kind=auto`, `books`, `films`, `health`; 00 §3.14), so it is
/// `Codable` here.
public enum KindID: String, Sendable, Hashable, Codable, CaseIterable {
    case yesno, count, amount, rating, time, notes, form, workout, project, game, books, films, auto
    case health
}

/// `STEPS`: New tracker's steps, in order. The one-page form (`ONE_PAGE`,
/// `all`) is no step.
public enum FormStep: String, Sendable, CaseIterable {
    case kind, details, goal, who

    /// Its path under `/trackers/new`, "" for the first.
    public var path: String { self == .kind ? "" : rawValue }

    /// The step list's name for it.
    public var title: String {
        switch self {
        case .kind: "What kind"
        case .details: "Details"
        case .goal: "Goal"
        case .who: "When and who"
        }
    }

    /// The step list's note under it, "" for none.
    public var hint: String {
        switch self {
        case .kind, .details: ""
        case .goal: "Optional"
        case .who: "Check-in and sharing"
        }
    }
}

/// What one of Who can see it's three choices is called, and what it means for
/// a tracker. (A form column's choice is 08's `VisibilityChoice`; C-143.)
public struct TrackerVisibilityWords: Sendable, Hashable {
    public var title: String
    public var description: String

    public static let `public` = TrackerVisibilityWords(
        title: "Public",
        description: "On your profile and in the feed. Like a Bluesky post, anyone can read it.")
    public static let unlisted = TrackerVisibilityWords(
        title: "Off your profile",
        description: "Kept out of the feed and off your profile. Still public data, like an unlisted link.")
    /// The web's own words, its straight apostrophe too.
    public static let space = TrackerVisibilityWords(
        title: "A private space",
        description: "Only you, or a group or circle you pick. It can't be moved out later.")

    /// `VISIBILITY_MEANS`: what the first two mean, said once over a list of
    /// trackers (first run's last step, New area).
    public static let means = "Public puts it on your profile, like a Bluesky post. "
        + "Off your profile keeps it out of the feed here, but it’s still public data, like an unlisted link."
}

/// One kind New tracker offers, in its words. The substrate and the input
/// method stay behind them.
public struct KindDef: Sendable, Hashable, Identifiable {
    public var id: KindID
    public var title: String
    public var sub: String
    /// A glyph's name.
    public var icon: String
    /// The tile a pick applies; nil for a library and From another app.
    public var presetId: String?
    /// The app a library's records are kept in.
    public var library: LibraryID?

    public init(id: KindID, title: String, sub: String, icon: String, presetId: String? = nil,
                library: LibraryID? = nil) {
        self.id = id
        self.title = title
        self.sub = sub
        self.icon = icon
        self.presetId = presetId
        self.library = library
    }
}

/// `NOTE_STYLES`: how a list is written, by its input method.
public enum NoteStyle: String, Sendable, Hashable, CaseIterable {
    case note, composer, choice

    public var label: String {
        switch self {
        case .note: "A line"
        case .composer: "A page"
        case .choice: "Pick a word"
        }
    }
}

/// One of `NUMBER_INPUTS`: how a number is logged, in a settings row's words.
public struct NumberInputDef: Sendable, Hashable, Identifiable {
    public var value: InputMethod
    public var label: String
    public var id: InputMethod { value }

    public init(value: InputMethod, label: String) {
        self.value = value
        self.label = label
    }
}

/// How precise an amount is, by the decimals it keeps: "5", "5.2", "5.25".
public struct PrecisionOption: Sendable, Hashable, Identifiable {
    public var value: Int
    public var label: String
    public var id: Int { value }

    public init(value: Int, label: String) {
        self.value = value
        self.label = label
    }
}

/// The kind of space a tracker is in, for its areas (D-27).
public enum AreaSpaceKind: String, Sendable, Hashable { case personal, group }

/// Where New tracker's draft goes, for the areas it can join: the public
/// repo, the personal space, a group's, or a space of unknown kind.
public enum DraftSpace: Sendable, Hashable { case none, personal, group, unknown }

/// `trackerForm.js`: New tracker's and settings' rules over a draft.
public enum TrackerForm {
    /// `VISIBILITY`, by the draft's `public`, `unlisted` or `space`.
    public static let visibility: [String: TrackerVisibilityWords] = [
        "public": .public, "unlisted": .unlisted, "space": .space,
    ]

    /// `routeTrimWords(system)`: what a public route has cut off each end, in
    /// the reader's units: "500 m", or "0.3 mi". One place at most, rounded
    /// down, so the words never say more is cut than is.
    public static func routeTrimWords(system: UnitSystem, locale: Locale) -> String {
        let unit: MeasureUnit = system == .imperial ? .mi : .m
        let real = Units.toDisplay(Double(WorkoutRoute.trimMetres), unit.rawValue) ?? 0
        let shown = (real * 10 + 1e-9).rounded(.down) / 10
        return "\(Units.formatNumberIn(shown, unit.rawValue, trim: true, locale: locale)) \(unit.rawValue)"
    }

    /// `routePublicWords(system)`: what Public means for a route, which the
    /// choice itself can't show.
    public static func routePublicWords(system: UnitSystem, locale: Locale) -> String {
        "Routes are public for good once saved. The first and last \(routeTrimWords(system: system, locale: locale)) are cut off before saving."
    }

    /// `ROUTE_PRIVATE_WORDS`: what A private space means for a route (the card
    /// adds `SpaceCopy.notEncrypted`).
    public static let routePrivateWords = "Kept in your private space."

    /// `ROUTES_UNAVAILABLE_NOTE`: under Routes kept in a private space where
    /// spaces don't work.
    public static let routesUnavailableNote =
        "Private spaces aren’t available here, so no route is saved on this device."

    // MARK: - The kinds (2.3.1)

    /// `KINDS`, in the grid's order. A workout (D-28) is a form with a mode and
    /// a sport, picked in step 1; Books and Films (D-31) are kept in another
    /// app.
    public static let kinds: [KindDef] = [
        KindDef(id: .yesno, title: "Yes or no", sub: "Meditation, vitamins", icon: "yesNo", presetId: "yesno"),
        KindDef(id: .count, title: "A count", sub: "Glasses of water, coffees", icon: "count", presetId: "counter"),
        KindDef(id: .amount, title: "An amount", sub: "Weight, steps, savings", icon: "amount", presetId: "measurement"),
        KindDef(id: .rating, title: "A rating", sub: "Mood, energy", icon: "rating", presetId: "rating"),
        KindDef(id: .time, title: "Time spent", sub: "Reading, practice, focus", icon: "time", presetId: "stopwatch"),
        KindDef(id: .notes, title: "Notes", sub: "A journal, a garden log", icon: "notes", presetId: "note"),
        KindDef(id: .form, title: "A form", sub: "Lifts, wines, places", icon: "form", presetId: "multifield"),
        KindDef(id: .workout, title: "A workout", sub: "Runs, rides, swims", icon: "run", presetId: "workout"),
        KindDef(id: .project, title: "A project", sub: "Steps to a finish line", icon: "project", presetId: "project"),
        KindDef(id: .game, title: "A game", sub: "Darts, tennis, golf", icon: "trophy", presetId: "game"),
        KindDef(id: .books, title: "Books", sub: "Kept in Bookhive", icon: "book", library: .books),
        KindDef(id: .films, title: "Films", sub: "Kept in Popfeed", icon: "film", library: .films),
    ]

    /// `AUTO_KIND`: a number that counts records from another app.
    public static let autoKind = KindDef(id: .auto, title: "From another app",
                                         sub: "Logs itself from Bluesky posts or teal.fm plays", icon: "plug")

    /// `kindById(id)`: a kind, From another app included; nil for any other id.
    public static func kind(byId id: String) -> KindDef? {
        KindID(rawValue: id).flatMap(kind)
    }

    static func kind(_ id: KindID) -> KindDef? {
        switch id {
        case .auto: autoKind
        case .health: healthKind
        default: kinds.first { $0.id == id }
        }
    }

    /// `kindOf(draft)`: which kind a draft is; nil before one is picked. A
    /// library by its connection, a workout by its mode.
    public static func kindOf(_ d: TrackerDraft) -> KindID? {
        switch d.substrate {
        case .number?:
            if let connection = d.connection {
                // One built by hand stays in From another app's form, whatever
                // it comes to count.
                if d.connectionByHand { return .auto }
                return library(d.substrate, connection).flatMap { KindID(rawValue: $0.rawValue) } ?? .auto
            }
            return switch d.inputMethod {
            case .toggle?: .yesno
            case .counter?: .count
            case .rating?: .rating
            default: .amount
            }
        case .time?: return .time
        case .list?: return .notes
        case .dataset?: return d.config.entryMode == "workout" ? .workout : .form
        case .project?: return .project
        case .game?: return .game
        case nil: return nil
        }
    }

    /// Does it count what Books or Films would, however it was set up? Once
    /// made, it is one.
    static func isLibrary(_ d: TrackerDraft) -> Bool { library(d.substrate, d.connection) != nil }

    private static func library(_ substrate: Substrate?, _ connection: ConnectionConfig?) -> LibraryID? {
        Library.libraryOf(substrate: substrate?.rawValue, connection: connection?.json)
    }

    /// `logsItself(kind)`: is it a kind that counts another app's records?
    /// (`Connections.logsItself` is the stored tracker's question.)
    public static func logsItself(kind: KindID?) -> Bool {
        kind == .auto || kind == .books || kind == .films
    }

    /// `pickKind(draft, id)`: the kind already picked keeps the draft, so
    /// going back to step 1 loses nothing; another one starts the kind's own
    /// settings afresh, with no goal and no connection, and keeps the name,
    /// the colour and the question. `.health` waits for what it reads
    /// (`pickHealth`), and nothing it settled stays with another kind.
    public static func pickKind(_ d0: TrackerDraft, _ id: KindID, viewer: UnitsViewer) -> TrackerDraft {
        let was = pickedKind(d0)
        if was == id { return d0 }
        // A sport's or a library's own emoji goes with it; one the person
        // picked stays (D-37).
        var from = d0
        if kindOf(d0) == .workout || isLibrary(d0) { from.icon = seededIcon(d0, "") }
        if id == .health { return startHealth(from) }
        var d = was == .health ? kept(from) : from
        // A workout's metrics are its sport's: another kind drops them.
        if was == .workout { d.metrics = nil }
        switch id {
        case .workout:
            // Its sport is asked next (`pickSport`), so no columns yet.
            guard let form = Drafts.preset(for: .dataset, .form) else { return d }
            var out = Drafts.applyPreset(d, form)
            out.metrics = nil
            out.config = DraftConfig(entryMode: "workout")
            return out
        case .auto:
            // Something else first, so a measured amount's goal and picks
            // come back at the free precision a connected one stores at.
            var out = unmeasured(amount(d, keep: d.substrate == .number && d.inputMethod == .value), viewer)
            if library(out.substrate, out.connection) != nil {
                out.connection = nil
                out.connectionBackfill = false
            }
            out = Drafts.withConnection(out, viewer: viewer)
            out.connectionByHand = true
            return out
        case .books: return pickLibrary(d, .books, viewer: viewer)
        case .films: return pickLibrary(d, .films, viewer: viewer)
        default:
            guard let kind = kind(id), let tile = tile(kind.presetId) else { return d }
            return seedConfig(Drafts.applyPreset(d, tile))
        }
    }

    /// The draft as an amount: as it is, or its kind changed to one.
    private static func amount(_ d: TrackerDraft, keep: Bool) -> TrackerDraft {
        if keep { return d }
        return Drafts.preset(for: .number, .value).map { Drafts.applyPreset(d, $0) } ?? d
    }

    /// An amount gone back to Something else, with nothing of a measure left.
    private static func unmeasured(_ d: TrackerDraft, _ viewer: UnitsViewer) -> TrackerDraft {
        var out = setMeasure(d, "", system: viewer.system)
        out.config.dimension = nil
        out.config.unitPick = nil
        return out
    }

    /// `pickLibrary(draft, id)` (D-31): a count a day with the library's own
    /// connection, named for it unless a name was typed, and starting with
    /// the past brought in, which step 2 can turn off. Quick picks don't come
    /// along: nothing logs one by hand.
    private static func pickLibrary(_ d: TrackerDraft, _ id: LibraryID, viewer: UnitsViewer) -> TrackerDraft {
        let info = Library.info(id)
        let plain = d.substrate == .number && d.inputMethod == .value && d.connection == nil
        var out = unmeasured(amount(d, keep: plain), viewer)
        let typed = JSText.trim(d.name)
        let isOurs = typed.isEmpty || LibraryID.allCases.contains { JSText.utf8Equal(Library.info($0).name, typed) }
        out.name = isOurs ? info.name : d.name
        out.icon = seededIcon(d, TrackerGlyph.emoji(info.glyph))
        out.config.unit = info.many
        out.config.scale = 0
        out.config.presets = nil
        out.connection = ConnectionConfig(raw: info.connection)
        out.connectionBackfill = true
        out.connectionByHand = false
        out.goal = nil
        return out
    }

    /// `presetById(id)`.
    private static func tile(_ presetId: String?) -> PresetTile? {
        switch presetId {
        case "yesno": Drafts.preset(for: .number, .toggle)
        case "counter": Drafts.preset(for: .number, .counter)
        case "measurement": Drafts.preset(for: .number, .value)
        case "rating": Drafts.preset(for: .number, .rating)
        case "stopwatch": Drafts.preset(for: .time, .clock)
        case "note": Drafts.preset(for: .list, .note)
        case "multifield", "workout": Drafts.preset(for: .dataset, .form)
        case "project": Drafts.preset(for: .project, nil)
        case "game": Drafts.preset(for: .game, .scorecard)
        default: nil
        }
    }

    /// `seedConfig(d)`: a form starts with one column to fill in, a project
    /// with one step.
    static func seedConfig(_ d: TrackerDraft) -> TrackerDraft {
        var out = d
        if d.substrate == .dataset, (d.config.fields ?? []).isEmpty {
            out.config.fields = [DatasetSchema.newField(id: generateRkey())]
        }
        if d.substrate == .project, (d.config.milestones ?? []).isEmpty {
            out.config.milestones = [MilestoneRow(id: generateRkey())]
        }
        return out
    }

    // MARK: - How it is logged

    /// `setNoteStyle(draft, method)`: a list switched between a line, a page
    /// and a word, its choices kept.
    public static func setNoteStyle(_ d: TrackerDraft, _ m: InputMethod) -> TrackerDraft {
        guard d.substrate == .list, NoteStyle(rawValue: m.rawValue) != nil else { return d }
        var out = d
        if m == .choice, out.config.vocabulary == nil { out.config.vocabulary = [] }
        out.inputMethod = m
        out.presetId = Drafts.preset(for: .list, m)?.id ?? d.presetId
        return out
    }

    /// `NUMBER_INPUTS`: a number's four ways to log, for its settings.
    public static let numberInputs: [NumberInputDef] = [
        NumberInputDef(value: .toggle, label: "Yes or no"), NumberInputDef(value: .counter, label: "A count"),
        NumberInputDef(value: .value, label: "An amount"), NumberInputDef(value: .rating, label: "A rating"),
    ]

    /// `inputWords(draft)`: "How it's logged" for a row that can't change.
    public static func inputWords(_ d: TrackerDraft) -> String {
        guard let kind = kindOf(d) else { return "A tracker" }
        switch kind {
        case .notes: return (d.inputMethod.flatMap { NoteStyle(rawValue: $0.rawValue) } ?? .note).label
        case .auto: return "Counted from another app"
        case .books: return "Kept in \(Library.info(.books).app)"
        case .films: return "Kept in \(Library.info(.films).app)"
        default: return Self.kind(kind)?.title ?? "A tracker"
        }
    }

    // MARK: - What stops Next and Save (2.3.3)

    /// `CHECKPOINT_BLOCKER` (D-30).
    public static let checkpointBlockerText = "Fix the marked checkpoint to continue"

    /// `checkpointBlocker(goal)`: "" when every checkpoint comes before the
    /// goal and its date.
    public static func checkpointBlocker(_ g: Goal?, cal: JSCalendar) -> String {
        let n = GoalPace.checkpointProblemCount(g, cal: cal)
        if n == 0 { return "" }
        return n == 1 ? checkpointBlockerText : "Fix the \(n) marked checkpoints to continue"
    }

    /// `workoutBlocker(d, { columns })`: its sport, then a column to log
    /// (Details' own, so step 1 passes `columns: false`).
    private static func workoutBlocker(_ d: TrackerDraft, columns: Bool = true) -> String {
        guard d.isWorkout else { return "" }
        if Workout.storedSportOf(d.workoutSubject) == nil { return "Pick a sport to continue" }
        return columns && !hasColumn(d) ? "Pick a column to continue" : ""
    }

    /// Would any column be written?
    private static func hasColumn(_ d: TrackerDraft) -> Bool {
        (d.config.fields ?? []).contains { !JSText.trim($0.label).isEmpty }
    }

    /// `EMOJI_BLOCKER`: what stops a tracker with no emoji being made (D-37).
    public static let emojiBlocker = "Pick an emoji to continue"

    /// `TEMPLATE_EMOJI`: the emoji a template brings (a sport's, Books' and
    /// Films'), which another template may replace.
    private static let templateEmoji: [String] = TrackerGlyph.sportEmoji.map(\.value) + [TrackerGlyph.emoji(.book), TrackerGlyph.emoji(.film)]

    /// `seededIcon(draft, emoji)`: a draft's emoji once a template offers
    /// `emoji` ("" for none): the template's, unless the person picked their
    /// own.
    static func seededIcon(_ d: TrackerDraft, _ emoji: String) -> String {
        TrackerGlyph.emoji(of: d.icon).isEmpty || templateEmoji.contains { JSText.utf8Equal($0, d.icon) } ? emoji : d.icon
    }

    /// `createBlocker(d, { goal, emoji })`: what stops the tracker being made,
    /// in the button's words, "" when nothing does: `Drafts.blocker`, and what
    /// the editors can leave half done. `emoji: false` leaves out the emoji a
    /// new tracker has to have (D-37): a tracker's settings, where one made
    /// before it, or by another app, saves as it is. `privacy` (what a
    /// column's Who can see it reads): a workout's heart rate column offered
    /// there waits for its answer (D-35).
    public static func createBlocker(_ d: TrackerDraft, goal: Bool = true, emoji: Bool = true, privacy: ColumnPrivacy? = nil,
                                     cal: JSCalendar) -> String {
        let health = healthBlocker(d)
        if !health.isEmpty { return health }
        let workout = workoutBlocker(d)
        if !workout.isEmpty { return workout }
        let kind = kindOf(d)
        // Choosing where it counts from names it, so that is asked first.
        if kind == .auto {
            let why = ConnectionForm.connectionBlocker(d.connection)
            if !why.isEmpty { return "\(why) to continue" }
        }
        if isLibrary(d), Drafts.nonBlank(d.space) != nil {
            return "Books and films can’t go in a private space"
        }
        let base = Drafts.blocker(for: d)
        if !base.isEmpty { return base }
        // Every new tracker has an emoji of its own (D-37); asked after its
        // name, whose words the picker suggests from.
        if emoji, TrackerGlyph.emoji(of: d.icon).isEmpty { return emojiBlocker }
        if d.substrate == .number, d.inputMethod == .rating, let range = d.config.rating, Drafts.cleanRating(range) == nil {
            return "Make the top of the range higher than the bottom"
        }
        if d.substrate == .dataset {
            let why = formBlocker(d)
            if !why.isEmpty { return why }
        }
        if let privacy, let heart = heartToPick(d, privacy) { return HealthData.pickHeartWords(heart.label) }
        return goal ? checkpointBlocker(d.goal, cal: cal) : ""
    }

    /// A total that no longer works out would be dropped without a word, and
    /// a goal on a column or a total that is gone measures nothing.
    private static func formBlocker(_ d: TrackerDraft) -> String {
        let keys = DatasetSchema.numericFieldKeys(d.config.fields ?? [])
        for row in d.config.rollups ?? [] {
            let label = JSText.trim(row.label), expr = JSText.trim(row.expr)
            if label.isEmpty, expr.isEmpty { continue }
            if expr.isEmpty || !DatasetSchema.isValidExpr(expr, fieldKeys: keys) {
                return "Fix how \(label.isEmpty ? "the total" : label) is worked out, or remove it"
            }
        }
        guard let g = d.goal?.raw, jsTruthy(g["type"]) else { return "" }
        let live: [String]
        if Units.isString(g["basis"], "field") {
            live = keys
        } else if Units.isString(g["basis"], "rollup") {
            live = (DatasetSchema.serializeRollups(d.config.rollups ?? [], fieldKeys: keys, fields: [FieldDef]()) ?? []).compactMap(\.key)
        } else {
            return ""
        }
        return live.contains { Units.isString(g["key"], $0) } ? "" : "Choose what the goal measures"
    }

    /// `settingsBlocker(d, { storedKeys })`: what stops Save, worded for
    /// saving. A column that holds data and lost its name comes first: saving
    /// would delete it.
    public static func settingsBlocker(_ d: TrackerDraft, storedKeys: Set<String> = [], privacy: ColumnPrivacy? = nil, cal: JSCalendar) -> String {
        if JSText.trim(d.name).isEmpty { return "Name it to save" }
        let rows = switch d.substrate {
        case .dataset?: d.config.fields ?? []
        case .game?: d.config.roundFields ?? []
        default: [FieldDraftRow]()
        }
        if rows.contains(where: { !$0.key.isEmpty && storedKeys.contains($0.key) && JSText.trim($0.label).isEmpty }) {
            return "Name every column that holds data"
        }
        let why = createBlocker(d, emoji: false, privacy: privacy, cal: cal), ending = " to continue"
        return why.hasSuffix(ending) ? why.dropLast(ending.count) + " to save" : why
    }

    // MARK: - The steps (2.3.6)

    /// `ONE_PAGE`: the one page with every setting (D-15).
    public static let onePage = "all"

    /// `stepForPath(rest)`: the step a `/trackers/new/<rest>` path is on, its
    /// raw value or `all`; nil for a path it doesn't know.
    public static func step(forPath rest: String) -> String? {
        let r = rest.trimmingSlashes
        if r == onePage { return onePage }
        return FormStep.allCases.first { $0.path == r }?.rawValue
    }

    /// `pathForStep(id)`: the path under `/trackers/new`, "" for the first.
    public static func path(for step: String) -> String {
        step == onePage ? onePage : FormStep(rawValue: step)?.path ?? ""
    }

    /// `stepBlocker(step, d)`: what stops a step's Next. The last never blocks,
    /// and the goal's only for a marked checkpoint.
    public static func stepBlocker(_ s: FormStep, _ d: TrackerDraft, privacy: ColumnPrivacy? = nil, cal: JSCalendar) -> String {
        switch s {
        case .kind: d.substrate == nil && d.health == nil ? "Pick a kind to continue" : workoutBlocker(d, columns: false)
        case .details: createBlocker(d, goal: false, privacy: privacy, cal: cal)
        case .goal: checkpointBlocker(d.goal, cal: cal)
        case .who: ""
        }
    }

    /// `reachableStep(step, d)`: the furthest step a draft may open, the first
    /// whose Next is blocked, so a cold link to Goal starts at the beginning.
    public static func reachableStep(_ s: FormStep, _ d: TrackerDraft, privacy: ColumnPrivacy? = nil, cal: JSCalendar) -> FormStep {
        FormStep.allCases.prefix { $0 != s }.first { !stepBlocker($0, d, privacy: privacy, cal: cal).isEmpty } ?? s
    }

    /// `stepValue(step, d, { visibility, space })`: the words under a done
    /// step: "A workout · Run", "20 km a week, in total", "Off your profile".
    public static func stepValue(_ s: FormStep, _ d: TrackerDraft, visibility: TrackerVisibility? = nil,
                                 space: String? = nil, viewer: UnitsViewer, now: Date, cal: JSCalendar,
                                 locale: Locale) -> String {
        switch s {
        case .kind:
            let kind = pickedKind(d), title = kind.flatMap(Self.kind)?.title ?? ""
            guard kind == .workout, let sport = Workout.getSport(d.config.sport) else { return title }
            return "\(title) · \(sport.label)"
        case .details:
            return JSText.trim(d.name)
        case .goal:
            guard let goal = d.goal, jsTruthy(goal.raw["type"]) else { return "No goal" }
            return goalLine(for: goal, shape: shapeOf(d, system: viewer.system), viewer: viewer, now: now, cal: cal,
                            locale: locale)
        case .who:
            if Drafts.nonBlank(space) != nil { return TrackerVisibilityWords.space.title }
            return (visibility ?? d.visibility) == .public
                ? TrackerVisibilityWords.public.title : TrackerVisibilityWords.unlisted.title
        }
    }

    // MARK: - Names and areas

    /// `setPolarity(draft, polarity)`: a yes or no to do or to avoid. Only its
    /// goal shows it: one still at either's default moves to this one's.
    public static func setPolarity(_ d: TrackerDraft, _ p: Polarity) -> TrackerDraft {
        func start(_ polarity: Polarity) -> TrackerDraft {
            var out = d
            out.config.polarity = polarity
            out.goal = nil
            return Drafts.withDefaultGoal(out)
        }
        guard let goal = d.goal, !Polarity.allCases.contains(where: { sameValue(start($0).goal?.json, goal.json) }) else {
            return start(p)
        }
        var out = d
        out.config.polarity = p
        return out
    }

    /// `copyName(name)`: "Run copy", within a name's 100 graphemes and 200 bytes.
    public static func copyName(_ name: String) -> String {
        let base = JSText.trim(name)
        return "\(JSText.trimEnd(JSText.clampText(base.isEmpty ? "Tracker" : base, graphemes: 95, bytes: 195))) copy"
    }

    /// `areaSpaceKind(space)`: whose space a tracker is in; nil for the public
    /// repo.
    public static func areaSpaceKind(_ space: String?) -> AreaSpaceKind? {
        guard let space = Drafts.nonBlank(space) else { return nil }
        return FieldPrivacy.isPersonalSpaceURI(space) ? .personal : .group
    }

    /// `AREA_CHOICE_NOTES`: why a tracker in a space can't join an area, in
    /// place of the choices.
    public static let areaChoiceNotes: [AreaSpaceKind: String] = [
        .group: "A tracker in a group or circle can’t be in an area.",
        .personal: "Your private space isn’t available here, so this tracker can’t join an area.",
    ]

    /// `folderChoices(folders, { tracker, inSpace, partSpace })`: the areas a
    /// tracker can be in, public folders only, never a group's descriptor. A
    /// public tracker any of them; one in the personal space only while its
    /// areas' part can be written (`partSpace`, the personal space, passed
    /// where `Areas.areaPartGate` is `.ready`); one in a group's space none.
    /// Without a tracker, `inSpace` says where New tracker's draft goes.
    public static func folderChoices(_ folders: [FolderRef], tracker: TrackerRef? = nil, inSpace: DraftSpace = .none,
                                     partSpace: String? = nil) -> [FolderRef] {
        let can: Bool = if let tracker {
            Areas.canJoinArea(tracker, partSpace: partSpace)
        } else {
            switch inSpace {
            case DraftSpace.none: true
            case .personal: FieldPrivacy.isPersonalSpaceURI(partSpace)
            case .group, .unknown: false
            }
        }
        return can ? Areas.areaFolders(folders) : []
    }

    // MARK: - Check-ins (2.3.15)

    /// `checkinsWith(checkins, uri)`: the check-ins that ask about a tracker.
    public static func checkinsWith(_ c: [CheckinDef], _ uri: String) -> [String] {
        guard !uri.isEmpty else { return [] }
        return c.filter { ($0.trackers ?? []).contains { JSText.utf8Equal($0, uri) } }.compactMap(\.id)
    }

    /// `membershipToggles(before, after)`: the check-ins to flip to go from
    /// one to the other, the new ones first.
    public static func membershipToggles(before: [String], after: [String]) -> [String] {
        after.filter { !before.contains($0) } + before.filter { !after.contains($0) }
    }

    /// `checkinTitle(c)`: "Evening check-in".
    public static func checkinTitle(_ c: CheckinDef) -> String {
        let name = JSText.trim(c.name ?? "")
        return name.isEmpty ? "Check-in" : "\(name) check-in"
    }

    /// `checkinWhen(checkin, device)`: when it asks, as the row beside it says
    /// it: this device's times ("08:00 · 20:30"), its window, a count. A
    /// second device that has none yet says so (D-1).
    public static func checkinWhen(_ c: CheckinDef, device: CheckinDevice = .init()) -> String {
        let schedule = c.schedule?.raw ?? [:]
        let count = Swift.max(1, Analytics.numberOr0(schedule["count"]).rounded(.towardZero))
        let howMany = count == 1 ? "Once" : count == 2 ? "Twice" : "\(jsNumberString(count)) times"
        if jsTruthy(c.raw["paused"]) { return "Paused" }
        switch c.schedule?.effectiveKind ?? .anytime {
        case .times:
            let times = device.times ?? []
            return times.isEmpty ? "Times not set here" : times.joined(separator: " · ")
        case .random:
            guard let from = Drafts.nonBlank(device.window?.from), let to = Drafts.nonBlank(device.window?.to) else {
                return "\(howMany) a day"
            }
            return "\(howMany) between \(from) and \(to)"
        case .count:
            return "\(howMany) a \(Units.isString(schedule["period"], "week") ? "week" : "day")"
        case .anytime:
            return "When you start it"
        }
    }
}

private extension String {
    /// `replace(/^\/+|\/+$/g, '')`.
    var trimmingSlashes: String {
        String(drop { $0 == "/" }.reversed().drop { $0 == "/" }.reversed())
    }
}
