// First run's last step (docs/ios/port/11-screens-home-checkin.md §9.3;
// `src/screens/onboarding/SetupStep.jsx`; D0b): the evening and the morning
// check-in at this device's time, who joins which, the areas they make, and who
// can see each one.

import SwiftUI
import TrackerKit

struct SetupStepView: View {
    let model: FirstRunViewModel
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let state = model.state
        VStack(alignment: .leading, spacing: Space.s2) {
            CheckboxList(legend: "Check-in times", hideLegend: true, hint: state.joinSentence.isEmpty ? nil : state.joinSentence) {
                time(.evening, "Evenings", "Evening check-in time")
                time(.morning, "Mornings", "Morning check-in time")
            }
            Group {
                if !model.areasLine.isEmpty { FirstRunNote(model.areasLine, inset: 0) }
                // A reminder here is the device's own, so the times never leave it.
                if state.times.evening.on || state.times.morning.on { FirstRunNote(CheckinSetup.privacyLine, inset: 0) }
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
            Text(verbatim: "Public puts it on your profile, like a Bluesky post. Off your profile keeps it out of the feed here, but it’s still public data, like an unlisted link.")
                .type(.caption)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 6)
                .padding(.bottom, Space.s1)
            VStack(spacing: 0) {
                let ideas = state.ideas
                ForEach(ideas) { idea in
                    WhoRow(idea: idea, visibility: Binding(
                        get: { model.state.visibility(of: idea) }, set: { model.state.setVisibility(idea, $0) }))
                        // The iPad's panel goes on under the last one.
                        .hairline(.bottom, layout == .phone && idea.id == ideas.last?.id ? .clear : Palette.rule)
                }
            }
        }
        .padding(.top, 2)
    }
}

/// One pick, and whether it is on your profile.
private struct WhoRow: View {
    let idea: FirstRunIdea
    @Binding var visibility: TrackerVisibility
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s3))
        layout {
            HStack(spacing: Space.s3) {
                Swatch().trackerLabel(TrackerLabels.colorIdOf(idea.preset.color))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: idea.label).type(.row)
                    if let about = idea.sensitive {
                        Text(verbatim: "Suggested for \(about)").type(.micro, weight: .semibold).foregroundStyle(Palette.dim)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            SelectMenu(label: "\(idea.label): who can see it", options: Self.choices, selection: $visibility)
        }
        .padding(6)
        .frame(minHeight: 52)
    }

    private static let choices: [SelectItem<TrackerVisibility>] = [
        SelectItem(value: .public, title: "Public"), SelectItem(value: .unlisted, title: "Off your profile"),
    ]
}

private struct Swatch: View {
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape: RoundedRectangle = .rounded(9)
        shape.fill(label.palette.solid).solidRing(in: shape).frame(width: 30, height: 30).accessibilityHidden(true)
    }
}
