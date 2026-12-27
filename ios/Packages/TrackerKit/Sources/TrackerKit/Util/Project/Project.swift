// Project readers (docs/ios/port/04-utils-core.md §1.16, §2.18.1, §3.8;
// `src/utils/project.js`): a project's steps with their linked completion
// derived, its weighted progress, the note a linked step prints, and the span
// its month ruler covers. A linked step never carries `done`: its completion
// is the linked tracker's goal, worked out here and never stored.
//
// PRIVATE FIELDS (D-26). A linked form's goal may read a column kept in the
// owner's personal space. Until this session has read those parts, or where
// they can't be read here, a goal worked out from its rows is a guess, never
// "done": `goalPartsHold` is the one rule every goal reader asks, and a held
// goal is worked out from nothing (`deriveGoalStatus(entries: nil)`).
//
// THE CLOCK. The JS leaves `now` out where its goal engine reads the real
// one; here every reader of a goal takes it (C-31).
//
// THE WARNING. `missingLinkCtx` says that a caller left out the trackers its
// linked steps point at. The JS says it once per caller; here the sink does
// (`LogSink.once()`, 00 §3.11).

import Foundation

/// A step as `resolveMilestones` reads it.
public struct ResolvedMilestone: Sendable, Hashable {
    /// The stored step, its own keys kept.
    public var milestone: Milestone
    public var done: Bool
    public var linked: Bool
    /// The linked tracker's goal, worked out; nil for a manual step or a
    /// tracker that is gone.
    public var goalStatus: GoalStatus?
    /// The linked tracker is gone, or has no goal.
    public var broken: Bool
    /// The goal can't be told yet.
    public var indeterminate: Bool
    /// Why its goal waits for the private parts; nil when it doesn't.
    public var held: PartsHold?

    public init(milestone: Milestone, done: Bool, linked: Bool = false, goalStatus: GoalStatus? = nil,
                broken: Bool = false, indeterminate: Bool = false, held: PartsHold? = nil) {
        self.milestone = milestone
        self.done = done
        self.linked = linked
        self.goalStatus = goalStatus
        self.broken = broken
        self.indeterminate = indeterminate
        self.held = held
    }
}

/// Weighted completion.
public struct ProjectProgress: Sendable, Hashable {
    /// 0…1.
    public var percent: Double
    public var indeterminate: Bool
    /// The weight of the steps done, and of them all.
    public var done: Double
    public var total: Double

    public init(percent: Double, indeterminate: Bool, done: Double, total: Double) {
        self.percent = percent
        self.indeterminate = indeterminate
        self.done = done
        self.total = total
    }
}

public struct ProjectModel: Sendable {
    public let engine: GoalEngine
    public let log: LogSink

    public init(engine: GoalEngine, log: LogSink) {
        self.engine = engine
        self.log = log
    }

    /// `goalPartsHold(tracker, entries, partsState)`: whether a tracker's goal
    /// must wait for its private parts. nil when it can be worked out from
    /// `entries` as they are: it reads no private column, nothing is logged,
    /// or the parts are read.
    public static func goalPartsHold(_ t: TrackerRef?, entries: [EntryRef]?,
                                     partsState: PartsState = PartsState()) -> PartsHold? {
        guard let entries, !entries.isEmpty, FieldPrivacy.goalReadsPrivate(t) else { return nil }
        return FieldPrivacy.privatePartsHold(t, entries: entries, state: partsState)
    }

    /// The stored steps, in the order they are stored.
    private static func milestones(_ p: TrackerRef) -> [Milestone] {
        (p.value["milestones"]?.arrayValue ?? []).compactMap(Milestone.init(json:))
    }

    /// The tracker a step links to (JS `t.uri === m.trackerUri`).
    static func linkedTracker(_ m: Milestone, _ trackers: [TrackerRef]) -> TrackerRef? {
        guard let uri = m.trackerUri else { return nil }
        return trackers.first { JSText.utf8Equal($0.uri, uri) }
    }

