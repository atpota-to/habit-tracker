// Quick picks of which one is chosen (docs/ios/port/10-design-system.md §9.3;
// the web's `Pick.jsx#PickGroup`).

import SwiftUI
import TrackerKit

/// One of a `PickGroup`'s picks.
struct PickOption<Value: Hashable> {
    var value: Value
    var title: String
    var sub: String?
    var disabled: Bool

    init(value: Value, title: String, sub: String? = nil, disabled: Bool = false) {
        self.value = value
        self.title = title
        self.sub = sub
        self.disabled = disabled
    }
}

extension PickOption: Sendable where Value: Sendable {}

struct PickGroup<Value: Hashable>: View {
    private let label: String
    private let options: [PickOption<Value>]
    private let selection: Value?
    private let onChange: (Value) -> Void
    private let onClear: (() -> Void)?
    private let onCard: Bool
    private let size: PickSize
    private let columns: Int?
    @State private var choices = 0
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - onChange: Called with another pick's value; a press on the chosen one
    ///     does nothing, unless `onClear` lets it go.
    ///   - columns: How many equal columns; `nil` puts them all in one row.
    init(
        label: String, options: [PickOption<Value>], selection: Value?, onChange: @escaping (Value) -> Void,
        onClear: (() -> Void)? = nil, onCard: Bool = false, size: PickSize = .md, columns: Int? = nil
    ) {
        self.label = label
        self.options = options
        self.selection = selection
        self.onChange = onChange
        self.onClear = onClear
        self.onCard = onCard
        self.size = size
        self.columns = columns
    }

    var body: some View {
        let across = max(columns ?? options.count, 1)
        // At the largest text a row of four would break every word, and at the
        // very largest a row of two.
        let most = textSize >= .accessibility4 ? 1 : textSize.isAccessibilitySize ? 2 : across
        BoardLayout(columns: .exactly(min(across, most)), gap: Space.s2) {
            ForEach(options, id: \.value) { option in
                PickButton(
                    title: option.title, sub: option.sub, onCard: onCard, size: size,
                    isChosen: option.value == selection, fillsCell: true
                ) { option.value == selection ? clear() : choose(option.value) }
                .disabled(option.disabled)
            }
        }
        .rovingChoice(
            count: options.count, selected: options.firstIndex { $0.value == selection },
            isDisabled: { options[$0].disabled }, choose: { choose(options[$0].value) })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
        .haptic(.select, trigger: choices)
    }

    private func choose(_ value: Value) {
        guard value != selection else { return }
        choices += 1
        onChange(value)
    }

    private func clear() {
        guard let onClear else { return }
        choices += 1
        onClear()
    }
}

#Preview("PickGroup") {
    @Previewable @State var value = 5.9
    let options = [
        PickOption(value: 5.0, title: "5 km"),
        PickOption(value: 5.9, title: "5.9 km", sub: "reaches 20"),
        PickOption(value: 10.0, title: "10 km", disabled: true),
    ]
    VStack(spacing: 0) {
        PickGroup(label: "Quick picks", options: options, selection: value, onChange: { value = $0 })
            .padding()
        PickGroup(label: "Quick picks", options: options, selection: value, onChange: { value = $0 }, onCard: true)
            .padding()
            .background(TrackerLabel.brick.palette.solid)
    }
    .trackerLabel(.brick)
}
