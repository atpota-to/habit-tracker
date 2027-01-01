// One choice as separate chips (docs/ios/port/10-design-system.md §9.4; the
// web's `ChipRadio.jsx`): "Today", "Yesterday", "Pick a day".

import SwiftUI
import TrackerKit

struct ChipRadioGroup<Value: Hashable>: View {
    private let legend: String
    private let hideLegend: Bool
    private let options: [ChipOption<Value>]
    @Binding private var selection: Value
    private let wrap: Bool
    @State private var choices = 0

    /// - Parameters:
    ///   - legend: What they choose. VoiceOver reads it even where `hideLegend`
    ///     keeps it off the screen.
    ///   - wrap: Goes on to another row when one is full; `false` for a row that
    ///     scrolls sideways.
    init(
        legend: String, hideLegend: Bool = false, options: [ChipOption<Value>], selection: Binding<Value>,
        wrap: Bool = true
    ) {
        self.legend = legend
        self.hideLegend = hideLegend
        self.options = options
        _selection = selection
        self.wrap = wrap
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !hideLegend { FieldLabel(legend).accessibilityHidden(true) }
            let arrangement = wrap ? AnyLayout(FlowLayout(spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s2))
            arrangement {
                ForEach(options, id: \.value) { chip($0) }
            }
            .rovingChoice(
                count: options.count, selected: options.firstIndex { $0.value == selection },
                isDisabled: { options[$0].disabled }, choose: { choose(options[$0].value) })
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: legend))
        .haptic(.select, trigger: choices)
    }

    private func chip(_ option: ChipOption<Value>) -> some View {
        let isChosen = option.value == selection
        return Button { choose(option.value) } label: {
            if let emoji = option.emoji {
                HStack(spacing: 6) {
                    EmojiView(emoji, size: 16, relativeTo: .subheadline)
                    Text(verbatim: option.title)
                }
            } else {
                Text(verbatim: option.title)
            }
        }
            .buttonStyle(ChipRadioStyle(note: option.note, isChosen: isChosen))
            .accessibilityLabel(Text(verbatim: option.name ?? FieldLabel.name(option.title, note: option.note)))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .disabled(option.disabled)
    }

    private func choose(_ value: Value) {
        guard value != selection else { return }
        choices += 1
        selection = value
    }
}

private struct ChipRadioStyle: ButtonStyle {
    let note: String?
    let isChosen: Bool

    func makeBody(configuration: Configuration) -> some View {
        ChipRadioDrawing(note: note, isChosen: isChosen, label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct ChipRadioDrawing<Label: View>: View {
    let note: String?
    let isChosen: Bool
    let label: Label
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.chip)
        HStack(spacing: 6) {
            label.type(.rowSm, weight: isChosen ? .heavy : .bold)
            if let note { Text(verbatim: note).type(.micro).foregroundStyle(Palette.dim) }
        }
        .multilineTextAlignment(.leading)
        .padding(.leading, 14)
        .padding(.trailing, isChosen ? 30 : 14)
        .frame(minWidth: Size.target, minHeight: Size.target)
        .background(Palette.chipFill, in: shape)
        .innerRing(isChosen ? Palette.ink : .clear, width: 2, in: shape)
        .overlay(alignment: .trailing) {
            if isChosen { CheckDisc(size: 16, check: 10).padding(.trailing, Space.s2) }
        }
        .contentShape(shape)
        .pressState(isPressed, in: shape)
        .foregroundStyle(Palette.ink)
        .opacity(isEnabled ? 1 : 0.55)
    }
}

#Preview("ChipRadioGroup") {
    @Previewable @State var unit = "km"
    ChipRadioGroup(
        legend: "Unit",
        options: [
            .init(value: "km", title: "km"), .init(value: "mi", title: "miles"),
            .init(value: "steps", title: "steps", disabled: true),
        ],
        selection: $unit
    )
    .padding()
    .background(Palette.page)
}
