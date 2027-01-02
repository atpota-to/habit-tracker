// First run's last step (docs/ios/port/11-screens-home-checkin.md §9.3;
// `src/screens/onboarding/SetupStep.jsx`; D0b): the evening and the morning
// check-in at this device's time, who joins which, the areas they make, and who
// can see each one, a private space among the choices where spaces work. A
// health tracker's starts with nothing chosen, and First check-in, Not now and
// Done wait for it (D-35).

import SwiftUI
import TrackerKit

struct SetupStepView: View {
    let model: FirstRunViewModel
    @Environment(\.layoutMode) private var layout
    /// Where a press that was stopped goes: the first pick still to be answered.
    @AccessibilityFocusState private var asked: String?

    var body: some View {
        let state = model.state
        VStack(alignment: .leading, spacing: Space.s2) {
            CheckboxList(legend: "Check-in times", hideLegend: true, hint: state.joinSentence.isEmpty ? nil : state.joinSentence) {
                time(.evening, "Evenings", "Evening check-in time")
                time(.morning, "Mornings", "Morning check-in time")
            }
            Group {
                if !model.areasLine.isEmpty { FirstRunNote(model.areasLine, inset: 0) }
                // Only with a check-in to make or add to: with Books alone there is
                // none. A reminder here is the device's own, so the times never leave it.
                if !state.checkinsLine.isEmpty { FirstRunNote(state.checkinsLine, inset: 0) }
            }
            .padding(.horizontal, Space.s1)
        }
        if !state.ideas.isEmpty { who(state) }
    }

    static let title = "When should we check in?"

    private func time(_ slot: IdeaSlot, _ title: String, _ label: String) -> some View {
        CheckboxRow(
            title,
            isOn: Binding(
                get: { model.state.times[slot].on },
                set: { model.state.setTime(slot, .init(on: $0, time: model.state.times[slot].time)) })
        ) {
            ClockTimePicker(
                label,
                time: Binding(
                    get: { model.state.times[slot].time },
                    set: { model.state.setTime(slot, .init(on: model.state.times[slot].on, time: $0)) }))
        }
    }

    private func who(_ state: FirstRunState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Who can see each one").type(.buttonSm, line: 24)
                .padding(.horizontal, 6)
                .heading(2)
            Text(verbatim: TrackerVisibilityWords.means)
                .type(.caption)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 6)
                .padding(.bottom, state.offersSpace ? 0 : Space.s1)
            if state.offersSpace {
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted), tone: .ink) { Text(verbatim: FirstRun.spaceMeans) }
                    .padding(.horizontal, 6)
                    .padding(.bottom, Space.s1)
            }
            VStack(spacing: 0) {
                let ideas = state.ideas
                ForEach(ideas) { idea in
                    WhoRow(idea: idea, line: model.line(idea), choices: state.whoChoices(idea), visibility: Binding(
                        get: { model.state.visibility(of: idea) }, set: { if let to = $0 { model.state.setVisibility(idea, to) } }),
                        missing: state.whoNote, asked: $asked)
                        .id(idea.id)
                        // The iPad's panel goes on under the last one.
                        .hairline(.bottom, layout == .phone && idea.id == ideas.last?.id ? .clear : Palette.rule)
                }
            }
            // Why Books and Films have two words where the others have three.
            if !state.libraryLockLine.isEmpty { FirstRunNote(state.libraryLockLine, inset: 6).padding(.top, Space.s1) }
            // How far back one counting another app's records starts.
            if !state.pastLine.isEmpty { FirstRunNote(state.pastLine, inset: 6).padding(.top, state.libraryLockLine.isEmpty ? Space.s1 : 0) }
        }
        .padding(.top, 2)
        .onChange(of: state.stops) { asked = model.state.stillToPick.first?.id }
    }
}

/// One pick, what it is about to be (D-60: its kind and its goal), and who can
/// see it.
private struct WhoRow: View {
    let idea: FirstRunIdea
    let line: String
    let choices: [IdeaVisibility]
    /// Nil for a health one nobody has picked for yet.
    @Binding var visibility: IdeaVisibility?
    /// What is still to be picked, once a way to finish was stopped by it.
    let missing: String
    let asked: AccessibilityFocusState<String?>.Binding
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s3))
        layout {
            HStack(spacing: Space.s3) {
                Swatch().trackerLabel(TrackerLabels.colorIdOf(FirstRun.ideaMark(idea).color))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: idea.label).type(.row)
                    if !line.isEmpty { Text(verbatim: line).type(.caption, weight: .medium).foregroundStyle(Palette.dim) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            WhoSelect(name: idea.label, choices: choices, visibility: $visibility, missing: missing).accessibilityFocused(asked, equals: idea.id)
        }
        .padding(6)
        .frame(minHeight: 52)
    }
}

private struct Swatch: View {
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape: RoundedRectangle = .rounded(9)
        shape.fill(label.palette.solid).solidRing(in: shape).frame(width: 30, height: 30).accessibilityHidden(true)
    }
}
