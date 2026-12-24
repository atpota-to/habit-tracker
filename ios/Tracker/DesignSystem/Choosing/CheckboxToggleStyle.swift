// A checkbox, by itself or in a list of them (docs/ios/port/
// 10-design-system.md §9.4; the web's `Checkbox.jsx`). iOS has no checkbox of
// its own, so this draws one on a `Toggle`:
//
//     Toggle(isOn: $follows) { CheckboxLabel("Also follow Mira") }
//         .toggleStyle(.conceptCheckbox)
//     CheckboxList(legend: "Ask me in") {
//         Toggle(isOn: $evening) { CheckboxLabel("Evening check-in") }
//             .toggleStyle(.conceptCheckbox(row: true, trailing: "20:30"))
//         CheckboxRow("Morning check-in", isOn: $morning) { DatePicker(…) }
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
                .foregroundStyle(isEnabled ? Palette.ink : Palette.dim)
            if let description {
                Text(verbatim: description).type(.caption).foregroundStyle(Palette.dim)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// A checkbox that says "Evening check-in, 20:30" as one thing. For a control
/// after the words, `CheckboxRow`.
struct ConceptCheckboxStyle: ToggleStyle {
    /// A row of a `CheckboxList`.
    let isRow: Bool
    /// After the words: "20:30".
    let value: String?
    /// The box stands by the first line of its words rather than their middle.
    let isTop: Bool

    func makeBody(configuration: Configuration) -> some View {
        CheckboxDrawing(configuration: configuration, isRow: isRow, value: value, isTop: isTop)
    }
}

extension ToggleStyle where Self == ConceptCheckboxStyle {
    static var conceptCheckbox: Self { conceptCheckbox() }

    /// - Parameters:
    ///   - trailing: A value after the words: "20:30".
    ///   - top: For words of several lines: the box stands by the first.
    static func conceptCheckbox(row: Bool = false, trailing: String? = nil, top: Bool = false) -> Self {
        ConceptCheckboxStyle(isRow: row, value: trailing, isTop: top)
    }
}

/// A checkbox with a control after its words, such as a compact time. A
/// toggle's style can't hold one: VoiceOver takes a toggle for one thing, and
/// the control in it for the toggle's name.
struct CheckboxRow<Trailing: View>: View {
    private let title: String
    private let description: String?
    @Binding private var isOn: Bool
    private let isRow: Bool
    private let trailing: Trailing
    @State private var isPressed = false

    /// - Parameters:
    ///   - row: In a `CheckboxList`.
    ///   - trailing: The control, with a name of its own.
    init(
        _ title: String, description: String? = nil, isOn: Binding<Bool>, row: Bool = true,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.description = description
        _isOn = isOn
        isRow = row
        self.trailing = trailing()
    }

    var body: some View {
        CheckboxFrame(isRow: isRow, isPressed: isPressed, indents: false) {
            Toggle(isOn: $isOn) { CheckboxLabel(title, description: description) }
                .toggleStyle(CheckboxTextStyle(isRow: isRow, isPressed: $isPressed))
        } trailing: {
            trailing
        }
    }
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

private struct CheckboxDrawing: View {
    let configuration: ToggleStyleConfiguration
    let isRow: Bool
    let value: String?
    let isTop: Bool
    @State private var isPressed = false

    var body: some View {
        CheckboxFrame(isRow: isRow, isPressed: isPressed) {
            CheckboxText(configuration: configuration, isRow: isRow, isTop: isTop, isPressed: $isPressed)
        } trailing: {
            if let value { Text(verbatim: value).type(.secondary).foregroundStyle(Palette.dim).fixedSize() }
        }
    }
}

/// The part that is pressed, by itself.
private struct CheckboxTextStyle: ToggleStyle {
    let isRow: Bool
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        CheckboxText(configuration: configuration, isRow: isRow, isPressed: $isPressed)
    }
}

/// The box and its words.
private struct CheckboxText: View {
    let configuration: ToggleStyleConfiguration
    let isRow: Bool
    var isTop = false
    @Binding var isPressed: Bool
    @State private var changes = 0

    var body: some View {
        Button {
            let was = configuration.isOn
            configuration.isOn = !was
            // One that can't be ticked by hand stays as it is, and is not felt.
            if configuration.isOn != was { changes += 1 }
        } label: {
            HStack(alignment: isTop ? .top : .center, spacing: Space.s3) {
                CheckboxMark(isOn: configuration.isOn)
                    .padding(.top, isTop ? 1 : 0)
                configuration.label
                    .environment(\.checkboxState, CheckboxState(isOn: configuration.isOn, isRow: isRow))
            }
            .padding(.vertical, isRow ? Space.s1 : 2)
            .frame(maxWidth: .infinity, minHeight: isRow ? Size.checkboxRowH : Size.target, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(PressReader(isPressed: $isPressed))
        .speaksAsToggle(configuration)
        .haptic(.select, trigger: changes)
    }
}

/// What holds the words and what follows them, and darkens as one while the
/// words are held.
private struct CheckboxFrame<Words: View, Trailing: View>: View {
    let isRow: Bool
    let isPressed: Bool
    /// Whether what goes under the words starts where they do. A control needs
    /// the whole width.
    var indents = true
    @ViewBuilder let words: Words
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .callout) private var box: CGFloat = Size.checkbox

    var body: some View {
        // At the largest text what follows the words goes under them, which
        // would otherwise break inside a word.
        let isStacked = textSize.isAccessibilitySize
        let arrangement = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s3))
        arrangement {
            words
            trailing
                .padding(.leading, isStacked && indents ? box + Space.s3 : 0)
                .padding(.bottom, isStacked ? Space.s2 : 0)
        }
        .padding(.horizontal, isRow ? Space.s4 : 0)
        .pressState(isPressed, in: RoundedRectangle.rounded(isRow ? 0 : Radius.segment).inset(by: isRow ? 0 : -6))
        .foregroundStyle(Palette.ink)
    }
}

extension View {
    /// What a toggle's style built on a button is to VoiceOver: the switch, not
    /// a button inside one, which would leave the switch without its name.
    func speaksAsToggle(_ configuration: ToggleStyleConfiguration) -> some View {
        accessibilityRepresentation { Toggle(configuration).toggleStyle(.switch) }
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
    @Environment(\.isEnabled) private var isEnabled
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
            .opacity(isEnabled ? 1 : 0.45)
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
