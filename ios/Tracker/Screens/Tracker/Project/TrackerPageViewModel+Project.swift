// A project's own part of its page (docs/ios/port/12-screens-trackers.md §8.3;
// `ProjectSteps.jsx`): its steps, the pace, and what a step can be linked to.
// The readings are `ProjectSteps`'; the writes are `ProjectStepActions`'.

import SwiftUI
import TrackerKit

extension TrackerPageViewModel {
    func steps(of project: TrackerRef, _ context: ProjectContext, now: Date) -> StepsModel {
        projectSteps.stepsModel(project, ctx: context, now: now)
    }

    /// "Behind the pace for Nov 28."; "" with no dates to go by.
    func pace(of project: TrackerRef, _ context: ProjectContext, now: Date) -> String {
        projectSteps.paceLine(project, ctx: context, now: now)
    }

    /// Your trackers with a goal, kept where the project is kept.
    func linkCandidates(for project: TrackerRef, _ context: ProjectContext, now: Date) -> [LinkCandidate] {
        projectSteps.linkCandidates(context.trackers, projectUri: project.uri, space: project.space, now: now)
    }

    func stepActions(on project: TrackerRef) -> ProjectStepActions {
        ProjectStepActions(project: project, store: store, toasts: toasts)
    }

    /// Why a linked step can't be ticked, for VoiceOver.
    func whyLinked(_ step: ResolvedMilestone, _ context: ProjectContext) -> String {
        let linked = context.trackers.first { t in step.milestone.trackerUri.map { JSText.utf8Equal($0, t.uri) } ?? false }
        return "Ticks itself when \(linked.map { name(of: $0, or: "that tracker") } ?? "that tracker")'s goal is met."
    }
}
