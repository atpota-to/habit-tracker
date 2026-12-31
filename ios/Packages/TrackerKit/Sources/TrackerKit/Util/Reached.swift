// What a tracker has reached (docs/ios/port/04-utils-core.md §2.22;
// `src/utils/reached.js`, D-46): a goal that builds over time, one of its
// checkpoints, or every step of a project, written down on the tracker as
// `reached` when it happens. The rest of a goal is worked out and never stored;
// this is stored because it can't be worked out later: a target raised, a plan
// begun again or a step added would take back what was reached. Levels and
// badges read it (`Leveling`).
//
// Two snapshots say what changed (`Completions.snapshot`), so a goal already
// met when it was set, or met by editing it, is never written down.
//
// NOT WRITTEN DOWN: a goal that starts again each day, week or month, a streak,
// a range or a limit (`GoalPace.isReachedOnce`); one the log that reached it
// earns nothing for, imported or too late (`Leveling.scoredDay`); one that
// reads a value kept in your private space, or a project with a step linked to
// one: the tracker's record is public, and that it was reached says something
// about the value (D-26). For the same reason the snapshots and entries here
// are the stored ones, never what Apple Health adds on this device (00 C-305).
//
// Taken back the same day (an Undo, a figure mistyped), it comes off the list.
// After that it stays.

import Foundation

public struct Reached: Sendable {
    /// The lexicon's.
    private static let most = 500

