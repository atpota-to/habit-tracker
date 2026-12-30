// A project's steps, written from its page (docs/ios/port/
// 12-screens-trackers.md §8.3; `src/hooks/useProjectSteps.js`): each edit goes
// to the store at once, over the project as it stands then, so two quick ones
// never undo each other. A tracker's settings edit a draft instead
// (`StepsEditor`).

import SwiftUI
import TrackerKit

@MainActor struct ProjectStepActions {
    let project: TrackerRef
    let store: TrackerStore
    let toasts: ToastCenter

    private var current: TrackerRef { store.tracker(byUri: project.uri) ?? project }
    private var steps: [JSONValue] { current.value["milestones"]?.arrayValue ?? [] }

    /// Ticks or unticks a step you tick yourself; the store refuses a linked one
    /// and says why.
    @discardableResult
    func toggle(_ id: String) -> Bool { store.toggleMilestone(current, id: id).ok }

    /// A step at the end; false for a blank name.
    func add(_ typed: String) -> Bool {
        guard let title = ProjectStepsEditor.pageTitle(typed) else { return false }
        return store.addMilestone(current, title: title).ok
    }

    /// Adds a step that ticks itself from a tracker's goal.
    @discardableResult
    func add(linkedTo candidate: LinkCandidate) -> Bool {
        store.addLinkedMilestone(current, trackerUri: candidate.uri,
                                 title: ProjectStepsEditor.linkedPageTitle(ProjectSteps.linkedTitle(candidate))).ok
    }

    /// False for a blank name, which the step doesn't take.
    func rename(_ id: String, _ typed: String) -> Bool {
        guard let title = ProjectStepsEditor.pageTitle(typed) else { return false }
        store.renameMilestone(current, id: id, title: title)
        return true
    }

    func move(_ id: String, to slot: Int) { store.moveMilestone(current, id: id, to: slot) }

    /// Links a step to a tracker, or with none unlinks it.
    func link(_ id: String, to uri: String?) {
        store.relinkMilestone(current, id: id, trackerUri: uri.flatMap { $0.isEmpty ? nil : $0 })
    }

    /// Takes a step out, with an Undo that puts it back where it was. The place
    /// it had, nil when it was gone already.
    @discardableResult
    func remove(_ id: String) -> Int? {
        guard let found = MilestoneOps.find(steps, id: id) else { return nil }
        store.removeMilestone(current, id: id)
        let title = found.step.objectValue?["title"]?.stringValue
        toasts.push(ProjectStepsEditor.removedWords(title), .info, ttl: .seconds(6), action: ToastAction(label: "Undo") {
            guard let back = MilestoneOps.restore(steps, found.step, at: found.index) else { return }
            store.updateTracker(current, ["milestones": .set(.array(back))])
        })
        return found.index
    }
}
