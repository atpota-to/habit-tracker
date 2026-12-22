// Links a project's step to another tracker (docs/ios/port/
// 12-screens-trackers.md §8.3; the web's `LinkStepSheet.jsx`): one linked to a
// tracker with a goal ticks itself when that goal is met. A project's page
// writes the pick at once; the steps editor in settings and New tracker keeps it
// in the draft.

import SwiftUI
import TrackerKit

struct LinkStepSheet: View {
    /// A new linked step, or the one it is for.
    let linking: ProjectStepsEditor.Linking
    /// Your trackers with a goal, kept where the project is kept.
    let candidates: [LinkCandidate]
    let onClose: () -> Void
    /// The tracker picked, or `""` for none.
    let onLink: (String) -> Void
    @State private var pick: String

    init(
        linking: ProjectStepsEditor.Linking, candidates: [LinkCandidate], onClose: @escaping () -> Void,
        onLink: @escaping (String) -> Void
    ) {
        self.linking = linking
        self.candidates = candidates
        self.onClose = onClose
        self.onLink = onLink
        _pick = State(initialValue: Self.current(linking) ?? "")
    }

    var body: some View {
        SheetScaffold(title: title, description: "It ticks itself when that tracker's goal is met.", escapeCloses: false, onClose: onClose) {
            VStack(alignment: .leading, spacing: Space.s4) {
                if candidates.isEmpty {
                    EmptyState(
                        title: "No tracker has a goal yet",
                        message: "Give a tracker a goal, like 20 km a week, then link a step to it.", headingLevel: 3)
                }
                if hasChoices {
                    ChoiceGroup(legend: candidates.isEmpty ? "Link" : "Trackers with a goal", hideLegend: true, selection: $pick) {
                        ForEach(candidates) { candidate in
                            ChoiceCard(
                                value: candidate.uri, title: candidate.name, description: candidate.goal,
                                icon: ConceptIcon(TrackerGlyph.name(for: candidate.tracker)),
                                color: TrackerLabels.colorIdOf(candidate.tracker))
                        }
                        if canUnlink {
                            ChoiceCard(value: "", title: "Not linked", description: "A step you tick yourself")
                        }
                    }
                }
            }
        } footer: {
            Button("Cancel", action: onClose)
                .buttonStyle(.concept(.secondary))
                .keyboardShortcut(.cancelAction)
            if hasChoices {
                Button(isAdding ? "Add the step" : pick.isEmpty ? "Unlink it" : "Link it") { onLink(pick) }
                    .buttonStyle(.concept(.primary, full: true))
                    .disabled(!isChanged)
            }
        }
    }

    private var title: String {
        switch linking {
        case .adding: "Add a step linked to a tracker"
        case .step(_, let title, _): "Link \(title.isEmpty ? "this step" : "“\(title)”") to a tracker"
        }
    }

    private static func current(_ linking: ProjectStepsEditor.Linking) -> String? {
        if case .step(_, _, let current) = linking { current } else { nil }
    }

    private var isAdding: Bool { linking == .adding }
    /// A linked step can always be turned back into one you tick.
    private var canUnlink: Bool { Self.current(linking) != nil }
    private var hasChoices: Bool { !candidates.isEmpty || canUnlink }
    private var isChanged: Bool { pick != (Self.current(linking) ?? "") && (!pick.isEmpty || !isAdding) }
}
