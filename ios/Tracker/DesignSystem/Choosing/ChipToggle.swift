// Chips of which any number are on (docs/ios/port/10-design-system.md §9.4;
// the web's `ChipToggle.jsx`): the ideas of a first run.

import SwiftUI
import TrackerKit

/// One of a group of chips, whether one of them is chosen or many.
struct ChipOption<Value: Hashable> {
    var value: Value
    var title: String
    /// A quieter word after it: "counts itself".
    var note: String?
    var disabled: Bool

    init(value: Value, title: String, note: String? = nil, disabled: Bool = false) {
        self.value = value
        self.title = title
        self.note = note
        self.disabled = disabled
    }
}

extension ChipOption: Sendable where Value: Sendable {}

/// What a chip sits on.
nonisolated enum ChipToggleSurface: Sendable {
    case page
    /// Inside a chosen `ChoiceCard`, which is the chip's own colour: it takes
    /// the page's, and a line round it.
    case sunken
}

struct ChipToggle: View {
    private let title: String
    private let note: String?
    private let name: String?
    private let surface: ChipToggleSurface
    @Binding private var isOn: Bool

    /// - Parameter name: What VoiceOver reads, where the title is cut short:
    ///   "Monday" for "Mon".
    init(title: String, note: String? = nil, name: String? = nil, surface: ChipToggleSurface = .page, isOn: Binding<Bool>) {
        self.title = title
        self.note = note
        self.name = name
        self.surface = surface
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(verbatim: title)
            if let note { Text(verbatim: note).type(.micro).foregroundStyle(Palette.dim).setsOwnType() }
        }
        .toggleStyle(ChipToggleStyle(surface: surface))
        .accessibilityLabel(Text(verbatim: FieldLabel.name(name ?? title, note: note)))
    }
}

struct ChipToggleStyle: ToggleStyle {
    var surface = ChipToggleSurface.page

    func makeBody(configuration: Configuration) -> some View {
        ChipToggleDrawing(configuration: configuration, surface: surface)
    }
}

private struct ChipToggleDrawing: View {
    let configuration: ToggleStyleConfiguration
    let surface: ChipToggleSurface
    @State private var changes = 0
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.chip)
        let isOn = configuration.isOn
        Button {
            changes += 1
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 6) {
                if isOn { ConceptIconView(.check, size: 16, relativeTo: .subheadline) }
                configuration.label.type(.rowSm, weight: isOn ? .heavy : .bold)
            }
            .padding(.leading, isOn ? 10 : 14)
            .padding(.trailing, 14)
            .frame(minHeight: Size.target)
            // Under a pointer it darkens a little; held, it does nothing more.
            .background {
                shape.fill(surface == .page ? Palette.sunken : Palette.surface)
                    .overlay { shape.fill(Palette.ink).opacity(isHovered && isEnabled ? 0.06 : 0) }
            }
            .innerRing(isOn ? Palette.ink : surface == .page ? .clear : Palette.lineField, width: isOn ? 2 : 1, in: shape)
            .foregroundStyle(isEnabled ? Palette.ink : Palette.dim)
            .contentShape(shape)
        }
        .buttonStyle(ChipToggleButtonStyle())
        .speaksAsToggle(configuration)
        .onHover { isHovered = $0 }
        .haptic(.select, trigger: changes)
    }
}

/// A style that draws nothing of its own, so a held chip isn't dimmed.
private struct ChipToggleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

struct ChipToggleGroup<Value: Hashable>: View {
    private let label: String
    private let options: [ChipOption<Value>]
    @Binding private var selection: [Value]

    /// - Parameters:
    ///   - label: The question over them, for VoiceOver.
    ///   - selection: Those that are on, always in the options' order.
    init(label: String, options: [ChipOption<Value>], selection: Binding<[Value]>) {
        self.label = label
        self.options = options
        _selection = selection
    }

    var body: some View {
        FlowLayout(spacing: Space.s2) {
            ForEach(options, id: \.value) { option in
                ChipToggle(
                    title: option.title, note: option.note,
                    isOn: Binding(
                        get: { selection.contains(option.value) },
                        set: { selection = Self.toggled(option.value, isOn: $0, in: selection, options: options) })
                )
                .disabled(option.disabled)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
    }

    /// The selection once `value` goes on or off: the options that are on, in
    /// their order. A value that is no option is dropped.
    static func toggled(_ value: Value, isOn: Bool, in selection: [Value], options: [ChipOption<Value>]) -> [Value] {
        options.map(\.value).filter { $0 == value ? isOn : selection.contains($0) }
    }
}

#Preview("ChipToggleGroup") {
    @Previewable @State var picked = ["running", "water"]
    ChipToggleGroup(
        label: "What would you like to keep track of?",
        options: [
            .init(value: "running", title: "Running"), .init(value: "water", title: "Water"),
            .init(value: "mood", title: "Mood"), .init(value: "guitar", title: "Guitar practice"),
            .init(value: "bsky", title: "Bluesky posts", note: "counts itself"),
            .init(value: "off", title: "Coffee", disabled: true),
        ],
        selection: $picked
    )
    .padding()
    .background(Palette.page)
}
