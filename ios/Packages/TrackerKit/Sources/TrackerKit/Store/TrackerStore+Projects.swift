// A project's steps written and read (docs/ios/port/02-store.md §2.14, §3.4,
// vectors §5.8; `src/state/trackerStore.js#putProject`, `#toggleMilestone`,
// `#addMilestone`, `#projectMilestoneStatus` and their neighbours). Every
// change is the whole project written again, so edits made one after another
// go as one, and every one passes `putProject`: a linked step never stores
// `done`, since its tracker's goal says it, and never names a tracker the
// project's own repo can't. The rules over the list are `MilestoneOps`.

import Foundation

// MARK: - The steps

public extension TrackerStore {
    /// Ticks a manual step, or unticks it. A linked one is its tracker's goal's
    /// to tick, and says so.
    @discardableResult
    func toggleMilestone(_ t: RepoRecord, id: String) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        let cur = currentTracker(t.uri) ?? t
        if let refusal = refuseReadOnly(cur) { return OkResult(ok: false, refusal: refusal) }
        let steps = steps(of: cur)
        let step = steps.first { hasID($0, id) }?.objectValue
        if jsTruthy(step?["trackerUri"]) {
            toasts.push(StoreRefusal.linkedMilestone.message)
            return OkResult(ok: false, refusal: .linkedMilestone)
        }
        let isTicked = step != nil && !jsTruthy(step?["done"])
        haptic(isTicked ? .medium : .light)
        let result = putProject(cur, RecordBuilders.toggledMilestones(steps, id: id, now: nowIso))
        if isTicked { maybeAutoShareMilestone(cur, step: id) }
        return result
    }

    @discardableResult
    func addMilestone(_ t: RepoRecord, title: String) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        let cur = currentTracker(t.uri) ?? t
        let steps = steps(of: cur)
        return putProject(cur, steps + [.object([
            "id": .string(ids.tid()), "title": .string(title), "done": false, "order": .int(MilestoneOps.nextOrder(steps)),
        ])])
    }

    /// Adds a step that is done when another tracker's goal is met.
    @discardableResult
    func addLinkedMilestone(_ t: RepoRecord, trackerUri: String, title: String) -> OkResult {
        guard !noAccount, !trackerUri.isEmpty else { return OkResult(ok: false) }
        let cur = currentTracker(t.uri) ?? t
        if refuseLink(cur, trackerUri) { return OkResult(ok: false, refusal: .leak(.milestone)) }
        let steps = steps(of: cur)
        return putProject(cur, steps + [.object([
            "id": .string(ids.tid()), "title": .string(title), "trackerUri": .string(trackerUri), "order": .int(MilestoneOps.nextOrder(steps)),
        ])])
    }

    /// Links a step to another tracker, or, with nil, makes it a manual one
    /// again, not done.
    @discardableResult
    func relinkMilestone(_ t: RepoRecord, id: String, trackerUri: String?) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        let cur = currentTracker(t.uri) ?? t
        let link = trackerUri.flatMap { $0.isEmpty ? nil : $0 }
        if let link, refuseLink(cur, link) { return OkResult(ok: false, refusal: .leak(.milestone)) }
        return putProject(cur, steps(of: cur).map { m in
            guard hasID(m, id), var step = m.objectValue else { return m }
            step["trackerUri"] = link.map(JSONValue.string)
            step["done"] = link == nil ? false : nil
            step["doneAt"] = nil
            return .object(step)
        })
    }

    func removeMilestone(_ t: RepoRecord, id: String) {
        let cur = currentTracker(t.uri) ?? t
        putProject(cur, steps(of: cur).filter { !hasID($0, id) })
    }

    /// An empty name changes nothing.
    func renameMilestone(_ t: RepoRecord, id: String, title: String) {
        let title = JSText.trim(title)
        guard !title.isEmpty else { return }
        let cur = currentTracker(t.uri) ?? t
        putProject(cur, steps(of: cur).map { m in
            guard hasID(m, id), var step = m.objectValue else { return m }
            step["title"] = .string(title)
            return .object(step)
        })
    }

    /// One slot up (-1) or down (1), in the order they are drawn.
    func moveMilestone(_ t: RepoRecord, id: String, by dir: Int) {
        let cur = currentTracker(t.uri) ?? t
        if let moved = MilestoneOps.move(steps(of: cur), id: id, by: dir) { putProject(cur, moved) }
    }

    /// To a slot, those between shifting by one; past either end is that end.
    func moveMilestone(_ t: RepoRecord, id: String, to index: Int) {
        let cur = currentTracker(t.uri) ?? t
        if let moved = MilestoneOps.move(steps(of: cur), id: id, to: index) { putProject(cur, moved) }
    }

    /// The whole order at once. A step it doesn't name is kept, after the rest.
    func reorderMilestones(_ t: RepoRecord, orderedIds: [String]) {
        let cur = currentTracker(t.uri) ?? t
        if let ordered = MilestoneOps.reorder(steps(of: cur), ids: orderedIds) { putProject(cur, ordered) }
    }
}

// MARK: - How far it is

public extension TrackerStore {
    /// `projectMilestoneStatus`: the steps, a linked one's `done` worked out
    /// from its tracker's goal. The project is the store's own copy.
    func projectMilestoneStatus(_ project: RepoRecord) -> [MilestoneStatus] {
        let model = ProjectModel(engine: GoalEngine(cal: clock.cal, viewer: unitsViewer), log: .silent)
        return model.resolveMilestones(currentTracker(project.uri) ?? project, trackers: trackers,
                                       entriesByTracker: effectiveEntriesByTracker, now: clock.now(), partsState: partsState)
            .map {
                MilestoneStatus(milestone: $0.milestone, done: $0.done, linked: $0.linked, goalStatus: $0.goalStatus,
                                broken: $0.broken, indeterminate: $0.indeterminate, held: $0.held)
            }
    }

    /// `projectPercent`: how much of it is done, by weight.
    func projectPercent(_ project: RepoRecord) -> ProjectPercent {
        MilestoneOps.projectPercent(projectMilestoneStatus(project))
    }
}

// MARK: - The one write

extension TrackerStore {
    /// `putProject`: the project with these steps, back in the repo it lives
    /// in. It names no parent, so nothing could tell from the record where
    /// that is.
    @discardableResult
    func putProject(_ project: RepoRecord, _ steps: [JSONValue]) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        let collection = TrackerCollection.project
        let space = spaceOf(project)
        var value = project.value
        value["milestones"] = .array(RecordBuilders.stripLinkedDone(MilestoneOps.keepReachableLinks(steps, space: space)))
        value["$type"] = .string(collection.nsid)
        value["updatedAt"] = .string(nowIso)
        if let i = trackers.firstIndex(where: { $0.uri == project.uri }) { trackers[i].value = value }
        persist()
        enqueuePut(collection, project.rkey, value, space: space)
        return OkResult(ok: true)
    }

    /// `refuseLink`: a project never names a tracker kept in another space.
    private func refuseLink(_ project: RepoRecord, _ trackerUri: String) -> Bool {
        if LeakRule.canReference(dest: spaceOf(project), uri: trackerUri) { return false }
        toasts.push(LeakRefusal.milestone.message, .error)
        return true
    }

    private func steps(of project: RepoRecord) -> [JSONValue] {
        project.tracker.milestonesRaw ?? []
    }

    private func hasID(_ step: JSONValue, _ id: String) -> Bool {
        step.objectValue?["id"]?.stringValue.map { JSText.utf8Equal($0, id) } == true
    }
}
