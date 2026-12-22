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

    /// `completionSnapshot(trackers, entriesByTracker, { partsState, prev,
    /// now })`: where every live tracker stands at `now`. `prev` is the
    /// snapshot before, whose word a held goal keeps.
    public func snapshot(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date,
                         partsState: PartsState = PartsState(), prev: CompletionSnapshot? = nil) -> CompletionSnapshot {
        var out = CompletionSnapshot()
        for t in trackers where !jsTruthy(t.value["archivedAt"]) {
            let uri = t.uri
            let entries = Analytics.codeUnitLookup(byTracker, uri) ?? []
            let isProject = t.substrate == .project
            let hasGoal = !isProject && jsTruthy(t.goal?.raw["type"])
            if hasGoal { out.goals[uri] = Self.goalSignature(t.goal) }
            var complete = false
            var held = false
            if isProject {
                let steps = project.resolveMilestones(t, trackers: trackers, entriesByTracker: byTracker, now: now,
                                                      partsState: partsState)
                let p = ProjectModel.progress(steps)
                held = p.indeterminate && steps.contains { $0.held != nil }
                complete = !p.indeterminate && p.percent >= 1 && p.total > 0
            } else if hasGoal {
                held = ProjectModel.goalPartsHold(t, entries: entries, partsState: partsState) != nil
                complete = !held && engine.deriveGoalStatus(t, entries: entries, now: now).met == true
            }
            if let met = held ? prev?.met[uri] : complete {
                if out.met.updateValue(met, forKey: uri) == nil { out.order.append(uri) }
            }
            if !isProject, !GoalPace.checkpointsOf(t.goal).isEmpty, GoalPace.hasPlan(t, cal: engine.cal) {
                if held {
                    if let marks = prev?.checkpoints[uri] { out.checkpoints[uri] = marks }
                } else if let plan = GoalPace.goalPlan(t, entries: entries, now: now, cal: engine.cal, viewer: engine.viewer) {
                    out.checkpoints[uri] = Self.marks(plan)
                }
            }
            if t.substrate == .number, t.inputMethod == .toggle {
                out.streaks[uri] = Metrics.streakMilestone(metrics.habitStreak(entries.map(\.dayValue), now: now))
            }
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
