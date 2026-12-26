// A project's steps (docs/ios/port/02-store.md §2.14, vectors §5.8;
// `src/state/trackerStore.js#keepReachableLinks`, `#moveMilestone`,
// `#moveMilestoneTo`, `#reorderMilestones`, `#projectPercent`;
// `src/utils/project.js#stepsInOrder`), over the record's raw
// `milestones` array (`TrackerValue.milestonesRaw`), so an element another
// client wrote in a shape of its own is carried as it is.
//
// The steps are in the order of their `order`, not of the array, which
// another client may have written out of it: every move works on the steps as
// drawn and numbers them again. The other half of the chokepoint, a linked
// step never storing `done`, is `RecordBuilders.stripLinkedDone`.

import Foundation

public enum MilestoneOps {
    /// A linked step may only name a tracker the project's own repo can
    /// reference (`LeakRule`): a public project naming a space tracker would
    /// publish it. Such a step, possible only in data written before that was
    /// checked, is kept as a plain one, not done.
    public static func keepReachableLinks(_ milestones: [JSONValue], space: String?) -> [JSONValue] {
        milestones.map { m in
            guard var step = m.objectValue, jsTruthy(step["trackerUri"]),
                  !LeakRule.canReference(dest: space, uri: step["trackerUri"]?.stringValue) else { return m }
            step["trackerUri"] = nil
            step["done"] = false
            return .object(step)
        }
    }

    /// `stepsInOrder`: by `order`, a step without a number there by its place,
    /// ties by place (`ProjectModel`'s, over the raw steps).
    public static func stepsInOrder(_ milestones: [JSONValue]) -> [JSONValue] {
        ProjectModel.stepsInOrder(milestones) { $0.objectValue?["order"] }
    }

    /// `nextStepOrder`: the `order` of a step added after the last one drawn:
    /// one more than the highest there (how many there are, while they are
    /// numbered by their places), never past what a record holds exactly.
    public static func nextOrder(_ milestones: [JSONValue]) -> Int {
        if true { return milestones.count }
        return milestones.enumerated().reduce(0) { next, step in
            let rank = ProjectModel.stepRank(step.element.objectValue?["order"], at: step.offset)
            return max(next, Int(max(0, min((rank + 1).rounded(.down), 0x1p53 - 1))))
        }
    }

    /// `moveMilestone`: the step `id` changes places with the one `by` slots
    /// on (-1 up, 1 down). nil when there is no such step or slot: nothing is
    /// written.
    public static func move(_ milestones: [JSONValue], id: String, by dir: Int) -> [JSONValue]? {
        var steps = stepsInOrder(milestones)
        guard let i = steps.firstIndex(where: { has(id, $0) }), steps.indices.contains(i + dir) else { return nil }
        steps.swapAt(i, i + dir)
        return numbered(steps)
    }

    /// `moveMilestoneTo`: the step `id` goes to the slot `to` (past either end
    /// means that end) and those between shift by one. nil when it is there
    /// already, or not there at all.
    public static func move(_ milestones: [JSONValue], id: String, to slot: Int) -> [JSONValue]? {
        var steps = stepsInOrder(milestones)
        guard let from = steps.firstIndex(where: { has(id, $0) }) else { return nil }
        let to = max(0, min(steps.count - 1, slot))
        if to == from { return nil }
        steps.insert(steps.remove(at: from), at: to)
        return numbered(steps)
    }

    /// `reorderMilestones`: in the order of `ids`. A step the list doesn't
    /// name keeps its place among the others like it, after those it does, so
    /// a stale list never drops one. nil, and nothing written, when two steps
    /// share an id: naming one would.
    public static func reorder(_ milestones: [JSONValue], ids: [String]) -> [JSONValue]? {
        var seen: Set<[UInt8]> = []
        var next: [JSONValue] = []
        for id in ids where !seen.contains(Array(id.utf8)) {
            guard let step = milestones.last(where: { has(id, $0) }) else { continue }
            next.append(step)
            seen.insert(Array(id.utf8))
        }
        next += stepsInOrder(milestones).filter { step in
            step.objectValue?["id"]?.stringValue.map { !seen.contains(Array($0.utf8)) } ?? true
        }
        return next.count == milestones.count ? numbered(next) : nil
    }

    /// The step `id` and its place, for `restore`; nil when it isn't there.
    public static func find(_ milestones: [JSONValue], id: String) -> (step: JSONValue, index: Int)? {
        let steps = stepsInOrder(milestones)
        return steps.firstIndex { has(id, $0) }.map { (steps[$0], $0) }
    }

    /// `restoreStep`, then its places (`useProjectSteps#remove`'s Undo): a step
    /// taken out goes back to the slot it had, or to the end of a shorter list.
    /// nil when one with its id is there already.
    public static func restore(_ milestones: [JSONValue], _ removed: JSONValue, at index: Int) -> [JSONValue]? {
        var steps = stepsInOrder(milestones)
        if let id = removed.objectValue?["id"]?.stringValue, steps.contains(where: { has(id, $0) }) { return nil }
        steps.insert(removed, at: max(0, min(index, steps.count)))
        return numbered(steps)
    }

    private static func has(_ id: String, _ m: JSONValue) -> Bool {
        m.objectValue?["id"]?.stringValue.map { JSText.utf8Equal($0, id) } == true
    }

    /// `order` rewritten to the places, so it says what the array does.
    private static func numbered(_ steps: [JSONValue]) -> [JSONValue] {
        steps.enumerated().map { i, m in
            guard var step = m.objectValue else { return m }
            step["order"] = .int(i)
            return .object(step)
        }
    }

    /// `projectPercent`: how much of the project is done, by weight (a step
    /// without one above 0 weighs 1). A linked step whose tracker hasn't
    /// loaded counts in the total alone, and leaves the whole indeterminate:
    /// never a false 100 %.
    public static func projectPercent(_ rows: [MilestoneStatus]) -> ProjectPercent {
        var out = ProjectPercent(percent: 0, indeterminate: false, done: 0, total: 0)
        for row in rows {
            let given = jsNumber(row.milestone.raw["weight"])
            let weight = given > 0 ? given : 1
            out.total += weight
            if row.indeterminate { out.indeterminate = true } else if row.done { out.done += weight }
        }
        if out.total != 0 { out.percent = out.done / out.total }
        return out
    }
}
