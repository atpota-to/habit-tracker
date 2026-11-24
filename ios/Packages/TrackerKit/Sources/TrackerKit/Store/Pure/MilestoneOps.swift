// trackerStore.js's project-step helpers (02 §1.10, §2.14, §5.8): the two
// filters every write of a project's steps passes through (`putProject`
// runs `stripLinkedDone(keepReachableLinks(ms, spaceOf(project)))`), and
// the steps each of the three moves writes. Pure: the store's milestone
// actions (`TrackerStore+Projects.swift`, unit 3n) read the project, call
// these and put what they answer.
//
// The steps are the record's raw `milestones` list, items that are not
// objects included, as the JS meets them:
// - the two filters pass an item that is no object through untouched;
// - a move reads the steps in the order they are drawn
//   (`ProjectModel.stepsInOrder`) and writes every one of them with
//   `order` set to its new place (`{ ...m, order: k }`), so an item that is
//   no object is written as the object the JS spread makes of it (a string's
//   UTF-16 units under their indexes, a list's items under theirs, nothing
//   of a number, a flag or `null`);
// - a `null` the JS reads `id` of throws there (`m.id`), and nothing is
//   written: here the move answers nil, as for a move that changes nothing.
//
// A step's `id` matches the id asked for only when it is a string of the
// same code units (`===`).

public enum MilestoneOps {
    /// trackerStore.js#stripLinkedDone: `done` and `doneAt` taken off every
    /// linked step (one whose `trackerUri` is truthy). A linked step's
    /// completion is worked out from its tracker's goal at each reading and
    /// never stored (02 §2.14). Manual steps keep theirs. The same mapper as
    /// trackerService.js's, `RecordBuilders.stripLinkedDone`.
    public static func stripLinkedDone(_ milestones: [JSONValue]) -> [JSONValue] {
        RecordBuilders.stripLinkedDone(milestones)
    }

    /// trackerStore.js#keepReachableLinks: a linked step may name only a
    /// tracker the project's repo can reference (`LeakRule.canReference`),
    /// since a public project naming a tracker in a space would publish it.
    /// A step whose link the project in `space` (nil for the public repo)
    /// cannot reference becomes a plain step, not done: `trackerUri` taken
    /// off and `done` set to false, every other key (`doneAt` too) kept.
    /// Only data written before the store checked can hold one.
    ///
    /// A `trackerUri` that is truthy but no string names no space, so it
    /// is reachable and kept.
    public static func keepReachableLinks(_ milestones: [JSONValue], space: String?) -> [JSONValue] {
        milestones.map { item in
            guard case .object(var step) = item, jsTruthy(step["trackerUri"]) else { return item }
            if LeakRule.canReference(dest: space, uri: step["trackerUri"]?.stringValue) { return item }
            step.removeValue(forKey: "trackerUri")
            step["done"] = .bool(false)
            return .object(step)
        }
    }

    /// trackerStore.js#moveMilestone's steps: the step `id` moved one slot
    /// up (`dir` -1) or down (+1) among the steps as drawn, swapping places
    /// with the one there, and every step written with `order` its new
    /// place.
    ///
    /// nil, and nothing to write, when no step has the id or the slot is
    /// past either end. A `dir` of 0 swaps the step with itself and still
    /// answers the steps, `order` rewritten, as the JS writes them.
    public static func move(_ milestones: [JSONValue], id: String, by dir: Int) -> [JSONValue]? {
        var ms = ProjectModel.stepsInOrder(milestones)
        guard let i = index(of: id, in: ms) else { return nil }
        let (j, overflow) = i.addingReportingOverflow(dir)
        guard !overflow, j >= 0, j < ms.count else { return nil }
        ms.swapAt(i, j)
        return ordered(ms)
    }

    /// trackerStore.js#moveMilestoneTo's steps: the step `id` taken out of
    /// its place among the steps as drawn and put in at `index`, the steps
    /// between shifting by one (a move, never a swap), and every step
    /// written with `order` its new place. A slot past either end is that
    /// end.
    ///
    /// nil, and nothing to write, when no step has the id or it is already
    /// at that slot.
    public static func move(_ milestones: [JSONValue], id: String, to index: Int) -> [JSONValue]? {
        var ms = ProjectModel.stepsInOrder(milestones)
        guard let from = self.index(of: id, in: ms) else { return nil }
        let to = max(0, min(ms.count - 1, index))
        guard to != from else { return nil }
        let row = ms.remove(at: from)
        ms.insert(row, at: to)
        return ordered(ms)
    }

    /// trackerStore.js#reorderMilestones' steps: the steps in the order of
    /// `orderedIds` (a drag-and-drop's drop), then every step no id named in
    /// the order they are drawn, so a stale list never drops one; every
    /// step written with `order` its new place.
    ///
    /// An id names the last step that has it (the JS builds a `Map` by id),
    /// and an id named twice counts once. nil, and nothing to write, when
    /// the result does not hold as many steps as the record (two steps
    /// share an id the list names: the earlier one is left out), or when the
    /// list holds a `null` (the JS throws reading its `id`).
    public static func reorder(_ milestones: [JSONValue], orderedIds: [String]) -> [JSONValue]? {
        // new Map(ms.map((m) => [m.id, m])): only a string id can be named.
        var byId: [[UInt8]: JSONValue] = [:]
        for m in milestones {
            if m.isNull { return nil }
            if case .string(let id)? = m.objectValue?["id"] { byId[Array(id.utf8)] = m }
        }
        var seen = Set<[UInt8]>()
        var next: [JSONValue] = []
        for id in orderedIds {
            let key = Array(id.utf8)
            if let m = byId[key], !seen.contains(key) {
                next.append(m)
                seen.insert(key)
            }
        }
        for m in ProjectModel.stepsInOrder(milestones) {
            if case .string(let id)? = m.objectValue?["id"], seen.contains(Array(id.utf8)) { continue }
            next.append(m)
        }
        guard next.count == milestones.count else { return nil }
        return ordered(next)
    }

    // MARK: - Helpers

    /// `ms.findIndex((m) => m.id === id)`: the first step with the id, or
    /// nil when none has it or a `null` comes before it (the JS throws
    /// reading `id` of `null`).
    private static func index(of id: String, in ms: [JSONValue]) -> Int? {
        for (k, m) in ms.enumerated() {
            if m.isNull { return nil }
            if jsStrictEquals(m.objectValue?["id"], .string(id)) { return k }
        }
        return nil
    }

    /// `ms.map((m, k) => ({ ...m, order: k }))`.
    private static func ordered(_ ms: [JSONValue]) -> [JSONValue] {
        ms.enumerated().map { k, m in
            var step = PostService.spread(m)
            step["order"] = .int(k)
            return .object(step)
        }
    }
}
