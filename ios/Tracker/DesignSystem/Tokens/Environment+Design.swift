// What a primitive inherits from what it sits in (docs/ios/port/
// 10-design-system.md §3.1, §6, §9.1, §9.8): the tracker's colour, the kind of
// surface, the phone or the desktop layout. The web hangs these on elements
// (`data-label`, `data-surface`, the 1000px breakpoint) and lets CSS inherit
// them; here they are environment values.

import SwiftUI
import TrackerKit

/// What a control sits on, where that changes its focus, its key hints and the
/// colour a bare button takes (`data-surface`).
nonisolated enum SurfaceTone: Sendable {
    /// A page, a card or a panel.
    case page
    /// The check-in's dark ink: its hero, its page, its bar.
    case checkin
    /// A tracker's solid.
    case solid
}

/// The web's 1000px breakpoint: one column, or the wide layout an iPad gets.
/// A container sets it from the width it has; a primitive never measures.
nonisolated enum LayoutMode: Sendable {
    case phone, desktop

    /// What a window of these size classes is drawn as. The largest phones are
    /// as wide as an iPad's window on their side and have no height for its
    /// sidebar: a phone is a phone both ways up.
    init(width: UserInterfaceSizeClass?, height: UserInterfaceSizeClass?) {
        self = width == .regular && height != .compact ? .desktop : .phone
    }
}

/// The neutral a route's start ring is filled with, when the route is drawn
/// straight on a surface (`--route-hole`).
nonisolated enum RouteHole: Sendable {
    case page, canvas, surface, sunken

    var color: Color {
        switch self {
        case .page: Palette.page
        case .canvas: Palette.canvas
        case .surface: Palette.surface
        case .sunken: Palette.sunken
        }
    }
}

extension EnvironmentValues {
    /// The colour of the tracker everything inside belongs to (`data-label`).
    /// Set it with `.trackerLabel(_:)`.
    @Entry var trackerLabel: TrackerLabel = .grey
    /// Set it with `.surfaceTone(_:)`, which sets the focus tint too.
    @Entry var surfaceTone: SurfaceTone = .page
    @Entry var layoutMode: LayoutMode = .phone
    /// Whether key hints are drawn: a hardware keyboard is there and the
    /// account's shortcuts are on (§9.1).
    @Entry var keyboardHintsVisible: Bool = false
    @Entry var routeHole: RouteHole = .page
    /// A hardware keyboard is connected: a page that scrolls under a bar fades
    /// instead of standing on its flashing indicator alone (§6.5).
    @Entry var hardwareKeyboard: Bool = false
    /// Controls share a line here, so the label over each is read too
    /// (`.namesItsControl()`).
    @Entry var controlsShareALine: Bool = false
}

extension View {
    /// Gives everything inside this tracker's colour. `nil` keeps the one
    /// around it, as an element with no `data-label` does on the web; it does
    /// not mean grey.
    func trackerLabel(_ id: TrackerLabel?) -> some View {
        transformEnvironment(\.trackerLabel) { label in
            if let id { label = id }
        }
    }

    /// Says what everything inside sits on, and tints keyboard focus for it:
    /// ink on a page, white on the check-in, the on-solid colour on a solid.
    /// Put `.trackerLabel(_:)` outside this one on a solid, whose tint is the
    /// label's.
    func surfaceTone(_ tone: SurfaceTone) -> some View {
        modifier(SurfaceToneModifier(tone: tone))
    }
}

private struct SurfaceToneModifier: ViewModifier {
    let tone: SurfaceTone
    @Environment(\.trackerLabel) private var label

    func body(content: Content) -> some View {
        content
            .environment(\.surfaceTone, tone)
            .tint(tone.focusTint(label))
    }
}

extension SurfaceTone {
    /// The keyboard focus colour on this surface (§5.6).
    nonisolated func focusTint(_ label: TrackerLabel) -> Color {
        switch self {
        case .page: Palette.focus
        case .checkin: Palette.checkinFocus
        case .solid: label.palette.onSolid
        }
    }
}
