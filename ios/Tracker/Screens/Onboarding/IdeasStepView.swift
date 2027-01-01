// First run's first step (docs/ios/port/11-screens-home-checkin.md §9.1;
// `src/screens/onboarding/IdeasStep.jsx`; D0a): the ideas as chips, a field for
// one that isn't there, and more of them by interest; and "From your other
// apps" (D-45), a tracker that counts each thing the account's other apps hold
// that is recent. It is over the ideas, or under the field when it arrived
// after picking had begun, so nothing moves under a finger.

import SwiftUI
import TrackerKit

struct IdeasStepView: View {
    let model: FirstRunViewModel
    @Binding var state: FirstRunState
    @State private var isMoreOpen = false

    var body: some View {
        if state.suggestionsAt == .top { SuggestedIdeas(state: $state) }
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
        if state.suggestionsAt == .below { SuggestedIdeas(state: $state) }
        ConceptDisclosure(title: "More ideas", meta: "by interest", isExpanded: $isMoreOpen) {
            VStack(alignment: .leading, spacing: Space.s5) {
                ForEach(state.moreIdeas(Self.groups)) { group in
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

/// What the account's other apps suggest, each a card with its figure, three at
/// first. None is ticked for you: a pick makes a tracker.
private struct SuggestedIdeas: View {
    @Binding var state: FirstRunState

    var body: some View {
        let (shown, hidden) = state.shownSuggestions
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: Space.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: AppSuggestions.title).type(.buttonSm, line: 24).heading(2)
                    Text(verbatim: AppSuggestions.note).type(.caption).foregroundStyle(Palette.ink2)
                }
                .padding(.horizontal, 6)
                ChoiceGroup(legend: AppSuggestions.title, hideLegend: true) {
                    ForEach(shown) { idea in
                        SuggestionCard(idea: idea, type: .checkbox, isOn: state.isPicked(idea)) { state.pick(idea, !state.isPicked(idea)) }
                    }
                }
                if hidden > 0 {
                    Button(AppSuggestions.moreWords(hidden)) { state.showAllSuggestions() }.buttonStyle(.concept(.text, size: .sm))
                }
            }
            .padding(.bottom, Space.s2)
        }
    }
}

/// One suggestion: the tracker's emoji on its colour, its name, and what the
/// other app has ("214 in the last 7 days · teal.fm").
struct SuggestionCard: View {
    let idea: FirstRunIdea
    let type: ChoiceType
    let isOn: Bool
    let press: () -> Void

    var body: some View {
        ChoiceCard(
            type: type, layout: .wide, title: idea.label, description: idea.suggestion?.description, emoji: idea.preset.icon,
            color: TrackerLabels.colorIdOf(idea.preset.color), align: .center, isOn: isOn, action: press)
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
