// "Want a goal?" (docs/ios/port/12-screens-trackers.md §10.6;
// `src/screens/tracker/settings/GoalFields.jsx`): the kinds a draft can take
// as cards, the goal each starts on, and what a form's goal is on. The chosen
// card's own settings are `GoalFormState`, over this one's `context`.
//
// A form's goal starts on its first number; a workout's Reach on a weekly
// distance, and one on its moving time as a time tracker's does. Goal on
// moved to a column that reads another way (a distance to a time, a count to
// a heart rate) starts that column's own goal, never the old figure read in
// the new column.

import Foundation

public struct GoalCards: Sendable {
    public let shape: DraftShape
    public let goal: Goal?
    public let model: GoalFormModel

    /// `createdAt` is the tracker's own; nil for one not made yet.
    public init(shape: DraftShape, goal: Goal?, model: GoalFormModel, createdAt: String? = nil) {
        var shape = shape
        shape.createdAt = createdAt
        self.shape = shape
        self.goal = goal
        self.model = model
    }

    // MARK: - The cards

    public struct Card: Sendable, Hashable, Identifiable {
        public var id: GoalChoice
        public var title: String
        /// What the kind is; the chosen one's own goal in words.
        public var description: String
        public var chosen: Bool
        /// A form with no number to measure.
        public var disabled: Bool

        public init(id: GoalChoice, title: String, description: String, chosen: Bool, disabled: Bool) {
            self.id = id
            self.title = title
            self.description = description
            self.chosen = chosen
            self.disabled = disabled
        }
    }

    /// The kinds offered, No goal first; empty for a project, which says
    /// `GoalFormState.projectNote`.
    public var kinds: [GoalChoice] {
        shape.substrate.map { GoalFormModel.goalKinds($0, shape.inputMethod) } ?? []
    }

    public func isChosen(_ kind: GoalChoice) -> Bool {
        let type = goal?.raw["type"]
        return Units.isString(jsTruthy(type) ? type : .string(GoalChoice.none.rawValue), kind.rawValue)
    }

    public func cards(now: Date) -> [Card] {
        kinds.map { kind in
            let words = GoalFormModel.kindWords[kind]
            let chosen = isChosen(kind), disabled = !canMeasure(kind)
            var description = words?.blurb ?? ""
            if chosen, kind != GoalChoice.none {
                let line = TrackerForm.goalLine(for: goal, shape: shape, viewer: model.viewer, now: now, cal: model.cal, locale: model.locale)
                if !line.isEmpty { description = line }
            } else if disabled {
                description = GoalFormState.nothingToMeasure
            }
            return Card(id: kind, title: words?.long ?? "", description: description, chosen: chosen, disabled: disabled)
        }
    }

    /// `canBind(kind)`: a form needs a column or a total for all but a streak.
    private func canMeasure(_ kind: GoalChoice) -> Bool {
        shape.substrate != .dataset || kind == GoalChoice.none || kind == .streak || !options(kind).isEmpty
    }

    public enum Picked: Sendable, Hashable {
        /// The card already chosen: its goal stays as it is.
        case unchanged
        /// The goal the kind starts on; nil for No goal.
        case start(Goal?)
    }

    public func pick(_ kind: GoalChoice) -> Picked {
        isChosen(kind) ? .unchanged : .start(start(kind))
    }

    // MARK: - The goal a kind starts on

    /// `startGoal(type, shape)`.
    public func start(_ kind: GoalChoice) -> Goal? {
        guard let type = GoalType(rawValue: kind.rawValue) else { return nil }
        if shape.substrate == .dataset {
            if type == .reach, shape.isWorkout, let weekly { return weekly }
            if type != .streak { return options(kind).first.map { start(kind, on: $0) } }
        }
        return TrackerForm.defaultGoal(type, shape: shape, viewer: model.viewer) ?? Goal(raw: ["type": .string(type.rawValue)])
    }

    /// A workout's weekly distance; nil without that column.
    private var weekly: Goal? { TrackerForm.defaultGoal(.reach, shape: shape, viewer: model.viewer) }

    /// `startOn(type, shape, option)`: a form's goal on one column or total,
    /// from that one's own default; any without one starts on 10 of it.
    func start(_ kind: GoalChoice, on option: GoalBindingOption) -> Goal {
        var o: JSONObject = ["type": .string(kind.rawValue), "basis": .string(option.basis.rawValue)]
        if let key = option.key, !key.isEmpty { o["key"] = .string(key) }
        func goal(_ rest: JSONObject) -> Goal { Goal(raw: o.merging(rest) { $1 }) }
        func reach(_ target: JSONValue) -> Goal {
            goal(["aggregation": "sum", "direction": "increase", "targetValue": target, "period": "week", "scope": "current"])
        }
        func limit(_ most: JSONValue) -> Goal { goal(["targetValue": most, "direction": "decrease", "cadence": ["frequency": "daily"]]) }
        if shape.isWorkout, option.basis == .field {
            if kind == .reach, option.key == "distance", let weekly { return weekly }
            if isMoving(option.key) {
                return switch kind {
                case .reach: reach(.int(5 * 3600))
                case .range: goal(["min": .int(30 * 60), "max": 3600])
                default: limit(3600)
                }
            }
        }
        // A measured one starts in its owner's unit (10 kg, or 10 lb), stored in base.
        func real(_ n: Double) -> JSONValue {
            let record = option.figure.map {
                Figures.displayToRecord(figures, n, $0.merged(with: FigureOpts(owner: true)), viewer: model.viewer) ?? 0
            } ?? n
            return toStored(record, scale: option.scale).map(JSONValue.int) ?? .null
        }
        return switch kind {
        case .reach: option.basis == .count ? goal(["targetValue": 10]) : reach(real(10))
        case .range: goal(["min": real(1), "max": real(10)])
        default: limit(real(10))
        }
    }

