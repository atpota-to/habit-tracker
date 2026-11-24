import Foundation
import Synchronization

// utils/project.js (04 §1.16, §2.18.1, §3.8): a project's steps with their
// linked completion derived, its weighted progress, the note a linked step
// prints, and the span its month ruler covers.
//
// A linked step never carries `done`: its completion is the linked
// tracker's goal, worked out here at each reading and never stored (01 §0
// fact 9). Every reader of a project's progress (the readings, the ledger,
// settings, the celebrations) counts through `projectSteps` or
// `projectProgress`, so a head, a row and a "Project complete" agree.
//
// The steps are read from the record's raw `milestones` list, as the JS
// reads them:
// - an item that is an object is that step;
// - any other item that is not `null` (a number, a string, a list) is a
//   step with nothing in it, not done, as the JS's `{ ...m }` of one is `{}`;
// - a `null` item is passed over, where the JS throws a TypeError;
// - a `milestones` that is not a list is no steps (the JS throws on one
//   that is truthy).
// A `trackerUri` that is truthy makes a linked step (`if (m.trackerUri)`);
// only a string can name a tracker, so a linked step whose `trackerUri` is
// anything else is broken, as its lookup by `===` finds none in the JS.

/// A step of a project with its completion resolved
/// (project.js#resolveMilestones: `{ ...m, done, linked, goalStatus,
/// broken, indeterminate }`).
///
/// `milestone` is the stored step as it was (unknown keys kept); `done` is
/// the resolved answer, which for a linked step is its tracker's goal and
/// not the stored `done`.
public struct ResolvedMilestone: Sendable, Hashable {
    /// The stored object, raw kept.
    public var milestone: Milestone
    /// A manual step's own `done` (JS `!!m.done`); a linked step's goal met.
    public var done: Bool
    /// The step names a tracker (`trackerUri` is truthy).
    public var linked: Bool
    /// The linked tracker's goal status; nil for a manual step and for a
    /// linked one whose tracker is missing.
    public var goalStatus: GoalStatus?
    /// A linked step whose tracker is missing, or has no goal (its data
    /// loaded).
    public var broken: Bool
    /// A linked step whose goal cannot be told yet (its entries are not
    /// loaded).
    public var indeterminate: Bool

    public init(milestone: Milestone, done: Bool, linked: Bool, goalStatus: GoalStatus? = nil, broken: Bool = false,
                indeterminate: Bool = false) {
        self.milestone = milestone
        self.done = done
        self.linked = linked
        self.goalStatus = goalStatus
        self.broken = broken
        self.indeterminate = indeterminate
    }

    public var id: String? { milestone.id }
    public var title: String? { milestone.title }
    /// The `trackerUri` the step names, when it is a string.
    public var trackerUri: String? { milestone.trackerUri }
}

/// A project's weighted completion (project.js#projectProgress).
///
/// `done` and `total` are sums of weights, not counts. `percent` is 0...1,
/// and NaN only for weights past what a double holds (`1e308` twice).
public struct ProjectProgress: Sendable, Hashable {
    public var percent: Double
    /// A step's goal could not be told: the reading is never a full 100%.
    public var indeterminate: Bool
    public var done: Double
    public var total: Double

    public init(percent: Double, indeterminate: Bool, done: Double, total: Double) {
        self.percent = percent
        self.indeterminate = indeterminate
        self.done = done
        self.total = total
    }

    /// Field by field, with NaN equal to NaN, so that a progress is equal
    /// to itself.
    public static func == (a: ProjectProgress, b: ProjectProgress) -> Bool {
        a.indeterminate == b.indeterminate && FigureEquality.same(a.percent, b.percent)
            && FigureEquality.same(a.done, b.done) && FigureEquality.same(a.total, b.total)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(indeterminate)
        for figure in [percent, done, total] { FigureEquality.hash(figure, into: &hasher) }
    }
}

