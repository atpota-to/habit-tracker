// The goal editor's state: `src/hooks/useGoalForm.js`, and what
// `GoalFields.jsx` and `GoalPlanFields.jsx` keep to themselves
// (docs/ios/port/12-screens-trackers.md §10.6, §13; check-tracker-models'
// "hooks · useGoalForm", and §10.6's plan vectors, printed by Node 22 at noon
// UTC on 17 December 2026).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GoalFormStateTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let locale = Locale(identifier: "en_US")
    static let now = Date(timeIntervalSince1970: 1_797_508_800)
    static let model = GoalFormModel(cal: cal, locale: locale, viewer: UnitsViewer(system: .metric, did: "did:plc:test"))

    /// What a goal is on: a tracker's shape.
    static func context(_ type: GoalChoice, _ substrate: Substrate, _ input: InputMethod?, scale: Int = 0, unit: String = "",
                        rating: RatingDef? = nil, spec: JSONObject? = nil) -> GoalContext {
        model.context(type: type, substrate: substrate, inputMethod: input, scale: scale, unit: unit, rating: rating,
                      spec: spec.map { FigureHolder(uri: nil, value: $0) })
    }
    static func state(_ ctx: GoalContext, _ goal: JSONObject?) -> GoalFormState {
        GoalFormState(ctx, goal: goal.map(Goal.init(raw:)), model: model)
    }
    /// 24 books this year, by 31 December.
    static func books(_ goal: JSONObject = [:]) -> GoalFormState {
        state(context(.reach, .number, .value, unit: "books"), ([
            "type": "reach", "targetValue": 24, "aggregation": "sum", "direction": "increase",
            "deadline": "2026-12-31T12:00:00.000Z", "startDate": "2026-01-01T12:00:00.000Z",
        ] as JSONObject).merging(goal) { $1 })
    }
    static func rows(_ list: [(Double, String)]) -> [CheckpointRow] {
        list.map { CheckpointRow(value: jsNumberString($0.0), date: $0.1) }
    }

    // MARK: The form

    @Test func aKindShownIsReadBackWhole() {
        var ctx = Self.context(.limit, .number, .value)
        let limit: JSONObject = ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": ["frequency": "daily"]]
        var state = Self.state(ctx, limit)
        #expect(state.spanMin == 0 && state.spanMax == 4 && state.form.targetValue == "2")
        #expect(state.goal?.raw["type"] == "limit" && state.goal?.raw["targetValue"] == 2)

        // Limit changed to reach: a form of its own, never the old one's span.
        ctx = Self.context(.reach, .number, .value)
        let shown = state.show(ctx, goal: Goal(raw: limit), model: Self.model)
        #expect(state.spanMax == 10 && state.form.targetValue.isEmpty)
        guard case .normalised(let goal)? = shown else { return #expect(Bool(false), "a new kind is no edit") }
        #expect(goal.raw["type"] == "reach" && state.goal == goal)
    }

    @Test func editsGiveTheWholeGoalAndAnEchoChangesNothing() throws {
        let ctx = Self.context(.reach, .number, .value)
        var state = Self.state(ctx, ["type": "reach"])
        let goal = state.set(Self.model) { $0.targetValue = "5" }
        #expect(goal.raw["targetValue"] == 5 && goal.raw["type"] == "reach" && state.storedTarget == 5)
        // Mid-drag, nothing is given back.
        state.setQuiet { $0.targetValue = "7" }
        #expect(state.form.targetValue == "7" && state.goal == goal)
        // The parent echoes what it was given.
        var echo = goal
        echo.raw["targetValue"] = 7
        let nothing = state.show(ctx, goal: echo, model: Self.model)
        #expect(nothing == nil && state.spanMax == 10 && state.form.targetValue == "7")
        #expect(state.typed(fromPicker: 30) == "30")

        // Another scale on the same kind reads the goal again, as an edit.
        let again = state.show(Self.context(.reach, .number, .value, scale: 1), goal: echo, model: Self.model)
        guard case .edited(let read)? = again else { return #expect(Bool(false), "an edit") }
        #expect(read.raw["targetValue"] == 7 && state.form.targetValue == "0.7" && state.typed(fromPicker: 30) == "3")
    }

    @Test func aTimeGoalReadsItsDuration() {
        var state = Self.state(Self.context(.reach, .time, .clock), ["type": "reach", "targetValue": 8100, "aggregation": "sum"])
        #expect(state.isTime && state.durationWords == "That is 2h 15m.")
        #expect(state.amount(countsIn: "entries") == .time(hours: 2, minutes: 15, most: 9999))
        let goal = state.setTime(hours: 3, minutes: 30, model: Self.model)
        #expect(goal.raw["targetValue"] == 12600)
    }

    @Test func theMostHoursOfAPeriod() {
        let sum = [("day", 24.0), ("week", 168), ("month", 744), ("all", 9999), ("", 9999)]
        for (period, most) in sum {
            var state = Self.state(Self.context(.reach, .time, .clock), ["type": "reach", "targetValue": 3600])
            state.setQuiet { $0.aggregation = "sum"; $0.sumPeriod = period }
            #expect(state.mostHours == most)
            state.setQuiet { $0.aggregation = "mean" }
            #expect(state.mostHours == 168)
        }
        for (each, most) in [("daily", 24.0), ("weekly", 168), ("monthly", 744), ("", 168)] {
            var state = Self.state(Self.context(.limit, .time, .clock), ["type": "limit", "targetValue": 3600])
            state.setQuiet { $0.frequency = each }
            #expect(state.mostHours == most)
        }
    }

    @Test func aWorkoutsMovingTime() {
        let run: JSONObject = [
            "entryMode": "workout", "sport": "run",
            "fields": [["key": "distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
                       ["key": "moving", "type": "duration", "unit": "s", "scale": 0]],
        ]
        func context(_ type: GoalChoice, _ goal: JSONObject) -> GoalContext {
            let fields = (run["fields"]?.arrayValue ?? []).compactMap(\.objectValue).map(FieldDef.init(raw:))
            let binding = Self.model.resolveBinding(Goal(raw: goal), fields: fields,
                                                    subject: WorkoutSubject(substrate: "dataset", holder: run))
            return Self.model.context(type: type, substrate: .dataset, inputMethod: .form, binding: binding,
                                      spec: FigureHolder(uri: nil, value: run))
        }
        let weekly: JSONObject = ["type": "reach", "basis": "field", "key": "moving", "aggregation": "sum", "period": "week",
                                  "scope": "current", "targetValue": 18000]
        var reach = Self.state(context(.reach, weekly), weekly)
        #expect(reach.isMoving && reach.amount(countsIn: "runs") == .time(hours: 5, minutes: 0, most: 999))
        #expect(reach.pace(Self.model).isEmpty)
        let goal = reach.setTime(hours: 6, minutes: 5, model: Self.model)
        #expect(goal.raw["targetValue"] == 21900)

        // A range in minutes, over seconds.
        let hour: JSONObject = ["type": "range", "basis": "field", "key": "moving", "min": 1800, "max": 3600]
        var range = Self.state(context(.range, hour), hour)
        #expect(range.range.low == 30 && range.range.high == 60 && range.range.lowStepper.unit == "min")
        #expect(range.range.lowStepper.less(locale: Self.locale) == "5 min less" && range.range.highStepper.min == 30)
        let raised = range.setLow(75, model: Self.model)
        #expect(raised.raw["min"] == 4500 && raised.raw["max"] == 4500)
        let high = range.setHigh(90, model: Self.model)
        #expect(high.raw["max"] == 5400)
    }

    @Test func whatEachReachAsks() {
        let amount = Self.state(Self.context(.reach, .number, .value, unit: "km"), ["type": "reach", "targetValue": 20, "aggregation": "sum", "period": "week", "scope": "current"])
        #expect(amount.asksOver && !amount.asksAveragedOver && amount.asksCounting && amount.over == "week")
        #expect(amount.aggregations.map { GoalFormState.aggregationWords[$0] } == ["in total", "on average", "latest one"])
        var mean = amount
        _ = mean.set(Self.model) { $0.aggregation = "mean" }
        #expect(!mean.asksOver && mean.asksAveragedOver && mean.averagedOver == "week")
        let notes = Self.state(Self.context(.reach, .list, .note), ["type": "reach", "basis": "count", "targetValue": 40])
        #expect(notes.isCount && !notes.asksOver && !notes.asksAveragedOver && !notes.asksCounting && notes.storedTarget == 40)
        let streak = Self.state(Self.context(.streak, .number, .toggle), ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]])
        #expect(streak.times == 3 && streak.form.frequency == "weekly")
        #expect(GoalFormState.frequencies.map(\.label) == ["a day", "a week", "a month"])
        #expect(GoalFormState.sumPeriods.map(\.label) == ["a day", "a week", "a month", "in all"])
        #expect(GoalFormState.meanPeriods.map(\.label) == ["each week", "each month", "in all"])
        #expect(GoalFormState.counts.map(\.label) == ["Everything", "From a date"])
    }

    // MARK: The steppers

    @Test func aStepperInItsOwnWords() {
        func nudge(_ step: Double, _ unit: String) -> String { GoalStepper.nudges(step: step, unit: unit, locale: Self.locale).less }
        #expect(nudge(1, "glasses") == "1 glass less" && nudge(1, "entries") == "1 entry less" && nudge(1, "books") == "1 book less")
        #expect(nudge(0.5, "km") == "0.5 km less" && nudge(0.5, "books") == "0.5 books less" && nudge(1, "") == "1 less")
        // Not plurals, or too short to say.
        #expect(nudge(1, "press") == "1 press less" && nudge(1, "ms") == "1 ms less" && nudge(1, "boxes") == "1 box less")
        #expect(GoalStepper.nudges(step: 1, unit: "matches", locale: Self.locale).more == "1 match more")
        #expect(GoalStepper.fmt(1250, locale: Self.locale) == "1,250" && GoalStepper.fmt(5.25, locale: Self.locale) == "5.25"
            && GoalStepper.fmt(0.12345, locale: Self.locale) == "0.123")
    }

    @Test func theMeasuredStepper() throws {
        let km = Self.context(.reach, .number, .value, scale: 3, unit: "m", spec: ["unit": "m", "scale": 3, "dimension": "distance"])
        let step = try #require(GoalFormState.measuredStepper(km))
        #expect(step.unit == "km" && step.text(20, locale: Self.locale) == "20")
        #expect(GoalFormState.measuredStepper(Self.context(.reach, .number, .value, unit: "km")) == nil)
    }

    // MARK: The plan

    @Test func theCheckpointsStepper() {
        let us = Self.locale
        let books = Self.books().planLook(countsIn: "entries")
        #expect(books.stepper.step == 1 && books.less(locale: us) == "1 book less" && books.more(locale: us) == "1 book more"
            && books.figure(24, locale: us) == "24 books")

        let weight = Self.weight().planLook(countsIn: "entries")
        #expect(weight.stepper.step == 0.5 && weight.less(locale: us) == "0.5 kg less" && weight.down
            && weight.figure(75, locale: us) == "75 kg")

        let notes = Self.state(Self.context(.reach, .list, .note), ["type": "reach", "basis": "count", "targetValue": 40])
            .planLook(countsIn: "notes")
        #expect(notes.less(locale: us) == "1 note less" && notes.figure(40, locale: us) == "40 notes")
        let matches = Self.state(Self.context(.reach, .game, .scorecard), ["type": "reach", "basis": "count", "targetValue": 20])
            .planLook(countsIn: "matches")
        #expect(matches.less(locale: us) == "1 match less" && matches.figure(20, locale: us) == "20 matches")

        let time = Self.time().planLook(countsIn: "entries")
        #expect(time.stepper.max == 9999 && time.target == 100.5 && time.figure(time.target, locale: us) == "100h 30m"
            && time.less(locale: us) == "1 hour less" && time.hours)

        let metres = Self.state(Self.context(.reach, .number, .value, scale: 3, unit: "m",
                                             spec: ["unit": "m", "scale": 3, "dimension": "distance"]),
                                ["type": "reach", "targetValue": 400_000_000, "aggregation": "sum"]).planLook(countsIn: "entries")
        #expect(metres.stepper.step == 0.1 && metres.stepper.decimals == 2 && metres.less(locale: us) == "0.1 km less"
            && metres.stepper.text(12.345, locale: us) == "12.35" && metres.figure(metres.target, locale: us) == "400 km")

        let rating = Self.state(Self.context(.reach, .number, .rating, rating: RatingDef(raw: ["min": 1, "max": 5])),
                                ["type": "reach", "targetValue": 4, "aggregation": "latest"]).planLook(countsIn: "entries")
        #expect(rating.less(locale: us) == "1 less" && rating.stepper.max == 5 && rating.figure(4, locale: us) == "4")
    }

    static func weight(_ goal: JSONObject = [:]) -> GoalFormState {
        state(context(.reach, .number, .value, scale: 1, unit: "kg"), ([
            "type": "reach", "targetValue": 750, "aggregation": "latest", "direction": "decrease",
            "startDate": "2026-10-01T12:00:00.000Z",
        ] as JSONObject).merging(goal) { $1 })
    }
    static func time() -> GoalFormState {
        state(context(.reach, .time, .clock), ["type": "reach", "targetValue": 361_800, "aggregation": "sum"])
    }

    @Test func whatIsWrongWithACheckpoint() {
        func errors(_ state: GoalFormState, _ list: [(Double, String)]) -> [GoalFormState.CheckpointErrors] {
            var state = state
            state.setQuiet { $0.checkpoints = Self.rows(list) }
            return state.checkpointErrors(state.planLook(countsIn: "entries"), model: Self.model, now: Self.now)
        }
        #expect(errors(Self.books(), [(24, ""), (10, "2027-01-02"), (12, "2026-06-01"), (10, "2026-08-01")]) == [
            .init(amount: "Make it less than 24 books."), .init(date: "Make it on or before Dec 31."), .init(),
            .init(amount: "Make it more than 12 books, the checkpoint dated before it."),
        ])
        let fresh = Self.state(Self.context(.reach, .number, .value, unit: "books"), ["type": "reach", "targetValue": 24])
        #expect(errors(fresh, [(12, "2026-12-01")]) == [.init(date: "Make it on or after Dec 17.")])
        #expect(errors(Self.weight(), [(74, "")]) == [.init(amount: "Make it more than 75 kg.")])
        #expect(errors(Self.weight(), [(80, "2026-11-01"), (81, "2026-12-01")])
            == [.init(), .init(amount: "Make it less than 80 kg, the checkpoint dated before it.")])
        #expect(errors(Self.time(), [(100.5, "")]) == [.init(amount: "Make it less than 100h 30m.")])
    }

    @Test func aNameToSuggest() {
        func example(_ v: Double, _ from: Double, _ target: Double, _ used: Set<String> = []) -> String {
            GoalFormState.checkpointNameExample(v, from: from, target: target, used: used)
        }
        let along: [(Double, String)] = [(9, ""), (12, "Halfway"), (14.4, "Halfway"), (15, ""), (15.6, "Three quarters"),
                                         (20, "Three quarters"), (20.4, "The last stretch"), (24, "The last stretch")]
        for (v, want) in along { #expect(example(v, 0, 24) == want) }
        #expect(example(19.5, 15, 24) == "Halfway" && example(12, 0, 24, ["halfway"]).isEmpty)
        #expect(example(73.5, 77, 70) == "Halfway" && example(75, 80, 70) == "Halfway" && example(72, 80, 70) == "Three quarters")
        #expect(example(5, 5, 5).isEmpty)

        var state = Self.books()
        state.setQuiet { $0.checkpoints = [CheckpointRow(value: "12", name: "HALFWAY"), CheckpointRow(value: "12"), CheckpointRow(value: "18")] }
        let look = state.planLook(countsIn: "entries")
        #expect((0 ..< 4).map { state.nameExample($0, look: look, current: nil) } == ["", "", "Three quarters", ""])
        // From where the goal stands; coming down with nothing logged, from a
        // tenth over.
        #expect(state.nameExample(2, look: look, current: 12) == "", "Halfway is taken")
        #expect(state.nameExample(2, look: look, current: .nan) == "Three quarters")
        state.setQuiet { $0.checkpoints.remove(at: 0) }
        #expect(state.nameExample(1, look: look, current: 12) == "Halfway")
        var weight = Self.weight()
        weight.setQuiet { $0.checkpoints = [CheckpointRow(value: "78.5")] }
        #expect(weight.nameExample(0, look: weight.planLook(countsIn: "entries"), current: nil) == "Halfway")
    }

    @Test func addingStampsThePlansStartOnce() throws {
        var state = Self.state(Self.context(.reach, .number, .value, unit: "books"), ["type": "reach", "targetValue": 24])
        let look = state.planLook(countsIn: "entries")
        #expect(state.offersPlan(Self.model) && state.canAddCheckpoint)
        let firstResult = state.addCheckpoint(look, current: nil, model: Self.model, now: Self.now)
        let first = try #require(firstResult)
        #expect(state.form.checkpoints.map(\.value) == ["12"] && state.form.startDate == "2026-12-17")
        #expect(first.raw["startDate"] == "2026-12-17T12:00:00.000Z" && first.raw["checkpoints"] == [["value": 12]])

        var logged = Self.books()
        _ = logged.addCheckpoint(look, current: 15, model: Self.model, now: Self.now)
        #expect(logged.form.checkpoints.map(\.value) == ["20"] && logged.form.startDate == "2026-01-01")

        for _ in 0 ..< 11 { _ = state.addCheckpoint(look, current: nil, model: Self.model, now: Self.now) }
        let full = state.addCheckpoint(look, current: nil, model: Self.model, now: Self.now)
        #expect(state.form.checkpoints.count == 12 && !state.canAddCheckpoint && full == nil)
        #expect(GoalFormState.checkpointsFull == "That’s 12, the most a goal holds.")
        #expect(Set(state.rowIDs.ids).count == 12)
    }

    @Test func openedToAddOneAddsItOnce() {
        var state = Self.books()
        let look = state.planLook(countsIn: "entries")
        let once = state.addCheckpointOnOpen(look, current: nil, model: Self.model, now: Self.now)
        let twice = state.addCheckpointOnOpen(look, current: nil, model: Self.model, now: Self.now)
        #expect(once != nil && twice == nil && state.form.checkpoints.count == 1)
    }

    @Test func aCheckpointsEdits() {
        var state = Self.state(Self.context(.reach, .number, .value, unit: "books"), ["type": "reach", "targetValue": 24])
        _ = state.addCheckpoint(state.planLook(countsIn: "entries"), current: nil, model: Self.model, now: Self.now)
        state.setQuiet { $0.startDate = "" }
        let value = state.setCheckpoint(0, value: 9, model: Self.model), name = state.setCheckpoint(0, name: "Nine", model: Self.model)
        // Neither starts the plan; a day does.
        #expect(value != nil && name != nil && state.form.startDate.isEmpty)
        let dated = state.setCheckpoint(0, date: "2026-12-24", model: Self.model, now: Self.now)
        #expect(dated != nil && state.form.startDate == "2026-12-17" && state.form.checkpoints[0].date == "2026-12-24")
        _ = state.setCheckpoint(0, date: "", model: Self.model, now: Self.now)
        #expect(state.form.checkpoints[0].date.isEmpty && state.form.checkpoints[0].name == "Nine")
        let past = [state.setCheckpoint(3, value: 1, model: Self.model), state.setCheckpoint(3, name: "", model: Self.model),
                    state.setCheckpoint(-1, date: "", model: Self.model, now: Self.now)]
        #expect(past == [nil, nil, nil])
        #expect(GoalFormState.checkpointTitle(CheckpointRow(name: " Nine "), at: 0) == "Nine"
            && GoalFormState.checkpointTitle(CheckpointRow(name: " "), at: 1) == "Checkpoint 2")
    }

    @Test func removingOneAndItsUndo() throws {
        var state = Self.books()
        state.setQuiet { $0.checkpoints = [CheckpointRow(value: "6"), CheckpointRow(value: "12", name: "Halfway"), CheckpointRow(value: "18")] }
        let ids = state.rowIDs.ids
        let removedResult = state.removeCheckpoint(1, model: Self.model)
        let (removed, goal) = try #require(removedResult)
        #expect(removed.toast == "Removed Halfway" && goal.raw["checkpoints"]?.arrayValue?.count == 2)
        #expect(state.rowIDs.ids == [ids[0], ids[2]])
        #expect(state.focus(after: 1) == 1 && state.focus(after: 2) == 1 && state.focus(after: 3) == nil)

        let backResult = state.restore(removed, model: Self.model)
        let back = try #require(backResult)
        #expect(back.index == 1 && state.form.checkpoints.map(\.value) == ["6", "12", "18"])
        #expect(state.rowIDs.ids[0] == ids[0] && state.rowIDs.ids[2] == ids[2] && !ids.contains(state.rowIDs.ids[1]))

        // Fewer rows than when it went: at the end. Twelve already: nothing.
        let lastResult = state.removeCheckpoint(2, model: Self.model)
        let last = try #require(lastResult).removed
        #expect(last.toast == "Removed Checkpoint 3")
        state.setQuiet { $0.checkpoints = [] }
        #expect(state.focus(after: 0) == nil)
        let endResult = state.restore(last, model: Self.model)
        let end = try #require(endResult)
        #expect(end.index == 0)
        state.setQuiet { $0.checkpoints = Array(repeating: CheckpointRow(value: "1"), count: 12) }
        let full = state.restore(last, model: Self.model), none = state.removeCheckpoint(12, model: Self.model)?.removed
        #expect(full == nil && none == nil)
    }

    @Test func countsAndByWhen() {
        var state = Self.state(Self.context(.reach, .number, .value, unit: "books"),
                               ["type": "reach", "targetValue": 24, "aggregation": "sum"])
        #expect(state.offersCounts(Self.model) && !state.countsFromDate(Self.model))
        let from = state.setCounts(fromDate: true, model: Self.model, now: Self.now)
        #expect(state.countsFromDate(Self.model) && from.raw["countFrom"] == "start" && from.raw["startDate"] == "2026-12-17T12:00:00.000Z")
        let moved = state.setStart("2026-11-01", model: Self.model), cleared = state.setStart("", model: Self.model)
        #expect(moved?.raw["startDate"] == "2026-11-01T12:00:00.000Z" && cleared == nil && state.form.startDate == "2026-11-01")
        let all = state.setCounts(fromDate: false, model: Self.model, now: Self.now)
        #expect(all.raw["countFrom"] == nil)

        let by = state.setDeadline("2026-12-31", model: Self.model, now: Self.now)
        #expect(by.raw["deadline"] == "2026-12-31T12:00:00.000Z" && state.form.startDate == "2026-11-01")
        #expect(state.deadlineHint(Self.model, now: Self.now).isEmpty)
        _ = state.setDeadline("2026-12-16", model: Self.model, now: Self.now)
        #expect(state.deadlineHint(Self.model, now: Self.now) == "That date has gone by.")
        // Clearing the date leaves the checkpoints'.
        state.setQuiet { $0.checkpoints = Self.rows([(12, "2026-12-10")]) }
        let none = state.setDeadline("", model: Self.model, now: Self.now)
        #expect(none.raw["deadline"] == nil && state.form.checkpoints[0].date == "2026-12-10")

        // A weekly target builds nothing over time, so it has no plan.
        let weekly = Self.state(Self.context(.reach, .number, .value), ["type": "reach", "targetValue": 5, "aggregation": "sum", "period": "week", "scope": "current"])
        #expect(!weekly.offersPlan(Self.model))
    }
}
