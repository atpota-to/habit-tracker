// A small label of something: "Run 8.4 km", "Off your profile", "Default"
// (docs/ios/port/10-design-system.md §9.6; the web's `Chip.jsx`). It shows, it
// isn't pressed; `RemovableChip` has one button, at its end.

import SwiftUI
import TrackerKit

nonisolated enum ChipTone: Sendable, CaseIterable {
    /// The tracker's tint: what someone logged.
    case tint
    /// On the check-in's ink, with the tracker's dot: the hero's queue.
    case dark
    /// The quiet fill: a level.
    case neutral
    /// A small one on a card: "Default".
    case badge
    /// On a tracker's solid, in the colour of the words around it.
    case onSolid
}

nonisolated enum ChipSize: Sendable, CaseIterable {
    case sm, md, lg
}

struct Chip: View {
    private let text: String
    private let tone: ChipTone
    private let color: TrackerLabel?
    private let size: ChipSize
    private let dot: Bool
    private let icon: ConceptIcon?

    /// - Parameters:
    ///   - color: The tracker's; `nil` takes the one around it.
    ///   - dot: The tracker's dot before the words. A dark chip has one unless
    ///     told not to.
    init(
        _ text: String, tone: ChipTone = .tint, color: TrackerLabel? = nil, size: ChipSize = .md, dot: Bool? = nil,
        icon: ConceptIcon? = nil
    ) {
        self.text = text
        self.tone = tone
        self.color = color
        self.size = size
        self.dot = dot ?? (tone == .dark)
        self.icon = icon
    }

    var body: some View {
        ChipDrawing(text: text, tone: tone, size: size, dot: dot, icon: icon).trackerLabel(color)
    }
}

private struct ChipDrawing: View {
    let text: String
    let tone: ChipTone
    let size: ChipSize
    let dot: Bool
    let icon: ConceptIcon?
    @Environment(\.trackerLabel) private var label
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let l = label.palette
        HStack(spacing: tone == .dark ? 7 : 6) {
            if dot { Circle().fill(l.dot).frame(width: Size.queueDot, height: Size.queueDot) }
            if let icon { ConceptIconView(icon, size: 14, relativeTo: role.spec.style ?? .body) }
            Text(verbatim: text).type(role, weight: tone == .neutral ? .heavy : .bold)
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
        }
        .padding(padding)
        .frame(minHeight: minHeight)
        .background(fill(l), in: .rounded(radius))
        .modifier(ChipInk(color: ink(l)))
        .accessibilityElement(children: .combine)
    }

    // A tone with a size of its own keeps it, whatever `size` says.

    private var role: TypeRole {
        switch (tone, size) {
        case (.badge, _): .micro
        case (.onSolid, _), (_, .sm): .caption
        case (_, .md): .secondary
        case (_, .lg): .rowSm
        }
    }

    private var minHeight: CGFloat {
        if tone == .badge { return 22 }
        return switch size {
        case .sm: 28
        case .md: Size.chipH
        case .lg: Size.target
        }
    }

    private var padding: EdgeInsets {
        if tone == .dark { return EdgeInsets(top: 0, leading: 9, bottom: 0, trailing: 12) }
        let sides: CGFloat = if tone == .badge { Space.s2 } else {
            switch size {
            case .sm: 10
            case .md: 11
            case .lg: 14
            }
        }
        return EdgeInsets(top: 0, leading: sides, bottom: 0, trailing: sides)
    }

    private var radius: CGFloat {
        switch (tone, size) {
        case (.dark, _), (.badge, _), (.onSolid, _), (_, .sm): 999
        case (_, .md): Radius.segment
        case (_, .lg): Radius.chip
        }
    }

    private func fill(_ l: LabelPalette) -> Color {
        switch tone {
        case .tint: l.tint
        case .dark: Palette.checkinChip
        case .neutral: Palette.fill
        case .badge: Palette.fill3
        case .onSolid: Palette.onSolidWash2
        }
    }

    private func ink(_ l: LabelPalette) -> Color? {
        switch tone {
        case .tint: l.ink
        case .dark: Palette.checkinInk
        case .neutral, .badge: Palette.ink
        case .onSolid: nil
        }
    }
}

