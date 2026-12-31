// One choice from a short list, showing the one it has (docs/ios/port/
// 10-design-system.md §9.4; the web's `Select.jsx`): "Public", "Group by
// Check-in", "This week". The system's menu is behind the drawn face.

import SwiftUI
import TrackerKit

nonisolated enum SelectLook: Sendable, CaseIterable {
    /// In a row of settings.
    case sunken
    /// In an iPad's header.
    case outline
    /// The words and their chevron alone.
    case bare
    /// Among text fields, as wide and as tall as they are.
    case field
}

nonisolated enum SelectSize: Sendable, CaseIterable {
    case md, sm
}

struct SelectItem<Value: Hashable> {
    var value: Value
    var title: String
    /// Listed, and can't be chosen.
    var disabled: Bool

    init(value: Value, title: String, disabled: Bool = false) {
        self.value = value
        self.title = title
        self.disabled = disabled
    }
}

extension SelectItem: Sendable where Value: Sendable {}

struct SelectMenu<Value: Hashable>: View {
    private let label: String
    private let lead: String?
    private let look: SelectLook
    private let size: SelectSize
    private let placeholder: String
    private let options: [SelectItem<Value>]
    @Binding private var selection: Value
    private let disabled: Bool
    @State private var choices = 0

    /// - Parameters:
    ///   - label: What it chooses, for VoiceOver: "Running visibility". With a
    ///     `lead`, say the same words.
    ///   - lead: Quieter words before the value: "Group by".
    ///   - placeholder: What it shows while the selection is none of its
    ///     options: "Choose".
    init(
        label: String, lead: String? = nil, look: SelectLook = .sunken, size: SelectSize = .md, placeholder: String = "",
        options: [SelectItem<Value>], selection: Binding<Value>, disabled: Bool = false
    ) {
        self.label = label
        self.lead = lead
        self.look = look
        self.size = size
        self.placeholder = placeholder
        self.options = options
        _selection = selection
        self.disabled = disabled
    }

    var body: some View {
        Menu {
            if options.contains(where: { $0.value == selection }) {
                Picker(selection: Binding(get: { selection }, set: choose)) {
                    ForEach(options, id: \.value) { option in
                        Text(verbatim: option.title).tag(option.value).selectionDisabled(option.disabled)
                    }
                } label: {
                    Text(verbatim: label)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } else {
                // A picker needs a tag for what is chosen, and nothing is.
                ForEach(options, id: \.value) { option in
                    Button { choose(option.value) } label: { Text(verbatim: option.title) }.disabled(option.disabled)
                }
            }
        } label: {
            Text(verbatim: current)
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(SelectStyle(lead: lead, look: look, size: size))
        .disabled(disabled)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: current))
        // What it shows is a name for Voice Control too, where its own isn't drawn.
        .accessibilityInputLabels([lead, current, label].compactMap { $0 }.filter { !$0.isEmpty }.map { Text(verbatim: $0) })
        .haptic(.select, trigger: choices)
    }

    private var current: String { options.first { $0.value == selection }?.title ?? placeholder }

    private func choose(_ value: Value) {
        guard value != selection else { return }
        choices += 1
        selection = value
    }
}

extension SelectMenu where Value == String {
    /// The same over the options a form's model lists (`MeasureOptions`).
    init(
        label: String, lead: String? = nil, look: SelectLook = .sunken, size: SelectSize = .md,
        options: [SelectOption], selection: Binding<String>, disabled: Bool = false
    ) {
        self.init(
            label: label, lead: lead, look: look, size: size,
            options: options.map { SelectItem(value: $0.value, title: $0.label, disabled: $0.disabled) },
            selection: selection, disabled: disabled)
    }
}

private struct SelectStyle: ButtonStyle {
    let lead: String?
    let look: SelectLook
    let size: SelectSize

    func makeBody(configuration: Configuration) -> some View {
        SelectFace(lead: lead, look: look, size: size, value: configuration.label, isOpen: configuration.isPressed)
    }
}

private struct SelectFace<Value: View>: View {
    let lead: String?
    let look: SelectLook
    let size: SelectSize
    let value: Value
    let isOpen: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let shape: RoundedRectangle = .rounded(look == .field ? Radius.field : Radius.segment)
        HStack(spacing: gap) {
            // Side by side, the largest words would each have half the width.
            words {
                if let lead { Text(verbatim: lead).type(role, weight: .semibold).foregroundStyle(Palette.dim) }
                value
                    .type(role, weight: weight)
                    .frame(maxWidth: look == .field ? .infinity : nil, alignment: .leading)
            }
            ConceptIconView(.chevronDown, size: 14, relativeTo: look == .field ? .callout : .subheadline)
        }
        .multilineTextAlignment(.leading)
        .padding(padding)
        .frame(maxWidth: look == .field ? .infinity : nil, minHeight: height)
        .background(fill, in: shape)
        .innerRing(ring.color, width: ring.width, in: shape)
        .animation(Motion.quick, value: isHovered)
        .animation(Motion.quick, value: isOpen)
        .frame(minHeight: Size.target)
        .contentShape(.rect)
        .foregroundStyle(Palette.ink)
        .opacity(isEnabled ? 1 : 0.55)
        .onHover { isHovered = $0 }
    }

    private var words: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: gap))
    }

    private var role: TypeRole {
        if look == .field { return .row }
        return size == .sm ? .caption : .secondary
    }

    private var weight: ConceptWeight {
        switch look {
        case .field: .semibold
        case .bare where size == .md: .heavy
        default: .bold
        }
    }

    private var gap: CGFloat {
        switch look {
        case .outline: 6
        case .field: 10
        default: Space.s1
        }
    }

    private var height: CGFloat {
        switch look {
        case .sunken, .outline: 40
        case .bare: Size.target
        case .field: Size.fieldH
        }
    }

    private var padding: EdgeInsets {
        switch look {
        case .bare: EdgeInsets(top: 0, leading: Space.s2, bottom: 0, trailing: 6)
        // Over and under them for a choice on several lines.
        case .field: EdgeInsets(top: 6, leading: Space.s4, bottom: 6, trailing: Space.s4)
        default: EdgeInsets(top: 6, leading: Space.s3, bottom: 6, trailing: 10)
        }
    }

    private var fill: Color {
        if look != .field, isEnabled, isHovered || isOpen { return Palette.fill }
        return switch look {
        case .sunken: Palette.sunken
        case .outline, .field: Palette.surface
        case .bare: .clear
        }
    }

    private var ring: (color: Color, width: CGFloat) {
        switch look {
        case .outline: (Palette.line, 1)
        case .field: isOpen ? (Palette.ink, 2) : (Palette.lineField, 1)
        default: (.clear, 0)
        }
    }
}

#Preview("SelectMenu") {
    @Previewable @State var who = "public"
    @Previewable @State var group = "checkin"
    let whos = [SelectItem(value: "public", title: "Public"), SelectItem(value: "unlisted", title: "Off your profile")]
    let groups = [SelectItem(value: "checkin", title: "Check-in"), SelectItem(value: "colour", title: "Colour")]
    VStack(alignment: .leading, spacing: Space.s4) {
        SelectMenu(label: "Running visibility", options: whos, selection: $who)
        SelectMenu(label: "Group by", lead: "Group by", look: .outline, options: groups, selection: $group)
        SelectMenu(label: "Group", look: .bare, options: groups, selection: $group)
        SelectMenu(label: "Group", look: .field, options: groups, selection: $group)
        SelectMenu(label: "Group", size: .sm, options: groups, selection: $group, disabled: true)
    }
    .padding()
    .background(Palette.page)
}
