// The three buttons iPadOS draws in the top corner of a window that doesn't
// fill the screen. A navigation bar moves its own over for them; a page that has
// none (a place's own, the landing), a bar the app draws and the sidebar would
// have them on top of their first words. The app's root says how much room they
// take, and each of those starts under them or beside them.

import SwiftUI

extension EnvironmentValues {
    /// What the window's own buttons take of its top leading corner, inside the
    /// safe area; zero in a window that fills the screen, and on a phone.
    @Entry var windowControls = CGSize.zero
}

extension View {
    /// Tells what is in the window where its buttons are.
    func saysWindowControls() -> some View { modifier(SaysWindowControls()) }

    /// Starts a page, or a column, with no bar of the system's under them.
    ///
    /// - Parameters:
    ///   - room: What it leaves over its first line already.
    ///   - besideSidebar: It has the corner to itself on a phone alone: on iPad
    ///     the sidebar has it.
    func startsUnderWindowControls(_ room: CGFloat, besideSidebar: Bool = false) -> some View {
        modifier(UnderWindowControls(room: room, besideSidebar: besideSidebar))
    }

    /// Starts what is first in a bar of the app's own after them.
    ///
    /// - Parameter room: What it leaves before it already.
    func startsAfterWindowControls(_ room: CGFloat) -> some View { modifier(AfterWindowControls(room: room)) }
}

private struct SaysWindowControls: ViewModifier {
    @State private var controls = CGSize.zero

    func body(content: Content) -> some View {
        content
            .environment(\.windowControls, controls)
            // Read in a body, not by `onGeometryChange`, which isn't told when
            // the corners alone change: a window that opens at its size.
            .background {
                GeometryReader { window in
                    Color.clear.onChange(of: CGSize.windowControls(in: window), initial: true) { controls = $1 }
                }
            }
    }
}

extension CGSize {
    /// The room the buttons take of the window a reader fills.
    static func windowControls(in window: GeometryProxy) -> CGSize {
        let corners = window.containerCornerInsets
        return windowControls(leading: corners.topLeading, trailing: corners.topTrailing, safeTop: window.safeAreaInsets.top)
    }

    /// The room the buttons take of a window whose top corners take this much. A
    /// corner without them is the screen's or the window's curve, the same at
    /// both ends.
    nonisolated static func windowControls(leading: CGSize, trailing: CGSize, safeTop: CGFloat) -> CGSize {
        guard leading.width > trailing.width + 1 else { return .zero }
        return CGSize(width: leading.width, height: max(leading.height - safeTop, 0))
    }
}

private struct UnderWindowControls: ViewModifier {
    let room: CGFloat
    let besideSidebar: Bool
    @Environment(\.windowControls) private var controls
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        content.safeAreaPadding(.top, besideSidebar && layout == .desktop ? 0 : max(controls.height - room, 0))
    }
}

private struct AfterWindowControls: ViewModifier {
    let room: CGFloat
    @Environment(\.windowControls) private var controls

    func body(content: Content) -> some View { content.padding(.leading, max(controls.width - room, 0)) }
}
