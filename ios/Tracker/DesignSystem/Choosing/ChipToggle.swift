// Chips of which any number are on (docs/ios/port/10-design-system.md §9.4;
// the web's `ChipToggle.jsx`): the ideas of a first run. A chip may carry a
// second line under its title saying what it stands for ("8 a day", "counts
// itself": D-60); it is then 48pt high, and so are the chips beside it.

import SwiftUI
import TrackerKit

/// One of a group of chips, whether one of them is chosen or many.
struct ChipOption<Value: Hashable> {
    var value: Value
    var title: String
    /// A second line under it, saying what it stands for: "8 a day". Drawn by
    /// `ChipToggleGroup`.
    var sub: String?
    /// A quieter word after it, on its line.
    var note: String?
    /// An emoji before the title, drawn by `ChipRadioGroup` and never read out.
    var emoji: String?
    /// What VoiceOver reads in place of the title and the note: "Fitness, 2
    /// picked" for "Fitness 2".
    var name: String?
    var disabled: Bool

    init(value: Value, title: String, sub: String? = nil, note: String? = nil, emoji: String? = nil, name: String? = nil,
         disabled: Bool = false) {
        self.value = value
        self.title = title
        self.sub = sub
        self.note = note
        self.emoji = emoji
        self.name = name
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
    private let sub: String?
    private let note: String?
    private let name: String?
    private let surface: ChipToggleSurface
    private let isTall: Bool
    @Binding private var isOn: Bool

    /// - Parameters:
    ///   - sub: A second line under the title: what the chip stands for.
    ///   - name: What VoiceOver reads, where the title is cut short: "Monday"
    ///     for "Mon".
    ///   - tall: As high as a chip with a second line, for one beside such.
    init(title: String, sub: String? = nil, note: String? = nil, name: String? = nil, surface: ChipToggleSurface = .page,
         tall: Bool = false, isOn: Binding<Bool>) {
        self.title = title
        self.sub = sub
        self.note = note
        self.name = name
        self.surface = surface
        isTall = tall || sub != nil
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            if let sub {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title)
                    Text(verbatim: sub).type(.micro, weight: .bold).foregroundStyle(Palette.dim).setsOwnType()
                }
                .multilineTextAlignment(.leading)
            } else {
                Text(verbatim: title)
            }
            if let note { Text(verbatim: note).type(.micro).foregroundStyle(Palette.dim).setsOwnType() }
        }
        .toggleStyle(ChipToggleStyle(surface: surface, isTall: isTall))
        .accessibilityLabel(Text(verbatim: FieldLabel.name(FieldLabel.name(name ?? title, note: sub), note: note)))
    }
}

extension ChipToggle {
    /// A chip with a second line: the web's 48px.
    static let tallHeight: CGFloat = 48
}

struct ChipToggleStyle: ToggleStyle {
    var surface = ChipToggleSurface.page
    /// Two lines high (`ChipToggle.tallHeight`).
    var isTall = false

    func makeBody(configuration: Configuration) -> some View {
        ChipToggleDrawing(configuration: configuration, surface: surface, isTall: isTall)
    }
}

private struct ChipToggleDrawing: View {
    let configuration: ToggleStyleConfiguration
    let surface: ChipToggleSurface
    let isTall: Bool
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
            .frame(minHeight: isTall ? ChipToggle.tallHeight : Size.target)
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
        // One chip with a second line makes the group's rows two lines high.
        let isTall = options.contains { $0.sub != nil }
        FlowLayout(spacing: Space.s2) {
            ForEach(options, id: \.value) { option in
                ChipToggle(
                    title: option.title, sub: option.sub, note: option.note, tall: isTall,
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
            .init(value: "running", title: "Running", sub: "500 km a year"), .init(value: "water", title: "Water", sub: "8 a day"),
            .init(value: "mood", title: "Mood", sub: "1 to 5"), .init(value: "journal", title: "Journal"),
            .init(value: "bsky", title: "Bluesky posts", sub: "counts itself"),
            .init(value: "off", title: "Coffee", sub: "tracking", disabled: true),
        ],
        selection: $picked
    )
    .padding()
    .background(Palette.page)
}
