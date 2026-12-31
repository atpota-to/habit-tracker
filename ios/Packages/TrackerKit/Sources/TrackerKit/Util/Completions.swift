// Completions (docs/ios/port/04-utils-core.md §1.18, §2.18.3, §3.8;
// `src/utils/completions.js`): what just finished: a goal first met, a project
// reaching all its steps, a checkpoint first reached, a yes-or-no habit
// passing a streak milestone. A snapshot and a diff: the first snapshot
// celebrates nothing, a tracker first seen complete is no transition, and an
// archived one is skipped. Met is derived, never stored.
//
// PRIVATE FIELDS (D-26). A goal, or a project's linked step, waiting for its
// private parts is unknown: the snapshot keeps what the one before said, or
// leaves the tracker out, so reading the parts never reads as a completion
// just made.
//
// LOADS. What a load brings in was logged on another device or in another app,
// not just now on this one, so it is never a completion (`rebaseOnLoad`).
//
// EDITS (D-30). A goal whose shape changed since the snapshot before (a lower
// target, Start again and its Undo) takes where it stands as the new
// baseline, goal and checkpoints alike.

import Foundation

/// A checkpoint of a goal's plan in a snapshot.
public struct CheckpointMark: Sendable, Hashable {
    /// Its figure and its day (`checkpointKey`).
    public var key: String
    public var reached: Bool
    public var name: String

    public init(key: String, reached: Bool, name: String) {
        self.key = key
        self.reached = reached
        self.name = name
    }
}

/// Where every live tracker stands. `order` is the trackers `met` holds, in
/// their order: the JS's `Map` keeps it, and the events come out in it.
public struct CompletionSnapshot: Sendable, Hashable {
    public var order: [String]
    /// The goal met, or the project complete. A held one is left out.
    public var met: [String: Bool]
    /// Each yes-or-no's streak milestone, 0 for none.
    public var streaks: [String: Int]
    /// Each plan's checkpoints, in its order, a key once.
    public var checkpoints: [String: [CheckpointMark]]
    /// Each goal's shape (`goalSignature`).
    public var goals: [String: String]

    public init(order: [String] = [], met: [String: Bool] = [:], streaks: [String: Int] = [:],
                checkpoints: [String: [CheckpointMark]] = [:], goals: [String: String] = [:]) {
        self.order = order
        self.met = met
        self.streaks = streaks
        self.checkpoints = checkpoints
        self.goals = goals
    }
}

public enum CompletionKind: String, Sendable, Hashable { case goal, project, streak, checkpoint }

public struct CompletionEvent: Sendable, Hashable {
    public var kind: CompletionKind
    public var uri: String
    /// A streak's days.
    public var milestone: Int?
    /// A checkpoint's.
    public var key: String?
    public var name: String?

    public init(kind: CompletionKind, uri: String, milestone: Int? = nil, key: String? = nil, name: String? = nil) {
        self.kind = kind
        self.uri = uri
        self.milestone = milestone
        self.key = key
        self.name = name
    }
}

public struct Completions: Sendable {
    public let engine: GoalEngine
    public let project: ProjectModel
    public let metrics: Metrics

    public init(engine: GoalEngine, project: ProjectModel, metrics: Metrics) {
        self.engine = engine
        self.project = project
        self.metrics = metrics
    }

    /// What each tracker last came to. One that follows an account keeps it from
    /// one snapshot to the next: a change reads the trackers it changed.
    public final class Memory {
        fileprivate struct Context: Equatable { var day: String, zone: TimeZone, viewer: UnitsViewer, parts: PartsState }
        fileprivate var trackers = TrackerMemory<Context, Standing>()

        public init() {}
    }

    /// Where one tracker stands, whatever stood before. A goal's shape is nil
    /// for none, `met` while it waits for its private parts, and a streak for
    /// any but a yes or no.
    fileprivate struct Standing {
        var goal: String?
        var met: Bool?
        var checkpoints: [CheckpointMark]?
        var hasPlan = false
        var streak: Int?
    }

    /// `completionSnapshot(trackers, entriesByTracker, { partsState, prev,
    /// now })`: where every live tracker stands at `now`. `prev` is the
    /// snapshot before, whose word a held goal keeps.
    public func snapshot(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date,
                         partsState: PartsState = PartsState(), prev: CompletionSnapshot? = nil, memory: Memory = Memory()) -> CompletionSnapshot {
        var out = CompletionSnapshot()
        // A goal is read at its day, never at the time of day.
        memory.trackers.begin(Memory.Context(day: engine.cal.dayKey(now), zone: engine.cal.timeZone, viewer: engine.viewer, parts: partsState),
                              count: trackers.count)
        for t in trackers where !jsTruthy(t.value["archivedAt"]) {
            let uri = t.uri
            let entries = Analytics.codeUnitLookup(byTracker, uri) ?? []
            let one: Standing
            if t.substrate == .project {
                // Its linked steps are other trackers' goals.
                let steps = project.resolveMilestones(t, trackers: trackers, entriesByTracker: byTracker, now: now,
                                                      partsState: partsState)
                let p = ProjectModel.progress(steps), held = p.indeterminate && steps.contains { $0.held != nil }
                one = Standing(met: held ? nil : !p.indeterminate && p.percent >= 1 && p.total > 0)
            } else {
                one = memory.trackers.value(uri, t, entries) { standing(t, entries, now: now, partsState: partsState) }
            }
            if let goal = one.goal { out.goals[uri] = goal }
            if let met = one.met ?? prev?.met[uri], out.met.updateValue(met, forKey: uri) == nil { out.order.append(uri) }
            if one.hasPlan, let marks = one.met == nil ? prev?.checkpoints[uri] : one.checkpoints { out.checkpoints[uri] = marks }
            if let streak = one.streak { out.streaks[uri] = streak }
        }
        return out
    }

