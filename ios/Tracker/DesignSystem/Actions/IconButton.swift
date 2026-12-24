// A round button with an icon and no words (docs/ios/port/10-design-system.md
// §9.3; the web's `IconButton.jsx`): the bell, a sheet's close, a stepper's
// minus and plus.

import SwiftUI
import TrackerKit

nonisolated enum IconButtonVariant: Sendable, CaseIterable {
    /// The quiet fill, its icon in ink.
    case fill
    /// No fill, its icon in the colour of where it sits.
    case bare
    /// A wash over a tracker's solid.
    case wash
    /// The surface with a line round it.
    case outline
}

nonisolated enum IconButtonSize: Sendable, CaseIterable {
    case sm, md, lg

    /// The circle, which doesn't grow with the text: 44, 48 and 52.
    var diameter: CGFloat {
        switch self {
        case .sm: Size.target
        case .md: Size.iconButton
        case .lg: Size.fieldH
        }
    }
}

struct IconButton: View {
    private let label: String
    private let icon: ConceptIcon
    private let variant: IconButtonVariant
    private let size: IconButtonSize
    private let iconSize: CGFloat?
    private let badge: Bool
    private let pressed: Bool?
    private let waits: Bool
    private let target: ActionTarget

    /// - Parameters:
    ///   - label: Its name. Say a badge's count in it: "Notifications, 2 new".
    ///   - iconSize: A smaller icon than its own: a sheet's close.
    ///   - badge: A dot at its top edge: something is waiting.
    ///   - pressed: Whether it is on, for a button that turns something on and
    ///     off; `nil` for any other.
    ///   - waits: Drawn as a disabled one, but focus stays on it (the web's
    ///     `aria-disabled`), as Move up's at the top of a list: the action does
    ///     nothing, and an `.accessibilityHint` says why.
    init(
        label: String, icon: ConceptIcon, variant: IconButtonVariant = .fill, size: IconButtonSize = .sm,
        iconSize: CGFloat? = nil, badge: Bool = false, pressed: Bool? = nil, waits: Bool = false, action: @escaping () -> Void
    ) {
        self.init(
            label: label, icon: icon, variant: variant, size: size, iconSize: iconSize, badge: badge, pressed: pressed,
            waits: waits, target: .perform(action))
    }

    /// The same, opening a page.
    init(
        label: String, icon: ConceptIcon, variant: IconButtonVariant = .fill, size: IconButtonSize = .sm,
        iconSize: CGFloat? = nil, badge: Bool = false, pressed: Bool? = nil, waits: Bool = false, target: ActionTarget
    ) {
        self.label = label
        self.icon = icon
        self.variant = variant
        self.size = size
        self.iconSize = iconSize
        self.badge = badge
        self.pressed = pressed
        self.waits = waits
        self.target = target
    }

    var body: some View {
        ActionLink(target: target) {
            IconButtonFace(
                icon, variant: variant, size: size, iconSize: iconSize, badge: badge, pressed: pressed == true, waits: waits)
        }
        .buttonStyle(IconButtonStyle())
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(pressed == nil ? [] : .isToggle)
        .accessibilityAddTraits(pressed == true ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            ConceptIconView(icon)
            Text(verbatim: label)
        }
    }
}

/// How an `IconButton` looks, for the label of something that isn't one: a
/// `Menu` behind the three dots, a `ShareLink`.
struct IconButtonFace: View {
    private let icon: ConceptIcon
    private let variant: IconButtonVariant
    private let size: IconButtonSize
    private let iconSize: CGFloat?
    private let badge: Bool
    private let pressed: Bool
    private let waits: Bool
    @Environment(\.isEnabled) private var isNotDisabled
    @Environment(\.isHeldDown) private var isHeldDown

    init(
        _ icon: ConceptIcon, variant: IconButtonVariant = .fill, size: IconButtonSize = .sm, iconSize: CGFloat? = nil,
        badge: Bool = false, pressed: Bool = false, waits: Bool = false
    ) {
        self.icon = icon
        self.variant = variant
        self.size = size
        self.iconSize = iconSize
        self.badge = badge
        self.pressed = pressed
        self.waits = waits
    }

    private var isEnabled: Bool { isNotDisabled && !waits }

    var body: some View {
        let drawing = ConceptIconView(icon, size: iconSize ?? (icon == .dots ? 22 : Size.icon), scales: false)
            .frame(width: size.diameter, height: size.diameter)
            .background(fill, in: .circle)
            .innerRing(variant == .outline ? Palette.lineField : .clear, in: .circle)
            .overlay(alignment: .topTrailing) {
                if badge {
                    // Its ring is the button's own fill, so it reads as cut out.
                    Circle().fill(.foreground).frame(width: 9, height: 9)
                        .outerRing(variant == .bare ? Palette.page : fill, width: 2, in: .circle)
                        .padding(.top, 9)
                        .padding(.trailing, 10)
                }
            }
            .pressState(isHeldDown && !waits, in: .circle, hover: .highlight)
            .contentShape(.rect)
        if !isEnabled {
            drawing.foregroundStyle(Palette.iconDim)
        } else if variant == .fill || variant == .outline {
            drawing.foregroundStyle(Palette.ink)
        } else {
            drawing
        }
    }

    private var fill: Color {
        switch variant {
        case .bare: pressed ? Palette.fill : .clear
        case _ where pressed: Palette.fillOn
        case .fill: Palette.fill
        case .wash: Palette.onSolidWash
        case .outline: Palette.surface
        }
    }
}

extension EnvironmentValues {
    /// Whether the button round a face is being pressed.
    @Entry fileprivate var isHeldDown = false
}

private struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.isHeldDown, configuration.isPressed)
    }
}

#Preview("IconButton") {
    VStack(spacing: Space.s4) {
        HStack {
            IconButton(label: "Find people", icon: .search) {}
            IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
            IconButton(label: "Star", icon: .star, pressed: true) {}
            IconButton(label: "Search", icon: .search) {}.disabled(true)
        }
        HStack {
            IconButton(label: "More", icon: .dots, variant: .bare) {}
            IconButton(label: "0.1 km less", icon: .minus, variant: .outline, size: .md) {}
            IconButton(label: "0.1 km more", icon: .plus, size: .lg) {}
            IconButton(label: "Move Run up", icon: .chevronDown, variant: .bare, waits: true) {}
        }
        IconButton(label: "0.1 km less", icon: .minus, variant: .wash) {}
            .foregroundStyle(TrackerLabel.brick.palette.onSolid)
            .padding()
            .background(TrackerLabel.brick.palette.solid)
    }
    .foregroundStyle(Palette.ink)
}