/// `nil` takes the colour of the words around it.
private struct ChipInk: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        if let color { content.foregroundStyle(color) } else { content }
    }
}

/// A chip you can take away: "5 km ×". Its button goes with it, so the screen
/// moves VoiceOver to the next chip's button or to Add.
struct RemovableChip: View {
    private let text: String
    private let removeLabel: String
    private let outline: Bool
    private let quiet: Bool
    private let removeDisabled: Bool
    private let onRemove: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - removeLabel: Its button's name; "Remove 5 km" when `nil`.
    ///   - outline: A surface with a line round it, for the iPad's canvas.
    ///   - quiet: Dim words that may take more than one line: one still being
    ///     looked up, or not found.
    ///   - removeDisabled: Keeps the button in its place, doing nothing, while a
    ///     form is busy.
    init(
        _ text: String, removeLabel: String? = nil, outline: Bool = false, quiet: Bool = false, removeDisabled: Bool = false,
        onRemove: @escaping () -> Void
    ) {
        self.text = text
        self.removeLabel = removeLabel ?? A11yText.removeLabel(text)
        self.outline = outline
        self.quiet = quiet
        self.removeDisabled = removeDisabled
        self.onRemove = onRemove
    }

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.chip)
        HStack(spacing: 0) {
            Text(verbatim: text).type(.rowSm, weight: quiet ? .semibold : .bold)
                .lineLimit(quiet || textSize.isAccessibilitySize ? nil : 1).foregroundStyle(quiet ? Palette.dim : Palette.ink)
                .padding(.vertical, quiet ? 10 : 0)
                // What it is, then its button, which starts higher.
                .accessibilitySortPriority(1)
            Button(action: onRemove) {
                ConceptIconView(.close, size: 14, relativeTo: .subheadline, weight: .bold)
                    .frame(minWidth: Size.target, minHeight: Size.target)
            }
            .buttonStyle(RemoveStyle())
            .disabled(removeDisabled)
            .accessibilityLabel(Text(verbatim: removeLabel))
        }
        .padding(.leading, 14)
        .frame(minHeight: Size.target)
        .background(outline ? Palette.surface : Palette.sunken, in: shape)
        .innerRing(outline ? Palette.lineField : .clear, width: 1.5, in: shape)
        .accessibilityElement(children: .contain)
    }

    private struct RemoveStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Drawing(label: configuration.label, isPressed: configuration.isPressed)
        }

        private struct Drawing<Label: View>: View {
            let label: Label
            let isPressed: Bool
            @Environment(\.isEnabled) private var isEnabled

            var body: some View {
                let shape: RoundedRectangle = .rounded(Radius.chip)
                label
                    .contentShape(shape)
                    .pressState(isPressed, in: shape, hover: .highlight)
                    .foregroundStyle(isEnabled ? Palette.dim : Palette.iconDim)
            }
        }
    }
}

#Preview("Chip") {
    VStack(alignment: .leading, spacing: Space.s4) {
        HStack(spacing: 6) {
            Chip("Run 8.4 km", color: .brick)
            Chip("Reading 40m", color: .plum)
            Chip("Meditate", color: .moss, size: .sm)
        }
        HStack {
            Chip("Level 14 · Dedicated", tone: .neutral, size: .sm)
            Chip("Default", tone: .badge)
        }
        HStack {
            RemovableChip("5 km") {}
            RemovableChip("10 km", outline: true) {}
        }
        Chip("Mood", tone: .dark, color: .plum).padding().background(Palette.checkin)
        Chip("Off your profile", tone: .onSolid, icon: .eyeOff)
            .foregroundStyle(TrackerLabel.plum.palette.onSolid)
            .padding()
            .background(TrackerLabel.plum.palette.solid)
    }
    .padding()
    .background(Palette.page)
}

#Preview("Chip, dark, large text") {
    FlowLayout(spacing: 6) {
        Chip("Run 8.4 km", color: .brick)
        Chip("Water 8 of 8", color: .slate)
        RemovableChip("5 km") {}
    }
    .padding()
    .background(Palette.page)
    .dynamicTypeSize(.accessibility2)
    .preferredColorScheme(.dark)
}
