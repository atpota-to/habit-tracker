// A goal's pace and its checkpoints (docs/ios/port/12-screens-trackers.md
// §7.14; `src/screens/tracker/TrackerBody.jsx#GoalPlan`): Pace for a goal with
// a date, Checkpoints with how each stands. Where it can be edited, Start again
// once the date has gone by or a total is met early, and Add once no checkpoint
// is still ahead.

import SwiftUI
import TrackerKit

struct GoalPlanView: View {
    let tracker: TrackerRef
    let now: Date
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    /// False on someone else's.
    var editable = true
    @TrackerPageModel private var page
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let plan = page.plan(tracker, now: now) {
            if let pace = plan.pace { paceSection(pace, plan) }
            if let checkpoints = plan.checkpoints { checkpointsSection(checkpoints, plan) }
        }
    }

    private func paceSection(_ pace: PaceSection, _ plan: GoalPlanSections) -> some View {
        SectionBlock(
            title: "Pace", headingLevel: headingLevel, meta: pace.meta.isEmpty ? nil : pace.meta, action: paceAction(plan)
        ) {
            if !pace.line.isEmpty { PageNote(pace.line) }
            if let again = pace.again, !again.isEmpty { PageNote(again) }
            if !pace.rows.isEmpty {
                ConceptList(label: "The pace toward the goal") {
                    ForEach(Array(pace.rows.enumerated()), id: \.offset) { _, row in
                        ListRow(title: row.title, value: ListRowValue(row.value), size: size)
                    }
                }
            }
        }
    }

    private func checkpointsSection(_ checkpoints: CheckpointsSection, _ plan: GoalPlanSections) -> some View {
        SectionBlock(
            title: "Checkpoints", headingLevel: headingLevel, meta: checkpoints.meta.isEmpty ? nil : checkpoints.meta,
            action: editable && plan.addNext ? SectionAction(label: "Add", target: add) : nil
        ) {
            ConceptList(label: "Checkpoints toward the goal") {
                // Two may stand at one figure and date.
                ForEach(Array(checkpoints.rows.enumerated()), id: \.offset) { _, row in
                    ListRow(
                        title: row.title, subtitle: row.subtitle, value: row.value.isEmpty ? nil : ListRowValue(row.value),
                        size: row.subtitle.isEmpty ? size : .auto)
                }
            }
        }
    }

    private var size: ListRowSize { compact ? .sm : .md }

    private func paceAction(_ plan: GoalPlanSections) -> SectionAction? {
        guard editable else { return nil }
        if plan.restart {
            return SectionAction(label: "Start again", target: .perform { page.startAgain(tracker, now: now) })
        }
        return plan.addNext && plan.checkpoints == nil ? SectionAction(label: "Add a checkpoint", target: add) : nil
    }

    /// The goal's settings with one more checkpoint ready.
    private var add: ActionTarget {
        .perform { router.openTrackerSettings(tracker.uri, section: .goal, addCheckpoint: true) }
    }
}

/// A quiet line in a section of a tracker's page.
struct PageNote: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.secondary)
            .foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
    }
}