/// The span a project's month ruler covers (project.js#projectSpan). Each
/// end is nil where the JS has an Invalid Date: a stored date that is no
/// date.
public struct ProjectSpan: Sendable, Hashable {
    public var start: Date?
    public var end: Date?

    public init(start: Date?, end: Date?) {
        self.start = start
        self.end = end
    }
}

/// project.js in one time zone.
///
/// `missingLinkCtx` warns once for each caller's name, as the JS does with
/// a module-level set. Here that set is the model's own (00 §6.2): copies of
/// one `ProjectModel` share it, so the app keeps one and hands it on.
public struct ProjectModel: Sendable {
    public let engine: GoalEngine
    /// Where the missing-context warning is written (00 §3.11, C-72).
    public let log: LogSink
    private let warned = WarnedCallers()

    public init(engine: GoalEngine, log: LogSink = .silent) {
        self.engine = engine
        self.log = log
    }

    public init(cal: JSCalendar, log: LogSink = .silent) {
        self.init(engine: GoalEngine(cal: cal), log: log)
    }

    public var cal: JSCalendar { engine.cal }

    // MARK: - Steps

    /// project.js#resolveMilestones: the project's steps in array order,
    /// each with its completion resolved.
    ///
    /// A manual step reads its own `done`. A linked step is done when its
    /// tracker's goal is met at `now`; broken when that tracker is not in
    /// `trackers`, or has no goal; indeterminate while the goal engine
    /// cannot tell (its entries missing from `entriesByTracker` read as not
    /// loaded).
    ///
    /// The JS judges a linked goal at the engine's own clock when no `now`
    /// is passed; here `now` is always the caller's (04 §0 fact 15).
    public func resolveMilestones(_ p: TrackerRef, trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:],
                                  now: Date) -> [ResolvedMilestone] {
        Self.steps(of: p).map { m in
            guard m.isLinked else {
                return ResolvedMilestone(milestone: m, done: jsTruthy(m.raw["done"]), linked: false)
            }
            guard let uri = m.raw["trackerUri"]?.stringValue, let linked = trackers.first(where: { $0.uri == uri }) else {
                return ResolvedMilestone(milestone: m, done: false, linked: true, broken: true)
            }
            let status = engine.deriveGoalStatus(linked, entries: entriesByTracker[uri], now: now)
            return ResolvedMilestone(milestone: m, done: status.met == true, linked: true, goalStatus: status,
                                     broken: !status.indeterminate && status.met == nil, indeterminate: status.indeterminate)
        }
    }

    /// The record's steps as the JS's `ms.map` meets them (the header says
    /// how an item that is not an object is read).
    static func steps(of p: TrackerRef) -> [Milestone] {
        (p.value["milestones"]?.arrayValue ?? []).compactMap { item in
            switch item {
            case .object(let object): Milestone(raw: object)
            case .null: nil
            default: Milestone()
            }
        }
    }

    /// project.js#stepsInOrder: steps in the order they are drawn. By
    /// `order`, a step without one at its place in the array, ties by the
    /// array. The one order every reader and every move in the store uses,
    /// so "move up" moves the step drawn above.
    ///
    /// A step's rank is `Number(order)` when that is finite and `order` is
    /// neither `null` nor `""`, else its index: `"2"` ranks 2, `true` 1, a
    /// missing or `"x"` order its index. Returns the same items, reordered.
    public static func stepsInOrder<M>(_ ms: [M], order: (M) -> JSONValue?) -> [M] {
        let ranked = ms.enumerated().map { index, m -> (m: M, i: Int, r: Double) in
            let o = order(m)
            let n = jsNumber(o)
            let usable = n.isFinite && o != JSONValue.null && o != JSONValue.string("")
            return (m, index, usable ? n : Double(index))
        }
        // `a.r - b.r || a.i - b.i`: the ranks are finite, so their
        // difference has the sign of `<` (and is 0 for 0 and -0).
        return ranked.stableSorted { a, b in a.r != b.r ? a.r < b.r : a.i < b.i }.map { $0.m }
    }

    /// `stepsInOrder` of stored steps.
    public static func stepsInOrder(_ ms: [Milestone]) -> [Milestone] {
        stepsInOrder(ms) { $0.raw["order"] }
    }

    /// `stepsInOrder` of resolved steps (the JS spreads the stored `order`
    /// into each).
    public static func stepsInOrder(_ ms: [ResolvedMilestone]) -> [ResolvedMilestone] {
        stepsInOrder(ms) { $0.milestone.raw["order"] }
    }

    /// `stepsInOrder` of a record's raw `milestones` list, as the store
    /// reorders it (JS `m?.order`: an item that is not an object has none,
    /// and keeps its index).
    public static func stepsInOrder(_ ms: [JSONValue]) -> [JSONValue] {
        stepsInOrder(ms) { $0.objectValue?["order"] }
    }

    /// project.js#missingLinkCtx: whether reading `p` needs the trackers and
    /// entries its linked steps point at. True when it has a linked step and
    /// no `ctx` was handed over. Warns once for each `where` (the caller's
    /// name) when so: without them a linked step reads as not done, and one
    /// screen would count it two ways.
    public func missingLinkCtx(_ p: TrackerRef, ctx: ProjectContext?, where caller: String = "project") -> Bool {
        // JS `(milestones || []).some((m) => m?.trackerUri)`.
        let linked = (p.value["milestones"]?.arrayValue ?? []).contains { jsTruthy($0.objectValue?["trackerUri"]) }
        let missing = linked && ctx == nil
        if missing, warned.first(caller) {
            log(.warning, "\(caller): a project with linked steps needs { trackers, entriesByTracker }; its linked steps read as not done")
        }
        return missing
    }

    /// project.js#projectSteps: a project's steps counted, linked steps
    /// resolved from `ctx`. Without one a linked step reads as broken, so
    /// not done, with a warning (`missingLinkCtx`).
    ///
    /// The JS hands the goal engine no moment here (its clock decides);
    /// `now` is that moment. `ctx.now` is not read, as the JS does not.
    public func projectSteps(_ p: TrackerRef, ctx: ProjectContext?, where caller: String = "projectSteps", now: Date)
        -> (done: Int, total: Int) {
        _ = missingLinkCtx(p, ctx: ctx, where: caller)
        let rows = resolveMilestones(p, trackers: ctx?.trackers ?? [], entriesByTracker: ctx?.entriesByTracker ?? [:], now: now)
        return (rows.filter(\.done).count, rows.count)
    }

    /// project.js#projectProgress: weighted completion. A step weighs
    /// `Number(weight)` when that is above 0, else 1. An indeterminate step
    /// stays in the total and out of the done, and makes the whole reading
    /// indeterminate, so it is never a false 100%.
    ///
    /// The JS hands the goal engine no moment here; `now` is that moment.
    public func projectProgress(_ p: TrackerRef, trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:],
                                now: Date) -> ProjectProgress {
        let rows = resolveMilestones(p, trackers: trackers, entriesByTracker: entriesByTracker, now: now)
        guard !rows.isEmpty else { return ProjectProgress(percent: 0, indeterminate: false, done: 0, total: 0) }
        var num = 0.0
        var den = 0.0
        var anyIndeterminate = false
        for row in rows {
            let weight = jsNumber(row.milestone.raw["weight"])
            let w = weight > 0 ? weight : 1
            den += w
            if row.indeterminate {
                anyIndeterminate = true
                continue
            }
            if row.done { num += w }
        }
        // `den ? num / den : 0`
        let percent = den != 0 && !den.isNaN ? num / den : 0
        return ProjectProgress(percent: percent, indeterminate: anyIndeterminate, done: num, total: den)
    }

    // MARK: - Words

    /// project.js#linkedNote: the note a linked step prints under its name,
    /// read and never stored (`Linked to Run, 14.1 / 20 km`), or why it
    /// cannot say. `""` for a manual step.
    public static func linkedNote(_ m: ResolvedMilestone, trackers: [TrackerRef] = []) -> String {
        guard m.linked else { return "" }
        let uri = m.milestone.raw["trackerUri"]?.stringValue
        guard let uri, let linked = trackers.first(where: { $0.uri == uri }) else { return "Linked, but that tracker is gone" }
        if m.indeterminate { return "Linked, still loading" }
        if m.broken { return "Linked, but that tracker has no goal" }
        let name = jsTruthyText(linked.value["name"]) ?? "a tracker"
        let label = m.goalStatus?.label ?? ""
        return "Linked to \(name)" + (label.isEmpty ? "" : ", \(label)")
    }

    // MARK: - The span

    /// project.js#projectSpan: the span a project's month ruler covers. From
    /// its `startDate`, else its earliest step date (a step's `doneAt`, else
    /// its `dueDate`), else `now`; to its `targetDate`, else its latest step
    /// date, else 30 days after `now` (30 × 86,400,000 ms, not a calendar
    /// month).
    ///
    /// The step dates are sorted as text, by UTF-16 code unit, as the JS's
    /// `sort()` sorts them. Each end is `new Date(x)` of what was picked: a
    /// string through `JSDate.parse` (nil where it is no date, and for the
    /// forms `JSDate.parse` leaves out, 01 §3.6), a number as milliseconds.
    /// `now` is read to the whole millisecond, as its round trip through
    /// `toISOString()` reads it.
    public func projectSpan(_ p: TrackerRef, now: Date) -> ProjectSpan {
        let v = p.value
        var dates: [JSONValue] = []
        for item in v["milestones"]?.arrayValue ?? [] {
            // `m.doneAt || m.dueDate`, kept when truthy: only an object holds either.
            guard let m = item.objectValue else { continue }
            let date = jsTruthy(m["doneAt"]) ? m["doneAt"] : m["dueDate"]
            if let date, jsTruthy(date) { dates.append(date) }
        }
        dates = dates.map { (value: $0, text: jsString($0)) }
            .stableSorted { $0.text.utf16.lexicographicallyPrecedes($1.text.utf16) }
            .map { $0.value }

        let nowMs = JSTime.ms(now)
        let start: Date?
        if let startDate = v["startDate"], jsTruthy(startDate) {
            start = jsNewDate(startDate)
        } else if let first = dates.first {
            start = jsNewDate(first)
        } else {
            start = JSTime.date(ms: nowMs)
        }
        let end: Date?
        if let targetDate = v["targetDate"], jsTruthy(targetDate) {
            end = jsNewDate(targetDate)
        } else if let last = dates.last {
            end = jsNewDate(last)
        } else {
            end = JSTime.date(ms: min(nowMs + 30 * JSTime.msPerDay, JSTime.maxMs))
        }
        return ProjectSpan(start: start, end: end)
    }

    /// JS `new Date(x)` of a record's value: a string (and a list, through
    /// its text) as `JSDate.parse` reads it, a number or a boolean as
    /// milliseconds (TimeClip), anything else an Invalid Date.
    private func jsNewDate(_ x: JSONValue) -> Date? {
        switch x {
        case .string(let text): return JSDate.parse(text, cal: cal)
        case .array: return JSDate.parse(jsString(x), cal: cal)
        case .int, .double, .bool, .null:
            let ms = jsNumber(x)
            guard ms.isFinite, abs(ms) <= JSTime.maxMs else { return nil }
            return JSTime.date(ms: ms.rounded(.towardZero) + 0)
        case .object: return nil
        }
    }
}

/// The callers `missingLinkCtx` has warned for (project.js's `warnedNoCtx`).
private final class WarnedCallers: Sendable {
    private let names = Mutex<Set<String>>([])

    /// True the first time `name` is asked about.
    func first(_ name: String) -> Bool {
        names.withLock { $0.insert(name).inserted }
    }
}
