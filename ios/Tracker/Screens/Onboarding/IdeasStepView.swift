// First run's first step (docs/ios/port/11-screens-home-checkin.md §9.1;
// `src/screens/onboarding/IdeasStep.jsx`; D0a): the ideas as chips, a field for
// one that isn't there, and more of them by interest.

import SwiftUI
import TrackerKit

struct IdeasStepView: View {
    let model: FirstRunViewModel
    @Binding var state: FirstRunState
    @State private var isMoreOpen = false

    var body: some View {
        IdeaChips(label: Self.title, ideas: FirstRunIdeas.ideas + state.custom, state: $state)
        VStack(alignment: .leading, spacing: 6) {
            field
            if !state.notice.isEmpty {
                Text(verbatim: state.notice).type(.caption, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 6)
            } else if let shaping = model.shaping, shaping.hasShaped {
                FirstRunNote(IntelligenceWords.label(shaping.device)).reportsSuggestion()
            }
        }
        .onChange(of: state.custom.map(\.id), initial: true) { model.shapeTyped() }
        .onDisappear { model.shaping?.pause() }
        ConceptDisclosure(title: "More ideas", meta: "by interest", isExpanded: $isMoreOpen) {
            VStack(alignment: .leading, spacing: Space.s5) {
                ForEach(Self.groups) { group in
                    VStack(alignment: .leading, spacing: Space.s2) {
                        Text(verbatim: group.label).type(.secondary, weight: .heavy, face: .display)
                            .foregroundStyle(Palette.ink2)
                            .padding(.horizontal, 6)
                            .heading(3)
                        IdeaChips(label: group.label, ideas: group.ideas, state: $state)
                    }
                }
            }
            .padding(.top, Space.s4)
        }
        .padding(.top, Space.s2)
#if DEBUG
        .onAppear { isMoreOpen = PreviewFirstRun.asked == "more" }
#endif
    }

    static let title = "What would you like to keep track of?"
    private static let groups = FirstRunIdeas.ideaGroups()

    private var field: some View {
        ConceptField(
            label: "Something else to track", hideLabel: true,
            text: Binding(get: { state.typed }, set: { state.type($0) }),
            prompt: "Something else? Type it", hint: nil, leading: .plus,
            trailing: {
                if !JSText.trim(state.typed).isEmpty {
                    Button("Add") { state.add() }
                        .buttonStyle(.concept(.secondary, size: .sm))
                        .padding(.trailing, -10)
                }
            },
            maxLength: 64
        )
        .submitLabel(.done)
        .onSubmit { state.add() }
        .onChange(of: state.typed.isEmpty) { if !state.typed.isEmpty { model.shaping?.prepare() } }
        .onChange(of: state.notice) { _, notice in
            if !notice.isEmpty { AccessibilityNotification.Announcement(notice).post() }
        }
    }
}

/// Chips of ideas. One the account tracks already says so, and is held.
private struct IdeaChips: View {
    let label: String
    let ideas: [FirstRunIdea]
    @Binding var state: FirstRunState

    var body: some View {
        ChipToggleGroup(
            label: label,
            options: ideas.map { idea in
                let isTracked = state.isTracked(idea)
                return ChipOption(value: idea.id, title: idea.label, note: isTracked ? "tracking" : idea.note, disabled: isTracked)
            },
            selection: Binding(
                get: { ideas.filter(state.isPicked).map(\.id) },
                set: { on in
                    for idea in ideas { state.pick(idea, on.contains(idea.id)) }
                }))
    }
}
