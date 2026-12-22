// Press, hover and disabled states (docs/ios/port/10-design-system.md §5.6):
// one state layer for everything that can be pressed, so no control changes
// its own colours. Keyboard focus is the system's halo, tinted by
// `.surfaceTone(_:)`.

import SwiftUI
import TrackerKit

/// How a control answers the iPad's pointer.
nonisolated enum PointerHover: Sendable {
    /// The state layer at 8%: buttons, cards, rows.
    case layer
    /// The system's highlight, which snaps to the shape: small round controls.
    case highlight
    /// Nothing here: the control fills itself under a pointer (a list's row).
    case own
}

extension View {
    /// Draws a control's state: its own foreground colour over it at 14% while
    /// pressed and 8% under a pointer, and 0.98 of its size while pressed
    /// (never under Reduce Motion). A disabled control shows neither.
    ///
    /// Use it in a `ButtonStyle`, after the background and before
    /// `.foregroundStyle`, whose colour the layer takes:
    ///
    ///     configuration.label
    ///         .background(Palette.ink, in: shape)
    ///         .pressState(configuration.isPressed, in: shape)
    ///         .foregroundStyle(Palette.onInk)
    func pressState(_ isPressed: Bool, in shape: some Shape, hover: PointerHover = .layer) -> some View {
        modifier(PressState(isPressed: isPressed, shape: shape, hover: hover))
    }
}

nonisolated enum PressLayer {
    static let hover = 0.08
    static let pressed = 0.14
    static let scale: CGFloat = 0.98

    /// How strong the layer is.
    static func opacity(isPressed: Bool, isHovered: Bool, isEnabled: Bool) -> Double {
        guard isEnabled else { return 0 }
        return isPressed ? pressed : isHovered ? hover : 0
    }

    /// How large the control is drawn.
    static func scale(isPressed: Bool, isEnabled: Bool, reduceMotion: Bool) -> CGFloat {
        isPressed && isEnabled && !reduceMotion ? scale : 1
    }
}

private struct PressState<S: Shape>: ViewModifier {
    let isPressed: Bool
    let shape: S
    let hover: PointerHover

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func body(content: Content) -> some View {
        let opacity = PressLayer.opacity(
            isPressed: isPressed, isHovered: isHovered && hover == .layer, isEnabled: isEnabled)
        content
            .overlay {
                shape.fill(.foreground).opacity(opacity).allowsHitTesting(false).accessibilityHidden(true)
            }
            .scaleEffect(PressLayer.scale(isPressed: isPressed, isEnabled: isEnabled, reduceMotion: reduceMotion))
            .animation(Motion.quick, value: opacity)
            .contentShape(.hoverEffect, shape)
            .hoverEffect(.highlight, isEnabled: hover == .highlight && isEnabled)
            .onHover { isHovered = $0 }
    }
}
