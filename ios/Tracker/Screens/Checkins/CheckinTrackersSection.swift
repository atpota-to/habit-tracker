// The trackers a check-in asks about (docs/ios/port/11-screens-home-checkin.md
// §7.1; `CheckinSetup.jsx#TrackersSection`): which, in what order, and what each
// is asked.

import SwiftUI
import TrackerKit

struct CheckinTrackersSection: View {
    let model: CheckinSetupViewModel
    let draft: CheckinDraft
    let stoppedAt: AccessibilityFocusState<String?>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let choices = model.choices, order = model.order
        CheckinsPanel(title: "Trackers") {
            VStack(alignment: .leading, spacing: Space.s3) {
                CheckinErrorLine(field: "trackers", error: model.state.errors["trackers"], stoppedAt: stoppedAt)
                if choices.isEmpty {
                    note("You have no trackers yet. Make one from Trackers, then add it here.")
                } else {
                    list(of: choices)
                }
            }
            if !order.isEmpty {
                Text(verbatim: "In this order").type(.row, weight: .heavy, face: .display)
                    .heading(3)
                    .padding(EdgeInsets(top: Space.s6, leading: 6, bottom: Space.s2, trailing: 6))
                note("A tracker asks the same question in every check-in it is in.")
                rows(order)
            }
        }
    }

    private func note(_ words: String) -> some View {
        Text(verbatim: words).type(.caption, weight: .medium).foregroundStyle(Palette.dim).padding(.horizontal, 6)
    }

    private func list(of choices: [TrackerChoice]) -> some View {
        let alsoIn = model.alsoIn
        return CheckboxList(legend: "Ask about") {
            ForEach(choices, id: \.uri) { choice in
                Toggle(isOn: Binding { choice.included } set: { model.include(choice.uri, $0) }) {
                    CheckboxLabel(choice.name, description: CheckinSetupViewModel.note(choice, alsoIn: alsoIn[choice.uri]))
                }
                .toggleStyle(.conceptCheckbox(row: true))
                .disabled(choice.blocked != nil)
            }
        }
    }

    private func rows(_ order: [OrderRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(order) { row in
                let index = order.firstIndex { $0.id == row.id } ?? 0, isLast = index == order.count - 1
                CheckinOrderRow(model: model, row: row, index: index, isLast: isLast)
                    .hairline(.bottom, isLast ? .clear : Palette.rule)
            }
            .reorderable()
        }
        .reorderContainer(for: OrderRow.self) { change in
            guard let moved = change.sources.first, let said = model.drop(moved, before: change.destination.position.next) else { return }
            AccessibilityNotification.Announcement(said).post()
        }
        .animation(reduceMotion ? nil : Motion.card, value: order.map(\.uri))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Ask order"))
    }
}

private struct CheckinOrderRow: View {
    let model: CheckinSetupViewModel
    let row: OrderRow
    let index: Int
    let isLast: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .subheadline) private var position: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            head.padding(.leading, 6)
            if row.asked {
                ConceptField(
                    label: "Question", name: "Question for \(row.name)",
                    text: Binding { model.question(row) } set: { words in model.edit { $0.prompts[row.uri] = words } },
                    prompt: model.defaultQuestion(row), maxLength: SettingsWords.promptMax)
                    // It starts under the row's icon.
                    .padding(.leading, textSize.isAccessibilitySize ? 0 : 6 + position + Space.s3)
            }
        }
        .padding(.top, Space.s3)
        .padding(.bottom, Space.s4)
    }

    private var head: some View {
        // At the largest text the buttons go under the name.
        let arrangement = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s3))
        return arrangement {
            HStack(spacing: Space.s3) {
                Text(verbatim: "\(index + 1)").type(.secondary, weight: .heavy).foregroundStyle(Palette.dim)
                    .frame(minWidth: position, alignment: .trailing)
                    .accessibilityHidden(true)
                RowIcon(icon: ConceptIcon(TrackerGlyph.name(for: row.tracker)), color: row.color, size: .s32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: row.name).type(.row, weight: .heavy)
                    if !row.asked { Text(verbatim: row.why).type(.caption, weight: .medium).foregroundStyle(Palette.dim) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            // Before Move up and Move down, whose targets begin above it.
            .accessibilitySortPriority(1)
            MoveButtons(name: row.name, isFirst: index == 0, isLast: isLast) { delta in
                guard let said = model.move(row, by: delta) else { return }
                AccessibilityNotification.Announcement(said).post()
            }
        }
        .accessibilityElement(children: .contain)
    }
}
