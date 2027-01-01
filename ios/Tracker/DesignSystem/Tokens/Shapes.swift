// Corners, rings, outlines and shadows (docs/ios/port/10-design-system.md
// §3.3, §3.5, §5.1, §5.3). CSS draws all of these with `box-shadow`; SwiftUI
// needs a border inside the edge, one outside it, or a real shadow.

import SwiftUI
import TrackerKit

extension Shape where Self == RoundedRectangle {
    /// A corner of `Radius`, in the system's continuous curve.
    nonisolated static func rounded(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}

// MARK: - Lines and rings

extension View {
    /// The 1-point line under a row or a bar, or over it. It sits just outside
    /// the edge, as the web's does, and takes no room.
    func hairline(_ edge: VerticalEdge = .bottom, _ color: Color = Palette.rule) -> some View {
        overlay(alignment: edge == .bottom ? .bottom : .top) {
            Rectangle().fill(color).frame(height: 1).offset(y: edge == .bottom ? 1 : -1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The line over a bar at a page's foot, to the screen's own edges.
    func footHairline() -> some View {
        overlay(alignment: .top) {
            Rectangle().fill(Palette.rule).frame(height: 1).offset(y: -1)
                .ignoresSafeArea(edges: .horizontal)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// A line inside a shape's edge (`inset 0 0 0 Npx`).
    func innerRing(_ color: Color, width: CGFloat = 1, in shape: some InsettableShape) -> some View {
        overlay {
            shape.strokeBorder(color, lineWidth: width).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// A line outside a shape's edge (`0 0 0 Npx`), `gap` points clear of it:
    /// a chosen swatch's ring, a selected tile's.
    func outerRing(_ color: Color, width: CGFloat, gap: CGFloat = 0, in shape: some InsettableShape) -> some View {
        overlay {
            shape.inset(by: -(gap + width / 2)).stroke(color, lineWidth: width)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The dashed outline of something still to come: fine dashes, a whole
    /// number of them round the box (`DashedOutlineGeometry`).
    func dashedOutline(_ color: Color = Palette.lineDash, in shape: RoundedRectangle) -> some View {
        overlay {
            GeometryReader { box in
                let width = DashedOutlineGeometry.width
                let dashes = DashedOutlineGeometry.dashes(
                    width: box.size.width - width, height: box.size.height - width,
                    radius: shape.cornerSize.width - width / 2)
                shape.strokeBorder(color, style: StrokeStyle(lineWidth: width, dash: dashes.map { CGFloat($0) }))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// The ring every solid of the tracker's colour takes on a surface:
    /// mustard's outline in light, a faint white on every label in dark. On a
    /// check-in card a white button takes none.
    func solidRing(in shape: some InsettableShape) -> some View {
        modifier(SolidRing(shape: shape))
    }
}

/// The one place anything but a colour depends on light or dark: the ring is
/// 1.5 points in light and 1 in dark.
private struct SolidRing<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.trackerLabel) private var label
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.innerRing(
            label.palette.ring, width: LabelTokens.ringWidth(colorScheme == .dark ? .dark : .light), in: shape)
    }
}

// MARK: - Depth

/// The web's shadows, a CSS blur being twice SwiftUI's radius. Cards and rows
/// have none: only what floats does.
nonisolated enum Depth {
    /// The raised segment; `.raised(in:)` adds the ring that goes with it.
    case raised
    /// The check-in card over the one behind it.
    case card
    /// A custom panel rising from the foot. A system sheet has its own.
    case sheet
    /// Toasts, menus and dialogs the app draws itself.
    case dialog

    var color: Color {
        switch self {
        case .raised: Palette.raisedShadow
        case .card: Palette.cardShadow
        case .sheet: Palette.sheetShadow
        case .dialog: Palette.dialogShadow
        }
    }

    var radius: CGFloat {
        switch self {
        case .raised: 1
        case .card, .sheet: 20
        case .dialog: 30
        }
    }

    var y: CGFloat {
        switch self {
        case .raised: 1
        case .card, .dialog: 20
        case .sheet: -10
        }
    }
}

extension View {
    /// Casts one of the shadows. Put it on the shape that fills the control
    /// (`.background { shape.fill(…).depth(.dialog) }`), never on the words.
    func depth(_ depth: Depth) -> some View {
        shadow(color: depth.color, radius: depth.radius, y: depth.y)
    }

    /// The raised plate under a selected segment: the fill, its shadow and the
    /// 1-point ring round it (`--shadow-raised`).
    func raised(_ fill: Color = Palette.raised, in shape: some InsettableShape) -> some View {
        background {
            shape.fill(fill).depth(.raised).outerRing(Palette.line, width: 1, in: shape)
        }
    }

    // MARK: Targets

    /// At least 44 by 44 points to touch, however small the drawing (§5.3).
    func hitTarget() -> some View {
        frame(minWidth: Size.target, minHeight: Size.target).contentShape(.rect)
    }
}
