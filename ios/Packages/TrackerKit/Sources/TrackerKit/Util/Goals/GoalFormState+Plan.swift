// The goal editor's plan (D-30; docs/ios/port/12-screens-trackers.md §10.6
// "The plan", §13; `src/screens/tracker/settings/GoalPlanFields.jsx` and
// `GoalFields.jsx#planLook`): Counts, By when and the checkpoints, each edit
// giving the whole goal back.

import Foundation

public extension GoalFormState {
    /// The plan is offered: a reach that builds over time.
    func offersPlan(_ model: GoalFormModel) -> Bool { model.builds(form, context) }

    /// Counts is offered, and From a date chosen.
    func offersCounts(_ model: GoalFormModel) -> Bool { model.canCountFrom(form, context) }
    func countsFromDate(_ model: GoalFormModel) -> Bool { model.countsFrom(form, context) }

    /// The day the plan starts once it gets its first date or checkpoint; a
    /// goal that had a plan keeps its start.
    private func start(_ model: GoalFormModel, _ now: Date) -> String {
        if !form.startDate.isEmpty { return form.startDate }
        return form.planned ? "" : model.cal.dayKey(now)
    }

    // MARK: Counts and By when

    /// Everything, or From a date, which starts today unless it had a day.
    mutating func setCounts(fromDate: Bool, model: GoalFormModel, now: Date) -> Goal {
        let day = form.startDate.isEmpty ? model.cal.dayKey(now) : form.startDate
        return set(model) { form in
            form.countFrom = fromDate ? "start" : "all"
            if fromDate { form.startDate = day }
        }
    }

    /// From: an empty day is ignored.
    mutating func setStart(_ day: String, model: GoalFormModel) -> Goal? {
        day.isEmpty ? nil : set(model) { $0.startDate = day }
    }

    /// By when. Clearing it (`""`) leaves the checkpoints' dates as they are.
    mutating func setDeadline(_ day: String, model: GoalFormModel, now: Date) -> Goal {
        let start = start(model, now)
        return set(model) { form in
            form.deadline = day
            if !day.isEmpty { form.startDate = start }
        }
    }

    /// By when's hint once the day has passed, `""` before.
    func deadlineHint(_ model: GoalFormModel, now: Date) -> String {
        !form.deadline.isEmpty && Analytics.precedes(form.deadline, model.cal.dayKey(now)) ? "That date has gone by." : ""
    }

    // MARK: Checkpoints

    static let checkpointsFull = "That’s 12, the most a goal holds."

    var canAddCheckpoint: Bool { form.checkpoints.count < GoalPace.maxCheckpoints }

    /// A checkpoint's heading: its name, or "Checkpoint 2".
    static func checkpointTitle(_ row: CheckpointRow, at i: Int) -> String {
        let name = JSText.trim(row.name)
        return name.isEmpty ? "Checkpoint \(i + 1)" : name
    }

    mutating func setCheckpoint(_ i: Int, value: Double, model: GoalFormModel) -> Goal? {
        guard form.checkpoints.indices.contains(i) else { return nil }
        return set(model) { $0.checkpoints[i].value = jsNumberString(value) }
    }

    mutating func setCheckpoint(_ i: Int, name: String, model: GoalFormModel) -> Goal? {
        guard form.checkpoints.indices.contains(i) else { return nil }
        return set(model) { $0.checkpoints[i].name = name }
    }

    /// A day, or `""` to clear it. A day starts the plan.
    mutating func setCheckpoint(_ i: Int, date: String, model: GoalFormModel, now: Date) -> Goal? {
        guard form.checkpoints.indices.contains(i) else { return nil }
        let start = start(model, now)
        return set(model) { form in
            form.checkpoints[i].date = date
            if !date.isEmpty { form.startDate = start }
        }
    }

    /// Add a checkpoint: halfway on, from the last one or from where the goal
    /// stands (`current`). Its card (the last) takes focus; nil at 12.
    mutating func addCheckpoint(_ look: PlanLook, current: Double?, model: GoalFormModel, now: Date) -> Goal? {
        guard canAddCheckpoint else { return nil }
        let row = GoalFormModel.nextCheckpoint(form, context, decimals: look.stepper.decimals ?? 0, current: current)
        let start = start(model, now)
        return set(model) { form in
            form.checkpoints.append(row)
            form.startDate = start
        }
    }

    /// The page's Add a checkpoint opened this form: one added, once.
    mutating func addCheckpointOnOpen(_ look: PlanLook, current: Double?, model: GoalFormModel, now: Date) -> Goal? {
        guard takeAddOnOpen() else { return nil }
        return addCheckpoint(look, current: current, model: model, now: now)
    }

    /// A checkpoint taken out, and what its Undo puts back.
    struct RemovedCheckpoint: Sendable, Hashable {
        public let row: CheckpointRow
        public let index: Int

        public init(row: CheckpointRow, index: Int) {
            self.row = row
            self.index = index
        }

        /// "Removed Halfway".
        public var toast: String { "Removed \(GoalFormState.checkpointTitle(row, at: index))" }
    }

    /// Takes a checkpoint out. The view model holds its toast in `undo`, and
    /// focus goes to `focus(after:)`.
    mutating func removeCheckpoint(_ i: Int, model: GoalFormModel) -> (removed: RemovedCheckpoint, goal: Goal)? {
        guard form.checkpoints.indices.contains(i) else { return nil }
        let removed = RemovedCheckpoint(row: form.checkpoints[i], index: i)
        editRowIDs { $0.remove(at: i) }
        return (removed, set(model) { $0.checkpoints.remove(at: i) })
    }