    /// `resolveMilestones(project, trackers, entriesByTracker, now,
    /// { partsState })`: a linked step is done when its tracker's goal is met;
    /// broken when that tracker is gone or has no goal; indeterminate while
    /// the goal can't be told, and while it waits for private parts (`held`).
    public func resolveMilestones(_ p: TrackerRef, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]],
                                  now: Date, partsState: PartsState = PartsState()) -> [ResolvedMilestone] {
        Self.milestones(p).map { m in
            guard m.isLinked else { return ResolvedMilestone(milestone: m, done: jsTruthy(m.raw["done"])) }
            guard let linked = Self.linkedTracker(m, trackers) else {
                return ResolvedMilestone(milestone: m, done: false, linked: true, broken: true)
            }
            let entries = Analytics.codeUnitLookup(entriesByTracker, linked.uri)
            let held = Self.goalPartsHold(linked, entries: entries, partsState: partsState)
            let status = engine.deriveGoalStatus(linked, entries: held == nil ? entries : nil, now: now)
            return ResolvedMilestone(milestone: m, done: status.met == true, linked: true, goalStatus: status,
                                     broken: !status.indeterminate && status.met == nil,
                                     indeterminate: status.indeterminate, held: held)
        }
    }

    /// `stepsInOrder(milestones)`: the order steps are drawn and moved in: by
    /// `order`, a step without one at its place in the list, ties by the list.
    public static func stepsInOrder<M>(_ ms: [M], order: (M) -> JSONValue?) -> [M] {
        ms.enumerated().map { i, m in (m: m, rank: stepRank(order(m), at: i)) }
            .stableSorted { $0.rank < $1.rank }
            .map(\.m)
    }

    /// `stepRank(m, i)`: a step's `order`, or its place where that is no number.
    static func stepRank(_ order: JSONValue?, at place: Int) -> Double {
        let n = Units.isNullish(order) || Units.isString(order, "") ? .nan : jsNumber(order)
        return n.isFinite ? n : Double(place)
    }

    /// `missingLinkCtx(project, ctx, where)`: does reading the project need
    /// trackers the caller didn't pass? Says so, naming the caller.
    @discardableResult
    public func missingLinkCtx(_ p: TrackerRef, ctx: ProjectContext?, where caller: String = "project") -> Bool {
        guard ctx == nil, Self.milestones(p).contains(where: \.isLinked) else { return false }
        log(.warning, "\(caller): a project with linked steps needs { trackers, entriesByTracker }; "
            + "its linked steps read as not done")
        return true
    }

    /// `projectSteps(project, ctx, where)`: the steps counted, linked ones
    /// worked out. Every reader of a project's progress counts through here,
    /// so a head, a row and "Project complete" agree.
    public func projectSteps(_ p: TrackerRef, ctx: ProjectContext?, where caller: String = "projectSteps",
                             now: Date) -> (done: Int, total: Int) {
        missingLinkCtx(p, ctx: ctx, where: caller)
        let rows = resolveMilestones(p, trackers: ctx?.trackers ?? [], entriesByTracker: ctx?.entriesByTracker ?? [:],
                                     now: now, partsState: ctx?.partsState ?? PartsState())
        return (rows.count(where: \.done), rows.count)
    }

    /// `projectProgress(project, trackers, entriesByTracker, { partsState })`:
    /// weighted completion. An indeterminate step stays in the whole and out
    /// of what is done, and makes the reading indeterminate: never a false
    /// 100%.
    public func projectProgress(_ p: TrackerRef, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]],
                                now: Date, partsState: PartsState = PartsState()) -> ProjectProgress {
        Self.progress(resolveMilestones(p, trackers: trackers, entriesByTracker: entriesByTracker, now: now,
                                        partsState: partsState))
    }

    /// The same over steps already worked out.
    static func progress(_ rows: [ResolvedMilestone]) -> ProjectProgress {
        var done = 0.0
        var total = 0.0
        for r in rows {
            let own = jsNumber(r.milestone.raw["weight"])
            let weight = own > 0 ? own : 1
            total += weight
            if r.done, !r.indeterminate { done += weight }
        }
        return ProjectProgress(percent: total == 0 ? 0 : done / total, indeterminate: rows.contains(where: \.indeterminate),
                               done: done, total: total)
    }

    /// A linked tracker's name in a step's line.
    static func linkedName(_ t: TrackerRef) -> String {
        let name = Connections.text(t.value["name"])
        return name.isEmpty ? "a tracker" : name
    }

    /// `linkedNote(m, trackers)`: "Linked to Run, 14.1 / 20 km", or why it
    /// can't say; `""` for a manual step.
    public static func linkedNote(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String {
        guard m.linked else { return "" }
        guard let linked = linkedTracker(m.milestone, trackers) else { return "Linked, but that tracker is gone" }
        if m.held == .unavailable {
            return "Linked to \(linkedName(linked)), kept in your private space, which isn\u{2019}t available here"
        }
        if m.indeterminate { return "Linked, still loading" }
        if m.broken { return "Linked, but that tracker has no goal" }
        let label = m.goalStatus?.label ?? ""
        return "Linked to \(linkedName(linked))\(label.isEmpty ? "" : ", \(label)")"
    }

    /// `projectSpan(project, now)`: what the month ruler covers: the start
    /// date, else the earliest step date (done or due), else now; to the
    /// target date, else the latest step date, else 30 days from now. nil for
    /// a stored date that doesn't parse (an Invalid Date).
    public func projectSpan(_ p: TrackerRef, now: Date) -> (start: Date?, end: Date?) {
        let v = p.value
        let dates = Self.milestones(p)
            .compactMap { m in [m.raw["doneAt"], m.raw["dueDate"]].compactMap(\.self).first { jsTruthy($0) } }
            .stableSorted { Analytics.precedes(jsString($0), jsString($1)) }
        func date(_ own: JSONValue?, _ step: JSONValue?, _ fallback: Int) -> Date? {
            if jsTruthy(own) { return GoalText.jsNewDate(own, cal: engine.cal) }
            if let step { return GoalText.jsNewDate(step, cal: engine.cal) }
            return JSEpoch.date(ms: fallback)
        }
        let ms = JSEpoch.ms(now)
        return (date(v["startDate"], dates.first, ms), date(v["targetDate"], dates.last, ms + 30 * JSEpoch.msPerDay))
    }
}