    // MARK: - What it is on

    /// `figureSpec(shape)`: a form's columns and totals, with a workout's mode
    /// and sport (its distance reads in the sport's units).
    private var figures: FigureHolder {
        var o: JSONObject = ["fields": .array(shape.fields.map(\.json)), "rollups": .array(shape.rollups.map(\.json))]
        if shape.isWorkout {
            o["entryMode"] = "workout"
            o["sport"] = shape.sport.map(JSONValue.string)
        }
        return FigureHolder(uri: nil, value: o)
    }

    private func isMoving(_ key: String?) -> Bool {
        GoalFormState.isMoving(key ?? "", in: FigureHolder(uri: nil, value: shape.value))
    }

    private func options(_ kind: GoalChoice) -> [GoalBindingOption] {
        model.bindingOptions(fields: shape.fields, rollups: shape.rollups, goalType: kind, subject: shape.workout)
    }

    /// The column, the total or the count the goal reads; nil for a streak,
    /// and for a tracker that isn't a form.
    public func binding(_ kind: GoalChoice) -> GoalBinding? {
        guard shape.substrate == .dataset, kind != .streak else { return nil }
        return model.resolveBinding(goal, fields: shape.fields, rollups: shape.rollups, subject: shape.workout)
    }

    /// What `GoalFormState` edits `kind` in; nil with no kind of tracker yet.
    public func context(_ kind: GoalChoice) -> GoalContext? {
        shape.substrate.map {
            model.context(type: kind, substrate: $0, inputMethod: shape.inputMethod, scale: shape.scale, unit: shape.unit,
                          rating: shape.rating, binding: binding(kind), spec: FigureHolder(uri: nil, value: shape.value))
        }
    }

    /// `countUnit(shape)`: what a count counts, "runs", "notes", "matches".
    public var countsIn: String { GoalText.countNouns(shape.tracker).many }

    /// Goal on: the select's value ("" when what it was on is gone) and its
    /// options; nil where there is nothing to choose between.
    public struct Binding: Sendable, Hashable {
        public var value: String
        public var options: [SelectOption]
    }

    public func goalOn(_ kind: GoalChoice) -> Binding? {
        guard context(kind)?.needsBinding == true else { return nil }
        let offered = options(kind), id = GoalFormModel.bindingId(binding(kind))
        guard !offered.isEmpty else { return nil }
        let bound = offered.contains { JSText.utf8Equal($0.id, id) }
        return Binding(value: bound ? id : "",
                       options: (bound ? [] : [SelectOption("", "Choose one", disabled: true)]) + offered.map { SelectOption($0.id, $0.label) })
    }

    /// The goal moved to another column, total or the count; nil for one that
    /// isn't offered.
    public func move(_ kind: GoalChoice, to id: String) -> Goal? {
        guard let option = options(kind).first(where: { JSText.utf8Equal($0.id, id) }) else { return nil }
        let was = binding(kind)
        guard was.map(readsAs) == readsAs(option.binding) else { return start(kind, on: option) }
        var o = goal?.raw ?? [:]
        o["type"] = .string(kind.rawValue)
        o["basis"] = .string(option.basis.rawValue)
        o["key"] = option.key.flatMap { $0.isEmpty ? nil : .string($0) }
        return Goal(raw: o)
    }

    /// `readsAs(shape, binding)`: how its figures read: a count, a moving
    /// time, or a column's or a total's unit and places.
    private func readsAs(_ b: GoalBinding) -> [String] {
        [b.basis.rawValue, b.basis == .field && isMoving(b.key) ? "time" : "", b.unit, String(b.scale)]
    }

    // MARK: - Where it stands

    /// `currentFigure(goal, shape, ctx, entries)`: where a reach stands now, in
    /// the form's own figures (a measured one in its owner's unit, a time
    /// tracker's in hours), for a new checkpoint to start from; nil without
    /// entries or a reading.
    public func current(entries: [EntryRef]?, now: Date) -> Double? {
        guard let goal, Units.isString(goal.raw["type"], "reach"), let entries, !entries.isEmpty, let context = context(.reach) else { return nil }
        var t = shape.tracker
        t.value["goal"] = goal.json
        let status = GoalEngine(cal: model.cal, viewer: model.viewer).deriveGoalStatus(t, entries: entries, now: now)
        guard !status.indeterminate, let current = status.current, current.isFinite else { return nil }
        if context.substrate == .time { return current / 3600 }
        guard context.measured else { return current }
        return Figures.recordToDisplay(context.spec, current, (context.figure ?? FigureOpts()).merged(with: FigureOpts(owner: true)), viewer: model.viewer)
    }
}