    /// Undo: back at its old place in the list as it stands, its amount
    /// focused; nil when 12 are there already.
    mutating func restore(_ removed: RemovedCheckpoint, model: GoalFormModel) -> (index: Int, goal: Goal)? {
        guard canAddCheckpoint else { return nil }
        let count = form.checkpoints.count
        let at = min(removed.index, count)
        editRowIDs { ids in
            ids.add()
            ids.move(from: count, to: at)
        }
        return (at, set(model) { $0.checkpoints.insert(removed.row, at: at) })
    }

    /// The card whose Remove takes focus once card `i` went: the one now
    /// there, else the one before; nil for Add a checkpoint.
    func focus(after i: Int) -> Int? {
        if form.checkpoints.indices.contains(i) { return i }
        return form.checkpoints.indices.contains(i - 1) ? i - 1 : nil
    }

    // MARK: What the plan reads

    /// `planLook(gf, ctx)`: a checkpoint's stepper is the goal
    /// amount's own (a time tracker's in hours).
    struct PlanLook: Sendable, Hashable {
        public let stepper: GoalStepper
        /// The way there is down, a reading coming to its target.
        public let down: Bool
        /// The goal's target in the stepper's figures.
        public let target: Double
        /// Its figures are hours, said as a duration.
        public let hours: Bool

        public init(stepper: GoalStepper, down: Bool, target: Double, hours: Bool) {
            self.stepper = stepper
            self.down = down
            self.target = target
            self.hours = hours
        }

        /// The stepper's words: a time tracker's say "hour".
        public func less(locale: Locale) -> String { hours ? "1 hour less" : stepper.less(locale: locale) }
        public func more(locale: Locale) -> String { hours ? "1 hour more" : stepper.more(locale: locale) }

        /// A figure with its unit, for the marks: "24 books", "100h 30m".
        public func figure(_ value: Double, locale: Locale) -> String {
            if hours { return DurationText.formatDurationPadded(jsRound(value * 3600)) }
            let text = stepper.text(value, locale: locale), unit = stepper.unit(for: value)
            return unit.isEmpty ? text : "\(text) \(unit)"
        }
    }

    var planLook: PlanLook {
        if isTime {
            return PlanLook(stepper: GoalStepper(step: 1, min: 0, max: Self.timeHours["all"], unit: "h"), down: false,
                            target: Self.number(form.targetHours) + Self.number(form.targetMinutes) / 60, hours: true)
        }
        let measured = isCount ? nil : Self.measuredStepper(context)
        let stepper = GoalStepper(step: measured?.step ?? (isCount || context.scale == 0 ? 1 : 0.5),
                                  decimals: measured?.decimals, min: 0, max: context.bounds?.max,
                                  unit: GoalFormModel.goalUnit(context, 2), one: GoalFormModel.goalUnit(context, 1),
                                  format: measured?.format ?? .plain)
        return PlanLook(stepper: stepper, down: !isCount && form.direction == "decrease",
                        target: Self.number(form.targetValue), hours: false)
    }

    /// What is wrong with a checkpoint, under its amount and its date; `""`
    /// for nothing.
    struct CheckpointErrors: Sendable, Hashable {
        public let amount: String
        public let date: String

        public init(amount: String = "", date: String = "") {
            self.amount = amount
            self.date = date
        }
    }

    /// One per checkpoint. A marked one holds Save (`TrackerForm`'s
    /// checkpoint blocker).
    func checkpointErrors(_ look: PlanLook, model: GoalFormModel, now: Date) -> [CheckpointErrors] {
        let locale = model.locale
        func day(_ key: String) -> String { GoalPace.dayText(key, now: now, cal: model.cal, locale: locale) }
        return model.checkpointIssues(form, context, now: now).map { mark in
            switch mark.issue {
            case "past":
                CheckpointErrors(amount: "Make it \(look.down ? "more" : "less") than \(look.figure(look.target, locale: locale)).")
            case "order":
                CheckpointErrors(amount: "Make it \(look.down ? "less" : "more") than "
                    + "\(look.figure(mark.prior ?? 0, locale: locale)), the checkpoint dated before it.")
            case "late":
                CheckpointErrors(date: "Make it on or before \(day(form.deadline)).")
            case "early":
                CheckpointErrors(date: "Make it on or after \(day(model.startDay(form, now: now))).")
            default:
                CheckpointErrors()
            }
        }
    }

    /// A name to suggest while a checkpoint has none, by how far along the
    /// way it is; `""` for none.
    func nameExample(_ i: Int, look: PlanLook, current: Double?) -> String {
        guard form.checkpoints.indices.contains(i), JSText.trim(form.checkpoints[i].name).isEmpty else { return "" }
        let known = current.flatMap { $0.isFinite ? $0 : nil }
        return Self.checkpointNameExample(jsNumber(string: form.checkpoints[i].value),
                                          from: known ?? (look.down ? look.target * 1.1 : 0), target: look.target,
                                          used: Set(form.checkpoints.map { GoalText.jsLowerCase(JSText.trim($0.name)) }))
    }

    /// `nameExample(value, { from, target }, used)`: `used` in lower case.
    static func checkpointNameExample(_ value: Double, from: Double, target: Double, used: Set<String>) -> String {
        let span = target - from
        guard span != 0, !span.isNaN else { return "" }
        let share = (value - from) / span
        let pick = share >= 0.85 ? "The last stretch" : share >= 0.65 ? "Three quarters"
            : share >= 0.4 && share <= 0.6 ? "Halfway" : ""
        return used.contains(GoalText.jsLowerCase(pick)) ? "" : pick
    }
}
