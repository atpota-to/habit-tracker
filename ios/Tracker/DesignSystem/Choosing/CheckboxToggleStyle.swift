// A checkbox, by itself or in a list of them (docs/ios/port/
// 10-design-system.md §9.4; the web's `Checkbox.jsx`). iOS has no checkbox of
// its own, so this draws one on a `Toggle`:
//
//     Toggle(isOn: $follows) { CheckboxLabel("Also follow Mira") }
//         .toggleStyle(.conceptCheckbox)
//     CheckboxList(legend: "Ask me in") {
//         Toggle(isOn: $evening) { CheckboxLabel("Evening check-in") }
//             .toggleStyle(.conceptCheckbox(row: true, trailing: "20:30"))
//     }

import SwiftUI
import TrackerKit

/// A checkbox's words, over what they mean.
struct CheckboxLabel: View {
    private let title: String
    private let description: String?
    @Environment(\.checkboxState) private var state
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, description: String? = nil) {
        self.title = title
        self.description = description
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .type(.row, weight: state.isRow && state.isOn ? .heavy : .semibold)
                .foregroundStyle(state.isRow && !isEnabled ? Palette.dim : Palette.ink)
            if let description {
                Text(verbatim: description).type(.caption).foregroundStyle(Palette.dim)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct ConceptCheckboxStyle<Trailing: View>: ToggleStyle {
    /// A row of a `CheckboxList`.
    let isRow: Bool
    /// After the words, and a control of its own: a time, a compact date.
    let trailing: Trailing

    func makeBody(configuration: Configuration) -> some View {
        CheckboxDrawing(configuration: configuration, isRow: isRow, trailing: trailing)
    }
}

extension ToggleStyle where Self == ConceptCheckboxStyle<EmptyView> {
    static var conceptCheckbox: Self { conceptCheckbox(row: false) }

    static func conceptCheckbox(row: Bool) -> Self { ConceptCheckboxStyle(isRow: row, trailing: EmptyView()) }
}

extension ToggleStyle where Self == ConceptCheckboxStyle<CheckboxValue> {
    /// - Parameter trailing: A value after the words: "20:30".
    static func conceptCheckbox(row: Bool = false, trailing: String) -> Self {
        ConceptCheckboxStyle(isRow: row, trailing: CheckboxValue(words: trailing))
    }
}

extension ToggleStyle {
    /// - Parameter trailing: A control after the words.
    static func conceptCheckbox<Trailing: View>(
        row: Bool = false, @ViewBuilder trailing: () -> Trailing
    ) -> Self where Self == ConceptCheckboxStyle<Trailing> {
        ConceptCheckboxStyle(isRow: row, trailing: trailing())
    }
}

struct CheckboxValue: View {
    let words: String

    var body: some View { Text(verbatim: words).type(.secondary).foregroundStyle(Palette.dim).fixedSize() }
}

/// Checkboxes under one question, in a box with a line between them.
struct CheckboxList<Rows: View>: View {
    private let legend: String
    private let hideLegend: Bool
    private let hint: String?
    private let rows: Rows

    init(legend: String, hideLegend: Bool = false, hint: String? = nil, @ViewBuilder rows: () -> Rows) {
        self.legend = legend
        self.hideLegend = hideLegend
        self.hint = hint
        self.rows = rows()
    }

    var body: some View {
        ChoiceFieldset(legend: legend, hideLegend: hideLegend, hint: hint) {
            Group(subviews: rows) { rows in
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        row.hairline(.bottom, row.id == rows.last?.id ? .clear : Palette.line)
                    }
                }
            }
            .background(Palette.sunken)
            .clipShape(.rounded(Radius.choice))
        }
    }
}

// MARK: - The drawing

extension EnvironmentValues {
    /// What a checkbox tells its words.
    @Entry fileprivate var checkboxState = CheckboxState()
}

private nonisolated struct CheckboxState: Equatable, Sendable {
    var isOn = false
    var isRow = false
}

private struct CheckboxDrawing<Trailing: View>: View {
    let configuration: ToggleStyleConfiguration
    let isRow: Bool
    let trailing: Trailing
    @State private var isPressed = false
    @State private var changes = 0

    var body: some View {
        let height = isRow ? Size.checkboxRowH : Size.target
        HStack(spacing: Space.s3) {
            Button {
                changes += 1
                configuration.isOn.toggle()
            } label: {
                HStack(spacing: Space.s3) {
                    CheckboxMark(isOn: configuration.isOn)
                    configuration.label
                        .environment(\.checkboxState, CheckboxState(isOn: configuration.isOn, isRow: isRow))
                }
                .padding(.vertical, isRow ? Space.s1 : 2)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(PressReader(isPressed: $isPressed))
            trailing
        }
        .padding(.horizontal, isRow ? Space.s4 : 0)
        .frame(minHeight: height)
        .pressState(isPressed, in: RoundedRectangle.rounded(isRow ? 0 : Radius.segment).inset(by: isRow ? 0 : -6))
        .foregroundStyle(Palette.ink)
        .haptic(.select, trigger: changes)
    }
}

/// Says when a button is held, for a drawing larger than the button.
private struct PressReader: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { isPressed = $1 }
    }
}

/// The box: an outline, or filled with ink round a check.
struct CheckboxMark: View {
    let isOn: Bool
    @ScaledMetric(relativeTo: .callout) private var size: CGFloat = Size.checkbox

    var body: some View {
        let shape: RoundedRectangle = .rounded(size * 6 / 22)
        shape.fill(isOn ? Palette.ink : Palette.surface)
            .innerRing(isOn ? .clear : Palette.lineField, width: 1.5, in: shape)
            .overlay {
                if isOn {
                    ConceptIconView(.check, size: size * 16 / 22, scales: false).foregroundStyle(Palette.onInk)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

#Preview("Checkboxes") {
    @Previewable @State var evening = true
    @Previewable @State var morning = false
    @Previewable @State var follow = true
    @Previewable @State var streak = false
    VStack(spacing: Space.s5) {
        CheckboxList(legend: "Ask me in", hint: "Leave both off to log it yourself.") {
            Toggle(isOn: $evening) { CheckboxLabel("Evening check-in") }
                .toggleStyle(.conceptCheckbox(row: true, trailing: "20:30"))
            Toggle(isOn: $morning) { CheckboxLabel("Morning check-in") }
                .toggleStyle(.conceptCheckbox(row: true, trailing: "07:00"))
            Toggle(isOn: $morning) { CheckboxLabel("Another") }
                .toggleStyle(.conceptCheckbox(row: true))
                .disabled(true)
        }
        Toggle(isOn: $follow) { CheckboxLabel("Also follow Mira") }.toggleStyle(.conceptCheckbox)
        Toggle(isOn: $streak) {
            CheckboxLabel("Show my streak on my profile", description: "Check-in records are public.")
        }
        .toggleStyle(.conceptCheckbox)
    }
    .padding()
    .background(Palette.page)
}
