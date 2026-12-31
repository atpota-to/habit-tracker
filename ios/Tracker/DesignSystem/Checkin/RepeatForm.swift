// The quick way through a workout's card (docs/ios/port/10-design-system.md
// §9.11; the web's `RepeatForm.jsx`; D2c): "Same as Thursday?", what that was,
// and one button that logs it again.

import SwiftUI
import TrackerKit

struct RepeatForm: View {
    /// "Squat", "5 × 5 · 80 kg".
    struct Row: Hashable, Sendable {
        var name: String
        var detail: String
    }

    private let title: String
    private let rows: [Row]
    private let repeatLabel: String
    private let onRepeat: () -> Void
    private let editLabel: String
    private let onEdit: (() -> Void)?
    private let surface: InputSurface
    private let headingLevel: Int
    private let editFocus: AccessibilityFocusState<Bool>.Binding?
    @Environment(\.trackerLabel) private var label
    @AccessibilityFocusState private var ownFocus: Bool

    /// - Parameter editFocus: The screen's hold on VoiceOver's place, to put it
    ///   back on the last button when the form it opened closes.
    init(
        title: String, rows: [Row], repeatLabel: String = DesignStrings.logTheSameAgain, onRepeat: @escaping () -> Void,
        editLabel: String = DesignStrings.changeItFirst, onEdit: (() -> Void)? = nil, surface: InputSurface = .card,
        headingLevel: Int = 2, editFocus: AccessibilityFocusState<Bool>.Binding? = nil
    ) {
        self.title = title
        self.rows = rows
        self.repeatLabel = repeatLabel
        self.onRepeat = onRepeat
        self.editLabel = editLabel
        self.onEdit = onEdit
        self.surface = surface
        self.headingLevel = headingLevel
        self.editFocus = editFocus
    }

    var body: some View {
        let l = label.palette
        let isOnCard = surface == .card
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: title).type(.rowSm, weight: .heavy).heading(headingLevel)
            VStack(spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in RepeatRow(row: row, surface: surface) }
            }
            Button(action: onRepeat) {
                Text(verbatim: repeatLabel).type(.repeatAction)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Space.s4)
                    .padding(.vertical, Space.s2)
                    .frame(maxWidth: .infinity, minHeight: Size.buttonH)
            }
            .buttonStyle(
                AnswerButtonStyle(
                    fill: isOnCard ? Palette.white : l.solid, ink: isOnCard ? l.onWhite : l.onSolid,
                    ring: isOnCard ? .absent : .solid, radius: Radius.pick))
            if let onEdit {
                Button(action: onEdit) {
                    Text(verbatim: editLabel).type(.rowSm, weight: .heavy)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Space.s4)
                        .padding(.vertical, Space.s2)
                        .frame(maxWidth: .infinity, minHeight: Size.target)
                }
                .buttonStyle(
                    AnswerButtonStyle(
                        fill: .clear, ink: ink, ring: .line(isOnCard ? l.onSolidLine : Palette.lineField, width: 1.5),
                        radius: Radius.chip))
                .accessibilityFocused(editFocus ?? $ownFocus)
            }
        }
        .foregroundStyle(ink)
        .padding(Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isOnCard ? Palette.onSolidWash : l.tint, in: .rounded(Radius.card))
    }

    private var ink: Color { surface.ink(label) }
}

/// The detail beside its name, or under it, at the end, where both don't fit.
private struct RepeatRow: View {
    let row: RepeatForm.Row
    let surface: InputSurface
    @Environment(\.trackerLabel) private var label
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s3) {
                Text(verbatim: row.name).fixedSize()
                Spacer(minLength: 0)
                Text(verbatim: row.detail).fixedSize()
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(verbatim: row.name).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: row.detail)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.7)
            }
        }
        .type(.rowSm)
        .padding(.vertical, Space.s2)
        .padding(.horizontal, Space.s3)
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(
            surface == .card ? label.palette.onSolid.opacity(0.12) : Palette.surface.opacity(0.65), in: .rounded(Radius.segment))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [row.name, row.detail].filter { !$0.isEmpty }.joined(separator: ", ")))
    }
}

#Preview("RepeatForm") {
    let rows = [
        RepeatForm.Row(name: "Squat", detail: "5 × 5 · 80 kg"),
        RepeatForm.Row(name: "Row 1", detail: "10.2 km · 52:10 · 5:07 /km · 140 bpm"),
    ]
    VStack(spacing: 0) {
        RepeatForm(title: "Same as Thursday?", rows: rows, onRepeat: {}, onEdit: {})
            .padding()
            .background(TrackerLabel.kraft.palette.solid)
        RepeatForm(title: "Same as Thursday?", rows: rows, onRepeat: {}, onEdit: {}, surface: .page).padding()
    }
    .trackerLabel(.kraft)
}

#Preview("RepeatForm, dark, large text") {
    ScrollView {
        RepeatForm(
            title: "Same as Thursday?", rows: [.init(name: "Overhead press", detail: "5 × 5 · 42.5 kg")], onRepeat: {}, onEdit: {}
        )
        .padding()
    }
    .background(TrackerLabel.kraft.palette.solid)
    .trackerLabel(.kraft)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility3)
}
