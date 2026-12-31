// The words a tracker's settings and New tracker say
// (docs/ios/port/12-screens-trackers.md §10.4, §10.5.6, §10.10, §10.11, §11,
// §13, C-204; the web keeps them in `TrackerSettings.jsx`, `MoreSection.jsx`,
// `DetailsFields.jsx`, `WorkoutEditor.jsx` and `create/Preview.jsx`). The
// views print what these return and never build a sentence.

import Foundation

public enum SettingsWords {
    // MARK: - The page

    /// `SECTION_TITLES`, and a project's How you log it, which is its steps.
    public static func title(_ section: TrackerSettingsSection, project: Bool = false) -> String {
        switch section {
        case .details: "Details"
        case .input: project ? "Steps" : "How you log it"
        case .goal: "Goal"
        case .metrics: "Metrics"
        case .checkins: "Check-ins"
        case .sharing: "Sharing"
        case .connection: "From another app"
        case .health: "Apple Health"
        case .more: "More"
        }
    }

    /// The sections a reader is told they may leave alone.
    public static func isOptional(_ section: TrackerSettingsSection) -> Bool {
        section == .goal || section == .metrics
    }

    /// The Goal section opened by its address on a project, and Metrics on a
    /// tracker that can hold none.
    public static let projectGoal = "A project's goal is to finish its steps, so it needs no other. Change them under Steps."
    public static let noMetrics = "Metrics are for amounts, counts, time and forms."

    /// What each field of the Details holds, in graphemes.
    public static let nameMax = 100, promptMax = 120, descriptionMax = 1000
    /// The question's field.
    public static let promptLabel = "What the check-in asks"

    /// The form's name to VoiceOver, over `name(_:)`.
    public static func form(_ name: String) -> String { "Settings for \(name)" }
    /// Over them when a refresh failed (`LoadNotice.make`'s `stale`).
    public static let stale = "These settings may be out of date."

    /// `useTrackerName(uri)`: the tracker a settings page goes back to.
    public static func back(_ t: TrackerRef?) -> String { Analytics.truthyString(t?.value["name"]) ?? "Tracker" }
    /// A tracker a step follows, by name.
    public static func linked(_ t: TrackerRef?) -> String { t == nil ? "another tracker" : Analytics.truthyString(t?.value["name"]) ?? "a tracker" }

    /// "A", "A and B", "A, B and C".
    public static func list(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.first ?? "" }
        return "\(words.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// `tracker.value?.name || 'this tracker'`.
    public static func name(_ t: TrackerRef) -> String {
        Analytics.truthyString(t.value["name"]) ?? "this tracker"
    }

    // MARK: - Check-ins

    /// Why a tracker in a space, or one that logs itself, is in no check-in.
    public static let checkinsInSpace = "Check-ins are public records, so a tracker in a space can't be in one. Log it yourself from Trackers."
    public static let checkinsAutomatic = "It logs itself from another app, so a check-in has nothing to ask."
    public static let checkinsArchived = "It's archived, so no check-in asks about it. Unarchive it to be asked again."
    /// Past the free limit (D-43).
    public static let checkinsReadOnly = "It's read only, so no check-in asks about it."

    /// `checkinsBlocked(tracker)`: why no check-in can ask about it, or nil.
    /// `device` is its Apple Health entry on this device: one that fills in
    /// from there isn't asked about either (25 §7).
    public static func checkinsBlocked(_ t: TrackerRef, device: HealthDeviceEntry?) -> String? {
        if Drafts.nonBlank(t.space) != nil { return checkinsInSpace }
        if Connections.hasConnection(t) { return checkinsAutomatic }
        if Connections.logsItself(t, device: device) { return HealthWords.checkinBlocked }
        if jsTruthy(t.value["archivedAt"]) { return checkinsArchived }
        return t.isReadOnly ? checkinsReadOnly : nil
    }

    // MARK: - The goal's note

    /// `periodsNote(p)`: "Met 3 of the last 4 days.", "Met today.", "Not met
    /// last week."; nil when there is nothing to read.
    public static func periods(_ p: GoalPeriodSummary?) -> String? {
        guard let p, p.of > 0 else { return nil }
        if p.of > 1 { return "Met \(p.met) of the last \(p.of) \(p.periodWord)." }
        let when = switch (p.period, p.current) {
        case (.day, true): "today"
        case (.day, false): "yesterday"
        case (.week, true): "this week"
        case (.week, false): "last week"
        case (.month, true): "this month"
        case (.month, false): "last month"
        case (.year, true): "this year"
        case (.year, false): "last year"
        }
        return "\(p.met > 0 ? "Met" : "Not met") \(when)."
    }