    private func standing(_ t: TrackerRef, _ entries: [EntryRef], now: Date, partsState: PartsState) -> Standing {
        var out = Standing(met: false)
        var held = false
        if jsTruthy(t.goal?.raw["type"]) {
            out.goal = Self.goalSignature(t.goal)
            held = ProjectModel.goalPartsHold(t, entries: entries, partsState: partsState) != nil
            out.met = held ? nil : engine.deriveGoalStatus(t, entries: entries, now: now).met == true
        }
        if !GoalPace.checkpointsOf(t.goal).isEmpty, GoalPace.hasPlan(t, cal: engine.cal) {
            out.hasPlan = true
            if !held {
                out.checkpoints = GoalPace.goalPlan(t, entries: entries, now: now, cal: engine.cal, viewer: engine.viewer).map(Self.marks)
            }
        }
        if t.substrate == .number, t.inputMethod == .toggle {
            out.streak = Metrics.streakMilestone(metrics.habitStreak(entries.map(\.dayValue), now: now))
        }
        return out
    }

    /// A plan's checkpoints as a JS `Map` holds them: a repeated key keeps its
    /// first place and its last value.
    private static func marks(_ plan: GoalPace.Plan) -> [CheckpointMark] {
        var out: [CheckpointMark] = []
        for c in plan.checkpoints {
            let mark = CheckpointMark(key: checkpointKey(value: c.value, date: c.date), reached: c.state == .reached,
                                      name: c.name)
            if let i = out.firstIndex(where: { $0.key == mark.key }) { out[i] = mark } else { out.append(mark) }
        }
        return out
    }

    /// `goalSignature(goal)`: a goal's shape as a string, its keys in order,
    /// so the same goal reads the same however its record was written.
    public static func goalSignature(_ g: Goal?) -> String {
        OrderedJSON(g.map { .object($0.raw) } ?? .null).stringify()
    }

    /// `checkpointKey(c)`: a checkpoint's figure and its day,
    /// "12|2026-06-30"; "12|" with none.
    public static func checkpointKey(value: Double, date: String?) -> String {
        "\(jsNumberString(value))|\(date ?? "")"
    }

    /// `completionEvents(prev, next, trackers)`: the completions between two
    /// snapshots, in tracker order; none when there is no snapshot before.
    /// `trackers` tells a project from a goal.
    public static func events(prev: CompletionSnapshot?, next: CompletionSnapshot,
                              trackers: [TrackerRef]) -> [CompletionEvent] {
        guard let prev else { return [] }
        let projects = Set(trackers.lazy.filter { $0.substrate == .project }.map(\.uri))
        var out: [CompletionEvent] = []
        for uri in next.order {
            // The goal edited since the snapshot before: where it stands is
            // the new baseline, not something just reached.
            let edited = prev.goals[uri].map(CodeUnits.init) != next.goals[uri].map(CodeUnits.init)
            let goalMet = !edited && next.met[uri] == true && prev.met[uri] == false
            if goalMet { out.append(CompletionEvent(kind: projects.contains(uri) ? .project : .goal, uri: uri)) }
            // The furthest checkpoint first reached since the snapshot before.
            if !edited, !goalMet, let marks = next.checkpoints[uri], let was = prev.checkpoints[uri],
               let last = marks.last(where: { mark in
                   mark.reached && was.contains { $0.key == mark.key && !$0.reached }
               }) {
                out.append(CompletionEvent(kind: .checkpoint, uri: uri, key: last.key, name: last.name))
            }
            if let days = next.streaks[uri], let before = prev.streaks[uri], days > 0, days > before {
                out.append(CompletionEvent(kind: .streak, uri: uri, milestone: days))
            }
        }
        return out
    }

    /// `rebaseOnLoad(prev, before, after)`: the baseline once a load came back
    /// between two snapshots, `before` and `after`. Every tracker the load moved
    /// is taken as it now stands (its goal, its streak and its checkpoints
    /// together); the rest stay as `prev`, the baseline so far, had them, so what
    /// a held screen completed before the load is still said when the hold ends.
    public static func rebaseOnLoad(_ prev: CompletionSnapshot?, before: CompletionSnapshot?,
                                    after: CompletionSnapshot) -> CompletionSnapshot {
        guard var out = prev, let before else { return after }
        func isMoved(_ uri: String) -> Bool {
            before.met[uri] != after.met[uri] || (before.streaks[uri] ?? 0) != (after.streaks[uri] ?? 0)
                || before.checkpoints[uri].map(Set.init) != after.checkpoints[uri].map(Set.init)
        }
        let uris = Set(before.met.keys).union(after.met.keys).union(before.streaks.keys).union(after.streaks.keys)
        let moved = uris.filter(isMoved)
        for uri in moved {
            out.met[uri] = after.met[uri]
            out.streaks[uri] = after.streaks[uri]
            out.checkpoints[uri] = after.checkpoints[uri]
            out.goals[uri] = after.goals[uri]
        }
        out.order.removeAll { out.met[$0] == nil }
        let held = Set(out.order)
        out.order += after.order.filter { moved.contains($0) && !held.contains($0) }
        return out
    }

    /// `completionTitle(event)`: a completion in words for a celebration.
    public static func title(_ e: CompletionEvent?) -> String {
        switch e?.kind {
        case .project?: "Project complete"
        case .checkpoint?: e?.name.flatMap { $0.isEmpty ? nil : "\($0) reached" } ?? "Checkpoint reached"
        case .streak?: "\(e?.milestone ?? 0)-day streak"
        case .goal?, nil: "Goal reached"
        }
    }
}