    public let engine: GoalEngine
    private var cal: JSCalendar { engine.cal }
    private var dates: Dates { Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US_POSIX"), cal: cal)) }

    public init(engine: GoalEngine) {
        self.engine = engine
    }

    /// A tracker whose list changes, and its new one.
    public struct Change: Sendable, Hashable {
        public var uri: String
        public var reached: [JSONValue]
    }

    private static func list(_ t: TrackerRef) -> [JSONValue] { t.value["reached"]?.arrayValue ?? [] }

    /// `reachedOf(tracker)`: a tracker's list, or an empty one.
    public static func of(_ t: TrackerRef) -> [JSONObject] { list(t).compactMap(\.objectValue) }

    /// `canWriteReached(tracker, trackers)`: may this tracker say what it
    /// reached? `trackers` are where a project's linked steps point.
    public static func canWrite(_ t: TrackerRef, trackers: [TrackerRef] = []) -> Bool {
        guard t.substrate == .project else { return GoalPace.isReachedOnce(t, t.goal) && !FieldPrivacy.goalReadsPrivate(t) }
        let linked = Set((t.value["milestones"]?.arrayValue ?? []).compactMap { $0.objectValue?["trackerUri"]?.stringValue })
        return !trackers.contains { linked.contains($0.uri) && FieldPrivacy.goalReadsPrivate($0) }
    }

    /// As it would be written, and whether it was reached or taken back.
    private struct Mark {
        var kind: CompletionKind
        var value: Double
        var startDate: JSONValue?
        var name = ""
        var isReached: Bool
    }

    /// `reachedChanges(before, after, trackers, entriesByTracker, now)`: the
    /// trackers whose list changes between two snapshots.
    ///
    /// - Parameter before: at the last look; nil, nothing is new.
    public func changes(before: CompletionSnapshot?, after: CompletionSnapshot, trackers: [TrackerRef],
                        entries byTracker: [String: [EntryRef]], now: Date) -> [Change] {
        guard let before else { return [] }
        let today = cal.dayKey(now)
        return trackers.compactMap { t in
            let uri = t.uri
            guard before.met[uri] != nil, after.met[uri] != nil, before.goals[uri] == after.goals[uri] else { return nil }
            let moved = marks(t, before, after)
            guard !moved.isEmpty, Self.canWrite(t, trackers: trackers) else { return nil }
            let entries = byTracker[uri] ?? [], was = Self.list(t)
            var list = was
            for mark in moved {
                let has = list.contains { isSame($0, mark) }
                if !mark.isReached {
                    list.removeAll { isSame($0, mark) && dates.isoToDate($0.objectValue?["at"]?.stringValue) == today }
                } else if !has, list.count < Self.most, isInTime(t, entries, mark, today: today, now: now) {
                    list.append(record(mark, now))
                }
            }
            return list.count == was.count ? nil : Change(uri: uri, reached: list)
        }
    }

    /// The same thing reached: a goal of the same figure and plan, a project of
    /// as many steps.
    private func isSame(_ item: JSONValue, _ mark: Mark) -> Bool {
        guard let r = item.objectValue, r["kind"]?.stringValue == mark.kind.rawValue, jsNumber(r["value"]) == mark.value else { return false }
        return dates.stampDay(raw: r["startDate"]) == dates.stampDay(raw: mark.startDate)
    }

    private func record(_ mark: Mark, _ now: Date) -> JSONValue {
        var out: JSONObject = ["kind": .string(mark.kind.rawValue), "value": JSONValue.safeInt(mark.value).map(JSONValue.int) ?? .double(mark.value),
                               "at": .string(ISOTime.string(now))]
        out["startDate"] = mark.startDate
        if !mark.name.isEmpty { out["name"] = .string(mark.name) }
        return .object(out)
    }

    /// `marksOf`: what moved on a tracker.
    private func marks(_ t: TrackerRef, _ before: CompletionSnapshot, _ after: CompletionSnapshot) -> [Mark] {
        let goal = t.goal, isProject = t.substrate == .project
        let start = goal?.raw["startDate"].flatMap { jsTruthy($0) ? $0 : nil }
        var out: [Mark] = []
        if let met = after.met[t.uri], met != before.met[t.uri] {
            let value = isProject ? Double(t.value["milestones"]?.arrayValue?.count ?? 0) : jsNumber(goal?.raw["targetValue"])
            if value.isFinite, value == value.rounded() {
                out.append(Mark(kind: isProject ? .project : .goal, value: value, startDate: isProject ? nil : start, isReached: met))
            }
        }
        guard !isProject, let was = before.checkpoints[t.uri], let now = after.checkpoints[t.uri] else { return out }
        let scale = engine.goalSeriesDays(t, entries: [], goal: goal)?.targetScale ?? 0
        for c in GoalPace.checkpointsOf(goal) {
            let day = dates.stampDay(raw: c["date"]), value = jsNumber(c["value"])
            let key = Completions.checkpointKey(value: fromStored(value, scale: scale), date: day.isEmpty ? nil : day)
            guard let then = was.first(where: { $0.key == key }), let mark = now.first(where: { $0.key == key }),
                  then.reached != mark.reached else { continue }
            out.append(Mark(kind: .checkpoint, value: value, startDate: start, name: jsTruthy(c["name"]) ? JSText.trim(jsString(c["name"])) : "",
                            isReached: mark.reached))
        }
        return out
    }

    /// Would the log that reached it earn anything? The day the figure got
    /// there is a recent one, and something logged for it counts. A project has
    /// no such day.
    private func isInTime(_ t: TrackerRef, _ entries: [EntryRef], _ mark: Mark, today: String, now: Date) -> Bool {
        guard mark.kind != .project else { return true }
        guard let day = reachedDay(t, entries, mark, now), let first = GoalPace.addDays(today, -XPWeights.lateDays, cal: cal),
              !Analytics.precedes(day, first) else { return false }
        return entries.contains {
            $0.value["date"]?.stringValue == day && !jsTruthy($0.value["backfill"]) && Leveling.scoredDay($0.value, cal: cal) != nil
        }
    }

    private func reachedDay(_ t: TrackerRef, _ entries: [EntryRef], _ mark: Mark, _ now: Date) -> String? {
        let goal = t.goal
        let plan = GoalPace.hasPlan(t, cal: cal) ? GoalPace.goalPlan(t, entries: entries, now: now, cal: cal, viewer: engine.viewer) : nil
        guard let series = engine.goalSeriesDays(t, entries: entries, goal: goal) else { return nil }
        let value = fromStored(mark.value, scale: series.targetScale)
        if mark.kind == .checkpoint { return plan?.checkpoints.first { $0.value == value && $0.state == .reached }?.reachedOn }
        if let plan { return plan.reachedOn }
        return GoalPace.reachedSince(series.days, sums: series.agg == "sum", value: value, down: Units.isString(goal?.raw["direction"], "decrease"))
    }
}