    /// The Goal section's note: how the stored goal did over its last four
    /// periods. nil for no goal, an all-time total (it has no periods),
    /// nothing logged, or a goal edited since.
    public static func goalNote(_ t: TrackerRef, entries: [EntryRef], goalChanged: Bool, viewer: UnitsViewer, now: Date,
                                cal: JSCalendar, locale: Locale) -> String? {
        guard !goalChanged, !entries.isEmpty, let goal = t.value["goal"].flatMap(Goal.init(json:)),
              jsTruthy(goal.raw["type"]) else { return nil }
        let g = goal.raw
        let allTime = Units.isString(g["type"], "reach") && !jsTruthy(g["period"]) && !jsTruthy(g["cadence"])
            && (Units.isString(g["basis"], "count") || Units.isString(g["aggregation"], "sum"))
        guard !allTime else { return nil }
        return periods(TrackerSettings.goalPeriods(t, entries, goal: goal, n: 4, viewer: viewer, now: now, cal: cal, locale: locale))
    }

    /// `categoryNote(tracker, entries)`: a timer's split, beside its
    /// categories; nil without categories or sessions.
    public static func categoryNote(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> String? {
        guard t.substrate == .time, !(t.value["categories"]?.arrayValue ?? []).isEmpty, !entries.isEmpty else { return nil }
        let split = TrackerSettings.categoryRows(t, entries, now: now, cal: cal)
        guard split.weekTotal != 0, !split.weekTotal.isNaN else { return "Nothing logged in the last 7 days." }
        let bits = split.rows.filter { $0.seconds > 0 }.map { "\($0.label) \(DurationText.formatDurationPadded($0.seconds))" }
        return bits.isEmpty ? "Nothing in a category in the last 7 days." : "Last 7 days: \(bits.joined(separator: " · "))."
    }

    // MARK: - Saving and leaving

    /// `removalWords(removed)`: "Sets and the Volume total", what a Save would
    /// remove; "" when nothing.
    public static func removal(_ r: RemovedParts) -> String {
        list(r.columns + r.totals.map { "the \($0) total" })
    }

    /// `stopsWords(removed)`: " Heaviest stops counting.", the metrics a
    /// removal breaks, after the sentence it follows; "" when none.
    public static func stops(_ r: RemovedParts) -> String {
        let names = r.metrics.filter { !$0.isEmpty }
        return names.isEmpty ? "" : " \(list(names)) \(names.count == 1 ? "stops" : "stop") counting."
    }

    /// A question a sheet asks: its title and the sentence under it.
    public struct Question: Sendable, Hashable {
        public var title: String
        public var detail: String
        /// The button that backs out, and the one that goes on.
        public var keep: String
        public var go: String

        public init(title: String, detail: String, keep: String, go: String) {
            self.title = title
            self.detail = detail
            self.keep = keep
            self.go = go
        }
    }

    /// A Save that removes a column or a total asks first.
    public static func confirmRemoval(_ r: RemovedParts) -> Question {
        Question(title: "Remove \(removal(r))?",
                 detail: "What was logged in them stays in your entries, but it won't show anywhere.\(stops(r))",
                 keep: "Keep them", go: "Remove and save")
    }

    /// Leaving with something unsaved. `blocker` is why it can't be saved as
    /// it is; Save is then not offered. `keep` closes the sheet; its other
    /// button is `discard`.
    public static func leaving(_ name: String, blocker: String?, removed: RemovedParts) -> Question {
        let detail: String
        if let blocker {
            detail = "Your changes to \(name) can't be saved as they are: \(lowerFirst(blocker))."
        } else {
            let removal = removal(removed)
            detail = "Your changes to \(name) aren't saved yet." + (removal.isEmpty ? "" : " Saving removes \(removal).\(stops(removed))")
        }
        return Question(title: "Save your changes?", detail: detail, keep: "Keep editing", go: "Save")
    }

    public static let discard = "Discard"

    /// Leaving the connection's own form with a change it hasn't saved.
    public static func leavingConnection(_ name: String) -> Question {
        Question(title: "Leave without saving the connection?", detail: "Your change to what \(name) counts isn't saved yet.",
                 keep: "Keep editing", go: "Leave")
    }

    private static func lowerFirst(_ s: String) -> String {
        s.isEmpty ? s : GoalText.jsLowerCase(String(s.prefix(1))) + s.dropFirst()
    }

    // MARK: - More

    /// The export's two buttons and the note under them.
    public struct Export: Sendable, Hashable {
        public var csv: Bool
        public var json: Bool
        public var note: String

        public init(csv: Bool, json: Bool, note: String) {
            self.csv = csv
            self.json = json
            self.note = note
        }
    }

    /// What a private route is called beside the private columns.
    static let routes = "its routes"

    /// `privateExportNote(hold, names, files, lead)`: the export's note while a
    /// form's private values aren't all here; nil when nothing waits. `names`
    /// are the private columns' labels, then `routes`; `files` the note's usual
    /// first words; `lead` what waits.
    public static func privateExportNote(_ hold: PartsHold?, names: [String], files: String, lead: String = "Export") -> String? {
        guard let hold, !names.isEmpty else { return nil }
        let they = names.count == 1 && names[0] != routes ? "it’s" : "they’re"
        return switch hold {
        case .loading: "\(lead) waits for \(list(names)): \(they) kept in your private space, which hasn’t loaded yet."
        case .unavailable: "\(files), without \(list(names)): \(they) kept in your private space, which isn’t available here."
        }
    }

    /// What Export offers and says: a project exports its steps, everything
    /// else its entries. A form's private columns hold both files while the
    /// private space is still to be read, a workout's private routes only the
    /// JSON, since the CSV carries no route.
    public static func export(_ t: TrackerRef, entries: [EntryRef], parts: PartsState, locale: Locale) -> Export {
        if t.substrate == .project {
            let steps = t.value["milestones"]?.arrayValue?.count ?? 0
            let note = steps == 0 ? "No steps yet, so nothing to export."
                : "A file of its \(TrackerSettings.plural(steps, "step", "steps", locale: locale)), saved to this device."
            return Export(csv: steps > 0, json: steps > 0, note: note)
        }
        guard !entries.isEmpty else { return Export(csv: false, json: false, note: "Nothing logged yet, so nothing to export.") }
        let hold = PrivateInputs.partsHold(t, entries: entries, state: parts)
        // Only an import carries a route.
        let routeHold = entries.contains { jsTruthy($0.value["auto"]) } ? PrivateInputs.routeHold(t, entries: entries, state: parts) : nil
        let columns: [String] = hold == nil ? [] : FieldPrivacy.privateFieldKeys(t).map { key in
            let column = (t.value["fields"]?.arrayValue ?? []).first { Units.isString($0.objectValue?["key"], key) }
            let label = column?.objectValue?["label"]
            return JSText.trim(jsTruthy(label) ? jsString(label) : key)
        }
        let state = hold == .loading || routeHold == .loading ? PartsHold.loading : hold ?? routeHold
        let csvWaits = hold == .loading && !columns.isEmpty
        let files = "A file of its \(TrackerSettings.plural(entries.count, "entry", "entries", locale: locale)), saved to this device"
        let held = privateExportNote(state, names: routeHold == nil ? columns : columns + [routes], files: files,
                                     lead: csvWaits ? "Export" : "Export JSON")
        return Export(csv: !csvWaits, json: held == nil || state != .loading, note: held ?? "\(files).")
    }

    public static let archivedNote = "Archived: kept with its history, out of your lists and check-ins, and nothing can be logged until it is back."

    /// The toast after Duplicate: the copy's name, or none.
    public static func duplicated(_ copyName: String?) -> String {
        "Made \(Drafts.nonBlank(copyName) ?? "a copy")."
    }

    /// The toast after Archive or Unarchive.
    public static func archived(_ name: String, _ archived: Bool) -> String {
        archived ? "\(name) is archived. Its history stays." : "\(name) is back in your trackers."
    }

    public static func deleted(_ name: String) -> String { "Deleted \(name)." }
    public static func notDeleted(_ name: String) -> String { "Couldn't delete \(name). Try again." }

    /// Delete asks first, with how many entries go with it.
    public static func confirmDelete(_ name: String, entries: Int, locale: Locale) -> Question {
        let what = entries > 0 ? "\(name) and its \(TrackerSettings.plural(entries, "entry", "entries", locale: locale))" : name
        return Question(title: "Delete \(name)?", detail: "This deletes \(what) from your account. It can't be undone.",
                        keep: "Keep it", go: "Delete")
    }

    // MARK: - Details

    /// `nameExample(draft)`: the example a Name offers: what it counts from, a
    /// workout's template name ("Running", "Swimming"), else the kind's.
    public static func nameExample(_ d: TrackerDraft) -> String {
        if let preset = TrackerForm.healthPreset(d) { return HealthWords.title(preset) }
        return switch TrackerForm.kindOf(d) {
        case .auto?: ConnectionForm.namePlaceholderFor(d.connection)
        case .books?: Library.info(.books).name
        case .films?: Library.info(.films).name
        case .workout?: (Workout.getSport(d.config.sport) ?? Workout.sports[0]).name
        default: Drafts.namePlaceholder(d.substrate, d.inputMethod)
        }
    }

    /// The question a check-in words from the name, as the example in What the
    /// check-in asks; nil for one that logs itself, which is never asked.
    public static func questionExample(_ d: TrackerDraft, viewer: UnitsViewer) -> String? {
        guard !TrackerForm.logsItself(kind: TrackerForm.kindOf(d)) else { return nil }
        // A workout Apple Health fills in is logged by hand too.
        if let preset = TrackerForm.healthPreset(d), preset.sport == nil { return nil }
        var shape = TrackerForm.shapeOf(d, system: viewer.system)
        shape.name = Drafts.nonBlank(d.name) ?? Drafts.namePlaceholder(d.substrate, d.inputMethod)
        return TrackerForm.questionFor(shape, viewer: viewer)
    }

    /// `SportField`'s options for the sport `stored`: the six, behind "Choose
    /// one" when it says none, or the word another app wrote.
    public static func sportOptions(_ stored: String?) -> [SelectOption] {
        let stored = JSText.trim(stored ?? "")
        let sports = Workout.sports.compactMap { sport in sport.id.map { SelectOption($0.rawValue, sport.label) } }
        if stored.isEmpty { return [SelectOption("", "Choose one", disabled: true)] + sports }
        if Workout.getSport(stored) != nil { return sports }
        return [SelectOption(stored, stored.prefix(1).uppercased() + stored.dropFirst())] + sports
    }

    // MARK: - A workout's columns

    /// `unitsByKey(draft)`: the unit its owner reads beside each column's box:
    /// a measured one through the figures (their pin, else their system's; a
    /// swim's distance in m or yd), the others their own; none for moving time,
    /// which is a clock.
    public static func unitsByKey(_ d: TrackerDraft, viewer: UnitsViewer) -> [String: String] {
        let shape = TrackerForm.shapeOf(d, system: viewer.system)
        var fields = shape.fields.map(\.raw)
        for column in TrackerForm.workoutColumnChoices(d) where !fields.contains(where: { Units.isString($0["key"], column.key) }) {
            if let field = Workout.workoutField(column.key, Workout.sportEntry(shape.sport)) { fields.append(field) }
        }
        var value: JSONObject = ["entryMode": "workout", "fields": .array(fields.map(JSONValue.object))]
        value["sport"] = shape.sport.map(JSONValue.string)
        let holder = FigureHolder(uri: nil, value: value)
        var out: [String: String] = [:]
        for field in fields {
            guard let key = Analytics.truthyString(field["key"]), key != "moving", !Units.isString(field["type"], "duration") else { continue }
            out[key] = Figures.figureUnit(holder, FigureOpts(field: .column(key), owner: true), viewer: viewer)
        }
        return out
    }

    /// A measured column's Unit (D-25's pin).
    public struct UnitChoice: Sendable, Hashable {
        /// The unit its owner reads now.
        public var value: String
        public var options: [SelectOption]
        /// The sport's unit on the owner's system, and the dimension's own.
        var own: String
        var system: String

        /// The row's `unitPick` for a picked unit: the sport's own one on the
        /// owner's system writes no pin.
        public func pick(_ unit: String) -> String { unit == own ? system : unit }
    }

    /// `unitChoice(row, sport, current)`: the sport's unit in each system, and
    /// a pin made elsewhere that is neither, first; nil for a column that
    /// doesn't measure.
    public static func unitChoice(_ row: FieldDraftRow?, sport: Workout.Sport?, current: String?, system: UnitSystem) -> UnitChoice? {
        guard let row, row.type.isEmpty || row.type == "number", let dimension = MeasureDimension.named(row.dimension) else { return nil }
        let reads = dimension == .distance ? sport?.distanceDisplay : nil
        func unit(_ s: UnitSystem) -> String {
            (reads.map { s == .imperial ? $0.imperial : $0.metric } ?? dimension.unit(s)).rawValue
        }
        let ids = [unit(.metric), unit(.imperial)], own = unit(system)
        let value = Drafts.nonBlank(current) ?? own
        return UnitChoice(value: value, options: (ids.contains(value) ? ids : [value] + ids).map { SelectOption($0, $0) },
                          own: own, system: dimension.unit(system).rawValue)
    }

    /// What a workout's column cards are for: each one's unit (settings
    /// alone), who can see it (where a column has a choice), or both.
    public static func columnCardsName(units: Bool, who: Bool) -> String {
        units && who ? "Each column’s unit and who can see it" : units ? "Each column’s unit" : "Who can see each column"
    }

    // MARK: - How it will look

    /// `detailWords(details)`: a row's metric lines in words ("This month 47.6
    /// km; Longest day 10.0 km, at least 10 km; and 1 more").
    public static func details(_ d: TrackerRowDetails) -> String {
        let said = d.lines.map { line in
            "\(line.label) \(line.text)\(Drafts.nonBlank(line.target).map { ", \($0)" } ?? "")"
        }
        return (said + [d.more ?? ""]).filter { !$0.isEmpty }.joined(separator: "; ")
    }

    /// The draft's own line in the list, before there is anything to read: its
    /// goal ("8 glasses a day"), a project's steps.
    public static func goalWords(_ d: TrackerDraft, viewer: UnitsViewer, now: Date, cal: JSCalendar, locale: Locale) -> String {
        if TrackerForm.kindOf(d) == .project { return TrackerForm.projectStepsWords(d) }
        let line = TrackerForm.goalLine(for: d.goal, shape: TrackerForm.shapeOf(d, system: viewer.system), viewer: viewer,
                                        now: now, cal: cal, locale: locale)
        return line.isEmpty ? "No goal yet" : line
    }

    /// `cardStart(kind, t, entries, now)`: where tonight's card would open, in
    /// a tracker's settings: a count on today's figure, an amount on what the
    /// check-in starts from; nil for the rest, whose cards show no figure.
    /// `t` is the tracker as Save would leave it.
    public static func cardStart(_ kind: KindID?, _ t: TrackerRef, entries: [EntryRef], flow: CheckinFlow, now: Date, cal: JSCalendar,
                                 viewer: UnitsViewer) -> String? {
        let day = cal.dayKey(now), scale = Scale.clamp(t.value["scale"])
        switch kind {
        case .count?: return JSFormat.formatFixed(CheckinFlow.realValue(t, CheckinFlow.dayEntry(entries, date: day)) ?? 0, scale, locale: viewer.locale)
        case .amount?:
            let holder = FigureHolder(t)
            let places = Figures.isMeasured(holder) ? Figures.figureDecimals(holder, viewer: viewer) : scale
            return JSFormat.formatFixed(flow.amountStart(t, entries, date: day), places, locale: viewer.locale)
        default: return nil
        }
    }

    /// The board's part of the picture in words: a tracker's own tile
    /// (`live`), a connection's preview, else the stand-in's.
    public static func board(_ m: PreviewModel, live: String? = nil, auto: AutoPreviewTile? = nil) -> String {
        live ?? auto?.summary ?? [m.tile.value, m.tile.unit, m.tile.note ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The whole picture for a reader. `checkin` is false for a tracker no
    /// check-in can ask about.
    public static func preview(_ m: PreviewModel, board: String, details: TrackerRowDetails? = nil, checkin: Bool = true) -> String {
        var parts = ["\(m.name)."]
        if checkin { parts.append("In the check-in it asks: \(m.question)") }
        parts.append("In your list: \(m.row.subtitle).")
        if let details, !details.lines.isEmpty { parts.append("Under it: \(Self.details(details)).") }
        parts.append("On your board: \(board).")
        return parts.joined(separator: " ")
    }

    public static let previewEmpty = "Pick a kind to see it in a check-in, in your list and on your board."

    /// A card whose rows are still to be written; nil for one that has none.
    public static func emptyCard(_ kind: PreviewModel.Card.Kind) -> String? {
        switch kind {
        case .project: "Your steps go here"
        case .form: "Your columns go here"
        case .game: "Your scores go here"
        case .choice: "Your words go here"
        default: nil
        }
    }
}
