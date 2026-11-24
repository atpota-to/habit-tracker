import Foundation

// utils/completions.js (04 §1.16, §2.18.3, §3.8): what just finished. A goal
// first met, a project reaching all its steps, a yes-or-no habit passing a
// streak milestone.
//
// A snapshot, then a diff, so the watcher that celebrates stays small. The
// rules kept: the first snapshot celebrates nothing (what is already
// complete is never celebrated again); a tracker that first appears already
// complete is no transition; archived trackers are passed over; met is
// derived, never stored. A project reads its linked steps through
// `ProjectModel.projectProgress`.
//
// The JS reads the goals and the streaks at its own clock; here both are
// read at the `now` the caller hands over (04 §6 question 4).

/// Where every live tracker stands (completions.js#completionSnapshot:
/// `{ met: Map, streaks: Map }`).
///
/// `order` is the order the trackers were met in, each URI once, as a JS
/// `Map` keeps the order of its first `set`; `met` and `streaks` hold the
/// last value set for a URI.
public struct CompletionSnapshot: Sendable, Hashable {
    /// The URIs of `met`, in insertion order.
    public var order: [String]
    /// Goal met, or project complete, by tracker URI.
    public var met: [String: Bool]
    /// Each daily yes-or-no's streak milestone (3, 7, 14, …), or 0 between
    /// milestones, by tracker URI.
    public var streaks: [String: Int]

    public init(order: [String] = [], met: [String: Bool] = [:], streaks: [String: Int] = [:]) {
        self.order = order
        self.met = met
        self.streaks = streaks
    }
}

public enum CompletionKind: String, Sendable, Hashable, CaseIterable {
    case goal, project, streak
}

/// One completion between two snapshots (`{ kind, uri, milestone? }`).
public struct CompletionEvent: Sendable, Hashable {
    public var kind: CompletionKind
    public var uri: String
    /// The streak milestone reached, for a `streak`.
    public var milestone: Int?

    public init(kind: CompletionKind, uri: String, milestone: Int? = nil) {
        self.kind = kind
        self.uri = uri
        self.milestone = milestone
    }
}

/// completions.js in one time zone.
public struct Completions: Sendable {
    public let engine: GoalEngine
    public let project: ProjectModel
    public let metrics: Metrics

    public init(cal: JSCalendar) {
        engine = GoalEngine(cal: cal)
        project = ProjectModel(engine: engine)
        metrics = Metrics(cal: cal)
    }

    /// completions.js#completionSnapshot: where every tracker that is not
    /// archived stands at `now`.
    ///
    /// A project is complete when its progress is a full 1 over some steps
    /// and nothing in it is indeterminate. Any other tracker whose goal has
    /// a truthy `type` is complete when the goal is met (its entries missing
    /// from `byTracker` read as none). A number tracker logged by `toggle`
    /// also has its daily streak's milestone.
    public func snapshot(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date) -> CompletionSnapshot {
        var out = CompletionSnapshot()
        var seen = Set<String>()
        for t in trackers {
            if jsTruthy(t.value["archivedAt"]) { continue }
            let substrate = t.substrate
            var complete = false
            if substrate == .project {
                let p = project.projectProgress(t, trackers: trackers, entriesByTracker: byTracker, now: now)
                complete = !p.indeterminate && p.percent >= 1 && p.total > 0
            } else if jsTruthy(t.value["goal"]?.objectValue?["type"]) {
                // `goalOf(t)?.type`, by truthiness.
                complete = engine.deriveGoalStatus(t, entries: byTracker[t.uri] ?? [], now: now).met == true
            }
            if seen.insert(t.uri).inserted { out.order.append(t.uri) }
            out.met[t.uri] = complete
            if substrate == .number, t.value["inputMethod"]?.stringValue == "toggle" {
                let days = (byTracker[t.uri] ?? []).map(\.dayValue)
                out.streaks[t.uri] = Metrics.streakMilestone(metrics.habitStreak(days, period: "daily", target: 1, now: now))
            }
        }
        return out
    }

    /// completions.js#completionEvents: the completions between two
    /// snapshots, in the order of `next`'s trackers. With no `prev` (the
    /// first snapshot) nothing is new.
    ///
    /// A goal or a project counts when `prev` knew the tracker as not
    /// complete and `next` has it complete; a streak when `prev` knew the
    /// tracker's streak and `next`'s milestone is above it. `trackers` tells
    /// a project from a goal (for a URI listed twice, the last says).
    public static func events(prev: CompletionSnapshot?, next: CompletionSnapshot, trackers: [TrackerRef] = []) -> [CompletionEvent] {
        guard let prev else { return [] }
        var isProject: [String: Bool] = [:]
        for t in trackers { isProject[t.uri] = t.substrate == .project }
        var out: [CompletionEvent] = []
        for uri in next.order {
            let complete = next.met[uri] ?? false
            if let before = prev.met[uri], complete, !before {
                out.append(CompletionEvent(kind: isProject[uri] == true ? .project : .goal, uri: uri))
            }
            guard let milestone = next.streaks[uri] else { continue }
            if let before = prev.streaks[uri], milestone != 0, milestone > before {
                out.append(CompletionEvent(kind: .streak, uri: uri, milestone: milestone))
            }
        }
        return out
    }

    /// completions.js#completionTitle: a completion in words for a
    /// celebration (`Goal reached`, `Project complete`, `7-day streak`).
    /// A streak with no milestone reads as the JS's template does.
    public static func title(_ e: CompletionEvent?) -> String {
        switch e?.kind {
        case .project?: "Project complete"
        case .streak?: "\(e?.milestone.map(String.init) ?? "undefined")-day streak"
        default: "Goal reached"
        }
    }
}
